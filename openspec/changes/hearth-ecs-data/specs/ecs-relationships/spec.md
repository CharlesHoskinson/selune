# Hearth ECS relationships, hierarchy and related spawning

## ADDED Requirements

### Requirement: HEA-117 Relationship targets track sources

When a relationship component that points at a live target entity, and not at its own entity unless self reference is allowed, is inserted on a source entity, the Hearth world shall append the source to the target collection of the target, inserting a target component on a target that lacks one.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:194` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:150`.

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

When a relationship component is removed from a source entity or replaced on it, the Hearth world shall remove the source from the collection of the old target and remove the target component once that collection is empty.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:241` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:219`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:169` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:127`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:194` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:127`.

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

If a relationship component points at an entity that does not exist, then the Hearth world shall remove the relationship component from the source and create no target component.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:206` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:150`.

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

Where a relationship target is declared linked-spawn, when the target entity is despawned, the Hearth world shall despawn every source entity in its collection, so that despawning repeats down the relationship tree.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:335` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:278`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:322` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:307`.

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

When a relationship component is inserted with the skip hook mode, or with the run-if-not-linked hook mode on a linked-spawn relationship, the Hearth world shall leave the target collections of both the old and the new target unchanged.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:159` (behaviour, new target) and `bevy_ecs/src/relationship/mod.rs:227` (behaviour, old target); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1030`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a target T with source S1 and another entity Q
- **WHEN** S1 receives a relationship to Q with the skip hook mode
- **THEN** T still lists S1 and Q holds no target component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that updates the target collection in skip mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-124 fails

Bevy tests used as scenario evidence: `child_replace_hook_skip`.

### Requirement: HEA-125 Relationship accessors

When both components of a relationship are registered, the Hearth component registry shall report for the relationship component its counterpart id, entity field offset, linked-spawn flag and self-reference flag, and for the target component its counterpart id, source iterator and both flags.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:616` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:679`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the parent relationship registered in a world and a child C of parent P
- **WHEN** the accessor of the relationship component and of the target component is read by component id
- **THEN** each reports the other as counterpart, the field offset of C reads P, the iterator of P yields C, and both report linked-spawn true and self-reference false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports no accessor for relationship components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-125 fails

Bevy tests used as scenario evidence: `dynamically_traverse_hierarchy`, `relationship_accessor`.

### Requirement: HEA-126 Relationship source collections

The Hearth relationship target shall store its sources in its declared collection kind, where vector kinds append and keep insertion order on removal, set kinds ignore a duplicate add, and the single entity kind holds at most one source.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/relationship_source_collection.rs:151` (behaviour); type or entry point `bevy_ecs/src/relationship/relationship_source_collection.rs:14`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** target collections of vector, small vector, entity index set and single entity kinds
- **WHEN** sources A, B and A again are added and B is removed
- **THEN** the vector kinds hold A, A, the index set holds A, and the single entity kind holds A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the index set keep a duplicate source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-126 fails

Bevy tests used as scenario evidence: `vec_relationship_source_collection`, `smallvec_relationship_source_collection`, `entity_relationship_source_collection`, `vec_ordered_relationship_source_collection`, `smallvec_ordered_relationship_source_collection`, `entity_index_map`.

### Requirement: HEA-127 One-to-one relationships

When a second source points a one-to-one relationship at a target that already has a source, the Hearth world shall remove the relationship component from the earlier source.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:180` (behaviour); type or entry point `bevy_ecs/src/relationship/relationship_source_collection.rs:389`.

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

