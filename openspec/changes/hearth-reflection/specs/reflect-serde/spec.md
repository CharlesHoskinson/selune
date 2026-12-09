# Hearth reflection: registry-driven serialization and deserialization

## ADDED Requirements

### Requirement: HRF-089 Untyped reflect serialization

When a reflected value is serialized with the untyped reflect serializer, the Hearth reflection serializer shall write a map with one entry whose key is the full type path of the represented type of the value and whose value is the typed serialization of the value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:104`, `crates/bevy_reflect/src/serde/ser/serializer.rs:121`, `crates/bevy_reflect/src/serde/ser/serializer.rs:122`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct my_crate::MyStruct with field value = 123 and a registry holding MyStruct
- **WHEN** it is serialized to compact RON with the untyped serializer
- **THEN** the output is {"my_crate::MyStruct":(value:123)}

#### Scenario: Key is the full type path

- **GIVEN** a struct my_crate::MyStruct registered under the short type path MyStruct as well
- **WHEN** it is serialized with the untyped serializer
- **THEN** the map key is my_crate::MyStruct and never the short type path MyStruct

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-089
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-089 fails

### Requirement: HRF-090 Typed serialization per kind

When the typed reflect serializer writes a value that no processor or serialize type data handles, the Hearth reflection serializer shall omit the type path and write structs as named-field structs, tuples, arrays and multi-field tuple structs as tuples, one-field tuple structs without skipped fields as newtypes, lists and sets as sequences, maps as maps, Option as optional and other enums as tagged variants.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:267`, `crates/bevy_reflect/src/serde/ser/tuple_structs.rs:47`, `crates/bevy_reflect/src/serde/ser/enums.rs:54`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the Bevy test struct MyStruct with primitive_value 123, tuple_value (3.1415927, 1337), list_value [-2, -1, 0, 1, 2], array_value [-2, -1, 0, 1, 2], map_value {64: 32} and set_value {64}
- **WHEN** it is serialized to RON with the typed serializer
- **THEN** the struct is a named-field struct, the tuple is (3.1415927, 1337), the list and the set are sequences [-2, -1, 0, 1, 2] and [64], the array is a tuple (-2, -1, 0, 1, 2) and the map is {64: 32}

#### Scenario: Enums and options

- **GIVEN** values Unit, NewType(123), Tuple(1.23, 3.21), Struct with foo = Struct variant value, Some(Hello world!) and None
- **WHEN** each is serialized to RON with the typed serializer
- **THEN** the output is Unit, NewType(123), Tuple(1.23, 3.21), Struct(foo: ...), Some(...) and None: a unit variant, a newtype variant for exactly one tuple field, a tuple variant, a struct variant, and serde some or none only for core::option::Option

#### Scenario: Single-field tuple structs

- **GIVEN** tuple struct TupleStruct(1) and tuple struct TupleStructWithSkip(2, 3) whose second field skips serialization
- **WHEN** both are serialized to JSON with the typed serializer
- **THEN** TupleStruct writes the newtype form 1 and TupleStructWithSkip writes the tuple struct form [2], matching serde_json for the same Rust values

#### Scenario: Unit struct and ignored fields

- **GIVEN** a unit struct and a struct whose only field is ignored by reflection
- **WHEN** both are serialized to RON with the typed serializer
- **THEN** each is written as an empty struct ()

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-090
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-090 fails

### Requirement: HRF-091 Untyped reflect deserialization

