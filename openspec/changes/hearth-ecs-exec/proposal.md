# Hearth ECS execution, app, state, time and tasks: full parity with Bevy v0.20.1

## Why

Wave 1 (change `selune-bevy-port`, HRT-001..HRT-068) fixed the phase-1 core of the Hearth MoonBit port and deferred sub-states, state-scoped entities, delayed commands, system stepping and the multi-threaded executor. This change states full behavioural parity for the crates owned by task W2-02-ECS-EXEC: `bevy_ecs` (query, system, schedule, change detection, observer, event, message, intern, label, error, batching, never, and the command semantics of `world/command_queue.rs` and `world/deferred_world.rs`), `bevy_app`, `bevy_state`, `bevy_time` and `bevy_tasks`.

Parity here means the observable behaviour of Bevy's public items on both MoonBit targets, native and wasm-gc. Names follow MoonBit idiom. Every public item and every `#[test]` of the owned code in the coverage TSVs (`run/coverage/<crate>.tsv`) is mapped in `coverage.tsv` to one HEB requirement, one Wave 1 HRT requirement, a NOT-API reason or a parity exception.

## Scope

| Capability | EARS ids | Bevy source | Spec |
| --- | --- | --- | --- |
| ecs-query | HEB-001..HEB-032 (32) | bevy_ecs (query) | specs/ecs-query/spec.md |
| ecs-access | HEB-033..HEB-041 (9) | bevy_ecs (query/access, system/access) | specs/ecs-access/spec.md |
| ecs-system | HEB-042..HEB-070 (29) | bevy_ecs (system) | specs/ecs-system/spec.md |
| ecs-commands | HEB-071..HEB-093 (23) | bevy_ecs (system/commands, world/command_queue, world/deferred_world) | specs/ecs-commands/spec.md |
| ecs-change-detection | HEB-094..HEB-103 (10) | bevy_ecs (change_detection) | specs/ecs-change-detection/spec.md |
| ecs-messages | HEB-104..HEB-115 (12) | bevy_ecs (message, event tests) | specs/ecs-messages/spec.md |
| ecs-observers | HEB-116..HEB-129 (14) | bevy_ecs (observer, event) | specs/ecs-observers/spec.md |
| ecs-errors | HEB-130..HEB-134 (5) | bevy_ecs (error) | specs/ecs-errors/spec.md |
| ecs-labels | HEB-135..HEB-137 (3) | bevy_ecs (intern, label, schedule/set) | specs/ecs-labels/spec.md |
| ecs-batching | HEB-138..HEB-138 (1) | bevy_ecs (batching) | specs/ecs-batching/spec.md |
| ecs-schedule | HEB-139..HEB-155 (17) | bevy_ecs (schedule) | specs/ecs-schedule/spec.md |
| ecs-executor | HEB-156..HEB-160 (5) | bevy_ecs (schedule/executor) | specs/ecs-executor/spec.md |
| ecs-stepping | HEB-161..HEB-166 (6) | bevy_ecs (schedule/stepping) | specs/ecs-stepping/spec.md |
| ecs-conditions | HEB-167..HEB-178 (12) | bevy_ecs (schedule/condition) | specs/ecs-conditions/spec.md |
| ecs-graph | HEB-179..HEB-184 (6) | bevy_ecs (schedule/graph) | specs/ecs-graph/spec.md |
| app | HEB-185..HEB-218 (34) | bevy_app | specs/app/spec.md |
| states | HEB-219..HEB-234 (16) | bevy_state | specs/states/spec.md |
| time | HEB-235..HEB-253 (19) | bevy_time | specs/time/spec.md |
| tasks | HEB-254..HEB-265 (12) | bevy_tasks | specs/tasks/spec.md |

Total: 265 requirements, all `ADDED`. Wave 1 requirements HRT-007..HRT-068 stay authoritative for the behaviour they state; `coverage.tsv` maps the items and tests they cover to them instead of restating them.

## Coverage

Denominator: every row of `run/coverage/bevy_app.tsv`, `bevy_state.tsv`, `bevy_time.tsv`, `bevy_tasks.tsv`, and the rows of `bevy_ecs.tsv` under the owned paths: 2658 rows (bevy_app 256, bevy_state 89, bevy_time 147, bevy_tasks 115, bevy_ecs 2051). `coverage.tsv` has one row per source row. Mapped kinds: HEB 2490, HRT 92, NOT-API 55, EXC 21. Checked by `node checks/coverage_check.mjs` (see tasks.md).

NOT-API rows: test fixture types declared inside `#[cfg(test)]` modules, the plugin tuple marker types, and the Rust `Send`/`Sync` bound aliases of `bevy_tasks` (`ConditionalSend`, `ConditionalSendFuture`, `BoxedFuture`, `MaybeSend`, `MaybeSync`), which INVENTORY.md section 2 (F7) treats as a design question with no behaviour of its own.

