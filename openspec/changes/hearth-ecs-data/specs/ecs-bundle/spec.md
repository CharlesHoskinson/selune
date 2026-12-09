# Hearth ECS bundles

## ADDED Requirements

### Requirement: HEA-061 Bundle registration

The Hearth bundle registry shall assign one bundle id per statically typed bundle and per distinct ordered list of component ids of a runtime bundle, and record its explicit, required and contributed components.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/info.rs:464` (behaviour); type or entry point `bevy_ecs/src/bundle/info.rs:63`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a bundle of A and B where B requires C
- **WHEN** the bundle is registered twice, and runtime bundles of ids A, B and of ids B, A are registered
- **THEN** both typed calls return one id with explicit components A and B, required C, and contributed A, B and C in that order, and the two runtime bundles get two different ids

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that assigns a new id per registration
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-061 fails

### Requirement: HEA-062 Duplicate bundle components

If a bundle lists the same component more than once, then the Hearth bundle registry shall reject the bundle at its registration.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/info.rs:100` (behaviour); type or entry point `bevy_ecs/src/bundle/info.rs:87`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a bundle of A, B and A
- **WHEN** the bundle is spawned
- **THEN** the bundle registration fails with an error naming A and no entity holds the bundle components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the last A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-062 fails

Bevy tests used as scenario evidence: `duplicate_components_panic`.

### Requirement: HEA-063 Keep-mode insert

When a bundle is inserted in keep mode, the Hearth world shall insert only the bundle components that the entity does not hold.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/info.rs:285` and `bevy_ecs/src/bundle/insert.rs:502` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1053`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A(1)
- **WHEN** A(2) and B(2) are inserted in keep mode
- **THEN** the entity holds A(1) and B(2), and the on_insert hook runs for B only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that overwrites A in keep mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-063 fails

Bevy tests used as scenario evidence: `insert_if_new`, `sparse_set_insert_if_new`.

### Requirement: HEA-064 Runtime bundles

When a bundle built at runtime from component ids and values is inserted, the Hearth world shall write every value of the bundle to the entity in replace mode with one archetype move.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1219` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1204`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A(1) and a runtime bundle of ids A, B and C with values A(2), B and C
- **WHEN** the runtime bundle is inserted
- **THEN** the entity holds A(2), B and C and the archetype store recorded one transition

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inserts the components one at a time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-064 fails

Bevy tests used as scenario evidence: `write_component`, `entity_mut_insert_by_id`, `entity_mut_insert_bundle_by_id`.

### Requirement: HEA-065 Bundle effects run after insertion

When a bundle with an effect is spawned or inserted, the Hearth world shall apply the effect once, after all bundle components are written and the world command queue is flushed.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1134` (behaviour); type or entry point `bevy_ecs/src/bundle/mod.rs:294`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a bundle of A whose on_add hook queues the insert of B, and an effect that reads A and B
- **WHEN** the bundle is spawned
- **THEN** the effect runs once and observes A and B on the entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the effect before A is written
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-065 fails
