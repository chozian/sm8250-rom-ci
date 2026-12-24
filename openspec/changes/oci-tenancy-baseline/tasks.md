# Tasks

Tasks marked **(chozian)** need Oracle or GitHub admin access, or private knowledge. Agents must not run them. Results stay out of this public repo.

Groups 1 and 2 need no code and can start now. Group 3 starts after `secret-guardrails` and `adopt-oracle-cloud` are merged.

## 1. Inventory and sign-in

- [ ] 1.1 Write `docs/oracle-tenancy.md` for groups 1 and 2: read-only inventory commands, factors, emergency administrator, sign-on policy, sessions, credential review, Cloud Guard, quota check and lockout recovery; verify each console path, command and price against Oracle's current documentation
- [ ] 1.2 **(chozian)** Save an inventory outside the repo: all resources, each existing VM's settings and disks, users, groups, policies, credentials, subscribed regions and recent costs; verify that every existing VM is in it and that only the home region is subscribed
- [ ] 1.3 **(chozian)** Check the contact, payment and security notification addresses; verify that each one is current
- [ ] 1.4 **(chozian)** Register at least two factors for the daily administrator, trying a security key first; verify a separate sign-in with each factor
- [ ] 1.5 **(chozian)** Create the emergency administrator with its own factors and an email address in a different mailbox from the daily one, and store its recovery codes offline; verify a sign-in with a factor and one with a recovery code, that a message to its address arrives, then replace the used code
- [ ] 1.6 **(chozian)** With one session left open, check that the sign-on policy for the console is active and requires MFA from everyone; verify in a private browser window that a password alone isn't enough
- [ ] 1.7 **(chozian)** Install the Oracle CLI and sign in with `oci session authenticate`; verify that a read-only command works with `--auth security_token`, and that no API key was created
- [ ] 1.8 **(chozian)** Review users, groups, dynamic groups, policies, API keys, auth tokens, secret keys, SMTP credentials and OAuth clients, and remove what nothing uses; verify that no administrator has an API key and that the services on the existing VMs still work
- [ ] 1.9 **(chozian)** Review the existing VMs without changing them: open ports, old metadata endpoints, updates and backups; verify that each finding is noted privately
- [ ] 1.10 **(chozian)** Turn on Cloud Guard for the root compartment with Oracle's detector recipes and the responder recipe, and allow only the "Cloud Event" rule to run automatically; verify that every other responder rule is off or asks first

## 2. Quota check

- [ ] 2.1 **(chozian)** Run the quota check in design decision 10; verify that each forbidden launch fails with a quota error, that the allowed one succeeds, and that the time until a change takes effect is noted. **If a forbidden launch isn't refused by the quota, stop and tell the agent**
- [ ] 2.2 **(chozian)** Delete the test machine, its disk, the network, the quota policy and the compartment; verify with a resource search that nothing is left
- [ ] 2.3 **(chozian)** List the names of the compute quotas with `oci limits definition list`, and share only the names; verify that the list contains no limits or OCIDs

## 3. Repo work

