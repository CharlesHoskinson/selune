# Hearth platform layer (bevy_platform behaviour)

## ADDED Requirements

### Requirement: HEA-192 Hash map operations

The Hearth hash map shall hold at most one value per key and return the value last inserted for a key until that key is removed.

Source: Bevy v0.20.1 `bevy_platform/src/collections/hash_map.rs:1105` (behaviour); type or entry point `bevy_platform/src/collections/hash_map.rs:49`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an empty hash map
- **WHEN** key k gets 1 then 2, key j gets 3, and k is removed
- **THEN** the second insert for k returns 1, k reads 2 before removal and nothing after, and j reads 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the first value inserted for a key
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-192 fails

### Requirement: HEA-193 Hash set operations

The Hearth hash set shall hold each value at most once and compute union, intersection, difference and symmetric difference as set operations.

Source: Bevy v0.20.1 `bevy_platform/src/collections/hash_set.rs:717` (behaviour); type or entry point `bevy_platform/src/collections/hash_set.rs:43`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** sets {1, 2} and {2, 3}
- **WHEN** the four set operations run
- **THEN** union is {1, 2, 3}, intersection {2}, difference {1} and symmetric difference {1, 3}

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns duplicates from union
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-193 fails

### Requirement: HEA-194 Disjoint mutable lookups

If a disjoint mutable lookup names one key more than once, then the Hearth hash map shall panic instead of returning any entry.

Source: Bevy v0.20.1 `bevy_platform/src/collections/hash_map.rs:1056` (behaviour); type or entry point `bevy_platform/src/collections/hash_map.rs:1052`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a map with keys a and b
- **WHEN** disjoint mutable access to a, b, then to a and an absent key c, then to a, a is requested
- **THEN** the first returns two entries, the second returns the entry for a and no value for c, and the third panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns two references to a
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-194 fails

### Requirement: HEA-195 Try insert on an occupied key

If a fallible insert targets a key that holds a value, then the Hearth hash map shall return an occupied error carrying the offered value and keep the stored value.

Source: Bevy v0.20.1 `bevy_platform/src/collections/hash_map.rs:1125`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a map with k mapped to 1
- **WHEN** k is inserted with 2 through the fallible insert
- **THEN** the call returns an occupied error carrying 2 and k maps to 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that overwrites the value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-195 fails

### Requirement: HEA-196 Fixed hasher is deterministic

The Hearth fixed hasher shall return the same hash for equal values in every run of a program.

Source: Bevy v0.20.1 `bevy_platform/src/hash.rs:18` (behaviour); type or entry point `bevy_platform/src/hash.rs:23`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the string bevy
- **WHEN** it is hashed with the fixed hasher in two separate program runs
- **THEN** both runs give the same hash value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that seeds the hasher from a random source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-196 fails

### Requirement: HEA-197 Pre-hashed values

The Hearth pre-hashed value shall hold the hash of its current value after creation and after every mutate call.

Source: Bevy v0.20.1 `bevy_platform/src/hash.rs:63` (behaviour); type or entry point `bevy_platform/src/hash.rs:44`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a pre-hashed value of 1
- **WHEN** the value is mutated to 2
- **THEN** the stored hash equals the hash of 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the hash of 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-197 fails

### Requirement: HEA-198 Pass hasher

If a pass hasher receives input other than a 64-bit integer, then the Hearth pass hasher shall panic.

Source: Bevy v0.20.1 `bevy_platform/src/hash.rs:154` (behaviour); type or entry point `bevy_platform/src/hash.rs:143`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a pass hasher
- **WHEN** the 64-bit integers 5 and 9 are written, and then a string is written
- **THEN** the hash is 9 after the integers and the string write panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that hashes the string bytes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-198 fails

### Requirement: HEA-199 No-op hasher

The Hearth no-op hasher shall start its hash at zero, replace the hash with each 64-bit integer written, and fold each written byte into the hash by rotating the hash left 8 bits and adding the byte.

Source: Bevy v0.20.1 `bevy_platform/src/hash.rs:195` (behaviour); type or entry point `bevy_platform/src/hash.rs:176`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a no-op hasher
- **WHEN** the integer 12345 is written, and the bytes 1 and 2 are written to a second no-op hasher
- **THEN** the first hash is 12345 and the second hash is 258

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that mixes the integer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-199 fails

