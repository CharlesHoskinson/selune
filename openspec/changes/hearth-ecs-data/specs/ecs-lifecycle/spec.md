# Hearth ECS component lifecycle hooks and removal tracking

## ADDED Requirements

### Requirement: HEA-035 Duplicate hook registration

If a lifecycle hook is registered for a component that already has a hook of that kind, then the Hearth component hooks shall reject the registration.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:260`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component with an on_add hook
- **WHEN** a second on_add hook is registered through the fallible call
- **THEN** the call returns no hook table and the first hook stays in place

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that replaces the first hook
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-035 fails

### Requirement: HEA-036 Add hook runs before insert hook

When a bundle adds components that the entity did not hold, the Hearth world shall run the on_add hooks of all added components before any on_insert hook of the bundle.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/insert.rs:459` (behaviour); type or entry point `bevy_ecs/src/lifecycle.rs:153`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component with on_add and on_insert hooks that append to a log
- **WHEN** the component is inserted on a new entity
- **THEN** the log reads add then insert

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs on_insert before on_add
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-036 fails

Bevy tests used as scenario evidence: `component_hook_order_insert_remove`, `component_hook_order_spawn_despawn`, `with_component_activates_hooks`.

### Requirement: HEA-037 Replace runs discard before insert

When a replacing insert overwrites a component of an entity, the Hearth world shall run the on_discard hook before the old value is overwritten and the on_insert hook after it, with no on_add hook.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/insert.rs:182` (behaviour); type or entry point `bevy_ecs/src/lifecycle.rs:229`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity holding component A with value 1 and hooks that log the value they see
- **WHEN** A with value 2 is inserted and then A with value 3 is inserted in keep mode
- **THEN** the log reads discard 1 then insert 2, no add entry appears, and the keep-mode insert adds no entry

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs on_insert before on_discard
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-037 fails

Bevy tests used as scenario evidence: `component_hook_order_replace`.

### Requirement: HEA-038 Remove runs discard then remove

When a component is removed from an entity, the Hearth world shall run its on_discard hook and then its on_remove hook before it drops the component value.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/remove.rs:185` (behaviour); type or entry point `bevy_ecs/src/lifecycle.rs:240`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity holding component A with hooks that read A
- **WHEN** A is removed
- **THEN** the log reads discard then remove and both hooks read the value of A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops A before the hooks run
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-038 fails

Bevy tests used as scenario evidence: `component_hook_order_insert_remove`.

### Requirement: HEA-039 Despawn runs the despawn hook first

When an entity is despawned, the Hearth world shall run the on_despawn hooks of all its components, then their on_discard hooks, then their on_remove hooks, before it drops the component values.

Source: Bevy v0.20.1 `bevy_ecs/src/world/entity_access/world_mut.rs:1737` (behaviour); type or entry point `bevy_ecs/src/lifecycle.rs:250`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity holding components A and B, each with on_despawn, on_discard and on_remove hooks logging
- **WHEN** the entity is despawned
- **THEN** every despawn entry precedes every discard entry, and every discard entry precedes every remove entry

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips on_despawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-039 fails

Bevy tests used as scenario evidence: `component_hook_order_spawn_despawn`, `component_hook_order_spawn_despawn_with_macro_hooks`.

### Requirement: HEA-040 Hook context

The Hearth world shall pass to every lifecycle hook the entity, the component id, the caller location where location tracking is enabled, and a relationship hook mode that is the mode of the operation for on_insert and on_discard and Run for on_add, on_remove and on_despawn.

Source: Bevy v0.20.1 `bevy_ecs/src/world/deferred_world.rs:636` (behaviour); type or entry point `bevy_ecs/src/lifecycle.rs:88`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component A with on_add and on_insert hooks that record their context
- **WHEN** A is inserted on entity E with relationship hook mode Skip
- **THEN** both contexts name E and the id of A, the on_insert context has mode Skip and the on_add context has mode Run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that passes the id of the first component of the bundle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-040 fails

### Requirement: HEA-041 Removed component reader

When a component is removed from an entity or the entity is despawned, the Hearth removed-components reader shall yield that entity once to each reader that reads before the second following buffer update.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:651` (behaviour); type or entry point `bevy_ecs/src/lifecycle.rs:584`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two removed-component readers for component A
- **WHEN** A is removed from entity E and each reader reads twice
- **THEN** each reader yields E on its first read and nothing on its second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields E only to the first reader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-041 fails

Bevy tests used as scenario evidence: `remove_tracking`.

### Requirement: HEA-042 Removed buffers age out

When the removed-component buffers are updated twice after a removal, the Hearth world shall discard the removal message.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:524`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a removal of A from E that no reader has read
- **WHEN** the removed-component buffers are updated twice and a reader reads
- **THEN** the reader yields nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps removal messages forever
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-042 fails
