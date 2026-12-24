# Spec Delta

## ADDED Requirements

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
