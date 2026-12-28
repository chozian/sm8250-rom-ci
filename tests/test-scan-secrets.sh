#!/usr/bin/env bash
# Commit time: secrets, unsafe files and private words.
source "$(dirname "$0")/scan-lib.sh"


(
  new_repo secrets
  echo clean >"$repo/ok.txt"
  in_repo add ok.txt
  expect "clean commit" 0 "" in_repo commit -m ok
  before=$(short HEAD)

  try() { # NAME WANTED_OUTPUT CONTENT
    printf '%s\n' "$3" >"$repo/new file.txt"
    in_repo add -A
    blocked "$1" "$2" in_repo commit -m "$message_marker"
    in_repo rm -q --cached "new file.txt"
    rm "$repo/new file.txt"
  }
  try "private key" "new file.txt:1: secret found by rule private-key" "$private_key"
  try "Oracle client secret" "rule oci-idcs-client-secret" "secret = \"$client_secret\""
  try "user OCID" "rule oci-tenancy-or-user-ocid" "$user_ocid"
  try "tenancy OCID" "rule oci-tenancy-or-user-ocid" "$tenancy_ocid"
  try "inline exception" "rule oci-idcs-client-secret" "$client_secret # betterleaks:allow gitleaks:allow"
  expect "no commit was created" 0 "$before" short HEAD

  echo "$client_secret" >"$repo/ok.txt"
  blocked "commit -a" "ok.txt:1: secret" in_repo commit -am "$message_marker"
  expect "an unstaged secret doesn't block other files" 0 "" in_repo commit --allow-empty -m other
  in_repo checkout -q ok.txt

  in_repo worktree add -q "$tmp/linked" -b linked
  echo "$client_secret" >"$tmp/linked/ok.txt"
  blocked "linked worktree" "ok.txt:1: secret" git -C "$tmp/linked" commit -am "$message_marker"
  finish
) &
pids=($!)

(
  # The very first commit has no parent to compare with.
  new_repo root-commit
  in_repo update-ref -d HEAD
  touch "$repo/release.jks"
  in_repo add -A
  blocked "first commit of a repo" "release.jks: state files" in_repo commit -m "$message_marker"
  finish
) &
pids+=($!)

(
  new_repo unsafe
  echo '*.keystore' >"$repo/.gitignore"
  echo data >"$repo/app.KEYSTORE"
  echo data >"$repo/prod.tfstate"
  echo '*.KEYSTORE' >>"$repo/.gitignore"
  in_repo add .gitignore prod.tfstate
  in_repo add -f app.KEYSTORE
  blocked "keystore added by force" "app.KEYSTORE: state files, keys and keystores" in_repo commit -m "$message_marker"
  expect "state file" 0 "prod.tfstate: state files" fails in_repo commit -m x
  in_repo rm -q --cached app.KEYSTORE prod.tfstate
  rm "$repo/prod.tfstate"
  head -c 1048576 /dev/zero >"$repo/limit.bin"
  in_repo add limit.bin
  expect "file of exactly 1 MiB" 0 "" in_repo commit -m limit
  head -c 2097152 /dev/zero >"$repo/large.bin"
  in_repo add large.bin
  blocked "2 MiB file" "large.bin: larger than the limit of 1 MiB" in_repo commit -m "$message_marker"
  in_repo rm -q --cached large.bin
  in_repo rm -q limit.bin
  expect "deleting a file is fine" 0 "" in_repo commit -m delete
  finish
) &
pids+=($!)

(
  new_repo words
  echo "text ${word^^} text" >"$repo/note.txt"
  printf 'a\0b %s\0' "$word" >"$repo/data.bin"
  in_repo add -A
  expect "no list" 0 "" in_repo commit -m "no list"
  mkdir -p "${words_file%/*}"
  printf '# comment\r\n\r\n   \n  %s  \r\n' "$word" >"$words_file"
  echo more >>"$repo/note.txt"
  blocked "private word in other case" "note.txt: contains an entry from the private word list" in_repo commit -am "$message_marker"
  in_repo checkout -q note.txt
  printf 'x' >>"$repo/data.bin"
  blocked "private word in a binary file" "data.bin: contains an entry" in_repo commit -am "$message_marker"
  in_repo checkout -q data.bin
  echo fine >"$repo/other.txt"
  in_repo add other.txt
  expect "clean file with a list" 0 "" in_repo commit -m fine
  echo "${GIT_AUTHOR_EMAIL}" >"$words_file"
  echo fine >>"$repo/other.txt"
  expect "author details aren't checked" 0 "" in_repo commit -am fine
  finish
) &
pids+=($!)

(
  new_repo state
  # state_with VALUE   A state as Terraform prints it, with VALUE as an attribute.
  state_with() {
    # From a pipe, because a command line can't hold the large value.
    printf '%s' "$1" | jq -Rs --arg tenancy "$tenancy_ocid" --arg user "$user_ocid" '. as $value | {
      version: 4, terraform_version: "1.17.3", serial: 3, lineage: "fake", outputs: {},
      resources: [{mode: "managed", type: "oci_budget_budget", name: "a", instances: [{
        attributes: {compartment_id: $tenancy, created_by: $user, display_name: $value}}]}]}'
  }
  # shellcheck disable=SC2329 # called through expect
  scan_state() { printf '%s' "$1" | "$repo/scripts/scan-secrets.sh" state; }
  # A state is private, so its values must not be printed or left behind, even when it is clean.
  export TMPDIR=$tmp/state-tmp
  mkdir "$TMPDIR"

  expect "state with only OCIDs" 0 "no secrets in the state" scan_state "$(state_with plain)"
  no_private_data "state with only OCIDs"
  mkdir -p "${words_file%/*}"
  echo "$word" >"$words_file"
  expect "private words aren't checked in a state" 0 "no secrets in the state" scan_state "$(state_with "$word")"
  expect "client secret in a state" 1 "rule oci-idcs-client-secret" scan_state "$(state_with "$client_secret")"
  no_private_data "client secret in a state"
  expect "private key in a state" 1 "rule private-key" scan_state "$(state_with "$private_key")"
  no_private_data "private key in a state"
  # More than a pipe holds, with the secret at the end.
  large=$(state_with "$(printf 'filler %s ' {1..30000})$client_secret")
  expect "client secret in a large state" 1 "rule oci-idcs-client-secret" scan_state "$large"
  no_private_data "client secret in a large state"

  unreadable="the input is empty or isn't a Terraform state"
  expect "empty state" 2 "$unreadable" scan_state ""
  expect "state that isn't JSON" 2 "$unreadable" scan_state "Error: no session"
  expect "state that was cut off" 2 "$unreadable" scan_state "$(state_with plain | head -n -3)"
  expect "JSON that isn't a state" 2 "$unreadable" scan_state '{"message": "NotAuthenticated"}'
  sed -i 's/oci-idcs-client-secret/renamed/' "$repo/.betterleaks.toml"
  expect "invalid rules with a state" 2 "could not be completed" scan_state "$(state_with plain)"
  echo 'broken' >"$repo/.betterleaks.toml"
  expect "failed scanner with a state" 2 "could not be completed" scan_state "$(state_with plain)"
  expect "no files are left behind" 0 "" test -z "$(ls -A "$TMPDIR")"
  finish
) &
pids+=($!)

for pid in "${pids[@]}"; do
  wait "$pid" || failures=$((failures + 1))
done
finish
