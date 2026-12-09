# Hearth erased value references (bevy_ptr behaviour)

## ADDED Requirements

### Requirement: HEA-186 Erased shared references

The Hearth erased value reference shall read the referenced value as the type from which the reference was created.

Source: Bevy v0.20.1 `bevy_ptr/src/lib.rs:878` (behaviour); type or entry point `bevy_ptr/src/lib.rs:291`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an erased reference created from an integer value 42
- **WHEN** the reference is read as an integer
- **THEN** the value 42 is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reads from a copy taken at another time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-186 fails

### Requirement: HEA-187 Erased mutable references

When a value is written through an erased mutable reference, the Hearth erased mutable reference shall make the written value visible to later reads of the referenced storage.

Source: Bevy v0.20.1 `bevy_ptr/src/lib.rs:937` (behaviour); type or entry point `bevy_ptr/src/lib.rs:307`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a column cell holding 1 and an erased mutable reference to it
- **WHEN** 2 is written through the reference
- **THEN** a later read of the cell returns 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that writes into a temporary
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-187 fails

### Requirement: HEA-188 Erased owned values

When an owned erased value is read out or dropped as its type, the Hearth owned erased value shall hand over the value or run its drop behaviour exactly once, and run no drop for a value discarded without either call.

Source: Bevy v0.20.1 `bevy_ptr/src/lib.rs:1047` (behaviour); type or entry point `bevy_ptr/src/lib.rs:329`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** three owned erased values whose drop behaviour counts calls
- **WHEN** the first is read out, the second is dropped as its type, and the third is discarded without either call
- **THEN** the first is handed over undropped, the second is dropped once, and the third is never dropped

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops a value after it was read out
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-188 fails

### Requirement: HEA-189 Partial moves of erased values

When fields are moved out of a moving erased value, the Hearth moving value shall hand back the remainder as a possibly uninitialised value that runs no drop of its own, leaving each remaining field to be dropped by its own moving value after it is moved out.

Source: Bevy v0.20.1 `bevy_ptr/src/lib.rs:546` (behaviour); type or entry point `bevy_ptr/src/lib.rs:353`.
Field drop: a moving value drops its pointee when it is dropped, bevy_ptr/src/lib.rs:830.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a moving value of a struct with fields A and B whose drops count calls
- **WHEN** field A is moved out and handed to a consumer, the remainder is dropped, then a second run moves B out of the remainder as its own moving value and drops it
- **THEN** A is handed over undropped, dropping the remainder drops neither field, and B is dropped once only when its own moving value is dropped

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build whose remainder drops the whole struct, dropping A as well as B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-189 fails

### Requirement: HEA-190 Erased column slices

The Hearth erased column slice shall return the element at a row index of the column that it views and, in debug builds, panic on an out-of-bounds index.

Source: Bevy v0.20.1 `bevy_ptr/src/lib.rs:1128` (behaviour); type or entry point `bevy_ptr/src/lib.rs:1114`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a column of 4 elements and an erased slice over it
- **WHEN** elements 0 and 3 are read, and in a debug build element 4 is read
- **THEN** elements 0 and 3 equal the column elements 0 and 3, and the read of element 4 panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns element 0 for every index
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-190 fails

### Requirement: HEA-191 Unaligned erased references

The Hearth erased value reference shall read a value out of an unaligned owned erased value with the same result as an aligned read of the same bytes.

Source: Bevy v0.20.1 `bevy_ptr/src/lib.rs:1084` (behaviour); type or entry point `bevy_ptr/src/lib.rs:115`.

Targets: MoonBit native and wasm-gc. Bridge ops: arena_register (see design.md, bridge gaps).

#### Scenario: Acceptance

- **GIVEN** a value staged at an odd byte offset of an arena and the same value at an aligned offset
- **WHEN** both are read
- **THEN** the results are equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reads garbage at odd offsets
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-191 fails
