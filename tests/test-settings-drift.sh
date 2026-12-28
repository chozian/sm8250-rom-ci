#!/usr/bin/env bash
source "$(dirname "$0")/settings-lib.sh"

"$settings" --apply >/dev/null
: >"$FAKE_LOG"

edit '(.rulesets[] | select(.name == "main") | .rules[] | select(.type == "pull_request") | .parameters.required_review_thread_resolution) = false'
expect "changed rule" 1 "ruleset main: rules.pull_request.parameters.required_review_thread_resolution declared=true live=false" "$settings"
edit '(.rulesets[] | select(.name == "main") | .bypass_actors) = [{"actor_id": 5, "actor_type": "RepositoryRole"}]'
expect "added bypass actor" 1 "ruleset main: bypass_actors" "$settings"
edit '.environments.release.reviewers = [] | .environments.release.policies += [{"id": 7, "name": "dev", "type": "branch"}]'
expect "weakened environment" 1 "environment release: reviewers" "$settings"
expect "extra branch policy" 1 "environment release branch_policies" "$settings"
edit '.environments["oci-build"].reviewers = []'
expect "reviewer removed from oci-build" 1 "environment oci-build: reviewers" "$settings"
edit '.environments["oci-watch"].reviewers = [{"type": "User", "id": 1}]'
expect "reviewer added to oci-watch" 1 "environment oci-watch: reviewers" "$settings"
expect_writes "check with drift never writes" no
expect "apply repairs drift" 0 "Applied" "$settings" --apply
expect "check after repair" 0 "In sync." "$settings"

finish
