# Hearth reflection: the type registry and type data

## ADDED Requirements

### Requirement: HRF-054 Register a type with its dependencies

When a type that is not yet registered is registered, the Hearth type registry shall add its registration with its declared type data and then register each type its registration declares as a dependency, skipping any type already registered.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:202`, `crates/bevy_reflect/src/type_registry.rs:296`, `crates/bevy_reflect/derive/src/registration.rs:18`, `crates/bevy_reflect/src/lib.rs:2234`, `crates/bevy_reflect/src/lib.rs:2329`, `crates/bevy_reflect/src/lib.rs:3367`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo deriving reflection with Default type data, a field of type Option of String and a field of type i32
- **WHEN** Foo is registered in an empty registry
- **THEN** the registry contains Foo, Option of String and i32, and the registration of Foo holds the default type data

#### Scenario: Existing dependency is kept

- **GIVEN** a registry where Bar is registered with default type data added afterwards, and a struct Foo with a field of type Bar
- **WHEN** Foo is registered
- **THEN** the registration of Bar still holds the default type data

#### Scenario: Already registered type

- **GIVEN** a registry where Foo is already registered
- **WHEN** Foo is registered again
- **THEN** no registration is replaced and the dependencies of Foo are not visited again

#### Scenario: Recursive type

- **GIVEN** a struct SelfRecurse with a field of type Vec of SelfRecurse, and an enum RecurseA holding a RecurseB whose field is a Vec of RecurseA
- **WHEN** SelfRecurse and RecurseA are registered
- **THEN** registration terminates and the registry holds SelfRecurse, RecurseA and RecurseB

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-054
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-054 fails

### Requirement: HRF-055 Add missing registrations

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

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:273`, `crates/bevy_reflect/src/type_registry.rs:311`, `crates/bevy_reflect/src/type_registry.rs:514`.

Deviation from Bevy v0.20.1: a short type path that already maps to the type being overwritten stays unambiguous; Bevy marks it ambiguous although it matches one type, contradicting the is_ambiguous documentation at `crates/bevy_reflect/src/type_registry.rs:514` (code at `crates/bevy_reflect/src/type_registry.rs:318`).

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding a registration of Foo with type data A
- **WHEN** a registration of Foo with type data B is overwritten
- **THEN** the registration holds B and not A

#### Scenario: Unregistered type

- **GIVEN** an empty registry
- **WHEN** a registration of Foo is overwritten
- **THEN** Foo is registered and found by its short path Foo

#### Scenario: Repeated short path

- **GIVEN** a registry where Foo is registered and found by its short path Foo
- **WHEN** a registration of Foo is overwritten
- **THEN** the short path Foo is not reported ambiguous and the short path lookup returns Foo

#### Scenario: Ambiguous short path stays ambiguous

- **GIVEN** a registry where a::Foo and b::Foo made the short path Foo ambiguous
- **WHEN** a registration of a::Foo is overwritten
- **THEN** the short path Foo is still reported ambiguous and its lookup returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-056
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-056 fails

### Requirement: HRF-057 Lookup registrations by type, path and short path

The Hearth type registry shall return the registration of a type by its type identity, by its full type path and by its short type path, and return none for an unknown path or for a short type path that has matched more than one registration.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:448`, `crates/bevy_reflect/src/type_registry.rs:466`, `crates/bevy_reflect/src/type_registry.rs:492`, `crates/bevy_reflect/src/type_registry.rs:318`.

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

The Hearth type registry shall store at most one type data value per type data kind in each registration, replace it on insert, read and test it by kind, count all type data values of the registration, iterate them, and iterate the registrations that hold a given type data kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:673`, `crates/bevy_reflect/src/type_registry.rs:681`, `crates/bevy_reflect/src/type_registry.rs:720`, `crates/bevy_reflect/src/type_registry.rs:773`, `crates/bevy_reflect/src/type_registry.rs:790`, `crates/bevy_reflect/src/type_registry.rs:806`, `crates/bevy_reflect/src/type_registry.rs:584`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a new registration of Foo holding no type data
- **WHEN** type data A is inserted twice with different contents and type data B once
- **THEN** the registration reports 2 type data values in total, contains A and B, and A holds the second contents

#### Scenario: Get or insert keeps existing

