# Hearth code generation for derive annotations

## ADDED Requirements

### Requirement: HEA-170 Component code generation

Where a type carries a component annotation, the Hearth code generator shall emit a component implementation with the declared storage type, table by default, lifecycle hooks, required components, immutability, relationships, clone behaviour, entity mapping and summary tick.

Source: Bevy v0.20.1 `bevy_ecs/macro_logic/src/component.rs:182` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:876`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type annotated as a sparse-set immutable component requiring B with an on_add hook, and a second type with a plain component annotation
- **WHEN** the generator runs and both types are registered
- **THEN** the first registered component info has sparse-set storage, is immutable, requires B and runs the on_add hook, and the second has table storage and is mutable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the storage annotation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-170 fails

### Requirement: HEA-171 Invalid component annotations

If a component annotation names an unsupported attribute, an invalid storage type, a duplicate required component, summary ticks together with sparse-set storage whether declared or taken as the resource default, or a clone behaviour on a relationship target, then the Hearth code generator shall reject the type with a compile error.

Source: Bevy v0.20.1 `bevy_ecs/macro_logic/src/component.rs:89` (behaviour); type or entry point `bevy_ecs/macro_logic/src/component.rs:60`.
Deviation from Bevy v0.20.1: Bevy rejects summary ticks only with an explicitly declared sparse-set storage, so a resource (default sparse-set storage) with summary ticks compiles and then panics when it is registered, contradicting the documented rule that sparse-set components must not have summary ticks; Hearth rejects it at generation, citing bevy_ecs/macro_logic/src/component.rs:169, bevy_ecs/src/component/info.rs:266 and bevy_ecs/src/component/mod.rs:687.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a component annotation with storage set to Heap, a second annotation that requires B twice, and a resource annotation with summary ticks
- **WHEN** the generator runs on each
- **THEN** the first fails with an error that names Heap and the valid storage types Table and SparseSet, the second fails with a duplicate required component error, and the third fails with a summary tick storage error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that silently defaults to table storage
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-171 fails

### Requirement: HEA-172 Bundle code generation

Where a type carries a bundle annotation, the Hearth code generator shall emit a bundle implementation whose components are those of its fields in declaration order, skipping fields marked as ignored, which are set to their default value on a rebuild from components.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:120` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:59`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a bundle type with fields A and B and a field C marked as ignored
- **WHEN** the generator runs and the bundle is spawned
- **THEN** the entity holds A and B with the field values and does not hold C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the last field
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-172 fails

Bevy tests used as scenario evidence: `bundle_derive`.

### Requirement: HEA-173 Resource code generation

Where a type carries a resource annotation, the Hearth code generator shall emit a resource implementation backed by a sparse-set component that carries the declared hooks, immutability and required components and also requires the resource marker.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/resource.rs:7` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:614`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a resource type annotated with a required component B, and an immutable resource type with an on_add hook
- **WHEN** the generator runs and each resource is inserted
- **THEN** the first resource entity holds B, and the on_add hook of the second has run and the resource is readable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the required components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-173 fails

Bevy tests used as scenario evidence: `derive_resource_component_features`, `derive_resource_require_features`.

### Requirement: HEA-174 Event code generation

Where a type carries an event or entity-event annotation, the Hearth code generator shall emit an event whose target is the first field in declaration order that is named entity or marked as event target, or for a tuple struct its sole field or else its first marked field, with the propagation traversal, by default the parent relationship, and auto propagation setting.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/event.rs:61` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:579`.
Known Bevy quirk: for a named struct the target is whichever comes first of a field named entity and a field marked event_target, not the marked field by priority, bevy_ecs/macros/src/event.rs:177.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity event annotated with auto propagation and no traversal, and an entity event annotated with both a trigger and propagation
- **WHEN** the generator runs and the first event is triggered on a child
- **THEN** the parent observer runs as well, and generation of the second event fails with an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the auto propagation setting
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-174 fails

### Requirement: HEA-175 Message code generation

Where a type carries a message annotation, the Hearth code generator shall emit a message implementation for the type.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/message.rs:6` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:587`.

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

Where a type carries a query-data or query-filter annotation, the Hearth code generator shall emit a query whose item holds each field fetched by that field query, rejecting mutable fields on a type not marked mutable, or a filter that matches exactly the entities that every field filter matches.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/query_data.rs:126` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:504`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a query-data type with fields for A and optional B, and a query-filter type with fields With A and Without B
- **WHEN** a query of the data type iterates entities with A, and with A and B, and the filter runs on the same entities
- **THEN** each item holds A and the optional B as present or absent, and the filter matches only the entity without B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats the optional field as required
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-176 fails

### Requirement: HEA-177 System parameter code generation

Where a type carries a system-parameter annotation, the Hearth code generator shall emit a system parameter whose access is the union of the accesses of its fields and whose validation fails with the name of the first field in declaration order that fails validation and with that field's own message or its declared validation-message override.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:482` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:248`.
Access: the generated access initialisation delegates to the field tuple, bevy_ecs/macros/src/lib.rs:454; validation messages are chosen at bevy_ecs/macros/src/lib.rs:271.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a system parameter type with a resource field and a query field
- **WHEN** a system using the parameter is initialised, and then run while the resource is missing
- **THEN** the declared access contains the resource and the query access, and the validation error names the resource field

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that declares only the first field access
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-177 fails

### Requirement: HEA-178 Label code generation

Where a struct or enum carries a schedule-label, system-set or app-label annotation, the Hearth code generator shall emit a label implementation whose labels compare equal for equal type and value, unequal otherwise, and hash by value and type.

Source: Bevy v0.20.1 `bevy_ecs/src/label.rs:29` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:522`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two label enum values A and B of one type and value A of another type
- **WHEN** the labels are compared and hashed
- **THEN** only equal values of the same type compare equal, and values A of the two types hash differently

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that compares labels by variant name only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-178 fails

