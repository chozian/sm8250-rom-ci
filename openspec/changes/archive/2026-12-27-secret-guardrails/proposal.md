# Proposal

## Why

The repo is public, so anything pushed to a branch is public at once, even without a pull request. Deleting the branch doesn't reliably remove it. GitHub's push protection helps, but it doesn't block Oracle API keys or passwords, so secrets must be stopped before they leave the machine. This must be in place before any Oracle work creates secrets worth protecting.

## What Changes

- Add Git hooks that scan each commit, and everything about to be pushed, for secrets. They fail closed.
- Add detection rules for Oracle client secrets and for tenancy and user OCIDs, which the scanner's default rules miss.
- Block private words, such as an email address or an account ID, listed in an optional file outside the repo.
- Block state files, keystores and large files at commit time. Today `lint` finds the first two only after they are public, and nothing checks file size.
- Add one setup command that installs the hooks, for the maintainer's machine, agent sandboxes and contributors.
- Stop coding agents from bypassing or removing the hooks through their shell.
- Scan the full commit history in `lint` as a backstop.
- Document what to do after a leak: revoke first, then clean up.

Out of scope:

- Scanning workflow logs, artifacts, issues or pull request text. Hooks can't see them, so workflows must mask and avoid printing sensitive values.
- Full `lint` in the hooks. They stay fast, and the rest stays in CI.
- Betterleaks 2.x, whose command line and config changed. It gets its own evaluation.
- Rotating or storing any real credential.

## Capabilities

### New Capabilities

- `secret-scanning`: stops secrets, private words and unsafe files before they leave a developer's machine, and defines the response to a leak.

### Modified Capabilities

- `agent-access`: agents are stopped from skipping or removing the hooks.
- `workflow-policy`: `lint` scans the commit history for secrets.

## Impact

- New: `.betterleaks.toml`, `.pre-commit-config.yaml`, `.claude/settings.json`, `scripts/scan-secrets.sh`, `scripts/prek.sh`, `scripts/setup-hooks.sh`, `scripts/agent-guard.sh`, `scripts/forbidden-files.sh`, `docs/secrets.md`, and tests.
- Changed: `scripts/tools.lock` (adds `prek` and `betterleaks`), `scripts/fetch-tools.sh` (can fetch named tools only), `scripts/check-policy.sh`, `scripts/lint.sh`, `.github/workflows/lint.yml` (full Git history), `README.md`.
- `adopt-oracle-cloud` also edits `tools.lock`, `fetch-tools.sh` and `README.md`. This change is implemented first.
- After the merge, everyone runs the setup command once per clone. Nothing changes in GitHub settings.
- Idle cost: none. This change creates no cloud resources.
