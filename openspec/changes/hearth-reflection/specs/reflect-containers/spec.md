# Hearth reflection: structs, tuples, lists, arrays, maps, sets and enums

## ADDED Requirements

### Requirement: HRF-026 Struct field access

The Hearth reflect module shall give access to each field of a reflected struct by name and by declaration index, map between field names and indices, report the field count, and iterate the fields as name and value pairs in declaration order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:50`, `crates/bevy_reflect/src/structs.rs:419`, `crates/bevy_reflect/src/structs.rs:228`, `crates/bevy_reflect/src/structs.rs:280`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct Foo with fields a = 1 and b = 2
- **WHEN** field b is read by name, field 0 by index, the name at index 1 and the index of name b are looked up, and all fields are iterated
- **THEN** b gives 2, index 0 gives 1, the name at 1 is b, the index of b is 1, the count is 2 and iteration yields (a, 1) then (b, 2)

#### Scenario: Missing field or index

- **GIVEN** the same struct Foo
- **WHEN** field c is read by name, index 2 is read, the name at index 2 is asked and the index of name c is asked
- **THEN** each lookup returns none

#### Scenario: Typed read of the wrong type

- **GIVEN** the same struct Foo whose field a holds an integer
- **WHEN** field a is read by name as a string
- **THEN** the typed read returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-026
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-026 fails

### Requirement: HRF-027 Dynamic struct editing

When a field is inserted into a dynamic struct by name, or removed from it by name, by index or by predicate, the Hearth reflect module shall update the field values, names and name-to-index map so that every remaining field keeps its relative order and is reachable by name and index.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:335`, `crates/bevy_reflect/src/structs.rs:359`, `crates/bevy_reflect/src/structs.rs:390`, `crates/bevy_reflect/src/structs.rs:407`.

Deviation from Bevy v0.20.1: removing an out-of-range index returns none and leaves the struct unchanged; Bevy's remove_at returns an Option yet panics through expect("Invalid index ...") and so terminates the process, citing `crates/bevy_reflect/src/structs.rs:381`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct with fields a, b and c
- **WHEN** field b is removed by name and then the field at index 0 is removed
- **THEN** the removals return (b, value of b) and (a, value of a), and only c remains, at index 0, reachable by name c

#### Scenario: Insert of an existing name overwrites in place

- **GIVEN** a dynamic struct with fields a = 1 and b = 2
- **WHEN** field a is inserted again with value 5 and then field d with value 7
- **THEN** a holds 5 at index 0, b stays at index 1, d is appended at index 2 and the count is 3

#### Scenario: Remove by predicate removes the first match

- **GIVEN** a dynamic struct with fields a, b and c
- **WHEN** the first field whose name is c is removed by predicate
- **THEN** the removal returns c and the count is 2

#### Scenario: Removal of an absent field

- **GIVEN** a dynamic struct with fields a and b
- **WHEN** field z is removed by name and a predicate that matches nothing is applied
- **THEN** both removals return none and the struct is unchanged

#### Scenario: Out-of-range index

- **GIVEN** a dynamic struct with fields a and b
- **WHEN** the field at index 5 is removed
- **THEN** the removal returns none, the count stays 2 and a and b keep indices 0 and 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-027
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-027 fails

### Requirement: HRF-028 Tuple struct field access

