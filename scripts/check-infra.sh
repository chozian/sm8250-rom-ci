#!/usr/bin/env bash
# Check the format of infra/, then validate and test each directory in it.
# Passes when infra/ has no code. Works for any cloud, and needs no credentials. It hides AWS
# and Oracle credentials that exist, so a check can't reach a real account.
# Usage: check-infra.sh [REPO_DIR]   (needs terraform on PATH)
set -euo pipefail

if ! command -v terraform >/dev/null; then
  echo "infra: terraform is not on PATH. Run scripts/lint.sh, which provides the pinned version." >&2
  exit 2
fi

cd "${1:-$(dirname "$0")/..}"
# Directories that only hold ignored leftovers, such as .terraform/, don't count as code.
code=
[[ ! -d infra ]] || code=$(find infra -name .terraform -prune -o -type f \( -name '*.tf' -o -name '*.tf.json' -o -name '*.tftest.*' \) -print)
if [[ -z $code ]]; then
  echo "infra: no infrastructure code, so there was nothing to check"
  exit 0
fi

cd infra
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for name in "${!AWS_@}" "${!OCI_@}" "${!TF_@}"; do
  [[ $name == TF_CLI_CONFIG_FILE ]] || unset "$name"
done
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_EC2_METADATA_DISABLED=true
# The Oracle provider finds ~/.oci through the user database, so changing HOME wouldn't hide it.
mkdir "$work/home"
export TF_HOME_OVERRIDE=$work/home
# Terraform would otherwise ask HashiCorp for updates.
export CHECKPOINT_DISABLE=1 TF_IN_AUTOMATION=1 TF_INPUT=0
# Cached providers are still checked against each lock file.
export TF_PLUGIN_CACHE_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/sm8250-rom-ci/providers
mkdir -p "$TF_PLUGIN_CACHE_DIR"

failed=0
if ! terraform fmt -check -diff -recursive .; then
  echo "infra: run 'terraform fmt -recursive infra'" >&2
  failed=1
fi

# Installs share the provider cache, so they run one at a time. The rest runs in parallel.
# A separate data directory leaves an initialized .terraform/ alone.
check() {
  terraform -chdir="$1" validate -no-color && terraform -chdir="$1" test -no-color
}
dirs=() pids=()
for dir in */; do
  dir=${dir%/}
  dirs+=("$dir")
  export TF_DATA_DIR=$work/$dir.data
  if terraform -chdir="$dir" init -backend=false -lockfile=readonly -no-color >"$work/$dir.log" 2>&1; then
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
