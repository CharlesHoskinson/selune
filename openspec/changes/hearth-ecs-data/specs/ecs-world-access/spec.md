# Hearth ECS world and entity access

## ADDED Requirements

### Requirement: HEA-225 A new world is empty

When a world is created, the Hearth world shall start with no spawned entity other than the entities of its built-in resources, such as the default query filters resource.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:130` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:195`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** nothing
- **WHEN** a world is created and its entities are iterated
- **THEN** only the built-in resource entities are yielded, each carries the resource marker, and no query for a user component matches

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that pre-spawns a user entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-225 fails

### Requirement: HEA-066 Insert a bundle on an entity

When a bundle is inserted on a spawned entity, the Hearth world shall add every bundle component to the entity and replace the value of each bundle component that the entity already holds.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1065` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1005`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A(1)
- **WHEN** the bundle A(2), B(3) is inserted
- **THEN** the entity holds A(2) and B(3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps A(1)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-066 fails

### Requirement: HEA-067 Spawn batch

When a batch of bundles is spawned, the Hearth world shall spawn one entity per bundle, including bundles whose entities the caller never reads from the result, and yield the entities in input order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/spawn_batch.rs:77` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1319`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a list of 3 bundles with values 1, 2 and 3
- **WHEN** the list is spawned as a batch, and in a second world the batch result is discarded unread
- **THEN** in the first world 3 entities exist and their values in yield order are 1, 2 and 3, and in the second world 3 entities exist as well

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns the bundles in reverse order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-067 fails

Bevy tests used as scenario evidence: `spawn_batch`, `spawn_batch_does_not_leak_entities`.

### Requirement: HEA-068 Spawn empty

When an empty entity is spawned, the Hearth world shall create a live entity that holds no component.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1158` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1286`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty world
- **WHEN** an empty entity is spawned
- **THEN** the entity is live, holds no component, and accepts a later insert of A(0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that fails to mark empty entities as spawned
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-068 fails

Bevy tests used as scenario evidence: `empty_spawn`.

### Requirement: HEA-069 Insert batch

When a batch of entity and bundle pairs is inserted, the Hearth world shall insert each bundle on its paired entity in batch order, replacing existing values of the bundle components in replace mode and keeping them in if-new mode, and fail with a fatal error at the first pair whose entity is not spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2581` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:2541`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entity E1 with A(0) and entity E2 with B(0)
- **WHEN** the pairs E1 with A(1), B(0) and E2 with A(0), B(1) are inserted as a batch in replace mode, and the same batch is inserted in if-new mode on fresh copies
- **THEN** in replace mode E1 holds A(1), B(0) and E2 holds A(0), B(1); in if-new mode E1 keeps A(0) and gains B(0) and E2 keeps B(0) and gains A(0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inserts the first bundle on every entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-069 fails

Bevy tests used as scenario evidence: `insert_batch`, `insert_batch_same_archetype`, `insert_batch_if_new`.

### Requirement: HEA-070 Fallible insert batch

If a fallible batch insert names entities that are not spawned, then the Hearth world shall insert the bundles on the spawned entities and return an error that lists the entities that are not spawned in batch order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2727` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:2686`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** live entity E1 with A(0) and an entity E2 that is not spawned
- **WHEN** the pairs E1 with A(1), B(0) and E2 with A(0), B(1) are inserted through the fallible batch
- **THEN** E1 holds A(1) and B(0) and the error lists exactly E2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that aborts the whole batch on the first missing entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-070 fails

Bevy tests used as scenario evidence: `try_insert_batch`, `try_insert_batch_if_new`.

### Requirement: HEA-071 Entity access needs a spawned entity

If entity access is requested for an entity that is not spawned, then the Hearth world shall return an entity-not-spawned error naming the first missing entity instead of an entity view.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_fetch.rs:214` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:975`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** spawned entity E2 and despawned entity E1
- **WHEN** read access and write access to E1 are requested, and read access to the list E1, E2 is requested
- **THEN** each request returns an entity-not-spawned error naming E1 while write access to E2 still succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a view of an empty entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-071 fails

Bevy tests used as scenario evidence: `get_entity`, `get_entity_mut`.

### Requirement: HEA-072 Aliased entity access

If mutable access to a list of entities names one entity more than once, then the Hearth world shall return an aliased-mutability error naming that entity before it checks whether the listed entities are spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_fetch.rs:433` (behaviour); type or entry point `bevy_ecs/src/world/error.rs:51`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** live entities E1 and E2
- **WHEN** mutable access to the list E1, E2, E1 is requested, and read-only access to the same list is requested
- **THEN** the mutable request returns an aliased-mutability error naming E1 and the read-only request succeeds with 3 views

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns two mutable views of E1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-072 fails

Bevy tests used as scenario evidence: `get_entity_mut`.

### Requirement: HEA-073 Multi-entity access

When entity access is requested for a list of spawned entities, the Hearth world shall return one entity view per listed entity in list order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_fetch.rs:341` (behaviour); type or entry point `bevy_ecs/src/world/entity_fetch.rs:56`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** live entities E1, E2 and E3
- **WHEN** access to the list E3, E1 is requested
- **THEN** the result holds a view of E3 then a view of E1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the views in index order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-073 fails

Bevy tests used as scenario evidence: `get_entity`.

### Requirement: HEA-074 Inspect an entity

When a spawned entity is inspected, the Hearth world shall list the component information of every component that the entity holds and no other component.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:895`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with table component A and sparse-set component B
- **WHEN** the entity is inspected
- **THEN** the result lists the information of A and B and nothing else

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits sparse-set components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-074 fails

Bevy tests used as scenario evidence: `inspect_entity_components`.

### Requirement: HEA-075 Iterate entities

The Hearth world shall iterate every spawned entity exactly once, including the entities of resources.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:993`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with 5 spawned user entities and 1 despawned entity
- **WHEN** the entities are iterated
- **THEN** each of the 5 user entities and each resource entity is yielded exactly once and the despawned entity is not yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields the despawned entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-075 fails

Bevy tests used as scenario evidence: `iterate_entities`.

### Requirement: HEA-076 Despawn all matching entities

When despawn of all entities matching a filter is requested, the Hearth world shall despawn exactly the entities that a query with that filter matches under the default query filters, which skip disabled entities.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1712` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1691`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** 3 entities with A, 1 entity with A and Disabled, and 2 entities without A
- **WHEN** all entities with A are despawned
- **THEN** 3 entities remain: the disabled entity with A and the 2 entities without A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns only the first match
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-076 fails

### Requirement: HEA-077 Clear entities

When the entities of a world are cleared, the Hearth world shall despawn every entity, including every resource entity, without running despawn hooks or observers, so that no component value and no resource remains.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3442`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with resource R, an entity with table component A and an entity with sparse-set component S
- **WHEN** the entities are cleared
- **THEN** queries for A and S yield nothing and R is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps sparse-set components after the clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-077 fails

Bevy tests used as scenario evidence: `clear_entities`.

### Requirement: HEA-078 Clear all data

When all data of a world is cleared, the Hearth world shall remove every entity, every resource and every non-send value.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3429`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with entities, resource R and non-send value N
- **WHEN** all data is cleared
- **THEN** no entity, R or N remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps non-send values
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-078 fails

### Requirement: HEA-079 Modify a component in a closure

When a component that a spawned entity holds is modified through a closure, the Hearth world shall run the discard hooks and observers, pass the current value to the closure, keep the modified value on the entity, run the insert hooks and observers, and return the closure result.

Source: Bevy v0.20.1 `bevy_ecs/src/world/deferred_world.rs:144` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1405`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A(1), a second entity without A, and a despawned entity
- **WHEN** A is modified on each by a closure that sets it to 2 and returns 7
- **THEN** the first call returns 7 and the entity holds A(2), the second call returns no value, and the third call returns an entity-not-spawned error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that discards the change made by the closure
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-079 fails

### Requirement: HEA-080 Component entry on a vacant component

While an entity lacks a component, the Hearth component entry for that component shall insert the value that it is given and return an occupied entry holding that value.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/entry.rs:100` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entry.rs:327`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity E without A
- **WHEN** or_insert A(5) runs on the entry of A for E
- **THEN** E holds A(5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the vacant entry insert
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-080 fails

### Requirement: HEA-081 Component entry on an occupied component

While an entity holds a component, the Hearth component entry for that component shall give in-place access to the stored value and keep the stored value on insert-if-vacant calls.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/entry.rs:37` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entry.rs:161`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity E with A(1)
- **WHEN** or_insert A(5) and then and_modify adding 1 run on the entry of A for E
- **THEN** E holds A(2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that overwrites the occupied entry
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-081 fails

### Requirement: HEA-082 Take a bundle

When a bundle is taken from an entity that holds every bundle component, the Hearth world shall remove those components and return their values.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1279`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A(1) and B(2)
- **WHEN** the bundle A, B is taken
- **THEN** the call returns A(1) and B(2) and the entity holds neither

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns values but keeps the components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-082 fails

Bevy tests used as scenario evidence: `take`, `required_components_take_leaves_required`.

### Requirement: HEA-083 Take of a partial bundle

If a bundle is taken from an entity that lacks one of the bundle components, then the Hearth world shall remove nothing and return no value.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1286` (behaviour); type or entry point `bevy_ecs/src/bundle/remove.rs:85`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A only
- **WHEN** the bundle A, B is taken
- **THEN** the call returns no value and the entity still holds A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that removes A before it finds B missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-083 fails

### Requirement: HEA-084 Remove a bundle

When a bundle is removed from an entity, the Hearth world shall remove each bundle component that the entity holds and ignore the others.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1347` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1338`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and C
- **WHEN** the bundle A, B is removed
- **THEN** the entity holds C only and no error occurs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that fails when B is missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-084 fails

Bevy tests used as scenario evidence: `add_remove_components`, `table_add_remove_many`, `sparse_set_add_remove_many`, `remove_missing`, `remove`, `sorted_remove`, `entity_mut_remove_by_id`, `bundle_remove_only_triggers_for_present_components`.

### Requirement: HEA-085 Retain a bundle

When an entity retains a bundle, the Hearth world shall remove every component of the entity except the bundle components and their required components.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1445` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1429`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A, B and C where A requires B
- **WHEN** the entity retains A
- **THEN** the entity holds A and B only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that removes required components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-085 fails

Bevy tests used as scenario evidence: `required_components_retain_keeps_required`, `retain_nothing`, `retain_some_components`.

### Requirement: HEA-086 Clear an entity

When the components of an entity are cleared, the Hearth world shall remove every component and keep the entity spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1627` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1617`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and B
- **WHEN** its components are cleared
- **THEN** the entity is spawned and holds no component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns the entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-086 fails

### Requirement: HEA-087 Use of a despawned entity handle

If the entity of a live entity handle is despawned, then the Hearth world shall make the handle report despawned, return no location from the fallible location call, and make each call through the handle that needs the location panic.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:211` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:2000`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity handle whose entity is despawned by an observer while the handle is alive
- **WHEN** the handle is checked, its location is read through the fallible call, and then a component is inserted through it
- **THEN** the handle reports despawned, the fallible call returns no location, and the insert panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the stale location
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-087 fails

Bevy tests used as scenario evidence: `location_on_despawned_entity_panics`, `command_despawns_dont_invalidate_entity_world_muts`, `using_despawned_entity_world_mut_panics`.

### Requirement: HEA-088 World scope refreshes the entity location

When a world scope run by an entity handle ends, by return or by a raised error that the scope propagates, the Hearth world shall refresh the cached location of the entity.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1958` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1950`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity handle for E with A
- **WHEN** a world scope inserts B on E and returns, and a second world scope removes B from E and then raises an error
- **THEN** after the first scope the handle reads B, and after the second scope the error reaches the caller and the handle reads no B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the location from before the scope
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-088 fails

Bevy tests used as scenario evidence: `entity_mut_world_scope_panic`, `archetype_modifications_trigger_flush`, `command_ordering_is_correct`.

### Requirement: HEA-089 Entity views read components

The Hearth entity view shall return a component, its change ticks and its change caller (a real caller location only where location tracking is enabled) for a component type that the entity holds, and no value for a component type that the entity lacks or that is not registered.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:887` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entity_ref.rs:122`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A inserted at tick T
- **WHEN** A, the ticks of A and B are read through an entity view
- **THEN** A and tick T are returned and B gives no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the default value for a missing component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-089 fails

Bevy tests used as scenario evidence: `random_access`, `entity_ref_get_by_id`, `entity_mut_get_by_id`, `get_by_id_array`, `get_by_id_vec`, `get_mut_by_id_unchecked`.

### Requirement: HEA-090 Fetch by unknown component id

If a component is fetched from an entity view by an id that the entity does not hold, then the Hearth entity view shall return a missing-component error.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/component_fetch.rs:110` (behaviour); type or entry point `bevy_ecs/src/world/error.rs:43`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and the registered id of component B that the entity lacks
- **WHEN** the entity view fetches by that id, read-only and mutably
- **THEN** each fetch returns a missing-component error naming the id of B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the value of A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-090 fails

Bevy tests used as scenario evidence: `entity_ref_get_by_id_invalid_component_id`, `entity_mut_get_by_id_invalid_component_id`.

### Requirement: HEA-091 Fetch several components at once

When two or more components are fetched together from an entity view, the Hearth entity view shall return each value, give an absent optional component as no value, and give a does-not-match error for a missing required one or a not-registered error for an unregistered type.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:1093` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entity_mut.rs:180`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and B but not C, where C is registered
- **WHEN** A, B is fetched together, A with required C is fetched together, and A with optional C is fetched together
- **THEN** the first returns both values, the second returns a does-not-match error, and the third returns A with no value for C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns A alone for the second fetch
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-091 fails

Bevy tests used as scenario evidence: `get_components`, `get_components_mut`.

### Requirement: HEA-092 Aliased component fetch

If two or more mutable components fetched together from one entity view include one component twice, then the Hearth entity view shall return an aliased-mutability error.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/component_fetch.rs:194` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entity_mut.rs:608`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A
- **WHEN** mutable access to the id list A, A is requested
- **THEN** the request returns an aliased-mutability error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns two mutable references to A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-092 fails

Bevy tests used as scenario evidence: `get_mut_by_id_array`, `get_mut_by_id_vec`.

### Requirement: HEA-093 Entity views with exclusions

The Hearth entity-except view shall give access to every component that the entity holds except the excluded components, for which it returns no value.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/except.rs:73` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/except.rs:23`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and B and an except view that excludes A
- **WHEN** A and B are read through the view
- **THEN** A gives no value and B gives its value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that grants access to the excluded component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-093 fails

Bevy tests used as scenario evidence: `entity_ref_except`, `entity_ref_except_conflicts_with_self`, `entity_ref_except_conflicts_with_other`, `entity_ref_except_doesnt_conflict`, `entity_mut_except`, `entity_mut_except_conflicts_with_self`, `entity_mut_except_conflicts_with_other`, `entity_mut_except_doesnt_conflict`, `entity_mut_except_registers_components`.

### Requirement: HEA-094 Filtered entity views

The Hearth filtered entity view shall give access only to the components that its access set declares.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/filtered.rs:147` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/filtered.rs:42`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and B and a filtered view whose access declares A
- **WHEN** A and B are read through the view
- **THEN** A gives its value and B gives no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that grants access to every component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-094 fails

Bevy tests used as scenario evidence: `filtered_entity_ref_normal`, `filtered_entity_ref_missing`, `filtered_entity_mut_normal`, `filtered_entity_mut_missing`.

### Requirement: HEA-095 World query iteration

When a query state built from the world iterates, the Hearth world shall yield each entity that holds every queried component exactly once, including components in sparse-set storage.

Source: Bevy v0.20.1 `bevy_ecs/src/query/state.rs:647` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1864`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities with A and S, with A only, and with S only, where S is sparse-set
- **WHEN** a query for A and S iterates
- **THEN** only the first entity is yielded, once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips entities whose queried components are sparse-set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-095 fails

Bevy tests used as scenario evidence: `query_all`, `query_all_for_each`, `query_single_component`, `stateful_query_handles_new_archetype`, `query_single_component_for_each`, `par_for_each_dense`, `par_for_each_sparse`, `query_missing_component`, `query_sparse_component`, `query_optional_component_table`, `query_optional_component_sparse`, `query_optional_component_sparse_no_match`, `query_get`, `query_get_works_across_sparse_removal`, `exact_size_query`, `multiple_worlds_same_query_iter`, `multiple_worlds_same_query_get`, `multiple_worlds_same_query_for_each`, `test_is_archetypal_size_hints`.

### Requirement: HEA-096 Fallible query construction

If a query is requested through the fallible constructor while one of its components is not registered, then the Hearth world shall return no query state.

Source: Bevy v0.20.1 `bevy_ecs/src/query/state.rs:237` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:1939`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world where component A is not registered
- **WHEN** a query for A is requested through the fallible constructor
- **THEN** no query state is returned and A stays unregistered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that registers A as a side effect
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-096 fails

### Requirement: HEA-097 Change tick increments

When the world change tick is incremented, the Hearth world shall return the tick from before the increment and advance the 32-bit tick by one, wrapping from the maximum value to zero.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3232` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:3229`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world at change tick T, and a second world at the maximum 32-bit tick
- **WHEN** each change tick is incremented
- **THEN** the first call returns T with the tick now T plus one, and the second returns the maximum with the tick now zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that advances the tick by two
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-097 fails

### Requirement: HEA-098 Last change tick scope

When a last-change-tick scope ends, by return or by a raised error that the scope propagates, the Hearth world shall restore the last change tick from before the scope.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3371` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:3357`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world whose last change tick is L
- **WHEN** a scope with last change tick 0 runs and returns, and a second scope with last change tick 0 raises an error
- **THEN** inside each scope the tick reads 0, after the first it reads L, and after the second the error reaches the caller and the tick reads L

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the scoped value after the scope
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-098 fails

### Requirement: HEA-099 Clear trackers

When the world clears its trackers, the Hearth world shall update the removed-component buffers and set the last change tick to the change tick from before the increment that the call performs.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1796`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world at change tick T with one unread removal
- **WHEN** trackers are cleared
- **THEN** the last change tick is T, the change tick is T plus one, and the buffers advanced once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the last change tick unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-099 fails

### Requirement: HEA-100 Flush applies queued work

When the world is flushed, the Hearth world shall complete the queued component registrations and then apply the queued commands in queue order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3218` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:3217`.
Known Bevy quirk: the doc comment of flush says queued entities are spawned, but v0.20.1 has no entity queue and flush only completes queued component registrations then applies commands, `bevy_ecs/src/world/mod.rs:3214`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with a queued component registration for C and two queued commands, the first despawning entity E and the second recording whether C is registered and E is gone
- **WHEN** the world is flushed
- **THEN** both commands ran in queue order, the second recorded C registered and E despawned, and the queue is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies queued commands in reverse order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-100 fails

Bevy tests used as scenario evidence: `entities_and_commands`, `entities_and_commands_deferred`.

### Requirement: HEA-101 Run a schedule held by the world

If a schedule that the world does not hold is run through the fallible call, then the Hearth world shall return a schedule-missing error that names the label.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3913` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:3983`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world without schedule S
- **WHEN** S is run through the fallible call
- **THEN** the call returns an error naming S

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that silently does nothing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-101 fails

### Requirement: HEA-102 Write messages through the world

When messages are written through the world, the Hearth world shall return their message ids in write order, or, for a world without a message buffer resource for that message type, return no ids and log an error, whether or not the type was registered.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3061` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:3057`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world that holds a message buffer for M inserted directly as a resource without message registration, and holds no message buffer for N
- **WHEN** a batch of three M messages is written and then one N message is written
- **THEN** three M ids in write order are returned, a reader reads three messages in that order, and the N write returns no id and logs an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns ids in reverse order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-102 fails

### Requirement: HEA-103 Ambiguity allowances

When a component or resource type is marked ambiguity-allowed in the world, the Hearth schedule builder shall omit order ambiguities caused only by that type from its ambiguity report.

Source: Bevy v0.20.1 `bevy_ecs/src/schedule/node.rs:623` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:4006`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two unordered systems that both write component A
- **WHEN** A is marked ambiguity-allowed and the schedule is built with ambiguity detection
- **THEN** no ambiguity is reported for A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the ambiguity anyway
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-103 fails

### Requirement: HEA-104 Fallback error handler

The Hearth world shall route an error that has no handler of its own to the fallback error handler stored in the world, or to the default severity-based handler for a world that stores no fallback handler.

Source: Bevy v0.20.1 `bevy_ecs/src/system/commands/command.rs:95` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:3538`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world whose fallback error handler records errors
- **WHEN** a command without its own handler fails
- **THEN** the fallback handler records the error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops unhandled errors
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-104 fails

### Requirement: HEA-105 Values built from the world

When a resource is initialised, the Hearth world shall keep a resource that is already present and otherwise build the value with its from-world constructor, which defaults to the default value of the type.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2047` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:4074`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a resource type whose from-world constructor reads resource R, a type with only a default value, and a third resource already present with a non-default value
- **WHEN** all three are initialised
- **THEN** the first holds the value derived from R, the second holds its default, and the third keeps its existing value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the default value for both
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-105 fails

### Requirement: HEA-106 World cell access

The Hearth world cell shall return the same components and resources as the corresponding world accessors.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:472` (behaviour); type or entry point `bevy_ecs/src/world/unsafe_world_cell.rs:85`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with resource R and an entity with A
- **WHEN** R and A are read through the world and through a world cell
- **THEN** the values are equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a stale copy through the cell
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-106 fails

### Requirement: HEA-107 Read-only world cell

Where debug assertions are enabled, the Hearth world cell shall panic with a forbidden-mutation message on each mutable world, resource or component access requested through a read-only world cell, except an assume-mutable typed resource access for an unregistered resource type, which returns no value.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:190` (behaviour); type or entry point `bevy_ecs/src/world/unsafe_world_cell.rs:249`.
Known Bevy quirk: get_resource_mut_assume_mutable looks up the component id before any mutable-access check, so an unregistered resource type returns no value instead of panicking, `bevy_ecs/src/world/unsafe_world_cell.rs:621`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a debug build, a world with resource R and an entity with C, and a read-only world cell, and an unregistered resource type U
- **WHEN** mutable world access, mutable access to R, mutable access to C, and assume-mutable typed access to U are requested in separate runs
- **THEN** each of the first three requests panics with a forbidden-mutation message and the request for U returns no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that grants mutable access through a read-only cell
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-107 fails

Bevy tests used as scenario evidence: `as_unsafe_world_cell_readonly_world_mut_forbidden`, `as_unsafe_world_cell_readonly_resource_mut_forbidden`, `as_unsafe_world_cell_readonly_component_mut_forbidden`.

### Requirement: HEA-228 Reload announces a hot patch once

When the Hearth reload driver restarts an app after a rebuild, the Hearth world shall restore the world state from the scene snapshot taken before the restart, write exactly one HotPatched message and mark the HotPatchChanges resource as changed in the first update after the restart.

Source: Bevy v0.20.1 `bevy_app/src/hotpatch.rs:44` (behaviour: one HotPatched message and HotPatchChanges set_changed per patch); type or entry point `bevy_ecs/src/lib.rs:143` and `bevy_ecs/src/lib.rs:155` (feature `hotpatching`).
Exception substitute: council ruling Q1/EXC-HEA-001 (accept) keeps EXC-HEA-001; running code is not patched in place. This requirement states the substitute: rebuild, scene snapshot, restart, one HotPatched-equivalent message.

Targets: MoonBit native and wasm-gc, when the app is built with the hot-reload option (the counterpart of feature `hotpatching`). Bridge ops: wasm-gc needs the host page to reinstantiate the rebuilt module (no ABI v3 op; see design.md bridge gaps); native restarts the process.

#### Scenario: Acceptance

- **GIVEN** an app with a hot-reload option, an entity with component A(7), and a system that counts HotPatched messages and runs when HotPatchChanges changed
- **WHEN** the app module is rebuilt and the reload driver restarts the app and runs one update
- **THEN** the entity with A(7) is present, the system read exactly 1 HotPatched message, HotPatchChanges reports changed in that update and not in the next one

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes the HotPatched message on every update after a restart
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-228 fails

### Requirement: HEA-229 Entity resource scope restores on a raised error

If the closure of an entity resource scope raises an error, then the Hearth entity handle shall reinsert the resource with the changes made by the closure and refresh its cached entity location before the error propagates to the caller.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:709` (behaviour: world scope around the world resource scope); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:704`.
Ruling Q1/EXC-HEA-002: recovery after a fatal MoonBit panic or trap stays excepted; scope restoration and error propagation are required for a raised MoonBit error.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with resource R(0) and a mutable entity handle for an empty entity E with cached location L0
- **WHEN** an entity resource scope for R sets R to 1, inserts TestComponent(0) on E and then raises error X
- **THEN** the caller receives error X, R(1) is present in the world, and the handle reports a location different from L0 that equals the world's location of E

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that loses R or keeps the stale location when the closure raises
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-229 fails

Bevy tests used as scenario evidence: `entity_mut_resource_scope_panic` (error variant).

### Requirement: HEA-230 Entity reborrow scope restores the location on a raised error

If the closure of an entity reborrow scope raises an error, then the Hearth entity handle shall refresh its cached entity location before the error propagates to the caller.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:2346` (behaviour: reborrow runs inside the world scope guard); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:2342`.
Ruling Q1/EXC-HEA-002: recovery after a fatal MoonBit panic or trap stays excepted; scope restoration and error propagation are required for a raised MoonBit error.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world and a mutable entity handle for an empty entity E with cached location L0
- **WHEN** a reborrow scope inserts TestComponent(0) through the reborrowed handle and then raises error X
- **THEN** the caller receives error X and the outer handle reports a location different from L0 that equals the world's location of E

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the stale location after a raised error in a reborrow scope
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-230 fails

Bevy tests used as scenario evidence: `entity_mut_reborrow_scope_panic` (error variant).

### Requirement: HEA-231 Overwrite with a failing drop closure

If the drop closure of a stored component value raises an error while an insert overwrites that value, then the Hearth world shall run the drop closure of the new value once, run no drop closure a second time for either value, and propagate the error to the caller of the insert.

Source: Bevy v0.20.1 `bevy_ecs/src/storage/blob_array.rs:395` (behaviour: drop disabled during the old drop, new value dropped on unwind); type or entry point `bevy_ecs/src/storage/blob_array.rs:387`.
Ruling Q1/EXC-HEA-002: a drop closure that panics stays excepted (fatal in MoonBit); the same cleanup is required when the drop closure raises a MoonBit error.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a drop log and a component type whose value 0 has a drop closure that logs and then raises error X, and whose value 1 has a drop closure that logs
- **WHEN** an entity is spawned with value 0, value 1 is inserted on it, and the world is dropped afterwards
- **THEN** the insert raises error X to its caller and the drop log is exactly create 0, create 1, drop 0, drop 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the new value twice or never when the old drop closure raises
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-231 fails

Bevy tests used as scenario evidence: `panic_while_overwriting_component` (error variant).
