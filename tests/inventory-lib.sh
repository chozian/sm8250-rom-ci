# shellcheck shell=bash
# Helpers for the inventory tests: a fake AWS CLI and a clean account.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export PATH=$root/tests/fake-bin:$PATH
export HOME=$tmp/home FAKE_LOG=$tmp/log
unset XDG_STATE_HOME XDG_CONFIG_HOME
inventory() { "$root/scripts/aws-inventory.sh" --output "$tmp/results.tsv" "$@"; }

# A clean account with two regions. Each test adds to its own copy.
clean=$tmp/clean
mkdir "$clean"
answer() { cat >"$FAKE_AWS/$1"; }
FAKE_AWS=$clean
answer us-east-1.sts.get-caller-identity <<<'{"Account": "111122223333"}'
answer us-east-1.ec2.describe-regions <<<'{"Regions": [{"RegionName": "us-east-2"}, {"RegionName": "sa-east-1"}]}'
answer us-east-1.iam.get-account-summary <<<'{"SummaryMap": {"AccountMFAEnabled": 1, "AccountAccessKeysPresent": 0}}'
answer us-east-1.iam.list-roles <<<'{"Roles": [
  {"Path": "/aws-service-role/support.amazonaws.com/", "RoleName": "AWSServiceRoleForSupport"},
  {"Path": "/aws-reserved/sso.amazonaws.com/us-east-2/", "RoleName": "AWSReservedSSO_AdministratorAccess_1"}]}'
answer us-east-1.organizations.list-accounts <<<'{"Accounts": [{"Id": "111122223333"}]}'
answer us-east-1.s3api.list-buckets <<<'{"Buckets": [{"Name": "sm8250-rom-ci-state", "BucketRegion": "us-east-2"}]}'
answer us-east-2.kms.list-aliases <<<'{"Aliases": [
  {"AliasName": "alias/aws/ebs", "TargetKeyId": "k1"}, {"AliasName": "alias/sm8250-rom-ci-state", "TargetKeyId": "k2"}]}'
answer us-east-2.kms.list-keys <<<'{"Keys": [{"KeyId": "k1"}, {"KeyId": "k2"}]}'
answer us-east-2.kms.describe-key.k1 <<<'{"KeyMetadata": {"KeyId": "k1", "KeyManager": "AWS", "KeyState": "Enabled"}}'
answer us-east-2.kms.describe-key.k2 <<<'{"KeyMetadata": {"KeyId": "k2", "KeyManager": "CUSTOMER", "KeyState": "Enabled"}}'
answer us-east-1.ce.get-cost-and-usage <<<'{"ResultsByTime": [{"Groups": [
  {"Keys": ["EC2 - Other"], "Metrics": {"UnblendedCost": {"Amount": "2.5"}}},
  {"Keys": ["AWS Backup"], "Metrics": {"UnblendedCost": {"Amount": "0"}}}]}]}'
account() {
  FAKE_AWS=$tmp/$1
  export FAKE_AWS
  cp -R "$clean" "$FAKE_AWS"
}
