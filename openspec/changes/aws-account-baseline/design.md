# Design

## Context

See proposal.md for motivation. Facts checked on 2026-12-22:

- Current versions: OpenTofu 1.13.13 and AWS provider 6.75.0. The provider accepts a `region` on each resource, so one configuration can cover every region (validated locally).
- With KMS state encryption configured, `tofu init -backend=false`, `validate` and `test` with a mocked AWS provider all work without AWS credentials (tested locally).
- OpenTofu refuses to combine `enforced = true` with an unencrypted fallback (tested locally).
- The repo is public, and agents have no AWS credentials.

## Goals / Non-Goals

**Goals:** delete nothing without a reviewed list, make gaps in the inventory visible, and keep idle cost near zero.

**Non-Goals:** managing Identity Center or root settings as code, multiple accounts, and scheduled inventory runs.

## Decisions

**1. Keep the existing account.** A new member account would be the closest thing to a fresh start, but chozian chose this account. The old account would still need cleaning either way, because it would manage the new one.

**2. Order: sign-in, inventory, cleanup, code.** Stolen old credentials are the biggest risk, so access is fixed first. Cleanup comes before the code, so that new resources never mix with old ones. A simple budget alert is created by hand on the first day and later imported into the code.

**3. Our own inventory script, checked against billing.** `scripts/aws-inventory.sh` uses the AWS CLI and `jq` with a fixed list of services that commonly cost money or grant access. Cost Explorer then shows charges from any service the list misses. Each run makes one or two Cost Explorer requests at $0.01 each. Alternatives: the tagging API misses resources that were never tagged, and Resource Explorer needs setup in the account first.

The expected items, such as AWS-managed roles and Identity Center roles, are listed by pattern in the repo. The list holds no account IDs. Items that chozian chooses to keep go in a private keep file outside the repo, which the script also reads.

**4. Manual cleanup by default.** chozian marks each inventory item as keep or delete. If the delete list is too long to handle by hand, use the maintained aws-nuke fork, with a dry run first and separate approval. It is not the default, because one wrong filter can delete the sign-in setup. Before anything is deleted, check specifically for domains, DNS zones, and S3 or snapshot data, because these can't be recreated.

**5. Three root modules.** `infra/bootstrap` holds the state bucket and KMS key, `infra/account` holds the security settings, and `infra/foundation` comes later. Each can change without risk to the others.

**6. State: S3, native locking, client-side KMS encryption.** The backend uses `use_lockfile`, so no DynamoDB table is needed. Bucket names and the key alias are fixed in the code. Account IDs stay out of the repo. OpenTofu recommends one KMS key per state, but we share one key and give each state a different encryption context. More keys would add to the idle cost, and only chozian can use any of them.

**7. Bootstrap order.** The bucket and key must exist before they can protect state:
1. Set `state.tf` aside, then apply the bootstrap with local state. That state holds no secrets.
2. Use a temporary `state.tf` that has the S3 backend and KMS encryption, plus an unencrypted fallback and no `enforced`. Run `tofu init -migrate-state`.
3. Restore the committed `state.tf` with `enforced = true`, confirm an empty plan, and delete the local state files.

This order was tested with a local backend and a passphrase in place of S3 and KMS. `docs/aws-account.md` will give the exact commands.

**8. Security settings cover all default regions.** An attacker or a mistake can use any region, so the per-region settings apply to every region that AWS enables by default. The region list is in the code, and the inventory reports enabled regions that the list misses. The cost alert's limit and address are variables in an ignored `.tfvars` file.

**9. Default networks are deleted during cleanup, not managed as code.** They are free but allow easy launches with public addresses. The project creates its own network. AWS can recreate a default network with one command if needed.

**10. No paid monitoring.** GuardDuty, Security Hub and AWS Config charge by usage and suit accounts with more people and services. The audit trail and access analyzer cover the basics for free. Alerts for root sign-in are also left out: AWS records those events in one of several regions, so each region would need its own rule and topic.

**11. `lint` provides OpenTofu from `tools.lock`.** It runs `init` with `-backend=false` and `-lockfile=readonly`. It uses a temporary `TF_DATA_DIR`, so it can't disturb a directory that chozian has already initialized. Providers are cached between local runs. Tests need policies built with `jsonencode`, because a mocked `aws_iam_policy_document` returns no real JSON.

## Risks / Trade-offs

- [Cleanup deletes something that matters] → A written list, a check for data that can't be recreated, and approval before each group of deletions.
- [Sign-in changes lock chozian out] → Confirm that root and the new admin login both work before removing any old identity.
- [The inventory misses a free resource in a service it doesn't cover] → It can't cost money unnoticed. IAM, which grants access, is always covered in full.
- [Service control policies can't restrict this account, because it manages its own organization] → Rely on having few identities, the audit trail and the cost alert.
- [Losing the KMS key makes the state unreadable] → `prevent_destroy` and a 30-day deletion window. In the worst case, resources can be imported into new state.
- [Cost data can be a day late] → The alert is a warning, not a limit. `cost-guards` adds automatic actions.
- [`lint` now depends on the OpenTofu registry and a large download] → Accepted. The lock file verifies the provider.

## Migration Plan

1. chozian secures sign-in. This needs no code.
2. Merge the code. This changes nothing in AWS.
3. chozian runs the inventory, approves the list and cleans up.
4. chozian bootstraps the state, then plans and applies `infra/account`.
5. chozian runs the inventory again. An exit code of 0 unblocks the `aws-foundation` rollout.

Rollback: the security settings can be reverted in code. Deleted resources can't be restored.
