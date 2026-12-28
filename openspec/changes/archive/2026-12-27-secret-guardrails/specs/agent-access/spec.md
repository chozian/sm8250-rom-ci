# Spec Delta

## ADDED Requirements

### Requirement: Agents don't skip the hooks
Coding agents that load the repository's committed agent settings SHALL be stopped from running a shell command that skips, redirects or removes the Git hooks. The documentation SHALL state that this is a guardrail and not a guarantee.

#### Scenario: Skipping a commit or push hook
- **WHEN** an agent runs `git commit --no-verify`, `git commit -n`, `git push --no-verify`, or a Git command with `SKIP=` set
- **THEN** the command doesn't run, and the agent is told why

#### Scenario: Redirecting or removing the hooks
- **WHEN** an agent runs a command that sets `core.hooksPath`, uninstalls the hooks or deletes the hook files
- **THEN** the command doesn't run, and the agent is told why

#### Scenario: Permission prompts are off
- **WHEN** an agent that runs without permission prompts tries to skip a hook
- **THEN** the command is still stopped

#### Scenario: Normal Git work
- **WHEN** an agent runs an ordinary commit or push, or a dry run with `git push -n`
- **THEN** the command runs, and the hooks run with it

#### Scenario: Guard can't read the command
- **WHEN** the guard fails or receives input it can't read
- **THEN** the command doesn't run
