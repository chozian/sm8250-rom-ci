# Design

## Context

See proposal.md for motivation. Facts checked on 2026-12-22:

- GitHub reports the subject prefix `repo:chozian@8964112/sm8250-rom-ci@1506526288` with immutable subjects on. The `aws-build` environment exists, accepts only `main`, and requires chozian's approval.
- `aws-actions/configure-aws-credentials` is at 6.3.3 (`789683517d297d8e6dae7a179e3ab5483a61a739`).
- `aws-account-baseline` provides the state bucket, the KMS key, the `lint` checks for `infra/`, and a clean account.
- Agents have no AWS credentials, so chozian runs every plan and apply.

## Goals / Non-Goals

**Goals:** make access rules testable offline, keep idle cost near zero, and make the CI role's limits provable without launching anything.

**Non-Goals:** running OpenTofu in CI, supporting several accounts or regions, and choosing the final instance type. `build-spike` will measure that.

## Decisions

**1. A separate root module.** `infra/foundation` has its own state, with its own encryption context, in the shared state bucket. It can be destroyed and rebuilt without touching the state storage or the account's security settings.

**2. OIDC trust uses `StringEquals` on `sub` and `aud`.** The subject is `repo:chozian@8964112/sm8250-rom-ci@1506526288:environment:aws-build`. The GitHub environment supplies the approval and branch limits, so the AWS side needs only this one subject. The role ARN is stored as an `aws-build` environment secret. It isn't confidential, but this keeps the account ID out of public logs.

**3. Launch policy: one statement per resource type.** `ec2:RunInstances` checks each resource separately, so a condition on one doesn't protect the others.

| Resource | Condition |
|---|---|
| All | `ec2:LaunchTemplate` is the project template |
| Instance | Type is `c7a`, `c6a` or `m7a` `.8xlarge`; build instance profile; metadata tokens required; project tag |
| Volume | Comes from the template; gp3, encrypted, at most 400 GB, 3,000 IOPS and 500 MiB/s |
| Image, security group, subnets | Exact ARNs |
| Network interface | In a project subnet |
| Key pair | Not allowed |

`ec2:CreateTags` is allowed only as part of `RunInstances`. The simpler AWS example, `ec2:IsLaunchTemplateResource` on `*`, isn't enough: the instance type is a parameter, not a resource, and callers must be able to choose a subnet.

**4. Each instance gets its own prefix from its identity.** For an EC2 role, `aws:userid` is `<role-id>:<instance-id>`. The instance policy allows uploads only to `runs/${aws:userid}/*`. A shared `runs/*` prefix would be simpler, but one bad build could replace another build's outputs. The consequence is that the instance ID identifies a run, so the later collect workflow resumes from that and not from the GitHub run ID.

**5. Small inline Session Manager policy.** AWS's managed policy `AmazonSSMManagedInstanceCore` also allows reading every SSM parameter in the account. We allow only `ssm:UpdateInstanceInformation` and the four `ssmmessages` channel actions.

**6. Network: public subnets, no NAT gateway.** The VPC has three public subnets in different availability zones, an egress-only security group, and a free S3 gateway endpoint. The default security group has no rules. Three zones improve the chance of getting spot capacity.

**7. Pinned Ubuntu 24.04 image.** The Canonical image ID is a value in the repo, which gives repeatable builds and an exact ARN for the policy. Resolving the latest image at launch would be more convenient, but would need a looser policy. Ubuntu 22.04 would avoid the libncurses5 workaround, but its standard support ends in 2027.

**8. Two layers of tests.** `tofu test` with a mocked provider checks the rendered policies in `lint`. For this, policies must be built with `jsonencode`, because a mocked `aws_iam_policy_document` returns no real JSON. After apply, the `aws-check` workflow sends real EC2 requests with `--dry-run`. AWS evaluates the permissions and replies `DryRunOperation` or `UnauthorizedOperation` without launching. The script must treat every other reply as a failure, because an invalid request proves nothing about permissions.

**9. The spot service-linked role is managed in the foundation.** The EC2 API needs it before the first spot launch. If the account already has one, chozian imports it.

## Risks / Trade-offs

- [IAM can't limit how many instances a caller launches, only what kind] → Launches need chozian's approval, and credentials last an hour. The account's vCPU quotas stay as they are, which chozian accepts. `cost-guards` adds the reaper.
- [IAM has no condition for user data or shutdown behavior, so a caller can override both] → User data can use only the instance role, which is minimal. The reaper must not rely on the instance shutting itself down.
- [The CI role exists before the cost guards do] → No workflow in this change launches anything, and `aws-check` uses only dry runs.
- [Mocked tests can't prove how AWS evaluates a policy] → `aws-check` covers launches. Instance uploads can't be tested without an instance, so `cost-guards` must test prefix isolation on its small test instance.
- [Bucket names are global, so a chosen name could be taken] → Apply fails safely. Change the name in the code.

## Migration Plan

1. Merge the code. This changes nothing in AWS.
2. chozian applies the new action allowlist.
3. Once `aws-account-baseline` is finished, chozian plans and applies the foundation from their own machine.
4. chozian adds the role ARN secret and approves an `aws-check` run.

Rollback: destroy `infra/foundation`. This stops all CI access to AWS.
