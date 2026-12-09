# Hearth reflection: the reflection generator that replaces derive Reflect

## ADDED Requirements

### Requirement: HRF-071 Generated reflection for structs and enums

When the reflection generator processes a non-opaque struct, tuple struct, unit struct or enum marked for reflection, the Hearth reflection generator shall emit its kind operations, static type info, type path and type registration.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:61`, `crates/bevy_reflect/derive/src/derive_data.rs:290`, `crates/bevy_reflect/derive/src/derive_data.rs:294`, `crates/bevy_reflect/derive/src/impls/structs.rs:10`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo, a tuple struct Bar, a unit struct Baz and an enum Qux marked for reflection
- **WHEN** the generator runs and the output compiles
- **THEN** Foo reflects as a struct, Bar as a tuple struct, Baz as a struct with no fields and Qux as an enum, and each reports its type info, its type path and a registration holding from pointer data

#### Scenario: Opaque marker wins

- **GIVEN** a struct with fields marked for reflection and marked opaque
- **WHEN** the generator runs
- **THEN** the struct reflects with kind opaque and exposes no field access

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-071
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-071 fails

### Requirement: HRF-072 Ignored fields

When a field is marked ignore, the Hearth reflection generator shall leave it out of field access, type info, equality and serialization, and fill it in from reflect with its field default function or the default of its type, keeping the container default value for a container that lists Default.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/derive_data.rs:628`, `crates/bevy_reflect/derive/src/from_reflect.rs:166`, `crates/bevy_reflect/derive/src/from_reflect.rs:220`, `crates/bevy_reflect/src/lib.rs:1116`, `crates/bevy_reflect/src/lib.rs:2352`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with field a = 1 and field b = 2 where b is marked ignore
- **WHEN** its fields are iterated and its type info is read
- **THEN** iteration yields only the value 1 and the type info lists only a

#### Scenario: From reflect fills the ignored field

- **GIVEN** a struct with field a and an ignored field b of type u32 with no default function, not listing Default
- **WHEN** from reflect is called on a dynamic struct holding a = 5
- **THEN** the result has a = 5 and b = 0

#### Scenario: Container default

- **GIVEN** a struct listing Default whose default has b = 7, with field a and an ignored field b
- **WHEN** from reflect is called on a dynamic struct holding a = 5
- **THEN** the result has a = 5 and b = 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-072
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-072 fails

### Requirement: HRF-073 Container trait attributes

Where a reflected type lists Hash, PartialEq, PartialOrd, Debug or Clone in its reflect attribute, the Hearth reflection generator shall implement the matching reflect operation with the type's own trait or with the function named in that attribute.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/container_attributes.rs:523`, `crates/bevy_reflect/derive/src/container_attributes.rs:546`, `crates/bevy_reflect/derive/src/container_attributes.rs:573`, `crates/bevy_reflect/derive/src/container_attributes.rs:600`, `crates/bevy_reflect/derive/src/container_attributes.rs:616`, `crates/bevy_reflect/derive/src/impls/common.rs:82`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct declaring Hash and a custom PartialEq function in its reflect attribute
- **WHEN** reflect hash and reflect partial equality are called
- **THEN** the hash is computed from the type id and then the value with the reflect hasher, and equality returns the result of the custom function

#### Scenario: Native comparison with another type

- **GIVEN** a struct declaring PartialEq and PartialOrd without functions
- **WHEN** it is compared and ordered against a value of a different type
- **THEN** partial equality returns false and partial ordering returns no ordering

#### Scenario: Unlisted hash

- **GIVEN** a struct that does not list Hash
- **WHEN** reflect hash is called
- **THEN** no hash is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-073
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-073 fails

### Requirement: HRF-074 Custom where clauses

