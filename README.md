# sm8250-rom-ci
CI pipeline for custom Android ROM builds on the OnePlus 8 series (sm8250)

## Development

- **Strongly recommended:** run `scripts/setup-hooks.sh` once in each clone, before your first commit. It installs Git hooks that stop secrets before they become public. See [docs/secrets.md](docs/secrets.md), also for what to do after a leak.
- Run `scripts/lint.sh` before you open a pull request.
- The AWS account and its security settings are described in [docs/aws-account.md](docs/aws-account.md).
- Repository settings are managed as code. See [docs/repo-settings.md](docs/repo-settings.md).
- Planned and finished changes are in `openspec/`.
