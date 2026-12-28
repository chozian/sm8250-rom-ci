#!/usr/bin/env bash
# Scan for secrets, private words and unsafe files. Any problem blocks, including a failed scan.
# Usage: scan-secrets.sh staged    content about to be committed (pre-commit hook)
#        scan-secrets.sh push      every commit that the remote doesn't have (pre-push hook)
#        scan-secrets.sh history   every commit reachable from HEAD (lint)
#        scan-secrets.sh state     the stored state: terraform state pull | scan-secrets.sh state
# Exit codes: 0 clean, 1 something was found, 2 the scan could not be completed.
# Output never contains a secret, a private word, an email address or a commit message.
set -euo pipefail

mode=${1:-}
rules=.betterleaks.toml
words_file=$HOME/.config/sm8250-rom-ci/private-words.txt
max_bytes=$((1024 * 1024))

cd "$(dirname "$0")/.."
repo=$PWD
source scripts/forbidden-files.sh

work=$(mktemp -d)
finished=0
on_exit() {
  rm -rf "$work"
  [[ $finished -eq 1 ]] && return
  echo "secrets: blocked, because the scan could not be completed. This doesn't mean that a secret was found." >&2
  exit 2
}
trap on_exit EXIT

die() { echo "secrets: error: $1" >&2; exit 2; }
found=0
report() { echo "secrets: $1" >&2; found=1; }
# Control characters in a file name could garble the terminal.
clean() { printf '%s' "${1//[[:cntrl:]]/?}"; }

# scan LABEL DIR SCANNER_ARGS...   Runs in DIR. Writes the findings, without the secrets, to $work/LABEL.json.
scan() {
  local label=$1 dir=$2 status=0
  shift 2
  (cd "$dir" && exec "$work/bin/betterleaks" "$@" --config "$repo/$rules" --gitleaks-ignore-path "$repo" \
    --ignore-gitleaks-allow --redact --exit-code 3 --no-banner --no-color \
    --report-format json --report-path "$work/$label.json") >"$work/$label.log" 2>&1 || status=$?
  case $status in
    0) echo '[]' >"$work/$label.json" ;;
    3)
      jq -e 'type == "array" and length > 0' "$work/$label.json" >/dev/null 2>&1 ||
        die "betterleaks reported a problem but wrote no readable report"
      ;;
    *)
      # The log's error lines name the cause. Its other lines may hold private data.
      # It colors config errors even with --no-color, so remove the color codes first.
      sed 's/\x1b\[[0-9;]*m//g' "$work/$label.log" | grep -E ' (ERR|FTL) ' >&2 || true
      die "betterleaks failed with exit code $status"
      ;;
  esac
}

prepare_scanner() {
  scripts/fetch-tools.sh "$work/bin" betterleaks </dev/null || die "the pinned scanner betterleaks is not available"
  [[ -s $rules ]] || die "the rules file $rules is missing or empty"
  # With no rules, betterleaks reports a clean result. So check first that the default rules
  # and the Oracle rules both work. The fake values are put together here, so that no file has them.
  local dashes=----- body
  mkdir "$work/canary"
  body=$(printf 'canary %s' {1..40} | sha256sum | cut -d' ' -f1)
  printf '%sBEGIN PRIVATE KEY%s\n%s\n%s\n%sEND PRIVATE KEY%s\n' "$dashes" "$dashes" "$body" "$body" "$dashes" "$dashes" \
    >"$work/canary/key"
  printf 'idcscs-%s-%s-%s-%s-%s\n' "${body:0:8}" "${body:8:4}" "${body:12:4}" "${body:16:4}" "${body:20:12}" \
    >"$work/canary/oracle"
  scan canary "$work" dir canary
  jq -e 'map(.RuleID) | index("private-key") and index("oci-idcs-client-secret")' "$work/canary.json" >/dev/null ||
    die "the rules in $rules don't find known test values, so they are invalid or incomplete"
}