### Requirement: HEA-200 Aligned vectors

The Hearth aligned vector shall keep the start of its byte storage at a multiple of its declared power-of-two alignment after every growth and shrink.

Source: Bevy v0.20.1 `bevy_platform/src/collections/aligned_vec.rs:208` (behaviour); type or entry point `bevy_platform/src/collections/aligned_vec.rs:107`.

Targets: MoonBit native and wasm-gc. Bridge ops: arena_register (see design.md, bridge gaps).

#### Scenario: Acceptance

- **GIVEN** an aligned vector with alignment 256 staged in a bridge arena
- **WHEN** 100 bytes are pushed, the vector shrinks to fit and grows again
- **THEN** the start offset is a multiple of 256 after each step

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that loses the alignment after growth
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-200 fails

### Requirement: HEA-201 Mutex

While a mutex is locked, the Hearth mutex shall return a would-block result from every try-lock call.

Source: Bevy v0.20.1 `bevy_platform/src/sync/mutex.rs:43` (behaviour); type or entry point `bevy_platform/src/sync/mutex.rs:16`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mutex holding 1
- **WHEN** it is locked and try-lock is called, then the lock is released and try-lock is called again
- **THEN** the first try-lock returns would-block and the second returns the guard

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that grants a second guard while locked
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-201 fails

### Requirement: HEA-202 Read-write lock

While a read-write lock has a writer, the Hearth read-write lock shall return a would-block result from every try-read and try-write call.

Source: Bevy v0.20.1 `bevy_platform/src/sync/rwlock.rs:44` and `bevy_platform/src/sync/rwlock.rs:59` (behaviour); type or entry point `bevy_platform/src/sync/rwlock.rs:16`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a read-write lock
- **WHEN** two readers hold it, then a writer holds it
- **THEN** both read guards coexist, and with the writer present try-read and try-write return would-block

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that admits a reader while a writer holds the lock
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-202 fails

### Requirement: HEA-203 Once

The Hearth once cell shall run the first call-once closure and skip every later call-once closure.

Source: Bevy v0.20.1 `bevy_platform/src/sync/once.rs:161` (behaviour); type or entry point `bevy_platform/src/sync/once.rs:140`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a once cell and a counter
- **WHEN** call-once runs three times with a closure that increments the counter
- **THEN** the counter is 1 and the cell reports completed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs the closure each time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-203 fails

### Requirement: HEA-204 Once lock

When a value is set in a once lock that already holds a value, the Hearth once lock shall return the offered value as an error and keep the stored value.

Source: Bevy v0.20.1 `bevy_platform/src/sync/once.rs:51` (behaviour); type or entry point `bevy_platform/src/sync/once.rs:16`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a once lock holding 1
- **WHEN** 2 is set and get-or-init runs with 3
- **THEN** the set returns an error carrying 2, get-or-init returns 1 without running its closure and the lock holds 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that replaces the stored value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-204 fails

### Requirement: HEA-205 Barrier

When the declared number of participants wait on a barrier, the Hearth barrier shall release all of them and mark exactly one of them as leader.

Source: Bevy v0.20.1 `bevy_platform/src/sync/barrier.rs:33` (behaviour); type or entry point `bevy_platform/src/sync/barrier.rs:13`.

Targets: MoonBit native and wasm-gc. Under council ruling Q1/EXC-HEA-003, a wasm-gc main-thread wait completes at once (HEA-232) or yields (HEA-233), and native waits across OS threads are HEA-234. Bridge ops: worker_spawn_arena, worker_post_arena, worker_on_message (see design.md, bridge gaps).

#### Scenario: Acceptance

- **GIVEN** a barrier for one participant on wasm-gc, and a barrier for four threads on native
- **WHEN** each participant waits
- **THEN** every wait returns and exactly one result reports leader

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that marks every participant as leader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-205 fails

### Requirement: HEA-206 Exclusive cells

The Hearth sync cell shall give mutable access to its value only through an exclusive handle or by consuming the cell, and shared read access only for value types that are safe to share between threads.

