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

new_repo good
mkdir "$repo/infra/module/.terraform"
echo '{"backend": "mine"}' >"$repo/infra/module/.terraform/terraform.tfstate"
before=$(checksum)
expect "good module" 0 "1 passed, 0 failed" infra
expect "an initialized directory stays unchanged" 0 "" test "$before" = "$(checksum)"

new_repo format
echo 'locals {   a = 1 }' >"$repo/infra/module/bad.tf"
expect "bad format" 1 "tofu fmt -recursive infra" infra

new_repo invalid
echo 'output "b" { value = terraform_data.missing.id }' >"$repo/infra/module/bad.tf"
expect "invalid code" 1 "undeclared resource" infra

new_repo broken-rule
sed -i 's/"good"/"bad"/' "$repo/infra/module/main.tf"
expect "failing test is named" 1 'run "value_is_good"... fail' infra

# A local provider that leaves a mark when it runs.
new_repo provider
export TF_CLI_CONFIG_FILE=$tmp/tofurc
plugin=$tmp/mirror/registry.opentofu.org/test/fake/1.0.0/linux_amd64/terraform-provider-fake
mkdir -p "$(dirname "$plugin")"
printf '#!/bin/sh\ntouch "%s"\n' "$tmp/ran" >"$plugin"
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
tofu -chdir="$repo/infra/module" providers lock -fs-mirror="$tmp/mirror" -platform=linux_amd64 >/dev/null
infra >/dev/null 2>&1 || true
expect "provider with the right hash runs" 0 "" test -e "$tmp/ran"
rm "$tmp/ran"
sed -i -E 's/"h1:[^"]*"/"h1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="/' "$repo/infra/module/.terraform.lock.hcl"
expect "provider with a wrong hash" 1 "checksums" infra
expect "that provider never runs" 1 "" test -e "$tmp/ran"

# Rules for the real modules that tofu test can't see.
# protected FILE TYPE: the resource named "state" refuses to be destroyed
protected() { grep -qE '^ +prevent_destroy = true$' <(sed -n "/^resource \"$2\" \"state\"/,/^}/p" "$1"); }
expect "state bucket can't be destroyed" 0 "" protected "$root/infra/bootstrap/main.tf" aws_s3_bucket
expect "state key can't be destroyed" 0 "" protected "$root/infra/bootstrap/main.tf" aws_kms_key
for name in alert_email monthly_limit_usd; do
  expect "$name has no default" 1 "" \
    grep -q default <(sed -n "/^variable \"$name\"/,/^}/p" "$root/infra/account/main.tf")
  expect "$name is declared" 0 "" grep -q "^variable \"$name\"" "$root/infra/account/main.tf"
done
expect "no variable files in the repo" 0 "" test -z "$(git -C "$root" ls-files '*.tfvars' '*.tfvars.json')"

finish
