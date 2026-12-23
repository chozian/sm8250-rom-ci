# Spec Delta

## Purpose

Keeps the infrastructure state private, recoverable and safe from conflicting changes, because state can contain sensitive values and losing it makes resources hard to manage.

## ADDED Requirements

### Requirement: Encrypted state
Infrastructure state and saved plans SHALL be encrypted before they are written to disk or uploaded, and the tooling SHALL refuse to read or write unencrypted state after the initial bootstrap.

#### Scenario: Stored state is inspected
- **WHEN** someone downloads a state object directly from storage
- **THEN** its resource data is unreadable without permission to use the project's encryption key

#### Scenario: Unencrypted state is supplied
- **WHEN** the stored state is replaced with an unencrypted copy
- **THEN** the next plan fails instead of using it

### Requirement: Private state storage
State storage SHALL block all public access and SHALL reject requests that don't use TLS.

#### Scenario: Anonymous read
- **WHEN** an unauthenticated client requests a state object
- **THEN** AWS denies the request

### Requirement: State locking
Only one operation at a time SHALL be able to change a given state.

#### Scenario: Two applies at once
- **WHEN** an apply starts while another holds the lock on the same state
- **THEN** the second one stops with a lock error and changes nothing

### Requirement: Recoverable state
Earlier versions of the state SHALL stay available for at least 90 days, and the infrastructure code SHALL refuse to destroy the state storage or its encryption key.

#### Scenario: State is damaged
- **WHEN** the current state object is overwritten with bad data
- **THEN** the maintainer can restore the previous version by following the documentation

#### Scenario: Destroy is attempted
- **WHEN** the maintainer runs a destroy of the bootstrap code
- **THEN** it fails before it deletes the state storage or the key
