# Hearth reflection: the type registry and type data

## ADDED Requirements

### Requirement: HRF-054 Register a type with its dependencies

When a type that is not yet registered is registered, the Hearth type registry shall add its registration with its declared type data and then register each type its registration declares as a dependency, skipping any type already registered.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:202`, `crates/bevy_reflect/src/type_registry.rs:296`, `crates/bevy_reflect/derive/src/registration.rs:18`, `crates/bevy_reflect/src/lib.rs:2234`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo deriving reflection with Default type data, a field of type Option of String and a field of type i32
- **WHEN** Foo is registered in an empty registry
- **THEN** the registry contains Foo, Option of String, String and i32, and the registration of Foo holds the default type data

#### Scenario: Existing dependency is kept

- **GIVEN** a registry where Bar is registered with default type data added afterwards, and a struct Foo with a field of type Bar
- **WHEN** Foo is registered
- **THEN** the registration of Bar still holds the default type data

#### Scenario: Already registered type

- **GIVEN** a registry where Foo is already registered
- **WHEN** Foo is registered again
- **THEN** no registration is replaced and the dependencies of Foo are not visited again

#### Scenario: Recursive type

- **GIVEN** a struct Node with a field of type Vec of Node
- **WHEN** Node is registered
- **THEN** registration terminates and the registry holds one registration of Node

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-054
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-054 fails

### Requirement: HRF-055 Add and overwrite registrations

When a registration is added, the Hearth type registry shall store it and report true for a type not yet registered, or keep the existing registration and report false, registering no dependencies.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:259`, `crates/bevy_reflect/src/type_registry.rs:296`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding a registration of Foo with type data A
- **WHEN** a registration of Foo with type data B is added
- **THEN** the add reports false and the registration still holds A

#### Scenario: New type without dependencies

- **GIVEN** an empty registry and a registration of a struct Foo with a field of type i32
- **WHEN** the registration of Foo is added
- **THEN** the add reports true, Foo is registered and i32 is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-055
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-055 fails

### Requirement: HRF-056 Overwrite a registration

When a registration is overwritten, the Hearth type registry shall store it in place of any existing registration of its type and update its type path and short type path indexes, registering no dependencies.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:273`, `crates/bevy_reflect/src/type_registry.rs:311`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding a registration of Foo with type data A
- **WHEN** a registration of Foo with type data B is overwritten
- **THEN** the registration holds B and not A

#### Scenario: Unregistered type

- **GIVEN** an empty registry
- **WHEN** a registration of Foo is overwritten
- **THEN** Foo is registered

#### Scenario: Repeated short path

- **GIVEN** a registry where Foo is registered and found by its short path Foo
- **WHEN** a registration of Foo is overwritten
- **THEN** the short path Foo is reported ambiguous and the short path lookup returns none, as in Bevy

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-056
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-056 fails

### Requirement: HRF-057 Lookup registrations by type, path and short path

The Hearth type registry shall return the registration of a type by its type identity, by its full type path and by its short type path, and return none for an unknown path or for a short type path that has matched more than one registration.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:466`, `crates/bevy_reflect/src/type_registry.rs:492`, `crates/bevy_reflect/src/type_registry.rs:318`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding a::Foo and b::Foo and c::Bar
- **WHEN** lookups by full path a::Foo, by short path Bar and by short path Foo are made
- **THEN** the first two return the registrations and the short path Foo returns none and is reported ambiguous

#### Scenario: Ambiguity persists

- **GIVEN** a registry where a::Foo and b::Foo made the short path Foo ambiguous
- **WHEN** a third type d::Foo is registered
- **THEN** the short path Foo still returns none, while the full path d::Foo returns d::Foo

#### Scenario: Unknown path

- **GIVEN** a registry holding c::Bar
- **WHEN** lookups by full path c::Baz and short path Baz are made
- **THEN** both return none and Baz is not reported ambiguous

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-057
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-057 fails

### Requirement: HRF-058 Type data storage

The Hearth type registry shall store at most one type data value per type data kind in each registration, replace it on insert, read, test and count it by kind, iterate it, and iterate the registrations that hold a given type data kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:673`, `crates/bevy_reflect/src/type_registry.rs:720`, `crates/bevy_reflect/src/type_registry.rs:584`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a new registration of Foo holding no type data
- **WHEN** type data A is inserted twice with different contents and type data B once
- **THEN** the registration reports 2 type data values and A holds the second contents

#### Scenario: Get or insert keeps existing

- **GIVEN** a registration of Foo holding type data A with contents 1
- **WHEN** type data A is requested with a fallback that creates contents 2
- **THEN** the returned and stored A holds contents 1

#### Scenario: Iterate registrations with data

- **GIVEN** a registry where Foo holds type data A and Bar does not
- **WHEN** the registrations with type data A are iterated
- **THEN** only Foo is yielded, paired with its A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-058
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-058 fails

### Requirement: HRF-059 Type data creation with dependencies

When type data is registered on a registration, the Hearth type registry shall create that type data for the registered type and insert it together with every type data its creator declares as a dependency.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:695`, `crates/bevy_reflect/src/type_registry.rs:706`, `crates/bevy_reflect/src/type_data.rs:143`, `crates/bevy_reflect/derive/src/registration.rs:60`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a type data X whose creator declares type data Y as a dependency
- **WHEN** X is registered on the registration of Foo
- **THEN** the registration of Foo holds both X and Y

