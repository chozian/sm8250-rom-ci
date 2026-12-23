#!/usr/bin/env bash
# Check the format of infra/, then validate and test each directory in it.
# Needs no AWS credentials, and hides any that exist, so a check can't reach a real account.
# Usage: check-infra.sh [REPO_DIR]   (needs tofu on PATH)
set -euo pipefail

if ! command -v tofu >/dev/null; then
  echo "infra: tofu is not on PATH. Run scripts/lint.sh, which provides the pinned version." >&2
  exit 2
fi

cd "${1:-$(dirname "$0")/..}/infra"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for name in "${!AWS_@}" "${!TF_@}"; do
  [[ $name == TF_CLI_CONFIG_FILE ]] || unset "$name"
done
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_EC2_METADATA_DISABLED=true
export TF_IN_AUTOMATION=1 TF_INPUT=0
# Cached providers are still checked against each lock file.
export TF_PLUGIN_CACHE_DIR=${XDG_CACHE_HOME:-$HOME/.cache}/sm8250-rom-ci/providers
mkdir -p "$TF_PLUGIN_CACHE_DIR"

failed=0
if ! tofu fmt -check -diff -recursive .; then
  echo "infra: run 'tofu fmt -recursive infra'" >&2
  failed=1
fi

# Installs share the provider cache, so they run one at a time. The rest runs in parallel.
# A separate data directory leaves an initialized .terraform/ alone.
check() {
  tofu -chdir="$1" validate -no-color && tofu -chdir="$1" test -no-color
}
dirs=() pids=()
for dir in */; do
  dir=${dir%/}
  dirs+=("$dir")
  export TF_DATA_DIR=$work/$dir.data
  if tofu -chdir="$dir" init -backend=false -lockfile=readonly -no-color >"$work/$dir.log" 2>&1; then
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
