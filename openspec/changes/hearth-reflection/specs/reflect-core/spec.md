# Hearth reflection: reflected values and their operations

## ADDED Requirements

### Requirement: HRF-001 Reflect kind views

When a reflected value is asked for its reflect view, the Hearth reflect module shall return, for shared, mutable and owned access, the view variant of its kind: struct, tuple struct, tuple, list, array, map, set, enum, opaque, or function with the functions feature.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:236`, `crates/bevy_reflect/src/kind.rs:97`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected Some(123) option value
- **WHEN** its shared, mutable and owned reflect views are taken
- **THEN** each view is the enum variant, casting the owned view to an enum succeeds and the reflect kind is enum

#### Scenario: Function kind is feature gated

- **GIVEN** a Hearth build without the functions feature
- **WHEN** the reflect kinds are listed
- **THEN** no function kind and no function view variant exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-001
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-001 fails

### Requirement: HRF-002 Kind view cast mismatch

If a reflect view is cast to a kind other than its own, then the Hearth reflect module shall return a kind mismatch error that names the expected and the received kind.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/kind.rs:163`, `crates/bevy_reflect/src/kind.rs:139`, `crates/bevy_reflect/src/kind.rs:381`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the reflect view of a list value holding 1, 2 and 3
- **WHEN** the view is cast to an array view
- **THEN** a kind mismatch error reports expected array and received list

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

If a reflected value is downcast to a type other than its concrete type, then the Hearth reflect module shall return no value for a downcast by reference and return the original value unchanged for a consuming downcast.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:502`, `crates/bevy_reflect/src/reflect.rs:582`, `crates/bevy_reflect/src/reflect.rs:478`, `crates/bevy_reflect/src/reflect.rs:542`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected value holding the integer 123
- **WHEN** it is downcast to a string type
- **THEN** the downcast yields no value

#### Scenario: Consuming downcast returns the value

- **GIVEN** an owned reflected value holding the integer 123
- **WHEN** it is downcast by value to a string type
- **THEN** the downcast fails and returns the original value holding 123

#### Scenario: Dynamic value is not its represented type

- **GIVEN** a dynamic struct that represents struct Foo
- **WHEN** it is downcast by reference to Foo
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

When a reflected value is applied to a target of the same kind, the Hearth reflect module shall update the target in place, applying matching fields and elements recursively, appending extra list elements and making map and set entries match the applied value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:211`, `crates/bevy_reflect/src/list.rs:461`, `crates/bevy_reflect/src/map.rs:599`, `crates/bevy_reflect/src/set.rs:483`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with a = 1, list c = [1, 2] and map d = {1: 1, 2: 2}, and a dynamic struct with a = 2, b = 2, c = [3, 4, 5] and d = {2: 3, 3: 4}
- **WHEN** the dynamic struct is applied to the struct
- **THEN** a is 2, c is [3, 4, 5], d is {2: 3, 3: 4}, the patch field b with no target field is ignored and all other fields keep their values

#### Scenario: Shorter list keeps the tail

- **GIVEN** a list target [1, 2, 3] and an applied list [9]
- **WHEN** the list is applied
- **THEN** the target is [9, 2, 3]

#### Scenario: Apply panics on mismatch

- **GIVEN** a struct target and a list value
- **WHEN** the list is applied with apply
- **THEN** apply panics with the try apply error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-007
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-007 fails

### Requirement: HRF-008 Try apply reports mismatches

If try apply cannot apply a reflected value to a target, then the Hearth reflect module shall return an apply error for mismatched kinds, mismatched types, different array sizes, a missing enum field, an unknown variant or a clone failure.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:22`, `crates/bevy_reflect/derive/src/impls/structs.rs:160`, `crates/bevy_reflect/src/array.rs:442`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct target and an enum value
- **WHEN** the enum is applied to the struct with try apply
- **THEN** a mismatched-kinds error reports from kind enum and to kind struct

#### Scenario: Array size mismatch

- **GIVEN** an array target of 2 elements and an array value of 3 elements
- **WHEN** the array is applied with try apply
- **THEN** a different-size error reports from size 3 and to size 2

#### Scenario: Opaque type mismatch

- **GIVEN** an integer target and a string value
- **WHEN** the string is applied with try apply
- **THEN** a mismatched-types error names the string and integer type paths

#### Scenario: Partial mutation is allowed

- **GIVEN** a struct target whose first field applies and second field mismatches
- **WHEN** try apply returns an error
- **THEN** the first field may already be changed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-008
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-008 fails

### Requirement: HRF-009 Set replaces a value of the same type

When a reflected value of the same concrete type is set into a reflected target, the Hearth reflect module shall replace the target with that value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:649`, `crates/bevy_reflect/derive/src/impls/common.rs:71`, `crates/bevy_reflect/src/reflect.rs:555`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected enum target holding variant B(123, 321)
- **WHEN** a value B(321, 123) of the same enum type is set into it
- **THEN** the target holds B(321, 123)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-009
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-009 fails

