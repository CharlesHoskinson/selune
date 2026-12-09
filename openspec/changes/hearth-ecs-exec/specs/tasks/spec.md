# Hearth tasks

## ADDED Requirements

### Requirement: HEB-254 Scope results in spawn order

When tasks are spawned in a task pool scope, the Hearth task pool shall return their outputs in the order the tasks were spawned.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/task_pool.rs:317`, `crates/bevy_tasks/src/single_threaded_task_pool.rs:111`.

#### Scenario: Acceptance

- **GIVEN** a scope that spawns tasks returning 1, 2 and 3
- **WHEN** the scope returns
- **THEN** the result is [1, 2, 3]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-254
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-254 fails

### Requirement: HEB-255 Single-threaded pool builder settings

Where the single-threaded task pool is used, the Hearth task pool builder shall accept thread count, stack size, thread name and thread callback settings and build a pool that runs every task on the calling thread.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/single_threaded_task_pool.rs:28`, `crates/bevy_tasks/src/single_threaded_task_pool.rs:51`.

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

Source: Bevy v0.20.1 `crates/bevy_tasks/src/task_pool.rs:317`.

#### Scenario: Acceptance

- **GIVEN** a scope whose task opens a nested scope that spawns 10 counting tasks
- **WHEN** the outer scope returns
- **THEN** the count is 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-256
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-256 fails

### Requirement: HEB-257 Local tasks

When a task is spawned with spawn_local, the Hearth task pool shall run it on the thread that spawned it.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/task_pool.rs:584`, `crates/bevy_tasks/src/single_threaded_task_pool.rs:217`.

#### Scenario: Acceptance

- **GIVEN** a pool and a task spawned locally that records its thread
- **WHEN** the task completes
- **THEN** the recorded thread is the spawning thread

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-257
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-257 fails

### Requirement: HEB-258 Executor ticking

When an executor is ticked, the Hearth executor shall run at most one ready task and report whether it ran a task.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/edge_executor.rs:117`, `crates/bevy_tasks/src/thread_executor.rs:44`.

#### Scenario: Acceptance

- **GIVEN** an executor with two ready tasks
- **WHEN** try_tick is called three times
- **THEN** the calls return true, true and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-258
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-258 fails

### Requirement: HEB-259 Executor shutdown

When an executor is shut down, the Hearth executor shall keep the output of each task that finished before the shutdown readable through its task handle.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/edge_executor.rs:568`.

#### Scenario: Acceptance

- **GIVEN** an executor whose task finished with output hello
- **WHEN** the executor is shut down and the task handle is awaited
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

Source: Bevy v0.20.1 `crates/bevy_tasks/src/slice.rs:5`.

#### Scenario: Acceptance

- **GIVEN** a slice of 10 numbers and a chunk size of 3
- **WHEN** par_chunk_map sums each chunk
- **THEN** the result has four sums in chunk order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-261
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-261 fails

### Requirement: HEB-262 Parallel iterator adapters

When a parallel iterator is adapted, the Hearth parallel iterator shall produce the same items as the sequential iterator with the same adapter.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/iter/mod.rs:15`.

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

Source: Bevy v0.20.1 `crates/bevy_tasks/src/usages.rs:15`, `crates/bevy_tasks/src/usages.rs:21`.

#### Scenario: Acceptance

- **GIVEN** an uninitialized compute pool
- **WHEN** try_get is called, then get_or_init twice
- **THEN** try_get returns none and both get_or_init calls return the same pool

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-263
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-263 fails

### Requirement: HEB-264 Main-thread task ticking

When the global task pools are ticked on the main thread, the Hearth task pool registry shall run at most 100 local tasks per pool executor in that tick.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/usages.rs:86`.

#### Scenario: Acceptance

- **GIVEN** a pool executor with 150 ready local tasks
- **WHEN** the main-thread tick runs once
- **THEN** exactly 100 tasks ran

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-264
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-264 fails

### Requirement: HEB-265 Available parallelism

The Hearth task pool shall report the available parallelism as the number of logical cores available to the process, or 1 on a host that cannot report it.

Source: Bevy v0.20.1 `crates/bevy_tasks/src/lib.rs:128`.

#### Scenario: Acceptance

- **GIVEN** a host that cannot report its core count
- **WHEN** available parallelism is read
- **THEN** it returns 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-265
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-265 fails
