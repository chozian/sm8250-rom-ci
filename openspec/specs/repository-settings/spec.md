# repository-settings Specification

## Purpose

Keeps the repository's GitHub settings declared in version control, so that they can be reviewed, reapplied and checked for drift.

## Requirements

### Requirement: Drift check
The settings command SHALL compare live settings with the declared settings without changing anything, and this SHALL be its default mode. It SHALL exit 0 when in sync, 1 on drift, and 2 when it can't complete the comparison.

#### Scenario: Settings match
- **WHEN** the check runs and every declared setting matches
- **THEN** it exits 0 and sends no write request

#### Scenario: A setting was changed by hand
- **WHEN** a declared setting differs from its live value
- **THEN** it prints the setting with its declared and live values, and exits 1

#### Scenario: Credential can't read a setting
- **WHEN** GitHub denies a read or omits a protected field such as ruleset bypass actors
- **THEN** it names that setting as unverified and exits 2, rather than reporting it as in sync

### Requirement: Undeclared objects are reported
The settings command SHALL report live rulesets and environments that are not declared as drift, and SHALL NOT delete them.

#### Scenario: Extra environment exists
- **WHEN** a live environment has no declaration
- **THEN** check reports it as drift, and apply leaves it in place

### Requirement: Idempotent apply
The settings command SHALL change live settings only in an explicit apply mode, and repeated applies SHALL converge on the same state.

#### Scenario: Apply twice
- **WHEN** apply succeeds and is run again
- **THEN** the second run creates no duplicate rulesets, environments or branch policies, and a following check exits 0

#### Scenario: Apply without admin rights
- **WHEN** apply runs with a credential that isn't a repository admin
- **THEN** it stops before the first write and exits 2

### Requirement: Protected main branch
Changes to `main` SHALL arrive only by squash-merged pull request with a passing `lint` check reported by GitHub Actions. No actor SHALL be able to bypass this.

#### Scenario: Direct push
- **WHEN** any user, including an admin, pushes a commit directly to `main`
- **THEN** GitHub rejects the push

#### Scenario: Lint fails
- **WHEN** a pull request's `lint` check is failing or missing
- **THEN** GitHub blocks the merge

#### Scenario: Force-push or deletion
- **WHEN** any user force-pushes or deletes `main`
- **THEN** GitHub rejects the operation

### Requirement: Fixed tags and releases
Existing tags SHALL NOT be movable or deletable, and published releases SHALL be immutable.

#### Scenario: Tag is moved
- **WHEN** any user updates or deletes an existing tag
- **THEN** GitHub rejects the operation

#### Scenario: Published asset is replaced
- **WHEN** a user tries to change an asset on a published release
- **THEN** GitHub rejects the change

### Requirement: Gated environments
The `oci-build` and `release` environments SHALL each require approval from chozian. The `oci-watch` environment SHALL require no approval, so that follow-up jobs can continue a run that chozian started. All three SHALL accept only jobs running from `main`.

#### Scenario: Job from main
- **WHEN** a job on `main` references `oci-build` or `release`
- **THEN** it waits for chozian's approval, even if chozian started it

#### Scenario: Follow-up job from main
- **WHEN** a job on `main` references `oci-watch`
- **THEN** it starts without waiting for approval

#### Scenario: Job from another branch
- **WHEN** a job on any other branch or tag references any of the three environments
- **THEN** GitHub refuses to run the job

#### Scenario: Reviewer is removed by hand
- **WHEN** the live `oci-build` environment no longer requires approval
- **THEN** the settings check reports drift and exits 1

### Requirement: Restricted Actions policy
GitHub Actions SHALL run only GitHub-owned or explicitly allowlisted actions pinned to a full commit SHA, SHALL give workflows a read-only token by default, and SHALL require approval for every outside contributor's workflow run.

#### Scenario: Unlisted action
- **WHEN** a workflow uses a third-party action that isn't allowlisted
- **THEN** GitHub refuses to run it

#### Scenario: Outside contributor returns
- **WHEN** an outside contributor with an earlier merged pull request opens another one
- **THEN** its workflows wait for a maintainer's approval
