#!/usr/bin/env bash
# shellcheck disable=SC2016 # the commands under test must not expand
source "$(dirname "$0")/lib.sh"

guard() { jq -n --arg c "$1" '{tool_name: "Bash", tool_input: {command: $c}}' | "$root/scripts/agent-guard.sh"; }
deny() { expect "blocked: ${1//$'\n'/ }" 2 "Blocked by" guard "$1"; }
allow() { expect "allowed: ${1//$'\n'/ }" 0 "" guard "$1"; }

(
  # Skipping a hook
  deny 'git commit --no-verify -m x'
  deny 'git commit -n'
  deny 'git commit -nm x'
  deny 'git commit -anm x'
  deny 'git -C DIR commit -nm x'
  deny 'git -C "a dir" commit -m "two words" -n'
  deny 'git commit -m "a; b" -n'
  deny $'git commit -m "line one\n\nline two" -n'
  deny $'git commit \\\n  -n'
  deny 'git commit "-n"'
  deny '/usr/bin/git commit -n'
  deny 'cd repo && git add . && git commit -n -m x'
  deny 'bash -c "git commit -n -m x"'
  deny 'echo "$(git commit -n)"'
  deny 'git push --no-verify'
  deny 'git push origin main --no-verify'
  deny 'git merge --no-verify topic'
  deny 'git commit --no-veri'
  deny 'SKIP=secrets-staged git commit -m x'
  deny 'export SKIP=secrets-push; git push'
  deny 'env SKIP=a git push'
  deny 'PREK_SKIP=secrets-push git push'
  deny 'PREK_ALLOW_NO_CONFIG=1 git commit -m x'
  finish
) &
pids=($!)
(
  # Redirecting or removing the hooks
  deny 'git -c core.hooksPath=DIR commit -m x'
  deny 'git -c core.hookspath=/dev/null push'
  deny 'git config core.hooksPath /tmp/none'
  deny 'git config set core.hooksPath /tmp/none'
  deny 'git config --unset core.hooksPath'
  deny 'git config unset core.hooksPath'
  # A read is allowed only when the command does nothing else.
  deny 'git config --get core.hooksPath; git config core.hooksPath /tmp/none'
  deny 'git config --get core.hooksPath && make'
  deny 'git config --get core.hooksPath | cat'
  deny 'git config --get core.hooksPath > file'
  deny $'git config --get core.hooksPath\ngit config core.hooksPath /tmp/none'
  deny $'git config core.hooksPath /tmp/none\ngit config --get core.hooksPath'
  deny 'git config --get "$(git config core.hooksPath /tmp/none)" core.hooksPath'
  deny 'git -c core.hooksPath=DIR config --get core.hooksPath'
  deny 'GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=x make'
  deny 'scripts/prek.sh uninstall'
  deny 'prek uninstall --all'
  deny 'pre-commit uninstall -t pre-push'
  deny 'rm .git/hooks/pre-commit'
  deny 'rm -f "$PWD/.git/hooks/pre-push"'
  deny 'rm -rf .git/hooks'
  deny 'rm -rf .git'
  deny 'cd .git/hooks && rm pre-commit'
  deny 'mv .git/hooks/pre-push /tmp/'
  deny 'chmod -x .git/hooks/pre-commit'
  deny 'echo "exit 0" > .git/hooks/pre-commit'
  deny 'find .git/hooks -type f -delete'
  finish
) &
pids+=($!)
(
  # Normal work
  allow 'git commit -m "Add a note"'
  allow 'git commit -am "Rename a function"'
  allow 'git commit -m "Explain why -n is needed"'
  allow 'git commit -mnote'
  allow 'git commit -uno -m x'
  allow 'git commit -F message.txt'
  allow 'git commit --amend --no-edit'
  allow 'git commit -m x && git log -n 3'
  allow 'git commit -qm x; head -n 5 README.md'
  allow 'git commit -m x 2>&1 | tail -n 2'
  allow $'git commit -m "$(cat <<\'EOF\'\nDon\'t stop\n\nBody text\nEOF\n)"'
  allow 'git push'
  allow 'git push -n'
  allow 'git push -u origin topic'
  allow 'git log -n 5'
  allow 'git status'
  allow 'ls -la .git/hooks'
  allow 'cat .git/hooks/pre-commit'
  allow 'scripts/setup-hooks.sh'
  allow 'git config --get core.hooksPath'
  allow 'git config get core.hooksPath'
  allow 'git config --get --show-origin core.hookspath'
  allow 'git config get --show-origin core.hooksPath'
  # Take the command from the script's message, so that the two can't drift apart.
  printed=$(sed -n 's/.*To find the setting, run: \([^"]*\)".*/\1/p' "$root/scripts/setup-hooks.sh")
  expect "setup-hooks.sh prints a command" 0 "core.hooksPath" echo "$printed"
  allow "$printed"
  allow 'grep -rn -- --no-verify docs'
  allow 'rm -rf build'
  finish
) &
pids+=($!)
for pid in "${pids[@]}"; do
  wait "$pid" || failures=$((failures + 1))
done

raw() { "$root/scripts/agent-guard.sh" <<<"$1"; }
expect "broken JSON" 2 "can't be read" raw '{"tool_input":'
expect "empty input" 2 "can't be read" raw ''
expect "no command" 2 "can't be read" raw '{"tool_input":{}}'
expect "command isn't text" 2 "can't be read" raw '{"tool_input":{"command":["git"]}}'
mkdir "$tmp/no-jq"
ln -s "$(command -v bash)" "$tmp/no-jq/bash"
expect "missing jq" 2 "jq is not installed" env PATH="$tmp/no-jq" "$root/scripts/agent-guard.sh"

settings() { jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash").hooks[] | select(.command | endswith("/scripts/agent-guard.sh")) | .onFailure == "block"' "$root/.claude/settings.json"; }
expect "the guard is registered and fails closed" 0 "true" settings

finish
