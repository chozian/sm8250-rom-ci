# shellcheck shell=bash
# Helpers for the secret scan tests. Every case gets its own throwaway repo.
# Fake secrets are created at run time, so that no file in this repo contains one.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# Keep the real download cache, but nothing else from the home directory.
export XDG_CACHE_HOME=${XDG_CACHE_HOME:-$HOME/.cache}
# set_home NAME   Gives a case its own home directory, and so its own private word list.
set_home() {
  export HOME=$tmp/home-$1
  mkdir -p "$HOME"
  # shellcheck disable=SC2034 # used by the scripts that source this file
  words_file=$HOME/.config/sm8250-rom-ci/private-words.txt
}
set_home default
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE PRE_COMMIT_REMOTE_NAME PRE_COMMIT_FROM_REF PRE_COMMIT_TO_REF
export GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=Tester GIT_COMMITTER_NAME=Tester
export GIT_AUTHOR_EMAIL=tester@mail.invalid GIT_COMMITTER_EMAIL=tester@mail.invalid

random_hex() { head -c 64 /dev/urandom | sha256sum | cut -c "1-$1"; }
client_secret=idcscs-$(random_hex 8)-$(random_hex 4)-$(random_hex 4)-$(random_hex 4)-$(random_hex 12)
# shellcheck disable=SC2034 # used by the scripts that source this file
user_ocid=ocid1.user.oc1..$(random_hex 60)
# shellcheck disable=SC2034
tenancy_ocid=ocid1.tenancy.oc1..$(random_hex 60)
key_body=$(random_hex 64)
# shellcheck disable=SC2034
private_key=$(printf -- '-----BEGIN %s KEY-----\n%s\n%s\n-----END %s KEY-----' PRIVATE "$key_body" "$key_body" PRIVATE)
word=Zanzibar-$(random_hex 6)
message_marker=message-marker

# new_repo NAME   Creates $repo with the scan scripts, and hooks that call them.
new_repo() {
  set_home "$1"
  repo=$tmp/$1
  mkdir -p "$repo"
  git -C "$repo" init -q -b main
  cp -R "$root/scripts" "$root/.betterleaks.toml" "$repo/"
  # These hooks set the variables that prek sets, so these tests don't need prek.
  printf '#!/bin/sh\nexec scripts/scan-secrets.sh staged\n' >"$repo/.git/hooks/pre-commit"
  cat >"$repo/.git/hooks/pre-push" <<'EOF'
#!/bin/sh
read -r _ to _ _
[ -n "$NO_TO_REF" ] || export PRE_COMMIT_TO_REF="$to"
export PRE_COMMIT_REMOTE_NAME="$1"
exec scripts/scan-secrets.sh push </dev/null
EOF
  chmod +x "$repo"/.git/hooks/pre-*
  commit "first commit"
}
# commit MESSAGE   Commits everything without the hook, to set up a case.
commit() {
  git -C "$repo" add -A -f
  git -C "$repo" commit -q --no-verify --allow-empty -m "$1"
}
in_repo() { git -C "$repo" "$@"; }
short() { git -C "$repo" rev-parse "$1" | cut -c 1-12; }

no_private_data() {
  local value
  for value in "$client_secret" "$user_ocid" "$tenancy_ocid" "$key_body" "$word" \
    "$GIT_AUTHOR_EMAIL" "$message_marker"; do
    if grep -qiF -e "$value" <<<"$output"; then
      echo "FAIL $1: private data was printed"
      failures=$((failures + 1))
    fi
  done
}
# blocked NAME WANTED_OUTPUT COMMAND...   Any failure exit code counts, because git picks its own.
blocked() {
  local name=$1 text=$2
  shift 2
  expect "$name" 0 "$text" fails "$@"
  no_private_data "$name"
}
fails() { if "$@"; then return 1; fi; }
