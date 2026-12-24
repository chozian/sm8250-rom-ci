# Spec Delta

## ADDED Requirements

### Requirement: No secret-storing infrastructure code
The `lint` check SHALL fail when infrastructure code uses a resource or data source from a maintained list of types that store a secret in the state. The message SHALL name the file and the type.

#### Scenario: Resource that stores a secret
- **WHEN** a pull request adds an Oracle resource that creates an API key, an auth token or an application with a client secret
- **THEN** `lint` fails and names the file and the resource type

#### Scenario: Data source that reads a secret
- **WHEN** a pull request adds a data source that reads an application's client secret or a stored secret
- **THEN** `lint` fails and names the file and the data source type
