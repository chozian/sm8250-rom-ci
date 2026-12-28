# Tasks

Tasks marked **(chozian)** need admin access, an approval or knowledge that agents don't have. Agents must not run them.

## 1. Before starting

- [x] 1.1 **(chozian)** Confirm that nothing in `infra/` was ever applied to AWS; verify that no local state files exist in `infra/bootstrap` or `infra/account`
- [x] 1.2 **(chozian)** Approve `releases.hashicorp.com` and `www.hashicorp.com` for the agent sandbox; verify that an agent can download Terraform's `SHA256SUMS` file
- [x] 1.3 Create a branch from the current `origin/main`; verify that `scripts/lint.sh` passes before any change

## 2. Remove the AWS build code

- [x] 2.1 Move `infra/account/regions.json` to `config/aws/regions.json` with `git mv`, and update `scripts/aws-inventory.sh` and its message; verify that the inventory tests pass
- [x] 2.2 Delete `infra/bootstrap/` and `infra/account/`, and the checks for them in `tests/test-infra.sh`; verify that `git ls-files infra` prints nothing and that nothing outside `openspec/` refers to the deleted paths
- [x] 2.3 Remove the items of the deleted modules from `config/aws/expected-items.txt`, and update the clean account in `tests/inventory-lib.sh`; verify with a test that a bucket named `sm8250-rom-ci-state` is now reported as unexpected
- [x] 2.4 Remove the state, security settings, code change and state recovery sections from `docs/aws-account.md`, and fix the text that refers to them; verify that no `tofu` command, `infra/` path or broken section reference remains
- [x] 2.5 Remove the `opentofu` entry from `.github/dependabot.yml`; verify the file against the published Dependabot schema

## 3. Switch to Terraform

- [x] 3.1 Add `.zip` support to `scripts/fetch-tools.sh`; verify with new cases in `tests/test-fetch-tools.sh` that a tool in a zip is installed and runs, that an altered zip is refused, and that a zip without the tool fails
- [x] 3.2 Replace `tofu` with Terraform 1.17.3 in `scripts/tools.lock`, with the hash from `SHA256SUMS`; verify that file's signature with HashiCorp's published key, and that the installed `terraform version` matches
- [x] 3.3 Change `scripts/check-infra.sh` to Terraform, turn off its update check, and pass when `infra/` is missing or empty; verify in `tests/test-infra.sh` both empty cases, and that the existing cases (format, invalid code, failing test, wrong provider hash, untouched `.terraform/`) still pass
- [x] 3.4 Hide Oracle credentials as in design decision 5; verify by having the fake provider record its environment while fake `OCI_*` and `AWS_*` values are set, and checking that none of them reach it and that `TF_HOME_OVERRIDE` is an empty directory
- [x] 3.5 Update the comments in `.gitignore`; verify with `git check-ignore` that `.terraform.tfstate.lock.info` is ignored, and add a case to `tests/test-policy.sh` that the file is rejected when it is added by force
- [x] 3.6 Update the Lint section of `docs/repo-settings.md` (required tools including `unzip`, disk space, no cloud credentials); verify the disk space by measuring a run with an empty cache

## 4. Environments

- [x] 4.1 Replace `aws-build.json` with `oci-build.json`, and add `oci-watch.json` with no reviewers and only `main` allowed; verify with the fake `gh` that apply creates both and a following check exits 0
- [x] 4.2 Add tests for changes made by hand; verify that a reviewer removed from `oci-build`, a reviewer added to `oci-watch`, and a leftover `aws-build` are each reported as drift
- [x] 4.3 Update the environment name in `tests/test-policy.sh`; verify that an `oci-watch` job with a `push` trigger fails the policy check
- [x] 4.4 Update `docs/repo-settings.md`: the three environments and what each is for, turning off admin bypass on each, deleting an undeclared environment by hand, and an action allowlist example that isn't AWS; verify that the menu names match current GitHub documentation

## 5. Project context

- [x] 5.1 Fill in `openspec/config.yaml` as in design decision 8; verify that `openspec instructions proposal --change adopt-oracle-cloud --json` returns the context and rules
- [x] 5.2 Update `README.md` with the build platform, and describe the AWS document as covering an account that is being retired; verify that every link works
- [x] 5.3 Search the repo for leftover names; verify that `tofu`, `opentofu` and `aws-build` appear only in `openspec/` and in the test for a leftover environment (7.9 later adds the OpenTofu file names to the infrastructure check, its test and its documentation)

## 6. Merge and roll out

