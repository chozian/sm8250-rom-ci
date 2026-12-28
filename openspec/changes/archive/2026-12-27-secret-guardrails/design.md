# Design

## Context

See proposal.md for motivation. All facts were checked on 2026-12-24 with the pinned versions, in throwaway repos with fake secrets, unless noted.

**Scanner (Betterleaks 1.10.1)**

- **Verified:** it doesn't load `.betterleaks.toml` by itself. Without `--config` it uses only its default rules, reports "no leaks" and exits 0.
- **Verified:** by default a leak and an error both exit 1. `--exit-code` changes only the code for a leak.
- **Verified:** a `betterleaks:allow` comment hides a secret unless `--ignore-gitleaks-allow` is set.
- **Verified:** `git` mode skips commit messages, binary files and changes made only in a merge commit. `--diff-merges=first-parent` in the log options adds the last. The `stdin` mode can scan messages.
- **Verified:** its verbose output includes the author's email address and the commit message.
- **Verified:** staged scans use the right index for `git commit -a`, `git commit FILE` and linked worktrees.
- **Verified:** with the two rules below, the history up to `3a6cede` is clean, and scanning it takes about 0.4 seconds.

**Hook manager (prek 0.6.2)**

- **Verified:** when one push updates several branches, prek runs the hook once, for the first branch with new commits. In a test, a secret in the second branch was published. The hook can't see the other branches, because its standard input is empty.
- **Verified:** on a first push, `PRE_COMMIT_FROM_REF` is not set. With `pre-commit` 4.7.0, `PRE_COMMIT_TO_REF` isn't set either.
- **Verified:** `pre-commit` 4.7.0 has the same gap when one push updates several branches.
- **Verified:** a normal install writes the absolute path of `prek` into the hook. `--hook-command` accepts a path relative to the repo instead, which also works from subdirectories and linked worktrees.
- **Verified:** with Git 2.98.0, a normal install puts the hooks in the Git config instead of in hook files. Git 2.47.3 ignores them there, so a commit with a secret succeeds. With `--git-dir`, prek writes hook files, which both versions run.
- **Verified:** if `core.hooksPath` is set, `prek install` writes to that directory. An existing hook is kept and still runs.
- **Verified:** hooks from `prek util init-template-dir` run in every new repo, and pass when a repo has no hook config unless `--no-allow-missing-config` is set.
- **Verified:** prek saves unstaged changes to tracked files as a patch, and then runs the `pre-commit` hook. It restores the changes afterwards, but keeps the patch file. The folder is `$PREK_HOME/patches` if that variable is set, then `$XDG_CACHE_HOME/prek/patches`, and otherwise `~/.cache/prek/patches`. prek prints the full path during the commit.

**Environment**

- **Verified:** agent sandboxes in direct mode share the host's `.git` directory, including its hooks, but have a different home directory.
- **Verified with Claude Code 2.1.358:** a committed `PreToolUse` hook that exits 2 stops a command even with permission prompts turned off.
- **Verified with Claude Code 2.1.358:** if the hook's script is missing, the command still runs. With `"onFailure": "block"` it doesn't. That setting needs version 2.1.295 or later.
- **To verify:** the format of a real Oracle client secret. chozian checks this without pasting it anywhere.

## Goals / Non-Goals

**Goals:** one scan script for the hooks and `lint`, no separately installed tool that can go stale, and a config that works with both `prek` and `pre-commit`.

**Non-Goals:** stopping someone who wants to bypass the hooks, and scanning inside binary files for secrets of unknown form.

## Decisions

**1. One script, three modes.** `scripts/scan-secrets.sh` is the only place that calls the scanner.

| Mode | Used by | Scans |
|---|---|---|
| `staged` | `pre-commit` hook | Content about to be committed, unsafe files, private words |
| `push` | `pre-push` hook | Every unpublished commit and its message, unsafe files, private words |
| `history` | `lint` | Every commit reachable from `HEAD`, and its message |

