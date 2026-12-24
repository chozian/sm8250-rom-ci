# Design

## Context

See proposal.md for motivation. Facts, checked on 2026-12-24 unless noted:

- **Verified:** `main` contains the AWS code from pull request #4. Live GitHub settings match `config/github/`, with the environments `aws-build` and `release`.
- **Verified:** `scripts/aws-inventory.sh` reads `infra/account/regions.json`, so deleting `infra/account/` alone would break it.
- **Verified:** `scripts/check-infra.sh` fails when `infra/` is missing. Git doesn't keep empty directories, so that is the state after this change.
- **Verified:** `.gitignore` and `scripts/check-policy.sh` already cover `.terraform.tfstate.lock.info` through `*.tfstate.*`.
- **Verified in its source:** the Oracle provider finds `~/.oci` through the system's user database, not `$HOME`. Its own lookup accepts `TF_HOME_OVERRIDE`. The Oracle SDK's default lookup doesn't.
- **Verified:** the SHA-256 of Terraform 1.17.3 for Linux amd64 is `c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510`. It comes from `SHA256SUMS`, which has a good signature from HashiCorp's published key, and it matches the downloaded file.
- **Verified:** no AWS infrastructure code was ever applied. chozian confirmed this, and no local state files exist.

## Goals / Non-Goals

**Goals:** leave a repo with no AWS build code, working checks, and one place that records the platform decisions.

**Non-Goals:** adding placeholder Oracle modules, and specifying behavior that isn't built yet. Each later change specifies its own part.

## Decisions

**1. Platform decisions that later changes must follow.** chozian has settled these. Reopen one only when a new fact contradicts it.

| Topic | Decision |
|---|---|
| Platform | Oracle Cloud, `us-ashburn-1`. AWS is retired and never used for builds |
| Machine | `VM.Standard.E5.Flex`, 16 cores (32 threads), 64 GB. Both sizes are settings |
| Machine types | E5 only. Quotas apply per availability domain, so the 16-core cap applies in each of the three. Adding another type needs a reviewed change |
| Pricing | Preemptible by default for every run type. After an interruption, one automatic retry on-demand |
| Round | One VM builds the phones one after another, sharing sources and compiler cache. Each phone uploads when it finishes |
| Retry | Never rebuilds a finished phone |
| Run types | `experiment`, `candidate`, `release` |
| Cadence | One candidate round a month. The tested files are the release. Rebuild only after a failed test or for an urgent security fix |
| Cache | Optional volume for experiments only, deleted after 24 idle hours or on request |
| Signing | Only on the maintainer's machine. Release keys never reach GitHub, Oracle or an agent sandbox |
| Infrastructure tool | Terraform |
| Environments | `oci-build` with approval, `oci-watch` without, `release` with approval |
| Secret scanning | `prek` as the default hook manager, with a config that `pre-commit` can also use. Betterleaks 1.10.1 as the scanner |
| Cost report | Public, in Markdown, actual spending only. A local command that chozian runs, never CI |
| Downloads | GitHub Releases, with large files split and rejoin scripts included. Oracle storage isn't a public download host |
| Drafts | A release stays a draft until all phones are complete. chozian can publish early by hand |
| Tenancy | Gets a security baseline before the project uses it. Existing free-tier VMs are off limits, and project storage is treated as paid |

**2. Ideas kept from `aws-foundation`.** That change was never built, but `oci-foundation` must keep these:

- Trust exactly one repo and its named environments, without wildcards.
- A manual access check workflow that proves what is denied, without launching a build.
- Each build writes only its own outputs, and can't read or change another build's.
- No inbound network access and no SSH keys.
- A pinned base image, updated by reviewed changes.
- Nothing that costs money while no build runs.
- Policies tested offline in `lint`, then live after apply.

**3. Terraform instead of OpenTofu.** Terraform has a native `oci` state backend with documented locking and support for short-lived logins. OpenTofu has no such backend. We give up OpenTofu's client-side state encryption, so secrets must never enter the state. `oci-tenancy-baseline` specifies that rule.