- [x] 6.1 Run the full check; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 6.2 With chozian's go-ahead, push the branch and open the pull request; verify that `lint` passes on GitHub and that the diff contains no private data
- [x] 6.3 **(chozian)** Review and merge the pull request
- [x] 6.4 **(chozian)** Run `scripts/repo-settings.sh --check`, then `--apply`; verify that the check lists only the environment changes, and that apply finishes without an error
- [x] 6.5 **(chozian)** Check that the live `aws-build` environment holds no secrets, delete it under **Settings > Environments**, and turn off admin bypass on `oci-build` and `oci-watch`; verify that `--check` exits 0 and prints no note about admin bypass
- [x] 6.6 From the sandbox, send a manual start request for `lint.yml` with the agent token; verify that GitHub answers 403. That workflow has no manual trigger, so nothing can start even if the token is too powerful

## 7. Gaps found by verification

- [x] 7.1 On a new branch from `main`, reject Terraform code outside `infra/<module>/` and its `tests/` in `scripts/check-infra.sh`; verify in `tests/test-infra.sh` that code directly in `infra/` (alone and beside a valid module) and in `infra/modules/x/` fails and names the file, and that tests in both allowed places still run
- [x] 7.2 Run Terraform with only the allowed variables from design decision 5; verify with the fake provider that fake `AWS_*`, `OCI_*`, `GOOGLE_*`, `ARM_*`, `GH_TOKEN` and made-up variables don't reach it, and that `HOME` and `TF_HOME_OVERRIDE` are empty directories
- [x] 7.3 Update the Lint section of `docs/repo-settings.md` with the allowed locations and the credential rule; verify that it matches the script
- [x] 7.4 Run the full check; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 7.5 Search the whole repo for Terraform code in `scripts/check-infra.sh`, using tracked files and new files that Git doesn't ignore; verify in `tests/test-infra.sh` that `terraform/main.tf` fails and is named, both without `infra/` and beside a valid module, and that an ignored `.terraform/` still doesn't count as code
- [x] 7.6 Reject symbolic links in `infra/`, and `infra/` itself as a link; verify in `tests/test-infra.sh` that a linked module (alone and beside a valid module), a linked file and a linked `infra/` each fail and are named
- [x] 7.7 Update the Lint section of `docs/repo-settings.md` with both rules, and add the two `oci-foundation` reminders from the workflow follow-up to its row in `docs/roadmap.md`; verify that the documents match the script and the design's risks
- [x] 7.8 Run the full check again; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 7.9 Reject file names that Terraform doesn't load in `scripts/check-infra.sh`, as in design decision 9; verify in `tests/test-infra.sh` that `.bad.tf`, `bad.tofu` and `tests/a.tftest.txt` in a valid module each fail and are named, that `bad.tofu` outside `infra/` fails too, and that `.tftest.hcl` and `.tftest.json` tests still run
- [x] 7.10 Update the Lint section of `docs/repo-settings.md` with the file name rule; verify that it matches the script
- [x] 7.11 Run the full check again; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 7.12 Reject the remaining unchecked file names in `scripts/check-infra.sh`, as in design decision 9; verify in `tests/test-infra.sh` that `MAIN.TF`, `a.tfquery.hcl`, `a.tfstack.hcl`, `a.tfcomponent.json` and `a.tfmigrate.hcl` each fail and are named, that `MAIN.TF` and `a.tfquery.hcl` also fail without any other code, and that a module with a `.tfmock.hcl` file and its `.terraform.lock.hcl` still passes
- [x] 7.13 Update the file name rule in the Lint section of `docs/repo-settings.md`; verify that it matches the script
- [x] 7.14 Run the full check again; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 7.15 Add the `TF_CLI_CONFIG_FILE` exception to the credential rule in the Lint section of `docs/repo-settings.md`; verify that it matches the script and design decision 5
- [x] 7.16 Run the full check again; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 7.17 With chozian's go-ahead, push the branch and open the pull request; verify that `lint` passes on GitHub and that the diff contains no private data
- [x] 7.18 **(chozian)** Review and merge the pull request

## Workflow follow-up

- Before archiving, check that `aws-account-retire` still doesn't add the "Infrastructure code checks" requirement. Two changes can't both add it.
- Carry into `oci-tenancy-baseline`: add the `terraform` entry to Dependabot, and prove with the real Oracle provider that `lint` can't read `~/.oci`.
- Carry into `oci-foundation`: close the `oci-watch` path described in the design's risks before storing a secret there, and test live that an agent can't approve a job waiting on `oci-build`. That test was planned in `aws-foundation`.
