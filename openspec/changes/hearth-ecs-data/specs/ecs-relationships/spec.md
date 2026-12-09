# Hearth ECS relationships, hierarchy and related spawning

## ADDED Requirements

### Requirement: HEA-117 Relationship targets track sources

When a relationship component that points at a target entity is inserted on a source entity, the Hearth world shall add the source to the relationship target collection of the target entity.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:150` (behaviour); type or entry point `bevy_ecs/src/hierarchy.rs:112`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a target entity T
- **WHEN** source entities S1 and S2 receive a relationship to T in that order
- **THEN** T holds a target collection of S1 then S2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the target collection empty
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-117 fails

Bevy tests used as scenario evidence: `hierarchy`, `reinsert_same_parent`, `custom_relationship`, `parent_child_relationship_with_custom_relationship`, `spawn_batch_with_relationship`, `insert_batch_with_relationship`.

### Requirement: HEA-118 Removing a relationship updates the target

When a relationship component is removed from a source entity, the Hearth world shall remove the source from the target collection and remove the target component once the collection is empty.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:219` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:270`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** target T with sources S1 and S2
- **WHEN** the relationship is removed from S1 and then from S2
- **THEN** T lists only S2 after the first removal and holds no target component after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps an empty target component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-118 fails

### Requirement: HEA-119 Self relationships are refused by default

If a relationship component points at its own entity and the relationship does not allow self reference, then the Hearth world shall remove the relationship component from the entity.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:731`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity E and a relationship type without self reference
- **WHEN** a relationship from E to E is inserted
- **THEN** E holds neither the relationship nor a target component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the self relationship
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-119 fails

Bevy tests used as scenario evidence: `self_parenting_invalid`, `self_relationship_fails_by_default`.

### Requirement: HEA-120 Allowed self relationships

Where a relationship type allows self reference, the Hearth world shall keep a relationship that points at its own entity and list the entity in its own target collection.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:731` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:679`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a relationship type that allows self reference and entity E
- **WHEN** a relationship from E to E is inserted and later removed
- **THEN** E lists itself while the relationship exists and holds no target component after removal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that refuses the self relationship
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-120 fails

Bevy tests used as scenario evidence: `self_relationship_succeeds_with_allow_self_referential`, `self_relationship_removal_with_allow_self_referential`.

### Requirement: HEA-121 Relationships to missing targets

If a relationship component points at an entity that is not spawned, then the Hearth world shall remove the relationship component from the source.

Source: Bevy v0.20.1 `bevy_ecs/src/hierarchy.rs:758` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:111`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a despawned entity T and a live entity S
- **WHEN** a relationship from S to T is inserted
- **THEN** S holds no relationship component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps a relationship to a dead target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-121 fails

Bevy tests used as scenario evidence: `missing_parent_invalid`, `relationship_with_missing_target_fails`.

### Requirement: HEA-122 Linked spawn despawns sources

Where a relationship target is declared linked-spawn, when the target entity is despawned, the Hearth world shall despawn every source entity in its collection.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:723`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with two children that have children of their own
- **WHEN** the parent is despawned
- **THEN** every descendant is despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns only direct children
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-122 fails

### Requirement: HEA-123 Unlinked target despawn detaches sources

Where a relationship target is not declared linked-spawn, when the target entity is despawned, the Hearth world shall remove the relationship component from every source entity and keep the sources spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:307` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:270`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a target T of an unlinked relationship with sources S1 and S2
- **WHEN** T is despawned
- **THEN** S1 and S2 are spawned and hold no relationship component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns the sources
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-123 fails

### Requirement: HEA-124 Relationship hook mode

When a relationship component is inserted with the skip hook mode, the Hearth world shall leave the target collection of the target entity unchanged.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1030` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:403`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a target T with source S1
- **WHEN** a relationship from S2 to T is inserted with the skip hook mode
- **THEN** T lists only S1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that updates the target collection in skip mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-124 fails

Bevy tests used as scenario evidence: `child_replace_hook_skip`, `component_hooks_compatibility`.

### Requirement: HEA-125 Relationship accessors

The Hearth component registry shall report for each relationship component and each relationship target component the component id of its counterpart and an accessor for the entities that it stores.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:606` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:746`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the parent relationship registered in a world
- **WHEN** the accessor of the relationship component and of the target component is read by component id
- **THEN** each reports the other as counterpart and reads the stored entities of a sample entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports no accessor for relationship components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-125 fails

Bevy tests used as scenario evidence: `dynamically_traverse_hierarchy`, `relationship_accessor`.

### Requirement: HEA-126 Relationship source collections

The Hearth relationship target shall store its sources in any supported source collection with the same add, remove, length and iteration results.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/relationship_source_collection.rs:592` (behaviour); type or entry point `bevy_ecs/src/relationship/relationship_source_collection.rs:14`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** target collections of vector, small vector, entity index set and single entity kinds
- **WHEN** sources are added, one is removed and the rest are iterated
- **THEN** each kind reports the same remaining sources

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the index set keep a removed source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-126 fails

Bevy tests used as scenario evidence: `vec_relationship_source_collection`, `smallvec_relationship_source_collection`, `entity_relationship_source_collection`, `vec_ordered_relationship_source_collection`, `smallvec_ordered_relationship_source_collection`, `entity_index_map`.

### Requirement: HEA-127 One-to-one relationships

When a second source points a one-to-one relationship at a target that already has a source, the Hearth world shall remove the relationship component from the earlier source.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/relationship_source_collection.rs:701` (behaviour); type or entry point `bevy_ecs/src/relationship/relationship_source_collection.rs:85`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a one-to-one relationship from S1 to T
- **WHEN** S2 receives a one-to-one relationship to T
- **THEN** T lists S2 and S1 holds no relationship component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps both sources
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-127 fails

