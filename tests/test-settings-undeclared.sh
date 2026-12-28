#!/usr/bin/env bash
source "$(dirname "$0")/settings-lib.sh"

"$settings" --apply >/dev/null
: >"$FAKE_LOG"

edit '.environments["aws-build"] = .environments.release | .rulesets += [{"id": 9, "name": "extra"}]'
expect "leftover environment" 1 "environment aws-build: exists but isn't declared" "$settings"
expect "undeclared ruleset" 1 "ruleset extra: exists but isn't declared" "$settings"
: >"$FAKE_LOG"
expect "apply with undeclared objects" 0 "Applied" "$settings" --apply
expect_writes "undeclared objects are left alone" no

finish
