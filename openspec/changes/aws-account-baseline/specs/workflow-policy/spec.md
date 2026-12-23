# Spec Delta

## ADDED Requirements

### Requirement: Infrastructure code checks
The `lint` check SHALL fail when infrastructure code is badly formatted, is invalid, or breaks a tested rule. It SHALL need no AWS credentials and SHALL contact no AWS account.

#### Scenario: Tested rule is broken
- **WHEN** a pull request changes infrastructure code so that one of its tests fails
- **THEN** `lint` fails and names the test

#### Scenario: Provider doesn't match its recorded hash
- **WHEN** the downloaded provider doesn't match the committed lock file
- **THEN** `lint` fails without running the provider