The Hearth reflect module shall give access to each field of a reflected tuple struct by index, report the field count, and iterate the fields in declaration order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/tuple_struct.rs:46`, `crates/bevy_reflect/src/tuple_struct.rs:279`, `crates/bevy_reflect/src/tuple_struct.rs:173`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a tuple struct Pair(1, 2)
- **WHEN** field 1 is read and the fields are iterated
- **THEN** field 1 gives 2, the count is 2 and iteration yields 1 then 2

#### Scenario: Out-of-range index

- **GIVEN** the tuple struct Pair(1, 2)
- **WHEN** field 2 is read
- **THEN** the read returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-028
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-028 fails

### Requirement: HRF-029 Tuple field access

The Hearth reflect module shall give access to each element of a reflected tuple by index, report the element count, iterate the elements in order, and append elements to the end of a dynamic tuple.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/tuple.rs:43`, `crates/bevy_reflect/src/tuple.rs:265`, `crates/bevy_reflect/src/tuple.rs:253`, `crates/bevy_reflect/src/tuple.rs:96`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a tuple (1, true, 3.5)
- **WHEN** element 2 is read and a dynamic tuple made from it gets one more element 9
- **THEN** element 2 gives 3.5, the dynamic tuple has 4 elements and element 3 is 9

#### Scenario: Out-of-range index

- **GIVEN** the tuple (1, true, 3.5)
- **WHEN** element 3 is read
- **THEN** the read returns none

#### Scenario: Append clears the represented type

- **GIVEN** a dynamic tuple that represents the type (i32, bool, f64)
- **WHEN** one more element is appended
- **THEN** the dynamic tuple no longer reports a represented type

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-029
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-029 fails

### Requirement: HRF-030 List operations

The Hearth reflect module shall give a reflected list get by index, insert at an index up to the length, remove at an in-range index, push, pop, length and front-to-back iteration, with get returning none past the end and pop returning none on an empty list.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/list.rs:59`, `crates/bevy_reflect/src/list.rs:222`, `crates/bevy_reflect/src/list.rs:404`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected list [1, 2, 3]
- **WHEN** 4 is pushed, index 0 is removed, 9 is inserted at index 1 and the list is iterated
- **THEN** remove returned 1, the list is [2, 9, 3, 4] and iteration yields 2, 9, 3, 4

#### Scenario: Pop and out-of-range get

- **GIVEN** a reflected list [7]
- **WHEN** index 1 is read, then pop is called twice
- **THEN** the read returns none, the first pop returns 7 and the second returns none

#### Scenario: Out-of-range insert or remove

- **GIVEN** a reflected list of length 2
- **WHEN** an element is inserted at index 3 or the element at index 2 is removed
- **THEN** the call aborts as a programming error, as Bevy panics for insert past the length and remove out of bounds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-030
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-030 fails

### Requirement: HRF-031 List apply

When a list value is applied to a reflected list, the Hearth reflect module shall apply each element of the value to the target element at the same index, append dynamic clones of the excess value elements, and keep target elements beyond the length of the value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/list.rs:461`, `crates/bevy_reflect/src/list.rs:444`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a target list [1, 2] and a value list [5, 6, 7]
- **WHEN** the value is applied
- **THEN** the target is [5, 6, 7]

#### Scenario: Shorter value keeps the tail

- **GIVEN** a target list [1, 2, 3] and a value list [9]
- **WHEN** the value is applied
- **THEN** the target is [9, 2, 3]

#### Scenario: Non-list value

- **GIVEN** a target list [1, 2] and a struct value
- **WHEN** the value is applied with try apply
- **THEN** a mismatched-kinds error with from kind struct and to kind list is returned, and plain apply aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-031
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-031 fails

### Requirement: HRF-032 Array operations

The Hearth reflect module shall give a reflected fixed-size array get by index returning none past the end, length and in-order iteration, and apply an array value of equal length element by element.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/array.rs:55`, `crates/bevy_reflect/src/array.rs:294`, `crates/bevy_reflect/src/array.rs:435`, `crates/bevy_reflect/src/array.rs:411`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected array [1, 2, 3] and an array value [4, 5, 6]
- **WHEN** the value is applied
- **THEN** the target is [4, 5, 6]

#### Scenario: Out-of-range index

- **GIVEN** a reflected array of length 3
- **WHEN** index 3 is read
- **THEN** the read returns none

#### Scenario: Non-array value

- **GIVEN** a reflected array of length 3 and a struct value
- **WHEN** the value is applied with try apply
- **THEN** a mismatched-kinds error with from kind struct and to kind array is returned, and plain apply aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-032
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-032 fails

### Requirement: HRF-033 Array size mismatch

If an array value of a different length is applied to a reflected array with try apply, then the Hearth reflect module shall return a different-size error that gives the value length as the from size and the target length as the to size, and leave the target unchanged.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/array.rs:441`, `crates/bevy_reflect/src/reflect.rs:54`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a reflected array of length 3 and an array value of length 4
- **WHEN** the value is applied with try apply
- **THEN** a different-size error with from size 4 and to size 3 is returned and the target is unchanged