Source: Bevy v0.20.1 `bevy_platform/src/cell/sync_cell.rs:33` (behaviour); type or entry point `bevy_platform/src/cell/sync_cell.rs:14`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a sync cell holding a counter
- **WHEN** the counter is incremented through the exclusive handle and the cell is consumed
- **THEN** the consumed value shows the increment

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets two handles exist
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-206 fails

### Requirement: HEA-207 Monotonic instants

The Hearth instant source shall return instants that never decrease within one program run.

Source: Bevy v0.20.1 `bevy_platform/src/time/fallback.rs:41` (behaviour); type or entry point `bevy_platform/src/time/mod.rs:5`.

Targets: MoonBit native and wasm-gc. Bridge ops: raf_request (frame timestamp only), perf_now (proposed, not in ABI v3) (see design.md, bridge gaps).

#### Scenario: Acceptance

- **GIVEN** a running program
- **WHEN** 1000 instants are taken in a row
- **THEN** each instant is greater than or equal to the one before

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns wall-clock time that can step backwards
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-207 fails

### Requirement: HEA-208 Instant arithmetic

If an instant difference or offset would leave the representable range, then the Hearth instant shall return no value from the checked calls, zero from the saturating and plain differences, and a panic from the duration add and subtract operators.

Source: Bevy v0.20.1 `bevy_platform/src/time/fallback.rs:70` (behaviour); type or entry point `bevy_platform/src/time/fallback.rs:30`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** instants a before b
- **WHEN** b is subtracted from a with the checked call, the saturating call and the plain difference, and a duration longer than a is subtracted from a with the operator
- **THEN** the checked call returns no value, the saturating call and the plain difference return zero, and the operator panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that wraps to a large duration
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-208 fails

### Requirement: HEA-209 Sleep

When the current thread sleeps for a duration, the Hearth sleep call shall return no earlier than that duration after the call.

Source: Bevy v0.20.1 `bevy_platform/src/thread.rs:23` (behaviour); type or entry point `bevy_platform/src/thread.rs:3`.
Deviation from Bevy v0.20.1: Hearth measures the sleep with a real nanosecond clock; the Bevy no_std fallback spins on Instant, whose default getter returns raw TSC or cntvct_el0 tick counts as nanoseconds despite its nanosecond-counter comment, so it can return early, citing `bevy_platform/src/time/fallback.rs:165` and `bevy_platform/src/time/fallback.rs:174`.

Targets: MoonBit native and wasm-gc. Bridge ops: perf_now (proposed, not in ABI v3) (see design.md, bridge gaps).

#### Scenario: Acceptance

- **GIVEN** a duration of 20 milliseconds
- **WHEN** sleep runs between two instants
- **THEN** the measured difference is at least 20 milliseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns at once
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-209 fails

### Requirement: HEA-210 Block on a future

When a future is passed to the blocking runner, the Hearth blocking runner shall poll the future until it completes and return its output.

Source: Bevy v0.20.1 `bevy_platform/src/future.rs:24` (behaviour); type or entry point `bevy_platform/src/future.rs:14`.

Targets: MoonBit native and wasm-gc. Under council ruling Q1/EXC-HEA-003, a wasm-gc main-thread block completes at once (HEA-232) or yields (HEA-233), and a native block on a future completed by another OS thread is HEA-236. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a future that yields twice and then returns 7
- **WHEN** the blocking runner runs it
- **THEN** the runner returns 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns before the future completes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-210 fails

### Requirement: HEA-211 Preferences directory on Linux

Where the target operating system is Linux, while XDG_CONFIG_HOME holds an absolute path, the Hearth preferences directory call shall return that path.

Source: Bevy v0.20.1 `bevy_platform/src/dirs/linux.rs:23` (behaviour); type or entry point `bevy_platform/src/dirs/linux.rs:21`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** XDG_CONFIG_HOME set to /cfg
- **WHEN** the preferences directory is read
- **THEN** it is /cfg

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores XDG_CONFIG_HOME
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-211 fails

### Requirement: HEA-212 Linux preferences fallback

Where the target operating system is Linux, while XDG_CONFIG_HOME is unset, empty or not an absolute path, the Hearth preferences directory call shall return the .config folder of a known home directory, and otherwise no path.