Where a reflected type declares custom where clauses, the Hearth reflection generator shall add the predicates of every declared clause to the bounds of the generated code, after the default type parameter and generic field bounds.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/where_clause_options.rs:148`, `crates/bevy_reflect/derive/src/container_attributes.rs:418`, `crates/bevy_reflect/derive/src/lib.rs:279`, `crates/bevy_reflect/src/lib.rs:3245`, `crates/bevy_reflect/src/lib.rs:3273`.

Deviation from Bevy v0.20.1: predicates of several custom where attributes are all kept; Bevy keeps only the last one, `crates/bevy_reflect/derive/src/container_attributes.rs:419`, contradicting its documentation that the attribute adds bounds, `crates/bevy_reflect/derive/src/lib.rs:281`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic tuple struct Foo of T with fields String and an ignored marker of T, and a custom where clause requiring T to have a default
- **WHEN** the generator runs for Foo of Bar where Bar has a default and Foo of Baz where Baz has none
- **THEN** Foo of Bar reflects and Foo of Baz does not

#### Scenario: Empty where clause

- **GIVEN** the same struct Foo with an empty custom where clause
- **WHEN** the generator runs for Foo of a type with only a type path
- **THEN** Foo of that type reflects

#### Scenario: Associated type bound

- **GIVEN** a struct Foo of T holding T::Assoc with a custom where clause requiring T::Assoc to be displayable
- **WHEN** Foo of Bar with Assoc usize and Foo of Baz with Assoc a pair of floats are checked
- **THEN** Foo of Bar reflects and Foo of Baz does not

#### Scenario: Several where clauses

- **GIVEN** a tuple struct Foo of T and U with a where clause requiring T to have a default and a second where clause requiring U to add T
- **WHEN** Foo of i32 and i32, Foo of i32 and usize, and Foo of a type Nd with no default and a type adding Nd are checked
- **THEN** only Foo of i32 and i32 reflects

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-074
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-074 fails

### Requirement: HRF-075 Generic reflected types

When the reflection generator processes a generic type, the Hearth reflection generator shall give each instantiation its own type path and type info and record each type and const parameter, with its name, its argument and any declared default, in the generic info of the type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/generics.rs:10`, `crates/bevy_reflect/derive/src/impls/typed.rs:20`, `crates/bevy_reflect/src/generics.rs:323`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic struct Foo of T marked for reflection
- **WHEN** Foo of i32 and Foo of String are reflected
- **THEN** each has a distinct type path ending in Foo of its argument and type info whose generic named T is i32 or String

#### Scenario: Defaults and const parameters

- **GIVEN** a tuple struct Test of T, U with default String and const N with default 10
- **WHEN** the generic info of Test of f32 is read
- **THEN** U has default type String, N is a const parameter of type usize with default 10, and lifetimes are not listed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-075
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-075 fails

### Requirement: HRF-076 Opaque reflection

When a type is marked opaque or declared through the opaque reflection form, the Hearth reflection generator shall reflect it with kind opaque, apply and from reflect it by cloning a value of the same type, and give equality, hash, ordering, debug and reflect clone only for the traits listed in its reflect attribute.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/impls/opaque.rs:11`, `crates/bevy_reflect/derive/src/impls/opaque.rs:101`, `crates/bevy_reflect/derive/src/from_reflect.rs:25`, `crates/bevy_reflect/derive/src/lib.rs:688`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a type Handle declared through the opaque reflection form with PartialEq and Clone
- **WHEN** two equal Handle values are compared and one is reflect cloned
- **THEN** the kind is opaque, equality returns true and the clone equals the source

#### Scenario: Apply with another type

- **GIVEN** an opaque Handle value
- **WHEN** a value of another type is applied to it
- **THEN** apply fails with mismatched types from the source type path to the Handle type path and from reflect of that value returns none

#### Scenario: Unlisted traits

- **GIVEN** an opaque type that lists only Clone
- **WHEN** reflect hash and reflect partial equality are called
- **THEN** both return none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-076
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-076 fails

### Requirement: HRF-077 Reflection of foreign types

When reflection is declared for a foreign type through the external reflection form, the Hearth reflection generator shall emit the same reflection as for a local type from the declared definition.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:752`, `crates/bevy_reflect/src/lib.rs:4340`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a foreign struct Vec3 declared through the external reflection form with custom type path bevy::prelude and fields x, y and z
- **WHEN** the generated reflection is used
- **THEN** the struct reflects as a struct with fields x, y and z and type path bevy::prelude::Vec3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-077
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-077 fails

### Requirement: HRF-078 Remote type reflection

When a local wrapper declares remote reflection for a foreign type, the Hearth reflection generator shall make the wrapper a transparent newtype over the foreign type, reflect it with the wrapper's declared fields, convert between wrapper and foreign values, and reflect fields that name a remote wrapper through that wrapper.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/remote.rs:21`, `crates/bevy_reflect/derive/src/remote.rs:139`, `crates/bevy_reflect/derive/src/from_reflect.rs:274`, `crates/bevy_reflect/src/remote.rs:38`, `crates/bevy_reflect/src/lib.rs:3552`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a foreign struct TheirType with field value = Hello, a wrapper MyType declaring remote reflection for it, and a container struct whose field their_type names MyType as its remote wrapper
- **WHEN** a dynamic patch setting value or their_type to Goodbye is applied
- **THEN** the wrapped TheirType and the container field both hold Goodbye

