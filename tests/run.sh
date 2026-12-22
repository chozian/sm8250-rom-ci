#!/usr/bin/env bash
# Run all tests in parallel. Needs the lint tools on PATH; scripts/lint.sh provides them.
set -euo pipefail
cd "$(dirname "$0")"
logs=$(mktemp -d)
trap 'rm -rf "$logs"' EXIT
pids=()
tests=(test-*.sh)
for test in "${tests[@]}"; do
  bash "$test" >"$logs/$test" 2>&1 &
  pids+=($!)
done
failed=0
for i in "${!tests[@]}"; do
  wait "${pids[$i]}" || failed=1
  echo "== ${tests[$i]}"
  cat "$logs/${tests[$i]}"
done
exit "$failed"