When a map is deserialized with the untyped reflect deserializer, the Hearth reflection serializer shall resolve the first key to a registration, deserialize its value with the typed deserializer for that registration, and reject a map with no entry or with more than one entry.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/deserializer.rs:167`, `crates/bevy_reflect/src/serde/de/deserializer.rs:171`, `crates/bevy_reflect/src/serde/de/deserializer.rs:177`, `crates/bevy_reflect/src/serde/de/deserializer.rs:522`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the RON input {"my_crate::MyStruct": (value: 123)} and a registry holding MyStruct
- **WHEN** it is deserialized with the untyped deserializer
- **THEN** the result represents MyStruct and from reflect yields MyStruct with value = 123

#### Scenario: Concrete or dynamic result

- **GIVEN** a registered type that carries from-reflect type data and one that does not
- **WHEN** each is deserialized with the untyped deserializer
- **THEN** the first result is the concrete type built through from reflect and the second is a dynamic value whose represented type is the registered type

#### Scenario: Wrong entry count

- **GIVEN** an empty map and a map with two entries
- **WHEN** each is deserialized with the untyped deserializer
- **THEN** the empty map fails with an invalid length 0 error and the two-entry map fails with an invalid length 2 error, both expecting a single entry

#### Scenario: Unknown key

- **GIVEN** a registry without any type named my_crate::Missing
- **WHEN** a map keyed by my_crate::Missing is deserialized
- **THEN** an error reports no registration found for my_crate::Missing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-091
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-091 fails

### Requirement: HRF-092 Short type path keys

When the key of a serialized reflect map matches no full type path and is a short type path that names exactly one registered type, the Hearth reflection serializer shall deserialize the entry as that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/registrations.rs:44`, `crates/bevy_reflect/src/serde/de/registrations.rs:48`, `crates/bevy_reflect/src/serde/de/mod.rs:365`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding one type SomeType with field value: u32
- **WHEN** the RON input {"SomeType": (value: 17)} is deserialized with the untyped deserializer
- **THEN** from reflect of the result yields SomeType with value = 17

#### Scenario: Full path wins

- **GIVEN** a key that is the full type path of a registered type
- **WHEN** the map is deserialized
- **THEN** the registration is found by full type path before any short type path lookup

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-092
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-092 fails

### Requirement: HRF-093 Ambiguous short type path

If the key of a serialized reflect map is a short type path shared by two registered types, then the Hearth reflection serializer shall reject the input with an error that names the short type path as ambiguous.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/registrations.rs:51`, `crates/bevy_reflect/src/serde/de/mod.rs:398`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding two tuple structs with short type path Ambiguous in different modules
- **WHEN** the RON input {"Ambiguous": (17)} is deserialized
- **THEN** the error says found short type path Ambiguous, but this short type path is ambiguous between multiple different types

#### Scenario: Full path still works

- **GIVEN** the same registry
- **WHEN** a map keyed by the full type path of one Ambiguous type with value (17) is deserialized
- **THEN** from reflect yields that type with field 0 = 17

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-093
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-093 fails

### Requirement: HRF-094 Non-self-describing formats

When a reflected value is serialized with the reflect serializer to a non-self-describing binary format and read back with the matching reflect deserializer and registry, the Hearth reflection serializer shall reproduce a value whose from reflect conversion equals the original.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/deserializer.rs:393`, `crates/bevy_reflect/src/serde/ser/mod.rs:348`, `crates/bevy_reflect/src/serde/de/mod.rs:517`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the Bevy test struct MyStruct holding every reflect kind and a registry holding its types
- **WHEN** it is written to postcard bytes with the untyped serializer and read back with the untyped deserializer
- **THEN** the bytes hold a one-entry map keyed by the type path followed by the field values in declaration order, and from reflect of the result equals the original
#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-094
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-094 fails

### Requirement: HRF-095 Missing registration or serialization data