### Requirement: HRF-010 Set with another type

If a reflected value of a different concrete type is set into a reflected target, then the Hearth reflect module shall return the given value and leave the target unchanged.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:649`, `crates/bevy_reflect/derive/src/impls/common.rs:71`, `crates/bevy_reflect/src/reflect.rs:555`.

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

The Hearth reflect module shall provide for every reflected value its represented type, kind views, dynamic flag, full reflect conversion, apply, try apply, to dynamic, reflect clone, debug formatting, and hash, equality and ordering that default to no answer.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:106`, `crates/bevy_reflect/src/reflect.rs:344`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an opaque value whose type registers no hash, equality or ordering
- **WHEN** hash, equality with itself and ordering with itself are called
- **THEN** each call returns no answer and is dynamic returns false

#### Scenario: Every kind supports the contract

- **GIVEN** a value of each reflect kind
- **WHEN** each operation of the contract is called
- **THEN** every call returns a result without a missing-operation failure

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-011
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-011 fails

### Requirement: HRF-012 To dynamic keeps the represented type

When a reflected value is converted to its dynamic form, the Hearth reflect module shall return a dynamic value of the same kind and represented type with converted contents, cloning opaque values, or the clone error of any uncloneable nested opaque value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:285`, `crates/bevy_reflect/derive/src/impls/structs.rs:133`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo value with fields a and b
- **WHEN** it is converted to its dynamic form
- **THEN** the result is a dynamic struct with equal fields, is dynamic, and its represented type is Foo

#### Scenario: Opaque value is cloned

- **GIVEN** an integer value 7
- **WHEN** it is converted to its dynamic form
- **THEN** the result is a concrete integer 7 that is not dynamic

#### Scenario: Uncloneable opaque field fails the conversion

- **GIVEN** a struct holding an opaque field whose type has no reflect clone
- **WHEN** the struct is converted to its dynamic form
- **THEN** a not-implemented clone error naming the field type path is returned and no partial result

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-012
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-012 fails

### Requirement: HRF-013 Represented type must match the kind

If a dynamic value is given a represented type whose kind differs from the dynamic value kind, then the Hearth reflect module shall panic with a message that names the expected type info kind and the received type info.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:321`, `crates/bevy_reflect/src/array.rs:196`, `crates/bevy_reflect/src/list.rs:200`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic array built from [123, 123]
- **WHEN** its represented type is set to the [i32; 2] type and then to the (i32, i32) type
- **THEN** the array type is accepted and the tuple type panics with expected TypeInfo::Array but received

#### Scenario: No represented type is allowed

- **GIVEN** a dynamic struct
- **WHEN** its represented type is cleared
- **THEN** the call succeeds and the struct represents no type

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-013
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-013 fails

### Requirement: HRF-014 Reflect clone of a value

When a reflected value is cloned with reflect clone, the Hearth reflect module shall return a new concrete value of the same type, using the container-level clone function of the type, or else cloning each field with reflect clone or its field clone attribute.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/derive_data.rs:702`, `crates/bevy_reflect/derive/src/container_attributes.rs:616`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a generic tuple struct Foo(123, PhantomData) whose second field is ignored with a clone attribute
- **WHEN** the value is cloned with reflect clone
- **THEN** the clone is a Foo with equal fields

#### Scenario: Container clone takes precedence

- **GIVEN** a type with a container clone function and a field clone attribute
- **WHEN** it is cloned with reflect clone
- **THEN** the container clone function produces the result

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-014
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-014 fails

### Requirement: HRF-015 Reflect clone errors

If a reflected value cannot be cloned with reflect clone, then the Hearth reflect module shall return a not-implemented clone error with the type path, or for an ignored field without a clone attribute a field-not-cloneable error with field, optional variant and container type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:320`, `crates/bevy_reflect/derive/src/derive_data.rs:722`, `crates/bevy_reflect/derive/src/enum_utility.rs:364`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Bar with an ignored field value that has no clone attribute
- **WHEN** Bar is cloned with reflect clone
- **THEN** a field-not-cloneable error names field value, no variant and the Bar type path

