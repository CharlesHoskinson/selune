# Hearth systems and system parameters

## ADDED Requirements

### Requirement: HEB-042 Function system run

When a function system runs, the Hearth system runtime shall fetch every declared parameter from the world and call the function with those parameters.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/mod.rs:183`, `crates/bevy_ecs/src/system/function_system.rs:497`.

#### Scenario: Acceptance

- **GIVEN** a function system with parameters Res of R and Query of A
- **WHEN** the system runs on a world holding R and two entities with A
- **THEN** the function receives R and a query that yields both entities

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-042
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-042 fails

### Requirement: HEB-043 System last-run tick

When a system finishes a run, the Hearth system runtime shall store the change tick of that run as the last-run tick of the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:88`, `crates/bevy_ecs/src/system/system_param.rs:1600`.

#### Scenario: Acceptance

- **GIVEN** a system that ran at tick 5
- **WHEN** the system runs again at tick 9
- **THEN** the system reports last_run 9, and during the second run SystemChangeTick reports last_run 5 and this_run 9

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-043
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-043 fails

### Requirement: HEB-044 System names

The Hearth system runtime shall report the name of a function system as the explicitly set name, or as the name of its function for a system without an explicit name.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_name.rs:39`, `crates/bevy_ecs/src/system/function_system.rs:62`.

#### Scenario: Acceptance

- **GIVEN** a function system made from function move_player and one renamed to custom
- **WHEN** their names are read
- **THEN** the names are move_player and custom

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-044
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-044 fails

### Requirement: HEB-045 Exclusive systems

When an exclusive system runs, the Hearth system runtime shall give it mutable access to the whole world and run no other system during its run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:219`, `crates/bevy_ecs/src/system/system.rs:45`.

#### Scenario: Acceptance

- **GIVEN** an exclusive system that spawns an entity directly and a schedule with two other systems
- **WHEN** the schedule runs
- **THEN** the spawn is visible immediately after the exclusive system and no other system overlaps it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-045
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-045 fails

### Requirement: HEB-046 Run a system once

When a system is run once on a world, the Hearth system runtime shall initialize the system, run it, apply its deferred commands and return its output.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system.rs:331`.

#### Scenario: Acceptance

- **GIVEN** a system that spawns an entity through commands and returns 3
- **WHEN** the system is run once on a world
- **THEN** the result is 3 and the world holds the spawned entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-046
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-046 fails

### Requirement: HEB-047 Run once with invalid parameters

If a system that is run once has a parameter that fails validation, then the Hearth system runtime shall return a run-system error that carries the validation error instead of running the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system.rs:369`.

#### Scenario: Acceptance

- **GIVEN** a system that requires resource R on a world without R
- **WHEN** the system is run once
- **THEN** the call returns a run-system error and the system body does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-047
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-047 fails

### Requirement: HEB-048 System input

When a system that takes an input is run with a value, the Hearth system runtime shall pass that value to the input parameter of the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/input.rs:41`, `crates/bevy_ecs/src/system/input.rs:114`.

#### Scenario: Acceptance

- **GIVEN** a system whose input is an integer and which returns input plus one
- **WHEN** the system is run with input 4
- **THEN** the result is 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-048
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-048 fails

### Requirement: HEB-049 Stored system input

When a system that carries a stored input value is added to a schedule, the Hearth system runtime shall pass the stored value as the input of the system on each run and keep changes the system makes to it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/schedule_system.rs:13`, `crates/bevy_ecs/src/system/schedule_system.rs:104`.

#### Scenario: Acceptance

- **GIVEN** a counting system wrapped with stored input 0 that increments its input
- **WHEN** the schedule runs three times
- **THEN** the stored value is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-049
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-049 fails

### Requirement: HEB-050 Piped systems

When two systems are piped, the Hearth system runtime shall pass the output of the first system as the input of the second system and return the output of the second system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:470`, `crates/bevy_ecs/src/system/combinator.rs:294`.

#### Scenario: Acceptance

- **GIVEN** a system returning 2 piped into a system that doubles its input
- **WHEN** the piped system runs
- **THEN** the result is 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-050
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-050 fails

### Requirement: HEB-051 Piped system validation

If either system of a pipe has a parameter that fails validation, then the Hearth system runtime shall apply that validation result to the whole pipe before the first system runs.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:470`.

#### Scenario: Acceptance

