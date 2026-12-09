# Hearth reflection: built-in reflection of primitive, collection and math types

## ADDED Requirements

### Requirement: HRF-121 Primitive scalar reflection

The Hearth reflect module shall reflect every integer, float, bool, char and string type as an opaque value with type path, equality, hash for non-float types, ordering, debug, clone, default, serialization and from reflect registered.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/primitives.rs:722`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** reflected values of i32, f32, char and String
- **WHEN** equality and from reflect are used on each
- **THEN** equal values compare equal and from reflect returns each original value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-121
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-121 fails

### Requirement: HRF-122 Float ordering with NaN

If a float value that is NaN is ordered against any float value, then the Hearth reflect module shall give no ordering.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/primitives.rs:755`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the f32 values NaN and 1.0
- **WHEN** they are ordered with reflect partial ordering
- **THEN** no ordering is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-122
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-122 fails

### Requirement: HRF-123 Static string and path reflection

The Hearth reflect module shall reflect static strings, file paths and type identities as opaque values that convert back with from reflect to equal values.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/std/mod.rs:27`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected path a/b.txt and a reflected static string hello
- **WHEN** from reflect is applied to each
- **THEN** the results equal the originals

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-123
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-123 fails

### Requirement: HRF-124 Option reflection

The Hearth reflect module shall reflect an optional value as an enum with variants None and Some holding one tuple field, with type info, apply, equality and from reflect.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/option.rs:35`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected Some(3) and a dynamic enum None
- **WHEN** the dynamic None is applied to Some(3)
- **THEN** the value is None and its type info is an enum with variants None and Some

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-124
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-124 fails

### Requirement: HRF-125 Sequence and collection reflection

The Hearth reflect module shall reflect growable sequences and double-ended queues as lists, fixed-size arrays as arrays, hash maps and ordered maps as maps and hash sets and ordered sets as sets, each with item, key and value type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/alloc/vec.rs:28`, `crates/bevy_reflect/src/impls/std/collections/hash_map.rs:31`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected Vec of i32, a HashMap from String to i32 and a BTreeMap from i32 to bool
- **WHEN** each is inspected and compared with an equal copy
- **THEN** they report list and map kinds with the right item, key and value types and compare equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-125
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-125 fails

### Requirement: HRF-126 Time type reflection

The Hearth reflect module shall reflect durations and instants as opaque values with equality, ordering, serialization of durations and from reflect.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/time.rs:31`, `crates/bevy_reflect/src/impls/bevy_platform/time.rs:13`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected duration of 1.5 seconds
- **WHEN** it is serialized and read back
- **THEN** the read duration equals 1.5 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-126
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-126 fails

### Requirement: HRF-127 Math type reflection

The Hearth reflect module shall reflect vector, quaternion and matrix types as structs with their component fields and the Euler rotation order as an enum, with serialization and deserialization in the field layout of the Bevy math types.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/glam.rs:539`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected Vec3 (1, 2, 3) and the Euler order XYZ
- **WHEN** both are serialized to RON and read back
- **THEN** the Vec3 output has fields x, y and z and both values round trip

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-127
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-127 fails

### Requirement: HRF-128 Inline string reflection

The Hearth reflect module shall reflect SmolStr inline strings as opaque values that compare equal to equal strings and convert back with from reflect.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/smol_str.rs:21`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two reflected SmolStr values with text abc
- **WHEN** they are compared and converted with from reflect
- **THEN** they compare equal and the conversion returns abc

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-128
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-128 fails

### Requirement: HRF-129 Optional external type reflection

Where the matching optional feature is enabled, the Hearth reflect module shall reflect UUIDs, graph node indices and directed graphs and GPU texture formats and blend states as opaque values with serialization, small inline vectors as lists, and insertion-ordered maps and sets as maps and sets that keep insertion order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/uuid.rs:4`, `crates/bevy_reflect/src/impls/smallvec.rs:82`, `crates/bevy_reflect/src/impls/indexmap.rs:109`, `crates/bevy_reflect/src/impls/petgraph.rs:3`, `crates/bevy_reflect/src/impls/wgpu_types.rs:3`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the uuid and indexmap features enabled, a reflected UUID and an insertion-ordered map with keys b then a
- **WHEN** both are serialized and read back, and the map is iterated
- **THEN** the UUID round trips as its string form and the map iterates b then a

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-129
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-129 fails
