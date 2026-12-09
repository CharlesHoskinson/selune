# Hearth reflection: built-in reflection of primitive, collection and math types

## ADDED Requirements

### Requirement: HRF-121 Primitive scalar reflection

The Hearth reflect module shall reflect every integer and float type, bool, char and the owned string as opaque values with clone, debug, equality, ordering, serialization, default and from reflect, plus hash for all but the floats and arithmetic operator type data for the integers and floats.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/primitives.rs:20`, `crates/bevy_reflect/src/impls/core/primitives.rs:200`, `crates/bevy_reflect/src/impls/core/primitives.rs:280`, `crates/bevy_reflect/src/impls/alloc/string.rs:7`, `crates/bevy_reflect/src/impls/core/primitives.rs:722`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** reflected values of i32, f32, char and String
- **WHEN** equality and from reflect are used on each
- **THEN** 123 equals 123 and differs from 321, and from reflect returns each original value

#### Scenario: Float hash

- **GIVEN** a reflected f32 value 1.0
- **WHEN** reflect hash is called
- **THEN** no hash is returned

#### Scenario: Comparison with another type

- **GIVEN** a reflected i32 value 1 and a reflected i64 value 1
- **WHEN** they are compared and ordered
- **THEN** equality returns false and ordering returns no ordering

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-121
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-121 fails

### Requirement: HRF-122 Float ordering with NaN

If a float value that is NaN is ordered against any float value, then the Hearth reflect module shall give no ordering.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/primitives.rs:280`, `crates/bevy_reflect/src/impls/core/primitives.rs:299`, `crates/bevy_reflect/derive/src/container_attributes.rs:573`, `crates/bevy_reflect/src/impls/core/primitives.rs:755`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the f32 values NaN and 1.0
- **WHEN** they are ordered with reflect partial ordering
- **THEN** no ordering is returned

#### Scenario: NaN against itself

- **GIVEN** the f32 value NaN
- **WHEN** it is ordered against itself and compared with itself
- **THEN** no ordering is returned and equality returns false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-122
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-122 fails

### Requirement: HRF-123 Static string and path reflection

The Hearth reflect module shall reflect static strings, type identities and, where std is available, owned and static file paths as opaque values with equality and hash whose from reflect returns an equal value of the same type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/primitives.rs:320`, `crates/bevy_reflect/src/impls/core/primitives.rs:454`, `crates/bevy_reflect/src/impls/core/any.rs:3`, `crates/bevy_reflect/src/impls/std/path.rs:21`, `crates/bevy_reflect/src/impls/std/path.rs:165`, `crates/bevy_reflect/src/impls/std/mod.rs:27`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected static path hello_world.rs, a reflected static string Hello, World! and the type identity of usize
- **WHEN** from reflect is applied to each
- **THEN** the results equal the originals

#### Scenario: Serialization support differs by type

- **GIVEN** the registrations of the static string, the static path, the owned path and the type identity
- **WHEN** their type data are read
- **THEN** the static string has serialize but no deserialize data, the owned path has both, and the static path and the type identity have neither

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-123
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-123 fails

### Requirement: HRF-124 Option reflection

The Hearth reflect module shall reflect an optional value as an enum with type path core::option::Option, variants None and Some holding one tuple field, default type data, type info, apply, equality and from reflect.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/option.rs:9`, `crates/bevy_reflect/src/impls/core/option.rs:35`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected Some(3) and a dynamic enum None
- **WHEN** the dynamic None is applied to Some(3)
- **THEN** the value is None and its type info is an enum with None at index 0 and Some

#### Scenario: Variant access

- **GIVEN** Some(123) of usize
- **WHEN** its variant is read and its tuple field 0 is set to 321
- **THEN** the variant name is Some, the variant path is core::option::Option of usize::Some and the value becomes Some(321)

#### Scenario: Apply in every direction

- **GIVEN** pairs None on None, Some on None, None on Some and Some(Foo(123)) on Some(Foo(321))
- **WHEN** each patch is applied
- **THEN** each value equals its patch

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-124
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-124 fails

### Requirement: HRF-125 Sequence and collection reflection