- **GIVEN** a pipe whose second system requires a missing resource
- **WHEN** the pipe runs in a schedule
- **THEN** neither system body runs and the validation outcome is reported for the pipe

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-051
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-051 fails

### Requirement: HEB-052 Combined systems

When two systems are combined into one system, the Hearth system runtime shall give the combined system the union of the accesses of both systems.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:115`, `crates/bevy_ecs/src/system/combinator.rs:93`.

#### Scenario: Acceptance

- **GIVEN** system X reading A and system Y writing B combined into one system
- **WHEN** the access of the combined system is read
- **THEN** it reads A and writes B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-052
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-052 fails

### Requirement: HEB-053 Adapter systems

When a system wrapped by an adapter runs, the Hearth system runtime shall return the adapter mapping of the inner system output.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/adapter_system.rs:103`, `crates/bevy_ecs/src/system/adapter_system.rs:52`.

#### Scenario: Acceptance

- **GIVEN** a system returning true wrapped by a negating adapter
- **WHEN** the adapter system runs
- **THEN** the result is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-053
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-053 fails

### Requirement: HEB-054 Param set access

When a system declares a param set, the Hearth system runtime shall give the system access to one member parameter at a time and accept members whose accesses conflict with each other.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:558`.

#### Scenario: Acceptance

- **GIVEN** a system with a param set of two queries that both write A
- **WHEN** the system is built and runs
- **THEN** the system is accepted and each member query can mutate A in turn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-054
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-054 fails

### Requirement: HEB-055 Conflicting system parameters

If two parameters of one system have conflicting access, then the Hearth system builder shall reject the system with an access conflict error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/mod.rs:396`, `crates/bevy_ecs/src/system/system_param.rs:219`.

#### Scenario: Acceptance

- **GIVEN** a system with Query of mutable A and Query of A without disjoint filters
- **WHEN** the system is initialized
- **THEN** initialization fails with an access conflict error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-055
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-055 fails

### Requirement: HEB-056 Deferred system buffers

When a system with a deferred buffer parameter has run, the Hearth system runtime shall apply that buffer to the world at the next apply-deferred point.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:1215`, `crates/bevy_ecs/src/system/system_param.rs:1083`.

#### Scenario: Acceptance

- **GIVEN** a system with a custom deferred buffer that records one spawn
- **WHEN** the schedule reaches an apply-deferred point
- **THEN** the spawn is applied once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-056
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-056 fails

### Requirement: HEB-057 Non-send resources

The Hearth system runtime shall run every system that accesses a non-send resource on the main thread.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:1282`, `crates/bevy_ecs/src/change_detection/params.rs:677`.

#### Scenario: Acceptance

- **GIVEN** a system that reads a non-send resource
- **WHEN** the schedule runs with the multi-threaded executor kind
- **THEN** the system runs on the main thread

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-057
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-057 fails

### Requirement: HEB-058 Parameter validation skip

If a system parameter fails validation with a skip result, then the Hearth scheduler shall skip the system for that run without passing an error to the error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:2755`, `crates/bevy_ecs/src/system/system_param.rs:2787`.

#### Scenario: Acceptance

- **GIVEN** a system with a parameter whose validation returns skipped
- **WHEN** the schedule runs
- **THEN** the system body does not run and the error handler receives nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-058
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-058 fails

### Requirement: HEB-059 Parameter validation failure

If a system parameter fails validation with an invalid result, then the Hearth scheduler shall pass a parameter validation error that names the system to the error handler instead of running the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:2793`.

#### Scenario: Acceptance

- **GIVEN** a system with a parameter whose validation returns invalid
- **WHEN** the schedule runs with an error handler that records errors
- **THEN** one validation error naming the system is recorded and the system body does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-059
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-059 fails

### Requirement: HEB-060 If parameter

If the inner parameter of an If parameter fails validation, then the Hearth scheduler shall skip the system without reporting an error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:1754`.

#### Scenario: Acceptance

- **GIVEN** a system with If of Res R on a world without R
- **WHEN** the schedule runs
- **THEN** the system body does not run and no error is reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-060
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-060 fails

### Requirement: HEB-061 Optional and fallible parameters

When a system declares an optional or result-typed parameter whose inner parameter fails validation, the Hearth system runtime shall run the system with none or with the validation error in place of the parameter.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/builder.rs:900`, `crates/bevy_ecs/src/system/builder.rs:913`, `crates/bevy_ecs/src/system/system_param.rs:1652`, `crates/bevy_ecs/src/system/system_param.rs:1694`.

