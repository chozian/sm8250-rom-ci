#!/usr/bin/env bash
# A scan that can't be completed must block, and must not claim that a secret was found.
source "$(dirname "$0")/scan-lib.sh"

new_repo failures
in_repo remote add origin "$tmp/nowhere"
cp "$repo/scripts/tools.lock" "$tmp/tools.lock"
cp "$repo/.betterleaks.toml" "$tmp/rules.toml"

modes=(staged push)
# incomplete NAME WANTED_OUTPUT   Checks the scan modes in $modes, then restores the files.
incomplete() {
  local mode
  for mode in "${modes[@]}"; do
    expect "$1 ($mode)" 2 "$2" "$repo/scripts/scan-secrets.sh" "$mode"
    if [[ $output == *"secret found"* || $output != *"could not be completed"* ]]; then
      echo "FAIL $1 ($mode): misleading message"
      failures=$((failures + 1))
    fi
    no_private_data "$1 ($mode)"
  done
  cp "$tmp/tools.lock" "$repo/scripts/tools.lock"
  cp "$tmp/rules.toml" "$repo/.betterleaks.toml"
}
# use_scanner SCRIPT_BODY   Pins a fake scanner.
use_scanner() {
  printf '#!/bin/bash\n%s\n' "$1" >"$tmp/betterleaks"
  echo "betterleaks 0 $(sha256sum "$tmp/betterleaks" | cut -d' ' -f1) file://$tmp/betterleaks" >"$repo/scripts/tools.lock"
}

echo "betterleaks 0 $(random_hex 64) file://$tmp/missing" >"$repo/scripts/tools.lock"
incomplete "scanner can't be downloaded" "could not download betterleaks"
use_scanner "exit 0"
sed -i "s/ [0-9a-f]\{64\} / $(random_hex 64) /" "$repo/scripts/tools.lock"
incomplete "wrong hash" "SHA-256 mismatch for betterleaks"
: >"$repo/scripts/tools.lock"
incomplete "scanner isn't pinned" "betterleaks is not in"

rm "$repo/.betterleaks.toml"
incomplete "missing rules" "rules file .betterleaks.toml is missing"
echo '[[broken' >"$repo/.betterleaks.toml"
incomplete "invalid rules" "unable to load config"
echo 'title = "no rules"' >"$repo/.betterleaks.toml"
incomplete "no rules" "invalid or incomplete"
sed -i 's/^useDefault = true/useDefault = false/' "$repo/.betterleaks.toml"
incomplete "no default rules" "invalid or incomplete"
sed '/^\[\[rules/,$d' "$tmp/rules.toml" >"$repo/.betterleaks.toml"
incomplete "no Oracle rules" "invalid or incomplete"

# The fake scanners behave until the test values are checked, then fail during the real scan.
# shellcheck disable=SC2016 # these variables belong to the fake scanner
real='for a in "$@"; do [[ $p == --report-path ]] && report=$a; p=$a; done
if [[ $1 == dir && $2 == canary ]]; then echo "[{\"RuleID\":\"private-key\"},{\"RuleID\":\"oci-idcs-client-secret\"}]" >"$report"; exit 3; fi'
use_scanner "$real
echo '1:00AM INF $client_secret'; exit 1"
incomplete "scanner stops with an error" "betterleaks failed with exit code 1"
use_scanner "$real
kill -9 \$\$"
incomplete "scanner is killed" "betterleaks failed with exit code 137"
use_scanner "$real
exit 3"
incomplete "scanner writes no report" "wrote no readable report"

mkdir -p "$words_file"
incomplete "word list is a folder" "can't be read"
rmdir "$words_file"
if [[ $EUID -ne 0 ]]; then
  echo "$word" >"$words_file"
  chmod 000 "$words_file"
  incomplete "unreadable word list" "can't be read"
  rm -f "$words_file"
fi
printf '# comment\n%s\nqzj\n' "$word" >"$words_file"
incomplete "short entry" "line 3 of"
if [[ $output == *qzj* ]]; then
  echo "FAIL the short entry was printed"
  failures=$((failures + 1))
fi

# The real scanner reads the newer commits, then stops at an older one that can't be read.
# missing_object KIND REVISION WANTED_OUTPUT
missing_object() {
  local object
  new_repo "missing-$1"
  in_repo remote add origin "$tmp/nowhere"
  mkdir "$repo/folder"
  echo old >"$repo/folder/note.txt"
  commit "$message_marker old"
  echo new >"$repo/folder/note.txt"
  commit "$message_marker new"
  object=$(in_repo rev-parse "$2")
  rm -f "$repo/.git/objects/${object:0:2}/${object:2}"
  incomplete "missing $1 in an older commit" "$3"
}
modes=(push history)
missing_object file HEAD~1:folder/note.txt "betterleaks failed with exit code"
missing_object folder HEAD~1:folder "betterleaks failed with exit code"
missing_object commit HEAD~1 "Could not read"

finish
