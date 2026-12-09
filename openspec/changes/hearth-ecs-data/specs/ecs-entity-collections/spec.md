# Hearth ECS entity collections

## ADDED Requirements

### Requirement: HEA-019 Entity hash map and set

The Hearth entity hash map and entity hash set shall hold at most one entry per entity and hash their keys with the entity hasher.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/hash_map.rs:34` (behaviour); type or entry point `bevy_ecs/src/entity/hash_map.rs:26`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty entity hash map and an entity hash set
- **WHEN** the same entity is inserted twice into each
- **THEN** each holds one entry for the entity, and the map holds the second value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores duplicate keys
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-019 fails

### Requirement: HEA-020 Entity index map and set keep insertion order

The Hearth entity index map and entity index set shall keep entries in insertion order and return them by position and by range.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/index_map.rs:46` (behaviour); type or entry point `bevy_ecs/src/entity/index_map.rs:38`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities A, B and C inserted in that order
- **WHEN** entries are read by position 1 and by range 0 to 2
- **THEN** position 1 holds B and the range holds A then B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders entries by hash
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-020 fails

### Requirement: HEA-021 Unique entity sequences stay unique

The Hearth unique entity sequences shall hold no entity more than once after every operation that they offer.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/unique_vec.rs:54` (behaviour); type or entry point `bevy_ecs/src/entity/unique_vec.rs:43`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a unique entity vector of A, B and C
- **WHEN** it is sorted, split, rotated, truncated and extended with D
- **THEN** every resulting sequence holds each entity at most once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets push add an entity that is already present
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-021 fails

### Requirement: HEA-022 Entity set iterators yield unique entities

The Hearth entity set iterator shall yield each entity at most once.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/entity_set.rs:371` (behaviour); type or entry point `bevy_ecs/src/entity/entity_set.rs:171`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity set built from a list with a repeated entity
- **WHEN** the set is iterated
- **THEN** each entity appears once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that iterates the source list without deduplication
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-022 fails

Bevy tests used as scenario evidence: `preserving_uniqueness`, `nesting_queries`.

### Requirement: HEA-023 Entity-equivalent values compare as entities

The Hearth entity-equivalent types shall compare equal to and hash the same as the entity they contain.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/entity_set.rs:878` (behaviour); type or entry point `bevy_ecs/src/entity/entity_set.rs:69`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a wrapper value that contains entity E
- **WHEN** the wrapper is used as a key in an entity map that already holds E
- **THEN** the lookup finds the entry of E

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that hashes the wrapper differently from E
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-023 fails

Bevy tests used as scenario evidence: `entity_equivalent_map_test`, `entity_equivalent_set_test`.