- **GIVEN** a registration of Foo holding type data A with contents 1
- **WHEN** type data A is requested with a fallback that creates contents 2
- **THEN** the returned and stored A holds contents 1

#### Scenario: Iterate registrations with data

- **GIVEN** a registry where Foo holds type data A and Bar does not
- **WHEN** the registrations with type data A are iterated
- **THEN** only Foo is yielded, paired with its A

#### Scenario: Missing kind

- **GIVEN** a registration of Foo holding only type data A
- **WHEN** type data B is read and tested
- **THEN** the read returns none and the test returns false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-058
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-058 fails

### Requirement: HRF-059 Type data creation with dependencies

When type data is registered on a registration or through the registry for a registered type, the Hearth type registry shall create that type data for the type and insert it together with every type data its creator declares as a dependency.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:695`, `crates/bevy_reflect/src/type_registry.rs:706`, `crates/bevy_reflect/src/type_registry.rs:344`, `crates/bevy_reflect/src/type_registry.rs:364`, `crates/bevy_reflect/src/type_data.rs:136`, `crates/bevy_reflect/src/lib.rs:4206`.

Deviation from Bevy v0.20.1: the registry-level forms also insert the declared type data dependencies; Bevy inserts only the created type data there, contradicting the CreateTypeData documentation that inserting A also inserts its dependency B, `crates/bevy_reflect/src/type_data.rs:136` (code at `crates/bevy_reflect/src/type_registry.rs:352` and `crates/bevy_reflect/src/type_registry.rs:376`).

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a type data ReflectA whose creator declares ReflectB as a dependency, and a struct X listing ReflectA
- **WHEN** X is registered
- **THEN** the registration of X holds both ReflectA and ReflectB

#### Scenario: Plain insert has no dependencies

- **GIVEN** the same type data ReflectA
- **WHEN** a created ReflectA is inserted directly into the registration of X
- **THEN** the registration holds ReflectA and not ReflectB

#### Scenario: Registry-level registration

- **GIVEN** a registry holding Foo and the same type data ReflectA
- **WHEN** ReflectA is registered for Foo through the registry
- **THEN** the registration of Foo holds both ReflectA and ReflectB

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

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:395`, `crates/bevy_reflect/src/type_registry.rs:423`, `crates/bevy_reflect/src/convert.rs:88`, `crates/bevy_reflect/src/convert.rs:72`, `crates/bevy_reflect/src/convert.rs:136`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding i32 and String
- **WHEN** a conversion from i32 to String is registered
- **THEN** the conversion type data of String converts 12345 to the string 12345

#### Scenario: Failed conversion returns input

- **GIVEN** a registry holding i32 and String and a conversion from String to i32 that fails on text that is not a number
- **WHEN** the strings 12345 and qqqqq are converted to i32
- **THEN** 12345 gives the integer 12345, and the conversion of qqqqq fails and returns the string qqqqq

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

If a type conversion or an into conversion is registered for a target type that is not registered, then the Hearth type registry shall leave the registry unchanged and report an error that names the target type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:401`, `crates/bevy_reflect/src/type_registry.rs:428`.

Deviation from Bevy v0.20.1: Bevy panics here, which stops the process (Q5-rule), `crates/bevy_reflect/src/type_registry.rs:402` and `crates/bevy_reflect/src/type_registry.rs:429`; Hearth reports an error instead.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty registry
- **WHEN** a conversion from i32 to String is registered
- **THEN** the call reports an error naming alloc::string::String and the registry stays empty

#### Scenario: Into conversion

- **GIVEN** an empty registry
- **WHEN** an into conversion from u8 to u32 is registered
- **THEN** the call reports an error naming u32 and the registry stays empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-062
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-062 fails

### Requirement: HRF-063 Reflect from erased storage

When the from-pointer type data of type T is given a shared, mutable, owned or reference-counted type-erased value whose runtime type is T, the Hearth type registry shall return that value as a reflected value of the same kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:997`, `crates/bevy_reflect/src/type_registry.rs:1014`, `crates/bevy_reflect/src/type_registry.rs:1033`, `crates/bevy_reflect/src/type_registry.rs:1052`.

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

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:998`, `crates/bevy_reflect/src/type_registry.rs:1015`, `crates/bevy_reflect/src/type_registry.rs:1034`, `crates/bevy_reflect/src/type_registry.rs:1053`.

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

Known Bevy quirk: the division and remainder forms call the type's own operator, so an integer division or remainder by zero stops with that operator's panic, `crates/bevy_reflect/src/std_traits.rs:225`, `crates/bevy_reflect/src/std_traits.rs:276`.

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

If value-returning arithmetic type data is called with an operand of another type, then the Hearth type registry shall return both operands unchanged as the error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:63`, `crates/bevy_reflect/src/std_traits.rs:72`, `crates/bevy_reflect/src/impls/core/primitives.rs:952`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the add type data of i32
- **WHEN** it is called with 2 and a string
- **THEN** both operands come back as the error, 2 first and the string second

