#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
export XDG_CACHE_HOME=$tmp/cache

# Each case gets its own throwaway repo, with the real ignore rules.
empty_repo() {
  repo=$tmp/$1
  git init -q "$repo"
  cp "$root/.gitignore" "$repo/"
}
# The same with one valid module. terraform_data is built in, so nothing is downloaded.
new_repo() {
  empty_repo "$1"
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

empty_repo missing
expect "no infra directory" 0 "nothing to check" infra
mkdir -p "$repo/infra/old/.terraform"
touch "$repo/infra/old/.terraform/module.tf"
expect "no code in infra" 0 "nothing to check" infra
mkdir "$repo/terraform"
touch "$repo/terraform/main.tf"
git -C "$repo" add terraform
rm -r "$repo/terraform"
expect "a deleted file isn't code" 0 "nothing to check" infra
mkdir "$tmp/no-git"
repo=$tmp/no-git
expect "files can't be listed" 128 "not a git repository" infra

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

new_repo both-test-places
cp "$repo/infra/module/tests/a.tftest.hcl" "$repo/infra/module/b.tftest.hcl"
expect "tests run in both allowed places" 0 "2 passed, 0 failed" infra

# Invalid code that would pass unnoticed if the check skipped it.
misplaced() {
  mkdir -p "$(dirname "$repo/$1")"
  echo 'output "b" { value = terraform_data.missing.id }' >"$repo/$1"
  expect "misplaced code: ${2:-$1}" 1 "$1" infra
}
for file in infra/main.tf terraform/main.tf; do
  empty_repo "alone-${file//\//-}"
  misplaced "$file" "$file without a module"
  new_repo "beside-${file//\//-}"
  misplaced "$file" "$file beside a module"
done
git -C "$repo" add terraform
expect "misplaced code: a tracked file" 1 "terraform/main.tf" infra
for file in infra/modules/x/main.tf infra/module/tests/setup/main.tf infra/module/tests/main.tf infra/.hidden/main.tf; do
  new_repo "misplaced-${file//\//-}"
  misplaced "$file"
done

new_repo json-test
cat >"$repo/infra/module/tests/b.tftest.json" <<'TF'
{"run": {"json_value_is_good": {"command": "plan", "assert": [{
  "condition": "${terraform_data.a.input == \"good\"}", "error_message": "The value must be good."
}]}}}
TF
expect "HCL and JSON tests run" 0 "2 passed, 0 failed" infra

# Names that Terraform ignores, so the invalid code in them would pass.
for file in infra/module/{.bad.tf,bad.tofu,bad.tofu.json,a.tofutest.hcl,a.tftest.txt} \
  infra/module/tests/{a.tftest.txt,.a.tftest.hcl,a.tftest.tf} terraform/bad.tofu \
  infra/module/{MAIN.TF,a.tfquery.hcl,a.tfstack.hcl,a.tfcomponent.json,a.tfmigrate.hcl,A.TFMOCK.HCL}; do
  new_repo "name-${file//\//-}"
  misplaced "$file"
done
for file in terraform/bad.tofu infra/module/MAIN.TF infra/module/a.tfquery.hcl; do
  empty_repo "name-alone-${file//\//-}"
  misplaced "$file" "$file without other code"
done

# Data files that have similar names. The test passes only if Terraform reads the mock file.
new_repo mock
mkdir "$repo/infra/module/mocks"
cat >"$repo/infra/module/mocks/a.tfmock.hcl" <<'TF'
mock_resource "terraform_data" {
  defaults = {
    id = "mocked"
  }
}
TF
cat >"$repo/infra/module/tests/b.tftest.hcl" <<'TF'
mock_provider "terraform" {
  source = "./mocks"
}

run "id_is_mocked" {
  assert {
    condition     = terraform_data.a.id == "mocked"
    error_message = "The ID must come from the mock file."
  }
}
TF
echo '# No providers.' >"$repo/infra/module/.terraform.lock.hcl"
echo '{}' >"$repo/infra/module/a.tfvars.json"
expect "mock, variable and lock files are allowed" 0 "2 passed, 0 failed" infra

# Types that store a secret in the state. The provider isn't needed, because this check runs first.
secret_type() { # FILE CONTENT WANTED_TYPE
  new_repo "secret-$((++cases))"
  printf '%s\n' "$2" >"$repo/infra/module/$1"
  expect "secret in the state: $2" 1 "infra/module/$1: $3" infra
}
cases=0
for type in oci_identity_api_key oci_identity_auth_token oci_identity_customer_secret_key \
  oci_identity_smtp_credential oci_identity_db_credential oci_identity_ui_password \
  oci_identity_domains_{,my_}{api_key,auth_token,customer_secret_key,smtp_credential,user_db_credential,oauth2client_credential} \
  oci_identity_domains_app oci_vault_secret oci_objectstorage_preauthrequest tls_private_key random_password; do
  secret_type a.tf "resource \"$type\" \"a\" {}" "$type"
done
for type in oci_identity_domains_app oci_identity_domains_apps oci_secrets_secretbundle oci_vault_secret; do
  secret_type a.tf "data \"$type\" \"a\" {}" "$type"
done
secret_type a.tf '  resource   tls_private_key a {}' tls_private_key
secret_type a.tf.json '{"resource": {"oci_identity_api_key": {"a": {}}}}' oci_identity_api_key
secret_type a.tf.json '[{"data": [{"oci_identity_domains_app": {"a": {}}}]}]' oci_identity_domains_app
secret_type a.tf.json '{"resource": ' "can't be read"

# Similar names pass this check. They fail later, because no provider offers them here.
new_repo similar-types
cat >"$repo/infra/module/a.tf" <<'TF'
# resource "random_password" "a" {}
resource "oci_identity_domains_app_role" "a" {}
data "oci_vault_secrets" "a" {}
output "tls_private_key" { value = "resource random_password" }
TF
echo '{"resource": {"oci_identity_domains_app_role": {"b": {}}}, "output": {"random_password": {"value": 1}}}' \
  >"$repo/infra/module/b.tf.json"
expect "similar names pass the secret check" 1 "== module: FAIL" infra
expect "similar names aren't reported" 1 "" grep "store a secret" <<<"$output"

# This repo is public, so private values must not get a default.
expect "no input of infra/tenancy has a default" 1 "" grep -nE '^ *default' "$root/infra/tenancy/variables.tf"

# Links to code that is valid, so that only the link itself can fail.
new_repo target
target=$repo/infra
empty_repo link-alone
mkdir "$repo/infra"
ln -s "$target/module" "$repo/infra/linked"
expect "linked module without another module" 1 "infra/linked" infra
new_repo link-beside
ln -s "$target/module" "$repo/infra/linked"
expect "linked module beside a module" 1 "infra/linked" infra
new_repo link-file
ln -s "$target/module/main.tf" "$repo/infra/module/linked.tf"
expect "linked file" 1 "infra/module/linked.tf" infra
empty_repo link-infra
ln -s "$target" "$repo/infra"
expect "infra/ is a link" 1 $'Replace:\ninfra' infra
new_repo link-leftover
mkdir "$repo/infra/module/.terraform"
ln -s "$target/module" "$repo/infra/module/.terraform/provider"
expect "a link in .terraform/ is allowed" 0 "1 passed, 0 failed" infra

# A local provider that records its environment when it runs.
new_repo provider
export TF_CLI_CONFIG_FILE=$tmp/terraformrc
plugin=$tmp/mirror/registry.terraform.io/test/fake/1.0.0/linux_amd64/terraform-provider-fake
mkdir -p "$(dirname "$plugin")"
cat >"$plugin" <<SH
#!/bin/sh
{
  env
  echo "files in HOME: \$(ls -A "\$HOME" | wc -l)"
  echo "files in TF_HOME_OVERRIDE: \$(ls -A "\$TF_HOME_OVERRIDE" | wc -l)"
} >"$tmp/ran"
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
  TF_VAR_private_key=leak-5 GOOGLE_CREDENTIALS=leak-6 ARM_CLIENT_SECRET=leak-7 GH_TOKEN=leak-8 \
  MADE_UP_NAME=leak-9 HOME=$tmp/leak-home TF_HOME_OVERRIDE=$tmp/leak-home \
  HTTPS_PROXY=http://proxy.test infra >/dev/null 2>&1 || true
expect "provider with the right hash runs" 0 "" test -e "$tmp/ran"
expect "no other variable reaches the provider" 1 "" grep -i leak "$tmp/ran"
for name in HOME TF_HOME_OVERRIDE; do
  expect "$name is set" 0 "" grep "^$name=/" "$tmp/ran"
  expect "$name is empty" 0 "files in $name: 0" cat "$tmp/ran"
done
expect "proxy settings reach the provider" 0 "" grep -x HTTPS_PROXY=http://proxy.test "$tmp/ran"
expect "the update check is off" 0 "" grep -x CHECKPOINT_DISABLE=1 "$tmp/ran"
rm "$tmp/ran"
sed -i -E 's/"h1:[^"]*"/"h1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="/' "$repo/infra/module/.terraform.lock.hcl"
expect "provider with a wrong hash" 1 "checksums" infra
expect "that provider never runs" 1 "" test -e "$tmp/ran"

expect "no variable files in the repo" 0 "" test -z "$(git -C "$root" ls-files '*.tfvars' '*.tfvars.json')"

finish