#### Scenario: Acceptance

- **GIVEN** a system with an optional Res R on a world without R
- **WHEN** the system runs
- **THEN** the body runs with none for the parameter

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-061
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-061 fails

### Requirement: HEB-062 Dynamic system parameters

When a dynamic system parameter is downcast, the Hearth system runtime shall return the parameter value for the type it was built with and none for any other type.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:2424`, `crates/bevy_ecs/src/system/system_param.rs:2464`.

#### Scenario: Acceptance

- **GIVEN** a dynamic parameter built from Res of R
- **WHEN** it is downcast to Res of R and to Res of S
- **THEN** the first downcast returns R and the second returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-062
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-062 fails

### Requirement: HEB-063 Record system parameters

The Hearth system runtime shall accept a record type whose fields are system parameters as a system parameter with the combined access of its fields.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:219`, `crates/bevy_ecs/src/system/system_param.rs:2205`.

#### Scenario: Acceptance

- **GIVEN** a record parameter with fields Res of R and Query of A
- **WHEN** a system using the record runs
- **THEN** both fields are filled and the system access lists R and A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-063
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-063 fails

### Requirement: HEB-064 System state outside a schedule

When parameters are fetched through a system state, the Hearth system runtime shall return the declared parameters with change detection relative to the previous fetch from that system state.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:233`, `crates/bevy_ecs/src/system/function_system.rs:367`.

#### Scenario: Acceptance

- **GIVEN** a system state for a query with a Changed filter, fetched once, then one component changed
- **WHEN** the system state is fetched again
- **THEN** only the changed entity is yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-064
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-064 fails

### Requirement: HEB-065 Parameter builders

When a system is built from parameter builders, the Hearth system builder shall initialize each parameter state from its builder instead of from the default state.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/builder.rs:134`, `crates/bevy_ecs/src/system/builder.rs:304`.

#### Scenario: Acceptance

- **GIVEN** a builder system whose Local parameter is built with initial value 10
- **WHEN** the system runs once and reads the local
- **THEN** the local reads 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-065
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-065 fails

### Requirement: HEB-066 Filtered resource parameters

If a filtered resource parameter declares access that conflicts with another resource parameter of the same system, then the Hearth system builder shall reject the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/builder.rs:808`, `crates/bevy_ecs/src/system/builder.rs:855`.

#### Scenario: Acceptance

- **GIVEN** a system with filtered resources that read all resources and a ResMut of R
- **WHEN** the system is built
- **THEN** the build is rejected with an access conflict

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-066
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-066 fails

### Requirement: HEB-067 Registered system run

When a registered system is run by its identifier, the Hearth system registry shall run the system with the local state retained from its earlier runs and return its output.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:641`, `crates/bevy_ecs/src/system/system_registry.rs:236`.

#### Scenario: Acceptance

- **GIVEN** a registered system that increments a Local counter and returns it
- **WHEN** the system is run three times by identifier
- **THEN** the results are 1, 2 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-067
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-067 fails

### Requirement: HEB-068 Registered system errors

If a system identifier names no registered system, names a system with another input or output type, or names a system that is already running, then the Hearth system registry shall return the matching registered-system error instead of running a system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:842`.

#### Scenario: Acceptance

- **GIVEN** an identifier of a system that was unregistered
- **WHEN** the identifier is run
- **THEN** a system-not-found error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-068
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-068 fails

### Requirement: HEB-069 Cached systems

When a cached system is run, the Hearth system registry shall register the system on its first run and reuse that registration with its retained state on later runs.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:814`, `crates/bevy_ecs/src/system/system_registry.rs:428`.

#### Scenario: Acceptance

- **GIVEN** a cached system with a Local counter
- **WHEN** the cached system is run twice and then unregistered
- **THEN** the second run reads counter 2 and after unregistering no cached registration remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-069
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-069 fails

### Requirement: HEB-070 Tracked system handle release

When the last strong handle of a tracked registered system is released, the Hearth system registry shall despawn the registered system entity at the next run of the cleanup system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:220`, `crates/bevy_ecs/src/system/system_registry.rs:105`.

#### Scenario: Acceptance

- **GIVEN** a system registered with a tracked handle H and a clone H2
- **WHEN** H and H2 are released and the cleanup system runs
- **THEN** the registered system entity no longer exists, and it still exists after releasing only H

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-070
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-070 fails
