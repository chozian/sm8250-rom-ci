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