#### Scenario: Plain apply aborts

- **GIVEN** a reflected array of length 3 and an array value of length 2
- **WHEN** the value is applied with plain apply
- **THEN** the call aborts, as Bevy panics on applying different sized arrays

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-033
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-033 fails

### Requirement: HRF-034 Map operations

The Hearth reflect module shall give a reflected map get by key, insert that replaces and returns the old value of an existing key, remove that returns the removed value, length and iteration over its entries in no guaranteed order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/map.rs:53`, `crates/bevy_reflect/src/map.rs:270`, `crates/bevy_reflect/src/map.rs:301`, `crates/bevy_reflect/src/map.rs:327`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic map into which keys a, b and c are inserted with values 1, 2 and 3
- **WHEN** key a is removed and the map is iterated
- **THEN** remove returned 1, the map has 2 entries, get a returns none, and iteration yields the entries for b and c in some order

#### Scenario: Insert of an existing key

- **GIVEN** a dynamic map holding a = 1
- **WHEN** key a is inserted with value 5
- **THEN** the insert returns the old value 1, the map holds a = 5 and the length stays 1

#### Scenario: Absent key

- **GIVEN** a dynamic map without key z
- **WHEN** key z is read and removed
- **THEN** both return none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-034
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-034 fails

### Requirement: HRF-035 Map apply

When a map value is applied to a reflected map, the Hearth reflect module shall apply each value entry to the target entry with the same key, insert dynamic clones of entries missing from the target, and remove target entries whose keys the value lacks.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/map.rs:598`, `crates/bevy_reflect/src/map.rs:581`, `crates/bevy_reflect/src/map.rs:638`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a target map {0: 0, 1: 1} and a value map {10: 10, 1: 5}
- **WHEN** the value is applied
- **THEN** the target is {1: 5, 10: 10} and key 0 is absent

#### Scenario: Non-map value

- **GIVEN** a target map and a list value
- **WHEN** the value is applied with try apply
- **THEN** a mismatched-kinds error with from kind list and to kind map is returned, and plain apply aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-035
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-035 fails

### Requirement: HRF-036 Set operations

The Hearth reflect module shall give a reflected set insert that reports whether the value was new, remove that reports whether the value was present, contains, length and iteration in no guaranteed order, and apply a set value by making the target hold exactly the values of the applied set.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/set.rs:53`, `crates/bevy_reflect/src/set.rs:224`, `crates/bevy_reflect/src/set.rs:249`, `crates/bevy_reflect/src/set.rs:483`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a target set {0, 1} and a set value {1, 2}
- **WHEN** the value is applied
- **THEN** the target is {1, 2} and contains 0 is false

#### Scenario: Insert and remove results

- **GIVEN** a dynamic set {1}
- **WHEN** 1 is inserted, 2 is inserted, 3 is removed and 1 is removed
- **THEN** the results are false, true, false and true, and the set is {2}

#### Scenario: Non-set value

- **GIVEN** a target set and a list value
- **WHEN** the value is applied with try apply
- **THEN** a mismatched-kinds error with from kind list and to kind set is returned, and plain apply aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-036
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-036 fails

### Requirement: HRF-037 Enum variant access

The Hearth reflect module shall report for a reflected enum value its variant name, variant index, variant type and variant path, give access to the fields of the current variant by index and, for struct variants only, by name, and iterate those fields in declaration order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/enum_trait.rs:96`, `crates/bevy_reflect/src/enums/enum_trait.rs:139`, `crates/bevy_reflect/src/enums/enum_trait.rs:285`, `crates/bevy_reflect/src/enums/dynamic_enum.rs:249`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum value Shape::Rect { w: 2, h: 3 } where Rect is variant 1
- **WHEN** its variant data and fields are read
- **THEN** the variant name is Rect, the index is 1, the type is struct, the variant path is the type path followed by ::Rect, field h gives 3, the index of h is 1 and iteration yields (w, 2) then (h, 3)

