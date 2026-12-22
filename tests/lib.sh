# shellcheck shell=bash
# Shared helpers. Source this file from a test-*.sh script.
set -euo pipefail
# shellcheck disable=SC2034 # used by the scripts that source this file
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0

# expect NAME WANTED_EXIT_CODE WANTED_OUTPUT_SUBSTRING COMMAND...
expect() {
  local name=$1 want=$2 text=$3 got=0
  shift 3
  output=$("$@" 2>&1) || got=$?
  if [[ $got -eq $want && $output == *"$text"* ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name: exit $got, wanted $want with \"$text\""
    printf '     %s\n' "${output//$'\n'/$'\n     '}"
    failures=$((failures + 1))
  fi
}

finish() { [[ $failures -eq 0 ]]; }
