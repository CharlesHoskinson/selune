# Hearth ECS observers and lifecycle events

## ADDED Requirements

### Requirement: HRT-020 Trigger runs observers synchronously

When an event is triggered on the world, the Hearth observer runner shall run every observer of that event before the trigger call returns.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/mod.rs:59`, `crates/bevy_ecs/src/observer/mod.rs:63`.

#### Scenario: Acceptance

- **GIVEN** two observers of event E that each append to a log
- **WHEN** E is triggered
- **THEN** the log holds both entries when trigger returns

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defers observers to the next apply-deferred point
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-020 fails

### Requirement: HRT-021 Add runs before Insert

When a component is added to an entity that did not hold it, the Hearth observer runner shall run the Add handlers before the Insert handlers.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/lifecycle.rs:17`, `crates/bevy_ecs/src/lifecycle.rs:22`, `crates/bevy_ecs/src/bundle/insert.rs:459`.

#### Scenario: Acceptance

- **GIVEN** Add and Insert observers for component T that append to a log
- **WHEN** T is inserted on an entity without T
- **THEN** the log reads Add then Insert

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs Insert before Add
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-021 fails

### Requirement: HRT-022 Overwrite runs Insert only

When a component overwrites an existing value of the same component, the Hearth observer runner shall run the Insert handlers without running the Add handlers.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/lifecycle.rs:19`, `crates/bevy_ecs/src/lifecycle.rs:20`, `crates/bevy_ecs/src/lifecycle.rs:33`.

#### Scenario: Acceptance

- **GIVEN** an entity holding T and Add and Insert observers for T
- **WHEN** T is inserted again
- **THEN** only the Insert observer runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs Add on every insert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-022 fails

### Requirement: HRT-023 Despawn handler order

When an entity is despawned, the Hearth observer runner shall run the Despawn handlers, then the Discard handlers, then the Remove handlers for each component.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/lifecycle.rs:30`, `crates/bevy_ecs/src/lifecycle.rs:31`, `crates/bevy_ecs/src/world/entity_access/world_mut.rs:1737`.

#### Scenario: Acceptance

- **GIVEN** Despawn, Discard and Remove observers for component T that append to a log
- **WHEN** an entity holding T is despawned
- **THEN** the log reads Despawn, Discard, Remove

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs Remove before Discard
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-023 fails

### Requirement: HRT-024 Entity event propagation

When an observer of a propagating entity event leaves propagation enabled, the Hearth observer runner shall trigger the event on the next ancestor of the current target.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/event/trigger.rs:228`, `crates/bevy_ecs/src/event/trigger.rs:235`, `crates/bevy_ecs/src/event/trigger.rs:305`.

#### Scenario: Acceptance

- **GIVEN** a child entity with a parent and an auto-propagating event observed on both
- **WHEN** the event is triggered on the child
- **THEN** the observer runs for the child and then for the parent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops after the first target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-024 fails
