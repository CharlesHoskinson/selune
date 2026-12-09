# Hearth reflection: static type information and type paths

## ADDED Requirements

### Requirement: HRF-042 Type info per kind

The Hearth reflect module shall provide for every statically typed reflected type one static type info of one of nine kinds (struct, tuple struct, tuple, list, array, map, set, enum, opaque) that reports its type, type path table, kind and generics.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/info/type_info.rs:146`, `crates/bevy_reflect/src/info/typed.rs:91`, `crates/bevy_reflect/src/list.rs:166`, `crates/bevy_reflect/src/map.rs:163`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with a field of type list of i32
- **WHEN** the type info of Foo and of its field type are read
- **THEN** Foo reports kind struct with one named field whose type info is a list info whose item type and item type info are i32

#### Scenario: Item and key infos

- **GIVEN** the type infos of a map from u8 to String and of a set of u64
- **WHEN** their element infos are read
- **THEN** the map info reports key type info u8 and value type info String, and the set info reports value type u64 but no value type info

#### Scenario: Dynamic element type

- **GIVEN** a list info whose item type is a dynamic type without static type info
- **WHEN** its item type info is read
- **THEN** the item type info is absent while the item type is still reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-042
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-042 fails

### Requirement: HRF-043 Type info cast errors

If a type info is cast to a kind other than its own, then the Hearth reflect module shall return a kind mismatch error that names the expected kind and the received kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/info/type_info.rs:182`, `crates/bevy_reflect/src/info/error.rs:13`, `crates/bevy_reflect/src/info/type_info.rs:213`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the type info of list of i32
- **WHEN** it is cast to a struct info and then to a list info
- **THEN** the struct cast returns a kind mismatch error with expected struct and received list, and the list cast succeeds

#### Scenario: Set cast

- **GIVEN** the type info of a hash set of u64
- **WHEN** it is cast to a set info
- **THEN** the cast succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-043
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-043 fails

### Requirement: HRF-044 Variant info

The Hearth reflect module shall describe each enum variant with a variant info that reports its name, its variant type of struct, tuple or unit, and custom attributes, with struct variant fields found by name or index and tuple variant fields by index.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/variants.rs:89`, `crates/bevy_reflect/src/enums/variants.rs:110`, `crates/bevy_reflect/src/enums/variants.rs:205`, `crates/bevy_reflect/src/enums/variants.rs:290`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum with a unit variant, a tuple variant and a struct variant with fields a and b
- **WHEN** the variant infos are read
- **THEN** each reports its name and variant type, the struct variant reports field names a, b in order and index_of b is 1, and the tuple variant reports field 0

#### Scenario: Missing field

- **GIVEN** the struct variant info with fields a and b
- **WHEN** field c and field at index 2 are looked up
- **THEN** both lookups return none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-044
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-044 fails

### Requirement: HRF-045 Variant info cast errors

If a variant info is cast to a variant type other than its own, then the Hearth reflect module shall return a variant type mismatch error that names the expected and the received variant type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/variants.rs:136`, `crates/bevy_reflect/src/enums/variants.rs:43`, `crates/bevy_reflect/src/enums/variants.rs:367`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the variant info of unit variant Bar of enum Foo
- **WHEN** it is cast to a tuple variant info and then to a unit variant info
- **THEN** the tuple cast returns a variant type mismatch with expected tuple and received unit, and the unit cast succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-045
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-045 fails

### Requirement: HRF-046 Field info

The Hearth reflect module shall describe each named field by name and each unnamed field by index with its type, its custom attributes and its optional type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/fields.rs:25`, `crates/bevy_reflect/src/fields.rs:57`, `crates/bevy_reflect/src/fields.rs:120`, `crates/bevy_reflect/src/fields.rs:137`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with a field speed of type f32 carrying a custom range attribute 0.0..=1.0
- **WHEN** the field info of speed is read
- **THEN** it reports name speed, type f32, type info of f32 and the range attribute 0.0..=1.0

#### Scenario: Field identifier

- **GIVEN** a field identifier by name speed and one by index 2
- **WHEN** both are displayed
- **THEN** they display as speed and 2

#### Scenario: Dynamic field type

- **GIVEN** a field whose type is a dynamic struct
- **WHEN** its type info is read
- **THEN** it is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-046
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-046 fails

### Requirement: HRF-047 Type identity and paths

The Hearth reflect module shall describe each type with a type value that reports its type identity, full type path, short type path and optional identifier, crate name and module path, and that compares and hashes by type identity alone.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/ty.rs:62`, `crates/bevy_reflect/src/ty.rs:137`, `crates/bevy_reflect/src/ty.rs:148`, `crates/bevy_reflect/src/type_path.rs:209`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the type values of Vec of i32 and of Vec of u8
- **WHEN** their identities, paths and short paths are read and compared
- **THEN** the full paths are alloc::vec::Vec<i32> and alloc::vec::Vec<u8>, the short paths are Vec<i32> and Vec<u8>, both report identifier Vec, crate alloc and module alloc::vec, and the two values are not equal

#### Scenario: Anonymous type

- **GIVEN** the type value of an array of 4 u8
- **WHEN** its identifier, crate name and module path are read
- **THEN** all three are absent while its type path is [u8; 4]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-047
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-047 fails

### Requirement: HRF-048 Stable type paths

