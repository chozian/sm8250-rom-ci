# Spec Delta

## MODIFIED Requirements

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
