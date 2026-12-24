# Spec Delta

## MODIFIED Requirements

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
