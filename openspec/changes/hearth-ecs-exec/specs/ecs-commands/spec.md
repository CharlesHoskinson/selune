# Hearth commands and deferred world

## ADDED Requirements

### Requirement: HEB-071 Spawn command identity

When a spawn command is applied, the Hearth command queue shall create an entity whose identifier equals the identifier that the spawn call returned.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:268`, `crates/bevy_ecs/src/system/commands/mod.rs:216`.

#### Scenario: Acceptance

- **GIVEN** a system that spawns a bundle through commands and stores the returned identifier
- **WHEN** the commands are applied
- **THEN** the world holds a live entity with that identifier and the bundle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-071
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-071 fails

### Requirement: HEB-072 Missing entity for a command handle

If an entity command handle is requested for an entity that does not exist, then the Hearth command queue shall return an entity-does-not-exist error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:360`, `crates/bevy_ecs/src/system/commands/mod.rs:414`.

#### Scenario: Acceptance

- **GIVEN** a despawned entity identifier E
- **WHEN** get_entity is called with E
- **THEN** the call returns an entity-does-not-exist error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-072
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-072 fails

### Requirement: HEB-073 Insert and remove commands

When an insert or remove command for an entity is applied, the Hearth command queue shall insert or remove the named components on that entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1411`, `crates/bevy_ecs/src/system/commands/entity_command.rs:146`.

#### Scenario: Acceptance

- **GIVEN** an entity E holding A
- **WHEN** commands insert B and remove A on E and are applied
- **THEN** E holds B and not A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-073
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-073 fails

### Requirement: HEB-074 Insert-if-new command

When an insert-if-new command is applied to an entity that already holds the component, the Hearth command queue shall keep the existing component value.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1459`.

#### Scenario: Acceptance

