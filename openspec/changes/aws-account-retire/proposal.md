# Proposal

## Why

ROM builds move to Oracle Cloud (`adopt-oracle-cloud`), so the project no longer needs its AWS account. An old, unused account can still cost money or give someone access through forgotten resources and credentials. It must be emptied, locked and left in good standing.

## What Changes

- Secure the root user: several security keys, no access keys, and current contact and payment details.
- Use root as the only identity. Command-line work uses temporary credentials from `aws login`.
- Take an inventory of the account with the existing read-only command, and check recent bills.
- **BREAKING**: Delete everything in the account that chozian doesn't choose to keep, with aws-nuke instead of by hand.
- Lock down the empty account by hand: a zero-spend budget alert, Cost Anomaly Detection and blocked public S3 access.
- Prove with a final inventory that the account is empty, then remove the last AWS files from the repo.
- Drop the earlier plan to prepare the account for builds: IAM Identity Center, state storage, the audit trail, access findings and per-region settings as code.

Out of scope:

- Deleting `infra/` and the documentation for it, and the `lint` checks for infrastructure code (`adopt-oracle-cloud`).
- State storage for Oracle (`oci-tenancy-baseline`).
- Closing the AWS account. It stays open and idle.
- Paid monitoring such as GuardDuty, Security Hub and AWS Config.

## Capabilities

### New Capabilities
- `account-inventory`: how leftovers and unexpected resources in the account are found. Temporary: this spec is removed from the change before archiving, together with the command.
- `account-security`: the rules for an empty, idle account.

### Modified Capabilities

None.

## Impact

- New file: `config/aws/nuke-template.yaml`.
- Changed files: `config/aws/expected-items.txt`, `tests/inventory-lib.sh`, `docs/aws-account.md`.
- Deleted at the end: `scripts/aws-inventory.sh`, its tests, `tests/fake-bin/aws`, `config/aws/`, `docs/aws-account.md`. `README.md` keeps a one-line note.
- **The cleanup permanently deletes data in the account.** Only chozian runs it, after reviewing a dry run. Agents have no AWS credentials.
- The repo work starts after `adopt-oracle-cloud` is merged, because both change the same files. Securing root doesn't have to wait.
- Idle cost: none. Each inventory run costs $0.01.
