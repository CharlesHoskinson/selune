# Hearth systems and system parameters

## ADDED Requirements

### Requirement: HEB-042 Function system run

When a function system runs, the Hearth system runtime shall fetch every declared parameter from the world and call the function with those parameters.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:718`, `crates/bevy_ecs/src/system/function_system.rs:733`.

#### Scenario: Acceptance

- **GIVEN** a function system with parameters Res of R and Query of A
- **WHEN** the system runs on a world holding R and two entities with A
- **THEN** the function receives R and a query that yields both entities

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-042
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-042 fails

### Requirement: HEB-043 System last-run tick

When a function system finishes a run, the Hearth system runtime shall store as its last-run tick the change tick taken at the start of that run, or for an exclusive system a change tick newly incremented after the run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:741`, `crates/bevy_ecs/src/system/function_system.rs:739`, `crates/bevy_ecs/src/system/system_param.rs:1645`.

#### Scenario: Acceptance

- **GIVEN** a system that ran at tick 5
- **WHEN** the system runs again at tick 9
- **THEN** the system reports last_run 9, and during the second run SystemChangeTick reports last_run 5 and this_run 9

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-043
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-043 fails

### Requirement: HEB-044 System names

Where the debug feature is enabled, the Hearth system runtime shall report the name of a function system as the name set by with_name, or otherwise as the full type path of its function.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:653`, `crates/bevy_ecs/src/system/function_system.rs:548`, `crates/bevy_ecs/src/system/function_system.rs:585`.

#### Scenario: Acceptance

- **GIVEN** a function system made from function move_player and a closure system renamed with with_name to custom, with the debug feature enabled
- **WHEN** their names are read
- **THEN** the first name ends with move_player as part of its full type path and the second name is custom

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-044
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-044 fails

### Requirement: HEB-045 Exclusive systems

When an exclusive system runs, the Hearth system runtime shall give it mutable access to the whole world, run no other system concurrently with it, and flush the world after it returns.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:695`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:533`, `crates/bevy_ecs/src/system/system_param.rs:837`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system.rs:362`, `crates/bevy_ecs/src/system/system.rs:363`, `crates/bevy_ecs/src/system/system.rs:111`.

#### Scenario: Acceptance

- **GIVEN** a system that spawns an entity through commands and returns 3
- **WHEN** the system is run once on a world
- **THEN** the result is 3 and the world holds the spawned entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-046
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-046 fails

### Requirement: HEB-047 Run once with invalid parameters

If a parameter of a system that is run once fails validation, then the Hearth system runtime shall return without running the system body a skipped run-system error for a skip result, or a failed run-system error carrying the validation error otherwise.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system.rs:404`, `crates/bevy_ecs/src/system/system.rs:402`, `crates/bevy_ecs/src/system/system.rs:477`.

#### Scenario: Acceptance

- **GIVEN** a system that requires resource R on a world without R
- **WHEN** the system is run once
- **THEN** the call returns a failed run-system error whose message contains Resource does not exist and the system body does not run

#### Scenario: Skipped validation

- **GIVEN** a system with a Single of A parameter on a world with no entity holding A
- **WHEN** the system is run once
- **THEN** the call returns a skipped run-system error and the system body does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-047
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-047 fails

### Requirement: HEB-048 System input

When a system that takes an input is run with a value, the Hearth system runtime shall pass that value to the input parameter of the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/input.rs:121`, `crates/bevy_ecs/src/system/function_system.rs:690`, `crates/bevy_ecs/src/system/function_system.rs:977`.

#### Scenario: Acceptance

- **GIVEN** a system whose input is an integer and which returns input plus one
- **WHEN** the system is run with input 4
- **THEN** the result is 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-048
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-048 fails

### Requirement: HEB-049 Stored system input

