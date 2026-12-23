# Spec Delta

## Purpose

Defines the network, machine configuration and output storage for builds, so that every build starts from the same reviewed setup and exposes nothing to the internet.

## ADDED Requirements

### Requirement: No inbound access
Build instances SHALL accept no inbound network connections and SHALL have no SSH key. Interactive debugging SHALL be possible through Session Manager only.

#### Scenario: Connection from the internet
- **WHEN** a host on the internet connects to any port on a build instance's public address
- **THEN** the connection is not accepted

### Requirement: Outbound access without fixed cost
Build instances SHALL be able to reach the internet to download sources, and the network SHALL NOT contain components that are billed while no instance runs.

#### Scenario: No build is running
- **WHEN** no build instance exists
- **THEN** the project's network has no hourly charge

### Requirement: Standard machine configuration
The launch template SHALL define a pinned image, a 400 GB encrypted disk, mandatory metadata session tokens, termination on shutdown, and project tags on the instance and its disk.

#### Scenario: Instance shuts itself down
- **WHEN** an instance launched with the template's shutdown setting powers off
- **THEN** AWS terminates it and deletes its disk

#### Scenario: Image is updated
- **WHEN** a newer base image is published
- **THEN** builds keep using the pinned image until a reviewed change updates it

### Requirement: Private build outputs
Build outputs SHALL be stored encrypted in a bucket that blocks all public access and rejects requests that don't use TLS.

#### Scenario: Anonymous download
- **WHEN** an unauthenticated client requests a build output
- **THEN** AWS denies the request
