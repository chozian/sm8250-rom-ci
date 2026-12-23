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
The agent credential SHALL NOT be able to change repository settings, rulesets or environments, or approve a pending deployment.

#### Scenario: Agent applies settings
- **WHEN** an agent runs the settings command in apply mode
- **THEN** it stops before the first write

#### Scenario: Agent approves a deployment
- **WHEN** an agent tries to approve a job waiting on `aws-build`
- **THEN** GitHub denies the request and the job keeps waiting
