# Proposal

## Why

The project is about to add build machines, storage and a GitHub login to an Oracle tenancy that also runs personal free-tier VMs. A stolen administrator login or a wrong setting could be expensive or harm those VMs, so the tenancy must be secured first. Terraform also needs a private, locked place for its state before `oci-foundation` can create anything.

## What Changes

- Take a private inventory of the tenancy first, and compare it again at the end to show that the existing VMs didn't change.
- Secure sign-in by hand: MFA for everyone who uses the console, several factors, a tested emergency administrator, and no API keys on administrators.
- Remove identities, credentials and policies that nothing uses.
- Turn on Cloud Guard with Oracle's detector recipes, set so that it never changes a resource. Send its findings by email.
- Prove early that quotas really stop launches in this tenancy. The project's cost safety depends on this. If they don't, work stops here.
- Add the first Terraform module, `infra/tenancy`: the `rom` and `rom/state` compartments, the state bucket, budgets for the tenancy and the project, email about findings, caps on machine types that nobody uses, and a tenancy-wide limit on the type used for builds.
- Make `lint` reject infrastructure code that would put a secret in the state, and add a command that scans the stored state.
- Document setup, daily sign-in, state recovery and lockout recovery.

Out of scope:

- Any change to the existing free-tier VMs, including their network, updates, tags and backups. Problems are reported to chozian privately, and fixes stay out of this repo.
- The other compartments, build quotas, network, output buckets and GitHub login (`oci-foundation`).
- Stopping machines or reacting to a budget automatically (`cost-guards`).
- Customer-managed encryption keys, paid Cloud Guard features and other regions.

## Capabilities

### New Capabilities

- `tenancy-security`: the rules for sign-in, credentials, monitoring, cost alerts and existing resources in the Oracle tenancy.
- `infrastructure-state`: how the infrastructure state is kept private, locked, recoverable and free of secrets.

### Modified Capabilities

- `workflow-policy`: `lint` rejects infrastructure code that would store a secret in the state.

## Impact

- New: `infra/tenancy/` with tests, `docs/oracle-tenancy.md`.
- Changed: `scripts/check-infra.sh`, `scripts/scan-secrets.sh`, their tests, `.github/dependabot.yml`, `README.md`, `docs/repo-settings.md`.
- Repo work starts after `secret-guardrails` and `adopt-oracle-cloud` are merged, because it builds on both. The manual sign-in work can start now.
- `lint` downloads the Oracle provider, which takes about 280 MB unpacked.
- chozian does all work in Oracle. Agents have no Oracle credentials.
- Idle cost: well under $0.01 a month for a few kilobytes of state. Budgets, quotas and the Cloud Guard features used here are free, and so is email at this volume.