Tests that check only Rust type properties (`app_exit_size`, `test_uninit_bytes`, `test_command_is_send`, `test_commands_are_send_and_sync`, the `*_compiles` tests) are mapped to the requirement whose behaviour the type serves, not to NOT-API; design.md says how the port reproduces that property or why it is vacuous in MoonBit.

## Parity exceptions

Each row waits for owner sign-off. Until then the listed behaviour is out of scope only provisionally; the substitute is planned work.

| Id | Bevy file:line | Behaviour lost | Reason (measured) | Proposed substitute | Sign-off |
| --- | --- | --- | --- | --- | --- |
| EXC-HEB-001 | `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:86` | Systems, parallel query batches and task-pool tasks running at the same time on several OS threads of the multi-threaded task pool (wall-clock speed-up from parallelism, per-thread spawn and destroy callbacks, thread names and stack sizes) | wasm-gc: Bevy itself uses the single-threaded task pool on wasm32 (bevy_tasks/src/lib.rs:26), so no web behaviour is lost. Native: the pinned MoonBit core library (moonc v1.0.0-rc1+3c0520448, toolchain.lock) exposes no public API that starts an OS thread (measured grep of ~/.moon/lib/core *.mbti: only cooperative TaskGroup::spawn in async/pkg.generated.mbti:92-96), and its async runtime states that all MoonBit code runs in the main thread (~/.moon/lib/core/async/integration.mbt:49). Not measured: whether MoonBit code and its GC can run on threads created through native C FFI. | Run every executor kind and task pool on one thread with the same ordering, skip and output contract (HEB requirements in ecs-executor and tasks); optional later offload of pure data jobs to Jenevelle workers through worker_spawn_arena and worker_post_arena. | pending owner sign-off |
| EXC-HEB-002 | `crates/bevy_ecs/src/error/bevy_error.rs:106` | Capture and filtered printing of the native call stack (backtrace) inside an error and in the error panic hook | The pinned MoonBit core library has no backtrace or stack-capture API (measured grep for backtrace in ~/.moon/lib/core *.mbti: 0 files). Bevy gates this behind its optional backtrace feature (bevy_error.rs:114-122). | Record the creation source location (MoonBit SourceLoc autofill, builtin/pkg.generated.mbti:1343) and the context chain in each error instead of a stack trace. | pending owner sign-off |
| EXC-HEB-003 | `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:282` | Recovery from a panic inside a system or command: catching the unwind, converting it to an error for the error handler and continuing with the remaining commands | The pinned MoonBit core library has no API that catches a panic or abort (measured grep for catch_panic, catch_unwind and try_panic in ~/.moon/lib/core *.mbti: 0 files); a MoonBit panic ends the program on native and traps the wasm-gc instance. | Fallible systems and commands return MoonBit errors (raise) that reach the same error handler; a panic stops the app as Bevy does when no catch is configured. | pending owner sign-off |
| EXC-HEB-004 | `crates/bevy_app/src/hotpatch.rs:22` | Replacing system function bodies in a running process through the Dioxus subsecond binary patcher | The behaviour patches compiled Rust machine code through the dioxus-devtools crate (bevy_app Cargo.toml, optional feature hotpatching); neither the MoonBit native backend nor a wasm-gc module has a code-patching API in the pinned toolchain or in the ABI v3 op table of WIRING-GAPS.md. | Restart-based reload: rebuild and reload the module while keeping the world state through scene serialization. | pending owner sign-off |

The measurements behind these rows are recorded with their commands and digests in `run/receipts/W2-02-ECS-EXEC.json`. Behaviours that Bevy itself compiles out on a target (the Ctrl-C handler outside native targets, the console panic hook outside wasm32, the multi-threaded task pool on wasm32) are stated as `Where` requirements, not exceptions.

## Non-goals

- No implementation code in this change. `libs/hearth` gets only the ledger `libs/hearth/obligations_ecs_exec.mars` (module `HearthEcsExec`).
- No API-name compatibility with Rust Bevy.
- No edit to the Wave 1 change, to `libs/hearth/obligations.mars`, to the Jenevelle wiring change or to `docs/`.
- World storage, entities, components, bundles, relationships, entity disabling and reflection internals of `bevy_ecs` belong to other Wave 2 tasks; requirements here reference them only through observable effects.

## Milestones

1. This change lints with zero defects, `drwatt validate` counts 265 requirements, `mars check` reports 265 rows, and the coverage check reports 0 unmapped rows.
2. Owner rulings on EXC-HEB-001..EXC-HEB-004.
3. `libs/hearth` implementation with one native and one wasm-gc test per requirement; `checks/requirement` calls the runner.
4. Quint models for the protocol-like capabilities (tasks.md follow-up rows), bound to MARS rows.
