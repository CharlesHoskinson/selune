# Hearth ECS reflection integration

## ADDED Requirements

### Requirement: HEA-158 Reflected component operations

Where reflection is enabled, the Hearth reflected component data shall insert, apply, remove, take, test for, read and copy a registered component on an entity through reflected values, with apply panicking on an entity that lacks the component or on an immutable component, mutable reads panicking on an immutable component and copy panicking on a source that lacks the component.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/component.rs:314` (behaviour); type or entry point `bevy_ecs/src/reflect/component.rs:81`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type registry holding A and an entity without A
- **WHEN** A is inserted, applied with a patch, read, copied to another entity and taken through reflection, and then applied to an entity without A
- **THEN** each of the first steps gives the same result as the typed call and the last apply panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the patch to a copy instead of the stored value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-158 fails

### Requirement: HEA-159 Reflected apply with entity mapping

Where reflection is enabled, when a reflected component is applied or inserted with an entity mapper, the Hearth reflected component data shall apply the value to an existing mutable component or else insert a value built from it, and map the stored entity fields.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/component.rs:331` (behaviour); type or entry point `bevy_ecs/src/reflect/component.rs:178`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a reflected component with an entity field E, a mapper from E to X, one entity holding the component and one entity without it
- **WHEN** the value is applied or inserted with the mapper on both entities
- **THEN** the stored component on each entity holds X

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores E unmapped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-159 fails

### Requirement: HEA-160 Reflected bundle operations

Where reflection is enabled, the Hearth reflected bundle data shall insert, apply, remove and take a registered bundle on an entity through reflected values, with take removing nothing and returning no value for an entity that lacks any component of the bundle.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/bundle.rs:152` (behaviour); type or entry point `bevy_ecs/src/reflect/bundle.rs:29`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered bundle of A and B, and a second entity holding only A
- **WHEN** the bundle is inserted and then taken through reflection on the first entity, and taken on the second entity
- **THEN** the first entity holds A and B after the insert and neither after the take, and the second take returns no value and leaves A in place

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inserts only the first field
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-160 fails

### Requirement: HEA-161 Reflected resources

Where reflection is enabled, when a reflected resource value is inserted, the Hearth world shall store it on the existing entity of that resource, overwriting the old value, or on a newly spawned entity for a resource that has none.

Source: Bevy v0.20.1 `bevy_ecs/src/world/reflect.rs:202` (behaviour); type or entry point `bevy_ecs/src/world/reflect.rs:197`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered resource type R
- **WHEN** a reflected R(1) is inserted and then a reflected R(2) is inserted
- **THEN** the typed read of R returns R(2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the value under a different type
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-161 fails

### Requirement: HEA-162 Reflected entity commands

Where reflection is enabled, the Hearth reflected entity commands shall insert reflected components and bundles and remove them by type path through the application type registry or a given registry, panicking on insert of an unregistered type or of a type with neither component nor bundle reflection data, and ignoring unknown type paths on remove.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/entity_commands.rs:358` (behaviour); type or entry point `bevy_ecs/src/reflect/entity_commands.rs:12`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity, a reflected component value A, a reflected bundle value of A and B, and a separate registry resource holding the same types
- **WHEN** commands insert A and the bundle and then remove the bundle by type path, through the application registry and through the given registry
- **THEN** after the commands apply the entity state matches the typed commands in both cases

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the given registry
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-162 fails

Bevy tests used as scenario evidence: `insert_reflected`, `insert_reflected_with_registry`, `remove_reflected`, `remove_reflected_with_registry`, `insert_reflect_bundle`, `insert_reflect_bundle_with_registry`, `remove_reflected_bundle`, `remove_reflected_bundle_with_registry`.

### Requirement: HEA-163 Reflected event triggering and observers

Where reflection is enabled, the Hearth reflected event data shall trigger a registered event built from a reflected value with the default trigger, and create observers that receive the event as a reflected value.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/event.rs:131` (behaviour); type or entry point `bevy_ecs/src/reflect/event.rs:23`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an observer of event V created through the reflected event data
- **WHEN** a reflected V is triggered
- **THEN** the observer runs once and receives V as a reflected value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that triggers a default value instead of the reflected one
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-163 fails

### Requirement: HEA-164 Reflected messages

Where reflection is enabled, the Hearth reflected message data shall write a message of a registered type built from a reflected value into the message buffer of that type, and for a world without a buffer for that type drop the message and log an error.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/message.rs:103` (behaviour); type or entry point `bevy_ecs/src/reflect/message.rs:16`.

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

Where reflection is enabled, the Hearth reflected from-world data shall build a value of a registered type with its from-world constructor.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/from_world.rs:84` (behaviour); type or entry point `bevy_ecs/src/reflect/from_world.rs:19`.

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

Where reflection is enabled, the Hearth reflected map-entities data shall map the entity fields of a reflected value in place, and panic on a value of another type.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/map_entities.rs:31` (behaviour); type or entry point `bevy_ecs/src/reflect/map_entities.rs:14`.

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

Where automatic reflection registration is enabled, when an application type registry is created with derived types, the Hearth application type registry shall register every non-generic type that derives reflection together with its type dependencies.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/mod.rs:61` (behaviour); type or entry point `bevy_ecs/src/reflect/mod.rs:36`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a non-generic type with an i32 field and a generic type, both deriving reflection, and automatic registration enabled
- **WHEN** the application type registry is created with derived types
- **THEN** the registry lists the non-generic type and i32 but not the generic type, while a default-created registry lists neither derived type

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits derived types
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-167 fails

### Requirement: HEA-168 Building values from reflection with fallbacks

Where reflection is enabled, when a value is built from reflected data, the Hearth reflection helper shall use the registered from-reflect constructor of the type on success, else its default constructor plus apply, else its from-world constructor plus apply, and panic for a type with none of the three.

Source: Bevy v0.20.1 `bevy_ecs/src/reflect/mod.rs:124` (behaviour); type or entry point `bevy_ecs/src/reflect/mod.rs:108`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type with only a default constructor and a type with only a from-world constructor
- **WHEN** each is built from reflected data
- **THEN** the first uses the default constructor and the second the from-world constructor, each with the data applied

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that fails when the from-reflect constructor is missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-168 fails

### Requirement: HEA-169 Reflected component reads

If a reflected component read names a type with no component id in the world, an entity that lacks the component, a world without the application type registry, or a type without reflect-from-pointer data, then the Hearth world shall return the reflected-read error that names that cause.

Source: Bevy v0.20.1 `bevy_ecs/src/world/reflect.rs:74` (behaviour); type or entry point `bevy_ecs/src/world/reflect.rs:212`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a registered component A on one entity, an empty entity, and a component Bar that is spawned but not registered for reflection
- **WHEN** A is read on both entities and Bar is read on its entity through reflection
- **THEN** A is returned for the first entity, the empty entity gives a missing-component error and Bar gives a missing reflect-from-pointer error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns no error kind for the missing component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-169 fails

Bevy tests used as scenario evidence: `get_component_as_reflect`, `get_component_as_mut_reflect`.
