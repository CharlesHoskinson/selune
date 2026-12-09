# Hearth single-threaded task pool

## ADDED Requirements

### Requirement: HRT-067 Scope completes its tasks

Where the single-threaded task pool is used, the Hearth task pool shall complete every task spawned in a scope before the scope returns.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/single_threaded_task_pool.rs:108`, `crates/bevy_tasks/src/single_threaded_task_pool.rs:111`.

#### Scenario: Acceptance

- **GIVEN** a scope that spawns three tasks returning 1, 2 and 3
- **WHEN** the scope returns
- **THEN** its result holds the three values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns before the last task completes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-067 fails

### Requirement: HRT-068 Single thread count

Where the single-threaded task pool is used, the Hearth task pool shall report exactly one thread.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/single_threaded_task_pool.rs:102`.

#### Scenario: Acceptance

- **GIVEN** a single-threaded task pool
- **WHEN** its thread count is read
- **THEN** it equals one

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the host core count
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-068 fails