Bevy tests used as scenario evidence: `one_to_one_relationships`, `one_to_one_relationship_shared_target`, `one_to_one_relationship_reinsert`.

### Requirement: HEA-128 Relationship traversal queries

The Hearth relationship queries shall return the ancestors, the descendants in breadth-first order, the descendants in depth-first order, the siblings, the leaves and the root ancestor of an entity.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/relationship_query.rs:101`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a tree root R with children A and B, where A has child C
- **WHEN** each traversal runs from R and from C
- **THEN** breadth-first gives A, B, C, depth-first gives A, C, B, ancestors of C are A then R, and the root of C is R

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders breadth-first like depth-first
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-128 fails

### Requirement: HEA-129 Insert related entities at an index

When related entities are inserted at an index, the Hearth world shall place them at that index of the target collection, clamping the index to the collection length.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:87`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with children A and B
- **WHEN** C is inserted at index 1 and D at index 10
- **THEN** the children read A, C, B, D

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that appends C at the end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-129 fails

Bevy tests used as scenario evidence: `add_children`, `insert_children`, `insert_child`, `insert_children_index_bound`, `insert_same_child_twice`.

### Requirement: HEA-130 Replace related entities

When the related entities of a target are replaced with a list, the Hearth world shall make the target collection equal to the list in list order and remove the relationship from every former source that the list omits.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:144`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with children A, B and C
- **WHEN** the children are replaced with C, D
- **THEN** the parent lists C then D, and A and B hold no relationship

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps A in the collection
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-130 fails

Bevy tests used as scenario evidence: `replace_children`, `replace_children_with_nothing`, `replace_with_difference`, `replace_with_difference_on_empty`, `replace_with_difference_totally_new_children`, `replace_children_order`, `replace_children_duplicates`, `replace_diff_invariant_overlapping_unrelate_with_relate`, `replace_diff_invariant_overlapping_unrelate_with_newly`, `replace_diff_invariant_newly_not_subset`, `replace_related_works`.

### Requirement: HEA-131 Detach related entities

When related entities are detached from a target, the Hearth world shall remove their relationship components and keep them spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:125`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with children A and B
- **WHEN** A is detached
- **THEN** A is spawned without a parent and the parent lists only B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-131 fails

Bevy tests used as scenario evidence: `detach_children`, `detach_child`, `remove_all_related`.

### Requirement: HEA-132 Despawn related entities

When the related entities of a target are despawned, the Hearth world shall despawn each source entity and keep the target entity spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:305`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with children A and B
- **WHEN** the related entities of the parent are despawned
- **THEN** A and B are despawned and the parent is spawned without a target component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns the parent too
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-132 fails

Bevy tests used as scenario evidence: `despawn_related_observers_can_access_relationship_data`.

### Requirement: HEA-133 Recursive insert and remove

When a bundle is inserted or removed recursively along a relationship, the Hearth world shall apply the change to the entity and to every descendant along that relationship.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:339`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a tree of depth three
- **WHEN** component A is inserted recursively at the root and later removed recursively
- **THEN** every node holds A after the insert and none after the removal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops at the first level
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-133 fails

Bevy tests used as scenario evidence: `insert_and_remove_recursive`.

### Requirement: HEA-134 Relationship data is kept

When related entities that already hold a relationship with data fields are added, inserted or replaced again with the same target, the Hearth world shall keep the data fields of their relationship components.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:41`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a child whose relationship component carries a weight of 5
- **WHEN** the child is added again to the same parent
- **THEN** its relationship component still carries weight 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resets the data fields to defaults
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-134 fails

Bevy tests used as scenario evidence: `relationship_with_multiple_non_target_fields_compiles`, `relationship_target_with_multiple_non_target_fields_compiles`, `relationship_with_multiple_unnamed_non_target_fields_compiles`, `add_related_keeps_relationship_data`, `insert_related_keeps_relationship_data`, `replace_related_keeps_relationship_data`, `replace_related_keeps_relationship_target_data`.

### Requirement: HEA-135 Sorting children

When the children collection of an entity is sorted or two children are swapped, the Hearth world shall reorder only that collection and keep every relationship.

Source: Bevy v0.20.1 `bevy_ecs/src/hierarchy.rs:186`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with children with keys 3, 1, 2
- **WHEN** the children are sorted by key
- **THEN** the children read keys 1, 2, 3 and each child keeps its parent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that changes the parent of a child
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-135 fails

### Requirement: HEA-136 Spawning related entities

When entities are spawned through a related spawner, the Hearth world shall spawn each entity with a relationship to the target entity of the spawner, in spawn order.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:18` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:571`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity P
- **WHEN** two children are spawned through the spawner of P and an iterator spawns two more
- **THEN** P lists the four children in spawn order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns the children without the relationship
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-136 fails

Bevy tests used as scenario evidence: `with_children`, `spawn_children`, `spawn_many_children`, `spawn`, `spawn_iter`, `spawn_with`.

### Requirement: HEA-137 Linking existing entities at spawn

When an entity is spawned with a list of already spawned related entities, the Hearth world shall give each listed entity a relationship to the new entity.

Source: Bevy v0.20.1 `bevy_ecs/src/spawn.rs:199` (behaviour); type or entry point `bevy_ecs/src/spawn.rs:195`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** live entities A and B
- **WHEN** a parent is spawned with A and B as related entities
- **THEN** A and B each point at the parent and the parent lists A then B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns new copies of A and B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-137 fails

Bevy tests used as scenario evidence: `with_related`, `with_one_related`.
