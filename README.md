# sm8250-rom-ci
CI pipeline for custom Android ROM builds on the OnePlus 8 series (sm8250)

Builds will run on Oracle Cloud, in the US East (Ashburn) region. That part doesn't exist yet. The [roadmap](docs/roadmap.md) lists what comes next.

## Development

- **Strongly recommended:** run `scripts/setup-hooks.sh` once in each clone, before your first commit. It installs Git hooks that stop secrets before they become public. See [docs/secrets.md](docs/secrets.md), also for what to do after a leak.
- Run `scripts/lint.sh` before you open a pull request.
- [docs/oracle-tenancy.md](docs/oracle-tenancy.md) covers securing the Oracle account and applying the Terraform code in `infra/tenancy`.
- The project no longer uses AWS. [docs/aws-account.md](docs/aws-account.md) covers securing and cleaning the old account, which is being retired.
- Repository settings are managed as code. See [docs/repo-settings.md](docs/repo-settings.md).
- Planned and finished changes are in `openspec/`.
