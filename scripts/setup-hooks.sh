#!/usr/bin/env bash
# Install the Git hooks that scan commits and pushes for secrets. Safe to run again.
# Usage: setup-hooks.sh                  install the hooks in this clone
#        setup-hooks.sh --template DIR   create a Git template, for the hooks in new clones
set -euo pipefail

usage() { echo "usage: setup-hooks.sh [--template DIR]" >&2; exit 2; }

template=
case $# in
  0) ;;
  2) [[ $1 == --template && -n $2 ]] || usage; template=$(realpath -m -- "$2") ;;
  *) usage ;;
esac
cd "$(dirname "$0")/.."

if [[ -n $template ]]; then
  scripts/prek.sh --quiet util init-template-dir --no-allow-missing-config \
    --hook-command scripts/prek.sh -t pre-commit -t pre-push "$template"
  # The template is used for every new clone, so do nothing in other repos.
  guard='[ -x scripts/prek.sh ] || exit 0'
  for hook in pre-commit pre-push; do
    file=$template/hooks/$hook
    grep -qxF "$guard" "$file" || sed -i "s:^exec scripts/prek\.sh :$guard\n&:" "$file"
    grep -qxF "$guard" "$file" || { echo "error: could not add the check for other repos to $file" >&2; exit 1; }
  done
  echo "Created a Git template in $template. To use it for every new clone, run:"
  printf '  git config --global init.templateDir %q\n' "$template"
  exit 0
fi

if hooks_path=$(git config --get core.hooksPath); then
  echo "error: core.hooksPath is set to '$hooks_path', and other repos may use that folder." >&2
  echo "Nothing was changed. To find the setting, run: git config --show-origin --get core.hooksPath" >&2
  exit 1
fi
# The relative path also works in a sandbox that shares this clone but has another home directory.
# With a new Git, prek would put the hooks in the Git config, which an older Git in that sandbox
# ignores. --git-dir makes it write hook files, which every version runs.
git_dir=$(git rev-parse --path-format=absolute --git-common-dir)
scripts/prek.sh --quiet install --hook-command scripts/prek.sh --git-dir "$git_dir"
for hook in pre-commit pre-push; do
  if ! grep -qs '^exec scripts/prek\.sh ' "$git_dir/hooks/$hook"; then
    echo "error: the $hook hook was not installed in $git_dir/hooks" >&2
    exit 1
  fi
done
echo "The pre-commit and pre-push hooks are installed."