#### Scenario: Enum variant field

- **GIVEN** an enum Baz in variant Tuple whose ignored field 0 has no clone attribute
- **WHEN** it is cloned with reflect clone
- **THEN** a field-not-cloneable error names field 0, variant Tuple and the Baz type path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-015
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-015 fails

### Requirement: HRF-016 Reflect partial equality

When two reflected values are compared for equality, the Hearth reflect module shall compare structured kinds part by part, return false for a different kind or size, use the registered equality of opaque values, and return no answer for any part without equality.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:605`, `crates/bevy_reflect/src/list.rs:486`, `crates/bevy_reflect/derive/src/container_attributes.rs:552`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two struct values that differ in one nested field and a third equal to the first
- **WHEN** the first is compared with the second and with the third
- **THEN** the comparisons return false and true

#### Scenario: Kind mismatch is false

- **GIVEN** a list value [1] and a struct value
- **WHEN** they are compared for equality
- **THEN** the comparison returns false

#### Scenario: Opaque without equality

- **GIVEN** two structs whose field holds an opaque value without registered equality
- **WHEN** they are compared for equality
- **THEN** the comparison returns no answer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-016
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-016 fails

### Requirement: HRF-017 Reflect partial ordering

When two reflected values are ordered, the Hearth reflect module shall order sequences and maps lexicographically then by length, order structs, tuples and same-variant enums field by field, comparing struct fields in differing orders by name, and give no ordering for mismatched kinds, struct or tuple sizes or variant names, NaN, values without ordering, or reordered fields whose comparisons disagree.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/list.rs:510`, `crates/bevy_reflect/src/map.rs:513`, `crates/bevy_reflect/src/structs.rs:633`, `crates/bevy_reflect/src/structs.rs:662`, `crates/bevy_reflect/src/enums/helpers.rs:98`, `crates/bevy_reflect/src/tuple.rs:468`.

Known Bevy quirk: different variant names give no ordering although the doc comment at `crates/bevy_reflect/src/enums/helpers.rs:96` says variants order by index; the code at `crates/bevy_reflect/src/enums/helpers.rs:105` and the test at `crates/bevy_reflect/src/lib.rs:1702` pin no ordering.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** tuples (1, 2) and (1, 3), and a struct holding a NaN float
- **WHEN** each pair is ordered
- **THEN** the tuples order as less and the NaN struct returns no ordering

#### Scenario: Different enum variants

- **GIVEN** enum values Top and Center of the same enum without a reflect ordering attribute
- **WHEN** they are ordered
- **THEN** no ordering is returned

#### Scenario: Reordered struct fields disagree

- **GIVEN** a struct S with a = 1 and b = 0, and a dynamic struct with b = 1 inserted before a = 0
- **WHEN** they are ordered
- **THEN** no ordering is returned

#### Scenario: Tuple length mismatch

- **GIVEN** tuples (1, 2) and (1, 2, 3)
- **WHEN** they are ordered
- **THEN** no ordering is returned

#### Scenario: List length decides a tie

- **GIVEN** lists [1, 2] and [1, 2, 3]
- **WHEN** they are ordered
- **THEN** the result is less

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-017
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-017 fails

### Requirement: HRF-018 Reflect hash

When a reflected value is hashed, the Hearth reflect module shall return a hash from the fixed reflect hasher over the type identity and contents, equal for equal values of one type, and return no hash for a type or contained value without a registered hash.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/utility.rs:306`, `crates/bevy_reflect/src/list.rs:425`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** two equal lists [1, 2] and a derived struct Foo with field a = 1 and no hash attribute
- **WHEN** each is hashed
- **THEN** the lists give the same hash and Foo gives no hash

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-018
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-018 fails

### Requirement: HRF-019 Reflect debug formatting

When a reflected value is debug formatted, the Hearth reflect module shall write the debug layout of its kind with the represented type path, use a registered or custom debug function of the type, and write Reflect with the type path in parentheses for an opaque value without debug.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:371`, `crates/bevy_reflect/src/structs.rs:753`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct my_crate::Foo with fields a = 1 and b = list of 2 and 3
- **WHEN** it is debug formatted
- **THEN** the text equals my_crate::Foo { a: 1, b: [2, 3] }

#### Scenario: Custom debug function

- **GIVEN** a struct Foo with a custom debug function that writes 123
- **WHEN** it is debug formatted
- **THEN** the text equals 123

