# Spec Delta

## Purpose

Keeps the retired AWS account empty, locked and in good standing, so that an account nobody uses can't cost money or give someone access.

## ADDED Requirements

### Requirement: Protected root user
The root user SHALL have at least two security keys as MFA devices and no access keys.

#### Scenario: Root is inspected
- **WHEN** the maintainer checks root's security credentials page
- **THEN** it shows at least two security keys and no access key

### Requirement: No other identities
Root SHALL be the only identity that can sign in. The account SHALL contain no IAM users, no IAM Identity Center, no outside sign-in providers, and no roles except those that AWS creates for its own services.

#### Scenario: Role is left over
- **WHEN** the account contains a role that isn't an AWS service role
- **THEN** the account isn't considered retired until the role is deleted

### Requirement: Temporary credentials only
Command-line access SHALL use temporary credentials from a browser sign-in. The maintainer SHALL sign out when the work is done.

#### Scenario: Maintainer uses the CLI
- **WHEN** the maintainer signs in for command-line work
- **THEN** they receive temporary credentials, and no access key is created

### Requirement: Empty account
The account SHALL contain only what AWS provides, the lockdown settings, and items that the maintainer deliberately keeps. It SHALL contain no default networks, and SHALL cost nothing while idle.

#### Scenario: Idle month
- **WHEN** a full month passes in which nobody works in the account
- **THEN** the bill for that month is zero

### Requirement: Public access blocked
The account SHALL block public S3 access for all buckets, including ones created later.

#### Scenario: Bucket is made public
- **WHEN** someone adds a public policy to any bucket in the account
- **THEN** AWS rejects it

### Requirement: Cost alerts
The maintainer SHALL be alerted by email about any spending and about unusual spending. The address SHALL NOT be stored in the repository.

#### Scenario: Something starts to cost money
- **WHEN** AWS records a charge in the account
- **THEN** AWS emails the maintainer

### Requirement: Reachable owner
The account's email address, phone number, security contact and payment method SHALL be current, so that AWS can reach the maintainer and the account stays in good standing.

#### Scenario: AWS reports a problem
- **WHEN** AWS sends a security or billing notice
- **THEN** it reaches the maintainer
