# Hearth schedule executors

## ADDED Requirements

### Requirement: HEB-156 Executor selection

When an executor is set on a schedule, the Hearth scheduler shall initialize that executor with the built schedule and run the schedule with it from the next run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:556`, `crates/bevy_ecs/src/schedule/schedule.rs:641`, `crates/bevy_ecs/src/schedule/executor/mod.rs:48`.

#### Scenario: Acceptance

- **GIVEN** a schedule that ran once with the default executor, then set to a single-threaded executor
- **WHEN** the schedule runs again
- **THEN** the single-threaded executor is initialized before the run and runs every system once

#### Scenario: Default executor

- **GIVEN** a new schedule on wasm32, or built without the std feature, or built without the multi_threaded feature
- **WHEN** the schedule runs
- **THEN** it runs with the single-threaded executor, and with the multi-threaded executor on native targets with both features

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-156
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-156 fails

### Requirement: HEB-157 Multi-threaded executor ordering

Where the multi-threaded executor is selected, the Hearth scheduler shall start each system at most once per run and only after every system ordered before it has finished or been skipped.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:757`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:742`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:747`.

#### Scenario: Acceptance

- **GIVEN** a schedule with the multi-threaded executor and systems A then B chained, where A has a run condition that returns false and B inserts resource R
- **WHEN** the schedule runs
- **THEN** A is skipped, B runs once and R exists after the run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-157
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-157 fails

### Requirement: HEB-158 Apply-deferred system

When an apply-deferred system runs, the Hearth scheduler shall apply the pending deferred buffers of every system that has finished and whose buffers are not yet applied, including systems of earlier runs whose buffers a disabled final apply-deferred left pending.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:132`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:683`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:215`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:740`.

#### Scenario: Acceptance

- **GIVEN** system A that queues a spawn and an explicit apply-deferred system after A
- **WHEN** the schedule runs up to the apply-deferred system
- **THEN** the spawned entity exists when the next system starts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-158
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-158 fails

### Requirement: HEB-159 Pipe parameter failure

If the first system of a pipe has a parameter that fails validation without the skip flag, then the Hearth scheduler shall pass the validation error to the error handler and run neither system body of the pipe.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/combinator.rs:513`, `crates/bevy_ecs/src/system/function_system.rs:718`, `crates/bevy_ecs/src/system/system.rs:404`.

#### Scenario: Acceptance

- **GIVEN** a pipe whose first system requires a missing resource, and the default error handler
- **WHEN** the schedule runs
- **THEN** the default handler panics on the validation error and neither system body runs

#### Scenario: Second system parameter fails

- **GIVEN** a pipe whose second system requires a missing resource, and an error handler that records calls
- **WHEN** the schedule runs
- **THEN** the first system body runs, the second does not, and the handler is called once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-159
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-159 fails

### Requirement: HEB-160 System panic propagation

If a system raises a panic error during a schedule run, then the Hearth scheduler shall pass it to the error handler as a Panic-severity error with a system context and continue the run after the handler returns.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:283`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:308`, `crates/bevy_ecs/src/error/handler.rs:155`.

Ruling: council Q1/EXC-HEB-003 (accept, limited): Bevy catches the unwind of a panicking system (single_threaded.rs:283, std feature only); Hearth routes a raised panic error the same way, and catching a fatal MoonBit panic stays the exception (see HEB-277).

#### Scenario: Acceptance

- **GIVEN** a schedule with a system that raises a panic error with message P, and the default error handler
- **WHEN** the schedule runs
- **THEN** the default handler panics for Panic severity, so the app stops with a message containing P (HEB-277)

#### Scenario: Non-panicking handler

- **GIVEN** a schedule with a system A that raises a panic error, a system B ordered after A, and an error handler that records calls without panicking
- **WHEN** the schedule runs with either executor
- **THEN** the handler is called once with a system context naming A, B runs, and the run returns normally (Bevy test panic_to_error)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-160
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-160 fails

### Requirement: HEB-266 Native concurrent system execution

Where the target is native and the multi_threaded feature is enabled, when the multi-threaded executor has a ready system, the Hearth scheduler shall start it on a compute task pool thread alongside the running systems only for a system that is not exclusive, whose access and condition access conflict with no running system, and, for a non-send system, that finds the schedule thread free.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:531`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:638`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:667`, `crates/bevy_ecs/src/schedule/executor/mod.rs:48`.

Ruling: council Q1/EXC-HEB-001 (modify) and Q2; the native half is required, pending the C FFI thread and GC probe; a measured probe failure narrows it through EXC-HEB-001.

#### Scenario: Acceptance

- **GIVEN** a native build with the multi_threaded feature, a compute task pool of 4 threads, and unordered systems A writing resource R1 and B writing resource R2 that each wait on a two-party barrier
- **WHEN** the schedule runs once with the multi-threaded executor
- **THEN** both systems pass the barrier, so they ran at the same time, and the run returns

#### Scenario: Conflicting access runs one at a time

- **GIVEN** the same build and unordered systems A and B that both write resource R1 and record the number of systems running inside them
- **WHEN** the schedule runs once with the multi-threaded executor
- **THEN** the largest recorded number of running systems is 1

#### Scenario: Exclusive system then non-send system

- **GIVEN** a chain of an exclusive system followed by a non-send system that sets a non-send marker to true
- **WHEN** the schedule runs once with the multi-threaded executor
- **THEN** the marker is true, so the exclusive system released the schedule thread (Bevy test exclusive_system_reporting_send_releases_the_local_thread)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-266
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-266 fails

### Requirement: HEB-267 Native main thread executor for non-send systems

Where the target is native and the multi_threaded feature is enabled, when the multi-threaded executor runs a non-send system, the Hearth scheduler shall run it on the thread of the MainThreadExecutor resource that the world holds, or on the thread that called the schedule run in the absence of that resource.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:267`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:671`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:884`, `crates/bevy_tasks/src/task_pool.rs:336`.

Ruling: council Q1/EXC-HEB-001 (modify) and Q2; the native half is required, pending the C FFI thread and GC probe; a measured probe failure narrows it through EXC-HEB-001.

#### Scenario: Acceptance

- **GIVEN** a native build with the multi_threaded feature, a world without a MainThreadExecutor and a non-send system that records its thread id
- **WHEN** the schedule is run from thread T with the multi-threaded executor
- **THEN** the recorded thread id is T

#### Scenario: Main thread executor resource

- **GIVEN** a MainThreadExecutor created on thread M and inserted into the world, and a non-send system that records its thread id
- **WHEN** the schedule runs with the multi-threaded executor while thread M ticks that executor
- **THEN** the recorded thread id is M

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-267
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-267 fails

### Requirement: HEB-277 Fatal panics stop the app

If a system, condition or command aborts with a fatal panic, then the Hearth runtime shall end the program on native and trap the wasm-gc instance without running any further system or command and without calling the error handler.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:283`, `crates/bevy_ecs/src/world/command_queue.rs:508`.

Ruling: council Q1/EXC-HEB-003 (accept): catching a fatal MoonBit panic is the exception; the fatal default handling is preserved, as in Bevy with no catch configured.

#### Scenario: Acceptance

- **GIVEN** a schedule with a system that aborts with a fatal panic followed by a system that writes a marker file
- **WHEN** the app runs on native
- **THEN** the process exits with a nonzero status and the marker file does not exist

#### Scenario: wasm-gc

- **GIVEN** the same schedule on wasm-gc
- **WHEN** the app runs
- **THEN** the instance traps and the second system does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-277
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-277 fails
