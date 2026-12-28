# secret-scanning Specification

## Purpose

Stops secrets, private words and unsafe files before they leave a developer's machine, because everything pushed to this public repository is public at once. Also defines what to do after a leak.

## Requirements

### Requirement: Secrets stopped at commit
A commit SHALL fail when the content being committed contains a secret. The message SHALL name the file and the rule, and SHALL NOT contain the secret.

#### Scenario: Secret in a new file
- **WHEN** a developer commits a file that contains a private key
- **THEN** no commit is created, and the message names the file and the rule without showing the key

#### Scenario: Oracle values
- **WHEN** a developer commits an Oracle identity domain client secret, or a tenancy or user OCID
- **THEN** no commit is created

#### Scenario: Inline exception
- **WHEN** a line with a secret also has a comment that tells the scanner to ignore it
- **THEN** the commit still fails

### Requirement: Secrets stopped at push
A push SHALL fail when any commit it would publish contains a secret in its content or its message. The message SHALL name the commit, the rule and any file involved, and SHALL NOT contain the secret.

#### Scenario: Secret removed by a later commit
- **WHEN** one unpushed commit adds a secret and a later one removes it
- **THEN** the push fails and names the first commit

#### Scenario: First push
- **WHEN** a new branch is pushed, or the remote has no branches yet
- **THEN** every commit that the remote doesn't have is scanned

#### Scenario: Several branches in one push
- **WHEN** two branches are pushed together and only the second contains a secret
- **THEN** the push fails and neither branch is published

#### Scenario: Secret added in a merge commit
- **WHEN** a merge commit contains a secret that neither parent has
- **THEN** the push fails

### Requirement: Private words
Commits and pushes SHALL also fail when their file content contains an entry from an optional list kept outside the repository. Pushes SHALL also fail when a commit message contains one. Upper and lower case SHALL be treated as equal, and the commit's author details SHALL NOT be checked. No message SHALL show an entry.

#### Scenario: Private word in a file
- **WHEN** a developer commits a file that contains a listed entry in different upper or lower case
- **THEN** the commit fails and names the file, but not the entry

#### Scenario: Private word in a commit message
- **WHEN** an unpushed commit message contains a listed entry
- **THEN** the push fails and names the commit, but not the entry

#### Scenario: No list
- **WHEN** the list doesn't exist
- **THEN** the other checks still run, and a clean commit succeeds

#### Scenario: Unusable list
- **WHEN** the list can't be read, or an entry is too short to be useful
- **THEN** the commit or push fails and gives the reason, with the line number of a short entry but not its text

### Requirement: Unsafe files
A commit SHALL fail when it adds or changes an infrastructure state file, a key file, a keystore or a file larger than 1 MiB. A push SHALL fail when any commit it would publish does so. The message SHALL name the file.

#### Scenario: Keystore added by force
- **WHEN** a developer adds a keystore despite the ignore rules and commits it
- **THEN** the commit fails and names the file

#### Scenario: Large file
- **WHEN** a developer commits a 2 MiB file
- **THEN** the commit fails and states the limit

#### Scenario: Keystore deleted before the push
- **WHEN** an unpushed commit adds a keystore and a later one deletes it
- **THEN** the push fails and names the file

### Requirement: Fail closed
A commit or push SHALL be blocked, with a message that says what is wrong, when the scan can't be completed.

#### Scenario: Scanner unavailable
- **WHEN** the pinned scanner is missing and can't be downloaded, or doesn't match its recorded SHA-256
- **THEN** the commit or push fails and names the scanner

#### Scenario: Rules missing
- **WHEN** the file with the detection rules is missing or invalid
- **THEN** the commit or push fails, rather than using only the default rules

#### Scenario: Scanner crashes
- **WHEN** the scanner stops with an error or scans only part of the commits
- **THEN** the commit or push fails, and the message doesn't claim that a secret was found

### Requirement: One setup command
The repository SHALL provide one documented command that installs both hooks with pinned, verified tools. It SHALL be safe to run again, and SHALL change nothing outside the clone, apart from a download cache, unless asked to.

#### Scenario: Fresh clone
- **WHEN** a contributor runs the command in a fresh clone
- **THEN** the next commit and the next push are both scanned

#### Scenario: Clone shared with a sandbox
- **WHEN** the command runs on the host, and an agent sandbox with a different home directory uses the same clone
- **THEN** the hooks work in both places

#### Scenario: Hooks kept elsewhere
- **WHEN** Git is set to use a hooks directory outside the clone
- **THEN** the command stops without changing that directory, and says why

#### Scenario: Hooks for new clones
- **WHEN** a developer asks for a Git template and sets it as the default
- **THEN** new clones of this repository have the hooks, and commits in other repositories work as before

### Requirement: Leak response
The repository SHALL document what to do after a leak, with revoking the secret as the first step. It SHALL say that removing the commit isn't enough.

#### Scenario: Secret was pushed
- **WHEN** a maintainer follows the document after a secret was pushed
- **THEN** the secret is revoked before any cleanup starts, and possible misuse is checked
