# Proposal

## Why

The project will use an older AWS account. Old credentials, forgotten resources and dated defaults could cost money or give someone access. The account must be clean, and secure by default, before `aws-foundation` deploys anything to it.

## What Changes

- Secure sign-in: root with MFA and no access keys, and daily access through IAM Identity Center with temporary credentials.
- Add a read-only inventory command that covers all enabled regions, IAM and recent charges.
- Delete everything that chozian doesn't choose to keep, including old users, keys, roles and unused default networks.
- Add OpenTofu tooling and checks to `lint`, plus encrypted state storage. Both move here from `aws-foundation`, because the security settings need them first.
- Add account-wide security settings as code: blocked public access, encrypted disks, required metadata tokens, an audit trail, external access findings and a cost alert.
- Run the inventory again to prove that only expected items remain.

An existing account can't be reset completely. Its account ID, billing history and quotas stay, and some deletions have a waiting period. The goal is that nothing remains except what we chose.

Out of scope: project resources (`aws-foundation`), automatic cost actions (`cost-guards`), and paid monitoring such as GuardDuty, Security Hub and AWS Config.

## Capabilities

### New Capabilities
- `account-inventory`: how leftovers and unexpected resources in the account are found.
- `account-security`: account-wide sign-in, access, encryption, logging and cost alert rules.
- `infrastructure-state`: how infrastructure state is stored, encrypted, locked and recovered.

### Modified Capabilities
- `workflow-policy`: `lint` also checks infrastructure code.

## Impact

- New files: `scripts/aws-inventory.sh`, `infra/bootstrap/`, `infra/account/`, `docs/aws-account.md`.
- Changed files: `scripts/lint.sh`, `scripts/tools.lock`, `.github/dependabot.yml`, `README.md`.
- **The cleanup permanently deletes data in the account.** Only chozian deletes, after approving a written list. Agents have no AWS credentials.
- `aws-foundation` can be written meanwhile, but not deployed until this change is finished.
- Idle cost is about $1 per month for the KMS key, plus up to $2 per month after its first two yearly rotations. The first copy of the audit trail, the external access analyzer and the budget alert are free. Log storage should cost cents.
- `lint` downloads the AWS provider (about 780 MB unpacked), which adds roughly 15 seconds or more to each CI run.
