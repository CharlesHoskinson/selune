# Hearth ECS execution, app, state, time and tasks: full parity with Bevy v0.20.1

## Why

Wave 1 (change `selune-bevy-port`, HRT-001..HRT-068) fixed the phase-1 core of the Hearth MoonBit port and deferred sub-states, state-scoped entities, delayed commands, system stepping and the multi-threaded executor. This change states full behavioural parity for the crates owned by task W2-02-ECS-EXEC: `bevy_ecs` (query, system, schedule, change detection, observer, event, message, intern, label, error, batching, never, and the command semantics of `world/command_queue.rs` and `world/deferred_world.rs`), `bevy_app`, `bevy_state`, `bevy_time` and `bevy_tasks`.

Parity here means the observable behaviour of Bevy's public items on both MoonBit targets, native and wasm-gc. Names follow MoonBit idiom. Every public item and every `#[test]` of the owned code in the coverage TSVs (`run/coverage/<crate>.tsv`) is mapped in `coverage.tsv` to one HEB requirement, one Wave 1 HRT requirement, a NOT-API reason or a parity exception.

## Scope

| Capability | EARS ids | Bevy source | Spec |
| --- | --- | --- | --- |
| ecs-query | HEB-001..HEB-032, HEB-268 (33) | bevy_ecs (query) | specs/ecs-query/spec.md |
| ecs-access | HEB-033..HEB-041 (9) | bevy_ecs (query/access, system/access) | specs/ecs-access/spec.md |
| ecs-system | HEB-042..HEB-070 (29) | bevy_ecs (system) | specs/ecs-system/spec.md |
| ecs-commands | HEB-071..HEB-093, HEB-276 (24) | bevy_ecs (system/commands, world/command_queue, world/deferred_world) | specs/ecs-commands/spec.md |
| ecs-change-detection | HEB-094..HEB-103 (10) | bevy_ecs (change_detection) | specs/ecs-change-detection/spec.md |
| ecs-messages | HEB-104..HEB-115 (12) | bevy_ecs (message, event tests) | specs/ecs-messages/spec.md |
| ecs-observers | HEB-116..HEB-129 (14) | bevy_ecs (observer, event) | specs/ecs-observers/spec.md |
| ecs-errors | HEB-130..HEB-134, HEB-272..HEB-275 (9) | bevy_ecs (error) | specs/ecs-errors/spec.md |
| ecs-labels | HEB-135..HEB-137 (3) | bevy_ecs (intern, label, schedule/set) | specs/ecs-labels/spec.md |
| ecs-batching | HEB-138..HEB-138 (1) | bevy_ecs (batching) | specs/ecs-batching/spec.md |
| ecs-schedule | HEB-139..HEB-155 (17) | bevy_ecs (schedule) | specs/ecs-schedule/spec.md |
| ecs-executor | HEB-156..HEB-160, HEB-266, HEB-267, HEB-277 (8) | bevy_ecs (schedule/executor) | specs/ecs-executor/spec.md |
| ecs-stepping | HEB-161..HEB-166 (6) | bevy_ecs (schedule/stepping) | specs/ecs-stepping/spec.md |
| ecs-conditions | HEB-167..HEB-178 (12) | bevy_ecs (schedule/condition) | specs/ecs-conditions/spec.md |
| ecs-graph | HEB-179..HEB-184 (6) | bevy_ecs (schedule/graph) | specs/ecs-graph/spec.md |
| app | HEB-185..HEB-218, HEB-278, HEB-279 (36) | bevy_app | specs/app/spec.md |
| states | HEB-219..HEB-234 (16) | bevy_state | specs/states/spec.md |
| time | HEB-235..HEB-253 (19) | bevy_time | specs/time/spec.md |
| tasks | HEB-254..HEB-265, HEB-269..HEB-271 (15) | bevy_tasks | specs/tasks/spec.md |

