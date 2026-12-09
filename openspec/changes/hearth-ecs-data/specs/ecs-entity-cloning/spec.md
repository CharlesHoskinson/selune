# Hearth ECS entity cloning and entity mapping

## ADDED Requirements

### Requirement: HEA-138 Clone every cloneable component

When an entity is cloned with the default opt-out cloner, the Hearth entity cloner shall copy every cloneable component of the source to the target.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:494`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A, B and an ignored component C
- **WHEN** the source is cloned into a new entity
- **THEN** the target holds A and B with equal values and no C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the last component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-138 fails

Bevy tests used as scenario evidence: `clone_entities`, `clone_entity_using_clone`.

### Requirement: HEA-139 Denied components

When components are denied in an opt-out cloner, the Hearth entity cloner shall skip the denied components and every component that requires a denied component.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:931`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A and B where B requires A
- **WHEN** the source is cloned with A denied
- **THEN** the target holds neither A nor B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that copies B in the first clone
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-139 fails

Bevy tests used as scenario evidence: `clone_entity_with_deny_filter`, `clone_entity_with_deny_filter_if_new`.

### Requirement: HEA-140 Denied components without required-by propagation

Where required-by propagation is disabled in an opt-out cloner, when components are denied, the Hearth entity cloner shall skip only the denied components.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:910`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A and B where B requires A
- **WHEN** the source is cloned with A denied and required-by propagation disabled
- **THEN** the target holds B and not A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that also skips B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-140 fails

Bevy tests used as scenario evidence: `clone_entity_with_deny_filter_without_required_by`.

### Requirement: HEA-141 Allowed components

When components are allowed in an opt-in cloner, the Hearth entity cloner shall copy the allowed components and the components that they require.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:988`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A, B and C where A requires B
- **WHEN** the source is cloned with A allowed
- **THEN** the target holds A and B and not C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that copies C
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-141 fails

Bevy tests used as scenario evidence: `clone_entity_with_allow_filter`, `with_and_without_required_components_include_required`, `clone_required_becoming_explicit`, `required_not_cloned_because_requiring_missing`, `clone_entity_with_required_components`, `clone_entity_with_default_required_components`, `clone_entity_with_missing_required_components`, `skipped_required_components_counter_is_reset_on_early_return`, `cloning_with_required_components_preserves_existing`.

### Requirement: HEA-142 Allowed components without required propagation