### Requirement: HEA-179 From-world code generation

Where a struct or an enum variant carries a from-world annotation, the Hearth code generator shall emit a constructor that builds each field of the struct or of the first marked variant from the world, and reject an enum with no marked variant.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:931` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:895`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type with a field whose from-world constructor reads resource R, and an enum with no variant marked as from-world
- **WHEN** the generated constructor runs, and the generator runs on the enum
- **THEN** the field holds the value derived from R, and generation for the enum fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses default values for the fields
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-179 fails

### Requirement: HEA-180 From-template code generation

Where a type carries a from-template annotation, the Hearth code generator shall emit a template whose build produces the type by building the template of each field and fails with the first field build error.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/template.rs:311` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:956`.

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

Source: Bevy v0.20.1 `bevy_ecs/macro_logic/src/map_entities.rs:13` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:220`.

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

Where a type carries a settings-group annotation, the Hearth code generator shall emit a settings group whose group name defaults to the snake-case form of the type name and whose key name defaults to the same snake-case form for an enum or a tuple or unit struct and is absent for a struct with named fields.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:714` (behaviour); type or entry point `bevy_ecs/macros/src/lib.rs:671`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an enum settings type named VSyncMode without name overrides, and a struct settings type named WindowSettings with named fields
- **WHEN** the generator runs
- **THEN** the enum group name is v_sync_mode and its key name is v_sync_mode, and the struct group name is window_settings with no key name

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the names in Pascal case
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-182 fails

Bevy tests used as scenario evidence: `test_pascal_to_snake_case`.

### Requirement: HEA-183 Deref code generation

Where a struct carries a deref annotation, the Hearth code generator shall emit read and write accessors that forward to its only field or to the one field marked as deref target, and reject field-less structs, non-structs and multi-field structs without exactly one marked field.

Source: Bevy v0.20.1 `bevy_derive/src/derefs.rs:53` (behaviour); type or entry point `bevy_derive/src/lib.rs:100`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a wrapper type around an integer, and a two-field struct with no marked field
- **WHEN** the wrapper is read and written through the generated accessors, and the generator runs on the two-field struct
- **THEN** the wrapped integer changes as written, and generation for the two-field struct fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that forwards to a copy of the field
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-183 fails

### Requirement: HEA-184 Enum variant metadata

Where an enum carries an enum-variant-metadata annotation, the Hearth code generator shall emit functions that return the index and the name of the variant of a value.

Source: Bevy v0.20.1 `bevy_derive/src/enum_variant_meta.rs:5` (behaviour); type or entry point `bevy_derive/src/lib.rs:221`.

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

Where a function carries the main-entry annotation, the Hearth code generator shall reject the annotation on a function not named main and keep a function named main unchanged as the program entry point.

Source: Bevy v0.20.1 `bevy_derive/src/bevy_main.rs:5` (behaviour); type or entry point `bevy_derive/src/lib.rs:194`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an application function named main marked as main entry, and a function named start marked as main entry
- **WHEN** the program is built for native and for wasm-gc, and the generator runs on start
- **THEN** each build starts by calling main, and generation for start fails with an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts the annotation on a function not named main
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-185 fails

### Requirement: HEA-240 Settings group rejects unsupported attributes

If a settings-group annotation names an attribute other than group, key and file, or gives one of them a value that is not a string literal, then the Hearth code generator shall reject the type with a compile error that names the attribute.

Source: Bevy v0.20.1 `bevy_ecs/macros/src/lib.rs:705` (behaviour: the unsupported-attribute error); type or entry point `bevy_ecs/macros/src/lib.rs:671`.
Deviation from Bevy v0.20.1: Bevy builds the unsupported-attribute error and then discards it with `.ok()`, so the attribute is ignored and any overrides parsed before it stay set, which contradicts the error the code itself raises (ruling Q5-rule), citing `bevy_ecs/macros/src/lib.rs:708`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a settings type annotated with group set to my_group and an attribute colour set to blue, and a second settings type whose file attribute is the number 3
- **WHEN** the generator runs on each type
- **THEN** the first fails with an error that names colour, the second fails with an error that names file, and no settings group is emitted for either

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the unsupported attribute and emits the settings group
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-240 fails
