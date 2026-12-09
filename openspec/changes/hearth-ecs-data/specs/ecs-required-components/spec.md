# Hearth ECS required components

## ADDED Requirements

### Requirement: HEA-043 Required components do not overwrite

When a component that requires another component is inserted on an entity that already holds the required component, the Hearth world shall keep the existing value of the required component.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/insert.rs:585` (behaviour); type or entry point `bevy_ecs/src/component/required.rs:120`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity holding B with value 5, and A that requires B with default 0
- **WHEN** A is inserted
- **THEN** B keeps value 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes the default value of B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-043 fails

Bevy tests used as scenario evidence: `required_components_spawn_then_insert_no_overwrite`.

### Requirement: HEA-044 Runtime required components

When a required component is registered at runtime for a component, the Hearth world shall insert the required component on later inserts of that component and of every component that requires that component.

Source: Bevy v0.20.1 `bevy_ecs/src/component/required.rs:361` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:411`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** components X requiring A, and A, B without static requirements
- **WHEN** B is registered at runtime as required by A and X is spawned
- **THEN** the entity holds X, A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that registers the requirement only for A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-044 fails

Bevy tests used as scenario evidence: `generic_required_components`, `required_components_spawn_nonexistent_hooks`, `dynamic_required_components`, `runtime_required_components`, `runtime_required_components_propagate_up`, `runtime_required_components_propagate_up_even_more`, `regression_19333`, `runtime_required_components_propagate_metadata_alternate`, `runtime_required_components_propagate_metadata_chain`.

### Requirement: HEA-045 Invalid runtime registration

If a runtime required-component registration repeats a direct requirement already registered or names a requiring component that already appears in an archetype, then the Hearth world shall return a required-components error and change no requirement.

Source: Bevy v0.20.1 `bevy_ecs/src/world/mod.rs:580` and `bevy_ecs/src/component/required.rs:389` (behaviour); type or entry point `bevy_ecs/src/component/required.rs:526`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** A already directly requires B, and C is already stored on an entity
- **WHEN** the pair A to B and the pair C to D are registered at runtime
- **THEN** both calls return errors and the requirements of A and C are unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts the duplicate pair
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-045 fails

Bevy tests used as scenario evidence: `runtime_required_components_existing_archetype`, `runtime_required_components_fail_with_duplicate`.

### Requirement: HEA-046 Direct then depth-first requirement wins

When two or more requirement paths supply the same required component, the Hearth world shall prefer the constructor declared directly by the requiring component and otherwise use the one reached first in depth-first declaration order of bundle components and requirements.

Source: Bevy v0.20.1 `bevy_ecs/src/component/required.rs:269` (behaviour); type or entry point `bevy_ecs/src/bundle/info.rs:121`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** X requires Y and Z(1), Y requires Z(2), Root requires Left then Right, Left requires LeftLeft, LeftLeft requires W(0) and Right requires W(1)
- **WHEN** X is spawned and Root is spawned
- **THEN** the X entity holds Z(1) and the Root entity holds W(0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the constructor from the shortest path
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-046 fails

Bevy tests used as scenario evidence: `runtime_required_components_override_1`, `runtime_required_components_override_2`, `runtime_required_components_deep_require_does_not_override_shallow_require`, `runtime_required_components_deep_require_does_not_override_shallow_require_deep_subtree_after_shallow`, `required_components_bundle_priority`, `required_components_depth_first_2v1`, `required_components_depth_first_3v1`, `runtime_required_components_depth_first_2v1`.

### Requirement: HEA-047 Requirement cycles

If a required-component registration would make a component require itself directly or through other components, then the Hearth component registry shall reject the registration.

Source: Bevy v0.20.1 `bevy_ecs/src/component/required.rs:376` (behaviour); type or entry point `bevy_ecs/src/component/required.rs:538`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** A declares that it requires B, and B requires C through a runtime registration
- **WHEN** C is registered at runtime as requiring A
- **THEN** the registration returns a cyclic-requirement error and a spawn of A still yields A, B and C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that loops forever while it resolves the requirements
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-047 fails

Bevy tests used as scenario evidence: `required_components_recursion_errors`, `required_components_self_errors`, `runtime_required_components_cyclic`.

### Requirement: HEA-048 Direct and transitive requirements

The Hearth component registry shall report both the direct and the transitive required components of a component.

Source: Bevy v0.20.1 `bevy_ecs/src/component/required.rs:307`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** A requires B and B requires C
- **WHEN** the direct and the transitive required ids of A are read
- **THEN** the direct ids are B and the transitive ids are B and C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports only direct ids for both reads
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-048 fails

### Requirement: HEA-049 Remove with requirements

When a bundle is removed together with its requirements, the Hearth world shall remove those bundle components and transitively required components that the entity holds and keep every other component.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1387` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/world_mut.rs:1378`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A, B, C and an unrelated D where A requires B and B requires C
- **WHEN** A is removed with its requirements
- **THEN** the entity holds none of A, B and C and still holds D

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that removes only A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-049 fails

Bevy tests used as scenario evidence: `remove_component_and_its_runtime_required_components`, `remove_component_and_its_required_components`, `remove_bundle_and_his_required_components`.
