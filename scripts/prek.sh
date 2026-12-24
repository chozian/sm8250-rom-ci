#!/usr/bin/env bash
# Run the pinned prek. The installed Git hooks call this script.
# Usage: prek.sh PREK_ARGS...
set -euo pipefail

# A leftover variable must not turn the hooks off.
unset SKIP PREK_SKIP PREK_ALLOW_NO_CONFIG PRE_COMMIT_ALLOW_NO_CONFIG

bin=$(mktemp -d)
trap 'rm -rf "$bin"' EXIT
# Git sends the refs of a push on standard input. Leave them for prek.
if ! "$(dirname "$0")/fetch-tools.sh" "$bin" prek </dev/null; then
  echo "error: the Git hooks can't run without the pinned prek" >&2
  exit 1
fi
"$bin/prek" "$@"
