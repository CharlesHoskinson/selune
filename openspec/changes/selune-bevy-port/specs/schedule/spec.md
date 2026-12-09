# Hearth schedules, ordering, sets and run conditions

## ADDED Requirements

### Requirement: HRT-029 System order

When a system is ordered before another system in a schedule, the Hearth scheduler shall finish the first system before it starts the second system in every run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/config.rs:377`, `crates/bevy_ecs/src/schedule/config.rs:404`.

#### Scenario: Acceptance

- **GIVEN** systems A and B with A before B that append to a log
- **WHEN** the schedule runs
- **THEN** the log reads A then B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores before constraints
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-029 fails

### Requirement: HRT-030 System set order

When a system set is ordered before another system set, the Hearth scheduler shall run every system of the first set before any system of the second set.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/config.rs:377`, `crates/bevy_ecs/src/schedule/config.rs:404`.

#### Scenario: Acceptance

- **GIVEN** sets S1 before S2 with two systems each
- **WHEN** the schedule runs
- **THEN** every S1 entry precedes every S2 entry in the log

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders only the first member of each set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-030 fails

### Requirement: HRT-031 Chained systems

When systems are chained, the Hearth scheduler shall run them in their listed order.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/config.rs:566`.

#### Scenario: Acceptance

- **GIVEN** systems A, B and C chained
- **WHEN** the schedule runs
- **THEN** the log reads A, B, C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops chain edges
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-031 fails

### Requirement: HRT-032 Dependency cycle

If the ordering constraints of a schedule form a cycle, then the Hearth schedule builder shall reject the schedule with a dependency cycle error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/error.rs:99`.

#### Scenario: Acceptance

- **GIVEN** A before B and B before A
- **WHEN** the schedule is built
- **THEN** the build fails with a dependency cycle error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the cycle silently
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-032 fails

### Requirement: HRT-033 Hierarchy cycle

If the set membership of a schedule forms a cycle, then the Hearth schedule builder shall reject the schedule with a hierarchy cycle error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/error.rs:93`.

#### Scenario: Acceptance

- **GIVEN** set S1 in S2 and S2 in S1
- **WHEN** the schedule is built
- **THEN** the build fails with a hierarchy cycle error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts cyclic membership
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-033 fails

### Requirement: HRT-034 Cross dependency

If two nodes of a schedule are related both by set membership and by ordering, then the Hearth schedule builder shall reject the schedule with a cross-dependency error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/graph/dag.rs:434`, `crates/bevy_ecs/src/schedule/mod.rs:798`.

#### Scenario: Acceptance

- **GIVEN** set B in set A and B after A
- **WHEN** the schedule is built
- **THEN** the build fails with a cross-dependency error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that checks only one of the two graphs
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-034 fails

### Requirement: HRT-035 Ordered sets must not intersect

If two system sets that are ordered relative to each other share a member, then the Hearth schedule builder shall reject the schedule with a sets-intersect error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/mod.rs:813`, `crates/bevy_ecs/src/schedule/error.rs:37`.

#### Scenario: Acceptance

- **GIVEN** system foo in sets A and C with A before B before C
- **WHEN** the schedule is built
- **THEN** the build fails with a sets-intersect error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts the shared member
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-035 fails

### Requirement: HRT-036 System run condition

If the run condition of a system evaluates to false, then the Hearth scheduler shall skip that system for the current run of the schedule.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:107`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:128`.

#### Scenario: Acceptance

- **GIVEN** system A with a condition that returns false
- **WHEN** the schedule runs
- **THEN** A does not run and later systems still run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores system conditions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-036 fails

### Requirement: HRT-037 System set run condition

When a system set with run conditions is first reached in a schedule run, the Hearth scheduler shall evaluate the set conditions exactly once for that run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:84`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:103`.

#### Scenario: Acceptance

- **GIVEN** set S with two members and a counting condition that returns true
- **WHEN** the schedule runs
- **THEN** both members run and the condition ran once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that evaluates the set condition once per member
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-037 fails

### Requirement: HRT-038 False set condition skips members

If a run condition of a system set evaluates to false, then the Hearth scheduler shall skip every member system of that set for the current run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:97`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:99`.

#### Scenario: Acceptance

- **GIVEN** set S with two members and a condition that returns false
- **WHEN** the schedule runs
- **THEN** neither member runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips only the first member of the set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-038 fails

### Requirement: HRT-039 Startup schedules run first

When the Main schedule runs for the first time, the Hearth app shall run the startup schedules in startup order before the frame schedules.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:233`, `crates/bevy_app/src/main_schedule.rs:290`.

#### Scenario: Acceptance

- **GIVEN** systems logging in PreStartup, Startup, PostStartup and First
- **WHEN** Main runs twice
- **THEN** the log reads PreStartup, Startup, PostStartup, First, First

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs startup schedules on every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-039 fails

### Requirement: HRT-040 Frame schedule order

When the Main schedule runs, the Hearth app shall run First, PreUpdate, RunFixedMainLoop, Update, SpawnScene, PostUpdate and Last in that order.

Source: Bevy v0.20.1 `crates/bevy_app/src/main_schedule.rs:224`, `crates/bevy_app/src/main_schedule.rs:301`.

#### Scenario: Acceptance

- **GIVEN** a logging system in each frame schedule
- **WHEN** Main runs once after startup
- **THEN** the log matches the listed order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps Update and PostUpdate
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-040 fails