Total: 279 requirements, all `ADDED`. HEB-266..HEB-279 were added in the second correction pass (W4-HEB-PASS2) to apply the council rulings on the parity exceptions and two splits (HEB-278 from HEB-218, HEB-279 from HEB-205); ids are never renumbered, so new ids sit after HEB-265 in their capability. Wave 1 requirements HRT-007..HRT-068 stay authoritative for the behaviour they state; `coverage.tsv` maps the items and tests they cover to them instead of restating them.

## Coverage

Denominator: every row of `run/coverage/bevy_app.tsv`, `bevy_state.tsv`, `bevy_time.tsv`, `bevy_tasks.tsv`, and the rows of `bevy_ecs.tsv` under the owned paths: 2658 rows (bevy_app 256, bevy_state 89, bevy_time 147, bevy_tasks 115, bevy_ecs 2051). `coverage.tsv` has one row per source row. Mapped kinds: HEB 2508, HRT 92, NOT-API 55, EXC 3. Checked by `node checks/coverage_check.mjs` (see tasks.md).

NOT-API rows: test fixture types declared inside `#[cfg(test)]` modules, the plugin tuple marker types, and the Rust `Send`/`Sync` bound aliases of `bevy_tasks` (`ConditionalSend`, `ConditionalSendFuture`, `BoxedFuture`, `MaybeSend`, `MaybeSync`), which INVENTORY.md section 2 (F7) treats as a design question with no behaviour of its own.

Tests that check only Rust type properties (`app_exit_size`, `test_uninit_bytes`, `test_command_is_send`, `test_commands_are_send_and_sync`, the `*_compiles` tests) are mapped to the requirement whose behaviour the type serves, not to NOT-API; design.md says how the port reproduces that property or why it is vacuous in MoonBit.

## Parity exceptions

The owner delegated the rulings on these rows to the council (`run/council/DECISIONS.md`, sections Q1/EXC-HEB-001..004 and Q2, 2026-12-09). The Ruling line of each section governs; the second correction pass (W4-HEB-PASS2) applied them as below.

| Id | Bevy file:line | Behaviour lost | Reason (measured) | Proposed substitute | Sign-off |
| --- | --- | --- | --- | --- | --- |
| EXC-HEB-001 | `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:86` | Contingent, native only: none at present. The row covers only those parts of HEB-266..HEB-271 (concurrent systems, main-thread executor, parallel query batches, pool threads, thread callbacks and shutdown, thread executor ownership) that the C FFI thread probe measures as failing. | wasm-gc: Bevy itself uses the single-threaded executor and task pool on wasm32 (bevy_tasks/src/lib.rs:21, schedule/executor/mod.rs:48), stated by HEB-156 and HEB-255, so no web behaviour is lost. Native: not yet measured; the Q2 probe (MoonBit code and its GC on a C-created OS thread through the C host, with callbacks, thread names and stack sizes) has not run. The pinned core library alone starts no OS thread (~/.moon/lib/core/async/integration.mbt:49). | Native threads through pthreads in the one C host (design.md, Native host). Until the probe runs, HEB-266..HEB-271 stay required; a measured failure narrows them here with its receipt. | council Q1 modify (codex, grok, muse), 2026-12-09; native half waits for the Q2 probe |
| EXC-HEB-003 | `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:282` | Catching a fatal MoonBit panic (abort) inside a system or command and continuing: Bevy's `catch_unwind` recovery of an uncaught panic, after which the queue stays usable (Bevy tests test_command_queue_inner_panic_safe_panic and test_command_queue_inner_nested_panic_safe_panic). | The pinned MoonBit core library has no API that catches a panic or abort (measured grep for catch_panic, catch_unwind and try_panic in ~/.moon/lib/core *.mbti: 0 files); a MoonBit panic ends the program on native and traps the wasm-gc instance. | A raised panic error from a system or command reaches the Bevy-style error handler and the run or queue continues when the handler returns (HEB-160, HEB-276); a fatal panic stops the app, as Bevy does with no catch configured (HEB-277). | council Q1 accept (codex, grok, muse), 2026-12-09 |
| EXC-HEB-004 | `crates/bevy_app/src/hotpatch.rs:22` | Replacing system function bodies in a running process through the Dioxus subsecond binary patcher | The behaviour patches compiled Rust machine code through the dioxus-devtools crate (bevy_app Cargo.toml, optional feature hotpatching); neither the MoonBit native backend nor a wasm-gc module has a code-patching API in the pinned toolchain or in the ABI v3 op table of WIRING-GAPS.md. | System bodies are not patched in a running process. Reload rebuilds the module and keeps the world state through scene serialization (shared with EXC-HEA-001). | council Q1 accept (grok, muse; codex dissent: patch through the HEA hot-swap mechanism), 2026-12-09 |

