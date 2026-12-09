# Hearth ECS change detection

## ADDED Requirements

### Requirement: HRT-025 Added filter

When a system runs a query with an Added filter on a component, the Hearth change detector shall yield only entities whose component was added after the previous run of that system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/filter.rs:757`, `crates/bevy_ecs/src/change_detection/tick.rs:57`.

#### Scenario: Acceptance

- **GIVEN** a system with an Added T query that ran once
- **WHEN** one entity gains T and the system runs again
- **THEN** only that entity is yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that compares against the world start tick
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-025 fails

### Requirement: HRT-026 Changed filter

When a system runs a query with a Changed filter on a component, the Hearth change detector shall yield only entities whose component was added or mutably dereferenced after the previous run of that system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/query/filter.rs:996`, `crates/bevy_ecs/src/change_detection/tick.rs:57`.

#### Scenario: Acceptance

- **GIVEN** a system with a Changed T query that ran once
- **WHEN** one entity has T mutated and the system runs again
- **THEN** only that entity is yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that never marks a mutated component as changed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-026 fails

### Requirement: HRT-027 Set if not equal

When set_if_neq receives a value equal to the current value, the Hearth change detector shall leave the change tick unchanged and return false.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:221`.

#### Scenario: Acceptance

- **GIVEN** resource Score equal to zero
- **WHEN** set_if_neq with zero runs
- **THEN** the call returns false and a resource_changed condition reads false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that marks the value changed on every call
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-027 fails

### Requirement: HRT-028 Change tick clamping

When the world change tick has advanced CHECK_TICK_THRESHOLD ticks since the last check, the Hearth world shall clamp every change tick older than MAX_CHANGE_AGE.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/mod.rs:3385`, `crates/bevy_ecs/src/world/mod.rs:3395`, `crates/bevy_ecs/src/change_detection/tick.rs:63`.

#### Scenario: Acceptance

- **GIVEN** a component whose tick is older than MAX_CHANGE_AGE
- **WHEN** the world tick advances by CHECK_TICK_THRESHOLD and the check runs
- **THEN** the component tick equals the clamped age

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the clamp so wrapped ticks read as new
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-028 fails
