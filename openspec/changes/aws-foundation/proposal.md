# Proposal

## Why

ROM builds need more disk, memory and time than GitHub-hosted runners offer, so they will run on EC2. Before anything can launch, AWS needs a way for GitHub to authenticate without stored keys, and a CI role that can do little harm if it is misused.

## What Changes

- Add a third OpenTofu module, `infra/foundation`. It uses the state storage and `lint` checks from `aws-account-baseline`.
- Trust GitHub's OIDC provider, for jobs in this repo's `aws-build` environment only.
- Add a CI role that can launch only the project's launch template, with limited instance types, disk size, image and network, and can terminate only project instances.
- Add a build instance role that can write only to that instance's own S3 prefix and be debugged through Session Manager.
- Add a network without inbound access, a launch template, and a private bucket for build outputs.
- Record the approved build handoff: a GitHub job launches the instance, the instance writes to S3, and GitHub reads the results. There is no self-hosted runner, because registering one would need a stored admin credential.
- Add a manual `aws-check` workflow that proves the role's limits with EC2 dry runs. It launches nothing.
- Allow the `aws-actions/configure-aws-credentials` action.

Out of scope: launching any instance, the shutdown timer, reaper, budget action and S3 expiry (`cost-guards`), and build scripts or instance user data (`build-spike`, `build-pipeline`). No workflow may launch an instance until `cost-guards` is in place and tested.

## Capabilities

### New Capabilities
- `aws-access`: who can get AWS credentials for this project, and what those credentials allow.
- `build-environment`: the network, machine configuration and output storage that builds run in.

### Modified Capabilities
None.

## Impact

- New files: `infra/foundation/`, `scripts/aws-check.sh`, `.github/workflows/aws-check.yml`, `docs/aws.md`.
- Changed files: `.github/dependabot.yml`, `config/github/actions.json`, `README.md`.
- chozian creates the AWS resources from their own machine. Agents have no AWS credentials.
- The action allowlist changes, so chozian must run `scripts/repo-settings.sh --apply`.
- Rollout must wait until `aws-account-baseline` is finished. The code can be written before that.
- Nothing in this change has a fixed monthly cost. S3 storage is negligible until builds run.
