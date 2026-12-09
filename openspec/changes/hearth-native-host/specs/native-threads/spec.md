# Hearth native host threads and the thread probe

## ADDED Requirements

### Requirement: HNH-034 Thread spawn

When Hearth asks for an OS thread, the Hearth native host shall create a pthread with the requested name and stack size, run the given MoonBit entry on it and return a join handle.

Source: POSIX `pthread_create`, `pthread_attr_setstacksize`, `pthread_setname_np` (Linux); Hearth HEB-269.

Serves: HEB-269, HRN-011.

#### Scenario: Acceptance

- **GIVEN** a request for thread "TaskPool (0)" with a 2 MiB stack
- **WHEN** the thread starts
- **THEN** the thread name read back is "TaskPool (0)" and the stack size read from its attributes is 2 MiB

#### Scenario: Edge case

- **GIVEN** a name longer than the Linux limit of 15 bytes
- **WHEN** the thread starts
- **THEN** the name is cut to its first 15 bytes and the host reports the cut

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-034 fails

### Requirement: HNH-035 Thread callbacks and join

When a host thread starts and when it ends, the Hearth native host shall run the spawn callback on that thread before its first task and the destroy callback on that thread after its last task, and return from join only after the destroy callback has returned.

Source: POSIX `pthread_join`; Hearth HEB-270.

Serves: HEB-270, HRN-012.

#### Scenario: Acceptance

- **GIVEN** a pool of 4 threads with counting callbacks
- **WHEN** the pool runs one task per thread and is dropped
- **THEN** the spawn and destroy counts are each 4 and every count was taken on its own thread

#### Scenario: Edge case

- **GIVEN** a thread whose task panics
- **WHEN** the pool is dropped
- **THEN** the destroy callback still runs once on that thread

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-035 fails

### Requirement: HNH-036 Cross thread channel barrier and wake

The Hearth native host shall provide a bounded channel, a barrier and a wake-up event built on pthread mutexes and condition variables that block the calling OS thread until the peer thread sends, arrives or signals.

Source: POSIX `pthread_mutex_lock`, `pthread_cond_wait`, `pthread_cond_signal`; Hearth EXC-HEA-003 (hearth-ecs-data proposal.md:57).

Serves: HRN-011, HRN-012, HEA-205, HEA-210, HEA-216.

#### Scenario: Acceptance

- **GIVEN** a capacity 1 channel between the main thread and a render thread
- **WHEN** the main thread sends twice before the render thread receives
- **THEN** the second send blocks until the first item is received

#### Scenario: Edge case

- **GIVEN** a barrier of 3 participants on 3 threads
- **WHEN** all 3 wait
- **THEN** all 3 return and exactly one is leader

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-036 fails

### Requirement: HNH-037 Thread probe

When the thread probe runs on a native build, the Hearth thread probe shall run each probe case 10 times and record per case the run count, crash count, ThreadSanitizer report count, wrong-result count and external-object finalizer mismatch count, marking the case clean only when all four failure counts are 0.

Source: Council Q2 and Q1/EXC-HEA-003, Q1/EXC-HEB-001 (run/council/DECISIONS.md); MoonBit `~/.moon/lib/runtime/runtime.c:586`, `runtime.c:78`, `runtime.c:614`; case list in design.md "Thread probe".

Serves: HEB-266, HEB-267, HEB-268, HEB-269, HEB-270, HEB-271, HRN-011, HRN-012, HEA-205, HEA-209, HEA-210, HEA-216.

#### Scenario: Acceptance

- **GIVEN** a native build of the probe with the case list of design.md (one pthread running MoonBit, MoonBit on 2 or more pthreads at once on disjoint objects, one object handed between threads, cycle collection on a non-main thread, spawn and destroy callbacks with names and stack sizes, and blocking barrier, channel and block_on waits across threads)
- **WHEN** the probe runs under ThreadSanitizer
- **THEN** the receipt lists each case with 10 runs and its four failure counts

#### Scenario: Edge case

- **GIVEN** a case whose third run crashes
- **WHEN** the probe runs
- **THEN** that case is recorded with crash count at least 1 and is not marked clean, and the other cases still run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-037 fails

### Requirement: HNH-038 Probe gate on host threads

If no thread probe receipt exists for the current tree or any probe case in it is not clean, then the Hearth native host shall refuse to run MoonBit code on any thread it creates and report the unclean cases as the measured scope of the native halves of EXC-HEA-003 and EXC-HEB-001.

Source: Council Q2 ruling and Q1/EXC-HEA-003, Q1/EXC-HEB-001 rulings (run/council/DECISIONS.md); hearth-ecs-exec proposal.md:49, design.md:74.

Serves: HEB-266, HEB-269, HRN-011, HEA-205.

#### Scenario: Acceptance

- **GIVEN** a tree with no probe receipt
- **WHEN** Hearth asks the host for a thread that would run MoonBit code
- **THEN** the host refuses with an error naming the missing probe receipt

#### Scenario: Edge case

- **GIVEN** a receipt whose cycle collection case is not clean
- **WHEN** the pool is built
- **THEN** the host refuses and the error names that case

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-038 fails
