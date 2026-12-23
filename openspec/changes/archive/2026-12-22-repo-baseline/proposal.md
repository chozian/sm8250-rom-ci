# Proposal

## Why

The repo runs on GitHub defaults: `main` is unprotected, any action can run, there are no environments, and returning outside contributors can run workflows without approval. Later changes will let workflows spend money in AWS and publish releases, so the controls must exist first and must be reproducible from code.

## What Changes

- Add GitHub settings as JSON files, plus one idempotent script that checks for drift (default) or applies the files.
- Protect `main`: pull request required, passing `lint` required, linear history, no force-push or deletion, no bypass. Required approvals stay at 0 because the only maintainer can't approve their own PR.
- Protect tags: anyone with write access can create a tag, but nobody can move or delete one.
- Enable immutable releases, so published assets can't be swapped. This is an addition to the original requirements.
- Create the environments `aws-build` and `release`, both limited to `main` and both requiring chozian's approval.
- Restrict Actions to GitHub-owned actions pinned to full SHAs. Require approval for all outside contributors' workflow runs.
- Allow squash merges only, delete merged branches, and turn off the unused wiki and projects features.
- Add a `lint` workflow and a matching local command, covering workflows, shell scripts, JSON, workflow policy and forbidden files.
- Add Dependabot updates for actions, and a `.gitignore` for state, keys and blobs.
- Replace the agents' admin-capable GitHub token with a repo-scoped token that can't change settings or approve deployments.

Out of scope: AWS resources, OIDC trust, build or release workflows, and a choice between the S3 handoff and a self-hosted runner. Nothing here depends on that choice.

## Capabilities

### New Capabilities
- `repository-settings`: GitHub settings declared in the repo, with drift detection and a controlled way to apply them.
- `workflow-policy`: rules every workflow and committed file must meet, enforced before merge.
- `agent-access`: limits on what coding agents can do to this repo with their GitHub credential.

### Modified Capabilities

None.

## Impact

- New files: `config/github/`, `scripts/`, `tests/`, `.github/workflows/lint.yml`, `.github/dependabot.yml`, `.gitignore`, `docs/repo-settings.md`. `README.md` is updated.
- Live GitHub settings change when chozian runs the apply command. Agents never run it.
- After that, direct pushes to `main` stop working for everyone, including chozian.
- Later changes must add any non-GitHub action (for example `aws-actions/*`) to the allowlist.
- The name `aws-build` becomes part of the AWS OIDC subject. Renaming it later breaks the AWS trust policy.
