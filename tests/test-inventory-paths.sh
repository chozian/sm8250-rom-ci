#!/usr/bin/env bash
source "$(dirname "$0")/inventory-lib.sh"

account no-organization
answer us-east-1.organizations.list-accounts.error <<<AWSOrganizationsNotInUseException
expect "account without an organization" 0 "Could not read: 0" inventory

account signed-out
answer us-east-1.sts.get-caller-identity.error <<<ExpiredToken
expect "not signed in" 2 "can't sign in to AWS" inventory

ln -s "$root" "$tmp/link"
: >"$FAKE_LOG"
expect "output inside the repository" 2 "is inside the repository" inventory --output "$root/results.tsv"
expect "output inside through a link" 2 "is inside the repository" inventory --output "$tmp/link/new/results.tsv"
expect "keep file inside the repository" 2 "is inside the repository" inventory --keep "$root/README.md"
expect "nothing was read" 0 "" test ! -s "$FAKE_LOG"

finish