The hash in `tools.lock` comes from HashiCorp's `SHA256SUMS` file, after checking its signature. `check-infra.sh` sets `CHECKPOINT_DISABLE=1`, because Terraform otherwise contacts HashiCorp to look for updates.

**4. `.zip` support uses `unzip`.** Terraform ships only as a zip. The download is verified before it is unpacked, as today, and only the named tool is installed. Python's `zipfile` would also work, but `unzip` is on the GitHub runner and is simpler to read.

**5. Hiding credentials.** `check-infra.sh` keeps hiding AWS settings, because AWS tools may be on the maintainer's machine during the retirement. It also unsets every `OCI_*` variable and points `TF_HOME_OVERRIDE` at an empty directory. Setting `$HOME` isn't enough, as the Context explains.

This covers the provider's own lookup, but not every path in the SDK. The main protection is that tests use a mocked provider, which never signs in. `oci-tenancy-baseline` adds the first module that uses the Oracle provider, so it must prove this with the real one.

**6. No Terraform entry in Dependabot yet.** Dependabot reports an error for a directory without matching files, and `infra/` is gone after this change. The `opentofu` entry is removed. `oci-tenancy-baseline` adds a `terraform` entry with the first module. The same applies to a `pre-commit` entry, which belongs in `secret-guardrails`, if its config lists any remote hooks.

**7. The AWS inventory stays until the account is retired.** `regions.json` moves to `config/aws/`, next to the expected items. The expected items for the deleted modules are removed, so the inventory would report such resources instead of hiding them. The parts of `docs/aws-account.md` that describe the deleted code go too. Everything else in that file belongs to `aws-account-retire`.

**8. OpenSpec context.** `openspec/config.yaml` gets this content. It names the kinds of data to keep out, and nothing more, because the file is public:

```yaml
context: |
  The repo is public. Never write account IDs, OCIDs, email addresses, cost
  limits, inventory results or private conversations into any artifact.
  Agents have no cloud credentials and can't start or approve workflows.
  Mark tasks that need a human or credentials with **(chozian)**.
  Oracle Cloud, us-ashburn-1, is the only build platform. AWS is being retired.
  Existing free-tier VMs in the Oracle tenancy are out of scope and must not be affected.
  Release signing keys exist only on the maintainer's machine.
  The ROM is a setting: manifest, branch, phones and build target are configuration, not code.
rules:
  proposal:
    - State what is out of scope and any idle monthly cost
  design:
    - Mark each platform fact as verified (with date) or to be verified
  tasks:
    - Every task names how it is verified
```

## Risks / Trade-offs

- [`oci-watch` runs without approval, and the `main` ruleset requires no review. The agent token can write code and pull requests, so it could merge its own pull request. That could add a workflow that starts on `push` and also weaken the `lint` rule that forbids it] → This change stores no secret in `oci-watch` and adds no workflow, so there is nothing to reach yet. Before `oci-foundation` adds a secret, it must close this path, for example by having Oracle reject tokens whose `event_name` isn't `workflow_dispatch`. Requiring a review on `main` doesn't work today: agent pull requests are created under chozian's account, and GitHub doesn't let authors approve their own.
- [Between the merge and the manual steps, live settings differ from the files] → The settings check reports this as drift. No workflow uses these environments yet.
- [The infrastructure checks have no real module to run on] → The tests use throwaway modules and a fake provider.
- [State is no longer encrypted before upload] → No state exists yet. See decision 3.

## Migration Plan

1. Merge the pull request. This changes nothing in any cloud.
2. chozian applies the GitHub settings, deletes `aws-build`, and turns off admin bypass on the new environments.

Rollback: revert the pull request, run the settings command in apply mode, and delete the two new environments by hand. `aws-build` holds no secrets, so recreating it loses nothing. chozian confirms this before deleting it.
