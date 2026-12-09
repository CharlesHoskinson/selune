# Hearth ECS entity cloning and entity mapping

## ADDED Requirements

### Requirement: HEA-138 Clone every cloneable component

When an entity is cloned with the default opt-out cloner, the Hearth entity cloner shall copy to the target every component of the source whose clone behaviour is not ignore and whose clone function produces a value.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:1134` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:494`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A, B and a component C whose clone behaviour is ignore
- **WHEN** the source is cloned into a new entity
- **THEN** the target holds A and B with equal values and no C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the last component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-138 fails

Bevy tests used as scenario evidence: `clone_entities`, `clone_entity_using_clone`.

### Requirement: HEA-139 Denied components

When components are denied in an opt-out cloner, the Hearth entity cloner shall skip the denied components and every component that requires a denied component.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:1157` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:931`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A, B and C where B requires C
- **WHEN** the source is cloned with C denied
- **THEN** the target holds A and neither B nor C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that copies B in the first clone
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-139 fails

Bevy tests used as scenario evidence: `clone_entity_with_deny_filter`, `clone_entity_with_deny_filter_if_new`.

### Requirement: HEA-140 Denied components without required-by propagation

Where required-by propagation is disabled in an opt-out cloner, when components are denied, the Hearth entity cloner shall skip only the denied components and let a cloned component that requires a denied component build it with its required-component constructor.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:1159` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:910`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A and B(10) where A requires B with constructor value B(5)
- **WHEN** the source is cloned with B denied and required-by propagation disabled
- **THEN** the target holds A and B(5), not the source value B(10)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that also skips A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-140 fails

Bevy tests used as scenario evidence: `clone_entity_with_deny_filter_without_required_by`.

### Requirement: HEA-141 Allowed components

When components are allowed in an opt-in cloner, the Hearth entity cloner shall copy each allowed component that the source holds and each component required by a copied allowed component that the source holds and the target lacks.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:1202` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:988`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A, B and C where A requires B, and a target that lacks all three
- **WHEN** the source is cloned with A allowed
- **THEN** the target holds A and B with the source values and not C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that copies C
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-141 fails

Bevy tests used as scenario evidence: `clone_entity_with_allow_filter`, `with_and_without_required_components_include_required`, `clone_required_becoming_explicit`, `required_not_cloned_because_requiring_missing`, `clone_entity_with_required_components`, `clone_entity_with_default_required_components`, `clone_entity_with_missing_required_components`, `skipped_required_components_counter_is_reset_on_early_return`, `cloning_with_required_components_preserves_existing`.

### Requirement: HEA-142 Allowed components without required propagation

