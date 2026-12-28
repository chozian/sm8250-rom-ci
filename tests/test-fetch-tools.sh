#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
export XDG_CACHE_HOME=$tmp/cache

echo 'echo hello' >"$tmp/tool"
sha=$(sha256sum "$tmp/tool" | cut -d' ' -f1)

echo "tool 1 $sha file://$tmp/tool" >"$tmp/good.lock"
expect "matching hash" 0 "" "$root/scripts/fetch-tools.sh" "$tmp/good" --lock "$tmp/good.lock"
expect "tool runs" 0 "hello" "$tmp/good/tool"

echo "tool 1 ${sha/[0-9]/x} file://$tmp/tool" >"$tmp/bad.lock"
expect "altered hash" 1 "SHA-256 mismatch for tool" "$root/scripts/fetch-tools.sh" "$tmp/bad" --lock "$tmp/bad.lock"
expect "altered tool isn't installed" 1 "" test -e "$tmp/bad/tool"

echo tampered >>"$tmp/cache/sm8250-rom-ci/tool-1-$sha"
expect "altered cache" 1 "SHA-256 mismatch for tool" "$root/scripts/fetch-tools.sh" "$tmp/cached" --lock "$tmp/good.lock"

printf 'one 1 %s file://%s\ntwo 1 %s file://%s\n' "$sha" "$tmp/tool" "$sha" "$tmp/tool" >"$tmp/two.lock"
export XDG_CACHE_HOME=$tmp/cache2
expect "named tool" 0 "" "$root/scripts/fetch-tools.sh" "$tmp/named" --lock "$tmp/two.lock" two
expect "only the named tool is installed" 0 "two" ls "$tmp/named"
expect "the other tool isn't installed" 1 "" test -e "$tmp/named/one"
expect "no names means all tools" 0 "" "$root/scripts/fetch-tools.sh" "$tmp/all" --lock "$tmp/two.lock"
expect "both tools are installed" 0 "" test -x "$tmp/all/one" -a -x "$tmp/all/two"
expect "unknown name" 1 "three is not in" "$root/scripts/fetch-tools.sh" "$tmp/unknown" --lock "$tmp/two.lock" two three

# Zip files. Python makes them, because lint needs Python anyway.
# lock_zip NAME FILE...: pack the files into NAME.zip and write NAME.lock for the tool "tool".
lock_zip() {
  local name=$1
  shift
  (cd "$tmp" && python3 -m zipfile -c "$name.zip" "$@")
  sha=$(sha256sum "$tmp/$name.zip" | cut -d' ' -f1)
  echo "tool $name $sha file://$tmp/$name.zip" >"$tmp/$name.lock"
}
echo 'license' >"$tmp/LICENSE.txt"
lock_zip zipped tool LICENSE.txt
expect "tool in a zip" 0 "" "$root/scripts/fetch-tools.sh" "$tmp/zipped" --lock "$tmp/zipped.lock"
expect "tool from a zip runs" 0 "hello" "$tmp/zipped/tool"
expect "only the tool is installed" 0 "" test "$(ls -A "$tmp/zipped")" = tool

lock_zip altered tool
echo tampered >>"$tmp/altered.zip"
expect "altered zip" 1 "SHA-256 mismatch for tool" "$root/scripts/fetch-tools.sh" "$tmp/altered" --lock "$tmp/altered.lock"
expect "tool from an altered zip isn't installed" 1 "" test -e "$tmp/altered/tool"

lock_zip without LICENSE.txt
expect "zip without the tool" 1 "tool is missing from its archive" \
  "$root/scripts/fetch-tools.sh" "$tmp/without" --lock "$tmp/without.lock"

finish
