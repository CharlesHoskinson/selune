# Hearth observers and events

## ADDED Requirements

### Requirement: HEB-116 Entity observer routing

When an entity event is triggered for a target entity, the Hearth observer runner shall run the global observers of the event and the observers that watch that target, repeat both for each entity a propagating event moves on to as its new target, and run no observer that watches only entities the event never targets.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/event/trigger.rs:191`, `crates/bevy_ecs/src/event/trigger.rs:208`, `crates/bevy_ecs/src/event/trigger.rs:317`.

#### Scenario: Acceptance

- **GIVEN** observer O1 watching E1, observer O2 watching E2 and a global observer G
- **WHEN** the event is triggered for E1
- **THEN** O1 and G run and O2 does not

#### Scenario: Propagating event retargets

- **GIVEN** a parent P with observer OP, its child C and a global observer G for an auto-propagating event
- **WHEN** the event is triggered for C
- **THEN** G runs twice, once with target C and once with target P, and OP runs once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-116
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-116 fails

### Requirement: HEB-117 Component-scoped observers

When a lifecycle event is triggered for an entity and components, the Hearth observer runner shall run each observer of any of those components that is global or watches that entity, at most once per trigger for a system observer and once per matching component for a dynamic runner.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/event/trigger.rs:482`, `crates/bevy_ecs/src/observer/runner.rs:51`, `crates/bevy_ecs/src/event/trigger.rs:501`, `crates/bevy_ecs/src/observer/distributed_storage.rs:239`.

#### Scenario: Acceptance

- **GIVEN** observer O registered for components A and B
- **WHEN** an entity holding A and B is despawned
- **THEN** O runs once for the Remove event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-117
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-117 fails

### Requirement: HEB-118 Dynamic triggers

When an event is triggered by event key, the Hearth observer runner shall run the global observers of that key, the observers that watch any given entity target, and the observers of any given component target.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/mod.rs:171`, `crates/bevy_ecs/src/observer/mod.rs:223`, `crates/bevy_ecs/src/observer/mod.rs:284`.

#### Scenario: Acceptance

- **GIVEN** an event key K created from a component identifier, a global observer G for K and an observer O for K watching E
- **WHEN** K is triggered dynamically without a target and then with target E
- **THEN** G runs twice and O runs once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-118
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-118 fails

### Requirement: HEB-119 Observer removal

When an observer entity is despawned, the Hearth observer runner shall stop running that observer and remove it from the observed-by list of each watched entity, removing the observed-by component of an entity whose list becomes empty.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/mod.rs:397`, `crates/bevy_ecs/src/observer/mod.rs:399`, `crates/bevy_ecs/src/observer/distributed_storage.rs:384`.

#### Scenario: Acceptance

- **GIVEN** observer O watching E as the only observer of E
- **WHEN** O is despawned and the event is triggered for E
- **THEN** O does not run and E has no observed-by component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-119
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-119 fails

### Requirement: HEB-120 Despawn of a watched entity

