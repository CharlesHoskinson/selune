# Hearth commands and deferred world

## ADDED Requirements

### Requirement: HEB-071 Spawn command identity

When a spawn command is applied, the Hearth command queue shall create an entity whose identifier equals the identifier that the spawn call returned.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:269`, `crates/bevy_ecs/src/system/commands/mod.rs:274`.

#### Scenario: Acceptance

- **GIVEN** a system that spawns a bundle through commands and stores the returned identifier
- **WHEN** the commands are applied
- **THEN** the world holds a live entity with that identifier and the bundle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-071
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-071 fails

### Requirement: HEB-072 Missing entity for a command handle

If an entity command handle is requested through get_entity for an identifier whose generation is no longer valid, then the Hearth command queue shall return an invalid-entity error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:361`, `crates/bevy_ecs/src/entity/mod.rs:876`, `crates/bevy_ecs/src/system/commands/mod.rs:418`.

#### Scenario: Acceptance

- **GIVEN** an identifier E of an entity that was despawned so its generation is stale
- **WHEN** get_entity is called with E
- **THEN** the call returns an invalid-entity error

#### Scenario: Valid but not spawned

- **GIVEN** an identifier F reserved by the allocator and not yet spawned
- **WHEN** get_entity is called with F, and get_spawned_entity is called with F
- **THEN** get_entity returns a handle and get_spawned_entity returns an entity-not-spawned error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-072
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-072 fails

### Requirement: HEB-073 Insert and remove commands

When an insert or remove command for an entity is applied, the Hearth command queue shall insert or remove the named components on that entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:150`, `crates/bevy_ecs/src/system/commands/entity_command.rs:227`, `crates/bevy_ecs/src/system/commands/mod.rs:1412`.

#### Scenario: Acceptance

- **GIVEN** an entity E holding A
- **WHEN** commands insert B and remove A on E and are applied
- **THEN** E holds B and not A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-073
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-073 fails

### Requirement: HEB-074 Insert-if-new command

When an insert-if-new command is applied, the Hearth command queue shall insert each component of the bundle that the entity lacks and keep the existing value of each component that the entity already holds.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1460`, `crates/bevy_ecs/src/system/commands/entity_command.rs:150`.

#### Scenario: Acceptance

