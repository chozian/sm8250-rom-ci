#!/usr/bin/env bash
# Run every repo check. CI and local runs both use this script.
set -euo pipefail

cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

scripts/fetch-tools.sh "$work/bin"
export PATH="$work/bin:$PATH"

# Tracked files plus new files that aren't ignored.
list() { git ls-files -z --cached --others --exclude-standard -- "$@"; }

check_json() {
  local file ok=0
  while IFS= read -r -d '' file; do
    jq empty "$file" || { echo "invalid JSON: $file" >&2; ok=1; }
  done < <(list '*.json')
  return "$ok"
}
check_shell() { list '*.sh' | xargs -0 shellcheck; }

# The checks are independent, so run them in parallel and print the logs in order.
names=(actionlint shellcheck zizmor json policy secrets infra tests)
actionlint >"$work/actionlint.log" 2>&1 & pids=($!)
check_shell >"$work/shellcheck.log" 2>&1 & pids+=($!)
zizmor --offline --no-progress . >"$work/zizmor.log" 2>&1 & pids+=($!)
check_json >"$work/json.log" 2>&1 & pids+=($!)
scripts/check-policy.sh >"$work/policy.log" 2>&1 & pids+=($!)
scripts/scan-secrets.sh history >"$work/secrets.log" 2>&1 & pids+=($!)
scripts/check-infra.sh >"$work/infra.log" 2>&1 & pids+=($!)
tests/run.sh >"$work/tests.log" 2>&1 & pids+=($!)

failed=0
for i in "${!names[@]}"; do
  if wait "${pids[$i]}"; then
    echo "ok    ${names[$i]}"
    # Show how many commits were scanned.
    [[ ${names[$i]} != secrets ]] || sed 's/^/      /' "$work/secrets.log"
    # Say so when there was no infrastructure code.
    [[ ${names[$i]} != infra ]] || sed -n 's/^infra: /      /p' "$work/infra.log"
  else
    echo "FAIL  ${names[$i]}"
    cat "$work/${names[$i]}.log"
    failed=1
  fi
done
exit "$failed"
