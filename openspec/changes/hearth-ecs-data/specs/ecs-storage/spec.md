# Hearth ECS storage: archetypes, tables and sparse sets

## ADDED Requirements

### Requirement: HEA-050 One archetype per component set

The Hearth world shall keep all entities that hold the same set of components in one archetype.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:388` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:64`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two entities spawned with A and B in different orders and one with A only
- **WHEN** their archetypes are compared
- **THEN** the first two share one archetype and the third has another

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that creates a new archetype per spawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-050 fails

### Requirement: HEA-051 Archetype transitions are cached

When a bundle is inserted into or removed from an entity, the Hearth archetype graph shall reuse the target archetype recorded for the source archetype and bundle.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:224` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:211`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an archetype with A and an insert of B already performed once
- **WHEN** B is inserted on a second entity in that archetype
- **THEN** no new archetype is created and the entity moves to the recorded target

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes and creates a new archetype on every insert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-051 fails

### Requirement: HEA-052 Archetype generation advances

When a new archetype is created, the Hearth archetype store shall advance its archetype generation.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:823` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:757`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an archetype store at generation G
- **WHEN** an entity with a new component set is spawned
- **THEN** the generation is greater than G and the new archetype is listed after G

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the generation fixed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-052 fails

Bevy tests used as scenario evidence: `new_archetype_created`, `new_archetype_created_triggered_first`.

### Requirement: HEA-053 Archetype hook and observer flags

The Hearth archetype shall report for each lifecycle event kind whether any of its components has a hook or an observer of that kind.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:678`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an archetype holding component A with an on_insert hook and no observers
- **WHEN** the insert hook flag, the add hook flag and the add observer flag are read, then an Add observer for A is registered and the add observer flag is read again
- **THEN** the insert hook flag is set, the add hook flag is clear, and the add observer flag is clear before and set after the observer is registered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports no flags for any archetype
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-053 fails

Bevy tests used as scenario evidence: `adding_observer_updates_location`.

### Requirement: HEA-054 Component index

The Hearth archetype store shall map each component id to the archetypes that hold the component.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:955` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:770`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** archetypes with A, with A and B, and with B
- **WHEN** the component index entry of A is read
- **THEN** it lists exactly the first two archetypes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits archetypes created after the first lookup
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-054 fails

### Requirement: HEA-055 Row removal updates the moved entity

When an entity leaves a table or an archetype, the Hearth world shall move the last row into the vacated row and update the stored location of the moved entity.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/mod.rs:224`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** three entities with A in one table
- **WHEN** the first entity is despawned
- **THEN** the last entity now occupies row 0 and its stored location says so

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the moved entity location unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-055 fails

Bevy tests used as scenario evidence: `removing_sparse_updates_archetype_row`, `removing_dense_updates_table_row`, `inserting_sparse_updates_archetype_row`, `inserting_dense_updates_archetype_row`, `inserting_dense_updates_table_row`, `despawning_entity_updates_archetype_row`, `despawning_entity_updates_table_row`, `spawned_after_swap_remove`.

### Requirement: HEA-056 Tables hold one column per component

The Hearth table store shall keep one table per distinct set of table-stored components with one column per component and an added tick and a changed tick per row.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/table/mod.rs:204` (behaviour); type or entry point `bevy_ecs/src/storage/table/mod.rs:47`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities with table components A and B
- **WHEN** the table of these entities is read
- **THEN** it has columns A and B, one row per entity, and two ticks per row

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shares one table across different component sets
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-056 fails

Bevy tests used as scenario evidence: `only_one_empty_table`, `table`.

### Requirement: HEA-057 Sparse set semantics

The Hearth sparse set shall return for each index the last value inserted at that index until the index is removed.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/sparse_set.rs:100` (behaviour); type or entry point `bevy_ecs/src/storage/sparse_set.rs:58`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty sparse set
- **WHEN** values 1 then 2 are inserted at index 4, index 9 gets 3, and index 4 is removed
- **THEN** index 4 holds 2 before removal and nothing after, and index 9 holds 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the first inserted value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-057 fails

Bevy tests used as scenario evidence: `sparse_set`, `sparse_sets`.

### Requirement: HEA-058 Dropped values drop once

When a stored component value is overwritten, removed without being returned, or cleared, the Hearth storage shall run the drop behaviour of that value exactly once.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/table/column.rs:491`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component whose drop behaviour counts calls, in table and in sparse-set storage
- **WHEN** the value is overwritten, then removed, then the world is cleared
- **THEN** the drop count equals the number of values that left storage

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs drop twice on overwrite
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-058 fails

Bevy tests used as scenario evidence: `insert_overwrite_drop`, `insert_overwrite_drop_sparse`, `make_sure_zst_components_get_dropped`.

### Requirement: HEA-059 Non-send data stays on its thread

If non-send data is accessed or dropped on a thread other than the thread that inserted it, then the Hearth world shall refuse the operation.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2123`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** non-send data inserted on thread T1
- **WHEN** a second thread reads it
- **THEN** the read is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that allows the read from the second thread
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-059 fails

Bevy tests used as scenario evidence: `non_send_panic`, `non_send_drop_from_different_thread`, `non_send_drop_from_same_thread`.

### Requirement: HEA-060 Non-send storage

The Hearth world shall keep non-send data apart from resources and give insert, read, write, remove and presence checks for it by type and by component id.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/non_send.rs:94` (behaviour); type or entry point `bevy_ecs/src/storage/non_send.rs:252`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with non-send value N of type T and resource R of type T
- **WHEN** both are read
- **THEN** N and R are distinct values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores non-send data in the resource store
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-060 fails

Bevy tests used as scenario evidence: `non_send`, `non_send_points_to_distinct_data`.