EXC-HEB-002 (error backtraces) was removed by council ruling Q1/EXC-HEB-002 (modify): opt-in host stack capture is required instead, native through the C host and wasm-gc through JavaScript Error.stack via the bridge, filtered like Bevy, with the source location and context chain as the fallback (HEB-272..HEB-275, HEB-278). Its coverage rows moved to those requirements.

The measurements behind these rows are recorded with their commands and digests in `run/receipts/W2-02-ECS-EXEC.json`. Behaviours that Bevy itself compiles out on a target (the Ctrl-C handler outside native targets, the console panic hook outside wasm32, the multi-threaded task pool on wasm32) are stated as `Where` requirements, not exceptions.

## Bevy bugs (council Q5-rule)

Rule Q5-rule (2026-12-09): copy Bevy where a Bevy test or a saved format pins the result and the code matches its own documentation; fix where the code contradicts its own comment or documentation, terminates the process, or does extra work that a Bevy test or issue marks as a bug. Each fix is a named "Deviation from Bevy v0.20.1" paragraph in its requirement; each copied oddity is a "Known Bevy quirk" paragraph.

| Requirement | Call | What |
| --- | --- | --- |
| HEB-101 | fix | Contiguous mark_all_as_changed records its own line instead of the caller (no track_caller), against the changed_by documentation |
| HEB-103 | fix, and one quirk kept | Untyped (MutUntyped) tick writers skip the column summary tick, against the column documentation; set_last_changed stamping the summary with the run tick is kept |
| HEB-241 | fix | was_paused reads an unpaused clock at relative speed 0 as paused, against its documentation |
| HEB-246 | fix | Timer remaining panics after set_duration below elapsed; Hearth stops at zero |
| HEB-247 | fix | almost_finish changes a finished repeating timer and clears its finished state, against its documentation |
| HEB-264 | fix | The three pools share one local executor, so one call ticks it 300 times against the documented maximum of 100 |
| HEB-275 | fix (by ruling Q1/EXC-HEB-002) | Print the source location and context chain when the host reports no stack, where Bevy prints nothing |
| HEB-013, HEB-138, HEB-179, HEB-251, HEB-253, HEB-279 | copy | Sorted iteration uses world ticks; empty batch-size range returns before the thread-count panic; cycle error documentation names components but returns cycles; first fixed update runs 0 times; delayed-command check is inclusive; web loop runner returns before the first update |

## Non-goals

- No implementation code in this change. `libs/hearth` gets only the ledger `libs/hearth/obligations_ecs_exec.mars` (module `HearthEcsExec`).
- No API-name compatibility with Rust Bevy.
- No edit to the Wave 1 change, to `libs/hearth/obligations.mars`, to the Jenevelle wiring change or to `docs/`.
- World storage, entities, components, bundles, relationships, entity disabling and reflection internals of `bevy_ecs` belong to other Wave 2 tasks; requirements here reference them only through observable effects.

## Milestones

1. This change lints with zero defects, `drwatt validate` counts 279 requirements, `mars check` reports 279 rows, and the coverage check reports 0 unmapped rows.
2. Council rulings on EXC-HEB-001..EXC-HEB-004 applied (W4-HEB-PASS2); the Q2 C FFI thread probe decides the native half of EXC-HEB-001.
3. `libs/hearth` implementation with one native and one wasm-gc test per requirement; `checks/requirement` calls the runner.
4. Quint models for the protocol-like capabilities (tasks.md follow-up rows), bound to MARS rows.
