# Spec Delta

## Purpose

Keeps the Oracle tenancy safe for the project and for the personal VMs that share it, so that a stolen login, a forgotten credential or a project change can't cause large costs or damage.

## ADDED Requirements

### Requirement: Existing resources stay untouched
Project work SHALL NOT change, stop, tag, move or limit any resource that existed in the tenancy before the project, except for identities, credentials and policies that the maintainer has chosen to remove.

#### Scenario: Baseline is finished
- **WHEN** the maintainer compares the inventory from before the work with one taken after it
- **THEN** every VM, disk, network and backup policy that existed before has the same settings

#### Scenario: Problem on an existing VM
- **WHEN** the review finds a problem on an existing VM
- **THEN** it is reported privately to the maintainer, and nothing is changed

### Requirement: MFA for console sign-in
Every console sign-in SHALL require a second factor, including sign-ins by administrators. Each administrator SHALL have at least two registered factors.

#### Scenario: Password only
- **WHEN** someone signs in to the console with a correct password but no second factor
- **THEN** Oracle refuses the sign-in

#### Scenario: One factor is lost
- **WHEN** an administrator loses one factor
- **THEN** they can still sign in with another one

### Requirement: Emergency access
A second administrator SHALL exist for emergencies only, with its own factors, an email address in a different mailbox from the daily administrator's, and recovery codes stored offline. Its sign-in SHALL be tested before any sign-on rule changes.

#### Scenario: Daily administrator is locked out
- **WHEN** the daily administrator can't sign in
- **THEN** the maintainer can sign in as the emergency administrator and repair the access

### Requirement: Short-lived command-line access
Administrators SHALL use temporary sessions from a browser sign-in for command-line work, and SHALL NOT have API keys.

#### Scenario: Maintainer uses the command line
- **WHEN** the maintainer signs in for command-line work
- **THEN** they receive a session that expires, and no API key is created

### Requirement: Only needed access exists
The tenancy SHALL contain only the users, groups, policies and long-lived credentials that something uses. The maintainer SHALL check whether an existing service uses a credential before removing it.

#### Scenario: Credential used by an existing service
- **WHEN** the review finds a credential that one of the existing VMs uses
- **THEN** it stays, and the maintainer records the reason privately

#### Scenario: Unused credential
- **WHEN** the review finds a credential that nothing uses
- **THEN** the maintainer removes it

### Requirement: Security findings reach the maintainer
The tenancy SHALL be monitored for risky settings and activity in all compartments, and new findings SHALL be emailed to the maintainer. The monitoring SHALL NOT change any resource by itself.

#### Scenario: Risky change
- **WHEN** a change that the monitoring treats as risky is made in any compartment
- **THEN** the maintainer receives an email about it, and the resource stays as it is

### Requirement: Cost alerts
The maintainer SHALL receive an email when the actual or forecast cost of the whole tenancy, or of the project alone, passes a limit they chose. Limits and addresses SHALL NOT be stored in the repository.

#### Scenario: Project spends too much
- **WHEN** the project's actual or forecast cost passes its limit
- **THEN** the maintainer receives an email

### Requirement: Caps on unused machine types
The tenancy SHALL refuse to launch types of machine that neither the project nor the existing VMs use. A cap SHALL NOT cover a type that an existing VM uses.

#### Scenario: GPU machine is launched
- **WHEN** an administrator tries to launch a GPU machine in any compartment
- **THEN** Oracle refuses it because of a quota

#### Scenario: Existing VM must be recreated
- **WHEN** the maintainer creates a VM of the same type and size as an existing one
- **THEN** no project quota stops it

### Requirement: Tenancy-wide limit on build machines
The tenancy SHALL limit the machine type used for builds to the size of one build machine in each availability domain, counted across all compartments.

#### Scenario: Launch outside the build compartment
- **WHEN** someone tries to launch a machine of the build type with more than 16 cores in any compartment
- **THEN** Oracle refuses it because of a quota

#### Scenario: Normal build machine
- **WHEN** one machine of the build type with 16 cores and 64 GB is launched and no other is running
- **THEN** the tenancy-wide limit doesn't stop it

### Requirement: Separate place for the project
Project resources SHALL be in the project's own compartments. The root compartment SHALL hold only what must be there or what protects the whole tenancy.

#### Scenario: Project resource is listed
- **WHEN** the maintainer lists the storage, compute and network resources in the root compartment
- **THEN** none of them belongs to the project