#### Scenario: Plain insert has no dependencies

- **GIVEN** the same type data X
- **WHEN** a created X is inserted directly into the registration of Foo
- **THEN** the registration holds X and not Y

#### Scenario: Registry-level registration

- **GIVEN** a registry holding Foo and the same type data X
- **WHEN** X is registered for Foo through the registry rather than the registration
- **THEN** the registration holds X and not Y, as in Bevy

#### Scenario: Unregistered type

- **GIVEN** an empty registry
- **WHEN** type data X is registered for Foo through the registry
- **THEN** the call panics and the message names the type path of Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-059
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-059 fails

### Requirement: HRF-060 Shared registry access

The Hearth type registry shall provide a shared registry handle that gives read access to any number of readers or write access to one writer at a time, with every reader seeing the registrations made before its access began.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:43`, `crates/bevy_reflect/src/type_registry.rs:594`, `crates/bevy_reflect/src/type_registry.rs:599`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a shared registry handle
- **WHEN** a writer registers Foo and a later reader looks it up
- **THEN** the reader finds Foo

#### Scenario: Clones share one registry

- **GIVEN** a shared registry handle and a clone of it
- **WHEN** Foo is registered through the clone
- **THEN** a reader through the original handle finds Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-060
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-060 fails

### Requirement: HRF-061 Conversion registration

When a type conversion or an into conversion from a source type A to a registered type B is registered, the Hearth type registry shall add or replace the conversion from A in the conversion type data of B, creating that type data for a B that has none.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:395`, `crates/bevy_reflect/src/type_registry.rs:423`, `crates/bevy_reflect/src/convert.rs:88`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding i32 and String
- **WHEN** a conversion from i32 to String is registered
- **THEN** the conversion type data of String converts 12345 to the string 12345

#### Scenario: Failed conversion returns input

- **GIVEN** a registry holding i32 and String and a conversion from String to i32 that fails on text that is not a number
- **WHEN** the string abc is converted to i32
- **THEN** the conversion fails and returns the string abc

#### Scenario: No conversion for source type

- **GIVEN** the conversion type data of String holding only a conversion from i32
- **WHEN** a value of type f32 is converted
- **THEN** the conversion fails and returns the f32 value

#### Scenario: Replace conversion

- **GIVEN** the conversion type data of String holding a conversion from i32
- **WHEN** a second conversion from i32 to String is registered
- **THEN** converting an i32 uses the second conversion

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-061
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-061 fails

### Requirement: HRF-062 Conversion to an unregistered type

If a type conversion or an into conversion is registered for a target type that is not registered, then the Hearth type registry shall stop with a panic that names the target type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:402`, `crates/bevy_reflect/src/type_registry.rs:429`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty registry
- **WHEN** a conversion from i32 to String is registered
- **THEN** the call panics and the message names alloc::string::String

#### Scenario: Into conversion

- **GIVEN** an empty registry
- **WHEN** an into conversion from u8 to u32 is registered
- **THEN** the call panics and the message names u32

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-062
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-062 fails

### Requirement: HRF-063 Reflect from erased storage

When the from-pointer type data of type T is given a shared, mutable, owned or reference-counted type-erased value whose runtime type is T, the Hearth type registry shall return that value as a reflected value of the same kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:997`, `crates/bevy_reflect/src/type_registry.rs:1014`, `crates/bevy_reflect/src/type_registry.rs:1033`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a type-erased value Foo { a: 3 } and the from-pointer type data of Foo
- **WHEN** the value is viewed through the type data
- **THEN** the reflected view reads a = 3 and a write through the mutable view changes the value

#### Scenario: Owned value

- **GIVEN** a boxed type-erased value Foo { a: 3 } and the from-pointer type data of Foo
- **WHEN** the boxed value is converted through the type data
- **THEN** the result is a boxed reflected Foo with a = 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-063
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-063 fails

### Requirement: HRF-064 Erased storage type check