- **GIVEN** an entity E holding A(1)
- **WHEN** an insert-if-new command with A(2) is applied
- **THEN** E still holds A(1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-074
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-074 fails

### Requirement: HEB-075 Insert-if-not-equal command

When an insert-if-not-equal command carries a value equal to the current value, the Hearth command queue shall leave the component value and its change tick unchanged.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1483`, `crates/bevy_ecs/src/system/commands/mod.rs:808`.

#### Scenario: Acceptance

- **GIVEN** an entity E holding A(1) with change tick T
- **WHEN** an insert-if-not-equal command with A(1) is applied at a later tick
- **THEN** the change tick of A on E is still T

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-075
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-075 fails

### Requirement: HEB-076 Entity command on a missing entity

If an entity command is applied to an entity that does not exist, then the Hearth command queue shall pass an entity-not-found error to the error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:111`.

#### Scenario: Acceptance

- **GIVEN** an entity E that is despawned before its insert command is applied
- **WHEN** the commands are applied with an error handler that records errors
- **THEN** one entity-not-found error is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-076
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-076 fails

### Requirement: HEB-077 Try variants ignore missing entities

If a try-variant entity command is applied to an entity that does not exist, then the Hearth command queue shall drop the command without passing an error to the error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1602`, `crates/bevy_ecs/src/system/commands/mod.rs:1897`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:611`, `crates/bevy_ecs/src/system/commands/mod.rs:620`.

#### Scenario: Acceptance

- **GIVEN** a failing command queued with a handler that records errors and a default handler that panics
- **WHEN** the commands are applied
- **THEN** the explicit handler records one error and the default handler is not called

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-078
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-078 fails

### Requirement: HEB-079 Resource commands

When a resource insert, init or remove command is applied, the Hearth command queue shall insert, initialize or remove the resource in the world.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:801`, `crates/bevy_ecs/src/system/commands/command.rs:174`.

#### Scenario: Acceptance

- **GIVEN** a world without resource R
- **WHEN** commands insert R(1), then remove R, then init R and are applied
- **THEN** R holds its default value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-079
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-079 fails

### Requirement: HEB-080 Remove with required components

When a remove-with-requires command is applied, the Hearth command queue shall remove the component together with every component that it requires.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1835`, `crates/bevy_ecs/src/system/commands/entity_command.rs:234`.

#### Scenario: Acceptance

- **GIVEN** component A that requires B, and an entity holding A and B
- **WHEN** remove-with-requires of A is applied
- **THEN** the entity holds neither A nor B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-080
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-080 fails

### Requirement: HEB-081 Retain and clear commands

When a retain command is applied, the Hearth command queue shall remove every component of the entity that is not in the retained bundle.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:2026`, `crates/bevy_ecs/src/system/commands/entity_command.rs:262`.

#### Scenario: Acceptance

- **GIVEN** an entity holding A, B and C
- **WHEN** retain of (A) is applied
- **THEN** the entity holds only A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-081
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-081 fails

### Requirement: HEB-082 Despawn-all commands

When a despawn-all command with a filter is applied, the Hearth command queue shall despawn every entity that matches the filter and no other entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:483`, `crates/bevy_ecs/src/system/commands/mod.rs:505`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:2345`, `crates/bevy_ecs/src/system/commands/mod.rs:2377`.

#### Scenario: Acceptance

- **GIVEN** entity E1 holding A(1) and entity E2 without A
- **WHEN** entry of A with and_modify add 1 and or_insert A(0) is applied to both
- **THEN** E1 holds A(2) and E2 holds A(0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-083
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-083 fails

### Requirement: HEB-084 Clone and move commands

When a clone command is applied, the Hearth command queue shall copy the components that its allow and deny lists select from the source entity to the target entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:2088`, `crates/bevy_ecs/src/system/commands/entity_command.rs:337`.

#### Scenario: Acceptance

- **GIVEN** a source holding A and B and an opt-out clone that denies B
- **WHEN** the clone command is applied
- **THEN** the clone holds A and not B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-084
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-084 fails

### Requirement: HEB-085 Batch commands

When a batch spawn or batch insert command is applied, the Hearth command queue shall apply the bundle of each batch entry to its entity in batch order.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:457`, `crates/bevy_ecs/src/system/commands/command.rs:133`.

#### Scenario: Acceptance

- **GIVEN** a batch of three bundles
- **WHEN** spawn_batch is applied
- **THEN** three entities exist holding the bundles in order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-085
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-085 fails

### Requirement: HEB-086 World operation commands

When a command that runs a system, runs a schedule, triggers an event or writes a message is applied, the Hearth command queue shall perform the same operation as the direct world call.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/command.rs:274`, `crates/bevy_ecs/src/system/commands/command.rs:285`.

#### Scenario: Acceptance

- **GIVEN** a command queue holding run_schedule S, trigger E and write_message M
- **WHEN** the queue is applied
- **THEN** S ran once, observers of E ran once and M is readable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-086
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-086 fails

### Requirement: HEB-087 Despawn command

When a despawn command is applied, the Hearth command queue shall despawn the entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:1882`, `crates/bevy_ecs/src/system/commands/entity_command.rs:278`.

#### Scenario: Acceptance

- **GIVEN** an entity E
- **WHEN** a despawn command for E is applied
- **THEN** E is not spawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-087
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-087 fails

### Requirement: HEB-088 Log components command

Where component-name logging is enabled, when a log-components command is applied, the Hearth command queue shall log the entity identifier and the name of every component of the entity at info level.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:2031`, `crates/bevy_ecs/src/system/commands/entity_command.rs:364`.

#### Scenario: Acceptance

- **GIVEN** component-name logging enabled, an entity holding A and B and a log capture
- **WHEN** log-components is applied
- **THEN** one info record lists A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-088
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-088 fails

### Requirement: HEB-089 Log component count

Where component-name logging is disabled, when a log-components command is applied, the Hearth command queue shall log the entity identifier and the number of its components at info level.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/entity_command.rs:364`.

#### Scenario: Acceptance

- **GIVEN** component-name logging disabled, an entity holding A and B and a log capture
- **WHEN** log-components is applied
- **THEN** one info record names the entity and the count 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-089
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-089 fails

### Requirement: HEB-090 Command queue order

When command queues are appended and applied, the Hearth command queue shall apply every command exactly once in queue order with appended commands after the existing commands.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/command_queue.rs:42`, `crates/bevy_ecs/src/world/command_queue.rs:193`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/command_queue.rs:214`, `crates/bevy_ecs/src/world/command_queue.rs:209`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/parallel_scope.rs:53`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/deferred_world.rs:28`, `crates/bevy_ecs/src/world/deferred_world.rs:77`.

#### Scenario: Acceptance

- **GIVEN** a deferred world inside an observer
- **WHEN** it mutates component A on an entity and queues a spawn
- **THEN** A changes at once and the spawn appears after the command flush

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-093
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-093 fails
