# Hearth ECS entity disabling

## ADDED Requirements

### Requirement: HEA-154 Disabled entities are hidden from queries

While an entity holds a registered disabling component, the Hearth query engine shall exclude the entity from every query created during the presence of the default query filters whose filters and archetypal access do not mention that disabling component, even for a query that reads that component optionally.

Source: Bevy v0.20.1 `bevy_ecs/src/entity_disabling.rs:228` (behaviour), `bevy_ecs/src/query/state.rs:280` (filters applied at query creation only when the default query filters resource exists); type or entry point `bevy_ecs/src/entity_disabling.rs:226`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities E1 with A and E2 with A and the disabled marker in a new world
- **WHEN** a query for A and a query for an optional read of the disabled marker filtered to A iterate, and a new query for A is created and iterates after the default query filters resource is removed
- **THEN** the first two queries yield only E1 and the last yields both entities

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields disabled entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-154 fails

Bevy tests used as scenario evidence: `filters_modify_access`, `multiple_disabling_components`, `new_world_has_disabling`.

### Requirement: HEA-155 Queries that mention the disabling component

When a query mentions a disabling component in a filter or through archetypal access, the Hearth query engine shall not exclude entities for that component while still excluding entities that hold another disabling component the query does not mention.

Source: Bevy v0.20.1 `bevy_ecs/src/entity_disabling.rs:228` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:339`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with a registered custom disabling component D and 1 entity with A, 2 with A and the disabled marker, 4 with A and D, and 8 with A, the disabled marker and D
- **WHEN** queries for A with the disabled marker, for A with D, for A with both, and for whether each entity has the disabled marker and D among entities with A iterate
- **THEN** they yield 2, 4, 8 and 15 entities

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the entities with D from the query for A with D
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-155 fails

Bevy tests used as scenario evidence: `multiple_disabling_components`.
