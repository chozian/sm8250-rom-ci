# Proposal

## Why

ROM builds will run on Oracle Cloud instead of AWS. The repo still contains AWS build infrastructure that was written but won't be used, OpenTofu tooling that can't lock state on Oracle, and an approval environment named after AWS. This must be cleaned up before any Oracle work starts.

## What Changes

- Record Oracle Cloud (US East, Ashburn) as the only build platform, with the decisions that later changes must follow.
- **BREAKING**: Delete the AWS infrastructure code in `infra/bootstrap/` and `infra/account/`. It was merged but never applied.
- Replace OpenTofu with Terraform in the pinned tools, the `lint` checks and their tests. Tool downloads can now be `.zip` files.
- Make the infrastructure checks independent of the cloud provider. They pass when the repo has no infrastructure code, which is the case after this change. They fail on code in a place or under a name they don't check, and pass no credential variables to a provider, apart from proxy settings.
- **BREAKING**: Replace the `aws-build` environment with two: `oci-build`, which needs chozian's approval, and `oci-watch`, which doesn't.
- State that agents can't start workflows. This matters more now that one environment has no reviewer.
- Keep `scripts/aws-inventory.sh` working by moving its region list out of the deleted code.
- Give OpenSpec the project context and rules that every later change needs.

Out of scope:

- Anything in Oracle: tenancy security and state storage (`oci-tenancy-baseline`), compartments, quotas, network and GitHub login (`oci-foundation`).
- Retiring the AWS account, and the rest of `docs/aws-account.md` (`aws-account-retire`).
- Secret scanning and Git hooks (`secret-guardrails`).
- Workflows that use the new environments.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `repository-settings`: the gated environments become `oci-build` and `release`, and `oci-watch` is added without a reviewer.
- `agent-access`: agents can't start workflows, and the approval scenario uses `oci-build`.
- `workflow-policy`: `lint` checks infrastructure code for any cloud, without credentials. This requirement moves here from `aws-account-retire`, which was called `aws-account-baseline`.

## Impact

- Deleted: `infra/`, `config/github/environments/aws-build.json`.
- New: `config/github/environments/oci-build.json` and `oci-watch.json`, `config/aws/regions.json` (moved).
- Changed: `scripts/tools.lock`, `scripts/fetch-tools.sh`, `scripts/check-infra.sh`, `scripts/aws-inventory.sh`, `config/aws/expected-items.txt`, their tests, `.github/dependabot.yml`, `.gitignore`, `README.md`, `docs/repo-settings.md`, `docs/roadmap.md`, `docs/aws-account.md`, `openspec/config.yaml`.
- `aws-account-retire` no longer has its own copy of the infrastructure check requirement or tasks for the deleted code. `aws-foundation` is obsolete and was removed.
- After the merge, chozian applies the settings, deletes the live `aws-build` environment and turns off admin bypass by hand.
- `lint` gets faster and needs less disk space, because it no longer downloads the AWS provider.
- Idle cost: none. This change creates no cloud resources.
