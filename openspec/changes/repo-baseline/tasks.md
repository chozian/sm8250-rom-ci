# Tasks

Tasks marked **(chozian)** change live settings or credentials. Agents must not run them.

## 1. Linting

- [x] 1.1 Add `.gitignore` for OpenTofu state and plans, keys, keystores and proprietary blobs; verify with `git check-ignore` on one sample path per category
- [x] 1.2 Add `scripts/lint.sh` with SHA-256-pinned actionlint, shellcheck, zizmor and yq, plus JSON validation; verify it passes on the repo and stops when a recorded hash is altered
- [x] 1.3 Add the workflow policy and forbidden-file checks with passing and failing fixtures; verify a test exists and passes for each failure scenario in `specs/workflow-policy/spec.md`
- [x] 1.4 Add `.github/workflows/lint.yml` (job `lint`, on `pull_request` and pushes to `main`, `permissions: {}` at top level, `contents: read` on the job, checkout pinned by SHA without persisted credentials); verify `scripts/lint.sh` passes on it
- [x] 1.5 Add `.github/dependabot.yml` for `github-actions`, weekly with a cooldown; verify it against the published Dependabot schema
- [x] 1.6 Make `scripts/check-policy.sh` exit 2 with a clear message when `yq` is missing; verify with a test that runs it without `yq` on `PATH`

## 2. Settings as code

- [x] 2.1 Add the declarations in `config/github/` as described in design decisions 2-4; verify every key against GitHub's API description
- [x] 2.2 Implement `scripts/repo-settings.sh --check`; verify with fake-`gh` tests for in sync, drift, undeclared object, denied read and hidden bypass actors, each asserting the exit code and zero writes
- [x] 2.3 Implement `--apply`; verify with fake-`gh` tests for first apply, no-op second apply, and refusal without admin rights
- [x] 2.4 Run the tests from `scripts/lint.sh`; verify a deliberately broken test makes it fail
- [x] 2.5 Run `--check` read-only against the live repo; verify the reported drift matches the live state listed in design.md
- [x] 2.6 Write `docs/repo-settings.md` (check, apply, the manual admin-bypass step, emergency ruleset procedure, agent token permissions) and link it from `README.md`; verify each command runs as written, except the ones reserved for chozian

## 3. Rollout

- [x] 3.1 Get chozian's approval, then push a branch and open the PR; verify `lint` passes on GitHub
- [x] 3.2 **(chozian)** Review and merge the PR; verify `lint` passes on `main`
- [x] 3.3 **(chozian)** Run `--check`, then `--apply`, then `--check` from WSL; verify the last run exits 0
- [x] 3.4 **(chozian)** Turn off "Allow administrators to bypass" on both environments in the web UI; verify it shows as off
- [x] 3.5 **(chozian)** Create the fine-grained token from design decision 7 and replace the sandbox's `github` secret; verify the sandbox can still fetch from the repo

## 4. Live verification

- [x] 4.1 Verify `gh api repos/chozian/sm8250-rom-ci/rules/branches/main` lists all five rule types, and that the ruleset reports `current_user_can_bypass: never`
- [x] 4.2 From the sandbox, verify the token has no classic scopes, is denied `GET .../rulesets/{id}/history` (a read that needs Administration write), and that `--apply` refuses to start
- [x] 4.3 Open a small PR from the sandbox with the new token; verify that push and PR creation work and that merging is blocked until `lint` passes

## Workflow follow-up

- Archive the change after task 1.6. It was verified against the specs on 2026-12-22 with no critical issues. Two `agent-access` scenarios are not yet tested live, as listed below.
- "Normal agent work": add a task to the first change that adds or edits a workflow, to verify that an agent can push it with the new token.
- "Agent approves a deployment": add a task to the change that first runs a job in `aws-build`, to verify that GitHub denies an agent's approval and the job keeps waiting.
