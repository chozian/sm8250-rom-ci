#!/usr/bin/env bash
# Check the repo rules that actionlint and zizmor don't cover:
#   - every workflow sets `permissions: {}` at the top level
#   - no workflow uses pull_request_target
#   - workflows that use OIDC or an environment run only on workflow_dispatch
#   - no state files, private keys or keystores are in the repo
# Usage: check-policy.sh [REPO_DIR]   (needs git, jq and yq on PATH)
set -euo pipefail

if ! command -v yq >/dev/null; then
  echo "policy: yq is not on PATH. Run scripts/lint.sh, which provides the pinned version." >&2
  exit 2
fi

cd "${1:-$(dirname "$0")/..}"
failed=0
fail() {
  echo "policy: $1: $2" >&2
  failed=1
}

# shellcheck disable=SC2016 # $variables below belong to jq
rules='
  (.on | if type == "object" then keys elif type == "array" then . else [.] end) as $triggers
  | [.jobs[]?] as $jobs
  | ([$jobs[] | select(
        has("environment")
        or .permissions == "write-all"
        or (.permissions | type == "object" and .["id-token"] == "write"))]
     | length > 0) as $privileged
  | (if .permissions != {} then "top-level `permissions: {}` is missing" else empty end),
    (if $triggers | index("pull_request_target") then "pull_request_target is not allowed" else empty end),
    (if $privileged and $triggers != ["workflow_dispatch"]
     then "OIDC, write-all or environments require workflow_dispatch as the only trigger" else empty end)'

shopt -s nullglob
for workflow in .github/workflows/*.yml .github/workflows/*.yaml; do
  if ! problems=$(yq -o=json 'explode(.)' "$workflow" | jq -r "$rules"); then
    fail "$workflow" "could not be parsed"
    continue
  fi
  while IFS= read -r problem; do
    [[ -z $problem ]] || fail "$workflow" "$problem"
  done <<<"$problems"
done

# Tracked files plus new files that aren't ignored. Print names only, never content.
while IFS= read -r -d '' file; do
  name=${file##*/}
  case ${name,,} in
    *.tfstate | *.tfstate.* | *.tfplan | *.pem | *.key | *.pk8 | *.p12 | *.pfx | *.jks | *.keystore | \
      id_rsa | id_ecdsa | id_ed25519)
      fail "$file" "forbidden file type"
      ;;
  esac
done < <(git ls-files -z --cached --others --exclude-standard)
wait "$!" || fail . "could not list the files"

while IFS= read -r -d '' file; do
  fail "$file" "contains a private key"
done < <(git grep -lzIE --untracked -e '-----BEGIN ([A-Z]+ )*PRIVATE KEY')
# git grep exits 1 when nothing matches. Anything higher means that the scan failed.
status=0
wait "$!" || status=$?
[[ $status -le 1 ]] || fail . "could not scan for private keys"

exit "$failed"