When a system that carries a stored input value runs, the Hearth system runtime shall pass the stored value by mutable reference as the system input and keep changes the system makes to it across runs.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/schedule_system.rs:69`, `crates/bevy_ecs/src/system/schedule_system.rs:160`, `crates/bevy_ecs/src/system/schedule_system.rs:179`.

#### Scenario: Acceptance

- **GIVEN** a system wrapped with stored input 42 that increments its input
- **WHEN** the system is initialized and run once
- **THEN** the stored value is 43

#### Scenario: Input built from the world

- **GIVEN** a system wrapped with an input built from the world as 5 that increments its input
- **WHEN** the system is initialized and run once
- **THEN** the stored value is absent before initialization and 6 after the run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-049
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-049 fails

### Requirement: HEB-050 Piped systems

When two systems are piped, the Hearth system runtime shall pass the output of the first system as the input of the second system and return the output of the second system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:513`, `crates/bevy_ecs/src/system/combinator.rs:514`.

#### Scenario: Acceptance

- **GIVEN** a system returning 2 piped into a system that doubles its input
- **WHEN** the piped system runs
- **THEN** the result is 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-050
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-050 fails

### Requirement: HEB-051 Piped system validation

If a system of a pipe fails parameter validation as it runs, then the Hearth system runtime shall end the pipe run with that skipped or failed result, so a failure of the first system leaves the second system unrun.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:513`, `crates/bevy_ecs/src/schedule/executor/mod.rs:713`, `crates/bevy_ecs/src/schedule/executor/mod.rs:728`.

#### Scenario: Acceptance

- **GIVEN** a pipe whose first system counts its runs and whose second system requires a missing resource R
- **WHEN** the pipe is run once
- **THEN** the first system body ran once, the second body did not run, and the result is a failed run-system error

#### Scenario: Skip in the first system

- **GIVEN** a pipe whose first system has a Single of A parameter on a world with no entity holding A
- **WHEN** the pipe is run once
- **THEN** neither system body runs and the result is a skipped run-system error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-051
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-051 fails

### Requirement: HEB-052 Combined systems

When two systems are combined into one system, the Hearth system runtime shall give the combined system the union of the accesses of both systems plus read access to the fallback error handler resource.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:236`, `crates/bevy_ecs/src/system/combinator.rs:243`.

#### Scenario: Acceptance

- **GIVEN** system X reading A and system Y writing B combined into one system
- **WHEN** the access of the combined system is read
- **THEN** it reads A, writes B and reads the fallback error handler resource

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-052
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-052 fails

### Requirement: HEB-053 Adapter systems

When a system wrapped by a mapping function adapter runs, the Hearth system runtime shall return the function applied to the inner system output, or pass a skipped or failed inner result through without calling the function.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/adapter_system.rs:144`, `crates/bevy_ecs/src/system/adapter_system.rs:207`, `crates/bevy_ecs/src/schedule/executor/mod.rs:684`.

#### Scenario: Acceptance

- **GIVEN** a system returning true wrapped by a negating adapter
- **WHEN** the adapter system runs
- **THEN** the result is false

#### Scenario: Inner system skipped

- **GIVEN** a system with a Single of A parameter on a world with no entity holding A, wrapped by a mapping adapter
- **WHEN** the adapter system is run once
- **THEN** the result is a skipped run-system error and the adapter function is not called

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-053
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-053 fails

### Requirement: HEB-054 Param set access

When a system declares a param set, the Hearth system runtime shall accept members whose accesses conflict with each other but not with other parameters, validate every member before the run, and give the system access to one member at a time.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:603`, `crates/bevy_ecs/src/system/system_param.rs:637`, `crates/bevy_ecs/src/system/system_param.rs:663`.

#### Scenario: Acceptance

- **GIVEN** a system with a param set of two queries that both write A
- **WHEN** the system is built and runs
- **THEN** the system is accepted and each member query can mutate A in turn

#### Scenario: Conflict outside the set

- **GIVEN** a system with a Query of mutable A and a param set holding a Query of mutable A
- **WHEN** the system is initialized
- **THEN** initialization fails with an access conflict error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-054
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-054 fails

### Requirement: HEB-055 Conflicting system parameters

