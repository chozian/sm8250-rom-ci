# Spec Delta

## ADDED Requirements

### Requirement: Infrastructure code checks
The `lint` check SHALL fail when infrastructure code is badly formatted, is invalid, or breaks a tested rule. It SHALL need no cloud credentials, SHALL hide any that exist from the code it checks, and SHALL contact no cloud account.

#### Scenario: Tested rule is broken
- **WHEN** a pull request changes infrastructure code so that one of its tests fails
- **THEN** `lint` fails and names the test

#### Scenario: Provider doesn't match its recorded hash
- **WHEN** the downloaded provider doesn't match the committed lock file
- **THEN** `lint` fails without running the provider

#### Scenario: Credentials exist on the machine
- **WHEN** a developer who is signed in to a cloud account runs the checks
- **THEN** the provider receives none of the credential settings from the developer's environment

#### Scenario: No infrastructure code
- **WHEN** the repository contains no infrastructure code
- **THEN** the infrastructure check passes and says that there was nothing to check
