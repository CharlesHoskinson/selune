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

When a component is added to an entity that did not hold it, the Hearth world shall run the on_add hook of that component before its on_insert hook.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:189`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component with on_add and on_insert hooks that append to a log
- **WHEN** the component is inserted on a new entity
- **THEN** the log reads add then insert

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs on_insert before on_add
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-036 fails

Bevy tests used as scenario evidence: `component_hook_order_recursive`, `component_hook_order_recursive_multiple`, `with_component_activates_hooks`.

### Requirement: HEA-037 Replace runs discard before insert

When an insert replaces an existing component value, the Hearth world shall run the on_discard hook with the old value in place before it runs the on_insert hook with the new value.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:229`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity holding component A with value 1 and hooks that log the value they see
- **WHEN** A with value 2 is inserted
- **THEN** the log reads discard 1 then insert 2, and no add entry appears

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs on_insert before on_discard
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-037 fails

Bevy tests used as scenario evidence: `component_hook_order_replace`.

### Requirement: HEA-038 Remove runs discard then remove

When a component is removed from an entity, the Hearth world shall run its on_discard hook and then its on_remove hook before it drops the component value.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:240`.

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

When an entity is despawned, the Hearth world shall run the on_despawn hook of each component before the on_discard and on_remove hooks of that component.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:250`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity holding component A with all three hooks logging
- **WHEN** the entity is despawned
- **THEN** the log reads despawn, discard, remove

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips on_despawn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-039 fails

Bevy tests used as scenario evidence: `component_hook_order_spawn_despawn`, `component_hook_order_spawn_despawn_with_macro_hooks`.

### Requirement: HEA-040 Hook context

The Hearth world shall pass the entity, the component id and the relationship hook mode to every lifecycle hook.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:88`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component A with an on_insert hook that records its context
- **WHEN** A is inserted on entity E
- **THEN** the recorded context names E and the id of A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that passes the id of the first component of the bundle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-040 fails

### Requirement: HEA-041 Removed component reader

When a component is removed from an entity or the entity is despawned, the Hearth removed-components reader shall yield that entity once to each reader that reads before the second following buffer update.

Source: Bevy v0.20.1 `bevy_ecs/src/lifecycle.rs:618` (behaviour); type or entry point `bevy_ecs/src/lifecycle.rs:584`.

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