If two parameters of one system have conflicting access, then the Hearth system builder shall abort system initialization with an access conflict error, B0001 for queries and B0002 for resources.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/state.rs:216`, `crates/bevy_ecs/src/system/system_param.rs:701`, `crates/bevy_ecs/src/system/mod.rs:862`.

#### Scenario: Acceptance

- **GIVEN** a system with two Query of mutable A parameters without disjoint filters
- **WHEN** the system is initialized
- **THEN** initialization fails with a B0001 access conflict error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-055
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-055 fails

### Requirement: HEB-056 Deferred system buffers

When a system with a deferred buffer parameter has run, the Hearth system runtime shall apply that buffer to the world at the next apply-deferred point or at the final apply step that ends the schedule run by default.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:1263`, `crates/bevy_ecs/src/system/function_system.rs:759`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:165`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:294`.

#### Scenario: Acceptance

- **GIVEN** a system with a custom deferred buffer that records one spawn
- **WHEN** the schedule reaches an apply-deferred point
- **THEN** the spawn is applied once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-056
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-056 fails

### Requirement: HEB-057 Non-send resources

The Hearth system runtime shall run systems that access non-send resources one at a time on the schedule thread, or for the multi-threaded executor with a main-thread executor resource on that executor's thread.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:671`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:537`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:267`, `crates/bevy_ecs/src/system/system_param.rs:1334`.

#### Scenario: Acceptance

- **GIVEN** two systems that read the same non-send resource and a world without a main-thread executor resource
- **WHEN** the schedule runs with the multi-threaded executor
- **THEN** both systems run on the thread that runs the schedule and their runs do not overlap

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-057
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-057 fails

### Requirement: HEB-058 Parameter validation skip

If a system parameter fails validation with a skip result, then the Hearth scheduler shall skip the system for that run without passing an error to the error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:138`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:877`, `crates/bevy_ecs/src/system/system.rs:402`.

#### Scenario: Acceptance

- **GIVEN** a system with a Single of A parameter on a world with no entity holding A
- **WHEN** the schedule runs
- **THEN** the system body does not run and the error handler receives nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-058
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-058 fails

### Requirement: HEB-059 Parameter validation failure

If a system parameter fails validation with an invalid result, then the Hearth scheduler shall pass the validation error to the error handler with an error context that names the system instead of running the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:141`, `crates/bevy_ecs/src/system/system.rs:404`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:867`.

#### Scenario: Acceptance

- **GIVEN** a system with a parameter whose validation returns invalid
- **WHEN** the schedule runs with an error handler that records errors
- **THEN** one validation error is recorded with a system error context naming the system and the system body does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-059
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-059 fails

### Requirement: HEB-060 If parameter

If the inner parameter of an If parameter fails validation, then the Hearth scheduler shall skip the system without reporting an error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:1818`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:1678`, `crates/bevy_ecs/src/system/system_param.rs:1720`.

#### Scenario: Acceptance

- **GIVEN** a system with an optional Res R on a world without R
- **WHEN** the system runs
- **THEN** the body runs with none for the parameter

#### Scenario: Result-typed parameter

- **GIVEN** a system with a result-typed Res R parameter on a world without R
- **WHEN** the system runs
- **THEN** the body runs with a validation error for the parameter

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-061
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-061 fails

### Requirement: HEB-062 Dynamic system parameters