Where required-component propagation is disabled in an opt-in cloner, when components are allowed, the Hearth entity cloner shall copy only the allowed components from the source and let the target build their required components with the required-component constructors.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:1283` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:976`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A and B(0) where A requires B with constructor value B(5), and an empty target
- **WHEN** the source is cloned with A allowed and required-component propagation disabled
- **THEN** the target holds A and B(5), not the source value B(0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that copies B(0) from the source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-142 fails

### Requirement: HEA-143 Clone only missing components

When a component is cloned in keep mode, either by an opt-out cloner set to keep mode or by an opt-in allow-if-new rule that no plain allow rule for the same component overrides, the Hearth entity cloner shall copy it only to a target that lacks the component.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:1142` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:921`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A(1) and B(1) and a target with A(2)
- **WHEN** the source is cloned to the target by an opt-out cloner in keep mode, and separately A(1) is cloned to another target holding A(2) with both allow-if-new and allow rules for A
- **THEN** the first target holds A(2) and B(1) and the second target holds A(1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that overwrites A in keep mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-143 fails

Bevy tests used as scenario evidence: `allow_and_allow_if_new_always_allows`, `clone_entity_with_deny_filter_if_new`.

### Requirement: HEA-144 Component clone behaviour

The Hearth entity cloner shall clone each component with the clone behaviour override set on the cloner for that component, or else the clone behaviour of the component, where ignore skips it, a custom behaviour runs its clone function and default runs the default clone function of the cloner.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:622` (behaviour); type or entry point `bevy_ecs/src/component/clone.rs:11`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** components with ignore, custom and default clone behaviour, and a cloner override that sets a custom function for the default one
- **WHEN** an entity holding all three is cloned
- **THEN** the ignored one is absent, the custom one holds the custom result and the overridden one holds the override result

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the default function to ignored components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-144 fails

Bevy tests used as scenario evidence: `clone_entity_with_dynamic_components`.

### Requirement: HEA-145 Move components

When components are moved from a source entity to a target entity, the Hearth entity cloner shall insert the moved components on the target and remove them from the source, leaving components whose clone behaviour is ignore on the source.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:696` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:2305`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A and B and an empty target
- **WHEN** A is moved
- **THEN** the target holds A and the source holds only B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves A on the source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-145 fails

Bevy tests used as scenario evidence: `move_without_clone`, `move_with_remove_hook`, `move_relationship`, `move_hierarchy`, `move_relationship_with_data`, `entity_world_mut_clone_and_move_components`, `entity_world_mut_clone_with_move_and_require`.

### Requirement: HEA-146 Linked cloning of hierarchies

Where linked cloning is enabled, the Hearth entity cloner shall recursively clone every entity related to the source through a linked-spawn relationship target and point the cloned relationships at the clones, leaving the original relationships unchanged.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:377` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:291`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with two children, one of which has a child
- **WHEN** the parent is cloned with linked cloning
- **THEN** the clone has two new children that point at the clone, the first new child has one new child, and the original parent still lists only its original children

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that points the cloned children at the source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-146 fails

Bevy tests used as scenario evidence: `recursive_clone`, `clone_linked_relationship_with_data`, `move_linked_relationship_with_data`.

### Requirement: HEA-147 Cloning relationship components without linking

When an entity is cloned without moving and the relationship is not linked-spawn or linked cloning is off, the Hearth entity cloner shall register a cloned relationship source with its original target and give a cloned relationship target an empty source collection while copying its other data.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:372` (behaviour); type or entry point `bevy_ecs/src/relationship/mod.rs:150`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source entity S related to target T, where the target component of T carries extra data
- **WHEN** S is cloned and then T is cloned
- **THEN** the clone of S points at T and T lists S and that clone, while the clone of T holds the extra data with an empty source list and S still points at T

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that copies the source list of T into its clone
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-147 fails

Bevy tests used as scenario evidence: `clone_relationship_with_data`.

### Requirement: HEA-148 Deferred clone work

When a clone function queues a deferred operation, the Hearth entity cloner shall run that operation with full world access and the entity mapper after the clone functions of the entity complete and before the clone call returns.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:688` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:299`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component whose clone function queues a deferred insert of A(10) on the mapped target
- **WHEN** an entity holding the component and B(1) is moved
- **THEN** the target holds A(10) and B(1) after the clone call returns and the source holds neither

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops deferred operations
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-148 fails

Bevy tests used as scenario evidence: `move_with_deferred`.

### Requirement: HEA-149 Reflection-based cloning

Where reflection is enabled, when a component with default clone behaviour is cloned with the global default clone function, the Hearth entity cloner shall copy it through reflection, trying reflect clone, then from-reflect, then default plus apply, then deferred from-world plus apply.

Source: Bevy v0.20.1 `bevy_ecs/src/component/clone.rs:98` (behaviour); type or entry point `bevy_ecs/src/component/clone.rs:36`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered reflected component with default clone behaviour whose reflect clone succeeds, and a registered component with no from-reflect or default data whose reflect clone fails but which has from-world data
- **WHEN** an entity holding each is cloned
- **THEN** each clone holds an equal copy and the second was built through its from-world constructor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips reflected components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-149 fails

Bevy tests used as scenario evidence: `clone_entity_using_reflect`, `clone_entity_using_reflect_all_paths`, `clone_entity_specialization`, `clone_with_reflect_from_world`.

### Requirement: HEA-150 Components that reflection cannot clone

If the reflection clone function finds no type registry, no matching reflect-from-pointer data, no way to build the component, or a from-world source value that cannot be converted to a dynamic value, then the Hearth entity cloner shall skip that component without panicking and complete the clone of the other components.

Source: Bevy v0.20.1 `bevy_ecs/src/component/clone.rs:86` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:64`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component A that is not reflected, a reflected component B with no from-reflect, default or from-world data whose reflect clone fails, and component C
- **WHEN** an entity holding all three is cloned with the reflection clone function for A and B
- **THEN** the clone holds C, lacks A and B, and no error is raised

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that aborts the whole clone
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-150 fails

Bevy tests used as scenario evidence: `read_source_component_reflect_should_return_none_on_invalid_reflect_from_ptr`, `clone_entity_using_reflect_should_skip_without_panic`.

### Requirement: HEA-151 Mapped clone targets

When an entity is cloned with an entity mapper, the Hearth entity cloner shall clone into the entity that the mapper returns for the source, constructing an allocated but unspawned target first, and return that entity.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:577` (behaviour); type or entry point `bevy_ecs/src/entity/clone_entities.rs:513`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity map that maps source S to an existing entity T
- **WHEN** S is cloned through the map
- **THEN** T receives the components of S and the call returns T

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns a fresh target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-151 fails

### Requirement: HEA-152 Entity mapping in components

When the entities of a value are mapped, the Hearth entity mapper shall replace each entity held in a field marked as an entity field, including entities inside optional values and collections, with the result of the mapper for that entity and leave unmarked fields unchanged.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/map_entities.rs:62` (behaviour); type or entry point `bevy_ecs/src/entity/map_entities.rs:54`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component with a marked entity field E, a marked list field with E and F, and an unmarked entity field G, and a map from E to X, F to Y and G to Z
- **WHEN** the component entities are mapped
- **THEN** the marked field reads X, the list reads X, Y and the unmarked field still reads G

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves list fields unmapped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-152 fails

Bevy tests used as scenario evidence: `map_struct_entities`, `map_enum_entities`.

### Requirement: HEA-153 Scene entity mapper reservations

When a scene entity mapper finishes, the Hearth scene entity mapper shall free its base index with the generation advanced past every identifier it reserved for unmapped entities so that none of the reserved identifiers aliases a later entity.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/map_entities.rs:352` (behaviour); type or entry point `bevy_ecs/src/entity/map_entities.rs:368`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a scene mapper that reserved identifiers for two unmapped entities
- **WHEN** the mapper finishes and an entity is spawned at the freed index
- **THEN** the spawned entity has a later generation than every reserved identifier

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that frees the reserved identifiers with their old generation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-153 fails

Bevy tests used as scenario evidence: `world_scope_reserves_generations`, `entity_mapper`.
