#!/usr/bin/env bash
# List what exists in the AWS account. This only reads. See docs/aws-account.md.
# Usage: aws-inventory.sh [--output FILE] [--keep FILE]
# Exit codes: 0 only expected or kept items, 1 other items exist, 2 an error or a failed read.
# shellcheck disable=SC2329 # start() calls the list_* functions
set -euo pipefail
umask 077

repo=$(realpath "$(dirname "$0")/..")
output=${XDG_STATE_HOME:-$HOME/.local/state}/sm8250-rom-ci/inventory-$(date -u +%Y%m%dT%H%M%SZ).tsv
keep=${XDG_CONFIG_HOME:-$HOME/.config}/sm8250-rom-ci/aws-keep.tsv
max_jobs=10

die() {
  echo "error: $1" >&2
  exit 2
}

while [[ $# -gt 0 ]]; do
  case $1 in
    --output) output=${2:?--output needs a file} ;;
    --keep) keep=${2:?--keep needs a file} && [[ -f $keep ]] || die "no such keep file: $2" ;;
    *) die "usage: aws-inventory.sh [--output FILE] [--keep FILE]" ;;
  esac
  shift 2
done

# The repo is public, so results and the keep file must stay out of it.
output=$(realpath -m "$output")
keep=$(realpath -m "$keep")
for file in "$output" "$keep"; do
  [[ $file/ != "$repo"/* ]] || die "$file is inside the repository. Choose another path"
done
[[ ! -d $output ]] || die "$output is a directory"
for tool in aws jq; do
  command -v "$tool" >/dev/null || die "$tool is not on PATH"
done

# Resources to list: TYPE = SERVICE OPERATION [ARGS] :: JQ FILTER
# Each filter prints [id, detail] or [id, detail, region]. `short` removes the account from an ARN.
regional='
ec2:instance = ec2 describe-instances :: .Reservations[]?.Instances[]? | select(.State.Name != "terminated") | [.InstanceId, "\(.InstanceType) \(.State.Name)"]
ec2:volume = ec2 describe-volumes :: .Volumes[]? | [.VolumeId, "\(.Size) GiB \(.State)"]
ec2:snapshot = ec2 describe-snapshots --owner-ids self :: .Snapshots[]? | [.SnapshotId, "\(.VolumeSize) GiB from \(.StartTime)"]
ec2:image = ec2 describe-images --owners self :: .Images[]? | [.ImageId, .Name]
ec2:address = ec2 describe-addresses :: .Addresses[]? | [.AllocationId // .PublicIp, .PublicIp]
ec2:key-pair = ec2 describe-key-pairs :: .KeyPairs[]? | [.KeyName, ""]
ec2:launch-template = ec2 describe-launch-templates :: .LaunchTemplates[]? | [.LaunchTemplateName, ""]
ec2:spot-request = ec2 describe-spot-instance-requests :: .SpotInstanceRequests[]? | select(.State == "open" or .State == "active") | [.SpotInstanceRequestId, .State]
ec2:spot-fleet = ec2 describe-spot-fleet-requests :: .SpotFleetRequestConfigs[]? | select(.SpotFleetRequestState | startswith("cancelled") | not) | [.SpotFleetRequestId, .SpotFleetRequestState]
ec2:fleet = ec2 describe-fleets :: .Fleets[]? | select(.FleetState | startswith("deleted") | not) | [.FleetId, .FleetState]
ec2:dedicated-host = ec2 describe-hosts :: .Hosts[]? | select(.State | startswith("released") | not) | [.HostId, .State]
ec2:capacity-reservation = ec2 describe-capacity-reservations :: .CapacityReservations[]? | select(.State | IN("cancelled", "expired", "failed") | not) | [.CapacityReservationId, .State]
ec2:reserved-instances = ec2 describe-reserved-instances :: .ReservedInstances[]? | select(.State != "retired") | [.ReservedInstancesId, .State]
ec2:vpc = ec2 describe-vpcs :: .Vpcs[]? | [.VpcId, if .IsDefault then "default network" else .CidrBlock end]
ec2:nat-gateway = ec2 describe-nat-gateways :: .NatGateways[]? | select(.State != "deleted") | [.NatGatewayId, .State]
ec2:vpc-endpoint = ec2 describe-vpc-endpoints :: .VpcEndpoints[]? | [.VpcEndpointId, .ServiceName]
ec2:vpn-connection = ec2 describe-vpn-connections :: .VpnConnections[]? | select(.State != "deleted") | [.VpnConnectionId, .State]
ec2:client-vpn = ec2 describe-client-vpn-endpoints :: .ClientVpnEndpoints[]? | [.ClientVpnEndpointId, .Status.Code]
ec2:transit-gateway = ec2 describe-transit-gateways :: .TransitGateways[]? | select(.State != "deleted") | [.TransitGatewayId, .State]
ec2:ipam = ec2 describe-ipams :: .Ipams[]? | [.IpamId, .State]
autoscaling:group = autoscaling describe-auto-scaling-groups :: .AutoScalingGroups[]? | [.AutoScalingGroupName, "\(.DesiredCapacity) wanted"]
elb:classic = elb describe-load-balancers :: .LoadBalancerDescriptions[]? | [.LoadBalancerName, ""]
elb:load-balancer = elbv2 describe-load-balancers :: .LoadBalancers[]? | [.LoadBalancerName, .Type]
rds:instance = rds describe-db-instances :: .DBInstances[]? | [.DBInstanceIdentifier, "\(.Engine) \(.DBInstanceStatus)"]
rds:cluster = rds describe-db-clusters :: .DBClusters[]? | [.DBClusterIdentifier, "\(.Engine) \(.Status)"]
rds:snapshot = rds describe-db-snapshots :: .DBSnapshots[]? | [.DBSnapshotIdentifier, .SnapshotType]
rds:cluster-snapshot = rds describe-db-cluster-snapshots :: .DBClusterSnapshots[]? | [.DBClusterSnapshotIdentifier, .SnapshotType]
rds:retained-backup = rds describe-db-instance-automated-backups :: .DBInstanceAutomatedBackups[]? | [.DbiResourceId, .Status]
rds:retained-cluster-backup = rds describe-db-cluster-automated-backups :: .DBClusterAutomatedBackups[]? | [.DbClusterResourceId, .Status]
rds:proxy = rds describe-db-proxies :: .DBProxies[]? | [.DBProxyName, .Status]
dynamodb:table = dynamodb list-tables :: .TableNames[]? | [., ""]
dynamodb:backup = dynamodb list-backups :: .BackupSummaries[]? | [(.BackupArn | short), .TableName]
elasticache:cluster = elasticache describe-cache-clusters :: .CacheClusters[]? | [.CacheClusterId, .Engine]
elasticache:serverless = elasticache describe-serverless-caches :: .ServerlessCaches[]? | [.ServerlessCacheName, .Engine]
elasticache:snapshot = elasticache describe-snapshots :: .Snapshots[]? | [.SnapshotName, .SnapshotSource]
redshift:cluster = redshift describe-clusters :: .Clusters[]? | [.ClusterIdentifier, .ClusterStatus]
redshift:snapshot = redshift describe-cluster-snapshots :: .Snapshots[]? | [.SnapshotIdentifier, .SnapshotType]
opensearch:domain = opensearch list-domain-names :: .DomainNames[]? | [.DomainName, .EngineType]
efs:file-system = efs describe-file-systems :: .FileSystems[]? | [.FileSystemId, "\(.SizeInBytes.Value) bytes"]
fsx:file-system = fsx describe-file-systems :: .FileSystems[]? | [.FileSystemId, .FileSystemType]
lambda:function = lambda list-functions :: .Functions[]? | [.FunctionName, .Runtime]
lambda:layer = lambda list-layers :: .Layers[]? | [.LayerName, ""]
ecr:repository = ecr describe-repositories :: .repositories[]? | [.repositoryName, ""]
ecs:cluster = ecs list-clusters :: .clusterArns[]? | [short, ""]
eks:cluster = eks list-clusters :: .clusters[]? | [., ""]
apigateway:api = apigateway get-rest-apis :: .items[]? | [.id, .name]
apigateway:v2-api = apigatewayv2 get-apis :: .Items[]? | [.ApiId, .Name]
stepfunctions:state-machine = stepfunctions list-state-machines :: .stateMachines[]? | [.name, .type]
events:rule = events list-rules :: .Rules[]? | [.Name, if .ManagedBy then "managed by \(.ManagedBy)" else .State end]
scheduler:schedule = scheduler list-schedules :: .Schedules[]? | ["\(.GroupName)/\(.Name)", .State]
kinesis:stream = kinesis list-streams :: .StreamNames[]? | [., ""]
sqs:queue = sqs list-queues :: .QueueUrls[]? | [split("/")[-1], ""]
sns:topic = sns list-topics :: .Topics[]? | [(.TopicArn | short), ""]
logs:group = logs describe-log-groups :: .logGroups[]? | [.logGroupName, "\(.storedBytes) bytes"]
cloudwatch:alarm = cloudwatch describe-alarms :: (.MetricAlarms[]?, .CompositeAlarms[]?) | [.AlarmName, .StateValue]
cloudwatch:dashboard = cloudwatch list-dashboards :: .DashboardEntries[]? | [.DashboardName, ""]
cloudwatch:metric-stream = cloudwatch list-metric-streams :: .Entries[]? | [.Name, .State]
cloudformation:stack = cloudformation describe-stacks :: .Stacks[]? | [.StackName, .StackStatus]
secretsmanager:secret = secretsmanager list-secrets --include-planned-deletion :: .SecretList[]? | [.Name, if .DeletedDate then "PendingDeletion \(.DeletedDate)" else "" end]
ssm:parameter = ssm describe-parameters :: .Parameters[]? | [.Name, .Type]
acm:certificate = acm list-certificates :: .CertificateSummaryList[]? | [(.CertificateArn | short), .DomainName]
cloudtrail:trail = cloudtrail describe-trails --no-include-shadow-trails :: .trailList[]? | [.Name, .S3BucketName]
cloudtrail:event-data-store = cloudtrail list-event-data-stores :: .EventDataStores[]? | [(.EventDataStoreArn | short), .Name]
config:recorder = configservice describe-configuration-recorders :: .ConfigurationRecorders[]? | [.name, ""]
guardduty:detector = guardduty list-detectors :: .DetectorIds[]? | [., ""]
accessanalyzer:analyzer = accessanalyzer list-analyzers :: .analyzers[]? | [.name, .type]
'
# Asking for a page size makes S3 report each region.
global='
s3:bucket = s3api list-buckets --page-size 1000 :: .Buckets[]? | [.Name, .CreationDate, .BucketRegion]
iam:root = iam get-account-summary :: .SummaryMap | (if .AccountAccessKeysPresent != 0 then ["access key", "root has an access key"] else empty end), (if .AccountMFAEnabled != 1 then ["no MFA", "root has no MFA device"] else empty end)
iam:group = iam list-groups :: .Groups[]? | [.Path + .GroupName, ""]
iam:role = iam list-roles :: .Roles[]? | [.Path + .RoleName, .CreateDate]
iam:policy = iam list-policies --scope Local :: .Policies[]? | [.Path + .PolicyName, "\(.AttachmentCount) attached"]
iam:instance-profile = iam list-instance-profiles :: .InstanceProfiles[]? | [.Path + .InstanceProfileName, ""]
iam:saml-provider = iam list-saml-providers :: .SAMLProviderList[]? | [(.Arn | short), ""]
iam:oidc-provider = iam list-open-id-connect-providers :: .OpenIDConnectProviderList[]? | [(.Arn | short), ""]
iam:server-certificate = iam list-server-certificates :: .ServerCertificateMetadataList[]? | [.Path + .ServerCertificateName, ""]
cloudfront:distribution = cloudfront list-distributions :: .DistributionList.Items[]? | [.Id, .DomainName]
route53:zone = route53 list-hosted-zones :: .HostedZones[]? | [.Id, .Name]
route53:health-check = route53 list-health-checks :: .HealthChecks[]? | [.Id, .HealthCheckConfig.Type]
route53:domain = route53domains list-domains :: .Domains[]? | [.DomainName, "expires \(.Expiry)"]
'
# Billed services that the lists above cover fully. Any other billed service needs a manual check.
covered_bills='Amazon Elastic Compute Cloud - Compute
EC2 - Other
Amazon Virtual Private Cloud
Amazon Elastic Load Balancing
Amazon Relational Database Service
Amazon DynamoDB
Amazon Elastic File System
AWS Lambda
Amazon EC2 Container Registry (ECR)
Amazon Elastic Container Service
Amazon Elastic Container Service for Kubernetes
Amazon Simple Storage Service
Amazon Simple Queue Service
Amazon Simple Notification Service
AmazonCloudWatch
AWS CloudTrail
AWS Key Management Service
AWS Secrets Manager
Amazon CloudFront
Amazon Route 53
Amazon Registrar
AWS Cost Explorer
Tax'

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export AWS_PAGER="" AWS_RETRY_MODE=standard AWS_MAX_ATTEMPTS=6
jobs_started=0

unread() { printf 'unread\t%s\t%s\t%s\t%s\n' "$1" read "$2" "$3" >>"$file.items"; }

# read_aws REGION SERVICE OPERATION [ARGS]: save the answer in $file, or record a gap and return 1.
read_aws() {
  local region=$1 error
  shift
  case $2 in
    describe-* | list-* | get-*) ;;
    *) die "$1 $2 is not a read operation" ;;
  esac
  aws "$@" --region "$region" --output json --cli-connect-timeout 15 >"$file" 2>"$file.err" </dev/null && return 0
  error=$(sed -n 's/.*An error occurred (\([^)]*\)).*/\1/p' "$file.err" | head -n 1)
  # An account without an organization has no other accounts to list.
  if [[ $1 == organizations && $error == AWSOrganizationsNotInUseException ]]; then
    : >"$file"
    return 0
  fi
  unread "$region" "$1 $2" "${error:-$(tr -s '\n\t' '  ' <"$file.err")}"
  return 1
}

# add_items REGION TYPE FILTER [JQ OPTIONS]: turn the saved answer into item lines.
add_items() {
  local region=$1 type=$2 filter=$3
  shift 3
  # The AWS CLI prints nothing for some empty lists.
  [[ -s $file ]] || return 0
  # shellcheck disable=SC2016 # $region and $type belong to jq
  jq -r --arg region "$region" --arg type "$type" "$@" '
    def short: sub("^arn:([^:]*:){4}"; "");
    '"$filter"' | if (.[0] // "") == "" then error("item has no ID") else . end
    | ["item", .[2] // $region, $type, .[0], .[1] // ""] | @tsv' "$file" >>"$file.items" 2>"$file.err" ||
    unread "$region" "$type" "could not understand the answer"
}

# Run a job in the background, with its own result file and a limit on parallel jobs.
start() {
  if [[ $jobs_started -ge $max_jobs ]]; then wait -n || true; fi
  jobs_started=$((jobs_started + 1))
  {
    file=$work/$jobs_started
    "$@"
    : >"$file.done"
  } &
}

list_items() {
  local region=$1 name=$2 line=$3 call command
  call=${line#* = }
  read -ra command <<<"${call%% :: *}"
  if read_aws "$region" "${command[@]}"; then add_items "$name" "${line%% = *}" "${line#* :: }"; fi
}

list_keys() {
  local region=$1 aliases=$file.aliases key
  read_aws "$region" kms list-aliases || return 0
  jq '[.Aliases[]? | {(.TargetKeyId // ""): .AliasName}] | add // {}' "$file" >"$aliases"
  read_aws "$region" kms list-keys || return 0
  for key in $(jq -r '.Keys[]?.KeyId' "$file"); do
    read_aws "$region" kms describe-key --key-id "$key" || continue
    # Keys that AWS manages can't be deleted, cost nothing and can't be shared.
    # shellcheck disable=SC2016 # $aliases belongs to jq
    add_items "$region" kms:key '.KeyMetadata | select(.KeyManager != "AWS")
      | [$aliases[0][.KeyId] // .KeyId, .KeyState]' --slurpfile aliases "$aliases"
  done
}

list_users() {
  local user
  read_aws us-east-1 iam list-users || return 0
  add_items global iam:user '.Users[]? | [.Path + .UserName, "last password use: \(.PasswordLastUsed // "never")"]'
  jq -r '.Users[]?.UserName' "$file" >"$file.users"
  while IFS= read -r user; do
    read_aws us-east-1 iam list-access-keys --user-name "$user" || continue
    add_items global iam:access-key '.AccessKeyMetadata[]? | [.AccessKeyId, "\(.UserName) \(.Status)"]'
  done <"$file.users"
}

list_accounts() {
  read_aws us-east-1 organizations list-accounts || return 0
  # shellcheck disable=SC2016 # $own belongs to jq
  add_items global organizations:account '.Accounts[]? | select(.Id != $own) | [.Id, .Status // .State]' --arg own "$account"
}

# One request, which costs $0.01. Credits are left out, because they can hide a charge.
list_costs() {
  read_aws us-east-1 ce get-cost-and-usage --granularity MONTHLY --metrics UnblendedCost \
    --time-period "Start=$(date -u -d '60 days ago' +%F),End=$(date -u +%F)" \
    --group-by Type=DIMENSION,Key=SERVICE \
    --filter '{"Not":{"Dimensions":{"Key":"RECORD_TYPE","Values":["Credit","Refund"]}}}' || return 0
  # shellcheck disable=SC2016 # $variables belong to jq
  add_items global billing:cost 'if .NextPageToken then error("more pages") else . end
    | [.ResultsByTime[]?.Groups[]? | {name: .Keys[0], cost: (.Metrics.UnblendedCost.Amount | tonumber)}]
    | group_by(.name)[] | {name: .[0].name, cost: (map(.cost) | add)} | select(.cost != 0)
    | [.name, "$\(.cost * 100 | round / 100)"]'
}

# Load the marks first, so that a mistake there stops the run early.
declare -A kept=()
if [[ -f $keep ]]; then
  number=0
  while IFS=$'\t' read -r mark region type id _ || [[ -n $mark ]]; do
    number=$((number + 1))
    case $mark in
      keep)
        [[ -n $region && -n $type && -n $id ]] || die "$keep line $number: columns must be separated by tabs"
        kept[$region$'\t'$type$'\t'$id]=1
        ;;
      delete | '' | \#*) ;;
      *) die "$keep line $number is marked \"$mark\", not keep or delete" ;;
    esac
  done <"$keep"
fi
expected=()
while read -r region type id; do
  [[ -z $region || $region == \#* ]] || expected+=("$region"$'\t'"$type"$'\t'"$id")
done <"$repo/config/aws/expected-items.txt"
[[ ${#expected[@]} -gt 0 ]] || die "config/aws/expected-items.txt is empty"

file=$work/identity
read_aws us-east-1 sts get-caller-identity || die "can't sign in to AWS: $(cat "$file.err")"
account=$(jq -er .Account "$file") || die "AWS returned no account ID"

echo "Reading. This takes a few minutes." >&2
# Fall back to the known regions if AWS won't list them. The gap is already recorded.
known=$(jq -r '.[]' "$repo/infra/account/regions.json")
file=$work/regions
if read_aws us-east-1 ec2 describe-regions && regions=$(jq -er '.Regions[].RegionName' "$file"); then
  while IFS= read -r region; do
    grep -qxF "$region" <<<"$known" ||
      printf 'item\t%s\taccount:region\t%s\tnot in infra/account/regions.json\n' "$region" "$region" >>"$file.items"
  done <<<"$regions"
else
  [[ -s $file.items ]] || unread us-east-1 "ec2 describe-regions" "no regions in the answer"
  regions=$known
fi

while IFS= read -r line; do
  [[ -n $line ]] || continue
  start list_items us-east-1 global "$line"
done <<<"$global"
start list_users
start list_accounts
start list_costs
for region in $regions; do
  start list_keys "$region"
  while IFS= read -r line; do
    [[ -n $line ]] || continue
    start list_items "$region" "$region" "$line"
  done <<<"$regional"
done
wait
# A job that crashed must not look like an empty service.
[[ $(find "$work" -name '*.done' | wc -l) -eq $jobs_started ]] || die "some reads stopped early. Run it again"

is_expected() {
  local pattern
  for pattern in "${expected[@]}"; do
    # shellcheck disable=SC2053 # the pattern's wildcards must work
    [[ $1 == $pattern ]] && return 0
  done
  return 1
}

# Columns: status, region, type, ID, detail.
while IFS=$'\t' read -r status region type id detail; do
  item=$region$'\t'$type$'\t'$id
  if [[ $type == billing:cost ]]; then
    printf 'cost\t%s\t%s\n' "$item" "$detail"
    grep -qxF -- "$id" <<<"$covered_bills" && continue
    type=billing:check-by-hand
    item=$region$'\t'$type$'\t'$id
  fi
  if [[ $status == item ]]; then
    if is_expected "$item"; then status=expected
    elif [[ -n ${kept[$item]:-} ]]; then status=kept
    else status=unexpected; fi
  fi
  printf '%s\t%s\t%s\n' "$status" "$item" "$detail"
done < <(find "$work" -name '*.items' -exec cat {} +) | sort >"$work/results"

mkdir -p "$(dirname "$output")"
saved=$(mktemp "$output.XXXXXX")
cat "$work/results" >"$saved"
mv "$saved" "$output"

show() {
  local count
  count=$(grep -c "^$1"$'\t' "$output" || true)
  echo
  echo "$2: $count"
  sed -n "s/^$1"$'\t'"/  /p" "$output" | tr '\t' ' '
  [[ $count -gt 0 ]]
}
code=0
show cost "Billed services in the last 60 days" || true
if show unexpected "Unexpected items"; then code=1; fi
if show unread "Could not read"; then code=2; fi
echo
echo "Expected items: $(grep -c '^expected' "$output" || true). Kept items: $(grep -c '^kept' "$output" || true)."
echo "Saved to $output"
exit "$code"