# Copy the usable entries to $work/words. git grep and grep read them from there,
# so they never appear on a command line. An empty line would match everything.
prepare_words() {
  local line number=0
  local dir=${words_file%/*}
  [[ ! -d $dir || -x $dir ]] || die "the folder of the private word list, $dir, can't be read"
  [[ -e $words_file || -L $words_file ]] || return 0
  [[ -f $words_file && -r $words_file ]] || die "the private word list $words_file can't be read"
  while IFS= read -r line || [[ -n $line ]]; do
    number=$((number + 1))
    line=${line#"${line%%[![:space:]]*}"}
    line=${line%"${line##*[![:space:]]}"}
    [[ -z $line || $line == \#* ]] && continue
    [[ ${#line} -ge 4 ]] || die "line $number of $words_file is shorter than 4 characters"
    printf '%s\n' "$line" >>"$work/words"
  done <"$words_file"
}

# read_report LABEL JQ_FIELDS   Writes the findings as lines to $work/findings.
read_report() {
  jq -r ".[] | [$2] | @tsv" "$work/$1.json" >"$work/findings" || die "the scanner's report could not be read"
}

# report_leaks LABEL   One line for each finding: commit, file, line and rule.
report_leaks() {
  local commit file line rule where
  read_report "$1" '(.Commit | if . == "" or . == null then "-" else . end), .File, .StartLine, .RuleID'
  while IFS=$'\t' read -r commit file line rule; do
    where="$(clean "$file"):$line"
    [[ $commit == - ]] || where="commit ${commit:0:12}, $where"
    report "$where: secret found by rule $rule"
  done <"$work/findings"
}

# check_blobs COMMIT_OR_EMPTY PREFIX   Checks the files in the arrays paths and blobs:
# their names, sizes and private words. No commit means the staged content.
check_blobs() {
  local commit=$1 prefix=$2 i size status
  [[ ${#paths[@]} -gt 0 ]] || return 0
  for i in "${!paths[@]}"; do
    ! is_forbidden_file "${paths[$i]}" ||
      report "$prefix$(clean "${paths[$i]}"): state files, keys and keystores are not allowed"
  done
  printf '%s\n' "${blobs[@]}" | git cat-file --batch-check='%(objecttype) %(objectsize)' >"$work/sizes"
  i=0
  while read -r status size; do
    # A submodule entry has no object here, so it has no size.
    if [[ $status == blob && $size -gt $max_bytes ]]; then
      report "$prefix$(clean "${paths[$i]}"): larger than the limit of 1 MiB"
    fi
    i=$((i + 1))
  done <"$work/sizes"

  [[ -s $work/words ]] || return 0
  local target=(--cached) match
  [[ -z $commit ]] || target=("$commit")
  for ((i = 0; i < ${#paths[@]}; i += 500)); do
    status=0
    git --literal-pathspecs grep --no-color --no-recurse-submodules -Filz -f "$work/words" "${target[@]}" \
      -- "${paths[@]:i:500}" >"$work/matches" 2>/dev/null || status=$?
    [[ $status -le 1 ]] || die "the search for private words failed"
    while IFS= read -r -d '' match; do
      [[ -z $commit ]] || match=${match#"$commit:"}
      report "$prefix$(clean "$match"): contains an entry from the private word list"
    done <"$work/matches"
  done
}

# Read raw diff entries, and check the files of each commit together.
check_raw() {
  local token commit='' prefix='' fields
  paths=() blobs=()
  while IFS= read -r -d '' token; do
    if [[ $token == :* ]]; then
      read -ra fields <<<"$token"
      IFS= read -r -d '' token || die "the list of changed files is incomplete"
      paths+=("$token") blobs+=("${fields[3]}")
    else
      check_blobs "$commit" "$prefix"
      commit=${token//$'\n'/}
      prefix="commit ${commit:0:12}, "
      paths=() blobs=()
    fi
  done <"$work/raw"
  check_blobs "$commit" "$prefix"
}

# scan_commits REV_ARGS...   Scans the content and messages of the commits.
scan_commits() {
  local entry commit file line rule status=0
  git rev-list "$@" >"$work/commits"
  count=$(wc -l <"$work/commits")
  [[ $count -gt 0 ]] || return 0
  scan content "$repo" git --log-opts "--diff-merges=first-parent $*" .
  report_leaks content

  mkdir "$work/messages"
  git -c log.showSignature=false log -z --format='%H%n%B' --no-patch "$@" >"$work/log"
  while IFS= read -r -d '' entry; do
    printf '%s\n' "${entry#*$'\n'}" >"$work/messages/${entry%%$'\n'*}"
  done <"$work/log"
  # The relative path gives each finding a fixed fingerprint, for .betterleaksignore.
  scan messages "$work" dir messages
  read_report messages '.File, .RuleID'
  while IFS=$'\t' read -r file rule; do
    commit=${file##*/}
    report "commit ${commit:0:12}, commit message: secret found by rule $rule"
  done <"$work/findings"

  [[ -s $work/words ]] || return 0
  grep -rFil -f "$work/words" "$work/messages" >"$work/matches" || status=$?
  [[ $status -le 1 ]] || die "the search for private words failed"
  while IFS= read -r line; do
    commit=${line##*/}
    report "commit ${commit:0:12}, commit message: contains an entry from the private word list"
  done <"$work/matches"
}

scan_staged() {
  local base=HEAD
  git rev-parse -q --verify HEAD >/dev/null || base=$(git hash-object -t tree /dev/null)
  scan content "$repo" git --staged .
  report_leaks content
  git diff-index --cached --raw -z --no-renames --diff-filter=d "$base" -- >"$work/raw"
  check_raw
}

scan_push() {
  local remote=${PRE_COMMIT_REMOTE_NAME:-} revs=() ref
  # prek reports only one branch of a push, so scan every local branch and tag.
  # HEAD covers a detached HEAD, which pre-commit doesn't report on a first push.
  for ref in "${PRE_COMMIT_TO_REF:-}" HEAD; do
    if [[ -n $ref && $ref != *[!0]* ]]; then continue; fi # all zeros: a deleted branch
    ! ref=$(git rev-parse -q --verify "$ref^{commit}") || revs+=("$ref")
  done
  revs+=(--branches --tags)
  # A push to a URL has no known commits to leave out, so everything is scanned.
  if [[ $remote =~ ^[A-Za-z0-9._/-]+$ ]]; then
    revs+=(--not "--remotes=$remote")
  fi
  scan_commits "${revs[@]}"
  if [[ $count -gt 0 ]]; then
    git diff-tree --stdin -r --root --raw -z --no-renames --diff-merges=first-parent --diff-filter=d \
      <"$work/commits" >"$work/raw"
    check_raw
  fi
}

# Only memory and pipes may hold the state, so don't use <<< with it: Bash can write that to a file.
read_state() {
  [[ ! -t 0 ]] || die "no state was given. Run: terraform state pull | scripts/scan-secrets.sh state"
  state=$(cat)
  printf '%s' "$state" |
    jq -es 'length == 1 and (.[0] | type == "object" and has("version") and (.resources | type == "array"))' \
      >/dev/null 2>&1 || die "the input is empty or isn't a Terraform state"
}

scan_state() {
  local line rule
  # Every state contains the OCID of the tenancy. It is private, but not a secret.
  printf '%s' "$state" | scan state "$repo" stdin --disable-rule oci-tenancy-or-user-ocid
  read_report state '.StartLine, .RuleID'
  while IFS=$'\t' read -r line rule; do
    report "state, line $line: secret found by rule $rule"
  done <"$work/findings"
}

case $mode in
  staged | push | history | state) ;;
  *)
    finished=1
    echo "usage: scan-secrets.sh staged|push|history|state" >&2
    exit 2
    ;;
