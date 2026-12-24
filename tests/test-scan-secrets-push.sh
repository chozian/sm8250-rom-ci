#!/usr/bin/env bash
# Push time and lint: every commit that would be published, and the full history.
source "$(dirname "$0")/scan-lib.sh"

# new_pair NAME   Creates $repo with an empty bare remote.
new_pair() {
  new_repo "$1"
  git init -q --bare "$tmp/$1.git"
  in_repo remote add origin "$tmp/$1.git"
}
remote_refs() { git -C "$repo" ls-remote origin; }
# Adds a commit with a secret, then a commit that removes it. Sets $bad.
add_and_remove() {
  printf '%s\n' "$2" >"$repo/$1"
  commit "$message_marker"
  bad=$(short HEAD)
  rm "$repo/$1"
  commit "remove"
}

(
  new_pair first
  add_and_remove leak.txt "$client_secret"
  blocked "first push" "commit $bad, leak.txt:1: secret found by rule oci-idcs-client-secret" in_repo push origin main
  export NO_TO_REF=1
  blocked "first push without PRE_COMMIT_TO_REF" "commit $bad, leak.txt:1" in_repo push origin main
  in_repo checkout -q --detach
  in_repo branch -q -D main
  blocked "first push of a detached HEAD" "commit $bad, leak.txt:1" in_repo push origin HEAD:refs/heads/main
  expect "nothing was published" 0 "" test -z "$(remote_refs)"
  finish
) &
pids=($!)

(
  new_pair later
  expect "clean first push" 0 "no secrets in 1 commits" in_repo push origin main
  expect "nothing new to push" 0 "" in_repo push origin main
  in_repo checkout -q -b topic
  add_and_remove leak.txt "$client_secret"
  blocked "secret removed by a later commit" "commit $bad, leak.txt:1" in_repo push origin topic
  blocked "push to a URL scans everything" "commit $bad, leak.txt:1" in_repo push "$tmp/later.git" topic

  in_repo checkout -q -b clean main
  echo clean >"$repo/clean.txt"
  commit clean
  blocked "two branches, the second has a secret" "commit $bad" in_repo push origin clean topic
  expect "neither branch was published" 0 "1" bash -c "git -C '$repo' ls-remote origin | wc -l"
  blocked "another branch has the secret" "may be on another branch" in_repo push origin clean
  in_repo branch -q -D topic
  expect "clean branch" 0 "" in_repo push origin clean
  expect "deleting a remote branch" 0 "" in_repo push origin :clean
  finish
) &
pids+=($!)

(
  new_pair merge
  in_repo push -q --no-verify origin main
  in_repo checkout -q -b side
  echo side >"$repo/side.txt"
  commit side
  in_repo checkout -q main
  echo main >"$repo/main.txt"
  commit main
  in_repo merge -q --no-commit --no-ff side >/dev/null 2>&1
  echo "$client_secret" >"$repo/merged.txt"
  touch "$repo/merged.jks"
  commit "$message_marker"
  blocked "secret in a merge commit" "commit $(short HEAD), merged.txt:1: secret" in_repo push origin main
  expect "keystore in a merge commit" 0 "commit $(short HEAD), merged.jks: state files" fails in_repo push origin main
  finish
) &
pids+=($!)

(
  new_pair messages
  in_repo push -q --no-verify origin main
  commit "$message_marker $client_secret"
  blocked "secret in a commit message" "commit $(short HEAD), commit message: secret found by rule oci" in_repo push origin main
  in_repo reset -q --hard origin/main
  add_and_remove app.jks data
  blocked "keystore deleted before the push" "commit $bad, app.jks: state files" in_repo push origin main
  in_repo reset -q --hard origin/main
  mkdir -p "${words_file%/*}"
  echo "$word" >"$words_file"
  commit "$message_marker ${word,,}"
  blocked "private word in a commit message" "commit $(short HEAD), commit message: contains an entry" in_repo push origin main
  in_repo reset -q --hard origin/main
  add_and_remove "a b.txt" "x ${word^^}"
  blocked "private word in a file" "commit $bad, a b.txt: contains an entry" in_repo push origin main
  expect "history ignores the list" 0 "no secrets in 3 commits" "$repo/scripts/scan-secrets.sh" history
  finish
) &
pids+=($!)

(
  new_repo history
  expect "clean history" 0 "no secrets in 1 commits" "$repo/scripts/scan-secrets.sh" history
  add_and_remove leak.txt "$client_secret"
  blocked "history finds a removed secret" "commit $bad, leak.txt:1: secret" "$repo/scripts/scan-secrets.sh" history
  commit "$message_marker $client_secret"
  blocked "history finds a secret in a message" "commit $(short HEAD), commit message: secret" "$repo/scripts/scan-secrets.sh" history
  printf '%s\n' "$(in_repo rev-parse "$bad"):leak.txt:oci-idcs-client-secret:1" \
    "messages/$(in_repo rev-parse HEAD):oci-idcs-client-secret:1" >"$repo/.betterleaksignore"
  expect "fingerprints of revoked secrets" 0 "no secrets in 4 commits" "$repo/scripts/scan-secrets.sh" history
  git clone -q --depth 1 "file://$repo" "$tmp/shallow"
  repo=$tmp/shallow
  expect "shallow clone" 2 "doesn't have the full history" "$repo/scripts/scan-secrets.sh" history
  finish
) &
pids+=($!)

for pid in "${pids[@]}"; do
  wait "$pid" || failures=$((failures + 1))
done
finish