#### Scenario: Mismatched first operand

- **GIVEN** the divide type data of i32
- **WHEN** it is called with a string and 3
- **THEN** both operands come back as the error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-067
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-067 fails

### Requirement: HRF-068 Automatic registration

Where automatic reflect registration is enabled, when register derived types is called, the Hearth type registry shall register, with their dependencies, every non-generic reflected type that was not marked to opt out of automatic registration.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:789`, `crates/bevy_reflect/src/lib.rs:845`, `crates/bevy_reflect/src/type_registry.rs:161`, `crates/bevy_reflect/derive/src/impls/common.rs:176`, `crates/bevy_reflect/derive/src/impls/common.rs:183`.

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

- **GIVEN** a generic reflected type Wrapper of T without an opt-out that is not a field of any type marked for automatic registration
- **WHEN** register derived types is called on an empty registry
- **THEN** no Wrapper type is registered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-068
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-068 fails

### Requirement: HRF-069 Skip dynamic type dependencies during registration

When a type is registered whose dependencies include a dynamic enum, tuple struct, struct, map, list, array or tuple type, the Hearth type registry shall add no registration for that dynamic type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/lib.rs:748`, `crates/bevy_reflect/src/lib.rs:760`, `crates/bevy_reflect/src/lib.rs:2304`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a tuple struct MyStruct declaring from reflect false with fields of the dynamic enum, tuple struct, struct, map, list, array and tuple types and a field of type i32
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

### Requirement: HRF-221 Registry type data for an unregistered type

If type data is registered through the registry for a type that is not registered, then the Hearth type registry shall leave the registry unchanged and report an error that names the type path of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:344`, `crates/bevy_reflect/src/type_registry.rs:364`.

Deviation from Bevy v0.20.1: Bevy panics here, which stops the process (Q5-rule), `crates/bevy_reflect/src/type_registry.rs:345` and `crates/bevy_reflect/src/type_registry.rs:368`; Hearth reports an error instead.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty registry and the default type data
- **WHEN** the default type data is registered for Foo through the registry
- **THEN** the call reports an error naming the type path of Foo and the registry stays empty

#### Scenario: Form with input

- **GIVEN** an empty registry
- **WHEN** type data with an input is registered for Foo through the registry
- **THEN** the call reports an error naming the type path of Foo and the registry stays empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-221
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-221 fails

### Requirement: HRF-222 Arithmetic assigning type data operand mismatch

If assigning arithmetic type data is called with an operand of another type, then the Hearth type registry shall leave the target unchanged and return an empty error for a mismatched target or the second operand for a mismatched second operand.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/std_traits.rs:310`, `crates/bevy_reflect/src/std_traits.rs:314`, `crates/bevy_reflect/src/std_traits.rs:319`, `crates/bevy_reflect/src/impls/core/primitives.rs:954`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the add assigning type data of i32
- **WHEN** it is called with a string target and 3
- **THEN** the error carries no operand and the target is unchanged

#### Scenario: Mismatched second operand

- **GIVEN** the add assigning type data of i32 and a value 2
- **WHEN** it is called with the value and a string
- **THEN** the error carries the string and the value stays 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-222
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-222 fails

### Requirement: HRF-223 Skip dynamic function dependencies during registration

Where function reflection is enabled, the Hearth type registry shall add no registration for a dynamic function type that a registered type declares as a dependency.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/func/dynamic_function.rs:443`, `crates/bevy_reflect/src/lib.rs:603`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** function reflection enabled and a struct Holder with a field of the dynamic function type and a field of type i32
- **WHEN** Holder is registered in an empty registry
- **THEN** the registry holds exactly 2 registrations, Holder and i32

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-223
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-223 fails