#### Scenario: Tuple and unit variants

- **GIVEN** enum values Shape::Pair(4, 5) and Shape::Empty
- **WHEN** fields are read by name and by index and counted
- **THEN** Pair gives none for any name, gives 5 at index 1 and has 2 fields, and Empty has 0 fields and gives none for index 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-037
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-037 fails

### Requirement: HRF-038 Dynamic enum variants

When a dynamic enum is given a variant name and variant data, with or without a variant index, the Hearth reflect module shall hold that name and data, derive the variant type from the data, and take a given variant index or else leave the index as before.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/enums/dynamic_enum.rs:92`, `crates/bevy_reflect/src/enums/dynamic_enum.rs:108`, `crates/bevy_reflect/src/enums/dynamic_enum.rs:140`, `crates/bevy_reflect/src/enums/dynamic_enum.rs:146`, `crates/bevy_reflect/src/enums/dynamic_enum.rs:318`.

Known Bevy quirk: setting a variant by name without an index keeps the previous variant index, so the index can name a different variant than the name, `crates/bevy_reflect/src/enums/dynamic_enum.rs:140`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic enum
- **WHEN** it is set to variant B at index 1 with struct field x = 4
- **THEN** it reports variant B, index 1, type struct and field x = 4

#### Scenario: Name without index keeps the old index

- **GIVEN** the dynamic enum holding variant B at index 1
- **WHEN** it is set to variant C with unit data and no index
- **THEN** it reports variant C, index 1 and type unit

#### Scenario: New dynamic enum without index

- **GIVEN** a new dynamic enum created with variant A and tuple data (7)
- **WHEN** its variant is read
- **THEN** it reports variant A, index 0 and type tuple

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-038
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-038 fails

### Requirement: HRF-039 Enum apply switches variant

When an enum value is applied to a reflected enum, the Hearth reflect module shall update the matching fields of the target in place for the same variant name and otherwise switch the target to the variant name, variant index and fields of the value.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/impls/enums.rs:192`, `crates/bevy_reflect/src/enums/dynamic_enum.rs:361`, `crates/bevy_reflect/src/enums/mod.rs:182`, `crates/bevy_reflect/src/enums/mod.rs:500`.

Deviation from Bevy v0.20.1: a dynamic enum target that switches variant takes the variant index of the value; Bevy switches it with set_variant and keeps a stale index, contradicting the variant_index contract "The index of the current variant" at `crates/bevy_reflect/src/enums/enum_trait.rs:123`, citing `crates/bevy_reflect/src/enums/dynamic_enum.rs:403`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a concrete enum value holding variant A and a dynamic enum set to tuple variant B with fields 123 and 321
- **WHEN** the dynamic enum is applied to the concrete value
- **THEN** the concrete value holds B(123, 321)

#### Scenario: Same variant updates fields in place

- **GIVEN** a concrete enum value C { foo: 1.23, bar: true }
- **WHEN** the value C { foo: 3.21, bar: false } is applied
- **THEN** the target holds C { foo: 3.21, bar: false }

#### Scenario: Switch to a unit variant

- **GIVEN** a concrete enum value holding B(123, 321)
- **WHEN** the unit value A is applied
- **THEN** the target holds A

#### Scenario: Dynamic target takes the variant index

