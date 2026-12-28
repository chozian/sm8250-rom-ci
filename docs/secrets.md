# Keep secrets out of this repo

This repo is public, so everything you push is public at once, even without a pull request. Two Git hooks scan your work before it leaves your machine.

If a secret has already been pushed, go to [After a leak](#after-a-leak) now.

## Set up the hooks

Run this once in each clone:

```bash
scripts/setup-hooks.sh
```

You need Linux x86_64 (WSL works), `curl`, `git` and `jq`. The command installs a `pre-commit` and a `pre-push` hook. It is safe to run again, and an existing hook keeps running. The hooks download pinned tools into `~/.cache/sm8250-rom-ci` and check them against `scripts/tools.lock` on every run.

On another system the hooks don't work. There, only the `lint` check and GitHub's push protection look for secrets, and `lint` runs after the push.

| When | What is checked |
|---|---|
| Commit | Secrets, private words, state files, keys, keystores and files larger than 1 MiB in the staged content |
| Push | The same, in every commit that the remote doesn't have, and secrets and private words in the commit messages |
| `lint` | Secrets in every commit and commit message of the full history |

A push checks all your local branches and tags, not only the one that you push. If you push several branches, the hook manager reports only one of them.

### New clones

To get the hooks in every new clone of this repo, create a Git template:

```bash
scripts/setup-hooks.sh --template ~/.local/share/sm8250-rom-ci/git-template
```

The command prints a `git config` line. Run that line to turn the template on. In repos without `scripts/prek.sh`, the hooks from the template do nothing.

## Private words

You can block words that aren't secrets but must stay private, such as an email address or an account ID. Keep them in a file outside the repo:

```bash
mkdir -p ~/.config/sm8250-rom-ci
touch ~/.config/sm8250-rom-ci/private-words.txt
chmod 600 ~/.config/sm8250-rom-ci/private-words.txt
```

Add the words with a text editor, so that they don't end up in your shell history. Write one entry per line, with at least 4 characters. Blank lines and lines that start with `#` are skipped. Upper and lower case are treated as equal.

The hooks check whole files, so an old match in a file that you change also blocks. They don't check the author details of a commit. `lint` doesn't use the list.

## Read a failure

You can run each scan yourself:

```bash
scripts/scan-secrets.sh staged
scripts/scan-secrets.sh push
scripts/scan-secrets.sh history
```

| Exit code | Meaning |
|---|---|
| 0 | Nothing was found |
| 1 | Something was found. Each line names the file or commit, and the rule |
| 2 | The scan could not be completed. This doesn't mean that a secret was found |

The output never shows the secret or the private word.

A fourth mode, `state`, scans the Terraform state. See [oracle-tenancy.md](oracle-tenancy.md#10-later-changes).

- **Found at commit:** remove the secret from the file, stage the file and commit again.
- **Found at push:** the secret is in an earlier commit, so a new commit that deletes it doesn't help. Rewrite the unpushed commits, for example with `git rebase -i`. If the commit is on another local branch, fix or delete that branch.
- **Scan not completed:** fix the cause in the message. After a change to `scripts/tools.lock`, the first run needs network access.
- **`scripts/prek.sh` not found:** the branch is older than the hooks. Rebase it on `main`.

If a secret was ever outside your machine, for example in a chat or a log, revoke it too.

### Copies of unstaged changes

If you commit while a tracked file has unstaged changes, prek saves those changes as a patch and prints its path. It restores the changes after the scan, but keeps the patch. An unstaged secret therefore stays there, even after you remove it from the file. Only your user can open the folder, and it is outside the repo.

The folder is `~/.cache/prek/patches`, unless `PREK_HOME` or `XDG_CACHE_HOME` is set. To delete the patches, first check that no commit is running and that your unstaged changes are back in your files. Then run:

```bash
prek_home=${PREK_HOME:-${XDG_CACHE_HOME:-$HOME/.cache}/prek}
rm -f "$prek_home"/patches/*.patch
```

## Exceptions

If the scanner flags something harmless, add a narrow exception to `.betterleaks.toml`, in the same pull request. Name the rule, the file and the value:

```toml
[[allowlists]]
description = "Example value in the docs, not a real secret"
targetRules = ["generic-api-key"]
condition = "AND"
paths = ['''^docs/example\.md$''']
regexes = ['''^the-example-value$''']
```

Comments such as `betterleaks:allow` have no effect.

If a revoked secret stays in the history of `main`, add its fingerprint to `.betterleaksignore`, one per line. Use the full commit hash:

```
COMMIT:FILE:RULE:LINE
messages/COMMIT:RULE:LINE
```

The second form is for a secret in a commit message. There, `LINE` is the line in the message.

There are no exceptions for private words and unsafe files.

## What isn't covered

The hooks prevent accidents. They don't stop somebody who wants to get around them.

- `git commit --no-verify` and `git push --no-verify` skip the hooks.
- Secrets inside binary files, and secrets in the message of a tag, aren't found.
- Passwords and keys without a known form can be missed.
- Workflow logs, artifacts, issues and pull request text aren't scanned.

Claude Code also loads `scripts/agent-guard.sh` from `.claude/settings.json`. It blocks shell commands that skip, redirect or remove the hooks. It is a guardrail and not a guarantee: it matches text, so an agent can hide a command or edit a file instead. Other agents don't load it. If the guard fails, Claude Code older than 2.1.295 still runs the command. The real protection is that agent sandboxes hold no secrets.

The guard also blocks a harmless command that only mentions one of these options, for example in a commit message. In that case, write the message to a file and use `git commit -F FILE`.

## Workflows

Hooks can't see what a workflow prints. In every workflow that handles sensitive values:

- Never print a sensitive value, and don't use `set -x` in a step that has one.
- Mask each value that isn't a GitHub secret before you use it, with `echo "::add-mask::$VALUE"`.
- Don't put sensitive values in artifacts, caches or job summaries.

## After a leak

Removing the commit isn't enough. Other people and bots may already have a copy, and GitHub can still show the commit by its hash. Follow these steps in order.

1. **Revoke the secret.** Do this first, before any cleanup. Delete or rotate it where it was issued. If you aren't the owner of the secret, tell the maintainer immediately, and don't mention the secret in a public issue.
2. **Check for misuse.** Look at the audit log, the sign-ins and the bill of the service, from the time of the push. If you find something that you don't recognize, treat the whole account as compromised.
3. **Remove it from Git.** For a revoked secret, this step is usually optional. If the secret stays in the history of `main`, add its fingerprint to `.betterleaksignore`. Private data that can't be revoked must be removed:
   - If it is only on a branch, rewrite the branch and force-push it.
   - If it is on `main`, merge or close the open pull requests first. Then follow [GitHub's guide](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository), which uses `git-filter-repo --sensitive-data-removal`. The `main` ruleset blocks force-pushes, so the maintainer must disable it for this step and turn it back on with `scripts/repo-settings.sh --apply`.
   - Everyone with a clone must rebase their branches, not merge them, or the data comes back.
4. **Ask GitHub to clear its copies.** Old commits stay visible in pull requests and cached views. Contact [GitHub Support](https://support.github.com/) with the owner and name of the repo, the number of affected pull requests and the first changed commit, which `git-filter-repo` prints. Describe the type of data, but don't include it. If revoking the secret removes the risk, Support doesn't help with the cleanup. Forks keep their own copies, so ask the owners of the forks to delete them.
5. **Record the cause.** In a pull request, describe how the secret got past the hooks, without the secret itself. Add a rule or a test that stops the same leak next time.
