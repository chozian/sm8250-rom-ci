# shellcheck shell=bash
# Shared setup for the repo-settings tests: a fake `gh` with its own state file.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export PATH="$root/tests/fake-bin:$PATH" FAKE_STATE=$tmp/state.json FAKE_LOG=$tmp/writes.log
# Some systems ship Python without compiled modules, which makes each fake call slow.
export PYTHONPYCACHEPREFIX=$tmp/pycache
# shellcheck disable=SC2034 # used by the tests that source this file
settings=$root/scripts/repo-settings.sh

edit() { jq "$1" "$FAKE_STATE" >"$tmp/new.json" && mv "$tmp/new.json" "$FAKE_STATE"; }
expect_writes() { # NAME yes|no
  local got=no
  [[ ! -s $FAKE_LOG ]] || got=yes
  if [[ $got == "$2" ]]; then echo "ok   $1"; else
    echo "FAIL $1: wrote=$got"
    failures=$((failures + 1))
  fi
  : >"$FAKE_LOG"
}
: >"$FAKE_LOG"
cp "$root/tests/github-defaults.json" "$FAKE_STATE"
