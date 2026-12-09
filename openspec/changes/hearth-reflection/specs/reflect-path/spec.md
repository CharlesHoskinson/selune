# Hearth reflection: path strings over reflected values

## ADDED Requirements

### Requirement: HRF-084 Path string parsing

When a path string is parsed, the Hearth reflect path parser shall produce the ordered accesses it denotes, each with the byte offset just after its leading token, reading dot or bare name as a field name, dot or bare integer as a tuple index, hash integer as a field index and bracketed integer as a list index.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/parse.rs:86`, `crates/bevy_reflect/src/path/parse.rs:111`, `crates/bevy_reflect/src/path/parse.rs:130`, `crates/bevy_reflect/src/path/mod.rs:444`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the path string foo#1.0[3].bar
- **WHEN** it is parsed
- **THEN** the accesses are field foo at offset 3, field index 1 at offset 4, tuple index 0 at offset 6, list index 3 at offset 8 and field bar at offset 11

#### Scenario: Leading tokens

- **GIVEN** the path strings .w, #0.foo, .5 and [0].x
- **WHEN** each is parsed
- **THEN** they give field w at offset 1; field index 0 at offset 1 then field foo at offset 3; tuple index 5 at offset 1; and list index 0 at offset 1 then field x at offset 4

#### Scenario: Empty path

- **GIVEN** the empty path string
- **WHEN** it is parsed
- **THEN** the parsed path has no accesses

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-084
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-084 fails

### Requirement: HRF-085 Invalid path strings

If a path string is not valid path syntax, then the Hearth reflect path parser shall return a parse error that gives the path, the byte offset just after the leading token of the access that failed to parse, and the error kind of no identifier, expected identifier, invalid index, unclosed bracket, bad close or close before open.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/parse.rs:17`, `crates/bevy_reflect/src/path/parse.rs:86`, `crates/bevy_reflect/src/path/parse.rs:113`, `crates/bevy_reflect/src/path/mod.rs:34`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the path string foo[x]
- **WHEN** it is parsed
- **THEN** a parse error with kind invalid index and offset 4 is returned

#### Scenario: Expected identifier

- **GIVEN** the path string x..
- **WHEN** it is parsed
- **THEN** a parse error with kind expected identifier, naming the dot token, and offset 2 is returned

#### Scenario: Bracket errors

- **GIVEN** the path strings w[, w[0, w[0.a and ]
- **WHEN** each is parsed
- **THEN** they give no identifier at offset 2, unclosed at offset 2, bad close naming the dot at offset 2, and close before open at offset 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-085
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-085 fails

### Requirement: HRF-086 Path access on values

When a parsed path or path string is applied to a reflected value, the Hearth reflect path parser shall return a shared or mutable reference, as a reflected value or as the requested concrete type, to the element reached by following each access in order, and the root itself for an empty path.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/mod.rs:88`, `crates/bevy_reflect/src/path/mod.rs:568`, `crates/bevy_reflect/src/path/access.rs:65`, `crates/bevy_reflect/src/path/mod.rs:69`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct with a field list holding a tuple struct whose field 0 is 7
- **WHEN** the path list[0].0 is read and then written with 9
- **THEN** the read gives 7 and the struct then holds 9 at that place

#### Scenario: Arrays, tuples and enum variants

- **GIVEN** a value with fields array = [86, 75, 309], tuple = (true, 1.23) and tuple_variant = F::Tuple(123, 321)
- **WHEN** the paths array[2], tuple.1 and tuple_variant.1 are read
- **THEN** they give 309, 1.23 and 321

#### Scenario: Empty path and wrong concrete type

- **GIVEN** a value v whose field w holds a usize 1
- **WHEN** the empty path is read, and path w is read as a string
- **THEN** the empty path gives v itself and the typed read returns an invalid-downcast error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-086
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-086 fails

### Requirement: HRF-087 Path access errors

If a path access does not match the value it is applied to, then the Hearth reflect path parser shall return an access error that gives the failing access, its offset for an access parsed from a string, and an error kind of missing field, incompatible kinds or incompatible enum variant types.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/access.rs:55`, `crates/bevy_reflect/src/path/access.rs:65`, `crates/bevy_reflect/src/path/error.rs:8`, `crates/bevy_reflect/src/path/error.rs:54`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** a struct x without a field named notreal
- **WHEN** the path x.notreal is read
- **THEN** an access error for field notreal with kind missing field of a struct and offset 2 is returned

#### Scenario: Incompatible kinds

- **GIVEN** a struct x and a list y
- **WHEN** the paths x[0] and y.x are read
- **THEN** both fail with incompatible kinds at offset 2, expected list but found struct, and expected struct but found list

#### Scenario: Wrong enum variant type

- **GIVEN** a field unit_variant holding a unit variant
- **WHEN** the path unit_variant.0 is read
- **THEN** an access error with incompatible enum variant types, expected tuple but found unit, at offset 13 is returned

#### Scenario: Out-of-range list index

- **GIVEN** a list of length 2
- **WHEN** the path [5] is read
- **THEN** an access error with kind missing field of a list is returned

#### Scenario: Built access has no offset

- **GIVEN** a parsed path built by pushing field missing
- **WHEN** it is read on a struct without that field
- **THEN** the access error carries no offset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-087
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-087 fails

### Requirement: HRF-088 Path building

When a field name, field index, tuple index or list index is pushed onto a parsed path, or two parsed paths are joined, the Hearth reflect path parser shall append the accesses in order, give pushed accesses no offset, and keep the offsets of joined accesses unchanged.

Source: Bevy v0.20.1 `crates/bevy_reflect/src/path/mod.rs:473`, `crates/bevy_reflect/src/path/mod.rs:496`, `crates/bevy_reflect/src/path/mod.rs:507`, `crates/bevy_reflect/src/path/mod.rs:518`, `crates/bevy_reflect/src/path/mod.rs:562`.

Host: none; pure MoonBit on native and wasm-gc.

#### Scenario: Acceptance

- **GIVEN** an empty parsed path
- **WHEN** field foo and list index 2 are pushed and the parsed path .bar is joined
- **THEN** the path displays as .foo[2].bar, the first two accesses have no offset, bar keeps offset 1, and the path reaches the same element as the parsed string foo[2].bar

#### Scenario: Join keeps both paths

- **GIVEN** the parsed paths .inventory#0 and .1[2].0
- **WHEN** the first is joined with the second
- **THEN** the result performs the accesses of the first then the second, and the first path is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks the behaviour stated in HRF-088
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRF-088 fails