- **GIVEN** an entity E holding A(1) and no B
- **WHEN** an insert-if-new command with A(2) and B(5) is applied
- **THEN** E holds A(1) and B(5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-074
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-074 fails

### Requirement: HEB-075 Insert-if-not-equal command

When an insert-if-not-equal command is applied, the Hearth command queue shall insert the component on an entity that lacks it or holds an unequal value and leave an equal value and its change tick unchanged.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1489`, `crates/bevy_ecs/src/system/commands/mod.rs:1492`.

#### Scenario: Acceptance

- **GIVEN** an entity E holding A(1) with change tick T
- **WHEN** an insert-if-not-equal command with A(1) is applied at a later tick
- **THEN** the change tick of A on E is still T

#### Scenario: Absent component

- **GIVEN** an entity F without A
- **WHEN** an insert-if-not-equal command with A(1) is applied
- **THEN** F holds A(1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-075
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-075 fails

### Requirement: HEB-076 Entity command on a missing entity

If an entity command queued with the default handling is applied to an entity that is not spawned, then the Hearth command queue shall pass the entity fetch error to the fallback error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:103`, `crates/bevy_ecs/src/system/commands/mod.rs:1933`, `crates/bevy_ecs/src/system/commands/command.rs:95`.

#### Scenario: Acceptance

- **GIVEN** an entity E that is despawned before its insert command is applied
- **WHEN** the commands are applied with an error handler that records errors
- **THEN** one entity-not-spawned fetch error is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-076
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-076 fails

### Requirement: HEB-077 Try variants ignore missing entities

If a try-variant entity command is applied and fails, including on an entity that does not exist, then the Hearth command queue shall drop the error without passing it to any error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1603`, `crates/bevy_ecs/src/system/commands/mod.rs:1898`, `crates/bevy_ecs/src/system/commands/command.rs:112`.

#### Scenario: Acceptance

- **GIVEN** an entity E that is despawned before a try_insert command is applied
- **WHEN** the commands are applied with an error handler that records errors
- **THEN** no error is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-077
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-077 fails

### Requirement: HEB-078 Command error handlers

When a command fails after it was queued with an explicit error handler, the Hearth command queue shall pass the error to that handler instead of the default error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/command.rs:76`, `crates/bevy_ecs/src/system/commands/mod.rs:616`, `crates/bevy_ecs/src/system/commands/mod.rs:1980`.

#### Scenario: Acceptance

- **GIVEN** a failing command queued with a handler that records errors and a default handler that panics
- **WHEN** the commands are applied
- **THEN** the explicit handler records one error and the default handler is not called

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-078
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-078 fails

### Requirement: HEB-079 Resource commands

When a resource insert, init or remove command is applied, the Hearth command queue shall insert or overwrite the resource, initialize a missing resource from world without overwriting an existing one, or remove it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/command.rs:177`, `crates/bevy_ecs/src/world/mod.rs:2047`, `crates/bevy_ecs/src/system/commands/command.rs:184`.

#### Scenario: Acceptance

- **GIVEN** a world without resource R
- **WHEN** commands insert R(1), then remove R, then init R and are applied
- **THEN** R holds its default value

#### Scenario: Init does not overwrite

- **GIVEN** a world holding resource R(5)
- **WHEN** an init command for R is applied
- **THEN** R still holds 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-079
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-079 fails

### Requirement: HEB-080 Remove with required components

When a remove-with-requires command is applied, the Hearth command queue shall remove the component together with every component that it requires.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:237`, `crates/bevy_ecs/src/world/entity_access/world_mut.rs:1387`.

#### Scenario: Acceptance

- **GIVEN** component A that requires B, and an entity holding A and B
- **WHEN** remove-with-requires of A is applied
- **THEN** the entity holds neither A nor B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-080
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-080 fails

### Requirement: HEB-081 Retain and clear commands

When a retain or clear command is applied, the Hearth command queue shall remove every component of the entity that is neither in the retained bundle nor required by a component of that bundle, with clear retaining no component and keeping the entity alive.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/entity_access/world_mut.rs:1447`, `crates/bevy_ecs/src/system/commands/entity_command.rs:265`, `crates/bevy_ecs/src/system/commands/entity_command.rs:255`.

#### Scenario: Acceptance

- **GIVEN** an entity holding A, B and C, where A requires no component
- **WHEN** retain of (A) is applied
- **THEN** the entity holds only A

#### Scenario: Retain keeps required components

- **GIVEN** component A that requires B, and an entity holding A, B and C
- **WHEN** retain of (A) is applied
- **THEN** the entity holds A and B and not C

#### Scenario: Clear

- **GIVEN** an entity E holding A and B
- **WHEN** a clear command for E is applied
- **THEN** E is still spawned and holds no component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-081
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-081 fails

### Requirement: HEB-082 Despawn-all commands

When a despawn-all command with a filter is applied, the Hearth command queue shall despawn every entity that matches the filter, together with the related entities that despawning it cascades to, and leave every other entity spawned.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/command.rs:326`, `crates/bevy_ecs/src/world/mod.rs:1708`, `crates/bevy_ecs/src/world/mod.rs:1722`, `crates/bevy_ecs/src/world/mod.rs:1740`.

#### Scenario: Acceptance

- **GIVEN** entities with A, with B and with both
- **WHEN** despawn-all with filter With A is applied
- **THEN** only the entity holding only B remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-082
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-082 fails

### Requirement: HEB-083 Entry commands

When an entry command is applied, the Hearth command queue shall run the modify function on an existing component and insert the fallback value on an entity that lacks the component.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:2355`, `crates/bevy_ecs/src/system/commands/mod.rs:2378`.

#### Scenario: Acceptance

- **GIVEN** entity E1 holding A(1) and entity E2 without A
- **WHEN** entry of A with and_modify add 1 and or_insert A(0) is applied to both
- **THEN** E1 holds A(2) and E2 holds A(0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-083
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-083 fails

### Requirement: HEB-084 Clone and move commands

When a clone or move command is applied, the Hearth command queue shall copy the components that its configuration selects from the source entity to the target entity, removing them from the source for a move command and panicking on a target entity that does not exist.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:314`, `crates/bevy_ecs/src/world/entity_access/world_mut.rs:2111`, `crates/bevy_ecs/src/world/entity_access/world_mut.rs:2310`.

#### Scenario: Acceptance

- **GIVEN** a source holding A and B and an opt-out clone that denies B
- **WHEN** the clone command is applied
- **THEN** the clone holds A and not B

#### Scenario: Move

- **GIVEN** a source S holding A and B and a target T
- **WHEN** move_components of A from S to T is applied
- **THEN** T holds A, S holds B and not A

#### Scenario: Missing target panics

- **GIVEN** a source S holding A and a target T that was despawned
- **WHEN** move_components of A from S to T is applied
- **THEN** the command panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-084
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-084 fails

### Requirement: HEB-085 Batch commands

When a batch spawn or batch insert command is applied, the Hearth command queue shall apply the bundle of each batch entry in batch order and report every batch-insert entity that is not spawned in one error to the fallback error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/command.rs:140`, `crates/bevy_ecs/src/world/mod.rs:2785`, `crates/bevy_ecs/src/system/commands/command.rs:158`.

#### Scenario: Acceptance

- **GIVEN** a batch of three bundles
- **WHEN** spawn_batch is applied
- **THEN** three entities exist holding the bundles in order

#### Scenario: Insert batch with a missing entity

- **GIVEN** spawned entities E1 and E3 and a despawned entity E2
- **WHEN** insert_batch of (E1,A(1)), (E2,A(2)), (E3,A(3)) is applied
- **THEN** E1 holds A(1), E3 holds A(3) and one error naming E2 reaches the fallback error handler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-085
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-085 fails

### Requirement: HEB-086 World operation commands

When a command that runs a system, runs a schedule, triggers an event or writes a message is applied, the Hearth command queue shall perform the same operation as the direct world call, except that run-schedule warns on a missing schedule instead of panicking.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/command.rs:276`, `crates/bevy_ecs/src/system/commands/mod.rs:1242`, `crates/bevy_ecs/src/system/commands/command.rs:288`, `crates/bevy_ecs/src/system/commands/command.rs:317`.

#### Scenario: Acceptance

- **GIVEN** a command queue holding run_schedule S, trigger E and write_message M
- **WHEN** the queue is applied
- **THEN** S ran once, observers of E ran once and M is readable

#### Scenario: Missing schedule warns

- **GIVEN** a command queue holding run_schedule for a label with no schedule and a fallback error handler that panics
- **WHEN** the queue is applied
- **THEN** a warning is logged and no panic occurs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-086
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-086 fails

### Requirement: HEB-087 Despawn command

When a despawn command is applied, the Hearth command queue shall despawn the entity and route a not-spawned error to the warn handler instead of the fallback error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:281`, `crates/bevy_ecs/src/system/commands/mod.rs:1883`, `crates/bevy_ecs/src/error/handler.rs:171`.

#### Scenario: Acceptance

- **GIVEN** an entity E
- **WHEN** a despawn command for E is applied
- **THEN** E is not spawned

#### Scenario: Missing entity warns

- **GIVEN** an entity E already despawned and a fallback error handler that panics
- **WHEN** a despawn command for E is applied
- **THEN** a warning is logged and no panic occurs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-087
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-087 fails

### Requirement: HEB-088 Log components command

Where the debug feature is enabled, when a log-components command is applied, the Hearth command queue shall log at info level the entity identifier, any Name it holds, and the sorted names of all its components.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:411`, `crates/bevy_ecs/src/system/commands/entity_command.rs:374`.

#### Scenario: Acceptance

- **GIVEN** the debug feature enabled, an entity holding B and A and a log capture
- **WHEN** log-components is applied
- **THEN** one info record names the entity and lists A then B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-088
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-088 fails

### Requirement: HEB-089 Log component count

Where the debug feature is disabled, when a log-components command is applied, the Hearth command queue shall log at info level the entity identifier, any Name it holds, and the number of its components.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:392`, `crates/bevy_ecs/src/system/commands/entity_command.rs:378`.

#### Scenario: Acceptance

- **GIVEN** the debug feature disabled, an entity holding A and B and a log capture
- **WHEN** log-components is applied
- **THEN** one info record names the entity and the count 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-089
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-089 fails

### Requirement: HEB-090 Command queue order

When command queues are appended and applied, the Hearth command queue shall apply every command exactly once in queue order with appended commands after the existing commands.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/command_queue.rs:194`, `crates/bevy_ecs/src/world/command_queue.rs:333`, `crates/bevy_ecs/src/world/command_queue.rs:183`.

#### Scenario: Acceptance

- **GIVEN** queue Q1 holding c1, c2 and queue Q2 holding c3
- **WHEN** Q2 is appended to Q1 and Q1 is applied
- **THEN** the commands run as c1, c2, c3 and both queues are empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-090
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-090 fails

### Requirement: HEB-091 Unapplied command queue warning

If a command queue that holds unapplied commands is discarded without a silenced warning, then the Hearth command queue shall log a warning that it discarded unapplied commands.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/command_queue.rs:216`, `crates/bevy_ecs/src/world/command_queue.rs:210`.

#### Scenario: Acceptance

- **GIVEN** a command queue with one unapplied command and a log capture
- **WHEN** the queue is discarded, and a second such queue is discarded after silence_drop_warning
- **THEN** one warning is logged for the first queue and none for the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-091
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-091 fails

### Requirement: HEB-092 Parallel commands

When commands are queued through parallel commands during parallel iteration, the Hearth command queue shall apply every queued command at the next apply-deferred point.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/parallel_scope.rs:65`, `crates/bevy_ecs/src/system/commands/parallel_scope.rs:74`, `crates/bevy_ecs/src/system/commands/parallel_scope.rs:84`.

#### Scenario: Acceptance

- **GIVEN** a par_iter over 100 entities that queues one despawn per entity through parallel commands
- **WHEN** the next apply-deferred point is reached
- **THEN** all 100 entities are despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-092
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-092 fails

### Requirement: HEB-093 Deferred world

The Hearth deferred world shall give mutable access to existing components and resources and queue each structural change as a command.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/deferred_world.rs:89`, `crates/bevy_ecs/src/world/deferred_world.rs:79`, `crates/bevy_ecs/src/world/deferred_world.rs:469`.

#### Scenario: Acceptance

- **GIVEN** a deferred world inside an observer
- **WHEN** it mutates component A on an entity and queues a spawn
- **THEN** A changes at once and the spawn appears after the command flush

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-093
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-093 fails

### Requirement: HEB-276 Recoverable command panic errors

If a command raises a panic error while the command queue is applied to a world, then the Hearth command queue shall pass it to the fallback error handler with a Command context naming the command and a message containing "Command panicked", and continue with the remaining commands after the handler returns, including the commands that the failing command queued before it raised.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/command_queue.rs:139`, `crates/bevy_ecs/src/world/command_queue.rs:349`, `crates/bevy_ecs/src/world/command_queue.rs:530`, `crates/bevy_ecs/src/world/command_queue.rs:593`.

Ruling: council Q1/EXC-HEB-003 (accept, limited): a raised panic error is routed like Bevy's caught panic; catching a fatal MoonBit panic stays the exception.

#### Scenario: Acceptance

- **GIVEN** a fallback error handler that records the last error, and a queue holding a command that raises a panic error followed by a spawn command
- **WHEN** the queue is applied, then two more spawn commands are queued and applied
- **THEN** 3 entities exist, the recorded message contains "Command panicked" and the context names the failing command

#### Scenario: Nested commands

- **GIVEN** world commands 1, a command that queues 2, a panic-error command and 3 and flushes, then 4, with the recording handler
- **WHEN** the commands are flushed and then command 5 is queued and flushed
- **THEN** the order resource holds 1, 2, 3, 4, 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-276
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-276 fails
