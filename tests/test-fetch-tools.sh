#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
export XDG_CACHE_HOME=$tmp/cache

echo 'echo hello' >"$tmp/tool"
sha=$(sha256sum "$tmp/tool" | cut -d' ' -f1)

echo "tool 1 $sha file://$tmp/tool" >"$tmp/good.lock"
expect "matching hash" 0 "" "$root/scripts/fetch-tools.sh" "$tmp/good" "$tmp/good.lock"
expect "tool runs" 0 "hello" "$tmp/good/tool"

echo "tool 1 ${sha/[0-9]/x} file://$tmp/tool" >"$tmp/bad.lock"
expect "altered hash" 1 "SHA-256 mismatch for tool" "$root/scripts/fetch-tools.sh" "$tmp/bad" "$tmp/bad.lock"
expect "altered tool isn't installed" 1 "" test -e "$tmp/bad/tool"

echo tampered >>"$tmp/cache/sm8250-rom-ci/tool-1-$sha"
expect "altered cache" 1 "SHA-256 mismatch for tool" "$root/scripts/fetch-tools.sh" "$tmp/cached" "$tmp/good.lock"

finish
