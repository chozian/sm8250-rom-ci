# Spec Delta

## ADDED Requirements

### Requirement: Infrastructure code checks
The `lint` check SHALL fail when infrastructure code is badly formatted, is invalid, or breaks a tested access rule. It SHALL need no AWS credentials and SHALL contact no AWS account.

#### Scenario: Trust is loosened
- **WHEN** a pull request adds a wildcard to the CI role's trusted subject
- **THEN** `lint` fails

#### Scenario: Provider doesn't match its recorded hash
- **WHEN** the downloaded provider doesn't match the committed lock file
- **THEN** `lint` fails without running the provider
