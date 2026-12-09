# Hearth utilities (bevy_utils behaviour)

## ADDED Requirements

### Requirement: HEA-215 Bloom filter

The Hearth bloom filter shall report every inserted item as possibly present.

Source: Bevy v0.20.1 `bevy_utils/src/bloom_filter.rs:52` (behaviour); type or entry point `bevy_utils/src/bloom_filter.rs:36`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty bloom filter
- **WHEN** 100 items are inserted, and check-insert runs on an inserted item
- **THEN** every inserted item tests as possibly present and check-insert reports present

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports false negatives after many inserts
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-215 fails

### Requirement: HEA-216 Buffered channel

When a buffered sender reaches the channel chunk size, flushes or is dropped, the Hearth buffered channel shall deliver the buffered items to the receiver as one chunk in send order, sending nothing for an empty buffer.

Source: Bevy v0.20.1 `bevy_utils/src/buffered_channel.rs:233` (behaviour); type or entry point `bevy_utils/src/buffered_channel.rs:150`.

Targets: MoonBit native and wasm-gc. Bridge ops: worker_spawn_arena, worker_post_arena, worker_on_message (see design.md, bridge gaps).

#### Scenario: Acceptance

- **GIVEN** a buffered channel with chunk size 4, a buffered sender and its receiver
- **WHEN** items 1, 2 and 3 are sent and the sender flushes, and then flushes again with nothing sent
- **THEN** the receiver gets one chunk 1, 2, 3 in that order, nothing before the flush and nothing for the second flush

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that delivers items in reverse order
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-216 fails

### Requirement: HEA-217 Debug names

Where debug names are enabled, the Hearth debug name shall hold the full type name and a short name without module paths.

Source: Bevy v0.20.1 `bevy_utils/src/debug_info.rs:102` (behaviour); type or entry point `bevy_utils/src/debug_info.rs:79`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type my_mod::Thing
- **WHEN** its debug name is built
- **THEN** the full name is my_mod::Thing and the short name is Thing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps module paths in the short name
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-217 fails

### Requirement: HEA-218 Debug names when disabled

Where debug names are disabled, the Hearth debug name shall hold the fixed placeholder text Enable the debug feature to see the name, enclosed in angle brackets, as both its name and its short name for every type.

Source: Bevy v0.20.1 `bevy_utils/src/debug_info.rs:125` (behaviour); type or entry point `bevy_utils/src/debug_info.rs:11`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a build with debug names disabled and types A and B
- **WHEN** their debug names and short names are built
- **THEN** all four hold the same placeholder text

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the type name when debug names are disabled
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-218 fails

### Requirement: HEA-219 Memory size units

The Hearth memory size shall choose the largest of bytes, kilobytes, megabytes, gigabytes and terabytes, each 1024 times the one before, in which the size is at least 1, using terabytes for every larger size.

Source: Bevy v0.20.1 `bevy_utils/src/memory_size.rs:72`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** sizes of 1023, 1024, 1048576 and 1099511627776 bytes
- **WHEN** the unit is chosen for each
- **THEN** the units are bytes, kilobytes, megabytes and terabytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses powers of 1000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-219 fails

### Requirement: HEA-220 Once flag

The Hearth once flag shall return true from its first set call and false from every later set call.

Source: Bevy v0.20.1 `bevy_utils/src/once.rs:15` (behaviour); type or entry point `bevy_utils/src/once.rs:10`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a new once flag
- **WHEN** set is called three times
- **THEN** the results are true, false, false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns true every time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-220 fails

### Requirement: HEA-221 On-drop guard

When the scope of an on-drop guard ends, the Hearth on-drop guard shall run its callback exactly once.

Source: Bevy v0.20.1 `bevy_utils/src/lib.rs:124` (behaviour); type or entry point `bevy_utils/src/lib.rs:116`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an on-drop guard with a counting callback
- **WHEN** the guarded scope ends normally and a second guarded scope ends by an error
- **THEN** the callback ran once for each scope

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the callback when the scope ends by an error
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-221 fails

### Requirement: HEA-222 Per-thread values

The Hearth parallel queue shall keep one value per thread, created on first use, and drain every per-thread value into one collection in an unspecified order.

Source: Bevy v0.20.1 `bevy_utils/src/parallel_queue.rs:70` (behaviour); type or entry point `bevy_utils/src/parallel_queue.rs:8`.

Targets: MoonBit native and wasm-gc. Bridge ops: worker_spawn_arena, worker_post_arena, worker_on_message (see design.md, bridge gaps).

#### Scenario: Acceptance

- **GIVEN** a parallel queue of lists filled from every available thread
- **WHEN** the queue is drained
- **THEN** the drained collection holds every item pushed by every thread, compared as a multiset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drains only the current thread
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-222 fails

### Requirement: HEA-223 Type-keyed maps

The Hearth type-keyed map shall hold at most one value per type identifier, return the previous value on a repeated insert of a type, and give each type identifier the same hash within one program run.

Source: Bevy v0.20.1 `bevy_utils/src/map.rs:162` (behaviour); type or entry point `bevy_utils/src/map.rs:52`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a type-keyed map
- **WHEN** values are inserted for types A and B and A is inserted again
- **THEN** the second insert of A returns the first value of A, the map holds two entries and the hash of A is stable across calls

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that gives A a new identifier on each call
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-223 fails

Bevy tests used as scenario evidence: `fast_typeid_hash`, `stable_hash_within_same_program_execution`.

### Requirement: HEA-224 Generated unique identifiers

The Hearth generated identifier type shall give each new identifier a nonzero value that differs from every earlier identifier of that type in the process, and fail once the 32-bit identifier space is exhausted.

Source: Bevy v0.20.1 `bevy_utils/src/atomic_id.rs:21`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an identifier type
- **WHEN** three identifiers are created
- **THEN** they are pairwise different and none is zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that starts again at 1 on every call
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-224 fails

### Requirement: HEA-226 Default shorthand

The Hearth default helper shall return the default value of the type that its call site expects.

Source: Bevy v0.20.1 `bevy_utils/src/default.rs:29`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a struct with a default value and a call site that expects it
- **WHEN** the helper is called
- **THEN** the result equals the default value of the struct

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a zeroed value instead of the declared default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-226 fails
