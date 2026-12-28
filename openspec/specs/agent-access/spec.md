# agent-access Specification

## Purpose

Limits what coding agents can do with their GitHub credential, so that human approval gates can't be passed by the agents they are meant to control.

## Requirements

### Requirement: Repo-scoped agent credential
The GitHub credential available to agents SHALL cover only this repository, SHALL expire, and SHALL let agents push branches and open pull requests.

#### Scenario: Normal agent work
- **WHEN** an agent pushes a branch that changes a workflow and opens a pull request
- **THEN** both operations succeed

#### Scenario: Another repository
- **WHEN** an agent tries to write to another repository owned by chozian
- **THEN** GitHub denies the request

### Requirement: Agents can't control gates
The agent credential SHALL NOT be able to change repository settings, rulesets or environments, start a workflow manually, or approve a pending deployment.

#### Scenario: Agent applies settings
- **WHEN** an agent runs the settings command in apply mode
- **THEN** it stops before the first write

#### Scenario: Agent starts a workflow
- **WHEN** an agent sends a manual start request for any workflow
- **THEN** GitHub denies the request and no run starts

#### Scenario: Agent approves a deployment
- **WHEN** an agent tries to approve a job waiting on `oci-build`
- **THEN** GitHub denies the request and the job keeps waiting

### Requirement: Agents don't skip the hooks
Coding agents that load the repository's committed agent settings SHALL be stopped from running a shell command that skips, redirects or removes the Git hooks. The documentation SHALL state that this is a guardrail and not a guarantee.

#### Scenario: Skipping a commit or push hook
- **WHEN** an agent runs `git commit --no-verify`, `git commit -n`, `git push --no-verify`, or a Git command with `SKIP=` set
- **THEN** the command doesn't run, and the agent is told why

#### Scenario: Redirecting or removing the hooks
- **WHEN** an agent runs a command that sets `core.hooksPath`, uninstalls the hooks or deletes the hook files
- **THEN** the command doesn't run, and the agent is told why

#### Scenario: Permission prompts are off
- **WHEN** an agent that runs without permission prompts tries to skip a hook
- **THEN** the command is still stopped

#### Scenario: Normal Git work
- **WHEN** an agent runs an ordinary commit or push, or a dry run with `git push -n`
- **THEN** the command runs, and the hooks run with it

#### Scenario: Guard can't read the command
- **WHEN** the guard fails or receives input it can't read
- **THEN** the command doesn't run
