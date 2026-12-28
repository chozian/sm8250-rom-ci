# workflow-policy Specification

## Purpose

Defines the security rules that workflows and committed files must meet, and makes sure they are checked before anything merges.

## Requirements

### Requirement: Lint on every pull request
Every pull request to `main` SHALL run one check named `lint`, without secrets and with only read access to repository contents.

#### Scenario: Pull request from a fork
- **WHEN** an approved workflow run starts for a fork's pull request
- **THEN** `lint` completes with no secrets and no OIDC token permission

### Requirement: Same checks locally
The repository SHALL provide one command that runs the same checks as `lint`, with the same tool versions.

#### Scenario: Local run
- **WHEN** a developer runs the command on an unmodified checkout of a commit that passed `lint`
- **THEN** it passes locally too

#### Scenario: Tool download is altered
- **WHEN** a downloaded tool doesn't match its recorded SHA-256
- **THEN** the command stops without running that tool

### Requirement: Minimal workflow permissions
Every workflow SHALL declare `permissions: {}` at the top level and grant permissions per job.

#### Scenario: Top-level permissions missing
- **WHEN** a workflow omits the top-level `permissions: {}`
- **THEN** `lint` fails and names the workflow

### Requirement: Privileged workflows are manual
A workflow that requests `id-token: write` or references an environment SHALL be triggered only by `workflow_dispatch`. No workflow SHALL use `pull_request_target`.

#### Scenario: Privileged workflow with another trigger
- **WHEN** a workflow requests `id-token: write` and also runs on `push`
- **THEN** `lint` fails and names the workflow

#### Scenario: pull_request_target
- **WHEN** any workflow uses `pull_request_target`
- **THEN** `lint` fails

### Requirement: Forbidden files
The `lint` check SHALL fail when the repository tracks infrastructure state files, private keys or keystores.

#### Scenario: State file is committed
- **WHEN** a pull request adds a `.tfstate` file, even by overriding the ignore rules
- **THEN** `lint` fails and names the file, without printing its content

### Requirement: Action updates
The repository SHALL receive automated pull requests that update pinned actions.

#### Scenario: New action version
- **WHEN** a pinned action has a newer eligible release
- **THEN** a pull request updates its SHA and must pass `lint` before it can merge

### Requirement: Secret scan in lint
The `lint` check SHALL scan every commit reachable from the checked-out commit, with the same scanner version and rules as the local hooks. It SHALL fail when a commit contains a secret, and SHALL NOT print the secret.

#### Scenario: Secret in a pull request
- **WHEN** a pull request has one commit that adds a secret and a later one that removes it
- **THEN** `lint` fails and names the first commit, the file and the rule

#### Scenario: Incomplete history
- **WHEN** the check runs in a clone that doesn't have the full history
- **THEN** it fails and says so, rather than reporting a clean result

#### Scenario: Private word list on the machine
- **WHEN** a developer who has a private word list runs the same check locally
- **THEN** the result doesn't depend on that list

### Requirement: Infrastructure code checks
The `lint` check SHALL fail when infrastructure code is badly formatted, is invalid, breaks a tested rule, or is in a place or under a file name where it wouldn't be checked. It SHALL need no cloud credentials, SHALL hide any that exist from the code it checks, except a password in a proxy address and tokens in the file that `TF_CLI_CONFIG_FILE` names, and SHALL contact no cloud account.

#### Scenario: Tested rule is broken
- **WHEN** a pull request changes infrastructure code so that one of its tests fails
- **THEN** `lint` fails and names the test

#### Scenario: Provider doesn't match its recorded hash
- **WHEN** the downloaded provider doesn't match the committed lock file
- **THEN** `lint` fails without running the provider

#### Scenario: Credentials exist on the machine
- **WHEN** a developer whose environment variables hold credentials for any cloud or other service runs the checks
- **THEN** the provider receives none of those variables, except the proxy settings that downloads need

#### Scenario: Code outside a module directory
- **WHEN** Terraform code is outside `infra/`, directly in it, or nested deeper than a module's own directory and its `tests/`
- **THEN** `lint` fails and names the file

#### Scenario: File name that isn't checked
- **WHEN** an infrastructure code file, not a backup copy such as `main.tf~`, has a name that Terraform ignores or `lint` doesn't validate, such as `.main.tf`, `MAIN.TF`, `main.tofu`, `rules.tftest.txt` or `list.tfquery.hcl`
- **THEN** `lint` fails and names the file

#### Scenario: Symbolic link in the infrastructure directory
- **WHEN** `infra/` is a symbolic link or contains one
- **THEN** `lint` fails and names the link

#### Scenario: No infrastructure code
- **WHEN** the repository contains no infrastructure code
- **THEN** the infrastructure check passes and says that there was nothing to check
