# Hearth reflection: structs, tuples, lists, arrays, maps, sets and enums

## ADDED Requirements

### Requirement: HRF-026 Struct field access

The Hearth reflect module shall give access to each field of a reflected struct by name and by declaration index, report the field count and field names, and iterate the fields in declaration order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:50`, `crates/bevy_reflect/src/structs.rs:270`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with fields a = 1 and b = 2
- **WHEN** field b is read by name, field 0 by index, and all fields are iterated
- **THEN** b gives 2, index 0 gives 1, the count is 2 and iteration yields a then b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-026
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-026 fails

### Requirement: HRF-027 Dynamic struct editing

When a field is inserted into or removed from a dynamic struct by name, by index or by predicate, the Hearth reflect module shall update the field values, names and name-to-index map so that every remaining field keeps its relative order and is reachable by name and index.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:306`, `crates/bevy_reflect/src/structs.rs:359`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct with fields a, b and c
- **WHEN** field b is removed by name and then a field at index 0 is removed
- **THEN** only c remains, at index 0, reachable by name c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-027
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-027 fails

### Requirement: HRF-028 Tuple struct field access

The Hearth reflect module shall give access to each field of a reflected tuple struct by index, report the field count and iterate the fields in declaration order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/tuple_struct.rs:46`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a tuple struct Pair(1, 2)
- **WHEN** field 1 is read and the fields are iterated
- **THEN** field 1 gives 2 and iteration yields 1 then 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-028
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-028 fails

### Requirement: HRF-029 Tuple field access

The Hearth reflect module shall give access to each element of a reflected tuple by index, report the element count, iterate the elements in order and append elements to a dynamic tuple.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/tuple.rs:43`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a tuple (1, true, 3.5)
- **WHEN** element 2 is read and a dynamic tuple of it gets one more element
- **THEN** element 2 gives 3.5 and the dynamic tuple has 4 elements

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-029
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-029 fails

### Requirement: HRF-030 List operations

The Hearth reflect module shall give a reflected list indexed get, insert, remove, push, pop, length and in-order iteration with the semantics of the underlying sequence.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/list.rs:59`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected list [1, 2, 3]
- **WHEN** 4 is pushed, index 0 is removed and the list is iterated
- **THEN** the list is [2, 3, 4] and iteration yields 2, 3, 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-030
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-030 fails

### Requirement: HRF-031 List apply

When a list value is applied to a reflected list, the Hearth reflect module shall apply each element of the value to the element at the same index and append clones of the excess elements of the value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/list.rs:444`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a target list [1, 2] and a value list [5, 6, 7]
- **WHEN** the value is applied
- **THEN** the target is [5, 6, 7]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-031
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-031 fails

### Requirement: HRF-032 Array operations

The Hearth reflect module shall give a reflected fixed-size array indexed get, length and in-order iteration, and apply an array value of equal length element by element.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/array.rs:55`, `crates/bevy_reflect/src/array.rs:411`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected array of length 3 and an array value of length 3
- **WHEN** the value is applied
- **THEN** each element equals the value element at the same index

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-032
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-032 fails

### Requirement: HRF-033 Array size mismatch

If an array value of a different length is applied to a reflected array with try apply, then the Hearth reflect module shall return a different-size error with both lengths.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:22`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected array of length 3 and an array value of length 4
- **WHEN** the value is applied with try apply
- **THEN** a different-size error reports 4 and 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-033
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-033 fails

### Requirement: HRF-034 Map operations

The Hearth reflect module shall give a reflected map get by key, insert, remove, length and iteration over its entries with the semantics of the underlying map.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/map.rs:53`, `crates/bevy_reflect/src/map.rs:226`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic map into which keys a, b and c are inserted
- **WHEN** key a is removed and the map is iterated
- **THEN** the map has 2 entries, remove returned the old value of a, and iteration yields b and c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-034
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-034 fails

### Requirement: HRF-035 Map apply

When a map value is applied to a reflected map, the Hearth reflect module shall apply each value entry to the target entry with the same key, insert clones of entries missing from the target and remove target entries whose keys the value lacks.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/map.rs:581`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a target map {a: 1, b: 2} and a value map {b: 5, c: 6}
- **WHEN** the value is applied
- **THEN** the target is {b: 5, c: 6}

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-035
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-035 fails

### Requirement: HRF-036 Set operations

The Hearth reflect module shall give a reflected set insert, remove, contains, length and iteration over its values, and apply a set value by making the target hold exactly the values of the applied set.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/set.rs:53`, `crates/bevy_reflect/src/set.rs:466`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a target set {1, 2} and a set value {2, 3}
- **WHEN** the value is applied
- **THEN** the target is {2, 3}

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-036
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-036 fails

### Requirement: HRF-037 Enum variant access

The Hearth reflect module shall report for a reflected enum value its variant name, variant index, variant type and variant path, and give access to the variant fields by name or index in declaration order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/enum_trait.rs:96`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum value Shape::Rect { w: 2, h: 3 }
- **WHEN** its variant data and fields are read
- **THEN** the variant name is Rect, the type is struct, field h gives 3 and iteration yields w then h

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-037
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-037 fails

### Requirement: HRF-038 Dynamic enum variants

When a dynamic enum is given a variant by name or by index with its fields, the Hearth reflect module shall hold that variant with those fields and report the variant name and index.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/dynamic_enum.rs:78`, `crates/bevy_reflect/src/enums/dynamic_enum.rs:140`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic enum
- **WHEN** it is set to variant B at index 1 with field x = 4
- **THEN** it reports variant B, index 1 and field x = 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-038
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-038 fails

### Requirement: HRF-039 Enum apply switches variant

When an enum value is applied to a reflected enum, the Hearth reflect module shall switch the target to the variant of the value and apply the field values of that variant.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/dynamic_enum.rs:140`, `crates/bevy_reflect/src/enums/mod.rs:182`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a concrete enum value holding variant A and a dynamic enum set to variant B with field x = 4
- **WHEN** the dynamic enum is applied to the concrete value
- **THEN** the concrete value holds variant B with x = 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-039
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-039 fails

### Requirement: HRF-040 Enum apply mismatch

If an enum value is applied with try apply to a reflected enum and the value is not an enum or names a variant or field the target type lacks, then the Hearth reflect module shall return an apply error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/reflect.rs:22`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum target and a struct value
- **WHEN** the struct is applied with try apply
- **THEN** a mismatched-kinds error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-040
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-040 fails

### Requirement: HRF-041 Field iterators report position

The Hearth reflect module shall make every field, element and variant field iterator advance its index by one per yielded item and report the exact number of remaining items.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:904`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with 3 fields
- **WHEN** its field iterator yields 2 items
- **THEN** the remaining count is 1 and the index is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-041
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-041 fails
