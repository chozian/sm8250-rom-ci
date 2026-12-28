#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"

# Each case gets its own throwaway git repo, so no bad file is ever committed here.
new_repo() {
  repo=$tmp/$1
  mkdir -p "$repo/.github/workflows"
  git -C "$repo" init -q
}
workflow() { cat >"$repo/.github/workflows/$1.yml"; }
policy() { "$root/scripts/check-policy.sh" "$repo"; }

new_repo good
workflow plain <<<'{on: [push, pull_request], permissions: {}, jobs: {a: {permissions: {contents: read}}}}'
workflow deploy <<<'{on: workflow_dispatch, permissions: {}, jobs: {a: {environment: release, permissions: {id-token: write}}}}'
expect "good workflows pass" 0 "" policy

# Use a PATH that has every tool the script needs except yq.
mkdir "$tmp/no-yq"
for tool in bash dirname git jq; do
  ln -s "$(command -v "$tool")" "$tmp/no-yq/$tool"
done
expect "missing yq" 2 "yq is not on PATH" env PATH="$tmp/no-yq" "$root/scripts/check-policy.sh" "$repo"

new_repo no-permissions
workflow bad <<<'{on: push, jobs: {a: {}}}'
expect "missing top-level permissions" 1 "bad.yml: top-level" policy

new_repo read-permissions
workflow bad <<<'{on: push, permissions: {contents: read}, jobs: {a: {}}}'
expect "non-empty top-level permissions" 1 "bad.yml: top-level" policy

new_repo oidc-push
workflow bad <<<'{on: {push: {}, workflow_dispatch: {}}, permissions: {}, jobs: {a: {permissions: {id-token: write}}}}'
expect "OIDC with a push trigger" 1 "bad.yml: OIDC" policy

new_repo environment-push
workflow bad <<<'{on: push, permissions: {}, jobs: {a: {environment: {name: oci-watch}}}}'
expect "environment with a push trigger" 1 "bad.yml: OIDC" policy

new_repo write-all
workflow bad <<<'{on: push, permissions: {}, jobs: {a: {permissions: write-all}}}'
expect "write-all with a push trigger" 1 "bad.yml: OIDC" policy

new_repo target
workflow bad <<<'{on: pull_request_target, permissions: {}, jobs: {a: {}}}'
expect "pull_request_target" 1 "pull_request_target is not allowed" policy

new_repo broken
workflow bad <<<'{on: ['
expect "unparsable workflow" 1 "could not be parsed" policy

new_repo state
echo '*.tfstate' >"$repo/.gitignore"
echo 'SENSITIVE' >"$repo/prod.tfstate"
expect "ignored state file is fine" 0 "" policy
git -C "$repo" add -f prod.tfstate
expect "force-added state file" 1 "prod.tfstate: forbidden file type" policy
if [[ $output == *SENSITIVE* ]]; then
  echo "FAIL file content was printed"
  failures=$((failures + 1))
fi

new_repo state-lock
cp "$root/.gitignore" "$repo/.gitignore"
touch "$repo/.terraform.tfstate.lock.info"
expect "state lock is ignored" 0 "" git -C "$repo" check-ignore .terraform.tfstate.lock.info
git -C "$repo" add -f .terraform.tfstate.lock.info
expect "force-added state lock" 1 ".terraform.tfstate.lock.info: forbidden file type" policy

new_repo keys
touch "$repo/release.PK8" "$repo/app.jks"
expect "key file, any case" 1 "release.PK8: forbidden" policy
expect "keystore" 1 "app.jks: forbidden" policy

new_repo renamed-key
printf -- '-----BEGIN %s KEY-----\n' "RSA PRIVATE" >"$repo/notes.txt"
expect "private key under another name" 1 "notes.txt: contains a private key" policy

# Outside a git repo, both git commands fail. That must not count as a clean result.
repo=$tmp/not-a-repo
mkdir -p "$repo"
expect "failed file listing" 1 "could not list the files" policy
expect "failed key scan" 1 "could not scan for private keys" policy

finish
