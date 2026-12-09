# Hearth ECS entity collections

## ADDED Requirements

### Requirement: HEA-019 Entity hash map and set

The Hearth entity hash map and entity hash set shall hold at most one entry per entity, replace the stored value on a repeated insertion of a map key, and hash their keys with the entity hasher.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/hash_map.rs:35` (behaviour); type or entry point `bevy_ecs/src/entity/hash_map.rs:26`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty entity hash map and an empty entity hash set
- **WHEN** the same entity is inserted twice into each, first with value 10 and then with value 12 in the map
- **THEN** each holds one entry for the entity, and the map holds the value 12

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores duplicate keys
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-019 fails

Bevy tests used as scenario evidence: `entity_equivalent_map_test`, `entity_equivalent_set_test`.

### Requirement: HEA-020 Entity index map and set keep insertion order

While no entry is removed, the Hearth entity index map and entity index set shall keep each entry at the position of its first insertion and return entries by position and by range, returning no slice for a range outside the entries.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/index_map.rs:97` (behaviour); type or entry point `bevy_ecs/src/entity/index_map.rs:38`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities A, B and C inserted in that order, followed by a second insertion of A with a new value
- **WHEN** entries are read by position 1, by range 0 to 2 and by range 2 to 5
- **THEN** A stays at position 0 with the new value, position 1 holds B, the range 0 to 2 holds A then B, and the range 2 to 5 returns no slice

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders entries by hash
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-020 fails

### Requirement: HEA-021 Unique entity sequences stay unique

The Hearth unique entity sequences shall hold no entity more than once after every checked operation, with collection and extension from arbitrary entities skipping any entity already present.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/unique_vec.rs:956` (behaviour); type or entry point `bevy_ecs/src/entity/unique_vec.rs:43`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a unique entity vector of A, B and C
- **WHEN** it is extended with B and D, then sorted, split, rotated and truncated
- **THEN** the extended vector is A, B, C, D and every resulting sequence holds each entity at most once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets extend add an entity that is already present
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-021 fails

### Requirement: HEA-022 Entity set iterators yield unique entities

The Hearth entity set iterator shall yield each entity at most once, including after filtering, fusing, inspecting, reversing, skipping, the skip-while adaptor, taking, the take-while adaptor, stepping, copying or cloning it.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/entity_set.rs:289` (behaviour); type or entry point `bevy_ecs/src/entity/entity_set.rs:171`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** 1000 distinct spawned entities wrapped as a unique entity iterator
- **WHEN** the iterator is filtered, fused, inspected, reversed, skipped by 0, skipped while false, taken to 1000, taken while true, stepped by 2 and cloned, and passed to a unique mutable query iteration
- **THEN** the query yields 500 entities and each entity appears once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that iterates the source list without deduplication
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-022 fails

Bevy tests used as scenario evidence: `preserving_uniqueness`, `nesting_queries`.

### Requirement: HEA-023 Entity-equivalent values compare as entities

The Hearth entity-equivalent types shall compare equal for exactly the values whose contained entities are equal and hash the same as the entity they contain.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/entity_set.rs:69` (behaviour); type or entry point `bevy_ecs/src/entity/hash_map.rs:23`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity-equivalent hash map keyed by a wrapper type that contains an entity
- **WHEN** wrappers of entity 0 with value 10, entity 1 with value 11 and entity 0 with value 12 are inserted and the wrapper of entity 1 is removed
- **THEN** the map holds 2 entries before the removal, the wrapper of entity 0 maps to 12, and 1 entry remains after the removal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that hashes the wrapper differently from the entity it contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-023 fails

Bevy tests used as scenario evidence: `entity_equivalent_map_test`, `entity_equivalent_set_test`.
