#!/usr/bin/env bash
source "$(dirname "$0")/settings-lib.sh"

expect "defaults are drift" 1 'allow_merge_commit declared=false live=true' "$settings"
expect_writes "check never writes" no

edit '.repo.permissions.admin = false'
expect "apply without admin rights" 2 "needs a credential with admin rights" "$settings" --apply
expect_writes "apply without admin rights writes nothing" no
edit '.repo.permissions.admin = true'

expect "first apply" 0 "Applied" "$settings" --apply
expect_writes "first apply writes" yes
expect "check after apply" 0 "In sync." "$settings"
expect "environments" 0 "oci-build oci-watch release" jq -r '.environments | keys | join(" ")' "$FAKE_STATE"
expect "environments with a reviewer" 0 "oci-build release" \
  jq -r '[.environments | to_entries[] | select(.value.reviewers != []) | .key] | sort | join(" ")' "$FAKE_STATE"
expect "every environment allows only main" 0 '["main"]' \
  jq -c '[.environments[].policies | map(.name) | join(" ")] | unique' "$FAKE_STATE"
expect "second apply" 0 "Applied" "$settings" --apply
expect_writes "second apply is a no-op" no

finish
