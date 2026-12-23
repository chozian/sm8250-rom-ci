# Proposal

## Why

ROM builds need more disk, memory and time than GitHub-hosted runners offer, so they will run on EC2. Before anything can launch, AWS needs infrastructure as code with protected state, a way for GitHub to authenticate without stored keys, and a CI role that can do little harm if it is misused.

## What Changes

- Add OpenTofu code in two parts: a small bootstrap (state bucket and encryption key) and the foundation (everything else). State is encrypted before it leaves the maintainer's machine.
- Trust GitHub's OIDC provider, for jobs in this repo's `aws-build` environment only.
- Add a CI role that can launch only the project's launch template, with limited instance types, disk size, image and network, and can terminate only project instances.
- Add a build instance role that can write only to that instance's own S3 prefix and be debugged through Session Manager.
- Add a network without inbound access, a launch template, and a private bucket for build outputs.
- Record the approved build handoff: a GitHub job launches the instance, the instance writes to S3, and GitHub reads the results. There is no self-hosted runner, because registering one would need a stored admin credential.
- Add a manual `aws-check` workflow that proves the role's limits with EC2 dry runs. It launches nothing.
- Extend `lint` to check the OpenTofu code, and Dependabot to update its provider.
- Allow the `aws-actions/configure-aws-credentials` action.

Out of scope: launching any instance, the shutdown timer, reaper, budget action and S3 expiry (`cost-guards`), and build scripts or instance user data (`build-spike`, `build-pipeline`). No workflow may launch an instance until `cost-guards` is in place and tested.

## Capabilities

### New Capabilities
- `infrastructure-state`: how infrastructure state is stored, encrypted, locked and recovered.
- `aws-access`: who can get AWS credentials for this project, and what those credentials allow.
- `build-environment`: the network, machine configuration and output storage that builds run in.

### Modified Capabilities
- `workflow-policy`: `lint` also checks infrastructure code.

## Impact

- New files: `infra/bootstrap/`, `infra/foundation/`, `scripts/aws-check.sh`, `.github/workflows/aws-check.yml`, `docs/aws.md`.
- Changed files: `scripts/lint.sh`, `scripts/tools.lock`, `.github/dependabot.yml`, `config/github/actions.json`, `README.md`.
- chozian creates the AWS resources from their own machine. Agents have no AWS credentials.
- The action allowlist changes, so chozian must run `scripts/repo-settings.sh --apply`.
- Idle cost is about $1 per month for the KMS key, plus up to $2 per month after its first two yearly rotations. S3 storage is negligible until builds run.
- `lint` downloads the AWS provider (about 780 MB unpacked), which adds roughly 15 seconds or more to each CI run.
