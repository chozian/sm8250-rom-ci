# Design

## Context

See proposal.md for motivation. This change was called `aws-account-baseline` and prepared the account for builds. Its code was merged in pull request #4 but never applied to AWS, so there is no state to migrate and nothing of ours to destroy.

Facts, checked on 2026-12-24 unless noted:

- **Verified in its source:** aws-nuke 3.69.1 can delete budgets, CloudTrail trails and the IAM password policy. It never deletes root's MFA device.
- **Verified in its source:** aws-nuke skips the roles that Identity Center creates, and by default the roles that AWS services create.
- **Verified in its source:** aws-nuke 3.69.1 reads profiles with AWS SDK versions that don't support `aws login` profiles. They do support `credential_process`.
- **Verified in its documentation:** aws-nuke only lists resources unless `--no-dry-run` is given. It requires an account alias without `prod` in it, and a blocklist with at least one account ID. The region `all` means every enabled region plus global resources.
- **Verified in AWS documentation:** `aws login` needs AWS CLI 2.32.0 or later and works with root. It gives temporary credentials that refresh for up to 12 hours.
- **Verified:** the SHA-256 of the Linux amd64 archive of aws-nuke 3.69.1 is `e906e646482269400d11545fdfef4be37708923f0bbaee31dc36224f01d40136`, according to the release's `checksums.txt`.
- **To be verified:** that aws-nuke works with the `credential_process` profile in decision 4 (task 3.3).
- **To be verified:** which identities and resources exist. The inventory shows this. Don't assume it.

## Goals / Non-Goals

**Goals:** an empty, locked account that costs nothing, with no deletion before a reviewed dry run.

**Non-Goals:** managing any AWS setting as code, daily sign-in to AWS, and closing the account.

## Decisions

**1. Order: secure root, inventory, delete, lock down.** Stolen old credentials are the biggest risk, so root comes first. The lockdown comes last, because aws-nuke would delete the budget alert if it already existed.

**2. Root is the only identity.** An idle account needs no daily sign-in, so Identity Center would only be one more thing to protect. chozian signs in with `aws login` and signs out with `aws logout`. Never create a root access key for this work. The alternative, a temporary admin user, would need its own credentials and would have to be deleted at the end.

**3. aws-nuke instead of manual cleanup.** The earlier plan preferred manual deletion, because a wrong filter could delete the sign-in setup and new project resources. Neither exists now, and nearly everything goes. aws-nuke covers more resource types than a person would find by hand. Use the maintained `ekristen/aws-nuke` fork. If the dry run finds only default networks, deleting those by hand may be simpler.

Safeguards:

- Before the first run, check for things that can't be recreated: domains, DNS zones, S3 data, and disk or database snapshots.
- Check the archive's SHA-256 before unpacking it.
- The real config stays outside the repo. Its blocklist names every other AWS account that chozian can reach.
- Use a dedicated profile name, in a shell where no other AWS profile or credential is active. Compare the account ID with the config by eye before each run.
- Always review a dry run first. Never use `--no-prompt` or `--no-alias-check`.
- Agents may write the template and review a dry run after chozian has redacted it. Only chozian runs aws-nuke.

Items that chozian keeps need a filter in the config, as well as a line in the inventory's private keep file.

**4. Credentials for aws-nuke.** aws-nuke can't read an `aws login` profile, so a second profile passes the credentials on:

```ini
[profile aws-retire]
credential_process = aws configure export-credentials --profile aws-retire-login --format process
region = us-east-1
```

chozian signs in with `aws login --profile aws-retire-login` and runs aws-nuke with `--profile aws-retire`. This also refreshes the credentials during a long run. The profile holds no secret.

**5. The template.** `config/aws/nuke-template.yaml` uses words as placeholders, so nothing in the repo looks like an account ID:

```yaml
regions:
  - all
blocklist:
  - "OTHER_ACCOUNT_ID"
accounts:
  "TARGET_ACCOUNT_ID": {}
```

aws-nuke refuses to run if the target isn't replaced. It can't notice a blocklist that still has the placeholder, so the documentation makes that a separate check.

**6. The inventory is the final proof.** aws-nuke doesn't cover every AWS resource, so an empty dry run isn't enough. `scripts/aws-inventory.sh` stays as it is until decision 8 removes it. The Identity Center patterns leave the expected items, so its roles and sign-in provider are reported as unexpected. Identity Center without any assigned user leaves neither, so the documentation also checks the console.

**7. Lock down by hand, not with code.** Three console settings don't justify Terraform and a place to store its state. The settings are a zero-spend budget, Cost Anomaly Detection and S3 Block Public Access for the account. Not needed for an empty account: a KMS key, a CloudTrail trail (AWS keeps 90 days of event history for free), an access analyzer, encryption defaults in each region, GuardDuty, Security Hub, AWS Config, and GitHub login.

**8. Remove the AWS files at the end.** The inventory stays until its final run exits 0 on the locked account. Then the command, its tests, `config/aws/` and `docs/aws-account.md` go. The `account-inventory` spec is deleted from this change at the same time. Otherwise, archiving would copy it into the main specs, where it would describe a command that no longer exists. `account-security` is archived, because it stays true for the idle account.

This change doesn't wait for the monthly bills. chozian checks the next two after it is archived. If one shows a charge, Git history still has the inventory command.

**9. Tasks and specs that were removed.** The completed tasks for the OpenTofu tooling, `infra/bootstrap`, `infra/account`, Dependabot and their documentation are gone from `tasks.md`, because `adopt-oracle-cloud` deletes or replaces that work. Keeping them checked would suggest that the result still exists. The "Infrastructure code checks" requirement moved to `adopt-oracle-cloud`. The `infrastructure-state` spec will be rewritten for Oracle in `oci-tenancy-baseline`. Git history keeps the old versions.

## Risks / Trade-offs

- [aws-nuke runs against the wrong account] → The blocklist, the explicit target ID, the dedicated profile, and typing the account alias twice.
- [Cleanup deletes something that matters] → A check for data that can't be recreated, and a reviewed dry run.
- [chozian is locked out of root] → Register several security keys, and test a sign-in with each one before removing old MFA devices.
- [Working as root has no limits] → Short sessions, and sign out after each one. The account holds nothing else.
- [Something survives because neither tool covers it] → It can't cost money unnoticed: the inventory names billed services it doesn't cover, the zero-spend alert stays on, and chozian checks the next two bills. IAM, which grants access, is always covered in full.
- [Some deletions wait, such as 7 to 30 days for KMS keys] → Mark them as kept, so that the final inventory can exit 0. chozian checks in the console after the wait that they are gone.
- [The inventory's own $0.01 request can trigger the zero-spend alert] → Expected in a month with an inventory run. The bill check allows for this.
- [Cost data can be a day late] → The alerts are a warning, not a limit.

## Migration Plan

1. chozian secures root. This needs no code and can start now.
2. After `adopt-oracle-cloud`, merge the template, the expected items and the documentation. This changes nothing in AWS.
3. chozian takes the inventory, reviews a dry run and deletes.
4. chozian locks the account down and runs the final inventory.
5. When the final inventory exits 0, remove the AWS files and archive this change.

Rollback: repo changes can be reverted, and the lockdown settings can be changed by hand. Deleted resources can't be restored.
