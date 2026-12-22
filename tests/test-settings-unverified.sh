#!/usr/bin/env bash
source "$(dirname "$0")/settings-lib.sh"

"$settings" --apply >/dev/null
: >"$FAKE_LOG"

FAKE_DENY=/actions/permissions expect "denied read" 2 "UNVERIFIED  actions/permissions: HTTP 403" "$settings"
FAKE_HIDE_BYPASS=1 expect "hidden bypass actors" 2 "ruleset main: bypass_actors is hidden" "$settings"
FAKE_READ_ONLY=1 expect "check with a read-only token" 0 "In sync." "$settings"
edit '.repo.has_wiki = true'
FAKE_READ_ONLY=1 expect "apply with a read-only token" 2 "can write repository settings" "$settings" --apply
edit 'del(.repo.allow_squash_merge)'
expect "hidden repo field" 2 "repository: allow_squash_merge is hidden" "$settings"
expect_writes "unverified runs never write" no
expect "unknown option" 2 "usage" "$settings" --force

finish