#### Scenario: From reflect through a remote field

- **GIVEN** a struct with a field naming a remote wrapper
- **WHEN** from reflect is called on a dynamic value holding a wrapper for that field
- **THEN** the field holds the foreign value converted from the wrapper

#### Scenario: Nested remote types

- **GIVEN** a wrapper MyOuter of T for TheirOuter whose fields name wrappers MyInner of T and MyInner of bool
- **WHEN** a patch with a = 321 and b = true is applied to MyOuter of i32 holding 123 and false
- **THEN** the foreign fields hold 321 and true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-078
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-078 fails

### Requirement: HRF-079 Type path generation

When the reflection generator emits a type path, the Hearth reflection generator shall use the declared custom path and name of a type that declares them and the defining module path and type name otherwise, followed by the type paths of generic arguments in angle brackets.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/derive_data.rs:1273`, `crates/bevy_reflect/derive/src/derive_data.rs:1355`, `crates/bevy_reflect/derive/src/lib.rs:495`, `crates/bevy_reflect/src/lib.rs:2534`, `crates/bevy_reflect/derive/src/derive_data.rs:263`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** in module bevy_reflect::tests a struct Derive, a struct DerivePath with custom path my_alias, a struct DerivePathName with custom path my_alias and name MyDerivePathName, and a generic DeriveG of Param
- **WHEN** their long and short type paths are read
- **THEN** they are bevy_reflect::tests::Derive and Derive, my_alias::DerivePath and DerivePath, my_alias::MyDerivePathName and MyDerivePathName, and bevy_reflect::tests::DeriveG of bevy_reflect::tests::Param with short path DeriveG of Param

#### Scenario: Const generic argument

- **GIVEN** a struct DerivePathG of T and const N with custom path my_alias
- **WHEN** the type path of DerivePathG of Param and 10 is read
- **THEN** it is my_alias::DerivePathG of bevy_reflect::tests::Param, 10

#### Scenario: Name without path

- **GIVEN** a type declaring a custom name but no custom path
- **WHEN** the generator runs
- **THEN** generation fails with an error that the type name attribute cannot be used without a type path attribute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-079
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-079 fails

### Requirement: HRF-080 Type path opt out

Where a reflected type opts out of type path generation, the Hearth reflection generator shall omit the type path implementation, drop the type path bound on its type parameters and leave the generic parameter info out of its type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/impls/typed.rs:58`, `crates/bevy_reflect/derive/src/where_clause_options.rs:246`, `crates/bevy_reflect/derive/src/generics.rs:11`, `crates/bevy_reflect/src/lib.rs:3400`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic struct Foo of T marked with type path false, an ignored marker field and a hand-written type path, and a type NotTypePath with no type path
- **WHEN** the type path of Foo of NotTypePath is read and the type is registered
- **THEN** the hand-written type path is returned, the registration succeeds and the build has no duplicate type path

#### Scenario: No generic info

- **GIVEN** a tuple struct Test of T and const N marked with type path false and a hand-written type path
- **WHEN** the generic info of Test of f32 is read
- **THEN** it is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-080
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-080 fails

### Requirement: HRF-081 From reflect generation

When the reflection generator processes a type that does not declare from reflect false, the Hearth reflection generator shall emit a from reflect constructor for that type and register its from reflect type data.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:78`, `crates/bevy_reflect/derive/src/from_reflect.rs:118`, `crates/bevy_reflect/derive/src/registration.rs:30`, `crates/bevy_reflect/derive/src/from_reflect.rs:170`, `crates/bevy_reflect/derive/src/from_reflect.rs:309`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo and a struct Bar declaring from reflect false
- **WHEN** the generator runs and both are registered
- **THEN** Foo has a from reflect constructor and from reflect type data, and Bar has neither

#### Scenario: Missing field

- **GIVEN** a struct Foo with fields a and b, no Default listed and no field default attribute
- **WHEN** from reflect is called on a dynamic struct holding only a
- **THEN** it returns none

#### Scenario: Default fills missing fields

- **GIVEN** a struct Foo with fields a and b that lists Default
- **WHEN** from reflect is called on a dynamic struct holding only a = 5
- **THEN** the result has a = 5 and b at its default

#### Scenario: Unconvertible field with Default

- **GIVEN** a struct Foo with fields a of type u32 and b that lists Default
- **WHEN** from reflect is called on a dynamic struct holding a as a string and b = 3
- **THEN** the result has a at its default and b = 3

#### Scenario: Wrong kind

- **GIVEN** a struct Foo
- **WHEN** from reflect is called on a reflected list
- **THEN** it returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-081
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-081 fails

### Requirement: HRF-082 Automatic registration marker

Where automatic registration is enabled, the Hearth reflection generator shall mark every reflected type that has no type or const parameters and does not declare no auto register so that register derived types registers it.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/impls/common.rs:175`, `crates/bevy_reflect/derive/src/impls/common.rs:197`, `crates/bevy_reflect/src/type_registry.rs:154`, `crates/bevy_reflect/src/type_registry.rs:161`, `crates/bevy_reflect/src/type_registry.rs:207`, `crates/bevy_reflect/src/lib.rs:4141`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** automatic registration enabled, a non-generic struct A and a struct B declaring no auto register that is not a field of any registered type
- **WHEN** register derived types is called
- **THEN** A is registered and B is not

