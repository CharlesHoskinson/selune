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

Targets: MoonBit native and wasm-gc. Under council ruling Q1/EXC-HEA-003, a wasm-gc main-thread blocking receive completes at once (HEA-232) or yields (HEA-233), and native delivery across OS threads is HEA-235. Bridge ops: worker_spawn_arena, worker_post_arena, worker_on_message (see design.md, bridge gaps).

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

The Hearth memory size shall choose terabytes for a size of at least 1099511627776 bytes, gigabytes for at least 1073741824 bytes, megabytes for at least 1048576 bytes, kilobytes for at least 1024 bytes and bytes for every smaller size including zero.

Source: Bevy v0.20.1 `bevy_utils/src/memory_size.rs:73` (behaviour); type or entry point `bevy_utils/src/memory_size.rs:72`.
Known Bevy quirk: a size of zero bytes selects bytes although its value in that unit is 0, below the documented at least 1, `bevy_utils/src/memory_size.rs:68` and `bevy_utils/src/memory_size.rs:82`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** sizes of 0, 1023, 1024, 1048576, 1073741824, 1099511627776 and 1125899906842624 bytes
- **WHEN** the unit is chosen for each
- **THEN** the units are bytes, bytes, kilobytes, megabytes, gigabytes, terabytes and terabytes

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

The Hearth generated identifier type shall give the identifiers of each identifier type the values 1, 2, 3 and onwards in creation order within the process, and fail every creation after the identifier 4294967295.

Source: Bevy v0.20.1 `bevy_utils/src/atomic_id.rs:26` (behaviour); type or entry point `bevy_utils/src/atomic_id.rs:6`.
Deviation from Bevy v0.20.1: Hearth fails every creation once the space is exhausted; Bevy's fetch_add counter wraps, so only the creation that reads 0 panics and later creations repeat 1, 2 and onwards, contradicting the documented global uniqueness at `bevy_utils/src/atomic_id.rs:8`, citing `bevy_utils/src/atomic_id.rs:26`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a newly defined identifier type
- **WHEN** three identifiers are created, then the counter is set to 4294967295 and three more are created
- **THEN** the first three are 1, 2 and 3, the fourth is 4294967295, and the fifth and sixth creations fail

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

### Requirement: HEA-235 Native buffered channel across OS threads

Where the target is MoonBit native, the Hearth buffered channel shall deliver each flushed batch of a sender on one OS thread to a blocking receive on another OS thread in flush order, and block the receiver until a batch arrives.

Source: Bevy v0.20.1 `bevy_utils/src/buffered_channel.rs:72` (behaviour: recv_blocking on std non-wasm builds, `buffered_channel.rs:73`); type or entry point `bevy_utils/src/buffered_channel.rs:16`.
Ruling Q1/EXC-HEA-003 (modify) and Q2: native parity stays required until the C-FFI thread probe HEA-237 runs.

Targets: MoonBit native. Bridge ops: OS threads through the native C host (pthreads, council ruling Q2); gap until the probe HEA-237 passes.

#### Scenario: Acceptance

- **GIVEN** a buffered channel, a receiver on OS thread R and a sender on OS thread S
- **WHEN** R calls the blocking receive, then S sends 1 and 2, flushes, sends 3 and flushes
- **THEN** R stays blocked until the first flush, then receives the batches [1, 2] and [3] in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the receive return before a batch is flushed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-235 fails
