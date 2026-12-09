# Hearth ECS component registration and metadata

## ADDED Requirements

### Requirement: HEA-024 Component registration is idempotent

When a component type is registered more than once, the Hearth component registry shall return the component id from the first registration.

Source: Bevy v0.20.1 `bevy_ecs/src/component/register.rs:180` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:328`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world without component A
- **WHEN** A is registered twice
- **THEN** both registrations return the same component id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that assigns a fresh id on each registration
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-024 fails

### Requirement: HEA-025 Component metadata

The Hearth component registry shall record for each component the storage type, mutability, clone behaviour, hooks and required components given at its registration, and a debug name that holds the type name only where the debug feature is enabled.

Source: Bevy v0.20.1 `bevy_ecs/src/component/register.rs:216` (behaviour); type or entry point `bevy_ecs/src/component/info.rs:31`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component A declared sparse-set, immutable and with an on_add hook
- **WHEN** the component info of A is read
- **THEN** it reports sparse-set storage, immutable, the declared clone behaviour and the hook, and its name is the type name of A with the debug feature enabled and a fixed placeholder text with it disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports table storage for every component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-025 fails

### Requirement: HEA-026 Runtime component descriptors

When a component is registered from a runtime descriptor, the Hearth component registry shall assign a component id that differs from every existing component id.

Source: Bevy v0.20.1 `bevy_ecs/src/component/register.rs:285` (behaviour); type or entry point `bevy_ecs/src/world/mod.rs:615`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a world with registered components
- **WHEN** two components are registered from identical runtime descriptors
- **THEN** each receives a new id and the two ids differ

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the id of an existing component with the same name
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-026 fails

Bevy tests used as scenario evidence: `custom_non_send_with_layout`.

### Requirement: HEA-027 Queued component registration

When a component is queued for registration through a shared registry view, the Hearth component registry shall return the id the component already has or reserve a new id at once, and register the component under that id no later than the next apply of queued registrations.

Source: Bevy v0.20.1 `bevy_ecs/src/component/register.rs:508` (behaviour); type or entry point `bevy_ecs/src/component/register.rs:104`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a shared view of a world registry
- **WHEN** component A is queued, then queued again, then queued registrations are applied
- **THEN** both queue calls return the same id and A is registered with that id after the apply

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that assigns a second id to the second queue call
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-027 fails

Bevy tests used as scenario evidence: `queue_register_component_toctou`.

### Requirement: HEA-028 Unknown component id

If a component id that is not registered, or is only queued for registration, is looked up, then the Hearth component registry shall return no component information.

Source: Bevy v0.20.1 `bevy_ecs/src/component/info.rs:476`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registry with 3 components
- **WHEN** component id 99 is looked up
- **THEN** the lookup returns no information, and the lookup of an id that is only queued also returns no information

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the info of the last component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-028 fails

### Requirement: HEA-029 Immutable components refuse typed mutable access

If mutable access to a component declared immutable is requested through a safe typed or component-id accessor, then the Hearth world shall reject the request.

Source: Bevy v0.20.1 `bevy_ecs/src/world/unsafe_world_cell.rs:1180` (behaviour); type or entry point `bevy_ecs/src/world/entity_access/entity_mut.rs:377`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity holding an immutable component A
- **WHEN** a typed mutable accessor and a component-id mutable accessor for A are requested
- **THEN** the typed request is rejected, the component-id request returns a component-is-immutable error, and A keeps its value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a mutable reference to A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-029 fails

### Requirement: HEA-030 Sparse-set storage

Where a component declares sparse-set storage, the Hearth world shall store its values in the sparse set of that component instead of in the archetype table.

Source: Bevy v0.20.1 `bevy_ecs/src/bundle/info.rs:293` (behaviour); type or entry point `bevy_ecs/src/component/mod.rs:763`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a sparse-set component S and a table component T on one entity
- **WHEN** the table of the entity and the sparse set of S are inspected
- **THEN** the table has a column for T and none for S, and the sparse set of S holds the entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores sparse-set components in the table
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-030 fails

### Requirement: HEA-031 Name keeps its hash current

The Hearth name component shall keep a precomputed fixed hash of its text that matches the text after creation and after every set and mutate call.

Source: Bevy v0.20.1 `bevy_platform/src/hash.rs:61` (behaviour); type or entry point `bevy_ecs/src/name.rs:96`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a name created from the text alpha
- **WHEN** the name is set to beta and then mutated to gamma
- **THEN** the precomputed hash equals the fixed hash of gamma

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the hash of alpha after set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-031 fails

Bevy tests used as scenario evidence: `test_name_hash_is_fixed`.

### Requirement: HEA-032 Name or entity display for named entities

While an entity holds a name, the Hearth name-or-entity query item shall display that name for the entity.

Source: Bevy v0.20.1 `bevy_ecs/src/name.rs:168` (behaviour); type or entry point `bevy_ecs/src/name.rs:157`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with name Bob
- **WHEN** it is displayed through the name-or-entity item
- **THEN** it shows Bob

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the identifier for named entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-032 fails

Bevy tests used as scenario evidence: `test_display_of_debug_name`.

### Requirement: HEA-033 Name or entity display for unnamed entities

While an entity holds no name, the Hearth name-or-entity query item shall display the entity identifier as its index, the letter v and its generation.

Source: Bevy v0.20.1 `bevy_ecs/src/name.rs:169` (behaviour); type or entry point `bevy_ecs/src/name.rs:157`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity 3v1 without a name
- **WHEN** it is displayed through the name-or-entity item
- **THEN** it shows 3v1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows an empty string for unnamed entities
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-033 fails

### Requirement: HEA-034 Name serialization

Where the serialize feature is enabled, the Hearth name component shall serialize to its text as a plain string and deserialize from a plain string.

Source: Bevy v0.20.1 `bevy_ecs/src/name.rs:253` (behaviour); type or entry point `bevy_ecs/src/name.rs:50`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a name with text MyName
- **WHEN** the name is serialized and deserialized
- **THEN** the serial form is the string MyName and the round trip yields an equal name

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that serializes the hash as well as the text
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-034 fails

Bevy tests used as scenario evidence: `test_serde_name`.