#### Scenario: Dynamic struct without a type

- **GIVEN** a dynamic struct with field a = 13 and no represented type
- **WHEN** it is debug formatted
- **THEN** the struct name is written as _

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-019
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-019 fails

### Requirement: HRF-020 Reflect display formatting

When a reflected value is display formatted, the Hearth reflect module shall prefix structs, tuple structs and enums with their full type path or an unknown placeholder for a value with no represented type, write opaque values as debug text, indent two spaces per level, collapse empty containers and truncate a type repeated among its ancestors.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/display.rs:54`, `crates/bevy_reflect/src/display.rs:104`, `crates/bevy_reflect/src/display.rs:424`, `crates/bevy_reflect/src/display.rs:432`, `crates/bevy_reflect/src/display.rs:471`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Outer with name hello, an inner struct and a list [10, 20], and a type that contains itself
- **WHEN** both are display formatted
- **THEN** nested entries are indented two spaces per level, the list has no type path, and the recursive value is written as its type path followed by { ... }

#### Scenario: Empty containers

- **GIVEN** an empty struct, an empty list and an empty map
- **WHEN** each is display formatted
- **THEN** the outputs are the type path with {}, [] and {}

#### Scenario: Struct without a represented type

- **GIVEN** a dynamic struct with x = 1 and y = 2 and no represented type
- **WHEN** it is display formatted
- **THEN** the struct is prefixed with the Unknown Struct placeholder in angle brackets and x: 1 and y: 2 are written on their own lines indented two spaces

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-020
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-020 fails

### Requirement: HRF-021 From reflect constructs concrete values

When from reflect is called for type T with a reflected value of the kind of T, the Hearth reflect module shall build a T from its fields, using defaults for ignored fields, for absent fields with a field default and for every absent field of a type with a container default, and return no value for another kind or an absent required field.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/from_reflect.rs:203`, `crates/bevy_reflect/derive/src/from_reflect.rs:144`, `crates/bevy_reflect/derive/src/from_reflect.rs:166`, `crates/bevy_reflect/derive/src/from_reflect.rs:284`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct with field a only and a type Foo whose field b has a default attribute
- **WHEN** Foo is built from the dynamic struct
- **THEN** Foo has the given a and the default b, and a dynamic list gives no value

#### Scenario: Required field missing

- **GIVEN** a dynamic struct with no fields and a type whose field a has no default attribute
- **WHEN** the type is built from the dynamic struct
- **THEN** no value is returned

#### Scenario: Container default fills absent fields

- **GIVEN** a type MyStruct with a container default of foo = Hello and ignored bar = 123, and an empty dynamic struct
- **WHEN** MyStruct is built from the dynamic struct
- **THEN** the result has foo = Hello and bar = 123

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-021
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-021 fails

### Requirement: HRF-022 Reflect upcasts

The Hearth reflect module shall convert any concrete reflected value into its full reflect form and into its partial reflect form without changing the value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:446`, `crates/bevy_reflect/src/reflect.rs:131`, `crates/bevy_reflect/src/reflect.rs:637`, `crates/bevy_reflect/derive/src/impls/common.rs:133`.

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

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:146`, `crates/bevy_reflect/src/structs.rs:489`.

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

When a conversion from type A to type B is registered and a reflected A is converted with the conversion type data of B, the Hearth reflect module shall return the converted B value, or the original A value as an error for a failed conversion.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/convert.rs:72`, `crates/bevy_reflect/src/convert.rs:136`, `crates/bevy_reflect/src/type_registry.rs:401`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry with a conversion from i32 to String
- **WHEN** the conversion type data of String converts 12345
- **THEN** the result is the string 12345

#### Scenario: Conversion function fails

- **GIVEN** a registry with a conversion from String to i32 that parses the string
- **WHEN** the conversion type data of i32 converts qqqqq
- **THEN** the string qqqqq is returned as an error

#### Scenario: Target type not registered

- **GIVEN** a registry without type B
- **WHEN** a conversion into B is registered
- **THEN** registration panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-024
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-024 fails

### Requirement: HRF-025 Conversion from an unregistered type

If a reflected value of a type without a registered conversion is converted with conversion type data, then the Hearth reflect module shall return the input value as an error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/convert.rs:79`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry where i32 has conversion type data with no conversions
- **WHEN** the conversion type data of i32 converts the string 12345
- **THEN** the string 12345 is returned as an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-025
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-025 fails
