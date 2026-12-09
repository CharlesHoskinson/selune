# Hearth ECS deferred commands

## ADDED Requirements

### Requirement: HRT-015 Commands apply in queue order

When a system queues commands, the Hearth command queue shall apply them in queue order at the next apply-deferred point.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/commands/mod.rs:41`, `crates/bevy_ecs/src/system/commands/mod.rs:57`, `crates/bevy_ecs/src/world/command_queue.rs:181`.

#### Scenario: Acceptance

- **GIVEN** a system that queues insert X then insert Y on a resource log
- **WHEN** the apply-deferred point runs
- **THEN** the log reads X then Y and was unchanged before that point

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies commands in reverse order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-015 fails

### Requirement: HRT-016 Automatic apply-deferred insertion

While automatic apply-deferred insertion is enabled, when a system with deferred commands is ordered before another system, the Hearth schedule builder shall insert an apply-deferred point between the two systems.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:17`, `crates/bevy_ecs/src/schedule/schedule.rs:1904`.

#### Scenario: Acceptance

- **GIVEN** system A that spawns an entity and system B ordered after A that counts entities
- **WHEN** the schedule runs once
- **THEN** B counts the spawned entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the inserted apply-deferred point
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-016 fails
