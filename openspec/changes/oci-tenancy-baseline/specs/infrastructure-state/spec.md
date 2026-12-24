# Spec Delta

## Purpose

Keeps the infrastructure state private, recoverable, free of secrets and safe from conflicting changes, because losing or leaking it would make the project's Oracle resources hard to manage or easier to attack.

## ADDED Requirements

### Requirement: Private state
Only the tenancy's administrators SHALL be able to read or change the state. The state storage SHALL refuse public access, and no policy SHALL give GitHub jobs, build machines or other users access to it.

#### Scenario: Anonymous read
- **WHEN** someone requests a state file without signing in
- **THEN** Oracle refuses the request

### Requirement: State locking
Only one operation at a time SHALL be able to change a given state.

#### Scenario: Two operations at once
- **WHEN** a second operation starts while the first holds the lock
- **THEN** the second one stops with a lock error and changes nothing

#### Scenario: Lock left behind
- **WHEN** an interrupted run leaves a lock behind
- **THEN** later runs stop until the maintainer removes the lock by following the documentation

### Requirement: Recoverable state
Replaced and deleted versions of the state SHALL stay available for at least 90 days. The current version SHALL never expire.

#### Scenario: State is damaged
- **WHEN** the current state is overwritten with bad data
- **THEN** the maintainer can restore the previous version by following the documentation, and a plan then shows no changes

### Requirement: Protected from destroy
The infrastructure code SHALL refuse to delete the state storage or the compartments that hold it.

#### Scenario: Destroy is attempted
- **WHEN** the maintainer plans a destroy of the tenancy code
- **THEN** it fails before anything is deleted

### Requirement: No secrets in state
The state SHALL contain no password, token, private key or other secret. The repository SHALL provide a command that scans the stored state without writing it to disk and without showing what it finds.

#### Scenario: Clean state
- **WHEN** the maintainer scans a state that contains Oracle identifiers but no secret
- **THEN** the command reports it as clean

#### Scenario: Secret in the state
- **WHEN** the state contains an Oracle client secret
- **THEN** the command fails and names the rule, but not the secret

#### Scenario: State can't be read
- **WHEN** the command receives no valid state
- **THEN** it fails and doesn't report the state as clean

### Requirement: Applied only from reviewed code
Infrastructure SHALL be applied only from merged code, in a clone that coding agents can't write to.

#### Scenario: Agent edits infrastructure code
- **WHEN** an agent changes infrastructure code in its own workspace
- **THEN** the change can't reach the maintainer's Oracle session before it is merged
