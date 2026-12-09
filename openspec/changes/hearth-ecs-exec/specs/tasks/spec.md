# Hearth tasks

## ADDED Requirements

### Requirement: HEB-254 Scope results in spawn order

When tasks are spawned directly from a task pool scope closure, the Hearth task pool shall return their outputs in the order the tasks were spawned.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/task_pool.rs:423`, `crates/bevy_tasks/src/single_threaded_task_pool.rs:305`.

#### Scenario: Acceptance

- **GIVEN** a scope that spawns tasks returning 1, 2 and 3
- **WHEN** the scope returns
- **THEN** the result is [1, 2, 3]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-254
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-254 fails

### Requirement: HEB-255 Single-threaded pool builder settings

Where the multi_threaded feature is disabled, the Hearth task pool builder shall accept and ignore thread count, stack size, thread name and thread callback settings and build a pool that runs every task on the calling thread and reports one thread.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/single_threaded_task_pool.rs:52`, `crates/bevy_tasks/src/single_threaded_task_pool.rs:103`.

#### Scenario: Acceptance

- **GIVEN** a single-threaded pool builder given 8 threads and a thread name
- **WHEN** the pool is built and a scope spawns two tasks
- **THEN** both tasks run on the calling thread and the pool reports one thread

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-255
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-255 fails

### Requirement: HEB-256 Nested scopes

When a task spawned in a scope opens a nested scope, the Hearth task pool shall complete every task of the nested scope before the nested scope returns.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/task_pool.rs:423`, `crates/bevy_tasks/src/task_pool.rs:958`.

#### Scenario: Acceptance

- **GIVEN** a scope whose task opens a nested scope that spawns one task incrementing a counter
- **WHEN** the outer scope returns
- **THEN** the count is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-256
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-256 fails

### Requirement: HEB-257 Local tasks

When a task is spawned with spawn_local, the Hearth task pool shall run it on the thread that spawned it.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/task_pool.rs:588`, `crates/bevy_tasks/src/single_threaded_task_pool.rs:224`.

#### Scenario: Acceptance

- **GIVEN** a pool and a task spawned locally that records its thread
- **WHEN** the task completes
- **THEN** the recorded thread is the spawning thread

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-257
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-257 fails

### Requirement: HEB-258 Executor ticking

When an executor is ticked with try_tick, the Hearth executor shall poll at most one scheduled task once and return whether it found one.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/edge_executor.rs:118`, `crates/bevy_tasks/src/thread_executor.rs:111`.

#### Scenario: Acceptance

- **GIVEN** an executor with two ready tasks
- **WHEN** try_tick is called three times
- **THEN** the calls return true, true and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-258
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-258 fails

### Requirement: HEB-259 Executor shutdown

When an executor is dropped, the Hearth executor shall keep the output of each task that finished before the drop readable through its task handle.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/edge_executor.rs:576`, `crates/bevy_tasks/src/edge_executor.rs:575`.

#### Scenario: Acceptance

- **GIVEN** an executor whose task was ticked to completion with output hello
- **WHEN** the executor is dropped and the task handle is awaited
- **THEN** the handle returns hello

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-259
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-259 fails

### Requirement: HEB-260 Poll a future once

When a future is polled once with now_or_never or check_ready, the Hearth futures helper shall return the output of a ready future and none for a pending future.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/futures.rs:12`, `crates/bevy_tasks/src/futures.rs:22`.

#### Scenario: Acceptance

- **GIVEN** a ready future and a pending future
- **WHEN** both are polled once
- **THEN** the first returns its output and the second returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-260
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-260 fails

### Requirement: HEB-261 Parallel slice mapping

When a slice is mapped in parallel chunks, the Hearth task pool shall return one result per chunk in chunk order.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/slice.rs:45`, `crates/bevy_tasks/src/slice.rs:46`.

#### Scenario: Acceptance

- **GIVEN** the slice 0 to 9 and a chunk size of 3
- **WHEN** par_chunk_map sums each chunk
- **THEN** the result is [3, 12, 21, 9]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-261
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-261 fails

### Requirement: HEB-262 Parallel iterator adapters

When a parallel iterator adapted with map or filter is collected, the Hearth parallel iterator shall produce the same items in the same order as the sequential iterator with the same adapters.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/iter/mod.rs:200`, `crates/bevy_tasks/src/iter/adapters.rs:43`.

#### Scenario: Acceptance

- **GIVEN** a parallel iterator over 0 to 99 with map times two and filter even
- **WHEN** its items are collected
- **THEN** the collection equals the sequential result

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-262
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-262 fails

### Requirement: HEB-263 Global task pools

When a global task pool is requested, the Hearth task pool registry shall return the pool created by its first initialization, or none from try_get before any initialization.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/usages.rs:16`, `crates/bevy_tasks/src/usages.rs:22`.

#### Scenario: Acceptance

- **GIVEN** an uninitialized compute pool
- **WHEN** try_get is called, then get_or_init twice
- **THEN** try_get returns none and both get_or_init calls return the same pool

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-263
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-263 fails

### Requirement: HEB-264 Main-thread task ticking

Where the target is not the web, when the global task pools are ticked on the main thread, the Hearth task pool registry shall call try_tick 100 times on the local executor of each of the three pools.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/usages.rs:99`, `crates/bevy_tasks/src/usages.rs:100`.

#### Scenario: Acceptance

- **GIVEN** initialized compute, async compute and IO pools, with 150 single-poll local tasks on the compute local executor
- **WHEN** the main-thread tick runs once
- **THEN** exactly 100 of those tasks ran

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-264
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-264 fails

### Requirement: HEB-265 Available parallelism

The Hearth task pool shall report the available parallelism as the number of logical cores available to the process, falling back to 1 on a host that cannot report it or has no std.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/lib.rs:131`, `crates/bevy_tasks/src/lib.rs:133`, `crates/bevy_tasks/src/lib.rs:136`.

#### Scenario: Acceptance

- **GIVEN** a host that cannot report its core count
- **WHEN** available parallelism is read
- **THEN** it returns 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-265
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-265 fails
