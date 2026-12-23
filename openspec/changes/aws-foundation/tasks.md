# Tasks

Tasks marked **(chozian)** need AWS admin access, GitHub admin access or an approval. Agents must not run them.

## 1. Foundation code

- [ ] 1.1 Add the encrypted backend, provider, default tags and network (design decision 6), and the new directory to Dependabot; verify that `lint` passes, and with `tofu test` that no security group allows inbound traffic and no NAT gateway exists
- [ ] 1.2 Add the build output bucket (private, encrypted, TLS only); verify with `tofu test`
- [ ] 1.3 Add the build instance role and profile (decisions 4 and 5); verify with `tofu test` that the policy contains only the listed actions and the per-instance prefix
- [ ] 1.4 Add the launch template with the pinned image, and the spot service-linked role; verify with `tofu test` each property in the `build-environment` spec
- [ ] 1.5 Add the OIDC provider and CI role (decisions 2 and 3); verify with `tofu test` the exact subject and audience, the conditions on each resource type, and the absence of IAM, template and state permissions. Confirm that adding a wildcard to the subject makes `lint` fail
- [ ] 1.6 Document plan, apply, rollback, image updates, the service-linked role import and Session Manager access in `docs/aws.md`, and link it from `README.md`; verify each command's syntax with the pinned tool versions

## 2. Access check

- [ ] 2.1 Write `scripts/aws-check.sh`: one approved dry run each for on-demand and spot, and one denied dry run for each restricted value in the `aws-access` spec; verify with a fake `aws` that a wrong result or an unexpected error makes it fail, and that every EC2 launch call includes `--dry-run`
- [ ] 2.2 Add `.github/workflows/aws-check.yml` (`workflow_dispatch` only, `aws-build` environment, `id-token: write` on the job only, pinned actions); verify `scripts/lint.sh` passes
- [ ] 2.3 Add `aws-actions/configure-aws-credentials@*` to `config/github/actions.json`; verify `scripts/repo-settings.sh --check` reports only this difference
- [ ] 2.4 With chozian's go-ahead, push the branch and open the PR using the agent token; verify that both succeed with a workflow file included (this covers the "Normal agent work" scenario from `agent-access`)

## 3. Rollout

- [ ] 3.1 **(chozian)** Confirm that `aws-account-baseline` is finished; verify that the account inventory exits 0
- [ ] 3.2 **(chozian)** Review and merge the PR, then run `scripts/repo-settings.sh --apply`; verify that a following `--check` exits 0 (this also proves that apply accepts the maintainer login)
- [ ] 3.3 **(chozian)** Plan, review and apply `infra/foundation`; verify that a second plan is empty
- [ ] 3.4 **(chozian)** Save the CI role ARN as the `aws-build` environment secret `AWS_ROLE_ARN`; verify it is listed on that environment

## 4. Live verification

- [ ] 4.1 **(chozian)** Start `aws-check` and leave it waiting for approval; continue with 4.2
- [ ] 4.2 From the sandbox, try to approve the waiting job with the agent token; verify that GitHub denies it and the job keeps waiting (this covers the "Agent approves a deployment" scenario from `agent-access`)
- [ ] 4.3 **(chozian)** Approve the job; verify that every check passes, that no instance was launched, and that the account ID doesn't appear in the log

## Workflow follow-up

- Before archiving, record any dry-run result that differed from the design.
- Carry into `cost-guards`: test on a real instance that uploads outside its own prefix are denied and that Session Manager works. Add output expiry to the bucket.