- [ ] 3.1 Create `infra/tenancy` with the provider, its lock file, both compartments, the bucket, the lifecycle rule and its IAM policy; verify with mocked tests that the bucket is private and versioned, that only previous versions expire and not before 90 days, and that the policy covers only `rom/state`
- [ ] 3.2 Add budgets for the tenancy and for `rom`, each with an actual and a forecast alert; verify with mocked tests that both targets are right, and that the limits and address have no default value
- [ ] 3.3 Add the notification topic, email subscription and event rule for Cloud Guard findings; verify with a mocked test that the rule matches detected problems and sends them to the topic
- [ ] 3.4 Add the caps from design decision 11 with the names from task 2.3, including the E5 limit of 16 cores and 64 GB; verify with tests that a cap on a whole family, on A1 or on the free micro type fails, and that an E5 limit other than 16 cores and 64 GB fails, then have chozian compare the list with the private inventory
- [ ] 3.5 Add the `oci` backend for a signed-in session, without the namespace; verify that `terraform init` without the private file fails and names the missing namespace
- [ ] 3.6 Reject the types in design decision 9 in `scripts/check-infra.sh`; verify in `tests/test-infra.sh` a listed resource, a listed data source, a `.tf.json` file, and that similar names such as `oci_identity_domains_app_role` pass
- [ ] 3.7 Prove that `lint` can't use a real Oracle sign-in; verify with a fake `~/.oci/config` in a throwaway container that the checks on `infra/tenancy` never open it, and that an unmocked plan does, so the method is known to work
- [ ] 3.8 Add the `state` mode to `scripts/scan-secrets.sh`; verify in `tests/test-scan-secrets.sh` that a state with only OCIDs passes, that a fake client secret fails without being shown, and that empty input, invalid JSON and a failed scanner each fail
- [ ] 3.9 Add the `terraform` entry to `.github/dependabot.yml`; verify the file against the published Dependabot schema
- [ ] 3.10 Add the first run, daily changes, state recovery, stuck locks and the separate clone to `docs/oracle-tenancy.md`, and link it from `README.md`; verify the first run and the recovery steps with a throwaway module and local files where possible, and mark the steps that only chozian can test
- [ ] 3.11 Update the disk space in the Lint section of `docs/repo-settings.md`; verify by measuring a run with an empty cache
- [ ] 3.12 Run the full check, then open the pull request with chozian's go-ahead; verify that `scripts/lint.sh` and `openspec validate --all` pass, that `lint` passes on GitHub, and that the diff contains no private data
- [ ] 3.13 **(chozian)** Review and merge the pull request

## 4. First apply

- [ ] 4.1 **(chozian)** Make a separate clone that no sandbox can reach, and write the two private files; verify that both files are readable only by you
- [ ] 4.2 **(chozian)** Apply with local state, move the state to the bucket, and delete the local copies; verify that a plan shows no changes and that no state file is left in the clone
- [ ] 4.3 **(chozian)** Test locking: leave one apply waiting at its prompt and start a second one, then cancel both and run two plans in a row; verify that the second apply stops with a lock error, and that both plans get the lock
- [ ] 4.4 **(chozian)** Test a stuck lock by killing a waiting apply; verify that the next plan is refused, and works after the documented `terraform force-unlock`
- [ ] 4.5 **(chozian)** Test recovery by restoring the previous state version as documented; verify that a plan shows no changes
- [ ] 4.6 **(chozian)** Run `terraform plan -destroy`; verify that it fails and names the protected resources
- [ ] 4.7 **(chozian)** Scan the state with `scripts/scan-secrets.sh state`; verify that it reports a clean state
- [ ] 4.8 **(chozian)** Request the state file without signing in; verify that Oracle refuses it

## 5. Final checks

- [ ] 5.1 **(chozian)** Confirm the email subscription, then make a harmless change that Cloud Guard reports, such as adding a temporary group and policy; verify that the email arrives, and remove both
- [ ] 5.2 **(chozian)** Set a very low limit on the project budget and the tenancy budget for a day; verify that an email arrives for any budget with spending, then restore the limits with an apply
- [ ] 5.3 **(chozian)** Test the caps: try to launch a capped type and an E5 machine with 17 cores outside the project's compartments, then create and delete a VM of the same type and size as an existing one; verify that the first two are refused by a quota, that no quota stops the last (a service limit or missing capacity doesn't count), and that its disk is gone
- [ ] 5.4 **(chozian)** Take the inventory again and compare it with the first; verify that nothing changed on the existing VMs and that their services work
- [ ] 5.5 **(chozian)** Check that the lifecycle rule is active and that the reduced IAM policy is enough; verify by setting a short period on a temporary bucket in `rom/state`, checking a day or two later that an old version is gone and the current one isn't, and deleting that bucket

## Workflow follow-up

- About 90 days after the first apply, chozian checks that old state versions are being deleted. This doesn't keep the change open.
- Carry into `oci-foundation`: the result of the quota check, the time a quota change takes, and the rule that the `rom/state` compartment gets no access from GitHub or build machines. `oci-foundation` also limits compute in `rom/state`.
- Carry into every change with Terraform code: extend the list of rejected types when a new service can store a secret, and scan the state after each apply.