Where required-component propagation is disabled in an opt-in cloner, when components are allowed, the Hearth entity cloner shall copy only the allowed components.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:976`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A and B where A requires B
- **WHEN** the source is cloned with A allowed and propagation disabled
- **THEN** the target holds A and not B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that also copies B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-142 fails

### Requirement: HEA-143 Clone only missing components

When a component is cloned in keep mode, the Hearth entity cloner shall copy it only to a target that lacks the component.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:999`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a source with A(1) and B(1) and a target with A(2)
- **WHEN** the source is cloned to the target in keep mode
- **THEN** the target holds A(2) and B(1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that overwrites A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-143 fails

Bevy tests used as scenario evidence: `allow_and_allow_if_new_always_allows`.

### Requirement: HEA-144 Component clone behaviour

The Hearth entity cloner shall clone each component with its clone behaviour: ignore, a custom clone function, or the default function of the cloner.

Source: Bevy v0.20.1 `bevy_ecs/src/component/clone.rs:25` (behaviour); type or entry point `bevy_ecs/src/component/clone.rs:11`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** components with ignore, custom and default clone behaviour
- **WHEN** an entity holding all three is cloned
- **THEN** the ignored one is absent, the custom one holds the custom result and the default one holds a copy

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the default function to ignored components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-144 fails

Bevy tests used as scenario evidence: `clone_entity_with_dynamic_components`.

### Requirement: HEA-145 Move components

When components are moved from a source entity to a target entity, the Hearth entity cloner shall insert them on the target and remove them from the source.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:2305`.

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

Where linked cloning is enabled, the Hearth entity cloner shall clone every linked-spawn related entity of the source and point the cloned relationships at the clones.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:171`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a parent with two children
- **WHEN** the parent is cloned with linked cloning
- **THEN** the clone has two new children that point at the clone

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that points the cloned children at the source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-146 fails

Bevy tests used as scenario evidence: `recursive_clone`, `clone_linked_relationship_with_data`, `move_linked_relationship_with_data`.

### Requirement: HEA-147 Cloning a relationship source

When an entity that holds a relationship component is cloned without linked cloning, the Hearth entity cloner shall give the clone a relationship to the same target and add the clone to the target collection.

Source: Bevy v0.20.1 `bevy_ecs/src/relationship/mod.rs:372`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a child C of parent P
- **WHEN** C is cloned
- **THEN** the clone points at P and P lists C and the clone

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the clone out of the collection of P
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-147 fails

Bevy tests used as scenario evidence: `clone_relationship_with_data`.

### Requirement: HEA-148 Deferred clone work

When a clone function queues a deferred operation, the Hearth entity cloner shall run that operation with full world access after the clone functions of the entity complete.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:299`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component whose clone function queues a deferred insert of B
- **WHEN** an entity holding the component is cloned
- **THEN** the clone holds B after the clone call returns

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops deferred operations
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-148 fails

Bevy tests used as scenario evidence: `move_with_deferred`.

### Requirement: HEA-149 Reflection-based cloning

Where reflection is enabled, when a component without a clone function is cloned, the Hearth entity cloner shall copy the component through reflection.

Source: Bevy v0.20.1 `bevy_ecs/src/component/clone.rs:85`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a reflected component without a clone function
- **WHEN** an entity holding it is cloned
- **THEN** the clone holds an equal copy

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips reflected components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-149 fails

Bevy tests used as scenario evidence: `clone_entity_using_reflect`, `clone_entity_using_reflect_all_paths`, `clone_entity_specialization`, `clone_with_reflect_from_world`.

### Requirement: HEA-150 Components that reflection cannot clone

If reflection cannot clone a component that has no clone function, then the Hearth entity cloner shall skip that component and complete the clone of the other components.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:1670`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component without a clone function whose reflection data has no clone support, and component B
- **WHEN** an entity holding both is cloned
- **THEN** the clone holds B, lacks the first component, and no error is raised

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that aborts the whole clone
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-150 fails

Bevy tests used as scenario evidence: `read_source_component_reflect_should_return_none_on_invalid_reflect_from_ptr`, `clone_entity_using_reflect_should_skip_without_panic`.

### Requirement: HEA-151 Mapped clone targets

When an entity is cloned with an entity mapper, the Hearth entity cloner shall clone into the entity that the mapper chooses and record the mapping.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/clone_entities.rs:513`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity mapper that maps source S to T
- **WHEN** S is cloned through the mapper
- **THEN** T receives the components of S and the mapper maps S to T

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns a fresh target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-151 fails

### Requirement: HEA-152 Entity mapping in components

When the entities of a value are mapped, the Hearth entity mapper shall replace each entity field of the value with its mapped entity.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/map_entities.rs:389` (behaviour); type or entry point `bevy_ecs/src/entity/map_entities.rs:54`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component with an entity field E and a list field with E and F, and a map from E to X and F to Y
- **WHEN** the component entities are mapped
- **THEN** the fields read X and the list reads X, Y

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves list fields unmapped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-152 fails

Bevy tests used as scenario evidence: `entity_mapper`.

### Requirement: HEA-153 Scene entity mapper reservations

When a scene entity mapper finishes, the Hearth scene entity mapper shall advance the generations of the entities it reserved so that none of the reserved identifiers aliases a later entity.

Source: Bevy v0.20.1 `bevy_ecs/src/entity/map_entities.rs:352` (behaviour); type or entry point `bevy_ecs/src/entity/map_entities.rs:331`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a scene mapper that reserved two unmapped entities
- **WHEN** the mapper finishes and two entities are spawned
- **THEN** neither spawned entity equals a reserved identifier

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that frees the reserved identifiers with their old generation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-153 fails

Bevy tests used as scenario evidence: `world_scope_reserves_generations`.
