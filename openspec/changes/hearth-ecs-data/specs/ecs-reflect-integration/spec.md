# Hearth ECS reflection integration

## ADDED Requirements

### Requirement: HEA-158 Reflected component operations

Where reflection is enabled, the Hearth reflected component data shall insert, apply, remove, take, test for, read and copy a registered component on an entity through reflected values.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/component.rs:146` (behaviour); type or entry point `bevy_ecs/src/reflect/component.rs:81`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type registry holding A and an entity without A
- **WHEN** A is inserted, applied with a patch, read, copied to another entity and taken through reflection
- **THEN** each step gives the same result as the typed call

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the patch to a copy instead of the stored value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-158 fails

### Requirement: HEA-159 Reflected apply with entity mapping

Where reflection is enabled, when a reflected component is applied or inserted with an entity mapper, the Hearth reflected component data shall map the entity fields of the value before it stores the value.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/component.rs:178`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a reflected component with an entity field E and a mapper from E to X
- **WHEN** the value is applied with the mapper
- **THEN** the stored component holds X

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores E unmapped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-159 fails

### Requirement: HEA-160 Reflected bundle operations

Where reflection is enabled, the Hearth reflected bundle data shall insert, apply, remove and take a registered bundle on an entity through reflected values.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/bundle.rs:60` (behaviour); type or entry point `bevy_ecs/src/reflect/bundle.rs:29`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered bundle of A and B
- **WHEN** the bundle is inserted and then taken through reflection
- **THEN** the entity holds A and B after the insert and neither after the take

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inserts only the first field
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-160 fails

### Requirement: HEA-161 Reflected resources

Where reflection is enabled, the Hearth world shall insert a reflected resource value and read it back as the registered resource type.

Source: Bevy v0.20.1 `bevy_ecs/src/world/reflect.rs:197`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered resource type R
- **WHEN** a reflected R value is inserted
- **THEN** the typed read of R returns the value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the value under a different type
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-161 fails

### Requirement: HEA-162 Reflected entity commands

Where reflection is enabled, the Hearth reflected entity commands shall insert, remove and take reflected components and bundles through the default type registry or a given registry.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/entity_commands.rs:222` (behaviour); type or entry point `bevy_ecs/src/reflect/entity_commands.rs:12`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity and a reflected component value A
- **WHEN** commands insert A, take A and remove a reflected bundle
- **THEN** after the commands apply the entity state matches the typed commands

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the given registry
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-162 fails

Bevy tests used as scenario evidence: `insert_reflected`, `insert_reflected_with_registry`, `remove_reflected`, `remove_reflected_with_registry`, `insert_reflect_bundle`, `insert_reflect_bundle_with_registry`, `remove_reflected_bundle`, `remove_reflected_bundle_with_registry`.

### Requirement: HEA-163 Reflected events and messages

Where reflection is enabled, the Hearth reflected event data shall trigger a registered event from a reflected value.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/event.rs:59` (behaviour); type or entry point `bevy_ecs/src/reflect/event.rs:23`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an observer of event V
- **WHEN** a reflected V is triggered
- **THEN** the observer runs once with V

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that triggers a default value instead of the reflected one
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-163 fails

### Requirement: HEA-164 Reflected messages

Where reflection is enabled, the Hearth reflected message data shall write a registered message from a reflected value.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/message.rs:48` (behaviour); type or entry point `bevy_ecs/src/reflect/message.rs:16`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a reader of message M
- **WHEN** a reflected M is written
- **THEN** the reader reads M

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes a default message
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-164 fails

### Requirement: HEA-165 Reflected from-world construction

Where reflection is enabled, the Hearth reflected from-world data shall build a value of a registered type from the world.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/from_world.rs:34` (behaviour); type or entry point `bevy_ecs/src/reflect/from_world.rs:19`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered type whose from-world constructor reads resource R
- **WHEN** the value is built through reflection
- **THEN** the value matches the typed from-world result

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the default value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-165 fails

### Requirement: HEA-166 Reflected entity mapping

Where reflection is enabled, the Hearth reflected map-entities data shall map the entity fields of a reflected value.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/map_entities.rs:23` (behaviour); type or entry point `bevy_ecs/src/reflect/map_entities.rs:14`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a reflected value with entity field E and a map from E to X
- **WHEN** the value is mapped through reflection
- **THEN** the field reads X

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the field unmapped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-166 fails

### Requirement: HEA-167 Application registries

Where reflection is enabled, the Hearth application type registry shall list every type registered through derivation from the moment the registry exists.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/mod.rs:59` (behaviour); type or entry point `bevy_ecs/src/reflect/mod.rs:36`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type registered through derivation
- **WHEN** the application type registry is created
- **THEN** the registry lists the type

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits derived types
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-167 fails

### Requirement: HEA-168 Building values from reflection with fallbacks

Where reflection is enabled, when a value is built from reflected data, the Hearth reflection helper shall use the from-reflect constructor of the type, then its default constructor, then its from-world constructor, in that order of availability.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/mod.rs:108`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type with only a default constructor and a type with only a from-world constructor
- **WHEN** each is built from reflected data
- **THEN** the first uses the default constructor and the second the from-world constructor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that fails when the from-reflect constructor is missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-168 fails

### Requirement: HEA-169 Reflected component reads

If a reflected component read names a type that is not registered or a component that the entity lacks, then the Hearth world shall return a reflected-read error that names the cause.

Source: Bevy v0.20.1 `bevy_ecs/src/world/reflect.rs:69` (behaviour); type or entry point `bevy_ecs/src/world/reflect.rs:212`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with A, an unregistered type U and a registered type B that the entity lacks
- **WHEN** A, U and B are read through reflection
- **THEN** A is returned, U gives a not-registered error and B gives a missing-component error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns no error kind for the missing component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-169 fails

Bevy tests used as scenario evidence: `get_component_as_reflect`, `get_component_as_mut_reflect`.
