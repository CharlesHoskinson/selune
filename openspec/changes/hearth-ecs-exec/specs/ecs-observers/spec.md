# Hearth observers and events

## ADDED Requirements

### Requirement: HEB-116 Entity observer routing

When an entity event is triggered for a target entity, the Hearth observer runner shall run the global observers of the event and the observers that watch that target, and no observer that watches only other entities.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/event/trigger.rs:136`, `crates/bevy_ecs/src/observer/distributed_storage.rs:295`.

#### Scenario: Acceptance

- **GIVEN** observer O1 watching E1, observer O2 watching E2 and a global observer G
- **WHEN** the event is triggered for E1
- **THEN** O1 and G run and O2 does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-116
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-116 fails

### Requirement: HEB-117 Component-scoped observers

When a lifecycle event is triggered for a list of components, the Hearth observer runner shall run each observer registered for at least one of those components exactly once.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/event/trigger.rs:343`, `crates/bevy_ecs/src/observer/distributed_storage.rs:308`.

#### Scenario: Acceptance

- **GIVEN** observer O registered for components A and B
- **WHEN** an entity holding A and B is despawned
- **THEN** O runs once for the Remove event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-117
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-117 fails

### Requirement: HEB-118 Dynamic triggers

When an event is triggered by event key with optional entity and component targets, the Hearth observer runner shall run the observers registered for that key and those targets.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/event/mod.rs:437`, `crates/bevy_ecs/src/observer/mod.rs:149`.

#### Scenario: Acceptance

- **GIVEN** an event key K created from a component identifier and an observer for K watching E
- **WHEN** the event is triggered dynamically for K and E
- **THEN** the observer runs once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-118
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-118 fails

### Requirement: HEB-119 Observer removal

When an observer entity is despawned, the Hearth observer runner shall stop running that observer and remove it from the observed-by list of each watched entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/distributed_storage.rs:500`.

#### Scenario: Acceptance

- **GIVEN** observer O watching E
- **WHEN** O is despawned and the event is triggered for E
- **THEN** O does not run and the observed-by list of E is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-119
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-119 fails

### Requirement: HEB-120 Despawn of a watched entity

When an entity that an entity observer watches is despawned, the Hearth observer runner shall despawn each observer that watched only that entity.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/distributed_storage.rs:500`.

#### Scenario: Acceptance

- **GIVEN** observer O watching only E
- **WHEN** E is despawned
- **THEN** O no longer exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-120
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-120 fails

### Requirement: HEB-121 Observer run conditions

If a run condition of an observer evaluates to false for a trigger, then the Hearth observer runner shall skip that observer for that trigger.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/condition.rs:54`, `crates/bevy_ecs/src/observer/distributed_storage.rs:342`.

#### Scenario: Acceptance

- **GIVEN** an observer with a run condition that reads resource Enabled set to false
- **WHEN** the event is triggered, Enabled is set to true and the event is triggered again
- **THEN** the observer runs only on the second trigger

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-121
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-121 fails

### Requirement: HEB-122 Propagation halt

When an observer of a propagating entity event disables propagation, the Hearth observer runner shall not trigger that event on any further ancestor of the current target.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/system_param.rs:139`, `crates/bevy_ecs/src/event/trigger.rs:236`.

#### Scenario: Acceptance

- **GIVEN** a parent P and child C with observers on both for a propagating event
- **WHEN** the observer on C disables propagation and the event is triggered on C
- **THEN** the observer on P does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-122
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-122 fails

### Requirement: HEB-123 Trigger by reference

When an event is triggered by mutable reference, the Hearth observer runner shall pass the same event value to every observer so that later observers see the changes of earlier observers.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/mod.rs:84`, `crates/bevy_ecs/src/observer/mod.rs:97`.

#### Scenario: Acceptance

- **GIVEN** two observers of event E with a counter field where each adds one
- **WHEN** E with counter 0 is triggered by reference
- **THEN** the caller sees counter 2 after the call

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-123
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-123 fails

### Requirement: HEB-124 Fallible observers

If an observer system returns an error, then the Hearth observer runner shall pass the error to the error handler of that observer, or to the fallback error handler for an observer without its own handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/runner.rs:22`, `crates/bevy_ecs/src/observer/distributed_storage.rs:333`.

#### Scenario: Acceptance

- **GIVEN** an observer that returns an error and has a handler that records errors
- **WHEN** the event is triggered
- **THEN** the handler records one error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-124
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-124 fails

### Requirement: HEB-125 Exclusive systems are not observers

If an exclusive system is registered as an observer, then the Hearth observer builder shall reject the registration.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/distributed_storage.rs:207`.

#### Scenario: Acceptance

- **GIVEN** an exclusive system
- **WHEN** it is added as an observer
- **THEN** the registration is rejected

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-125
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-125 fails

### Requirement: HEB-126 Observer parameter validation

If a parameter of an observer system fails validation, then the Hearth observer runner shall skip that observer for the trigger and apply the same error reporting as for a scheduled system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/system_param.rs:25`.

#### Scenario: Acceptance

- **GIVEN** an observer that requires a missing resource
- **WHEN** the event is triggered
- **THEN** the observer body does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-126
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-126 fails

### Requirement: HEB-127 Observer commands flush

When an observer queues commands during a world trigger, the Hearth observer runner shall apply those commands before the trigger call returns.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/mod.rs:63`, `crates/bevy_ecs/src/world/deferred_world.rs:77`.

#### Scenario: Acceptance

- **GIVEN** an observer that spawns an entity through commands
- **WHEN** the event is triggered on the world
- **THEN** the spawned entity exists when trigger returns

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-127
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-127 fails

### Requirement: HEB-128 Trigger source location

When an observer runs, the Hearth observer runner shall give it the source location of the call that triggered the event.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/system_param.rs:108`.

#### Scenario: Acceptance

- **GIVEN** an event triggered from source location L
- **WHEN** the observer reads its caller
- **THEN** the caller is L

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-128
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-128 fails

### Requirement: HEB-129 Observers follow cloned entities

When an entity watched by observers is cloned with observer cloning enabled, the Hearth world shall make those observers also watch the clone.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/entity_cloning.rs:16`.

#### Scenario: Acceptance

- **GIVEN** observer O watching E and a clone of E made with observer cloning
- **WHEN** the event is triggered for the clone
- **THEN** O runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-129
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-129 fails