Source: Bevy v0.20.1 `bevy_platform/src/dirs/linux.rs:25` (behaviour); type or entry point `bevy_platform/src/dirs/linux.rs:21`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** XDG_CONFIG_HOME set to the empty string
- **WHEN** the preferences directory is read
- **THEN** it is the .config folder of the home directory

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts the empty string as a directory
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-212 fails

Bevy tests used as scenario evidence: `empty_is_not_absolute`.

### Requirement: HEA-213 Preferences directory elsewhere

Where the target is macOS or Windows, the Hearth preferences directory call shall return the Library/Preferences folder of the home directory on macOS and the local application data known folder on Windows, and no path for a folder that cannot be found.

Source: Bevy v0.20.1 `bevy_platform/src/dirs/macos.rs:5` (behaviour); type or entry point `bevy_platform/src/dirs/windows.rs:33`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** builds for macOS and Windows
- **WHEN** the preferences directory is read
- **THEN** macOS returns the Library/Preferences folder of the home directory and Windows the local application data folder

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a Linux path on macOS
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-213 fails

### Requirement: HEA-214 No preferences directory on other targets

Where the target is neither Linux, macOS nor Windows, the Hearth preferences directory call shall return no path.

Source: Bevy v0.20.1 `bevy_platform/src/dirs/mod.rs:27` (behaviour); type or entry point `bevy_platform/src/dirs/mod.rs:26`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a wasm-gc build
- **WHEN** the preferences directory is read
- **THEN** no path is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a Linux path on wasm-gc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-214 fails

### Requirement: HEA-227 Lock poison interface

The Hearth lock primitives shall report no poisoned state and give the poison error and lock result types of the Bevy no_std fallback.

Source: Bevy v0.20.1 `bevy_platform/src/sync/mutex.rs:50`, `bevy_platform/src/sync/rwlock.rs:66` and `bevy_platform/src/sync/once.rs:206` (behaviour); type or entry point `bevy_platform/src/sync/poison.rs:13`.

Targets: MoonBit native and wasm-gc. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mutex, a read-write lock and a once cell that were used without error
- **WHEN** is_poisoned and clear_poison are called on the mutex and the read-write lock, call_once_force on the once cell reads is_poisoned from its once state, and a poison error is built around a guard and unwrapped with into_inner
- **THEN** every is_poisoned call returns false, clear_poison changes nothing, and into_inner returns the guard

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports a lock as poisoned after a normal unlock
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-227 fails

### Requirement: HEA-232 Immediate completions on the browser main thread

Where the target is wasm-gc on the browser main thread, the Hearth sync primitives shall return at once from a barrier wait with one participant, from a block on a future that is already ready, and from a blocking receive on a buffered channel that holds a flushed batch.

Source: Bevy v0.20.1 `bevy_platform/src/sync/barrier.rs:31` (behaviour); `bevy_platform/src/future.rs:14` and `bevy_utils/src/buffered_channel.rs:72` (wasm builds receive through block_on, `buffered_channel.rs:75`); type or entry point `bevy_platform/src/sync/barrier.rs:13`.
Ruling Q1/EXC-HEA-003 (modify): the browser exception covers only cross-thread blocking on the main thread; immediate completions are required.

Targets: MoonBit wasm-gc on the browser main thread. Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a barrier for 1 participant, a future that is ready with 5, and a buffered channel whose sender sent 1 and 2 and flushed
- **WHEN** the main thread waits on the barrier, blocks on the future, and calls the blocking receive
- **THEN** the barrier wait returns with leader true, block on returns 5, and the receive returns the batch [1, 2], each without yielding to the browser

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that yields to the browser or reports an error for an operation that can complete at once
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-232 fails

### Requirement: HEA-233 Cooperative waits yield to the browser

Where the target is wasm-gc on the browser main thread, when a barrier wait, a block on a future or a blocking channel operation cannot complete at once, the Hearth sync primitives shall suspend the calling async task and return control to the browser event loop until another task makes the wait complete.

Source: Bevy v0.20.1 `bevy_platform/src/sync/barrier.rs:31`, `bevy_platform/src/future.rs:14`, `bevy_utils/src/buffered_channel.rs:72` and `bevy_utils/src/buffered_channel.rs:219` (behaviour: blocking waits); type or entry point `bevy_platform/src/future.rs:14`.
Ruling Q1/EXC-HEA-003 (modify): cross-thread blocking on the browser main thread is excepted; a cooperative wait that yields to the browser is required instead. A wait that no task on this thread can complete reports a typed error.

