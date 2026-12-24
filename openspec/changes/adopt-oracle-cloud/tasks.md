# Tasks

Tasks marked **(chozian)** need admin access, an approval or knowledge that agents don't have. Agents must not run them.

## 1. Before starting

- [x] 1.1 **(chozian)** Confirm that nothing in `infra/` was ever applied to AWS; verify that no local state files exist in `infra/bootstrap` or `infra/account`
- [x] 1.2 **(chozian)** Approve `releases.hashicorp.com` and `www.hashicorp.com` for the agent sandbox; verify that an agent can download Terraform's `SHA256SUMS` file
- [ ] 1.3 Create a branch from the current `origin/main`; verify that `scripts/lint.sh` passes before any change

## 2. Remove the AWS build code

- [ ] 2.1 Move `infra/account/regions.json` to `config/aws/regions.json` with `git mv`, and update `scripts/aws-inventory.sh` and its message; verify that the inventory tests pass
- [ ] 2.2 Delete `infra/bootstrap/` and `infra/account/`, and the checks for them in `tests/test-infra.sh`; verify that `git ls-files infra` prints nothing and that nothing outside `openspec/` refers to the deleted paths
- [ ] 2.3 Remove the items of the deleted modules from `config/aws/expected-items.txt`, and update the clean account in `tests/inventory-lib.sh`; verify with a test that a bucket named `sm8250-rom-ci-state` is now reported as unexpected
- [ ] 2.4 Remove the state, security settings, code change and state recovery sections from `docs/aws-account.md`, and fix the text that refers to them; verify that no `tofu` command, `infra/` path or broken section reference remains
- [ ] 2.5 Remove the `opentofu` entry from `.github/dependabot.yml`; verify the file against the published Dependabot schema

## 3. Switch to Terraform

- [ ] 3.1 Add `.zip` support to `scripts/fetch-tools.sh`; verify with new cases in `tests/test-fetch-tools.sh` that a tool in a zip is installed and runs, that an altered zip is refused, and that a zip without the tool fails
- [ ] 3.2 Replace `tofu` with Terraform 1.17.3 in `scripts/tools.lock`, with the hash from `SHA256SUMS`; verify that file's signature with HashiCorp's published key, and that the installed `terraform version` matches
- [ ] 3.3 Change `scripts/check-infra.sh` to Terraform, turn off its update check, and pass when `infra/` is missing or empty; verify in `tests/test-infra.sh` both empty cases, and that the existing cases (format, invalid code, failing test, wrong provider hash, untouched `.terraform/`) still pass
- [ ] 3.4 Hide Oracle credentials as in design decision 5; verify by having the fake provider record its environment while fake `OCI_*` and `AWS_*` values are set, and checking that none of them reach it and that `TF_HOME_OVERRIDE` is an empty directory
- [ ] 3.5 Update the comments in `.gitignore`; verify with `git check-ignore` that `.terraform.tfstate.lock.info` is ignored, and add a case to `tests/test-policy.sh` that the file is rejected when it is added by force
- [ ] 3.6 Update the Lint section of `docs/repo-settings.md` (required tools including `unzip`, disk space, no cloud credentials); verify the disk space by measuring a run with an empty cache

## 4. Environments

- [ ] 4.1 Replace `aws-build.json` with `oci-build.json`, and add `oci-watch.json` with no reviewers and only `main` allowed; verify with the fake `gh` that apply creates both and a following check exits 0
- [ ] 4.2 Add tests for changes made by hand; verify that a reviewer removed from `oci-build`, a reviewer added to `oci-watch`, and a leftover `aws-build` are each reported as drift
- [ ] 4.3 Update the environment name in `tests/test-policy.sh`; verify that an `oci-watch` job with a `push` trigger fails the policy check
- [ ] 4.4 Update `docs/repo-settings.md`: the three environments and what each is for, turning off admin bypass on each, deleting an undeclared environment by hand, and an action allowlist example that isn't AWS; verify that the menu names match current GitHub documentation

## 5. Project context

- [ ] 5.1 Fill in `openspec/config.yaml` as in design decision 8; verify that `openspec instructions proposal --change adopt-oracle-cloud --json` returns the context and rules
- [ ] 5.2 Update `README.md` with the build platform, and describe the AWS document as covering an account that is being retired; verify that every link works
- [ ] 5.3 Search the repo for leftover names; verify that `tofu`, `opentofu` and `aws-build` appear only in `openspec/` and in the test for a leftover environment

## 6. Merge and roll out

- [ ] 6.1 Run the full check; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [ ] 6.2 With chozian's go-ahead, push the branch and open the pull request; verify that `lint` passes on GitHub and that the diff contains no private data
- [ ] 6.3 **(chozian)** Review and merge the pull request
- [ ] 6.4 **(chozian)** Run `scripts/repo-settings.sh --check`, then `--apply`; verify that the check lists only the environment changes, and that apply finishes without an error
- [ ] 6.5 **(chozian)** Check that the live `aws-build` environment holds no secrets, delete it under **Settings > Environments**, and turn off admin bypass on `oci-build` and `oci-watch`; verify that `--check` exits 0 and prints no note about admin bypass
- [ ] 6.6 From the sandbox, send a manual start request for `lint.yml` with the agent token; verify that GitHub answers 403. That workflow has no manual trigger, so nothing can start even if the token is too powerful

## Workflow follow-up

- Before archiving, check that `aws-account-baseline` (or `aws-account-retire`) no longer adds the "Infrastructure code checks" requirement. Two changes can't both add it.
- Carry into `oci-tenancy-baseline`: add the `terraform` entry to Dependabot, and prove with the real Oracle provider that `lint` can't read `~/.oci`.
- Carry into `oci-foundation`: close the `oci-watch` path described in the design's risks before storing a secret there, and test live that an agent can't approve a job waiting on `oci-build`. That test was planned in `aws-foundation`.