It always passes `--config`, `--ignore-gitleaks-allow`, `--redact` and `--exit-code 3`. Exit 0 means clean, 3 means a leak, and anything else means that the scan failed. All but 0 block. It writes the scanner's report to a temporary file and prints only the commit, file, line and rule, because the normal output would put email addresses and commit messages in public logs.

An empty rules file makes the scanner report "no leaks" and exit 0. So each run first checks that the rules find two fake values, one for a default rule and one for an Oracle rule.

**2. `push` scans more than the branch being pushed.** The range is:

```
--diff-merges=first-parent $PRE_COMMIT_TO_REF HEAD --branches --tags --not --remotes=$PRE_COMMIT_REMOTE_NAME
```

This covers every local branch and tag that the remote doesn't have, so the branches that prek doesn't report are included. It also covers a first push. `PRE_COMMIT_TO_REF` is left out when it isn't set, and `HEAD` covers a detached HEAD in that case. A push to a URL instead of a named remote scans everything. The cost is that a secret in one unpushed local branch blocks pushes of other branches too. The message names the commit and explains this.

Alternatives: using `PRE_COMMIT_FROM_REF` and `PRE_COMMIT_TO_REF`, as first planned, misses the other branches. Reading Git's list of branches in `scripts/prek.sh` before prek does would be exact, but wouldn't work for people who use `pre-commit`.

**3. Rules.** `.betterleaks.toml` extends the default rules with these two, which caught values that the defaults missed:

```toml
[[rules]]
id = "oci-idcs-client-secret"
description = "Oracle identity domain client secret"
regex = '''idcscs-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'''
keywords = ["idcscs-"]

[[rules]]
id = "oci-tenancy-or-user-ocid"
description = "Oracle tenancy or user OCID"
regex = '''ocid1\.(?:tenancy|user)\.oc1\.\.[a-z0-9]{40,}'''
keywords = ["ocid1."]
```

Exceptions go in this file, where a pull request shows them, and never in comments next to the secret. Oracle's public tenancy OCID for usage reports gets an exception only when a later change needs it. If a revoked secret stays in the history of `main`, its fingerprint goes in `.betterleaksignore`.

**4. Private words.** The list is `~/.config/sm8250-rom-ci/private-words.txt`, one entry per line. Blank lines and lines that start with `#` are skipped. Entries shorter than 4 characters are refused, because they would match everywhere.

The check uses `git grep` with fixed strings on the files that each commit changes, and prints only file names. This also finds words inside binary files. It checks whole files, not only changed lines, so an old match in a changed file also blocks. The words never go into the scanner's config or onto a command line, where other processes could read them. `history` mode ignores the list, so that `lint` gives the same result everywhere.

Commit author details are left out on purpose: the maintainer's commit address is public by choice.

**5. Unsafe files.** The list of file names moves from `check-policy.sh` to `scripts/forbidden-files.sh`, which both scripts source, so the rules can't drift apart. The 1 MiB limit applies only in the hooks. The largest tracked file today is 20 KiB.

**6. Tools come from `tools.lock` on every run.** `fetch-tools.sh` gets optional tool names, so that a hook fetches only what it needs. The scan script and `scripts/prek.sh` call it each time. It verifies the cached download and unpacks it in about 0.3 seconds. A version change in `tools.lock` therefore takes effect without running setup again. The first commit after such a change needs network access.

| Tool | Version | SHA-256 |
|---|---|---|
| prek | 0.6.2 | `fb79ab5581e7aec52bb13c5e00903c71f8e2e7502af9d4b0a5428229cd735e00` |
| betterleaks | 1.10.1 | `c174b42d7aa60caf58c0c3e555c0e4bed01fe6b0d99a412bce777b5af4ce913e` |

Both downloads matched these hashes. The URLs are `https://github.com/j178/prek/releases/download/v0.6.2/prek-x86_64-unknown-linux-gnu.tar.gz` and `https://github.com/betterleaks/betterleaks/releases/download/v1.10.1/betterleaks_1.10.1_linux_x64.tar.gz`.

