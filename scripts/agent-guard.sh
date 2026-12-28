#!/usr/bin/env bash
# Claude Code runs this before every shell command of an agent (see .claude/settings.json).
# It blocks commands that skip, redirect or remove the Git hooks.
# This is a guardrail against accidents. It matches text, so an agent can still hide a command.
# Input: the tool call as JSON on standard input. Exit codes: 0 allowed, 2 blocked.
set -uo pipefail

block() {
  echo "Blocked by scripts/agent-guard.sh: $1" >&2
  exit 2
}
command -v jq >/dev/null || block "jq is not installed, so the command can't be checked."

# shellcheck disable=SC2016 # $variables below belong to jq
rules='
  # A quoted text that contains spaces, or a quoted single word, or an escaped character.
  def quoted: "(?<q>\\\\.|\"(?:\\\\.|[^\"\\\\])*\"|\u0027[^\u0027]*\u0027)";

  # The words of each simple command. A quoted text with spaces becomes the word QUOTED.
  def simple_commands:
    gsub("\\\\\n"; " ")
    | gsub(quoted; .q | if test("^[\"\u0027]") | not then .[1:]
                        elif test("\\s") then "QUOTED" else .[1:-1] end)
    | gsub("[0-9]*[<>]&[0-9-]*|&>"; " ")
    | [splits("[;&|()`{}\n]+") | [splits("\\s+") | select(. != "")]];

  # The words after `git` and its own options: the subcommand and its arguments.
  def skip_git_options:
    if length == 0 then .
    elif .[0] | IN("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--config-env") then .[2:] | skip_git_options
    elif .[0] | startswith("-") then .[1:] | skip_git_options
    else . end;

  # -n alone or in a group such as -anm. After m, F, C, c, t, S or u, the rest is a value.
  def skips_commit_hook:
    any(simple_commands[];
      . as $words
      | any(range(length) | select($words[.] | test("^(.*/)?git$"));
          $words[. + 1:] | skip_git_options
          | .[0] == "commit" and any(.[1:][]; test("^-[^-mFCctSu]*n"))));

  # Check the command, then each quoted text in it, because `bash -c "..."` runs one.
  def texts: ., ([match(quoted; "g").string | select(test("^[\"\u0027]")) | .[1:-1] | select(test("\\s"))][] | texts);

  # Only reads core.hooksPath, as setup-hooks.sh suggests, and does nothing else.
  # \A and \z match the whole command, because ^ and $ also match at a line break.
  def reads_hooks_path:
    test("\\Agit[ \t]+config[ \t]+(--show-origin[ \t]+--get|--get([ \t]+--show-origin)?|get([ \t]+--show-origin)?)[ \t]+core\\.hookspath\\s*\\z"; "i");

  .tool_input.command
  | if type != "string" then error("no command") else . end
  | gsub("[\"\u0027\\\\]"; "") as $flat
  | ($flat | test("(^|[^\\w.-])git([^\\w.-]|$)")) as $git
  | if $git and ($flat | test("--no-veri"))
      then "--no-verify skips the Git hooks."
    elif any(texts; skips_commit_hook)
      then "git commit -n skips the Git hooks."
    elif $flat | test("(^|[^\\w])(PREK_ALLOW_NO_CONFIG|PRE_COMMIT_ALLOW_NO_CONFIG|PREK_SKIP)=")
      then "this variable turns the Git hooks off."
    elif ($git or ($flat | test("(^|[^\\w])export\\s"))) and ($flat | test("(^|[^\\w])SKIP="))
      then "SKIP turns the Git hooks off."
    elif ($git or ($flat | test("GIT_CONFIG"))) and ($flat | test("core\\.hookspath"; "i")) and (reads_hooks_path | not)
      then "core.hooksPath redirects the Git hooks."
    elif $flat | test("(prek|prek\\.sh|pre-commit|pre_commit)\\s([^;&|\n]*\\s)?uninstall")
      then "this removes the Git hooks."
    elif ($flat | test("\\.git/hooks|hooks/pre-(commit|push)|(^|\\s)(\\./)?\\.git/?(\\s|[;&|)]|$)"))
         and ($flat | test("(^|[^\\w.-])(rm|unlink|mv|cp|ln|install|tee|truncate|shred|chmod|sed\\s+(-\\S+\\s+)*-i\\S*|find\\s[^;&|]*-delete)(\\s|$)|>\\s*\\S*hooks/"))
      then "this changes or removes the Git hook files."
    else "" end'

problem=$(jq -er "$rules" 2>/dev/null) || block "the command can't be read, so it can't be checked."
[[ -z $problem ]] || block "$problem The hooks keep secrets out of this public repo, so fix the cause instead. See docs/secrets.md. If the command only mentions this, for example in a commit message, use a file: git commit -F FILE."