The Hearth reflect module shall give each derived type a type path made of its module path, or its declared path override, and its identifier, or its declared name override, followed by the full paths of its generic arguments, and a short type path using the identifier and short argument paths.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/impls/typed.rs:55`, `crates/bevy_reflect/derive/src/impls/typed.rs:65`, `crates/bevy_reflect/src/lib.rs:2534`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic struct Wrapper declared in module my_crate::foo, instantiated with i32
- **WHEN** its type path and short type path are read
- **THEN** the type path is my_crate::foo::Wrapper<i32> and the short type path is Wrapper<i32>

#### Scenario: Path and name override

- **GIVEN** a struct DerivePathNameG of Param with path override my_alias and name override MyDerivePathNameG declared in module bevy_reflect::tests
- **WHEN** its type paths are read
- **THEN** the type path is my_alias::MyDerivePathNameG<bevy_reflect::tests::Param> and the short type path is MyDerivePathNameG<Param>

#### Scenario: Const argument

- **GIVEN** a struct DerivePathG of Param and 10 with path override my_alias
- **WHEN** its type paths are read
- **THEN** they are my_alias::DerivePathG<bevy_reflect::tests::Param, 10> and DerivePathG<Param, 10>

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-048
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-048 fails

### Requirement: HRF-049 Generic parameter info

The Hearth reflect module shall record the generic parameters of each reflected type that keeps its derived type path in declaration order, as type or const parameters with names, types and defaults, findable by name.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/generics.rs:37`, `crates/bevy_reflect/src/generics.rs:156`, `crates/bevy_reflect/src/generics.rs:226`, `crates/bevy_reflect/src/generics.rs:323`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a tuple struct Test with generics T, U = String and const N: usize = 10, instantiated as Test of f32
- **WHEN** its generics are read
- **THEN** they are T, U, N in order with types f32, String and usize, N is const with default 10, U has default type String, T has no default, and lookup by name U succeeds

#### Scenario: Unknown name

- **GIVEN** the same generics
- **WHEN** the parameter named V is looked up
- **THEN** the lookup returns none

#### Scenario: Type path opt out

- **GIVEN** a generic struct that opts out of its derived type path
- **WHEN** its generics are read
- **THEN** they are empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-049
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-049 fails

### Requirement: HRF-050 Custom attributes

The Hearth reflect module shall store custom attributes declared on a struct, tuple struct or enum type, a field or a variant, one per attribute type with the last declaration winning, for lookup, presence test and ordered iteration.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/attributes.rs:71`, `crates/bevy_reflect/src/attributes.rs:86`, `crates/bevy_reflect/src/attributes.rs:227`, `crates/bevy_reflect/src/attributes.rs:531`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct field declared with a range attribute 0.0..1.0 and then a range attribute 0.0..2.0
- **WHEN** the attribute of the range type is looked up
- **THEN** it holds 0.0..2.0 and the attribute count is 1

#### Scenario: Iteration order

- **GIVEN** an attribute set built with 1 of type i32 and then the string literal "string" of type &str
- **WHEN** it is iterated
- **THEN** it yields the i32 entry holding 1 and then the &str entry holding "string", and an empty set yields nothing

#### Scenario: Absent attribute

- **GIVEN** a field with no attribute of type bool
- **WHEN** the bool attribute is looked up and tested
- **THEN** the lookup returns none and the presence test is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-050
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-050 fails

### Requirement: HRF-051 Documentation capture

Where the reflect documentation feature is enabled, the Hearth reflect module shall record the documentation text of each type, field and variant in its type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/documentation.rs:43`, `crates/bevy_reflect/src/info/type_info.rs:129`, `crates/bevy_reflect/src/fields.rs:65`, `crates/bevy_reflect/src/enums/variants.rs:99`, `crates/bevy_reflect/src/lib.rs:2963`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the documentation feature enabled and a struct with doc line Some struct. on the type and doc line The name on field name
- **WHEN** the type info is read
- **THEN** the type docs hold ' Some struct.' with its leading space and the field docs hold ' The name'

#### Scenario: Several doc lines

- **GIVEN** a type with three doc attribute lines
- **WHEN** its docs are read
- **THEN** the docs are the three lines joined by single newlines with no trailing newline

#### Scenario: Plain comments

- **GIVEN** a type, field and variant carrying only plain non-doc comments
- **WHEN** their docs are read
- **THEN** each reports no docs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-051
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-051 fails

### Requirement: HRF-052 No documentation without the feature

Where the reflect documentation feature is disabled, the Hearth reflect module shall store no documentation text in any type, field or variant info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:115`, `crates/bevy_reflect/src/enums/enum_trait.rs:160`, `crates/bevy_reflect/src/fields.rs:16`, `crates/bevy_reflect/src/enums/variants.rs:160`, `crates/bevy_reflect/derive/src/derive_data.rs:60`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the documentation feature disabled and an enum with a doc comment on the type, on its struct variant Foo and on field value of that variant
- **WHEN** its type info is built
- **THEN** no documentation text is stored in the enum info, the variant info of Foo or the field info of value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-052
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-052 fails

### Requirement: HRF-053 Type info built once per type

The Hearth reflect module shall build the static type info and generic type path of each concrete type on its first request, store it, and return the stored value on every later request, resolving field and element type infos lazily so recursive types terminate.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/utility.rs:123`, `crates/bevy_reflect/src/utility.rs:266`, `crates/bevy_reflect/src/utility.rs:276`, `crates/bevy_reflect/src/fields.rs:25`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a recursive type Node holding a list of Node
- **WHEN** its type info is requested twice and the item type info of its list field is read
- **THEN** the first request terminates, both requests return the same stored info, and the list item type info is that same stored info

#### Scenario: Generic instances

- **GIVEN** Wrapper of i32 and Wrapper of u8
- **WHEN** each type path is requested twice
- **THEN** each instance has its own stored path and repeated requests return the same stored value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-053
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-053 fails