If serialization reaches an opaque value whose type does not implement full reflection, is not registered, or lacks both serialize and registry-aware serialize type data, then the Hearth reflection serializer shall return an error that names the type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/custom_serialization.rs:18`, `crates/bevy_reflect/src/serde/ser/custom_serialization.rs:30`, `crates/bevy_reflect/src/serde/ser/custom_serialization.rs:53`, `crates/bevy_reflect/src/serde/ser/serializer.rs:318`, `crates/bevy_reflect/src/serde/ser/mod.rs:439`, `crates/bevy_reflect/src/serde/ser/mod.rs:464`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the value core::ops::RangeInclusive<f32> 0.0..=1.0 and an empty registry
- **WHEN** it is serialized with the untyped serializer
- **THEN** the error says type core::ops::RangeInclusive<f32> is not registered in the type registry

#### Scenario: Registered without type data

- **GIVEN** a registry holding RangeInclusive<f32> without serialize or registry-aware serialize type data
- **WHEN** the value 0.0..=1.0 is serialized
- **THEN** the error says type core::ops::RangeInclusive<f32> did not register the ReflectSerialize or ReflectSerializeWithRegistry type data, followed by the advice to register it manually using register_type_data

#### Scenario: Unregistered struct still serializes

- **GIVEN** an unregistered struct whose fields are all registered serializable types
- **WHEN** it is serialized
- **THEN** no error is raised, since struct-like kinds only need type info

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-095
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-095 fails

### Requirement: HRF-096 Functions are not serializable

If function reflection is enabled and serialization reaches a reflected value of function kind that no processor handles, then the Hearth reflection serializer shall reject it with an error stating that functions cannot be serialized.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:317`, `crates/bevy_reflect/src/serde/ser/mod.rs:660`, `crates/bevy_reflect/src/serde/de/mod.rs:832`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct MyStruct with field func holding a dynamic function and an empty registry
- **WHEN** the struct is serialized with the untyped serializer
- **THEN** the error says functions cannot be serialized

#### Scenario: Deserialization

- **GIVEN** a registry holding MyStruct but no registration for the dynamic function type
- **WHEN** the RON input {"...MyStruct": (func: ())} is deserialized
- **THEN** the error says no registration found for type bevy_reflect::DynamicFunction

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-096
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-096 fails

### Requirement: HRF-097 Serializer processors

Where a serializer or deserializer processor is supplied, the Hearth reflection serializer shall offer every typed value to the processor before serialize type data and kind layout, using any output it produces in place of the default and aborting with any error it returns.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:246`, `crates/bevy_reflect/src/serde/de/deserializer.rs:364`, `crates/bevy_reflect/src/serde/ser/mod.rs:488`, `crates/bevy_reflect/src/serde/de/mod.rs:590`, `crates/bevy_reflect/src/serde/ser/mod.rs:607`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** struct Foo with bar: i32 = 123 and qux: i64 = 456 and a serializer processor that writes every i64 as the string custom!
- **WHEN** Foo is serialized with the untyped serializer
- **THEN** the output is (bar: 123, qux: "custom!") under the Foo type path key, the i64 written as the quoted string custom!

#### Scenario: Deserializer processor

- **GIVEN** a deserializer processor that consumes the input and returns 456 for every i64 registration
- **WHEN** the input (bar: 123, qux: 123) is deserialized as Foo
- **THEN** from reflect yields Foo with bar = 123 and qux = 456

#### Scenario: Processor error

- **GIVEN** a serializer processor that fails with my custom serialize error on i32, and a deserializer processor that fails with my custom deserialize error on i32
- **WHEN** the value 123_i32 is serialized and the input {"i32":123} is deserialized
- **THEN** each call fails with the processor error message

#### Scenario: Untyped key comes first

- **GIVEN** an untyped deserializer with a processor
- **WHEN** a map is deserialized
- **THEN** the key is resolved to a registration before the processor is offered the value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-097
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-097 fails

### Requirement: HRF-098 Processor output type check

If a deserializer processor returns a value of a type other than the requested type, then the Hearth reflection serializer shall still complete deserialization without an error and return a value whose from reflect conversion to the requested type fails.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/deserializer.rs:366`, `crates/bevy_reflect/src/serde/de/deserializer.rs:522`, `crates/bevy_reflect/src/serde/de/mod.rs:779`.
Known Bevy quirk: the deserializer does not check the type of a processor-returned value; the processor contract only warns that later reflection such as from reflect will fail, `crates/bevy_reflect/src/serde/de/processor.rs:147`, and the Bevy test pins success, `crates/bevy_reflect/src/serde/de/mod.rs:779`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** struct Foo with bar: i32 and qux: i64 and a processor that returns 42_i64 for the i32 registration
- **WHEN** the input (bar: 123, qux: 123) is deserialized with the typed deserializer for Foo
- **THEN** deserialization succeeds, and from reflect of the result as Foo fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-098
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-098 fails

