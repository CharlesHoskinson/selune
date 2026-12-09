# Hearth schedule executors

## ADDED Requirements

### Requirement: HEB-156 Executor selection

When an executor kind is set on a schedule, the Hearth scheduler shall run that schedule with the selected executor from its next run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:555`, `crates/bevy_ecs/src/schedule/executor/mod.rs:29`.

#### Scenario: Acceptance

- **GIVEN** a schedule set to the single-threaded executor kind
- **WHEN** the schedule runs
- **THEN** its executor reports the single-threaded kind

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-156
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-156 fails

### Requirement: HEB-157 Multi-threaded executor ordering

Where the multi-threaded executor kind is selected, the Hearth scheduler shall start each system at most once per run and only after every system ordered before it has finished.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:86`.

#### Scenario: Acceptance

- **GIVEN** a schedule with the multi-threaded executor kind and systems A before B, plus a system C that A skips
- **WHEN** the schedule runs
- **THEN** B starts after A finishes and dependents of skipped systems still run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-157
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-157 fails

### Requirement: HEB-158 Apply-deferred system

When an apply-deferred system runs, the Hearth scheduler shall apply the deferred buffers of every system that ran before it in that run of the schedule.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/mod.rs:159`.

#### Scenario: Acceptance

- **GIVEN** system A that queues a spawn and an explicit apply-deferred system after A
- **WHEN** the schedule runs up to the apply-deferred system
- **THEN** the spawned entity exists when the next system starts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-158
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-158 fails

### Requirement: HEB-159 Pipe parameter failure

If a system of a pipe has a parameter that fails validation with an invalid result, then the Hearth scheduler shall pass a parameter validation error to the error handler and run neither system of the pipe.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:470`.

#### Scenario: Acceptance

- **GIVEN** a pipe whose first system requires a missing resource, and the default error handler
- **WHEN** the schedule runs
- **THEN** the default handler panics on the validation error and neither system body runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-159
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-159 fails

### Requirement: HEB-160 System panic propagation

If a system panics during a schedule run, then the Hearth scheduler shall stop that run and propagate the panic to the caller of the run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:571`.

#### Scenario: Acceptance

- **GIVEN** a schedule with a system that panics and a later system that counts its runs
- **WHEN** the schedule runs
- **THEN** the run ends with the panic and the later system ran zero times

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-160
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-160 fails
