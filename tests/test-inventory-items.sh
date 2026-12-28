#!/usr/bin/env bash
source "$(dirname "$0")/inventory-lib.sh"

account clean-run
expect "clean account" 0 "Unexpected items: 0" inventory
expect "costs are shown" 0 "EC2 - Other \$2.5" inventory
expect "only the owner can read the results" 0 "600" stat -c %a "$tmp/results.tsv"

# Every operation that the script may use. All of them only read.
cat >"$tmp/allowed" <<'LIST'
accessanalyzer list-analyzers
acm list-certificates
apigateway get-rest-apis
apigatewayv2 get-apis
autoscaling describe-auto-scaling-groups
ce get-cost-and-usage
cloudformation describe-stacks
cloudfront list-distributions
cloudtrail describe-trails
cloudtrail list-event-data-stores
cloudwatch describe-alarms
cloudwatch list-dashboards
cloudwatch list-metric-streams
configservice describe-configuration-recorders
dynamodb list-backups
dynamodb list-tables
ec2 describe-addresses
ec2 describe-capacity-reservations
ec2 describe-client-vpn-endpoints
ec2 describe-fleets
ec2 describe-hosts
ec2 describe-images
ec2 describe-instances
ec2 describe-ipams
ec2 describe-key-pairs
ec2 describe-launch-templates
ec2 describe-nat-gateways
ec2 describe-regions
ec2 describe-reserved-instances
ec2 describe-snapshots
ec2 describe-spot-fleet-requests
ec2 describe-spot-instance-requests
ec2 describe-transit-gateways
ec2 describe-volumes
ec2 describe-vpc-endpoints
ec2 describe-vpcs
ec2 describe-vpn-connections
ecr describe-repositories
ecs list-clusters
efs describe-file-systems
eks list-clusters
elasticache describe-cache-clusters
elasticache describe-serverless-caches
elasticache describe-snapshots
elb describe-load-balancers
elbv2 describe-load-balancers
events list-rules
fsx describe-file-systems
guardduty list-detectors
iam get-account-summary
iam list-access-keys
iam list-groups
iam list-instance-profiles
iam list-open-id-connect-providers
iam list-policies
iam list-roles
iam list-saml-providers
iam list-server-certificates
iam list-users
kinesis list-streams
kms describe-key
kms list-aliases
kms list-keys
lambda list-functions
lambda list-layers
logs describe-log-groups
opensearch list-domain-names
organizations list-accounts
rds describe-db-cluster-automated-backups
rds describe-db-cluster-snapshots
rds describe-db-clusters
rds describe-db-instance-automated-backups
rds describe-db-instances
rds describe-db-proxies
rds describe-db-snapshots
redshift describe-cluster-snapshots
redshift describe-clusters
route53 list-health-checks
route53 list-hosted-zones
route53domains list-domains
s3api list-buckets
scheduler list-schedules
secretsmanager list-secrets
sns list-topics
sqs list-queues
ssm describe-parameters
stepfunctions list-state-machines
sts get-caller-identity
LIST

account leftovers
answer sa-east-1.ec2.describe-volumes <<<'{"Volumes": [{"VolumeId": "vol-1", "Size": 100, "State": "available"}]}'
answer us-east-1.iam.list-users <<<'{"Users": [{"Path": "/", "UserName": "olduser"}]}'
answer us-east-1.iam.list-access-keys.olduser <<<'{"AccessKeyMetadata": [{"AccessKeyId": "KEY1", "UserName": "olduser", "Status": "Inactive"}]}'
answer us-east-1.iam.get-account-summary <<<'{"SummaryMap": {"AccountMFAEnabled": 0, "AccountAccessKeysPresent": 1}}'
answer us-east-1.ce.get-cost-and-usage <<<'{"ResultsByTime": [{"Groups": [
  {"Keys": ["AWS Backup"], "Metrics": {"UnblendedCost": {"Amount": "0.004"}}}]}]}'
answer us-east-1.ec2.describe-regions <<<'{"Regions": [{"RegionName": "us-east-2"}, {"RegionName": "sa-east-1"}, {"RegionName": "me-south-1"}]}'
: >"$FAKE_LOG"
expect "leftover in an unused region" 1 "sa-east-1 ec2:volume vol-1 100 GiB available" inventory
expect "only allowed read operations" 0 "" diff "$tmp/allowed" <(cut -d' ' -f2,3 "$FAKE_LOG" | sort -u)
for text in "iam:user /olduser" "iam:access-key KEY1 olduser Inactive" "iam:root access key" "iam:root no MFA" \
  "billing:check-by-hand AWS Backup" "me-south-1 account:region me-south-1"; do
  expect "reported: $text" 0 "" grep -qF "${text}" <(tr '\t' ' ' <"$tmp/results.tsv")
done

# The documented way to mark items: copy the unexpected ones, then change the first word.
grep '^unexpected' "$tmp/results.tsv" >"$tmp/marks.tsv"
: >"$FAKE_LOG"
expect "unmarked item" 2 'is marked "unexpected", not keep or delete' inventory --keep "$tmp/marks.tsv"
expect "marks are checked before any read" 0 "" test ! -s "$FAKE_LOG"
sed -i 's/^unexpected/keep/' "$tmp/marks.tsv"
expect "all items kept" 0 "Kept items: 7" inventory --keep "$tmp/marks.tsv"
sed -i '/vol-1/s/^keep/delete/' "$tmp/marks.tsv"
expect "item marked delete still exists" 1 "Unexpected items: 1" inventory --keep "$tmp/marks.tsv"

# Names from the deleted infrastructure code get no special treatment.
account old-project-items
answer us-east-1.s3api.list-buckets <<<'{"Buckets": [{"Name": "sm8250-rom-ci-state", "BucketRegion": "us-east-2"}]}'
answer us-east-2.kms.list-aliases <<<'{"Aliases": [{"AliasName": "alias/sm8250-rom-ci-state", "TargetKeyId": "k2"}]}'
answer us-east-2.kms.list-keys <<<'{"Keys": [{"KeyId": "k2"}]}'
answer us-east-2.kms.describe-key.k2 <<<'{"KeyMetadata": {"KeyId": "k2", "KeyManager": "CUSTOMER", "KeyState": "Enabled"}}'
expect "old state bucket is unexpected" 1 "us-east-2 s3:bucket sm8250-rom-ci-state" inventory
expect "old state key is unexpected" 1 "us-east-2 kms:key alias/sm8250-rom-ci-state Enabled" inventory
expect "nothing else is unexpected" 1 "Unexpected items: 2" inventory

finish