### Requirement: HRF-099 Skipped fields and defaults

When a field is marked to skip serialization, the Hearth reflection serializer shall omit it from the output and fill it on deserialization from its declared default or the default of its type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/structs.rs:52`, `crates/bevy_reflect/src/serde/ser/tuple_structs.rs:61`, `crates/bevy_reflect/src/serde/de/struct_utils.rs:122`, `crates/bevy_reflect/src/serde/de/tuple_utils.rs:96`, `crates/bevy_reflect/derive/src/serialization.rs:84`, `crates/bevy_reflect/src/serde/mod.rs:23`, `crates/bevy_reflect/src/serde/mod.rs:92`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** struct TestStruct with a = 3, b = 4 ignored by reflection, c = 5 skipping serialization, d = 6 skipping serialization with declared default -1, and e = 7
- **WHEN** it is serialized to RON with the untyped serializer and deserialized
- **THEN** the output has only a and e, the read value has a = 3, c = 0, d = -1 and e = 7, and from reflect yields TestStruct with a = 3, b = 0, c = 0, d = -1 and e = 7

#### Scenario: Tuple struct

- **GIVEN** tuple struct TestStruct(3, 4, 5, 6, 7) whose field 1 is ignored by reflection, field 2 skips serialization and field 3 skips serialization with declared default -1
- **WHEN** it is serialized and deserialized
- **THEN** the read value holds 3, 0, -1 and 7, and from reflect yields TestStruct(3, 0, 0, -1, 7)

#### Scenario: Skipped field omitted from tuple form

- **GIVEN** tuple struct TupleStructWithSkip(2, 3) whose second field skips serialization
- **WHEN** it is serialized to JSON with the typed serializer
- **THEN** the output is the one-element tuple struct form [2], equal to serde_json output for the same Rust value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-099
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-099 fails

### Requirement: HRF-100 Native serialize type data

When a registered type carries serialize or deserialize type data and no processor handles the value, the Hearth reflection serializer shall write and read values of that type with the native serialization of the type instead of the kind layout.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/custom_serialization.rs:40`, `crates/bevy_reflect/src/serde/de/deserializer.rs:381`, `crates/bevy_reflect/src/type_registry.rs:875`, `crates/bevy_reflect/src/type_registry.rs:898`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** struct CustomSerialize with value = 100 and inner_struct foo = 101, registered with serialize type data whose native form renames inner_struct to renamed
- **WHEN** it is serialized to RON with the typed serializer
- **THEN** the output is (value: 100, renamed: (foo: 101))

#### Scenario: Native deserialization returns the concrete type

- **GIVEN** f32 registered with deserialize type data
- **WHEN** the RON input {"f32": 1.23} is deserialized with the untyped deserializer
- **THEN** the result is a concrete f32 equal to 1.23, not a dynamic value

#### Scenario: Serialize data wins over registry-aware data

- **GIVEN** a type carrying both serialize and registry-aware serialize type data
- **WHEN** a value is serialized
- **THEN** the plain serialize type data is used

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-100
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-100 fails

### Requirement: HRF-101 Registry-aware serialization type data