**7. Setup.** `scripts/setup-hooks.sh` runs `prek install --hook-command scripts/prek.sh --git-dir DIR`, where `DIR` is the shared `.git` directory, and checks that the hook files exist. The relative path makes the hooks work on the host and in a sandbox that shares the clone. The command stops if `core.hooksPath` is set, because that directory may serve other repos.

`scripts/prek.sh` also unsets `SKIP` and `PREK_SKIP`, so a leftover variable can't turn the hooks off. A person can still use `--no-verify`.

`setup-hooks.sh --template DIR` creates a Git template with `--no-allow-missing-config` and a small launcher that does nothing in repos without `scripts/prek.sh`. The command prints the `git config` line that turns the template on, and doesn't run it.

**8. Hook config.** `.pre-commit-config.yaml` has two local hooks, `secrets-staged` and `secrets-push`, that call the scan script. Both use `language: system`, `pass_filenames: false` and `always_run: true`. Betterleaks' own published hook scans only staged changes. There are no remote hooks, so Dependabot needs no `pre-commit` entry.

**9. Agent guard.** `.claude/settings.json` registers `scripts/agent-guard.sh` as a `PreToolUse` hook for the Bash tool. The script reads the command and blocks it on a match, on unreadable input and when `jq` is missing. The entry sets `"onFailure": "block"`, so a missing or crashing script, or a timeout, also blocks. It covers grouped options such as `-nm` and `-anm`, and `PREK_ALLOW_NO_CONFIG`. It matches text and doesn't parse the shell, so it can block a harmless command that only mentions one of these options, for example in a commit message. `git commit -F FILE` avoids that.

Reading the setting with `git config --get core.hooksPath` or `git config get core.hooksPath` is allowed, also with `--show-origin`, because `setup-hooks.sh` tells people to run it. The exception covers only a command that contains nothing except that one read. The guard still blocks a read that is joined with another command.

Deny rules in the same settings file would need less code, but they match command patterns and would miss forms such as `git -C DIR commit -n`.

**10. `lint` scans the full history.** This needs `fetch-depth: 0`. Scanning only the pull request's commits would need event data that doesn't exist locally, and `lint` must give the same result in both places. A pull request can change the rules it is checked with. That is accepted, because the check exists to catch accidents and the change is visible in the diff.

## Risks / Trade-offs

- [Hooks can be bypassed with `--no-verify`, by editing files, or by an agent that hides the command] → The real protection is that sandboxes hold no secrets. `lint` and GitHub's push protection remain as backstops.
- [`lint` finds a secret only after it is public] → It triggers the leak steps. It doesn't prevent the leak.
- [A secret in a binary file or in a tag's message isn't found] → File names, the size limit and private words cover the likely binary cases. Tag messages are an accepted gap.
- [The scanner flags something harmless] → Add a narrow exception to `.betterleaks.toml` in the same pull request.
- [Older branches don't have `scripts/prek.sh`, so commits on them fail after setup] → This is the fail-closed behavior. Rebase the branch on `main`. `docs/secrets.md` explains the message.
- [If an agent switches to a branch without `scripts/agent-guard.sh` during a session, all its shell commands are blocked] → Fail closed is intended. chozian switches the branch back, or the agent uses a separate worktree for old branches.
- [An unstaged secret stays in prek's patch folder after a commit] → The folder is outside the repo and only its owner can open it. `docs/secrets.md` gives its location and explains how to clear it.
- [Pinned tools run only on Linux x86_64] → This matches `lint`. Contributors on other systems rely on `lint` and push protection.

## Migration Plan

1. Merge the pull request.
2. chozian runs `scripts/setup-hooks.sh` in the clone on WSL. Sandboxes that share the clone get the hooks from it. A sandbox with its own clone runs the command once.

Rollback: run `scripts/prek.sh uninstall`, then revert the pull request. The order matters, because the installed hooks need the script. An agent can't run the uninstall, so chozian does it.