The Hearth relationship queries shall return the ancestors nearest first, the descendants breadth-first, the descendants depth-first, the siblings except the entity, the depth-first leaves and the root ancestor, defaulting to the entity itself.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/relationship_query.rs:181` (behaviour); type or entry point `bevy_ecs/src/relationship/relationship_query.rs:101`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a tree root R with children A and B, where A has child C
- **WHEN** each traversal runs from R, A and C
- **THEN** breadth-first from R gives A, B, C, depth-first gives A, C, B, leaves of R are C then B, siblings of A are B, ancestors of C are A then R, and the root of C and of R is R

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orders breadth-first like depth-first
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-128 fails

### Requirement: HEA-129 Insert related entities at an index

When related entities are inserted at an index into an ordered collection, the Hearth world shall place each listed entity at the index plus its list offset clamped to the collection length, shifting the entities at and after that slot one place toward the end without changing their relative order.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:94` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:87`.
Method resolution: `place` and `place_most_recent` call `self.insert` on a `Vec<Entity>`, which resolves to the inherent stable `Vec::insert`, not the swapping trait method at `relationship_source_collection.rs:190`, citing `bevy_ecs/src/relationship/relationship_source_collection.rs:226` and `bevy_ecs/src/relationship/relationship_source_collection.rs:234`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with children A, B and C
- **WHEN** D is inserted at index 0 and then E at index 10
- **THEN** the children read D, A, B, C, E

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves the displaced entity A to the end of the collection
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-129 fails

Bevy tests used as scenario evidence: `add_children`, `insert_children`, `insert_child`, `insert_children_index_bound`, `insert_same_child_twice`.

### Requirement: HEA-130 Replace related entities

When the related entities of a target are replaced by a list, the Hearth world shall set the target collection to the list deduplicated by first occurrence, relate each listed entity, unrelate each omitted former source, and for an empty list remove the target component.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:175` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:144`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with children A, B and C
- **WHEN** the children are replaced with C, D, C and later with an empty list
- **THEN** the parent first lists C then D while A and B hold no relationship, and after the empty list the parent holds no target component and C and D hold no relationship

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps A in the collection
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-130 fails

Bevy tests used as scenario evidence: `replace_children`, `replace_children_with_nothing`, `replace_with_difference`, `replace_with_difference_on_empty`, `replace_with_difference_totally_new_children`, `replace_children_order`, `replace_children_duplicates`, `replace_diff_invariant_overlapping_unrelate_with_relate`, `replace_diff_invariant_overlapping_unrelate_with_newly`, `replace_diff_invariant_newly_not_subset`, `replace_related_works`.

### Requirement: HEA-131 Detach related entities

When related entities are detached from a target, the Hearth world shall remove the relationship component from each listed entity whose relationship points at that target, leave other listed entities unchanged and keep all of them spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:129` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:125`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent P with children A and B, and an entity C that is a child of another parent Q
- **WHEN** A and C are detached from P
- **THEN** A is spawned without a parent, P lists only B, and C is still a child of Q

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that despawns A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-131 fails

Bevy tests used as scenario evidence: `detach_children`, `detach_child`, `remove_all_related`.

### Requirement: HEA-132 Despawn related entities

When the related entities of a target are despawned, the Hearth world shall despawn each source entity that is still spawned and keep the target entity spawned.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:311` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:305`.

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

When a bundle is inserted or removed recursively along a relationship, the Hearth world shall apply the change to the entity and then to every entity still listed in its relationship target collection after that change, repeating down the tree.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:343` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:365`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a root A with children B and C, where B has child D
- **WHEN** component X is inserted recursively at A, removed recursively at B, and then the relationship target component itself is removed recursively at A
- **THEN** A, B, C and D hold X after the insert, only A and C hold X after the removal at B, and the last removal stops at A because A no longer has a target collection to walk

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops at the first level
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-133 fails

Bevy tests used as scenario evidence: `insert_and_remove_recursive`.

### Requirement: HEA-134 Relationship data is kept

When related entities are added, inserted or replaced on a target, the Hearth world shall keep the non-target data fields of each existing source relationship component and of the target component, changing only the stored target entity.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:385` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:379`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a child X of parent P1 whose relationship component carries data 42, and a parent P2 with child K whose target component carries data 7
- **WHEN** X is added to P2 and the children of P2 are then replaced with K and X
- **THEN** the relationship component of X points at P2 and still carries 42, P1 holds no target component, and the target component of P2 lists K then X and still carries 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resets the data fields to defaults
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-134 fails

Bevy tests used as scenario evidence: `add_related_keeps_relationship_data`, `insert_related_keeps_relationship_data`, `replace_related_keeps_relationship_data`, `replace_related_keeps_relationship_target_data`.

### Requirement: HEA-135 Sorting children

When the children collection of an entity is sorted or two children are swapped, the Hearth world shall reorder only that collection and keep every relationship.

Source: Bevy v0.20.1 `bevy_ecs/src/hierarchy.rs:191` (behaviour); type or entry point `bevy_ecs/src/hierarchy.rs:152`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/related_methods.rs:590` (behaviour); type or entry point `bevy_ecs/src/relationship/related_methods.rs:571`.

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

Source: Bevy v0.20.1 `bevy_ecs/src/spawn.rs:207` (behaviour); type or entry point `bevy_ecs/src/spawn.rs:195`.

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
