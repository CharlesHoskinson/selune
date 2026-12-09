# Hearth reflection: path strings over reflected values

## ADDED Requirements

### Requirement: HRF-084 Path string parsing

When a path string is parsed, the Hearth reflect path parser shall produce the ordered accesses it denotes, reading dot name as a field name, hash index as a field index, dot index as a tuple index and a bracketed index as a list index, with the first leading dot or hash optional.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/mod.rs:372`, `crates/bevy_reflect/src/path/mod.rs:444`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the path string foo#1.0[3].bar
- **WHEN** it is parsed
- **THEN** the accesses are field foo, field index 1, tuple index 0, list index 3 and field bar

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-084
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-084 fails

### Requirement: HRF-085 Invalid path strings

If a path string is not valid path syntax, then the Hearth reflect path parser shall return a parse error that gives the byte offset of the failure and the kind of the expected token.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/parse.rs:13`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the path string foo[x]
- **WHEN** it is parsed
- **THEN** a parse error is returned whose offset points into the bracketed index

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-085
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-085 fails

### Requirement: HRF-086 Path access on values

When a parsed path or path string is applied to a reflected value, the Hearth reflect path parser shall return a shared or mutable reference, as a reflected value or as the requested concrete type, to the element reached by following each access in order.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/mod.rs:252`, `crates/bevy_reflect/src/path/mod.rs:51`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with a field list holding a tuple struct whose field 0 is 7
- **WHEN** the path list[0].0 is read and then written with 9
- **THEN** the read gives 7 and the struct then holds 9 at that place

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-086
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-086 fails

### Requirement: HRF-087 Path access errors

If a path access does not match the value it is applied to, then the Hearth reflect path parser shall return an access error that gives the failing access, its offset in the path and the error kind of missing field, incompatible kinds or incompatible enum variant types.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/error.rs:54`, `crates/bevy_reflect/src/path/error.rs:8`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct without a field named missing
- **WHEN** the path missing is read
- **THEN** an access error with kind missing field and offset 0 is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-087
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-087 fails

### Requirement: HRF-088 Path building

When a field name, field index, tuple index or list index is pushed onto a parsed path, or two parsed paths are joined, the Hearth reflect path parser shall append the accesses in order with offsets that continue the existing path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/mod.rs:473`, `crates/bevy_reflect/src/path/mod.rs:562`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty parsed path
- **WHEN** field foo and list index 2 are pushed and a path .bar is joined
- **THEN** the path displays as foo[2].bar and reaches the same element as the parsed string

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-088
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-088 fails
