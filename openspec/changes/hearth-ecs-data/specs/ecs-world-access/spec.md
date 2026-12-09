# Hearth ECS world and entity access

## ADDED Requirements

### Requirement: HEA-225 A new world is empty

When a world is created, the Hearth world shall start with no spawned entity other than the entities of its built-in resources.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:195`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** nothing
- **WHEN** a world is created and its entities are iterated
- **THEN** only resource entities are yielded and no query for a user component matches

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that pre-spawns a user entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-225 fails

### Requirement: HEA-066 Insert a bundle on an entity

When a bundle is inserted on a spawned entity, the Hearth world shall add every bundle component to the entity and replace the value of each bundle component that the entity already holds.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1005`.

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

When a batch of bundles is spawned, the Hearth world shall spawn one entity per bundle and yield the entities in input order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1319`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a list of 3 bundles with values 1, 2 and 3
- **WHEN** the list is spawned as a batch
- **THEN** 3 entities exist and their values in yield order are 1, 2 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns the bundles in reverse order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-067 fails

Bevy tests used as scenario evidence: `spawn_batch`, `spawn_batch_does_not_leak_entities`.

### Requirement: HEA-068 Spawn empty

When an empty entity is spawned, the Hearth world shall create a live entity that holds no component.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1286`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty world
- **WHEN** an empty entity is spawned
- **THEN** the entity is live and holds no component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that fails to mark empty entities as spawned
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-068 fails

Bevy tests used as scenario evidence: `empty_spawn`.

### Requirement: HEA-069 Insert batch

When a batch of entity and bundle pairs is inserted, the Hearth world shall insert each bundle on its paired entity.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2541`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** entities E1 and E2
- **WHEN** the pairs E1 with A(1) and E2 with A(2) are inserted as a batch
- **THEN** E1 holds A(1) and E2 holds A(2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inserts the first bundle on every entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-069 fails

Bevy tests used as scenario evidence: `insert_batch`, `insert_batch_same_archetype`, `insert_batch_if_new`.

### Requirement: HEA-070 Fallible insert batch

If a fallible batch insert names entities that are not spawned, then the Hearth world shall insert the bundles on the spawned entities and return an error that lists the entities that are not spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:2686`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** live entity E1 and despawned entity E2
- **WHEN** the pairs E1 with A and E2 with A are inserted through the fallible batch
- **THEN** E1 holds A and the error lists E2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that aborts the whole batch on the first missing entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-070 fails

Bevy tests used as scenario evidence: `try_insert_batch`, `try_insert_batch_if_new`.

### Requirement: HEA-071 Entity access needs a spawned entity

If entity access is requested for an entity that is not spawned, then the Hearth world shall return an entity-not-spawned error instead of an entity view.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:934`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a despawned entity E
- **WHEN** read and write access to E is requested
- **THEN** both return an entity-not-spawned error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a view of an empty entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-071 fails

Bevy tests used as scenario evidence: `fixing_panicking_entity_commands`, `get_entity`, `get_entity_mut`.

### Requirement: HEA-072 Aliased entity access

If mutable access to two or more entities names one entity more than once, then the Hearth world shall return an aliased-mutability error.

Source: Bevy v0.20.1 `bevy_ecs/src/world/error.rs:51`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a live entity E
- **WHEN** mutable access to the list E, E is requested
- **THEN** the request returns an aliased-mutability error naming E

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns two mutable views of E
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-072 fails

### Requirement: HEA-073 Multi-entity access

When entity access is requested for a list of entities, the Hearth world shall return one entity view per listed entity in list order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_fetch.rs:56` (behaviour); type or entry point `bevy_ecs/src/world/entity_fetch.rs:123`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** live entities E1, E2 and E3
- **WHEN** access to the list E3, E1 is requested
- **THEN** the result holds a view of E3 then a view of E1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the views in index order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-073 fails

### Requirement: HEA-074 Inspect an entity

The Hearth world shall list the component information of every component that an entity holds.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:895`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and B
- **WHEN** the entity is inspected
- **THEN** the result lists the information of A and B and nothing else

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits sparse-set components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-074 fails

Bevy tests used as scenario evidence: `inspect_entity_components`.

### Requirement: HEA-075 Iterate entities

The Hearth world shall iterate every spawned entity exactly once.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:993`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with 5 spawned entities and 1 despawned entity
- **WHEN** the entities are iterated
- **THEN** 5 distinct entities are yielded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields the despawned entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-075 fails

Bevy tests used as scenario evidence: `iterate_entities`.

### Requirement: HEA-076 Despawn all matching entities