When a registered type carries registry-aware serialize or deserialize type data and no processor or plain serialize or deserialize type data handles it, the Hearth reflection serializer shall pass the type registry to the custom serialization of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/custom_serialization.rs:45`, `crates/bevy_reflect/src/serde/de/deserializer.rs:386`, `crates/bevy_reflect/src/serde/ser/serialize_with_registry.rs:71`, `crates/bevy_reflect/src/serde/de/deserialize_with_registry.rs:73`, `crates/bevy_reflect/src/serde/mod.rs:361`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a Level with name Level 1 and an EnemyList of Skeleton(10) and Zombie with health 20 and walk_speed 0.5, where EnemyList serializes each enemy through the registry
- **WHEN** Level is serialized with the untyped serializer
- **THEN** the enemies field is [{"...Skeleton":(10)},{"...Zombie":(health:20,walk_speed:0.5)}]

#### Scenario: Registry-aware deserialization

- **GIVEN** the same RON text
- **WHEN** it is deserialized and converted with from reflect
- **THEN** the result equals the original Level

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-101
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-101 fails

### Requirement: HRF-102 Dynamic values need a represented type

If a dynamic value without a represented type is serialized with the untyped reflect serializer, then the Hearth reflection serializer shall reject it with an error stating that a dynamic value without represented type cannot be serialized, naming its type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:109`, `crates/bevy_reflect/src/serde/mod.rs:150`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct with field foo = 123_u32 and no represented type
- **WHEN** it is serialized with the untyped serializer
- **THEN** the error says cannot serialize dynamic value without represented type: bevy_reflect::DynamicStruct

#### Scenario: Typed serializer

- **GIVEN** the same dynamic struct
- **WHEN** it is serialized with the typed serializer
- **THEN** the error says cannot get type info for bevy_reflect::DynamicStruct

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-102
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-102 fails

### Requirement: HRF-103 Dynamic values with a represented type

When a dynamic value with a represented type is serialized and deserialized, the Hearth reflection serializer shall write it as the represented type and read back a value equal to the source under reflect partial equality.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:107`, `crates/bevy_reflect/src/serde/ser/structs.rs:22`, `crates/bevy_reflect/src/serde/mod.rs:161`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct made from TestStruct with a = 123 and b = 456 and a registry holding TestStruct
- **WHEN** it is serialized to compact RON with the untyped serializer and deserialized
- **THEN** the output is {"...TestStruct":(a:123,b:456)} and the read value is reflect partially equal to the source

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-103
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-103 fails

### Requirement: HRF-227 Missing deserialization registration or type data

If deserialization needs the registration of a field or element type that is not registered, or reaches an opaque type without deserialize or registry-aware deserialize type data, then the Hearth reflection serializer shall return an error that names the type path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/registration_utils.rs:11`, `crates/bevy_reflect/src/serde/de/deserializer.rs:513`, `crates/bevy_reflect/src/serde/de/mod.rs:573`, `crates/bevy_reflect/src/serde/de/mod.rs:832`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding RangeInclusive<f32> without deserialize or registry-aware deserialize type data
- **WHEN** the RON input {"core::ops::RangeInclusive<f32>":(start:0.0,end:1.0)} is deserialized with the untyped deserializer
- **THEN** the error says type core::ops::RangeInclusive<f32> did not register the ReflectDeserialize type data, followed by the advice to register it manually using register_type_data

#### Scenario: Unregistered field type

- **GIVEN** a registered struct whose field type is not registered
- **WHEN** input for the struct is deserialized
- **THEN** the error says no registration found for type followed by the field type path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-227
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-227 fails

### Requirement: HRF-228 Error type stack

