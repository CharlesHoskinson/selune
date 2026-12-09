# Hearth ECS storage: archetypes, tables and sparse sets

## ADDED Requirements

### Requirement: HEA-050 One archetype per component set

The Hearth world shall keep all entities that hold the same set of components in one archetype.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:924` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:388`.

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

When a bundle is inserted into, removed from or taken from an entity, the Hearth archetype graph shall reuse the target archetype recorded for the source archetype and bundle once that transition has been computed.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/insert.rs:554` (behaviour, insert edge), `bevy_ecs/src/bundle/remove.rs:392` (behaviour, separate remove and take edges); type or entry point `bevy_ecs/src/archetype.rs:211`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an archetype with A and an insert of B already performed once from it, and a removal of B already performed once from the resulting archetype
- **WHEN** B is inserted on a second entity in the A archetype and then removed from it again
- **THEN** no new archetype is created by either move and the entity moves to the recorded targets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes and creates a new archetype on every insert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-051 fails

### Requirement: HEA-052 Archetype generation advances

When a new archetype is created, the Hearth archetype store shall advance its archetype generation.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:823` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:752`.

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

The Hearth archetype shall report for each lifecycle event kind whether any of its components has a hook of that kind or is watched by at least one observer of that kind.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:415` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:678`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an archetype holding component A with an on_insert hook, components A and B, and no observers
- **WHEN** the insert hook, add hook and add observer flags are read, then a Remove observer for A is registered and the remove observer flag is read, then that observer is despawned and the remove observer flag is read again
- **THEN** the insert hook flag is set, the add hook and add observer flags are clear, and the remove observer flag is clear before registration, set after it and clear again after the observer is despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports no flags for any archetype
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-053 fails

Bevy tests used as scenario evidence: `observer_despawn_archetype_flags`.

### Requirement: HEA-054 Component index

The Hearth archetype store shall map each component id to the archetypes that hold the component.

Source: Bevy v0.20.1 `bevy_ecs/src/archetype.rs:426` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:770`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/remove.rs:259` (behaviour); type or entry point `bevy_ecs/src/archetype.rs:628`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** three entities with A in one table, at rows 0, 1 and 2
- **WHEN** the entity at row 0 is despawned
- **THEN** the entity that was at row 2 now occupies table row 0 and archetype row 0 and its stored location says so, and when the last row is removed instead no other entity moves

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the moved entity location unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-055 fails

Bevy tests used as scenario evidence: `removing_sparse_updates_archetype_row`, `removing_dense_updates_table_row`, `inserting_sparse_updates_archetype_row`, `inserting_dense_updates_archetype_row`, `inserting_dense_updates_table_row`, `despawning_entity_updates_archetype_row`, `despawning_entity_updates_table_row`, `spawned_after_swap_remove`.

### Requirement: HEA-056 Tables hold one column per component

The Hearth table store shall keep one table per distinct sorted set of table-stored components, with one column per component holding an added tick and a changed tick per row and, where change-location tracking is enabled, a changed-by location per row.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/table/mod.rs:670` (behaviour); type or entry point `bevy_ecs/src/storage/table/mod.rs:204`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities with table components A and B spawned in either order, and entities with no table components
- **WHEN** the tables of these entities are read
- **THEN** the A and B entities share one table with columns A and B, one row per entity and two ticks per row, and the entities with no table components share the single empty table

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shares one table across different component sets
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-056 fails

Bevy tests used as scenario evidence: `only_one_empty_table`, `table`.

### Requirement: HEA-057 Sparse set semantics

The Hearth sparse set shall return for each index the last value inserted at that index until the index is removed.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/sparse_set.rs:668` (behaviour); type or entry point `bevy_ecs/src/storage/sparse_set.rs:504`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty sparse set
- **WHEN** values 1 then 2 are inserted at index 4, index 9 gets 3, and index 4 is removed
- **THEN** index 4 holds 2 before removal and nothing after, the set length goes from 2 to 1, and index 9 still holds 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the first inserted value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-057 fails

Bevy tests used as scenario evidence: `sparse_set`, `sparse_sets`.

### Requirement: HEA-058 Dropped values drop once

When a stored component value is overwritten, removed without being returned, cleared, or still stored when the world is dropped, the Hearth storage shall run the drop behaviour of that value exactly once.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/blob_array.rs:395` (behaviour); type or entry point `bevy_ecs/src/storage/table/column.rs:214`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component whose drop behaviour counts calls, in table and in sparse-set storage
- **WHEN** a value is overwritten by a second value, and the world is then dropped
- **THEN** the first value is dropped once at the overwrite, the second is not dropped until the world is dropped and then once, and a zero-sized component value is dropped the same way

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs drop twice on overwrite
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-058 fails

Bevy tests used as scenario evidence: `insert_overwrite_drop`, `insert_overwrite_drop_sparse`, `make_sure_zst_components_get_dropped`.

### Requirement: HEA-059 Non-send data stays on its thread

If non-send data that is present is touched on a thread other than the thread that inserted it in a build that supports threads, then the Hearth world shall panic on a read, write, replace or remove of it, and forget the value without running its drop behaviour on a world drop from that thread.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/non_send.rs:74` (behaviour, std-only access check), `bevy_ecs/src/storage/non_send.rs:43` (behaviour, std-only forget on foreign-thread drop); type or entry point `bevy_ecs/src/storage/non_send.rs:34`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** non-send data inserted on thread T1 in a build with threads (the std feature in Bevy; no check without it)
- **WHEN** a second thread reads or writes it, and separately a world holding a value whose drop panics is dropped on a second thread
- **THEN** the read or write panics, the world drop completes without running the drop of the value, and dropping the world on T1 runs that drop once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that allows the read from the second thread
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-059 fails

Bevy tests used as scenario evidence: `non_send_panic`, `non_send_drop_from_different_thread`, `non_send_drop_from_same_thread`.

### Requirement: HEA-060 Non-send storage

The Hearth world shall keep non-send data apart from resources and give insert, read, write, remove and presence checks for it by type and by component id.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3119` (behaviour, insert by id), `bevy_ecs/src/world/mod.rs:3783` and `bevy_ecs/src/world/mod.rs:3803` (behaviour, read and write by id), `bevy_ecs/src/world/mod.rs:3838` (behaviour, remove by id), `bevy_ecs/src/world/mod.rs:2186` and `bevy_ecs/src/world/mod.rs:2195` (behaviour, presence checks); type or entry point `bevy_ecs/src/world/mod.rs:2123`.

Deviation from Bevy v0.20.1: removal by component id of registered but absent non-send data returns no value; Bevy returns Some(()) because the storage entry exists, contradicting its own doc comment ("Otherwise returns None"), citing `bevy_ecs/src/world/mod.rs:3831`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with non-send value N of type T and resource R of type T
- **WHEN** both are read, N is written by type and by component id, N is removed by component id, and N is removed by component id a second time
- **THEN** N and R are distinct values, both writes reach N only, the first removal returns a value and the second returns no value, presence of N by type and by id is true before removal and false after, and R is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores non-send data in the resource store
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-060 fails

Bevy tests used as scenario evidence: `non_send`, `non_send_points_to_distinct_data`.
