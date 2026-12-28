# Repository settings

The GitHub settings for this repo live in `config/github/`. Change them there, through a pull request, and then apply them. Don't change them in the web UI.

You need `bash`, `gh` and `jq`.

## Check for drift

```bash
scripts/repo-settings.sh
```

This never changes anything. Exit codes:

| Code | Meaning |
|---|---|
| 0 | Live settings match the files |
| 1 | Something differs. Each difference is printed |
| 2 | An error, or your credential can't read a setting |

Rulesets and environments that exist on GitHub but not in the files are reported, never deleted.

## Apply (maintainer only)

```bash
scripts/repo-settings.sh --check    # review what will change
scripts/repo-settings.sh --apply
scripts/repo-settings.sh --check    # should print "In sync."
```

Applying needs admin rights on the repo. It is safe to run again if it stops halfway.

Two things must be done by hand, under **Settings > Environments**:

- **Admin bypass:** this setting has no documented API. After an apply creates an environment, open it and turn off **Allow administrators to bypass configured protection rules**. Do this for all three environments. The check prints a note for each one where it is still on.
- **Undeclared environments:** apply never deletes anything. To remove an environment that the check reports as undeclared, first look at the secrets it holds, because deleting it deletes them too. Then click the trash icon next to it (**Delete environment**) and confirm.

## Environments

A job that names an environment can read its secrets, once the environment's rules allow the job to start. All three accept only jobs that run from `main`.

| Environment | Approval | Used for |
|---|---|---|
| `oci-build` | chozian | Jobs that start a build on Oracle Cloud |
| `oci-watch` | None | Follow-up jobs that continue a run chozian already started |
| `release` | chozian | Jobs that publish a release |

No workflow uses them yet.

## If `lint` is broken and blocks every merge

Nobody can bypass the `main` ruleset, so:

1. In **Settings > Rules > Rulesets**, set `main` to **Disabled**.
2. Merge the fix.
3. Run `scripts/repo-settings.sh --apply`, which turns the ruleset back on.

## Allow another action

Only GitHub-owned actions can run. To allow another one, add a pattern such as `docker/login-action@*` to `patterns_allowed` in `config/github/actions.json`, then apply. Workflows must still pin it to a full commit SHA.

## Agent token

Coding agents use a fine-grained personal access token, so they can't change settings or approve deployments. Create it with access to this repo only, a 90-day expiry, and these repository permissions:

| Permission | Access |
|---|---|
| Contents, Pull requests, Workflows | Read and write |
| Actions, Administration | Read-only |
| Everything else | No access (Metadata is added automatically) |

Never give it **Deployments** write access, which allows approving gated jobs, or **Administration** write access.

With this token, the drift check works in full and can exit 0. `--apply` exits 2 before it changes anything, because the token can't read ruleset history, which needs **Administration** write access.

## Lint

```bash
scripts/lint.sh
```

This runs the same checks as the `lint` workflow. It needs Linux x86_64, `curl`, `git`, `jq`, `unzip`, Python 3 and about 800 MB of free disk space, most of it only while it runs. It needs no cloud credentials, and hides AWS and Oracle credentials from the infrastructure code it checks. The linters and Terraform are downloaded and verified against `scripts/tools.lock`. Dependabot doesn't update that file, so update versions, URLs and hashes there by hand.

It also scans the full Git history for secrets, so it fails in a shallow clone. [secrets.md](secrets.md) explains the scan and the Git hooks that run it before a commit and a push.
