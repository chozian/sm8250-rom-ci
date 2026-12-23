# Spec Delta

## Purpose

Limits who can get AWS credentials for this project and what those credentials can do, so that a leaked token or a bad workflow has a small and known effect.

## ADDED Requirements

### Requirement: Keyless CI access
GitHub jobs SHALL get AWS access only by exchanging a GitHub OIDC token for credentials that last at most one hour. No long-lived AWS key SHALL be stored in GitHub or in the repository.

#### Scenario: Approved job
- **WHEN** a job in the `aws-build` environment is approved and requests AWS credentials
- **THEN** it receives temporary credentials for the CI role

### Requirement: Exact trust
The CI role SHALL accept only tokens whose subject is exactly this repository's immutable identity with the `aws-build` environment, and whose audience is `sts.amazonaws.com`.

#### Scenario: Job outside the environment
- **WHEN** a job in this repository that doesn't use the `aws-build` environment tries to assume the CI role
- **THEN** AWS denies the request

#### Scenario: Another repository
- **WHEN** a job in a fork, or in a new repository that reuses this one's name, tries to assume the CI role
- **THEN** AWS denies the request

### Requirement: Restricted launches
The CI role SHALL be able to launch instances only in us-east-2, from the project's launch template, with an approved instance type, the approved image, the project's subnets and security group, and the project tag. It SHALL NOT be able to use disks larger or faster than the template's.

#### Scenario: Approved launch
- **WHEN** the CI role requests a launch from the project's template without overriding a restricted value
- **THEN** AWS authorizes the request, for both on-demand and spot

#### Scenario: Restricted value is changed
- **WHEN** the CI role requests a launch without the template, or overrides the instance type, image, disk, security group or project tag with a value that isn't approved
- **THEN** AWS denies the request

### Requirement: Restricted instance control
The CI role SHALL be able to terminate only instances that carry the project tag, and SHALL NOT be able to add tags to existing resources.

#### Scenario: Unrelated instance
- **WHEN** the CI role tries to terminate an instance without the project tag, or to add that tag to it
- **THEN** AWS denies the request

### Requirement: No privilege escalation
The CI role SHALL be able to pass only the build instance role, and only to EC2. It SHALL NOT be able to change IAM, the launch template, or infrastructure state.

#### Scenario: Another role is passed
- **WHEN** the CI role requests a launch with a different instance profile
- **THEN** AWS denies the request

#### Scenario: Template is changed
- **WHEN** the CI role tries to create a launch template version
- **THEN** AWS denies the request

### Requirement: Isolated build instances
A build instance SHALL be able to write build outputs only under its own prefix, and SHALL NOT be able to read, overwrite or delete another instance's outputs. Its only other AWS access SHALL be what Session Manager needs.

#### Scenario: Instance writes its outputs
- **WHEN** a build instance uploads a file under its own prefix
- **THEN** the upload succeeds and the CI role can read the file

#### Scenario: Instance targets another prefix
- **WHEN** a build instance writes to another instance's prefix
- **THEN** AWS denies the request
