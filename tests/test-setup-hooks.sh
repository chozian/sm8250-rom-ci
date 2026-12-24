#!/usr/bin/env bash
# The real hooks, installed with prek, in throwaway clones.
source "$(dirname "$0")/scan-lib.sh"
export PREK_HOME=$tmp/prek GIT_CONFIG_GLOBAL=$HOME/.gitconfig
touch "$GIT_CONFIG_GLOBAL"

# new_clone NAME   Like new_repo, but with the hook config and without hooks.
new_clone() {
  new_repo "$1"
  rm "$repo"/.git/hooks/pre-*
  cp "$root/.pre-commit-config.yaml" "$repo/"
  commit "hook config"
}
hook_files() { (cd "$repo/.git/hooks" && sha256sum pre-*); }
add_secret() { printf '%s\n' "$client_secret" >"$1/leak.txt" && git -C "$1" add leak.txt; }

(
  new_clone fresh
  git init -q --bare "$tmp/fresh.git"
  in_repo remote add origin "$tmp/fresh.git"
  expect "setup" 0 "hooks are installed" "$repo/scripts/setup-hooks.sh"
  # Hooks in the Git config would be ignored by an older Git that shares the clone.
  expect "the hooks are files" 0 "" grep -q "^exec scripts/prek.sh" "$repo/.git/hooks/pre-commit" "$repo/.git/hooks/pre-push"
  expect "no hooks in the Git config" 1 "" in_repo config --get-regexp '^hook\.'
  before=$(hook_files)
  expect "second run" 0 "hooks are installed" "$repo/scripts/setup-hooks.sh"
  expect "second run changes nothing" 0 "$before" hook_files
  expect "clean commit" 0 "" in_repo commit --allow-empty -m clean
  expect "clean push" 0 "" in_repo push origin main
  add_secret "$repo"
  blocked "commit with a secret" "leak.txt:1: secret found by rule" in_repo commit -m "$message_marker"
  blocked "SKIP doesn't turn the hook off" "leak.txt:1: secret" \
    env SKIP=secrets-staged PREK_SKIP=secrets-staged git -C "$repo" commit -m "$message_marker"
  blocked "another home directory" "leak.txt:1: secret" env HOME="$tmp/other-home" git -C "$repo" commit -m "$message_marker"
  mkdir "$repo/sub"
  blocked "commit from a subfolder" "leak.txt:1: secret" git -C "$repo/sub" commit -m "$message_marker"
  commit "$message_marker"
  blocked "push with a secret" "commit $(short HEAD), leak.txt:1: secret" in_repo push origin main
  blocked "SKIP doesn't turn the push hook off" "leak.txt:1: secret" env SKIP=secrets-push git -C "$repo" push origin main
  finish
) &
pids=($!)

(
  new_clone existing
  printf '#!/bin/sh\necho "old hook ran" >&2\n' >"$repo/.git/hooks/pre-commit"
  chmod +x "$repo/.git/hooks/pre-commit"
  expect "setup with an existing hook" 0 "" "$repo/scripts/setup-hooks.sh"
  expect "second setup" 0 "" "$repo/scripts/setup-hooks.sh"
  expect "the existing hook still runs" 0 "old hook ran" in_repo commit --allow-empty -m x
  add_secret "$repo"
  blocked "the new hook runs too" "leak.txt:1: secret" in_repo commit -m "$message_marker"

  new_clone main-worktree
  in_repo worktree add -q "$tmp/linked" -b linked
  expect "setup from a linked worktree" 0 "" "$tmp/linked/scripts/setup-hooks.sh"
  add_secret "$repo"
  blocked "the main worktree is covered" "leak.txt:1: secret" in_repo commit -m "$message_marker"
  add_secret "$tmp/linked"
  blocked "the linked worktree is covered" "leak.txt:1: secret" git -C "$tmp/linked" commit -m "$message_marker"

  new_clone elsewhere
  mkdir "$tmp/shared-hooks"
  in_repo config core.hooksPath "$tmp/shared-hooks"
  expect "core.hooksPath is set" 1 "core.hooksPath is set" "$repo/scripts/setup-hooks.sh"
  expect "that folder is unchanged" 0 "" test -z "$(ls -A "$tmp/shared-hooks")"
  expect "wrong option" 2 "usage" "$repo/scripts/setup-hooks.sh" --other
  finish
) &
pids+=($!)

(
  new_clone source
  template="$tmp/my template"
  expect "create a template" 0 "git config --global init.templateDir" "$repo/scripts/setup-hooks.sh" --template "$template"
  expect "create it again" 0 "" "$repo/scripts/setup-hooks.sh" --template "$template"
  expect "the global Git config is unchanged" 0 "" test ! -s "$GIT_CONFIG_GLOBAL"
  git -c init.templateDir="$template" clone -q "$repo" "$tmp/clone"
  expect "clean commit in a new clone" 0 "" git -C "$tmp/clone" commit --allow-empty -m clean
  add_secret "$tmp/clone"
  blocked "secret in a new clone" "leak.txt:1: secret" git -C "$tmp/clone" commit -m "$message_marker"
  repo=$tmp/clone
  expect "normal setup in that clone" 0 "" "$repo/scripts/setup-hooks.sh"
  blocked "still blocked after setup" "leak.txt:1: secret" in_repo commit -m "$message_marker"
  git -c init.templateDir="$template" init -q "$tmp/unrelated"
  add_secret "$tmp/unrelated"
  expect "unrelated repo" 0 "" git -C "$tmp/unrelated" commit -m x
  finish
) &
pids+=($!)

for pid in "${pids[@]}"; do
  wait "$pid" || failures=$((failures + 1))
done
finish
