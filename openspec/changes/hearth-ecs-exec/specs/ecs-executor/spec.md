# Hearth schedule executors

## ADDED Requirements

### Requirement: HEB-156 Executor selection

When an executor is set on a schedule, the Hearth scheduler shall initialize that executor with the built schedule and run the schedule with it from the next run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:556`, `crates/bevy_ecs/src/schedule/schedule.rs:641`, `crates/bevy_ecs/src/schedule/executor/mod.rs:48`.

#### Scenario: Acceptance

- **GIVEN** a schedule that ran once with the default executor, then set to a single-threaded executor
- **WHEN** the schedule runs again
- **THEN** the single-threaded executor is initialized before the run and runs every system once

#### Scenario: Default executor

- **GIVEN** a new schedule on wasm or without the std and multi_threaded features
- **WHEN** the schedule runs
- **THEN** it runs with the single-threaded executor, and with the multi-threaded executor on native with both features

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-156
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-156 fails

### Requirement: HEB-157 Multi-threaded executor ordering

Where the multi-threaded executor is selected, the Hearth scheduler shall start each system at most once per run and only after every system ordered before it has finished or been skipped.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:757`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:742`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:747`.

#### Scenario: Acceptance

- **GIVEN** a schedule with the multi-threaded executor and systems A then B chained, where A has a run condition that returns false and B inserts resource R
- **WHEN** the schedule runs
- **THEN** A is skipped, B runs once and R exists after the run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-157
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-157 fails

### Requirement: HEB-158 Apply-deferred system

When an apply-deferred system runs, the Hearth scheduler shall apply the pending deferred buffers of every system that finished earlier in that run and whose buffers are not yet applied.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:132`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:683`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:215`.

#### Scenario: Acceptance

- **GIVEN** system A that queues a spawn and an explicit apply-deferred system after A
- **WHEN** the schedule runs up to the apply-deferred system
- **THEN** the spawned entity exists when the next system starts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-158
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-158 fails

### Requirement: HEB-159 Pipe parameter failure

If the first system of a pipe has a parameter that fails validation without the skip flag, then the Hearth scheduler shall pass the validation error to the error handler and run neither system body of the pipe.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:513`, `crates/bevy_ecs/src/system/function_system.rs:718`, `crates/bevy_ecs/src/system/system.rs:404`.

#### Scenario: Acceptance

- **GIVEN** a pipe whose first system requires a missing resource, and the default error handler
- **WHEN** the schedule runs
- **THEN** the default handler panics on the validation error and neither system body runs

#### Scenario: Second system parameter fails

- **GIVEN** a pipe whose second system requires a missing resource, and an error handler that records calls
- **WHEN** the schedule runs
- **THEN** the first system body runs, the second does not, and the handler is called once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-159
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-159 fails

### Requirement: HEB-160 System panic propagation

If a system panics during a schedule run, then the Hearth scheduler shall pass the panic to the error handler as a panic error and propagate to the caller of the run any panic that the error handler raises.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:283`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:308`, `crates/bevy_ecs/src/error/handler.rs:155`.

#### Scenario: Acceptance

- **GIVEN** a schedule with a system that panics with payload P, and the default error handler
- **WHEN** the schedule runs
- **THEN** the run ends with a panic carrying payload P

#### Scenario: Non-panicking handler

- **GIVEN** a schedule with a system that panics, and an error handler that records calls without panicking
- **WHEN** the schedule runs
- **THEN** the handler is called once with a system context and the run returns normally

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-160
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-160 fails
