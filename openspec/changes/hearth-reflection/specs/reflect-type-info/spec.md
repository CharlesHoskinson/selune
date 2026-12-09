# Hearth reflection: static type information and type paths

## ADDED Requirements

### Requirement: HRF-042 Type info per kind

The Hearth reflect module shall provide for every reflected type a static type info of its kind that reports the type, its type path table, its reflect kind, its generics and, for container kinds, the type info of its fields, items, keys, values or variants.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/info/type_info.rs:34`, `crates/bevy_reflect/src/info/typed.rs:87`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with a field of type list of i32
- **WHEN** the type info of Foo and of its field type are read
- **THEN** Foo reports kind struct with one named field whose type info is a list info with item type i32

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-042
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-042 fails

### Requirement: HRF-043 Type info cast errors

If a type info is cast to a kind other than its own, then the Hearth reflect module shall return a type info error that names the expected and the received kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/info/error.rs:8`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the type info of a list type
- **WHEN** it is cast to a struct info and then to a list info
- **THEN** the struct cast returns a kind mismatch error and the list cast succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-043
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-043 fails

### Requirement: HRF-044 Variant info

The Hearth reflect module shall describe each enum variant with a variant info that reports its name, its variant type of struct, tuple or unit, its fields by name or index and its docs.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/variants.rs:58`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum with a unit variant, a tuple variant and a struct variant
- **WHEN** the variant infos are read
- **THEN** each reports its name and variant type and the struct variant reports field names in order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-044
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-044 fails

### Requirement: HRF-045 Variant info cast errors

If a variant info is cast to a variant type other than its own, then the Hearth reflect module shall return a variant info error that names the expected and the received variant type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/variants.rs:43`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the variant info of a unit variant
- **WHEN** it is cast to a struct variant info
- **THEN** a variant info error names struct and unit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-045
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-045 fails

### Requirement: HRF-046 Field info

The Hearth reflect module shall describe each named and unnamed field with its name or index, its type, its type info, its custom attributes and its docs, and identify a field by name or index.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/fields.rs:11`, `crates/bevy_reflect/src/fields.rs:74`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with a field speed of type f32 carrying a custom range attribute
- **WHEN** the field info of speed is read
- **THEN** it reports name speed, type f32 and the range attribute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-046
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-046 fails

### Requirement: HRF-047 Type identity and paths

The Hearth reflect module shall describe each type with a type value that reports a unique type identity, the full type path, the short type path, the identifier, the crate name and the module path, and compares equal only for the same type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/ty.rs:55`, `crates/bevy_reflect/src/ty.rs:62`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the type values of Vec of i32 and of Vec of u8
- **WHEN** their identities, paths and short paths are read and compared
- **THEN** the full paths differ, the short paths are Vec<i32> and Vec<u8>, and the two values are not equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-047
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-047 fails

### Requirement: HRF-048 Stable type paths

The Hearth reflect module shall give each reflected type a stable type path made of its module path and identifier with the type paths of its generic arguments, and a short type path made of the identifiers alone.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_path.rs:86`, `crates/bevy_reflect/src/type_path.rs:186`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic struct my_crate::foo::Wrapper of i32
- **WHEN** its type path and short type path are read
- **THEN** the type path is my_crate::foo::Wrapper<i32> and the short type path is Wrapper<i32>

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-048
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-048 fails

### Requirement: HRF-049 Generic parameter info

The Hearth reflect module shall record the generic parameters of a reflected type in declaration order, as type or const parameters with their names, types and declared defaults, and find a parameter by name.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/generics.rs:26`, `crates/bevy_reflect/src/generics.rs:71`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with generics T, const N: usize = 10 and U = String
- **WHEN** its generics are read
- **THEN** they are T, N, U in order, N is const with default 10, U has default String, and lookup by name U succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-049
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-049 fails

### Requirement: HRF-050 Custom attributes

The Hearth reflect module shall store custom attribute values declared on a type, field, variant or function, and look them up by attribute type, test their presence and iterate them, with the last declaration of an attribute type winning.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/attributes.rs:41`, `crates/bevy_reflect/src/attributes.rs:208`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct field declared with a range attribute 0.0..1.0 and then a range attribute 0.0..2.0
- **WHEN** the attribute of the range type is looked up
- **THEN** it holds 0.0..2.0 and the attribute count is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-050
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-050 fails

### Requirement: HRF-051 Documentation capture

Where the reflect documentation feature is enabled, the Hearth reflect module shall record the documentation text of each type, field and variant in its type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:2963`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the documentation feature enabled and a struct with a doc comment on the type and on one field
- **WHEN** the type info is read
- **THEN** the type docs and the field docs hold the comment text

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-051
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-051 fails

### Requirement: HRF-052 No documentation without the feature

Where the reflect documentation feature is disabled, the Hearth reflect module shall report no documentation for every type, field and variant.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:2944`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the documentation feature disabled and a documented struct
- **WHEN** the type info docs are read
- **THEN** they are empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-052
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-052 fails

### Requirement: HRF-053 Type info built once per type

The Hearth reflect module shall build the static type info and type path of each concrete type at most once per program run and return the same stored value on every later request, including for recursive types.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/utility.rs:105`, `crates/bevy_reflect/src/utility.rs:226`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a recursive type Node holding a list of Node
- **WHEN** its type info is requested twice
- **THEN** both requests return the same stored info and the first request terminates

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-053
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-053 fails