The Hearth reflect module shall reflect growable sequences and double-ended queues as lists, fixed-size arrays as arrays, hash maps and ordered maps as maps and hash sets as sets, with item, key and value type info, and ordered sets and binary heaps as opaque values with clone only.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/alloc/vec.rs:10`, `crates/bevy_reflect/src/impls/alloc/collections/vec_deque.rs:10`, `crates/bevy_reflect/src/impls/core/primitives.rs:460`, `crates/bevy_reflect/src/impls/alloc/collections/btree/map.rs:16`, `crates/bevy_reflect/src/impls/std/collections/hash_map.rs:12`, `crates/bevy_reflect/src/impls/std/collections/hash_set.rs:9`, `crates/bevy_reflect/src/impls/alloc/collections/btree/set.rs:3`, `crates/bevy_reflect/src/impls/alloc/collections/binary_heap.rs:3`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected Vec of i32, a HashMap from String to i32 and a BTreeMap from i32 to bool
- **WHEN** each is inspected and compared with an equal copy
- **THEN** they report list and map kinds with the right item, key and value types and compare equal

#### Scenario: Different contents

- **GIVEN** the vectors 1, 2, 3 and 3, 2, 1, and hash maps 0 to 1.23 and 0 to 3.21
- **WHEN** each pair is compared
- **THEN** equality returns false

#### Scenario: Opaque ordered set

- **GIVEN** a reflected ordered set of i32
- **WHEN** its kind is read
- **THEN** the kind is opaque

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-125
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-125 fails

### Requirement: HRF-126 Time type reflection

The Hearth reflect module shall reflect durations as opaque values with equality, hash, ordering, default, serialization and add and subtract type data, and instants as opaque values with equality, hash, debug, clone and from reflect only.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/core/time.rs:7`, `crates/bevy_reflect/src/impls/bevy_platform/time.rs:3`, `crates/bevy_reflect/src/impls/core/time.rs:31`, `crates/bevy_reflect/src/impls/bevy_platform/time.rs:13`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registered duration type and durations of 10 and 4 seconds
- **WHEN** the serialize data is read and the add and subtract type data are applied
- **THEN** serialize data exists, add gives 14 seconds and subtract gives 6 seconds

#### Scenario: Instant

- **GIVEN** a reflected instant taken now
- **WHEN** from reflect is applied and its type data are read
- **THEN** the result equals the original and there is no serialize data and no ordering

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-126
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-126 fails

### Requirement: HRF-127 Math type reflection

Where the glam feature is enabled, the Hearth reflect module shall reflect the vector, matrix, affine and quaternion types as structs with their component fields, the Euler rotation order as an enum and the SIMD bool vectors as opaque values, all under type path glam and serialized in their native serde form.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/glam.rs:258`, `crates/bevy_reflect/src/impls/glam.rs:450`, `crates/bevy_reflect/src/impls/glam.rs:471`, `crates/bevy_reflect/src/impls/glam.rs:502`, `crates/bevy_reflect/src/lib.rs:4291`, `crates/bevy_reflect/src/impls/glam.rs:539`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected Vec3 (12.0, 3.0, -6.9) and the Euler order YXZ
- **WHEN** both are serialized to RON and read back
- **THEN** the Vec3 output maps glam::Vec3 to the tuple (12.0, 3.0, -6.9), the Euler output maps glam::EulerRot to YXZ and both values round trip

#### Scenario: Struct field access

- **GIVEN** a reflected Vec3 (1.0, 2.0, 3.0)
- **WHEN** its fields are read by name
- **THEN** x, y and z hold 1.0, 2.0 and 3.0

#### Scenario: Hash only on integer vectors

- **GIVEN** a reflected IVec2 and a reflected Vec2
- **WHEN** reflect hash is called on each
- **THEN** the IVec2 returns a hash and the Vec2 returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-127
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-127 fails

### Requirement: HRF-128 Inline string reflection

Where the smol_str feature is enabled, the Hearth reflect module shall reflect SmolStr inline strings as opaque values with clone, debug, hash, equality, ordering, default, serialization and from reflect.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/smol_str.rs:4`, `crates/bevy_reflect/src/impls/smol_str.rs:21`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** reflected SmolStr values A, A and B
- **WHEN** A is compared with A and with B, and A is converted with from reflect
- **THEN** the comparisons return true and false and the conversion returns A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-128
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-128 fails

### Requirement: HRF-129 Optional external type reflection

Where the matching optional feature is enabled, the Hearth reflect module shall reflect UUIDs, graph node indices and GPU texture formats and blend states as serializable opaque values, directed graphs as opaque values with clone only, small inline vectors as lists, and insertion-ordered maps and sets as maps and sets that keep insertion order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/impls/uuid.rs:4`, `crates/bevy_reflect/src/impls/uuid.rs:15`, `crates/bevy_reflect/src/impls/petgraph.rs:3`, `crates/bevy_reflect/src/impls/petgraph.rs:12`, `crates/bevy_reflect/src/impls/wgpu_types.rs:3`, `crates/bevy_reflect/src/impls/smallvec.rs:82`, `crates/bevy_reflect/src/impls/indexmap.rs:109`, `crates/bevy_reflect/src/impls/indexmap.rs:346`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the uuid and indexmap features enabled, a reflected UUID and an insertion-ordered map with keys b then a
- **WHEN** both are serialized and read back, and the map is iterated
- **THEN** the UUID round trips to an equal value and the map iterates b then a

#### Scenario: Directed graph

- **GIVEN** the petgraph feature enabled and a reflected directed graph
- **WHEN** its registration is read
- **THEN** it has no serialize or deserialize data

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-129
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-129 fails
