# Tasks

Tasks marked **(chozian)** need knowledge, access or approval that agents don't have. Agents must not run them. Tests create fake secrets at run time, so that no file in the repo contains one.

## 1. Tools and scan script

- [x] 1.1 Create a branch from the current `origin/main`; verify that `scripts/lint.sh` passes before any change
- [x] 1.2 Add `prek` and `betterleaks` to `scripts/tools.lock`, and optional tool names to `scripts/fetch-tools.sh`; verify in `tests/test-fetch-tools.sh` that only the named tools are installed, that an unknown name fails, and that no names still means all tools
- [x] 1.3 Move the forbidden file names from `scripts/check-policy.sh` to `scripts/forbidden-files.sh`; verify that `tests/test-policy.sh` passes unchanged
- [x] 1.4 Add `.betterleaks.toml` with the two Oracle rules; verify that fake values of both kinds are found, and that the repo's history is clean
- [x] 1.5 Write the `staged` mode of `scripts/scan-secrets.sh`; verify in `tests/test-scan-secrets.sh` the scenarios for secrets at commit, unsafe files and private words, also with `git commit -a` and in a linked worktree
- [x] 1.6 Write the `push` mode with the range in design decision 2; verify the push scenarios with a local bare remote, including two branches where only the second has a secret, a merge commit, a first push with and without `PRE_COMMIT_TO_REF`, a secret in a commit message, and a keystore deleted before the push
- [x] 1.7 Test failing closed; verify that a missing scanner, a wrong hash, missing or invalid rules, a scanner that crashes and an unusable word list each block with a clear message, and that only a real finding is reported as a secret
- [x] 1.8 Test the output; verify that no fake secret, private word, email address or commit message appears in the output of any failing case

## 2. Hooks and setup

- [x] 2.1 Add `.pre-commit-config.yaml` and `scripts/prek.sh`; verify that `prek validate-config` accepts the config, that a commit and a push with a fake secret are blocked, and that `SKIP` doesn't turn the hooks off
- [x] 2.2 Write `scripts/setup-hooks.sh`; verify in `tests/test-setup-hooks.sh` that a second run changes nothing, that an existing hook still runs, that the hooks work with a different `HOME`, and that the command stops when `core.hooksPath` is set
- [x] 2.3 Add the `--template` option; verify that a new clone of a repo with these files blocks a fake secret, that a commit in an unrelated repo succeeds, and that the global Git config is unchanged
- [x] 2.4 Run the same config with `pre-commit`; verify that it blocks the same commit and push
- [x] 2.5 Measure both hooks in this repo with a warm cache; verify that each takes less than 2 seconds

## 3. Backstop in lint

- [x] 3.1 Add the `history` mode; verify with tests that a secret removed by a later commit is found, that a shallow clone fails with a clear message, and that a private word list doesn't change the result
- [x] 3.2 Add the scan to `scripts/lint.sh`, and set `fetch-depth: 0` in `.github/workflows/lint.yml`; verify that `scripts/lint.sh` passes

## 4. Agent guard

- [x] 4.1 Write `scripts/agent-guard.sh`; verify in `tests/test-agent-guard.sh` that each command in the `agent-access` spec is blocked, along with `git -C DIR commit -nm`, `git -c core.hooksPath=DIR commit` and `PREK_ALLOW_NO_CONFIG=1`, that normal commits, pushes and `git push -n` pass, and that broken input or a missing `jq` blocks
- [x] 4.2 Register it in `.claude/settings.json` with `"onFailure": "block"`; verify the format against the current Claude Code documentation
- [x] 4.3 Test it live in a throwaway repo, with permission prompts turned off; verify that Claude Code refuses `git commit --no-verify`, that a normal commit works, and that commands are blocked when the guard script is missing

## 5. Documentation

- [x] 5.1 Write `docs/secrets.md`: setup, the word list, exceptions, reading a failure, what the hooks and the agent guard don't cover, and a rule that workflows mask and never print sensitive values; verify by running every command in it
- [x] 5.2 Add the leak steps to `docs/secrets.md`: revoke, check for misuse, remove from Git, ask GitHub to clear cached copies, and record the cause; verify that revoking comes first and that the GitHub steps match its current documentation
- [x] 5.3 Add the setup command to `README.md` as strongly recommended, and update the Lint section of `docs/repo-settings.md`; verify that every link works

## 6. Merge and roll out

- [x] 6.1 Run the full check; verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 6.2 With chozian's go-ahead, push the branch and open the pull request; verify that `lint` passes on GitHub, that its log shows the scan covering the full history, and that the diff contains no private data
- [x] 6.3 **(chozian)** Review and merge the pull request
- [x] 6.4 **(chozian)** Run `scripts/setup-hooks.sh` on WSL, and create the private word list there; verify with a throwaway commit that a listed entry is blocked and not shown
- [x] 6.5 In an agent sandbox, install the hooks if the clone doesn't share them; verify that a commit with a fake secret is blocked

## 7. Follow-up from verification

- [x] 7.1 Test a partial scan in `tests/test-scan-secrets-failures.sh`, with a Git object missing from an older commit. Verify that `push` and `history` both exit 2 and don't claim that a secret was found
- [x] 7.2 Let `scripts/agent-guard.sh` allow a command that only reads `core.hooksPath`. Verify in `tests/test-agent-guard.sh` that the command printed by `setup-hooks.sh` passes, and that setting or unsetting it, `git -c core.hooksPath=DIR`, and a read joined with another command are blocked
- [x] 7.3 Describe prek's patch folder in `docs/secrets.md`, and how to clear it. Verify the path and the command after a commit with unstaged changes
- [x] 7.4 Run the full check. Verify that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 7.5 Make the cleanup steps in `docs/secrets.md` work when `PREK_HOME` or `XDG_CACHE_HOME` moves the patch folder. Verify the path and the command for all three locations, and that `scripts/lint.sh` and `openspec validate --all` pass
- [x] 7.6 With chozian's go-ahead, open a pull request. Verify that `lint` passes on GitHub
- [x] 7.7 **(chozian)** Review and merge the pull request

## Workflow follow-up

- Carry into `oci-foundation`: when the first real Oracle client secret exists, chozian checks that the rule matches its format, without pasting it into a file, chat or command line.
- Carry into every change that adds a workflow with secrets: mask sensitive values and don't print them.
