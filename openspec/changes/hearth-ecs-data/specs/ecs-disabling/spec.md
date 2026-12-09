# Hearth ECS entity disabling

## ADDED Requirements

### Requirement: HEA-154 Disabled entities are hidden from queries

While an entity holds a disabling component, the Hearth query engine shall exclude the entity from every query that does not mention that disabling component.

Source: Bevy v0.20.1 `bevy_ecs/src/entity_disabling.rs:226` (behaviour); type or entry point `bevy_ecs/src/entity_disabling.rs:196`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities E1 with A and E2 with A and the disabled marker
- **WHEN** a query for A iterates
- **THEN** only E1 is yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields disabled entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-154 fails

Bevy tests used as scenario evidence: `filters_modify_access`.

### Requirement: HEA-155 Queries that mention the disabling component

When a query mentions a disabling component, the Hearth query engine shall include the entities that hold that component.

Source: Bevy v0.20.1 `bevy_ecs/src/entity_disabling.rs:214`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered custom disabling component D and entity E with A and D
- **WHEN** a query for A with D iterates
- **THEN** E is yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes E from the query
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-155 fails

Bevy tests used as scenario evidence: `multiple_disabling_components`, `new_world_has_disabling`.
