# Spec Delta

## Purpose

Shows what exists in the AWS account, so that leftovers can be found before a cleanup and unexpected resources can be noticed later.

## ADDED Requirements

### Requirement: Read-only inventory
The inventory command SHALL list resources in every enabled region, IAM identities and credentials, and recent cost by service. It SHALL NOT create, change or delete any resource.

#### Scenario: Leftover in an unused region
- **WHEN** a covered resource exists in a region the project doesn't use
- **THEN** the inventory lists it with its region, type and identifier

#### Scenario: Billed service isn't covered
- **WHEN** a service had recent charges but the inventory doesn't inspect that service
- **THEN** the inventory names the service as needing a manual check

### Requirement: Honest gaps
The inventory command SHALL report every region or service that it couldn't read. It SHALL exit 0 when only expected or deliberately kept items exist, 1 when it finds others, and 2 when any read failed.

#### Scenario: Access is denied
- **WHEN** AWS denies one of the reads
- **THEN** the inventory names that service and region as unread and exits 2, rather than showing it as empty

### Requirement: Private results
The inventory command SHALL save its results outside the repository, readable only by the user who ran it.

#### Scenario: Output path is in the repository
- **WHEN** the user chooses an output path inside the repository
- **THEN** the command stops before it reads anything from AWS
