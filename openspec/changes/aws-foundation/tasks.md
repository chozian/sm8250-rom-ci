# Tasks

Tasks marked **(chozian)** need AWS admin access, GitHub admin access or an approval. Agents must not run them.

## 1. Tooling

- [ ] 1.1 Add OpenTofu to `scripts/tools.lock`; verify `scripts/fetch-tools.sh` installs it and that `tofu version` matches
- [ ] 1.2 Extend `scripts/lint.sh` with format, validate and test checks for each directory in `infra/`, as in design decision 11; verify with fixtures that bad formatting, invalid code, a failing test and a wrong provider hash each make it fail, and that an initialized `.terraform/` stays unchanged
- [ ] 1.3 Add the `opentofu` ecosystem for both `infra/` directories to `.github/dependabot.yml`; verify it against the published Dependabot schema

## 2. Bootstrap code

- [ ] 2.1 Write `infra/bootstrap` (state bucket with versioning, public access block, TLS-only policy and 90-day retention of old versions; KMS key with alias, rotation and `prevent_destroy`); verify with `tofu test` assertions on each property
- [ ] 2.2 Add `state.tf` with the S3 backend, native locking and enforced encryption; verify `lint` passes without AWS credentials
- [ ] 2.3 Write the bootstrap, state recovery and rollback sections of `docs/aws.md`, and link it from `README.md`; verify the migration commands with a local backend and passphrase key, including that unencrypted state is refused afterwards

## 3. Foundation code

- [ ] 3.1 Add the backend, provider, default tags and network (design decision 8); verify with `tofu test` that no security group allows inbound traffic and no NAT gateway exists
- [ ] 3.2 Add the build output bucket (private, encrypted, TLS only); verify with `tofu test`
- [ ] 3.3 Add the build instance role and profile (decisions 6 and 7); verify with `tofu test` that the policy contains only the listed actions and the per-instance prefix
- [ ] 3.4 Add the launch template with the pinned image, and the spot service-linked role; verify with `tofu test` each property in the `build-environment` spec
- [ ] 3.5 Add the OIDC provider and CI role (decisions 4 and 5); verify with `tofu test` the exact subject and audience, the conditions on each resource type, and the absence of IAM, template and state permissions. Confirm that adding a wildcard to the subject makes `lint` fail
- [ ] 3.6 Document plan, apply, image updates, the service-linked role import and Session Manager access in `docs/aws.md`; verify each command's syntax with the pinned tool versions

## 4. Access check

- [ ] 4.1 Write `scripts/aws-check.sh`: one approved dry run each for on-demand and spot, and one denied dry run for each restricted value in the `aws-access` spec; verify with a fake `aws` that a wrong result or an unexpected error makes it fail, and that every EC2 launch call includes `--dry-run`
- [ ] 4.2 Add `.github/workflows/aws-check.yml` (`workflow_dispatch` only, `aws-build` environment, `id-token: write` on the job only, pinned actions); verify `scripts/lint.sh` passes
- [ ] 4.3 Add `aws-actions/configure-aws-credentials@*` to `config/github/actions.json`; verify `scripts/repo-settings.sh --check` reports only this difference
- [ ] 4.4 With chozian's go-ahead, push the branch and open the PR using the agent token; verify that both succeed with a workflow file included (this covers the "Normal agent work" scenario from `agent-access`)

## 5. Rollout

- [ ] 5.1 **(chozian)** Finish the private AWS account checklist; verify `aws sts get-caller-identity` works through IAM Identity Center
- [ ] 5.2 **(chozian)** Review and merge the PR, then run `scripts/repo-settings.sh --apply`; verify that a following `--check` exits 0 (this also proves that apply accepts the maintainer login)
- [ ] 5.3 **(chozian)** Bootstrap the state by following `docs/aws.md`; verify that the plan is empty, that the downloaded state object is encrypted, and that no local state files remain
- [ ] 5.4 **(chozian)** Plan, review and apply `infra/foundation`; verify that a second plan is empty
- [ ] 5.5 **(chozian)** Save the CI role ARN as the `aws-build` environment secret `AWS_ROLE_ARN`; verify it is listed on that environment

## 6. Live verification

- [ ] 6.1 **(chozian)** Start `aws-check` and leave it waiting for approval; continue with 6.2
- [ ] 6.2 From the sandbox, try to approve the waiting job with the agent token; verify that GitHub denies it and the job keeps waiting (this covers the "Agent approves a deployment" scenario from `agent-access`)
- [ ] 6.3 **(chozian)** Approve the job; verify that every check passes, that no instance was launched, and that the account ID doesn't appear in the log

## Workflow follow-up

- Before archiving, record any dry-run result that differed from the design.
- Carry into `cost-guards`: test on a real instance that uploads outside its own prefix are denied and that Session Manager works. Add output expiry to the bucket.
