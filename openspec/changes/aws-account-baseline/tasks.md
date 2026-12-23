# Tasks

Tasks marked **(chozian)** need AWS or GitHub admin access. Agents must not run them. Results stay out of this public repo.

## 1. Secure sign-in

- [x] 1.1 Write the sign-in and first-day sections of `docs/aws-account.md` and link it from `README.md`; verify each console path and command against current AWS documentation
- [ ] 1.2 **(chozian)** Update root's email, phone, payment method and security contact, set MFA, and delete root access keys; verify in the root security credentials page
- [ ] 1.3 **(chozian)** Create a simple budget alert by hand; verify that it is listed as active
- [ ] 1.4 **(chozian)** Enable IAM Identity Center in us-east-2, create an admin user with MFA, and run `aws configure sso`; verify that `aws sts get-caller-identity` shows the Identity Center role
- [ ] 1.5 **(chozian)** Deactivate all old IAM access keys, but don't delete them yet; verify that the new login still works

## 2. Inventory

- [x] 2.1 Write `scripts/aws-inventory.sh` and its list of expected items (design decision 3); verify with a fake `aws` each scenario in the `account-inventory` spec, and that the script calls only an allowed list of read operations
- [x] 2.2 Document how to run it, read the results and mark items; verify the commands against the fake `aws`

## 3. State and security code

- [x] 3.1 Add OpenTofu to `scripts/tools.lock`; verify that `scripts/fetch-tools.sh` installs it and that `tofu version` matches
- [x] 3.2 Extend `scripts/lint.sh` with format, validate and test checks for each directory in `infra/` (decision 11); verify with fixtures that bad formatting, invalid code, a failing test and a wrong provider hash each make it fail, and that an initialized `.terraform/` stays unchanged
- [x] 3.3 Write `infra/bootstrap` (state bucket with versioning, public access block, TLS-only policy and 90-day retention of old versions; KMS key with alias, rotation and `prevent_destroy`); verify with `tofu test` assertions on each property
- [x] 3.4 Add its `state.tf` with the S3 backend, native locking and enforced encryption; verify `lint` passes without AWS credentials
- [x] 3.5 Write `infra/account` with the settings in the `account-security` spec; verify with `tofu test` that each per-region setting covers every listed region, that the log bucket is private and keeps logs for one year, and that no address or limit is in the repo
- [x] 3.6 Add the `opentofu` ecosystem to `.github/dependabot.yml`; verify it against the published Dependabot schema
- [x] 3.7 Document bootstrap, state recovery, budget import and apply in `docs/aws-account.md`; verify the migration commands with a local backend and passphrase key, including that unencrypted state is refused afterwards
- [ ] 3.8 With chozian's go-ahead, open the PR; verify `lint` passes on GitHub
- [ ] 3.9 **(chozian)** Review and merge the PR

## 4. Cleanup

- [ ] 4.1 **(chozian)** Run the inventory; verify that nothing is reported as unread, and check each uncovered billed service by hand
- [ ] 4.2 **(chozian)** Mark every unexpected item as keep or delete, checking domains, DNS zones, S3 data and snapshots first; verify that no item is left unmarked
- [ ] 4.3 **(chozian)** Delete the marked resources, then old IAM users, keys and roles, then the default networks; verify that a new inventory shows only kept items and pending deletions

## 5. Apply and verify

- [ ] 5.1 **(chozian)** Bootstrap the state by following the documentation; verify that the plan is empty, that the downloaded state object is encrypted, and that no local state files remain
- [ ] 5.2 **(chozian)** Plan, review and apply `infra/account`, importing the budget; verify that a second plan is empty
- [ ] 5.3 **(chozian)** Check that a test disk created without options in an unused region is encrypted, then delete it, and find both events in the audit trail; verify that the credential report shows MFA and no keys on root
- [ ] 5.4 **(chozian)** Run the final inventory; verify that it exits 0

## Workflow follow-up

- Check the bill one full month after the cleanup for charges that shouldn't be there.
- Archive this change before the `aws-foundation` rollout starts.
