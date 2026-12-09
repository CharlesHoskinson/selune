# Hearth reflection: reflected values and their operations

## ADDED Requirements

### Requirement: HRF-001 Reflect kind views

When a reflected value is asked for its reflect view, the Hearth reflect module shall return the view variant of the value kind, one of struct, tuple struct, tuple, list, array, map, set, enum, function or opaque, for shared, mutable and owned access.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/kind.rs:20`, `crates/bevy_reflect/src/kind.rs:183`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected struct value
- **WHEN** its shared, mutable and owned reflect views are taken
- **THEN** each view is the struct variant and the reflect kind is struct

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-001
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-001 fails

### Requirement: HRF-002 Kind view cast mismatch

If a reflect view is cast to a kind other than its own, then the Hearth reflect module shall return a kind mismatch error that names the expected and the received kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/kind.rs:139`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the reflect view of a list value
- **WHEN** the view is cast to a struct view
- **THEN** a kind mismatch error reports expected struct and received list

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-002
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-002 fails

### Requirement: HRF-003 Downcast to a concrete type

When a reflected value whose concrete type is T is downcast to type T, the Hearth reflect module shall return the value as T.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:582`, `crates/bevy_reflect/src/reflect.rs:502`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected value holding the integer 123
- **WHEN** it is downcast to an integer type
- **THEN** the downcast yields 123

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-003
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-003 fails

### Requirement: HRF-004 Downcast to another type

If a reflected value is downcast to a type other than its concrete type, then the Hearth reflect module shall return no value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:502`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected value holding the integer 123
- **WHEN** it is downcast to a string type
- **THEN** the downcast yields no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-004
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-004 fails

### Requirement: HRF-005 Take a concrete value

When an owned reflected value whose concrete type is T is taken as type T, the Hearth reflect module shall return the value of type T.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:555`, `crates/bevy_reflect/src/reflect.rs:492`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an owned reflected value holding a struct Foo
- **WHEN** it is taken as Foo
- **THEN** the take returns the Foo value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-005
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-005 fails

### Requirement: HRF-006 Take as another type

If an owned reflected value is taken as a type other than its concrete type, then the Hearth reflect module shall return the unchanged owned reflected value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:492`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an owned reflected value holding a struct Foo
- **WHEN** it is taken as Bar
- **THEN** the take returns the original reflected value holding Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-006
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-006 fails

### Requirement: HRF-007 Apply patches a value

When a reflected value is applied to a target of the same kind, the Hearth reflect module shall overwrite each target field, element or entry that the applied value holds and leave every other part of the target unchanged.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct value with a nested struct, a list and a map, and a dynamic struct holding new values for one nested field, a longer list and one map entry
- **WHEN** the dynamic struct is applied to the struct value
- **THEN** the named nested field, the list and the map entry change and all other fields keep their values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-007
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-007 fails

### Requirement: HRF-008 Try apply reports mismatches

If a reflected value is applied with try apply to a target of a different kind, a different type or a different array size, then the Hearth reflect module shall return an apply error that names the mismatch.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:22`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct target and a list value
- **WHEN** the list is applied to the struct with try apply
- **THEN** a mismatched-kinds error reports list and struct

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-008
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-008 fails

### Requirement: HRF-009 Set replaces a value of the same type

When a reflected value of the same concrete type is set into a reflected target, the Hearth reflect module shall replace the target with that value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:429`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected integer target holding 1
- **WHEN** an integer 2 is set into it
- **THEN** the target holds 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-009
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-009 fails

### Requirement: HRF-010 Set with another type

If a reflected value of a different concrete type is set into a reflected target, then the Hearth reflect module shall return the given value and leave the target unchanged.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:429`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected integer target holding 2
- **WHEN** a string is set into it
- **THEN** the call returns the string and the target still holds 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-010
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-010 fails

### Requirement: HRF-011 Partial reflect contract

The Hearth reflect module shall provide for every reflected value its represented type information, its reflect kind, its dynamic flag and the operations apply, try apply, to dynamic, clone, hash, equality, ordering and debug formatting.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a value of each reflect kind
- **WHEN** each operation of the contract is called
- **THEN** every call returns a result without a missing-operation failure

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-011
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-011 fails

### Requirement: HRF-012 To dynamic keeps the represented type

When a concrete reflected value is converted to its dynamic form, the Hearth reflect module shall return a dynamic value of the same kind that holds equal contents, reports itself as dynamic and represents the type information of the source type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo value with fields a and b
- **WHEN** it is converted to its dynamic form
- **THEN** the result is a dynamic struct with equal fields, is dynamic, and its represented type is Foo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-012
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-012 fails

### Requirement: HRF-013 Represented type must match the kind

If a dynamic value is given a represented type whose kind differs from the dynamic value kind, then the Hearth reflect module shall reject the represented type with a panic that names both kinds.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:321`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct
- **WHEN** its represented type is set to a struct type and then to a list type
- **THEN** the struct type is accepted and the list type is rejected

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-013
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-013 fails

### Requirement: HRF-014 Reflect clone of a value

