# Hearth reflection: registry-driven serialization and deserialization

## ADDED Requirements

### Requirement: HRF-089 Untyped reflect serialization

When a reflected value is serialized with the untyped reflect serializer, the Hearth reflection serializer shall write a map with one entry whose key is the full type path of the value and whose value is the typed serialization of the value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:57`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct my_crate::Foo with field a = 1 and a registry holding Foo
- **WHEN** it is serialized to RON with the untyped serializer
- **THEN** the output is a one-entry map from my_crate::Foo to ( a: 1 )

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-089
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-089 fails

### Requirement: HRF-090 Typed serialization per kind

When a reflected value is serialized with the typed reflect serializer, the Hearth reflection serializer shall write structs as maps of field name to value, tuples and tuple structs as sequences, a single-field tuple struct as a newtype, lists, arrays and sets as sequences, maps as maps, enums as externally tagged variants and options as optional values.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serializer.rs:171`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** values of each kind including an option holding none and an enum struct variant
- **WHEN** each is serialized to JSON with the typed serializer
- **THEN** each output matches the serde layout of the same Rust-shaped value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-090
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-090 fails

### Requirement: HRF-091 Untyped reflect deserialization

When a one-entry map is deserialized with the untyped reflect deserializer, the Hearth reflection serializer shall look up the registration named by the key and return a reflected value of that type built from the entry value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/deserializer.rs:106`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the serialized map from my_crate::Foo to ( a: 1 ) and a registry holding Foo
- **WHEN** it is deserialized with the untyped deserializer
- **THEN** the result represents Foo and from reflect yields Foo with a = 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-091
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-091 fails

### Requirement: HRF-092 Short type path keys

When the key of a serialized reflect map is a short type path that names exactly one registered type, the Hearth reflection serializer shall deserialize the entry as that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/mod.rs:365`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding one type with short path Foo
- **WHEN** a map keyed by Foo is deserialized
- **THEN** the value is built as that Foo type

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-092
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-092 fails

### Requirement: HRF-093 Ambiguous short type path

If the key of a serialized reflect map is a short type path shared by two registered types, then the Hearth reflection serializer shall reject the input with an error that names the short type path as ambiguous.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/registrations.rs:51`, `crates/bevy_reflect/src/serde/de/mod.rs:398`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a registry holding two types with short path Ambiguous
- **WHEN** a map keyed by Ambiguous is deserialized
- **THEN** an error reports that the short type path Ambiguous is ambiguous

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-093
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-093 fails

### Requirement: HRF-094 Non-self-describing formats

When a reflected value is serialized with the typed serializer to a non-self-describing binary format and read back with the typed deserializer for the same type, the Hearth reflection serializer shall reproduce an equal value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/mod.rs:348`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct holding every reflect kind
- **WHEN** it is written to postcard bytes and read back with the typed deserializer
- **THEN** from reflect of the result equals the original

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-094
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-094 fails

### Requirement: HRF-095 Missing registration or serialization data

If a value or field type has no registration or no serialization type data, then the Hearth reflection serializer shall return an error that names the type and the field path from the root value.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_info_stack.rs:18`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct whose field holds an unregistered type
- **WHEN** the struct is serialized
- **THEN** an error names the unregistered type and the field path from the struct

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-095
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-095 fails

### Requirement: HRF-096 Functions are not serializable

If a reflected value of function kind is serialized or deserialized, then the Hearth reflection serializer shall reject it with an error that names the function type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/mod.rs:660`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct holding a dynamic function field
- **WHEN** the struct is serialized
- **THEN** an error reports that functions cannot be serialized

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-096
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-096 fails

### Requirement: HRF-097 Serializer processors

Where a serializer or deserializer processor is supplied, the Hearth reflection serializer shall offer each value to the processor first, use the processor output for every value it handles and propagate the first processor error.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/processor.rs:132`, `crates/bevy_reflect/src/serde/de/processor.rs:141`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a processor that writes asset handles as their paths and fails on one marked type
- **WHEN** a struct with a handle field and then a struct with the marked type are serialized
- **THEN** the first output holds the path and the second returns the processor error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-097
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-097 fails

### Requirement: HRF-098 Processor output type check

If a deserializer processor returns a value of a type other than the requested type, then the Hearth reflection serializer shall make the from reflect conversion of that value fail.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/de/mod.rs:779`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a processor that returns a string for an integer field
- **WHEN** the struct is deserialized and converted with from reflect
- **THEN** the conversion fails

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-098
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-098 fails

### Requirement: HRF-099 Skipped fields and defaults

When a field is marked to skip serialization, the Hearth reflection serializer shall omit it from the output and fill it on deserialization from its declared default or the default of its type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/type_data.rs:7`, `crates/bevy_reflect/src/serde/type_data.rs:118`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with fields a and b where b skips serialization with default 7
- **WHEN** it is serialized and deserialized
- **THEN** the output has no b and the read value has b = 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-099
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-099 fails

### Requirement: HRF-100 Native serialize type data

When a registered type carries serialize or deserialize type data, the Hearth reflection serializer shall write and read values of that type with the native serialization of the type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/type_registry.rs:841`, `crates/bevy_reflect/src/type_registry.rs:884`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an opaque type Uuid registered with serialize and deserialize type data
- **WHEN** a Uuid value is serialized and read back
- **THEN** the output is the native string form and the read value is equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-100
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-100 fails

### Requirement: HRF-101 Registry-aware serialization type data

When a registered type carries registry-aware serialize or deserialize type data, the Hearth reflection serializer shall pass the type registry to the custom serialization of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/ser/serialize_with_registry.rs:42`, `crates/bevy_reflect/src/serde/de/deserialize_with_registry.rs:44`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a type whose custom serialization writes a nested reflected value through the registry
- **WHEN** the type is serialized and deserialized
- **THEN** the nested value round trips

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-101
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-101 fails

### Requirement: HRF-102 Dynamic values need a represented type

If a dynamic value without a represented type is serialized, then the Hearth reflection serializer shall reject it with an error that the value has no type information.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/mod.rs:150`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct without a represented type
- **WHEN** it is serialized
- **THEN** an error reports the missing type information

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-102
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-102 fails

### Requirement: HRF-103 Dynamic values with a represented type

When a dynamic value with a represented type is serialized and deserialized, the Hearth reflection serializer shall write it as the represented type and read back an equal value of that type.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/serde/mod.rs:161`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a dynamic struct representing Foo
- **WHEN** it is serialized and deserialized
- **THEN** the output is the Foo layout and the read value equals the source

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-103
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-103 fails