Where the debug stack option is enabled, the Hearth reflection serializer shall end each custom serialization or deserialization error message it composes, including wrapped processor errors, with (stack: ...) listing the type paths of the values being processed from the root value to the failing value, each in backticks and joined by -> separators.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/error_utils.rs:23`, `crates/bevy_reflect/src/serde/de/error_utils.rs:23`, `crates/bevy_reflect/src/type_info_stack.rs:38`, `crates/bevy_reflect/src/serde/ser/serializer.rs:240`, `crates/bevy_reflect/src/serde/de/deserializer.rs:532`, `crates/bevy_reflect/src/serde/ser/mod.rs:695`, `crates/bevy_reflect/src/serde/de/mod.rs:879`.
Deviation from Bevy v0.20.1: the Hearth serializer removes the entry it pushed on every exit; Bevy returns early from a processor-handled or processor-failed value without popping (`crates/bevy_reflect/src/serde/ser/serializer.rs:250`, `crates/bevy_reflect/src/serde/ser/serializer.rs:253`, pop only at `crates/bevy_reflect/src/serde/ser/serializer.rs:322`) and pops even when it pushed nothing (`crates/bevy_reflect/src/serde/ser/serializer.rs:239`), leaving stale or missing types in later stacks, which contradicts the stack's documented purpose of tracking the type hierarchy, citing `crates/bevy_reflect/src/type_info_stack.rs:10`.
Known Bevy quirk: the serializer pops a type's entry before handing it to serialize or registry-aware serialize type data, so values serialized from inside that type do not list it, while the deserializer keeps it, `crates/bevy_reflect/src/serde/ser/custom_serialization.rs:42`, `crates/bevy_reflect/src/serde/ser/custom_serialization.rs:49`; entry-count errors use the plain serde invalid length error and carry no stack, `crates/bevy_reflect/src/serde/de/deserializer.rs:169`.

Host: none; pure MoonBit on native and wasm-gc. In Bevy the option is the debug_stack cargo feature, on by default through the debug feature, and needs std.

#### Scenario: Acceptance

- **GIVEN** the debug stack option on, a struct Foo holding Bar holding Baz holding a Vec of RangeInclusive<f32>, and a registry without RangeInclusive<f32>
- **WHEN** Foo is serialized
- **THEN** the message is type core::ops::RangeInclusive<f32> is not registered in the type registry, followed by (stack: and the type paths bevy_reflect::serde::ser::tests::debug_stack::Foo, bevy_reflect::serde::ser::tests::debug_stack::Bar, bevy_reflect::serde::ser::tests::debug_stack::Baz, alloc::vec::Vec<core::ops::RangeInclusive<f32>> and core::ops::RangeInclusive<f32>, each in backticks, joined by -> and closed by )

#### Scenario: Deserialization stack

- **GIVEN** the debug stack option on and the matching deserialization types with RangeInclusive<f32> registered without deserialize type data
- **WHEN** the RON input {"bevy_reflect::serde::de::tests::debug_stack::Foo":(bar:(some_other_field:Some(123),baz:(value:[(start:0.0,end:1.0)])))} is deserialized
- **THEN** the did not register the ReflectDeserialize type data message ends with the stack Foo, Bar, Baz, the Vec and RangeInclusive<f32> by full type path

#### Scenario: Empty and single-entry stacks

- **GIVEN** the debug stack option on
- **WHEN** an ambiguous short type path key Ambiguous is deserialized, and a processor fails with my custom serialize error on the value 123_i32
- **THEN** the first message ends with (stack: ) and the second is my custom serialize error followed by the stack holding only i32 in backticks

#### Scenario: No stale entry after a processor-handled value

- **GIVEN** the debug stack option on, a struct Foo with field qux: i64 written by a serializer processor followed by field range: RangeInclusive<f32> that is not registered
- **WHEN** Foo is serialized
- **THEN** the stack lists only Foo then RangeInclusive<f32>, with no i64 entry left by the processor

#### Scenario: Length errors carry no stack

- **GIVEN** the debug stack option on
- **WHEN** an empty map is deserialized with the untyped deserializer
- **THEN** the invalid length 0 error expecting a single entry has no stack suffix

#### Scenario: Option off

- **GIVEN** the debug stack option off
- **WHEN** the same failures occur
- **THEN** the messages carry no stack suffix

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-228
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-228 fails
