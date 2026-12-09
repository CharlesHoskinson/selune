# Hearth reflection: the type registry and type data

## ADDED Requirements

### Requirement: HRF-054 Register a type with its dependencies

When a type is registered, the Hearth type registry shall add a registration for the type, its type data and every type it depends on through fields, items or generic arguments, without registering any type twice and terminating for recursive types.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:202`, `crates/bevy_reflect/src/type_registry.rs:161`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with a field of type Option of String and a field of type i32
- **WHEN** Foo is registered
- **THEN** the registry contains Foo, Option of String, String and i32 and the default type data of Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-054
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-054 fails

### Requirement: HRF-055 Add and overwrite registrations

When a registration is added for a type that is already registered, the Hearth type registry shall keep the existing registration and report false.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:259`, `crates/bevy_reflect/src/type_registry.rs:273`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding a registration of Foo with type data A
- **WHEN** a registration of Foo with type data B is added
- **THEN** the add reports false and the registration still holds A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-055
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-055 fails

### Requirement: HRF-056 Overwrite a registration

When a registration is overwritten for a registered type, the Hearth type registry shall replace the existing registration with the given one.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:273`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding a registration of Foo with type data A
- **WHEN** a registration of Foo with type data B is overwritten
- **THEN** the registration holds B and not A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-056
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-056 fails

### Requirement: HRF-057 Lookup registrations by type, path and short path

The Hearth type registry shall return the registration of a type by its type identity, by its full type path and by its short type path, and return no registration for a short type path shared by two registered types.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:492`, `crates/bevy_reflect/src/type_registry.rs:536`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding a::Foo and b::Foo and c::Bar
- **WHEN** lookups by full path a::Foo, by short path Bar and by short path Foo are made
- **THEN** the first two return the registrations and the short path Foo returns none and is reported ambiguous

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-057
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-057 fails

### Requirement: HRF-058 Type data storage

The Hearth type registry shall store at most one type data value per type data kind in each registration, insert, replace and read it by type data kind, iterate it, and iterate the registrations that hold a given type data kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:631`, `crates/bevy_reflect/src/type_registry.rs:344`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registration of Foo
- **WHEN** type data A is inserted twice with different contents and type data B once
- **THEN** the registration reports 2 type data values and A holds the second contents

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-058
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-058 fails

### Requirement: HRF-059 Type data creation with dependencies

When type data is created for a type, the Hearth type registry shall build the type data from the type and insert every type data the created type data declares as a dependency.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_data.rs:20`, `crates/bevy_reflect/src/type_data.rs:132`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a type data X that declares type data Y as a dependency
- **WHEN** X is registered for type Foo
- **THEN** the registration of Foo holds both X and Y

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-059
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-059 fails

### Requirement: HRF-060 Shared registry access

The Hearth type registry shall provide a shared registry handle that gives read access to any number of readers or write access to one writer at a time, with every reader seeing the registrations made before its access began.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:43`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a shared registry handle
- **WHEN** a writer registers Foo and a later reader looks it up
- **THEN** the reader finds Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-060
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-060 fails

### Requirement: HRF-061 Conversion registration

When a type conversion or an into conversion from type A to a registered type B is registered, the Hearth type registry shall add the conversion to the conversion type data of B and create that type data for a B that has none.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:395`, `crates/bevy_reflect/src/type_registry.rs:423`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding i32 and String
- **WHEN** a conversion from i32 to String is registered
- **THEN** the conversion type data of String converts 7 to the string 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-061
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-061 fails

### Requirement: HRF-062 Conversion to an unregistered type

If a type conversion is registered for a target type that is not registered, then the Hearth type registry shall stop with a panic that names the target type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:395`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty registry
- **WHEN** a conversion from i32 to String is registered
- **THEN** the call panics and the message names alloc::string::String

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-062
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-062 fails

### Requirement: HRF-063 Reflect from erased storage

When the erased-storage type data of type T is given a storage handle that holds a T, the Hearth type registry shall return a shared or mutable reflected view of the stored value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:945`, `crates/bevy_reflect/src/type_registry.rs:1072`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a component column cell holding Foo { a: 3 } and the erased-storage type data of Foo
- **WHEN** the cell is viewed through the type data
- **THEN** the reflected view reads a = 3 and a write through the mutable view changes the cell

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-063
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-063 fails

### Requirement: HRF-064 Erased storage type check

If the erased-storage type data of type T is given a value whose type is not T, then the Hearth type registry shall return no reflected view.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:945`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the erased-storage type data of Foo and a value of type Bar
- **WHEN** the value is viewed through the type data
- **THEN** no view is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-064
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-064 fails

### Requirement: HRF-065 Default type data

When the default type data of a type is called, the Hearth type registry shall return a new reflected value equal to the default value of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:12`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the default type data of a struct whose default has count 0
- **WHEN** default is called
- **THEN** the result is the struct with count 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-065
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-065 fails

### Requirement: HRF-066 Arithmetic type data

When the add, subtract, multiply, divide or remainder type data of a type, or its assigning form, is called with two values of that type, the Hearth type registry shall return or store the result of that operation.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:35`, `crates/bevy_reflect/src/std_traits.rs:470`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the add type data of i32
- **WHEN** it is called with 2 and 3
- **THEN** the result is 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-066
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-066 fails

### Requirement: HRF-067 Arithmetic type data operand mismatch

If arithmetic type data is called with an operand of another type, then the Hearth type registry shall return both operands as an error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:35`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the add type data of i32
- **WHEN** it is called with 2 and a string
- **THEN** both operands come back as an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-067
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-067 fails

### Requirement: HRF-068 Automatic registration

Where automatic reflect registration is enabled, when register derived types is called, the Hearth type registry shall register every reflected type that the reflection generator marked for automatic registration.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:786`, `crates/bevy_reflect/src/lib.rs:789`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** types A and B marked for automatic registration and type C that opts out
- **WHEN** register derived types is called on an empty registry
- **THEN** A and B are registered and C is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-068
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-068 fails

### Requirement: HRF-069 Registering dynamic types is a no-op

When a dynamic container type is named for registration, the Hearth type registry shall add no registration for it.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:734`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty registry
- **WHEN** the dynamic struct type is named for registration
- **THEN** the registry stays empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-069
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-069 fails

### Requirement: HRF-070 Trait reflection type data

Where a trait is marked for reflection, the Hearth type registry shall provide a type data for that trait that returns a value of a registered implementing type as a shared, mutable or owned trait object, and returns no trait object for a value of another type.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/lib.rs:566`, `crates/bevy_reflect/derive/src/trait_reflection.rs:62`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected trait Speak implemented by Dog and a registry with Dog registered with the Speak type data
- **WHEN** a reflected Dog and a reflected Cat are given to the Speak type data
- **THEN** Dog yields a Speak trait object and Cat yields none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-070
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-070 fails
