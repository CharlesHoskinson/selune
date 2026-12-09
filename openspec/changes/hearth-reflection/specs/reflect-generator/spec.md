# Hearth reflection: the reflection generator that replaces derive Reflect

## ADDED Requirements

### Requirement: HRF-071 Generated reflection for structs and enums

When the reflection generator processes a struct, tuple struct, unit struct or enum marked for reflection, the Hearth reflection generator shall emit the reflect kind operations, the static type info, the type path and the type registration of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:417`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo, a tuple struct Bar, a unit struct Baz and an enum Qux marked for reflection
- **WHEN** the generator runs and the output compiles
- **THEN** each type reports its kind, type info, type path and registration with the expected fields and variants

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-071
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-071 fails

### Requirement: HRF-072 Ignored fields

When a field is marked ignore, the Hearth reflection generator shall leave that field out of field access, type info field lists, apply, equality and serialization, while keeping it in the concrete value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:1116`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with fields a and b where b is marked ignore
- **WHEN** the struct is reflected and serialized
- **THEN** field access and type info list only a and the serialized output has no b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-072
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-072 fails

### Requirement: HRF-073 Container trait attributes

Where a reflected type declares Hash, PartialEq, PartialOrd, Debug, Clone or Default in its reflect attribute, the Hearth reflection generator shall route the matching reflect operation or type data to the native implementation or to the named custom function.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/container_attributes.rs:523`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct declaring Hash and a custom PartialEq function in its reflect attribute
- **WHEN** reflect hash and reflect partial equality are called
- **THEN** the hash equals the native hash and equality uses the custom function

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-073
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-073 fails

### Requirement: HRF-074 Custom where clauses

Where a reflected type declares a custom where clause, the Hearth reflection generator shall add exactly the declared bounds, including empty and associated-type bounds, to the generated code instead of the default field bounds.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:3245`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic struct Foo of T with a custom where clause that requires T to have a default
- **WHEN** the generator runs for Foo of i32
- **THEN** the output compiles and Foo of i32 reflects

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-074
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-074 fails

### Requirement: HRF-075 Generic reflected types

When the reflection generator processes a generic type, the Hearth reflection generator shall emit reflection for every instantiation whose type arguments are reflected and record the generic arguments in the type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:1147`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic struct Foo of T marked for reflection
- **WHEN** Foo of i32 and Foo of String are reflected
- **THEN** each has a distinct type path and type info with its generic argument

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-075
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-075 fails

### Requirement: HRF-076 Opaque reflection

When a type is marked opaque or declared through the opaque reflection form, the Hearth reflection generator shall reflect the type as an opaque value whose apply, equality, hash, debug and clone use the declared native implementations.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:688`, `crates/bevy_reflect/derive/src/lib.rs:778`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a type Handle declared through the opaque reflection form with PartialEq and Clone
- **WHEN** two equal Handle values are compared and one is cloned
- **THEN** the kind is opaque, equality returns true and the clone equals the source

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-076
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-076 fails

### Requirement: HRF-077 Reflection of foreign types

When reflection is declared for a type defined in another package through the external reflection form, the Hearth reflection generator shall emit the same reflection as for a local type, using the declared field list.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:752`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a foreign struct declared through the external reflection form with fields x and y
- **WHEN** the generated reflection is used
- **THEN** the struct reflects as a struct with fields x and y

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-077
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-077 fails

### Requirement: HRF-078 Remote type reflection

When a local wrapper declares remote reflection for a foreign type, the Hearth reflection generator shall reflect the foreign type through the wrapper, convert between wrapper and foreign values, and use the wrapper for nested remote fields and remote enums.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:651`, `crates/bevy_reflect/src/remote.rs:38`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a foreign struct TheirType and a local wrapper MyType declaring remote reflection for it, nested in another reflected struct
- **WHEN** the outer struct is reflected, applied and converted from a dynamic value
- **THEN** field access reaches TheirType fields and from reflect yields the foreign value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-078
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-078 fails

### Requirement: HRF-079 Type path generation

When the reflection generator emits a type path, the Hearth reflection generator shall use the declared custom path of a type that declares one and the package module path for every other type.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:495`, `crates/bevy_reflect/derive/src/lib.rs:843`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with custom type path my_lib::Foo and a struct Bar with none
- **WHEN** their type paths are read
- **THEN** Foo reports my_lib::Foo and Bar reports its package module path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-079
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-079 fails

### Requirement: HRF-080 Type path opt out

Where a reflected type opts out of type path generation, the Hearth reflection generator shall omit the type path from the generated code and leave generic type paths out of the type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:3400`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct marked with type path false and a hand-written type path
- **WHEN** the generator runs
- **THEN** the hand-written type path is used and the build has no duplicate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-080
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-080 fails

### Requirement: HRF-081 From reflect generation

When the reflection generator processes a type that does not declare from reflect false, the Hearth reflection generator shall emit a from reflect constructor for that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:449`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo and a struct Bar declaring from reflect false
- **WHEN** the generator runs
- **THEN** Foo has a from reflect constructor and Bar has none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-081
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-081 fails

### Requirement: HRF-082 Automatic registration marker

Where automatic registration is enabled, the Hearth reflection generator shall mark every non-generic reflected type that does not declare no auto register for automatic registration.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/container_attributes.rs:650`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** automatic registration enabled, a non-generic struct A and a struct B declaring no auto register
- **WHEN** register derived types is called
- **THEN** A is registered and B is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-082
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-082 fails

### Requirement: HRF-083 Generated type data registration

When a reflected type lists type data in its reflect attribute, the Hearth reflection generator shall insert each listed type data into the type registration of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/type_data.rs:27`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo listing Default and Serialize type data
- **WHEN** Foo is registered
- **THEN** its registration holds the default and the serialize type data

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-083
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-083 fails
