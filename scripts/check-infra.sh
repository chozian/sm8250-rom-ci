#!/usr/bin/env bash
# Check the format of infra/, then validate and test each module in it.
# Passes when the repo has no Terraform code. Fails on code anywhere that these checks don't cover,
# on code with a file name that Terraform ignores or doesn't validate, on symbolic links in infra/,
# and on types that store a secret in the state.
# Works for any cloud, and needs no credentials. Terraform gets only the variables listed below,
# so credentials in the environment don't reach a provider.
# Usage: check-infra.sh [REPO_DIR]   (needs git and jq, and terraform on PATH)
set -euo pipefail

if ! command -v terraform >/dev/null; then
  echo "infra: terraform is not on PATH. Run scripts/lint.sh, which provides the pinned version." >&2
  exit 2
fi

cd "${1:-$(dirname "$0")/..}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A link could hide code from the search below. Terraform fills .terraform/ with links of its own.
links=
if [[ -L infra ]]; then
  links=infra
elif [[ -d infra ]]; then
  links=$(find infra -type d -name .terraform -prune -o -type l -print)
fi
if [[ -n $links ]]; then
  echo "infra: symbolic links aren't allowed in infra/, or as infra/ itself. Replace:" >&2
  echo "$links" >&2
  exit 1
fi

# Search the whole repo: tracked files plus new files that aren't ignored. Ignored leftovers, such
# as .terraform/, don't count as code, and neither do tracked files that were just deleted.
# The names match in any case, and .tf*.hcl and .tf*.json include endings that are rejected below.
# Test mocks and variable files hold data, not code.
git ls-files -z --cached --others --exclude-standard -- \
  ':(icase)*.tf' ':(icase)*.tftest.*' ':(icase,glob)**/*.tf*.hcl' ':(icase,glob)**/*.tf*.json' \
  ':(icase)*.tofu' ':(icase)*.tofu.json' ':(icase)*.tofutest.*' \
  ':(exclude)*.tfmock.hcl' ':(exclude)*.tfmock.json' ':(exclude)*.tfvars.json' >"$work/code"
code=
while IFS= read -r -d '' file; do
  [[ ! -e $file && ! -L $file ]] || code+=$file$'\n'
done <"$work/code"
code=${code%$'\n'}
if [[ -z $code ]]; then
  echo "infra: no infrastructure code, so there was nothing to check"
  exit 0
fi

# Terraform ignores hidden files, OpenTofu files, uppercase endings and tests with another ending.
# "terraform validate" doesn't check other kinds of files, such as .tfquery.hcl. Terraform does run
# hidden tests in tests/, but one rule for all hidden files is simpler.
ignored=$(grep -vE '(^|/)[^./][^/]*\.(tf|tf\.json|tftest\.hcl|tftest\.json)$' <<<"$code" || true)
if [[ -n $ignored ]]; then
  echo "infra: code files must end in .tf, .tf.json, .tftest.hcl or .tftest.json, in lowercase, and not start with a dot. Rename or remove:" >&2
  echo "$ignored" >&2
  exit 1
fi

# Only infra/<module>/ and the test files in infra/<module>/tests/ are checked. Terraform skips
# hidden directories, and ignores other code in tests/.
misplaced=$(grep -vE '^infra/[^./][^/]*/([^/]+|tests/[^/]+\.tftest\.(hcl|json))$' <<<"$code" || true)
if [[ -n $misplaced ]]; then
  echo "infra: code belongs in infra/<module>/, and its tests there or in infra/<module>/tests/. Move:" >&2
  echo "$misplaced" >&2
  exit 1
fi

# Terraform doesn't encrypt the state, so a secret in it could leak. These resources and data
# sources put one there. The list can't be complete: extend it when a new service needs it, and
# scan the state after each apply with "scan-secrets.sh state".
secret_types=(
  'oci_identity_(domains_(my_)?)?(api_key|auth_token|customer_secret_key|smtp_credential)s?'
  'oci_identity_(domains_(my_)?user_)?db_credentials?'
  'oci_identity_domains_(my_)?oauth2client_credentials?'
  'oci_identity_domains_apps?'
  oci_identity_ui_password
  oci_vault_secret
  oci_secrets_secretbundle
  oci_objectstorage_preauthrequest
  tls_private_key
  random_password
)
secret_pattern=$(IFS='|'; echo "${secret_types[*]}")
storing=
while IFS= read -r file; do
  case $file in
    *.tf)
      # Terraform also accepts these names without quotes.
      types=$(sed -nE "s/^[[:space:]]*(resource|data)[[:space:]]*[[:space:]\"]($secret_pattern)[[:space:]\"].*/\2/p" "$file")
      ;;
    *.tf.json)
      types=$(jq -r --arg types "^($secret_pattern)$" '
        def items: if type == "array" then .[] else . end;
        items | objects | .resource, .data | items | objects | keys[] | select(test($types))' "$file") || {
        echo "infra: $file: can't be read as JSON" >&2
        exit 1
      }
      ;;
    *) continue ;; # Tests only mock these types.
  esac
  [[ -z $types ]] || storing+=$(sort -u <<<"$types" | sed "s|^|$file: |")$'\n'
done <<<"$code"
if [[ -n $storing ]]; then
  echo "infra: these types store a secret in the state. Create the secret by hand instead:" >&2
  printf '%s' "$storing" >&2
  exit 1
fi

cd infra

# Cached providers are still checked against each lock file.
cache=${XDG_CACHE_HOME:-$HOME/.cache}/sm8250-rom-ci/providers
mkdir -p "$cache" "$work/home"

# Everything that Terraform and the providers get from the environment.
clean=()
for name in PATH TMPDIR LANG "${!LC_@}" TF_CLI_CONFIG_FILE SSL_CERT_FILE SSL_CERT_DIR \
  HTTP_PROXY HTTPS_PROXY NO_PROXY ALL_PROXY http_proxy https_proxy no_proxy all_proxy; do
  [[ -z ${!name+set} ]] || clean+=("$name=${!name}")
done
clean+=(
  # The Oracle provider finds ~/.oci through the user database, so HOME alone wouldn't hide it.
  HOME="$work/home" TF_HOME_OVERRIDE="$work/home"
  AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_EC2_METADATA_DISABLED=true
  # Terraform would otherwise ask HashiCorp for updates.
  CHECKPOINT_DISABLE=1
  TF_IN_AUTOMATION=1 TF_INPUT=0 TF_PLUGIN_CACHE_DIR="$cache"
)
data=$work/data
tf() { env -i "${clean[@]}" TF_DATA_DIR="$data" terraform "$@"; }

failed=0
if ! tf fmt -check -diff -recursive .; then
  echo "infra: run 'terraform fmt -recursive infra'" >&2
  failed=1
fi

# Installs share the provider cache, so they run one at a time. The rest runs in parallel.
# A separate data directory leaves an initialized .terraform/ alone.
check() {
  tf -chdir="$1" validate -no-color && tf -chdir="$1" test -no-color
}
dirs=() pids=()
for dir in */; do
  dir=${dir%/}
  dirs+=("$dir")
  data=$work/$dir.data
  if tf -chdir="$dir" init -backend=false -lockfile=readonly -no-color >"$work/$dir.log" 2>&1; then
    check "$dir" >"$work/$dir.log" 2>&1 &
  else
    false &
  fi
  pids+=($!)
done

for i in "${!dirs[@]}"; do
  status=ok
  wait "${pids[$i]}" || { status=FAIL; failed=1; }
  echo "== ${dirs[$i]}: $status"
  cat "$work/${dirs[$i]}.log"
done
exit "$failed"