When a reflected value is cloned with reflect clone, the Hearth reflect module shall return a new concrete value of the same type that equals the source, produced by the custom clone function of the type in the case that the type declares one.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`, `crates/bevy_reflect/src/error.rs:9`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic struct value whose type derives reflection with a clone attribute
- **WHEN** the value is cloned with reflect clone
- **THEN** the clone has the same concrete type and equal fields

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-014
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-014 fails

### Requirement: HRF-015 Reflect clone errors

If a reflected value cannot be cloned because its type has no clone implementation, opts out of cloning or holds an ignored field without a clone attribute, then the Hearth reflect module shall return a clone error that names the type path and, for a field, the field and variant.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/error.rs:9`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with an ignored field that has no clone attribute
- **WHEN** the struct is cloned with reflect clone
- **THEN** a field-not-cloneable error names the field and the struct type path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-015
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-015 fails

### Requirement: HRF-016 Reflect partial equality

When two reflected values are compared for equality, the Hearth reflect module shall compare structured kinds field by field, element by element or entry by entry, compare opaque values with their registered equality, and return no answer for an opaque type without equality.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`, `crates/bevy_reflect/src/structs.rs:605`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two struct values that differ in one nested field and a third equal to the first
- **WHEN** the first is compared with the second and with the third
- **THEN** the comparisons return false and true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-016
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-016 fails

### Requirement: HRF-017 Reflect partial ordering

When two reflected values are ordered, the Hearth reflect module shall order structured kinds lexicographically by field, element, entry or variant index, order opaque values with their registered ordering, and give no ordering for opaque values without ordering, for NaN floats and for mismatched kinds or variant shapes.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`, `crates/bevy_reflect/src/lib.rs:1471`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** tuples (1, 2) and (1, 3), and a struct holding a NaN float
- **WHEN** each pair is ordered
- **THEN** the tuples order as less and the NaN struct returns no ordering

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-017
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-017 fails

### Requirement: HRF-018 Reflect hash

When a reflected value is hashed, the Hearth reflect module shall return a hash computed with the fixed reflect hasher from the value contents, equal for equal values, and return no hash for a value whose type registers no hash.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/utility.rs:306`, `crates/bevy_reflect/src/list.rs:425`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two equal list values and an opaque value without hash support
- **WHEN** each is hashed
- **THEN** the lists give the same hash and the opaque value gives no hash

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-018
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-018 fails

### Requirement: HRF-019 Reflect debug formatting

When a reflected value is debug formatted, the Hearth reflect module shall write the value in the debug layout of its kind or, for a type that declares a custom debug function, the output of that function.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:753`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with fields a = 1 and b = list of 2 and 3
- **WHEN** it is debug formatted
- **THEN** the text equals the struct debug layout Foo { a: 1, b: [2, 3] }

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-019
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-019 fails

### Requirement: HRF-020 Reflect display formatting

When a reflected value is display formatted, the Hearth reflect module shall write each nested value with its full type path, one indentation level per nesting level, collapsed empty containers, and a truncated form for a type already present among its ancestors.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/display.rs:568`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct that contains a list of structs and a type that contains itself
- **WHEN** both are display formatted
- **THEN** nested values are indented per level and the recursive value is cut to its type path with an ellipsis

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-020
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-020 fails

### Requirement: HRF-021 From reflect constructs concrete values

When from reflect is called for type T with a reflected value of matching shape, the Hearth reflect module shall build a T from the value, filling ignored and missing fields from their declared defaults, and return no value for a mismatched shape.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/from_reflect.rs:29`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct with field a only and a type Foo whose field b has a default attribute
- **WHEN** Foo is built from the dynamic struct
- **THEN** Foo has the given a and the default b, and a dynamic list gives no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-021
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-021 fails

### Requirement: HRF-022 Reflect upcasts

The Hearth reflect module shall convert any concrete reflected value into its full reflect form and into its partial reflect form without changing the value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflectable.rs:31`, `crates/bevy_reflect/src/reflect.rs:429`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a concrete struct value
- **WHEN** it is converted into full reflect and into partial reflect
- **THEN** both forms hold the same contents and report the same type path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-022
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-022 fails

### Requirement: HRF-023 Dynamic values are partial only

If a dynamic value without a concrete type is converted to full reflect, then the Hearth reflect module shall return the value unchanged as a conversion failure.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct
- **WHEN** it is converted to full reflect
- **THEN** the conversion fails and returns the dynamic struct

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-023
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-023 fails

### Requirement: HRF-024 Type conversion type data

When a conversion from type A to type B is registered and a reflected A is converted with the conversion type data of B, the Hearth reflect module shall return the converted B value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/convert.rs:36`, `crates/bevy_reflect/src/convert.rs:72`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry with a conversion from i32 to String and from f32 and u32 to i32
- **WHEN** the conversion type data of String converts 12345
- **THEN** the result is the string 12345

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-024
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-024 fails

### Requirement: HRF-025 Conversion from an unregistered type

If a reflected value of a type without a registered conversion is converted with conversion type data, then the Hearth reflect module shall return the input value as an error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/convert.rs:256`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry with a conversion from i32 to String only
- **WHEN** the conversion type data of String converts a float
- **THEN** the float is returned as an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-025
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-025 fails
