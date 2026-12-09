# Hearth code generation for derive annotations

## ADDED Requirements

### Requirement: HEA-170 Component code generation

Where a type carries a component annotation, the Hearth code generator shall emit a component implementation with the declared storage type, hooks, required components, mutability, relationship settings and clone behaviour.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:876`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type annotated as a sparse-set immutable component requiring B with an on_add hook
- **WHEN** the generator runs and the type is registered
- **THEN** the registered component info matches each annotation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the storage annotation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-170 fails

### Requirement: HEA-171 Invalid component annotations

If a component annotation names an unknown attribute or an unknown storage type, then the Hearth code generator shall reject the annotation with an error that names the attribute.

Source: Bevy v0.20.1 `bevy_ecs/macro_logic/src/component.rs:60`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component annotation with storage set to Heap
- **WHEN** the generator runs
- **THEN** it fails with an error that names the storage attribute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that silently defaults to table storage
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-171 fails

### Requirement: HEA-172 Bundle code generation

Where a type carries a bundle annotation, the Hearth code generator shall emit a bundle implementation whose components are the fields of the type in declaration order.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:59`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a bundle type with fields A and B
- **WHEN** the generator runs and the bundle is spawned
- **THEN** the entity holds A and B with the field values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the last field
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-172 fails

Bevy tests used as scenario evidence: `bundle_derive`.

### Requirement: HEA-173 Resource code generation

Where a type carries a resource annotation, the Hearth code generator shall emit a resource implementation with the declared required components.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:614`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a resource type annotated with a required component B
- **WHEN** the generator runs and the resource is inserted
- **THEN** the resource entity holds B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the required components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-173 fails

Bevy tests used as scenario evidence: `derive_resource_component_features`, `derive_resource_require_features`.

### Requirement: HEA-174 Event code generation

Where a type carries an event or entity-event annotation, the Hearth code generator shall emit an event implementation with the declared target field, propagation traversal and auto propagation setting.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:579`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity event annotated with auto propagation along the parent relationship
- **WHEN** the generator runs and the event is triggered on a child
- **THEN** the parent observer runs as well

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the auto propagation setting
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-174 fails

### Requirement: HEA-175 Message code generation

Where a type carries a message annotation, the Hearth code generator shall emit a message implementation for the type.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:587`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a message type M
- **WHEN** the generator runs and M is written and read
- **THEN** the reader reads M

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits no message implementation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-175 fails

### Requirement: HEA-176 Query data and filter code generation

Where a type carries a query-data or query-filter annotation, the Hearth code generator shall emit a query implementation whose items and filters are the fields of the type.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:504`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a query-data type with fields for A and optional B
- **WHEN** a query of that type iterates entities with A, and with A and B
- **THEN** each item holds A and the optional B as present or absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats the optional field as required
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-176 fails

### Requirement: HEA-177 System parameter code generation

Where a type carries a system-parameter annotation, the Hearth code generator shall emit a system parameter whose access is the union of the accesses of its fields.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:248`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a system parameter type with a resource field and a query field
- **WHEN** a system using the parameter is initialised
- **THEN** the declared access contains the resource and the query access

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that declares only the first field access
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-177 fails

### Requirement: HEA-178 Label code generation

Where a type carries a schedule-label, system-set or app-label annotation, the Hearth code generator shall emit a label implementation that compares and hashes labels by type and value.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:522`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two label enum values A and B of one type and value A of another type
- **WHEN** the labels are compared
- **THEN** only equal values of the same type compare equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that compares labels by variant name only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-178 fails

### Requirement: HEA-179 From-world code generation

Where a type carries a from-world annotation, the Hearth code generator shall emit a constructor that builds each field from the world.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:895`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type with a field whose from-world constructor reads resource R
- **WHEN** the generated constructor runs
- **THEN** the field holds the value derived from R

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses default values for the fields
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-179 fails

### Requirement: HEA-180 From-template code generation

Where a type carries a from-template annotation, the Hearth code generator shall emit a template whose build produces the type from the templates of its fields.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:956`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type with an entity-reference field
- **WHEN** the generated template is built in a scene context
- **THEN** the field holds the resolved entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the field at its default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-180 fails

### Requirement: HEA-181 Map-entities code generation

Where a type carries a map-entities annotation, the Hearth code generator shall emit an entity mapping that maps every field marked as an entity field, including fields inside enum variants.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:220`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a struct and an enum with marked entity fields
- **WHEN** their entities are mapped
- **THEN** every marked field holds the mapped entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips enum variants
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-181 fails

Bevy tests used as scenario evidence: `map_struct_entities`, `map_enum_entities`.

### Requirement: HEA-182 Settings group code generation

Where a type carries a settings-group annotation, the Hearth code generator shall emit a settings group whose group name defaults to the snake-case form of the type name and whose key name, for an enum or a tuple or unit struct, defaults to the same snake-case form.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:740`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an enum settings type named VSyncMode without name overrides
- **WHEN** the generator runs
- **THEN** the group name is v_sync_mode and the key name is v_sync_mode

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the names in Pascal case
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-182 fails

Bevy tests used as scenario evidence: `test_pascal_to_snake_case`.

### Requirement: HEA-183 Deref code generation

Where a single-field wrapper type carries a deref annotation, the Hearth code generator shall emit read and write accessors that forward to the wrapped field.

Source: Bevy v0.20.1 `bevy_derive/src/lib.rs:100`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a wrapper type around an integer
- **WHEN** the wrapper is read and written through the generated accessors
- **THEN** the wrapped integer changes as written

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that forwards to a copy of the field
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-183 fails

### Requirement: HEA-184 Enum variant metadata

Where an enum carries an enum-variant-metadata annotation, the Hearth code generator shall emit functions that return the index and the name of the variant of a value.

Source: Bevy v0.20.1 `bevy_derive/src/lib.rs:221`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an enum with variants Alpha and Beta
- **WHEN** the index and name of Beta are read
- **THEN** the index is 1 and the name is Beta

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that numbers variants from 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-184 fails

### Requirement: HEA-185 Application entry point

Where a function carries the main-entry annotation, the Hearth code generator shall emit the entry point of the target platform that calls the function.

Source: Bevy v0.20.1 `bevy_derive/src/lib.rs:194`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an application function marked as main entry
- **WHEN** the program is built for native and for wasm-gc
- **THEN** each build starts by calling the marked function

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits no entry point for wasm-gc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-185 fails
