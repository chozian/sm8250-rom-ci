#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
export XDG_CACHE_HOME=$tmp/cache

# Each case gets its own throwaway repo. terraform_data is built in, so nothing is downloaded.
new_repo() {
  repo=$tmp/$1
  mkdir -p "$repo/infra/module/tests"
  cat >"$repo/infra/module/main.tf" <<'TF'
resource "terraform_data" "a" {
  input = "good"
}
TF
  cat >"$repo/infra/module/tests/a.tftest.hcl" <<'TF'
run "value_is_good" {
  command = plan

  assert {
    condition     = terraform_data.a.input == "good"
    error_message = "The value must be good."
  }
}
TF
}
infra() { "$root/scripts/check-infra.sh" "$repo"; }
checksum() { (cd "$repo/infra/module" && find . -type f -exec sha256sum {} + | sort); }

mkdir "$tmp/missing"
repo=$tmp/missing
expect "no infra directory" 0 "nothing to check" infra
mkdir -p "$repo/infra/old/.terraform"
touch "$repo/infra/old/.terraform/module.tf"
expect "no code in infra" 0 "nothing to check" infra

new_repo good
mkdir "$repo/infra/module/.terraform"
echo '{"backend": "mine"}' >"$repo/infra/module/.terraform/terraform.tfstate"
before=$(checksum)
expect "good module" 0 "1 passed, 0 failed" infra
expect "an initialized directory stays unchanged" 0 "" test "$before" = "$(checksum)"

new_repo format
echo 'locals {   a = 1 }' >"$repo/infra/module/bad.tf"
expect "bad format" 1 "terraform fmt -recursive infra" infra

new_repo invalid
echo 'output "b" { value = terraform_data.missing.id }' >"$repo/infra/module/bad.tf"
expect "invalid code" 1 "undeclared resource" infra

new_repo broken-rule
sed -i 's/"good"/"bad"/' "$repo/infra/module/main.tf"
expect "failing test is named" 1 'run "value_is_good"... fail' infra

# A local provider that records its environment when it runs.
new_repo provider
export TF_CLI_CONFIG_FILE=$tmp/terraformrc
plugin=$tmp/mirror/registry.terraform.io/test/fake/1.0.0/linux_amd64/terraform-provider-fake
mkdir -p "$(dirname "$plugin")"
cat >"$plugin" <<SH
#!/bin/sh
{ env; echo "files in home: \$(ls -A "\$TF_HOME_OVERRIDE" | wc -l)"; } >"$tmp/ran"
SH
chmod +x "$plugin"
echo "provider_installation { filesystem_mirror { path = \"$tmp/mirror\" } }" >"$TF_CLI_CONFIG_FILE"
cat >"$repo/infra/module/main.tf" <<'TF'
terraform {
  required_providers {
    fake = { source = "test/fake", version = "1.0.0" }
  }
}

resource "fake_thing" "a" {}
TF
CHECKPOINT_DISABLE=1 terraform -chdir="$repo/infra/module" providers lock -fs-mirror="$tmp/mirror" -platform=linux_amd64 >/dev/null
mkdir "$tmp/leak-home"
touch "$tmp/leak-home/config"
AWS_ACCESS_KEY_ID=leak-1 AWS_PROFILE=leak-2 OCI_CLI_KEY_CONTENT=leak-3 OCI_CONFIG_FILE=leak-4 \
  TF_VAR_private_key=leak-5 TF_HOME_OVERRIDE=$tmp/leak-home infra >/dev/null 2>&1 || true
expect "provider with the right hash runs" 0 "" test -e "$tmp/ran"
expect "no credential setting reaches the provider" 1 "" grep leak "$tmp/ran"
expect "the provider gets an empty home directory" 0 "files in home: 0" cat "$tmp/ran"
expect "the provider gets a home directory" 0 "/home" grep '^TF_HOME_OVERRIDE=/' "$tmp/ran"
expect "the update check is off" 0 "" grep -x CHECKPOINT_DISABLE=1 "$tmp/ran"
rm "$tmp/ran"
sed -i -E 's/"h1:[^"]*"/"h1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="/' "$repo/infra/module/.terraform.lock.hcl"
expect "provider with a wrong hash" 1 "checksums" infra
expect "that provider never runs" 1 "" test -e "$tmp/ran"

expect "no variable files in the repo" 0 "" test -z "$(git -C "$root" ls-files '*.tfvars' '*.tfvars.json')"

finish