If the from-pointer type data of type T is given a type-erased value whose runtime type is not T, then the Hearth type registry shall return no reflected view, giving back the original value as the error for an owned or reference-counted value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:998`, `crates/bevy_reflect/src/type_registry.rs:1034`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the from-pointer type data of Foo and a value of type Bar
- **WHEN** the value is viewed through the type data
- **THEN** no view is returned

#### Scenario: Owned value mismatch

- **GIVEN** the from-pointer type data of Foo and a boxed value of type Bar
- **WHEN** the boxed value is converted through the type data
- **THEN** the conversion fails and returns the boxed Bar unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-064
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-064 fails

### Requirement: HRF-065 Default type data

When the default type data of a type is called, the Hearth type registry shall return a new reflected value equal to the default value of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:18`, `crates/bevy_reflect/src/std_traits.rs:23`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the default type data of a struct whose default has count 0
- **WHEN** default is called
- **THEN** the result is the struct with count 0

#### Scenario: Fresh value each call

- **GIVEN** the same default type data
- **WHEN** default is called twice and the first result is changed to count 5
- **THEN** the second result still has count 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-065
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-065 fails

### Requirement: HRF-066 Arithmetic type data

When the add, subtract, multiply, divide or remainder type data of a type is called with two values of that type, the Hearth type registry shall return the result of that operation, or store it in the first value for the assigning form.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:59`, `crates/bevy_reflect/src/std_traits.rs:209`, `crates/bevy_reflect/src/std_traits.rs:310`, `crates/bevy_reflect/src/std_traits.rs:494`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the add type data of i32
- **WHEN** it is called with 2 and 3
- **THEN** the result is 5

#### Scenario: Assigning form

- **GIVEN** the remainder assigning type data of i32 and a value 7
- **WHEN** it is called with the value and 3
- **THEN** the value becomes 1 and the call succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-066
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-066 fails

### Requirement: HRF-067 Arithmetic type data operand mismatch

If arithmetic type data is called with an operand of another type, then the Hearth type registry shall return both operands as an error, except that an assigning form returns an empty error for a mismatched first operand and the second operand for a mismatched second operand.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:64`, `crates/bevy_reflect/src/std_traits.rs:310`, `crates/bevy_reflect/src/std_traits.rs:315`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the add type data of i32
- **WHEN** it is called with 2 and a string
- **THEN** both operands come back as an error

#### Scenario: Assigning form first operand

- **GIVEN** the add assigning type data of i32
- **WHEN** it is called with a string target and 3
- **THEN** the error carries no operand and the target is unchanged

#### Scenario: Assigning form second operand

- **GIVEN** the add assigning type data of i32 and a value 2
- **WHEN** it is called with the value and a string
- **THEN** the error carries the string and the value stays 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-067
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-067 fails

### Requirement: HRF-068 Automatic registration

Where automatic reflect registration is enabled, when register derived types is called, the Hearth type registry shall register, with their dependencies, every non-generic reflected type that was not marked to opt out of automatic registration.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:789`, `crates/bevy_reflect/derive/src/impls/common.rs:176`, `crates/bevy_reflect/derive/src/impls/common.rs:183`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** types A and B marked for automatic registration and type C that opts out and is not a dependency of A or B
- **WHEN** register derived types is called on an empty registry
- **THEN** A and B are registered and C is not

#### Scenario: Opted-out dependency

- **GIVEN** type A marked for automatic registration with a field of type C, where C opts out
- **WHEN** register derived types is called on an empty registry
- **THEN** C is registered as a dependency of A

#### Scenario: Generic type

- **GIVEN** a generic reflected type Wrapper of T without an opt-out
- **WHEN** register derived types is called on an empty registry
- **THEN** no Wrapper type is registered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-068
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-068 fails

### Requirement: HRF-069 Registering dynamic types is a no-op

When a type is registered whose dependencies include a dynamic enum, tuple struct, struct, map, list, array, tuple or function type, the Hearth type registry shall add no registration for that dynamic type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:748`, `crates/bevy_reflect/src/lib.rs:760`, `crates/bevy_reflect/src/func/dynamic_function.rs:443`, `crates/bevy_reflect/src/lib.rs:2304`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct MyStruct with fields of the dynamic enum, tuple struct, struct, map, list, array and tuple types and a field of type i32
- **WHEN** MyStruct is registered in an empty registry
- **THEN** the registry holds exactly 2 registrations, MyStruct and i32

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-069
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-069 fails

### Requirement: HRF-070 Trait reflection type data

Where a trait is marked for reflection, the Hearth type registry shall provide, for each implementing type T, a type data that returns a reflected value of type T as a shared, mutable or owned trait object, returning none for a value of another type and the original value for an owned one.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/trait_reflection.rs:62`, `crates/bevy_reflect/derive/src/trait_reflection.rs:78`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected trait Speak implemented by Dog and a registry with Dog registered with the Speak type data
- **WHEN** a reflected Dog and a reflected Cat are given to the Speak type data
- **THEN** Dog yields a Speak trait object and Cat yields none

#### Scenario: Owned mismatch

- **GIVEN** the Speak type data of Dog
- **WHEN** a boxed reflected Cat is given to its owned form
- **THEN** the call fails and returns the boxed Cat

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-070
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-070 fails