Targets: MoonBit wasm-gc on the browser main thread. Bridge ops: a host resume callback outside animation frames (gap, see design.md bridge gaps; `raf_request` resumes once per frame only).

#### Scenario: Acceptance

- **GIVEN** two async tasks on the main thread, a barrier for 2 participants, and a buffered channel with no flushed batch
- **WHEN** task A waits on the barrier and blocks on receive while task B, scheduled later, waits on the barrier and then sends 9 and flushes
- **THEN** both barrier waits return with exactly one leader, task A receives the batch [9], and the browser event loop ran at least one turn between the first wait and its completion

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spins the main thread instead of yielding while a wait cannot complete
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-233 fails

### Requirement: HEA-234 Native barrier across OS threads

Where the target is MoonBit native, the Hearth barrier shall block each of n OS threads that call wait until n threads have called wait, then release all of them and report exactly one of them as the leader.

Source: Bevy v0.20.1 `bevy_platform/src/sync/barrier.rs:31` (behaviour: std::sync::Barrier on std builds, `barrier.rs:6`); type or entry point `bevy_platform/src/sync/barrier.rs:13`.
Ruling Q1/EXC-HEA-003 (modify) and Q2: native parity stays required until the C-FFI thread probe HEA-237 runs; only a failed probe can reopen a native exception for owner sign-off.

Targets: MoonBit native. Bridge ops: OS threads through the native C host (pthreads, council ruling Q2); gap until the probe HEA-237 passes.

#### Scenario: Acceptance

- **GIVEN** a barrier for 3 participants and 3 OS threads created through the native C host
- **WHEN** each thread calls wait, the third one 50 milliseconds after the others
- **THEN** no thread returns before the third call, all 3 return, and exactly 1 result reports leader true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that releases a waiting thread before all participants arrive
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-234 fails

### Requirement: HEA-236 Native block on a future completed by another thread

Where the target is MoonBit native, the Hearth block on shall block the calling OS thread until a future that another OS thread completes is ready, and return its output.

Source: Bevy v0.20.1 `bevy_platform/src/future.rs:14` (behaviour: async-io or futures-lite block_on on std builds, `future.rs:4`); type or entry point `bevy_platform/src/future.rs:14`.
Ruling Q1/EXC-HEA-003 (modify) and Q2: native parity stays required until the C-FFI thread probe HEA-237 runs.

Targets: MoonBit native. Bridge ops: OS threads through the native C host (pthreads, council ruling Q2); gap until the probe HEA-237 passes.

#### Scenario: Acceptance

- **GIVEN** a future backed by a one-shot slot and an OS thread T that fills the slot with 11 after 50 milliseconds
- **WHEN** the main thread blocks on the future
- **THEN** block on returns 11, and not before T filled the slot

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns before the other thread completes the future
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-236 fails

### Requirement: HEA-237 Native thread and GC probe

The Hearth native host shall run a probe that executes allocating MoonBit code with garbage collection on OS threads created by the C host, and record the probe verdict and any fault it observes.

Source: Bevy v0.20.1 `bevy_platform/src/thread.rs:20` and `bevy_platform/src/sync/barrier.rs:13` (behaviour that needs OS threads); type or entry point: none in Bevy (probe for the port).
Ruling Q2: before the native halves of EXC-HEA-003 and EXC-HEB-001 are decided, run this probe. Deadline: the probe verdict is recorded before any of HEA-234, HEA-235 and HEA-236 is implemented; a failed probe sends the native half back to the owner as an exception.

Targets: MoonBit native. Bridge ops: pthreads through the native C host (council ruling Q2).

#### Scenario: Acceptance

- **GIVEN** a native build of the C host and 4 OS threads created with pthreads, each running MoonBit code that allocates 100000 objects and forces a collection
- **WHEN** the probe runs all 4 threads to completion and joins them
- **THEN** the probe record holds a verdict from the 10-value vocabulary, the thread count 4, and the fault text for any crash, and passed only when every thread finished with its checksum intact

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records passed without running the threads
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEA-237 fails
