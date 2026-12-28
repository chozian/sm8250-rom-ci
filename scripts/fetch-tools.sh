#!/usr/bin/env bash
# Download the pinned tools, verify each SHA-256, and unpack them into a directory.
# Usage: fetch-tools.sh DEST_DIR [--lock FILE] [TOOL...]   (no names means all tools)
set -euo pipefail

dest=${1:?usage: fetch-tools.sh DEST_DIR [--lock FILE] [TOOL...]}
shift
lock=$(dirname "$0")/tools.lock
if [[ ${1:-} == --lock ]]; then
  lock=${2:?--lock needs a file}
  shift 2
fi
declare -A wanted=()
for name in "$@"; do wanted[$name]=1; done
all=$((${#wanted[@]} == 0))
cache=${XDG_CACHE_HOME:-$HOME/.cache}/sm8250-rom-ci

if [[ $(uname -sm) != "Linux x86_64" ]]; then
  echo "error: the pinned tools support only Linux x86_64" >&2
  exit 1
fi

fetch() {
  local name=$1 version=$2 sha=$3 url=$4
  local file=$cache/$name-$version-$sha part unpack
  if [[ ! -f $file ]]; then
    part=$(mktemp "$file.XXXXXX")
    if ! curl -fsSL --retry 3 --max-time 120 -o "$part" "$url"; then
      rm -f "$part"
      echo "error: could not download $name $version" >&2
      return 1
    fi
    mv "$part" "$file"
  fi
  # Verify on every run, so an altered cache is caught too.
  if ! echo "$sha  $file" | sha256sum --check --status; then
    rm -f "$file"
    echo "error: SHA-256 mismatch for $name $version" >&2
    return 1
  fi
  if [[ $url == *.tar.gz || $url == *.zip ]]; then
    unpack=$(mktemp -d "$dest/.unpack.XXXXXX")
    if [[ $url == *.zip ]]; then unzip -q "$file" -d "$unpack"; else tar -xzf "$file" -C "$unpack"; fi
    find "$unpack" -type f -name "$name" -exec install -m 0755 {} "$dest/$name" \;
    rm -rf "$unpack"
  else
    install -m 0755 "$file" "$dest/$name"
  fi
  [[ -x $dest/$name ]] || { echo "error: $name is missing from its archive" >&2; return 1; }
}

mkdir -p "$cache" "$dest"
pids=()
while read -r name version sha url; do
  [[ -z $name || $name == \#* ]] && continue
  [[ $all -eq 1 || -n ${wanted[$name]:-} ]] || continue
  unset "wanted[$name]"
  fetch "$name" "$version" "$sha" "$url" &
  pids+=($!)
done <"$lock"

failed=0
for name in "${!wanted[@]}"; do
  echo "error: $name is not in $lock" >&2
  failed=1
done
for pid in "${pids[@]}"; do
  wait "$pid" || failed=1
done
exit "$failed"