#### Scenario: Dependency registration still applies

- **GIVEN** automatic registration enabled and a struct B declaring no auto register used as a field of a marked struct C
- **WHEN** register derived types is called
- **THEN** C is registered and B is registered as a dependency of C

#### Scenario: Generic types are not marked

- **GIVEN** automatic registration enabled and a generic struct G of T that is not a field of any marked type
- **WHEN** register derived types is called
- **THEN** no instantiation of G is registered

#### Scenario: Static backend without its flag

- **GIVEN** the static registration backend selected without its build flag set
- **WHEN** the generator runs
- **THEN** no type is marked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-082
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-082 fails

### Requirement: HRF-083 Generated type data registration

When a reflected type lists type data in its reflect attribute, the Hearth reflection generator shall register each listed type data, created with any listed arguments, together with its type data dependencies, in the type registration of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/registration.rs:47`, `crates/bevy_reflect/derive/src/registration.rs:60`, `crates/bevy_reflect/src/type_registry.rs:706`, `crates/bevy_reflect/derive/src/container_attributes.rs:264`, `crates/bevy_reflect/src/lib.rs:4206`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo listing Default and Serialize type data
- **WHEN** Foo is registered
- **THEN** its registration holds the default and the serialize type data besides the from pointer and from reflect data

#### Scenario: Listed type data with a dependency

- **GIVEN** a struct X listing ReflectA whose creator declares ReflectB as a dependency
- **WHEN** X is registered
- **THEN** the registration of X holds ReflectA and ReflectB

#### Scenario: Duplicate type data

- **GIVEN** a struct listing the same type data twice
- **WHEN** the generator runs
- **THEN** generation fails with a conflicting type data registration error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-083
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-083 fails

### Requirement: HRF-224 Reject reflection of unions

If the reflection generator processes a union that is not marked opaque, then the Hearth reflection generator shall fail generation with the error reflection not supported for unions.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/derive_data.rs:290`, `crates/bevy_reflect/derive/src/derive_data.rs:317`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a union marked for reflection
- **WHEN** the generator runs
- **THEN** generation fails with the error reflection not supported for unions

#### Scenario: Opaque union

- **GIVEN** a union marked for reflection and marked opaque
- **WHEN** the generator runs
- **THEN** generation succeeds and the union reflects with kind opaque

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-224
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-224 fails

### Requirement: HRF-225 Reflect clone of ignored fields

If reflect clone is called on a reflected value with an ignored field that has no declared clone behaviour and whose type declares no Clone, then the Hearth reflection generator shall return a field not cloneable error naming that field and the container type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/derive_data.rs:705`, `crates/bevy_reflect/derive/src/derive_data.rs:718`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with an ignored field b and no clone attribute on b or on the struct
- **WHEN** reflect clone is called
- **THEN** it fails with field not cloneable naming field b and the struct type path

#### Scenario: Container clone

- **GIVEN** the same struct listing Clone in its reflect attribute
- **WHEN** reflect clone is called
- **THEN** it succeeds and returns a clone of the value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-225
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-225 fails

### Requirement: HRF-226 Foreign type without a type path

If reflection is declared for a foreign type through the external reflection form with neither a custom type path nor a type path opt out, then the Hearth reflection generator shall fail generation asking for a type path attribute.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/derive_data.rs:277`, `crates/bevy_reflect/derive/src/derive_data.rs:283`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a foreign struct declared through the external reflection form with no custom type path
- **WHEN** the generator runs
- **THEN** generation fails asking for a type path attribute

#### Scenario: Type path opt out

- **GIVEN** a foreign struct declared through the external reflection form with type path false and a hand-written type path
- **WHEN** the generator runs
- **THEN** generation succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-226
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-226 fails
