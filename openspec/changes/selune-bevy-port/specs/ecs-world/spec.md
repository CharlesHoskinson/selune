# Hearth ECS world: entities, components and resources

## ADDED Requirements

### Requirement: HRT-001 Spawn creates the bundle

When a bundle is spawned, the Hearth world shall create one live entity that holds every component of the bundle.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/mod.rs:1245`.

#### Scenario: Acceptance

- **GIVEN** an empty world
- **WHEN** a bundle of components A and B is spawned
- **THEN** the returned entity is live and holds A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the last component of a spawned bundle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-001 fails

### Requirement: HRT-002 Despawn invalidates old identifiers

When an entity is despawned, the Hearth world shall report the despawned identifier as not spawned, including after its index is reused.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/entity/mod.rs:74`, `crates/bevy_ecs/src/world/mod.rs:934`.

#### Scenario: Acceptance

- **GIVEN** a live entity E
- **WHEN** E is despawned and a new entity reuses its index
- **THEN** a lookup of E returns a not-spawned error while the new entity is live

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the generation unchanged on despawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-002 fails

### Requirement: HRT-003 Despawn of a dead identifier

If despawn is requested for an identifier that is not spawned, then the Hearth world shall return false and leave every live entity unchanged.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/mod.rs:1576`.

#### Scenario: Acceptance

- **GIVEN** a world with live entities and a despawned identifier D
- **WHEN** despawn is requested for D
- **THEN** the call returns false and the live entities and their components are unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that removes a reused-index entity when a stale identifier is despawned
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-003 fails

### Requirement: HRT-004 Resource insert overwrites

When a resource is inserted for a type that already holds a resource, the Hearth world shall replace the stored value with the inserted value.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/mod.rs:2051`, `crates/bevy_ecs/src/world/mod.rs:2058`.

#### Scenario: Acceptance

- **GIVEN** a world holding resource R with value 1
- **WHEN** R with value 2 is inserted
- **THEN** a read of R returns 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the first inserted value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-004 fails

### Requirement: HRT-005 Resource removal returns the value

When a resource type is removed, the Hearth world shall return the stored value and report the type as absent.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/world/mod.rs:2136`, `crates/bevy_ecs/src/world/mod.rs:2345`.

#### Scenario: Acceptance

- **GIVEN** a world holding resource R
- **WHEN** R is removed
- **THEN** the removal returns the stored value and a later get of R returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the value but leaves the resource stored
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-005 fails

### Requirement: HRT-006 Required components are inserted

When a component that requires another component is inserted on an entity that lacks the required component, the Hearth world shall insert the required component with its declared constructor value.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/component/mod.rs:103`, `crates/bevy_ecs/src/component/mod.rs:111`.

#### Scenario: Acceptance

- **GIVEN** component A that requires component B with a default constructor
- **WHEN** A is inserted on an entity without B
- **THEN** the entity holds B with the constructor value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips required components on insert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-006 fails
