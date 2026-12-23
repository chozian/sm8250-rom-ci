# Design

## Context

See proposal.md for motivation. Facts checked on 2026-12-21:

- The repo is owned by a user account, so there are no teams. Reviewer `chozian` has ID 8964112.
- Live state: no rulesets or environments, `allowed_actions: all`, SHA pinning not required, fork approval `first_time_contributors`, default workflow token already read-only. Secret scanning, push protection, Dependabot alerts and security updates are already on.
- The OIDC subject prefix is `repo:chozian@8964112/sm8250-rom-ci@1506526288`.
- Agents share the maintainer's GitHub identity, so only the token's own permissions can separate them from the maintainer.
- GitHub's API description covers every setting below, with one exception: it has no input for the environment option "Allow administrators to bypass".

## Goals / Non-Goals

**Goals:** use one source of truth for settings, need nothing beyond `bash`, `gh` and `jq` to apply it, and keep one test-covered script small enough to review.

**Non-Goals:** managing repos other than this one, deleting undeclared objects, running apply from CI, and scheduled drift checks. A CI drift check would need a stored admin-read credential.

## Decisions

**1. A script over the OpenTofu GitHub provider.** The provider would need a state backend, and that doesn't exist until `aws-foundation`. The cost is that we write our own comparison code. Compare only declared keys, so new GitHub fields don't show up as drift.

**2. Layout.** `config/github/` holds `repository.json`, `actions.json`, `security.json`, `environments/*.json` and `rulesets/*.json`. `scripts/repo-settings.sh` takes `--check` (default) or `--apply`. Rulesets are matched by name, then created with POST or updated with PUT. Before its first write, apply checks `.permissions.admin` on the repo. That field may describe the user and not a fine-grained token's limits, so apply also requires a successful read of `/rulesets/{id}/history` on an existing ruleset, which needs Administration write. (`bypass_actors` doesn't work for this test: on 2026-12-22 GitHub returned it to a token with only Administration read.) If no ruleset exists yet, this test can't run, and GitHub's own denial of the first write is the only stop. Inside a declared environment, undeclared branch policies are removed, because an extra policy would weaken the gate.

**3. Rulesets, not classic branch protection.** Rulesets also cover tags, and an empty bypass list applies to admins too.
- `main`: `deletion`, `non_fast_forward`, `required_linear_history`, `pull_request` (0 approvals, squash only, threads resolved), `required_status_checks` (`lint`, strict, limited to the GitHub Actions app).
- `tags`: `update`, `deletion` and `non_fast_forward` on all tags. Creation stays open because the release job must create tags with `GITHUB_TOKEN`.

**4. Environments use a custom branch policy naming `main`.** The alternative, `protected_branches: true`, fails open: GitHub documents that if no classic branch protection rule exists, all branches can deploy, and this design uses rulesets instead. "Prevent self-review" stays off. The admin-bypass option is a documented manual step in the web UI. Check reports its value if the API returns it.

**5. No third-party actions in `lint`.** `scripts/lint.sh` downloads pinned release binaries of actionlint, shellcheck, zizmor and yq, and verifies each SHA-256. CI and local runs use the same script. The only action is `actions/checkout`. The alternative, wrapper actions, would widen the allowlist and split local from CI behavior. The cost is that Dependabot doesn't update these tools, so they need manual bumps, and the script supports only Linux x86_64.

**6. Custom policy checks only where the linters stop.** zizmor covers dangerous triggers and unpinned actions. A short yq-based check covers top-level `permissions: {}` and manual-only privileged workflows. `git ls-files` covers forbidden files. zizmor runs offline, so it needs no token.

**7. Fine-grained agent token.** Limited to this repo, 90-day expiry:

| Permission | Level | Reason |
|---|---|---|
| Contents, Pull requests, Workflows | write | Push branches and open PRs |
| Actions | read | Read runs and logs. Write would allow dispatching workflows |
| Administration | read | Run `--check`, which can verify every setting. Write would allow changing them |
| Deployments, Environments, Secrets | none | Deployments write can approve gated jobs |

GitHub's permission data confirms that approving a pending deployment needs Deployments write, and that changing rulesets or environments needs Administration write.

On 2026-12-22 chozian confirmed on the token page that the token covers only this repo and has no Deployments permission.

**8. Tests use a fake `gh`.** `tests/` puts a stub on `PATH` that serves recorded responses and logs writes. This proves "check never writes" and "second apply is a no-op" without touching the live repo.

## Risks / Trade-offs

- [Agents can still merge their own PRs once `lint` passes, because Contents write allows it and 0 approvals are required] → The `aws-build` and `release` approvals are the real gate. Review the commit, not only the button. Enforcing human review would need a separate bot identity for agents.
- [Contents write also lets an agent create tags and releases directly, bypassing the `release` environment] → Accepted for now. `release-publish` will add provenance attestations, so releases not made by the workflow can be recognized.
- [A pull request can weaken `lint` itself] → Same mitigation: review changes to `scripts/`, `config/` and `.github/`.
- [No bypass means a broken `lint` blocks all merges] → chozian disables the ruleset, fixes `lint`, and runs apply again. Check shows the drift meanwhile.
- [An immutable release with a bad asset can't be repaired] → Always create a draft and verify it before publishing. If it is still wrong, publish a new version.
- [Strict status checks force branches to be updated before merging] → Acceptable at this PR volume.

## Migration Plan

1. Merge the implementation PR while `main` is still unprotected. Its `lint` run makes the check name known to GitHub.
2. chozian runs `--check`, reviews the drift, then runs `--apply` and `--check` from WSL with their own `gh` login.
3. chozian creates the fine-grained token and replaces the sandbox secret. An agent verifies the limits.

Rollback: disable the rulesets in the web UI, or revert the JSON and apply again. No step deletes data.
