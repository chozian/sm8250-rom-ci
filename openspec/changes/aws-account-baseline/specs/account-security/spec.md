# Spec Delta

## Purpose

Sets the account-wide security defaults, so that a mistake in one project resource doesn't expose data, leave access open or go unrecorded.

## ADDED Requirements

### Requirement: Protected root user
The root user SHALL have MFA and no access keys, and SHALL NOT be used for daily work.

#### Scenario: Root is inspected
- **WHEN** the maintainer checks the IAM credential report
- **THEN** it shows MFA on root and no active root access key

### Requirement: No long-lived identities
People SHALL sign in through IAM Identity Center with MFA. The account SHALL contain no IAM users.

#### Scenario: Maintainer uses the CLI
- **WHEN** the maintainer signs in for command-line work
- **THEN** they receive temporary credentials, and no access key is stored on their machine

#### Scenario: IAM user appears
- **WHEN** an IAM user exists
- **THEN** the inventory reports it as unexpected

### Requirement: Public access blocked by default
The account SHALL block public S3 access, public sharing of disk snapshots, and new public sharing of machine images.

#### Scenario: Bucket is made public
- **WHEN** someone adds a public policy to any bucket in the account
- **THEN** AWS rejects it

### Requirement: Safe compute defaults
Every region enabled by default SHALL encrypt new disks and require metadata session tokens unless a launch sets its own value. No region SHALL keep an unused default network.

#### Scenario: Disk is created without options
- **WHEN** a disk is created in any of these regions without an encryption setting
- **THEN** it is encrypted

### Requirement: Audit trail
Management activity in all regions SHALL be recorded in a private, encrypted log with integrity validation, and kept for one year.

#### Scenario: Change in an unused region
- **WHEN** someone creates a resource in any region
- **THEN** the log records who did it, when and from where

### Requirement: External access findings
The account SHALL be checked continuously for resources that are shared with outside identities.

#### Scenario: Role trusts another account
- **WHEN** a role is changed to trust an unknown account
- **THEN** an access finding appears for it

### Requirement: Cost alert
The maintainer SHALL be alerted by email when actual or forecast monthly cost passes a set limit. The limit and the address SHALL NOT be stored in the repository.

#### Scenario: Forecast passes the limit
- **WHEN** the forecast cost for the month passes the limit
- **THEN** AWS emails the maintainer