When despawn of all entities matching a filter is requested, the Hearth world shall despawn every matching entity and no other entity.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1691`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** 3 entities with A and 2 entities without A
- **WHEN** all entities with A are despawned
- **THEN** 2 entities remain and none holds A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns only the first match
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-076 fails

### Requirement: HEA-077 Clear entities

When the entities of a world are cleared, the Hearth world shall despawn every entity, including every resource entity, so that no component value and no resource remains.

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

When a component is modified through a closure, the Hearth world shall pass the current value to the closure, keep the modified value on the entity, and return the closure result.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1405`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A(1)
- **WHEN** A is modified by a closure that sets it to 2 and returns 7
- **THEN** the call returns 7 and the entity holds A(2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that discards the change made by the closure
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-079 fails

### Requirement: HEA-080 Component entry on a vacant component

While an entity lacks a component, the Hearth component entry for that component shall insert the value that it is given.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/entry.rs:68` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entry.rs:13`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1279`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1338`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1429`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1617`.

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

If an entity handle is used after its entity was despawned, then the Hearth world shall report the entity as despawned instead of returning component data.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:2000`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity handle whose entity is despawned inside a world scope
- **WHEN** the handle is checked and its location is read through the fallible call
- **THEN** the handle reports despawned and the location call returns an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the stale location
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-087 fails

Bevy tests used as scenario evidence: `location_on_despawned_entity_panics`, `command_despawns_dont_invalidate_entity_world_muts`, `using_despawned_entity_world_mut_panics`.

### Requirement: HEA-088 World scope refreshes the entity location

When an entity handle runs a world scope, the Hearth world shall refresh the location of the entity after the scope ends.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1950`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity handle for E with A
- **WHEN** a world scope inserts B on E
- **THEN** after the scope the handle reads B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the location from before the scope
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-088 fails

Bevy tests used as scenario evidence: `archetype_modifications_trigger_flush`, `command_ordering_is_correct`.

### Requirement: HEA-089 Entity views read components

The Hearth entity view shall return a component, its change ticks and its change caller for a component that the entity holds and no value for a component that the entity lacks.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/entity_ref.rs:122` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entity_ref.rs:57`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/mod.rs:101` (behaviour); type or entry point `bevy_ecs/src/world/error.rs:40`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and an unregistered component id
- **WHEN** the entity view fetches by that id
- **THEN** the fetch returns a missing-component error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the value of A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-090 fails

Bevy tests used as scenario evidence: `entity_ref_get_by_id_invalid_component_id`, `entity_mut_get_by_id_invalid_component_id`.

### Requirement: HEA-091 Fetch several components at once

When two or more components are fetched from one entity view together, the Hearth entity view shall return all of them or no value at all.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/entity_mut.rs:180`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A and B but not C
- **WHEN** A, B is fetched together and A, C is fetched together
- **THEN** the first returns both values and the second returns no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns A alone for the second fetch
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-091 fails

Bevy tests used as scenario evidence: `get_components`, `get_components_mut`.

### Requirement: HEA-092 Aliased component fetch

If two or more mutable components fetched together from one entity view include one component twice, then the Hearth entity view shall return an aliased-mutability error.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/entity_mut.rs:608`.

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

The Hearth entity-except view shall give access to every component of the entity except the excluded components.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/except.rs:50` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/except.rs:23`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/filtered.rs:66` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/filtered.rs:42`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1864`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:1939`.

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

When the world change tick is incremented, the Hearth world shall return the tick from before the increment and advance the tick by one.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3229`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world at change tick T
- **WHEN** the change tick is incremented
- **THEN** the call returns T and the world tick is T plus one

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that advances the tick by two
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-097 fails

### Requirement: HEA-098 Last change tick scope

When a last-change-tick scope ends, the Hearth world shall restore the last change tick from before the scope.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3357`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world whose last change tick is L
- **WHEN** a scope with last change tick 0 runs
- **THEN** inside the scope the tick reads 0 and afterwards it reads L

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

When the world is flushed, the Hearth world shall spawn the queued entities and then apply the queued commands in queue order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3217`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with a reserved entity and two queued commands
- **WHEN** the world is flushed
- **THEN** the reserved entity is spawned before either command runs, and the commands ran in queue order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies commands before it spawns reserved entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-100 fails

Bevy tests used as scenario evidence: `entities_and_commands`, `entities_and_commands_deferred`.

### Requirement: HEA-101 Run a schedule held by the world

If a schedule that the world does not hold is run through the fallible call, then the Hearth world shall return a schedule-missing error that names the label.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3983`.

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

When messages are written through the world, the Hearth world shall return their message ids in write order.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:3057`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with a registered message type M
- **WHEN** a batch of three M messages is written
- **THEN** three ids in write order are returned and a reader reads three messages in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns ids in reverse order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-102 fails

### Requirement: HEA-103 Ambiguity allowances

When a component or resource type is marked ambiguity-allowed in the world, the Hearth schedule builder shall omit order ambiguities caused only by that type from its ambiguity report.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:4006`.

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

The Hearth world shall route an error that has no handler of its own to the fallback error handler stored in the world.

Source: Bevy v0.20.1 `bevy_ecs/src/observer/runner.rs:113`.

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

When a resource is initialised from the world, the Hearth world shall build the value with its from-world constructor, which defaults to the default value of the type.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:4074`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a resource type whose from-world constructor reads resource R, and a type with only a default value
- **WHEN** both are initialised
- **THEN** the first holds the value derived from R and the second holds its default

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the default value for both
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-105 fails

### Requirement: HEA-106 World cell access

The Hearth world cell shall return the same components and resources as the corresponding world accessors.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:472` (behaviour); type or entry point `bevy_ecs/src/world/unsafe_world_cell.rs:136`.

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

If mutable access is requested through a read-only world cell, then the Hearth world cell shall refuse the access.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:249`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a read-only world cell
- **WHEN** mutable world, resource and component access is requested
- **THEN** each request is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that grants mutable access through a read-only cell
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-107 fails

Bevy tests used as scenario evidence: `as_unsafe_world_cell_readonly_world_mut_forbidden`, `as_unsafe_world_cell_readonly_resource_mut_forbidden`, `as_unsafe_world_cell_readonly_component_mut_forbidden`.