esac
if [[ $mode == history && $(git rev-parse --is-shallow-repository) != false ]]; then
  die "this clone doesn't have the full history. Run: git fetch --unshallow"
fi
[[ $mode != state ]] || read_state
exec </dev/null
prepare_scanner
: >"$work/words"
# lint must give the same result everywhere, so it ignores the private list. A state holds private
# values, such as the alert address, by design.
[[ $mode == history || $mode == state ]] || prepare_words

count=0
case $mode in
  staged) scan_staged ;;
  push) scan_push ;;
  history)
    scan_commits HEAD
    [[ $count -gt 0 ]] || die "there are no commits to scan"
    ;;
  state) scan_state ;;
esac

finished=1
if [[ $mode == state ]]; then
  if [[ $found -eq 1 ]]; then
    echo "secrets: the stored state contains a secret. See docs/oracle-tenancy.md for what to do next." >&2
    exit 1
  fi
  echo "no secrets in the state"
  exit 0
fi
if [[ $found -eq 1 ]]; then
  echo "secrets: blocked. See docs/secrets.md for what to do next." >&2
  if [[ $mode == push ]]; then
    echo "secrets: all local branches and tags are scanned, so the commit may be on another branch than the one you push." >&2
  fi
  exit 1
fi
[[ $mode == staged ]] || echo "no secrets in $count commits"