When an entity watched by an entity observer is despawned, the Hearth observer runner shall despawn each such observer whose watched entities have all been despawned.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/distributed_storage.rs:535`, `crates/bevy_ecs/src/observer/distributed_storage.rs:527`.

#### Scenario: Acceptance

- **GIVEN** observer O watching E1 and E2
- **WHEN** E1 is despawned and then E2 is despawned
- **THEN** O still exists after the first despawn and no longer exists after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-120
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-120 fails

### Requirement: HEB-121 Observer run conditions

If a run condition of an observer evaluates to false for a trigger, then the Hearth observer runner shall skip that observer for that trigger.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/runner.rs:66`, `crates/bevy_ecs/src/observer/runner.rs:63`, `crates/bevy_ecs/src/observer/condition.rs:42`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/event/trigger.rs:305`, `crates/bevy_ecs/src/observer/system_param.rs:140`.

#### Scenario: Acceptance

- **GIVEN** a parent P and child C with observers on both for a propagating event
- **WHEN** the observer on C disables propagation and the event is triggered on C
- **THEN** the observer on P does not run

#### Scenario: Current target finishes

- **GIVEN** a child C with two observers for a propagating event, the first of which disables propagation, and a parent P with an observer
- **WHEN** the event is triggered on C
- **THEN** the second observer on C still runs and the observer on P does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-122
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-122 fails

### Requirement: HEB-123 Trigger by reference

When an event is triggered by mutable reference, the Hearth observer runner shall pass the same event value to every observer so that later observers see the changes of earlier observers.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/mod.rs:85`, `crates/bevy_ecs/src/event/trigger.rs:202`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/runner.rs:110`, `crates/bevy_ecs/src/observer/runner.rs:113`, `crates/bevy_ecs/src/observer/distributed_storage.rs:333`.

#### Scenario: Acceptance

- **GIVEN** an observer that returns an error and has a handler that records errors
- **WHEN** the event is triggered
- **THEN** the handler records one error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-124
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-124 fails

### Requirement: HEB-125 Exclusive systems are not observers

If an exclusive system is registered as an observer, then the Hearth observer builder shall reject the queued registration with a panic that names the system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/distributed_storage.rs:471`.

#### Scenario: Acceptance

- **GIVEN** an exclusive system
- **WHEN** it is added as an observer and the world flushes
- **THEN** the registration panics with the exclusive system message and no observer is registered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-125
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-125 fails

### Requirement: HEB-126 Observer parameter validation

If a parameter of an observer system fails validation, then the Hearth observer runner shall skip the observer body and pass a non-skip validation error to the error handler of that observer or else to the fallback error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:719`, `crates/bevy_ecs/src/observer/runner.rs:110`, `crates/bevy_ecs/src/system/system.rs:400`.

#### Scenario: Acceptance

- **GIVEN** an observer that requires a missing resource and has an error handler that records errors
- **WHEN** the event is triggered
- **THEN** the observer body does not run and the handler records one error

#### Scenario: Default fallback handler

- **GIVEN** an observer that requires a missing resource and no error handler, with the default fallback error handler
- **WHEN** the event is triggered
- **THEN** the trigger panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-126
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-126 fails

### Requirement: HEB-127 Observer commands flush

When an observer queues commands during a world trigger, the Hearth observer runner shall append those commands to the world command queue so that the next world flush applies them.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/runner.rs:122`, `crates/bevy_ecs/src/observer/mod.rs:110`, `crates/bevy_ecs/src/observer/mod.rs:1514`.

#### Scenario: Acceptance

- **GIVEN** an observer that inserts resource ResA through commands
- **WHEN** the event is triggered on the world and the world is then flushed
- **THEN** ResA is absent when trigger returns and present after the flush

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-127
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-127 fails

### Requirement: HEB-128 Trigger source location

Where the track_location feature is enabled, when an observer runs, the Hearth observer runner shall give it the source location of the call that triggered the event.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/system_param.rs:109`, `crates/bevy_ecs/src/observer/mod.rs:67`, `crates/bevy_ecs/src/world/deferred_world.rs:779`.

#### Scenario: Acceptance

- **GIVEN** an event triggered from source location L
- **WHEN** the observer reads its caller
- **THEN** the caller is L

#### Scenario: Location tracking disabled

- **GIVEN** a build without the track_location feature
- **WHEN** the observer reads its caller
- **THEN** the caller holds no location

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-128
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-128 fails

### Requirement: HEB-129 Observers follow cloned entities

When an entity watched by observers is cloned with observer cloning enabled, the Hearth world shall make those observers also watch the clone.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/observer/entity_cloning.rs:45`, `crates/bevy_ecs/src/observer/entity_cloning.rs:39`, `crates/bevy_ecs/src/observer/entity_cloning.rs:17`.

#### Scenario: Acceptance

- **GIVEN** observer O watching E and a clone of E made with observer cloning
- **WHEN** the event is triggered for the clone
- **THEN** O runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-129
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-129 fails
