# Tasks

Tasks marked **(chozian)** need AWS or GitHub admin access. Agents must not run them. Results stay out of this public repo.

Group 1 can start now. Group 2 starts after `adopt-oracle-cloud` is merged.

## 1. Secure root

- [ ] 1.1 **(chozian)** Register several security keys on root, then remove old MFA devices; verify a sign-in with each key before removing anything
- [ ] 1.2 **(chozian)** Delete all root access keys; verify that the security credentials page lists none
- [ ] 1.3 **(chozian)** Check the email address, phone number, payment method and security contact; verify that each one is current
- [ ] 1.4 **(chozian)** Open Cost Explorer once so that AWS prepares the cost data, and look at the last few months of bills by service and region; verify that every charge is noted for the inventory

## 2. Repo work

- [x] 2.1 Write `scripts/aws-inventory.sh` and its list of expected items; verify with a fake `aws` each scenario in the `account-inventory` spec, and that the script calls only an allowed list of read operations
- [x] 2.2 Document how to run it, read the results and mark items; verify the commands against the fake `aws`
- [ ] 2.3 Remove the Identity Center patterns from `config/aws/expected-items.txt`, and the Identity Center role from the clean account in `tests/inventory-lib.sh`; verify with a test that an Identity Center role and sign-in provider are now reported as unexpected
- [ ] 2.4 Add `config/aws/nuke-template.yaml` (design decision 5); verify that it is valid YAML, that every key exists in the configuration of aws-nuke 3.69.1, and that it contains no number that looks like an account ID
- [ ] 2.5 Rewrite `docs/aws-account.md` as secure root, sign in, inventory, delete, lock down and verify, with the safeguards in design decision 3 and the profiles in decision 4; verify each console path and command against current AWS and aws-nuke documentation, and that no step for Identity Center as the daily sign-in remains
- [ ] 2.6 With chozian's go-ahead, open the pull request; verify that `lint` passes on GitHub and that the diff contains no private data
- [ ] 2.7 **(chozian)** Review and merge the pull request

## 3. Inventory and dry run

- [ ] 3.1 **(chozian)** Sign in with `aws login` as root and run the inventory; verify that nothing is reported as unread, and check each uncovered billed service by hand
- [ ] 3.2 **(chozian)** Check for domains, DNS zones, S3 data and snapshots, and mark every unexpected item as keep or delete; verify that no item is left unmarked
- [ ] 3.3 **(chozian)** Install aws-nuke 3.69.1, set an account alias, and write the private config from the template, with a filter for each kept item; verify the archive's SHA-256, that no placeholder is left, that the blocklist names every other reachable account, and that `aws sts get-caller-identity --profile aws-retire` shows the target account
- [ ] 3.4 **(chozian)** Run aws-nuke without `--no-dry-run` and save the output outside the repo; verify that it lists no kept item. An agent may review a redacted copy

## 4. Delete and lock down

- [ ] 4.1 **(chozian)** Run aws-nuke with `--no-dry-run`, or delete by hand if only default networks were found; verify with another dry run that nothing deletable remains except pending deletions
- [ ] 4.2 **(chozian)** Delete by hand what aws-nuke doesn't cover, including IAM Identity Center if it is enabled; verify that the Identity Center console shows no instance
- [ ] 4.3 **(chozian)** Create the zero-spend budget and a Cost Anomaly Detection alert; verify that both are listed with the right email address
- [ ] 4.4 **(chozian)** Turn on S3 Block Public Access for the account; verify that all four settings are on
- [ ] 4.5 **(chozian)** Run the final inventory; verify that it exits 0
- [ ] 4.6 **(chozian)** Sign out with `aws logout --all`; verify that `aws sts get-caller-identity --profile aws-retire` fails

## 5. Remove the AWS files

Start when group 4 is finished.

- [ ] 5.1 Delete `scripts/aws-inventory.sh`, its tests, `tests/fake-bin/aws`, `config/aws/` and `docs/aws-account.md`, and replace the link in `README.md` with one line saying that the project once planned to use AWS; verify that `scripts/lint.sh` passes and that nothing outside `openspec/` refers to the deleted files
- [ ] 5.2 Delete `specs/account-inventory/` from this change and its entry in the proposal (design decision 8); verify that `openspec validate --all` passes
- [ ] 5.3 With chozian's go-ahead, open the pull request; verify that `lint` passes on GitHub
- [ ] 5.4 **(chozian)** Review and merge the pull request

## Workflow follow-up

- Archive this change as soon as group 5 is finished. The items below don't keep it open.
- **(chozian)** Check the bills of the next two full months for zero, apart from $0.01 for each inventory run in that month. If something else was charged, restore the inventory command from Git history and find the cause.
- **(chozian)** If items were kept only because their deletion was pending, check in the console after the wait that they are gone.
- Once builds on Oracle are proven, chozian can ask AWS Support to lower the EC2 quotas. This is optional.