When a dynamic system parameter is downcast, the Hearth system runtime shall return none for any type other than the one it was built with or for an inner parameter that fails validation, and the parameter value otherwise.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:2532`, `crates/bevy_ecs/src/system/system_param.rs:2538`, `crates/bevy_ecs/src/system/builder.rs:1249`.

#### Scenario: Acceptance

- **GIVEN** a dynamic parameter built from Res of R
- **WHEN** it is downcast to Res of R and to Res of S
- **THEN** the first downcast returns R and the second returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-062
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-062 fails

### Requirement: HEB-063 Record system parameters

The Hearth system runtime shall accept a record type whose fields are system parameters as a system parameter with the combined access of its fields, and report a field that fails validation as a validation error of the record that names the field and keeps its skip flag.

Source: Bevy v0.20.1 `crates/bevy_ecs/macros/src/lib.rs:460`, `crates/bevy_ecs/macros/src/lib.rs:482`.

#### Scenario: Acceptance

- **GIVEN** a record parameter with fields Res of R and Query of A
- **WHEN** a system using the record runs
- **THEN** both fields are filled and the system access lists R and A

#### Scenario: Field validation failure

- **GIVEN** a record parameter with a field Res of R on a world without R
- **WHEN** a system using the record is run once
- **THEN** the result is a failed run-system error whose validation error names the record and the field

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-063
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-063 fails

### Requirement: HEB-064 System state outside a schedule

When parameters are fetched through a system state, the Hearth system runtime shall return the declared parameters with change detection relative to the previous fetch from that system state.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:458`, `crates/bevy_ecs/src/system/function_system.rs:439`, `crates/bevy_ecs/src/system/mod.rs:1347`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/builder.rs:438`, `crates/bevy_ecs/src/system/builder.rs:800`, `crates/bevy_ecs/src/system/builder.rs:984`.

#### Scenario: Acceptance

- **GIVEN** a builder system whose Local parameter is built with initial value 10
- **WHEN** the system runs once and reads the local
- **THEN** the local reads 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-065
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-065 fails

### Requirement: HEB-066 Filtered resource parameters

If a filtered resource parameter declares access that conflicts with another resource parameter of the same system, then the Hearth system builder shall abort system initialization with a B0002 access conflict error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_param.rs:2688`, `crates/bevy_ecs/src/system/system_param.rs:2733`, `crates/bevy_ecs/src/system/builder.rs:1349`.

#### Scenario: Acceptance

- **GIVEN** a system with filtered resources that read all resources and a ResMut of R
- **WHEN** the system is built
- **THEN** the build is rejected with an access conflict

#### Scenario: Shared reads accepted

- **GIVEN** a system with filtered resources that read R and a Res of R
- **WHEN** the system is built
- **THEN** the build succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-066
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-066 fails

### Requirement: HEB-067 Registered system run

When a registered system is run by its identifier, the Hearth system registry shall initialize it on its first run, run it with the local state retained from earlier runs, apply its deferred commands, and return its output.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:725`, `crates/bevy_ecs/src/system/system_registry.rs:711`, `crates/bevy_ecs/src/system/system_registry.rs:737`.

#### Scenario: Acceptance

- **GIVEN** a registered system that increments a Local counter and returns it
- **WHEN** the system is run three times by identifier
- **THEN** the results are 1, 2 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-067
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-067 fails

### Requirement: HEB-068 Registered system errors

If a system identifier names no registered system, a system of another input or output type, an entity missing its registered-system component, or a system that is running or lost to a panic, then the Hearth system registry shall return the matching error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:686`, `crates/bevy_ecs/src/system/system_registry.rs:696`, `crates/bevy_ecs/src/system/system_registry.rs:701`, `crates/bevy_ecs/src/system/system_registry.rs:707`.

#### Scenario: Acceptance

- **GIVEN** an identifier of a system that was unregistered
- **WHEN** the identifier is run
- **THEN** a system-not-found error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-068
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-068 fails

### Requirement: HEB-069 Cached systems

When a cached system is run, the Hearth system registry shall register the system on its first run keyed by its type, reuse that registration with its retained state on later runs, and restore a registration whose entity or registered-system component was removed.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:775`, `crates/bevy_ecs/src/system/system_registry.rs:782`, `crates/bevy_ecs/src/system/system_registry.rs:787`, `crates/bevy_ecs/src/system/system_registry.rs:806`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/system_registry.rs:228`, `crates/bevy_ecs/src/system/system_registry.rs:113`, `crates/bevy_ecs/src/system/system_registry.rs:1391`.

#### Scenario: Acceptance

- **GIVEN** a system registered with a tracked handle H and a clone H2
- **WHEN** H and H2 are released and the cleanup system runs
- **THEN** the registered system entity no longer exists, and it still exists after releasing only H

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-070
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-070 fails