- **GIVEN** a dynamic enum made from MyEnum::A, so variant A at index 0
- **WHEN** the value MyEnum::B(123, 321), variant B at index 1, is applied
- **THEN** the dynamic enum reports variant B, index 1, type tuple and fields 123 and 321

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-039
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-039 fails

### Requirement: HRF-040 Enum apply mismatch

If a concrete enum target gets a try apply value that is not an enum, names a variant the target type lacks, or lacks a field of the variant it switches to, then the Hearth reflect module shall return a mismatched-kinds, unknown-variant or missing-enum-field apply error respectively.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/impls/enums.rs:226`, `crates/bevy_reflect/derive/src/impls/enums.rs:236`, `crates/bevy_reflect/derive/src/enum_utility.rs:267`, `crates/bevy_reflect/src/reflect.rs:24`, `crates/bevy_reflect/src/reflect.rs:33`, `crates/bevy_reflect/src/reflect.rs:62`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an enum target and a struct value
- **WHEN** the struct is applied with try apply
- **THEN** a mismatched-kinds error with from kind struct and to kind enum is returned

#### Scenario: Unknown variant

- **GIVEN** a target of enum type MyEnum and a dynamic enum naming variant Z that MyEnum lacks
- **WHEN** the dynamic enum is applied with try apply
- **THEN** an unknown-variant error with the enum type path and variant name Z is returned

#### Scenario: Missing field on switch

- **GIVEN** a target holding MyEnum::A and a dynamic enum naming tuple variant B with only one of its two fields
- **WHEN** the dynamic enum is applied with try apply
- **THEN** a missing-enum-field error with variant B and field name .1 is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-040
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-040 fails

### Requirement: HRF-041 Field iterators report position

The Hearth reflect module shall make every struct field, tuple element, tuple struct field, list, array and enum variant field iterator advance its index by one per yielded item, leave the index unchanged once exhausted, and report the field count minus the index as the exact remaining count.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/structs.rs:228`, `crates/bevy_reflect/src/tuple.rs:96`, `crates/bevy_reflect/src/tuple_struct.rs:173`, `crates/bevy_reflect/src/list.rs:404`, `crates/bevy_reflect/src/array.rs:373`, `crates/bevy_reflect/src/enums/enum_trait.rs:285`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with 3 fields
- **WHEN** its field iterator yields 2 items
- **THEN** the remaining count is 1 and the index is 2

#### Scenario: Exhausted iterator

- **GIVEN** a tuple struct with 12 fields whose iterator index is set to 11
- **WHEN** next is called three times
- **THEN** the first call yields a field, the next two yield none, and the index stays 12 with remaining count 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-041
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-041 fails

### Requirement: HRF-220 Enum apply field type mismatch

If a concrete enum target gets a try apply value with a field that cannot be applied to or converted into the type of the matching target field, then the Hearth reflect module shall return a mismatched-types apply error and keep the fields it already updated.

Source: Bevy v0.20.1 `crates/bevy_reflect/derive/src/enum_utility.rs:280`, `crates/bevy_reflect/derive/src/impls/enums.rs:205`, `crates/bevy_reflect/src/reflect.rs:42`, `crates/bevy_reflect/src/enums/mod.rs:325`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a target MyEnumAnalogue::C { foo: 0.0, bar: 1 } with bar a u8, and a value MyEnum::C { foo: 1.0, bar: true }
- **WHEN** the value is applied with try apply
- **THEN** a mismatched-types error is returned and the target is MyEnumAnalogue::C { foo: 1.0, bar: 1 }, foo having been set before bar failed

#### Scenario: Mismatch on variant switch

- **GIVEN** a target MyEnumAnalogue::A(0) whose variant B holds (usize, usize), and the value MyEnum::B(0, 1) whose second field is an i32
- **WHEN** the value is applied with try apply
- **THEN** a mismatched-types error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-220
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-220 fails
