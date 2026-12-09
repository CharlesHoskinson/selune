# Design: Hearth ECS execution, app, state, time and tasks

## Evidence ceiling

Every requirement is at L0 (stated, linted, ledger row open). No requirement can reach L1 or above until `libs/hearth` implements it and `checks/requirement` runs a test on both targets. Behaviour about orderings and state machines (schedule building, stepping, state transitions, message buffers, observer propagation) can reach L2 through Quint models; see the follow-up rows in tasks.md.

## MoonBit strategy for Rust features without a counterpart

The INVENTORY.md section 2 strategies (F1-F10) apply; this section fixes them for the owned crates.

| Rust feature | Where it shows up | Requirements | MoonBit strategy |
| --- | --- | --- | --- |
| Derive macros (F1): `QueryData`, `SystemParam`, `States`, `SubStates`, `ScheduleLabel`, `SystemSet`, `Event`, `Message`, `AppLabel` | `query/fetch.rs`, `system/system_param.rs`, `bevy_state/macros`, `schedule/set.rs` | HEB-030, HEB-063, HEB-222, HEB-223, HEB-136 | Pre-build generator (Jenevelle `codegen` pattern) reads annotations and writes the trait impls: record query data, record system parameters with the union of field accesses, state enums with equality, hashing and `Show`, label types with interning. Hand-written impls are allowed. |
| Variadic function systems and tuple impls (F2): `all_tuples!`, `variadics_please` | `system/function_system.rs`, `schedule/config.rs`, `bevy_app/src/plugin.rs` | HEB-042, HEB-054, HEB-155 | Generated `system0`..`system16` adaptors; each system returns its declared `Access` record so the builder can check conflicts before the first run. Tuples of systems or plugins become arrays of boxed values. |
| `TypeId`, `Any`, downcast (F3) | `label.rs` `DynEq`/`DynHash`, `intern.rs`, `DynSystemParam`, `Plugin` downcast, `BevyError::downcast_ref` | HEB-135, HEB-062, HEB-132 | Generated per-type ids from a registration counter; labels intern as (type id, value hash, value) triples; downcast compares the generated id. |
| Lifetimes and aliasing (F5) | `Query`, `QueryLens`, `Mut`, `ReleaseStateQueryData`, `StaticSystemParam`, `reborrow` | HEB-055, HEB-007, HEB-019 | Access conflicts are checked when a system is built (declared `Access`), duplicates in `get_many_mut` at call time; items that only exist to shorten Rust lifetimes have no MoonBit counterpart and their behaviour is the plain item. |
| `Send`/`Sync` and threads (F7) | executors, task pools, `NonSend`, `ParallelCommands` | HEB-157, HEB-057, HEB-092 | One thread on both targets; the multi-threaded executor kind keeps its ordering contract and runs systems one at a time. True OS-thread concurrency is EXC-HEB-001. Send/Sync assertions in tests hold vacuously. |
| Erased command buffers (F10) | `world/command_queue.rs` (`test_uninit_bytes`) | HEB-090 | `Array[(World) -> Unit raise]` closures; no byte packing, so uninitialised-byte safety holds by construction. |
| `#[track_caller]` locations | `MaybeLocation`, `On::caller`, `SpawnDetails::spawned_by` | HEB-101, HEB-128, HEB-026 | MoonBit `loc~ : SourceLoc = _` autofill parameters (builtin `SourceLoc`), stored only where change-location tracking is enabled. |
| Drop and RAII | `StrongSystemHandle`, `CommandQueue` drop warning, `DelayedCommands` drop, executor drop | HEB-070, HEB-091, HEB-259, HEB-253 | Explicit release, discard and shutdown calls stand in for Rust drop: a handle release decrements a reference count and queues the despawn at zero, a queue discard checks for unapplied commands and logs the warning, and `DelayedCommands` submits its queues at an explicit end-of-use call. Drop is a design question (brief point 4), not an exception. |
| Panics and `catch_unwind` | executor panic-to-error, command queue panic safety | EXC-HEB-003, HEB-160 | Fallible systems and commands raise MoonBit errors routed to the error handler. |
| `async` futures (F9) | `bevy_tasks` executors, scopes, `now_or_never` | HEB-254..HEB-265 | MoonBit `async fn` with a single-threaded ready queue per executor; `try_tick` runs one ready task. |

## External crate boundary

Versions are taken from the owned crates' Cargo.toml files in the pinned Bevy v0.20.1 source. No external source is pinned; where a requirement depends on a crate's behaviour it relies on that crate's documented behaviour (source not pinned).

| Crate | Version (Cargo.toml) | Used by | Requirements that depend on it | Port strategy |
| --- | --- | --- | --- | --- |
| fixedbitset | 0.5 | bevy_ecs access sets, schedule graph | HEB-033..HEB-041, HEB-181 | Port in MoonBit (bit set over `Array[UInt64]`); source not pinned |
| indexmap | 2.5.0 | bevy_ecs schedule graph, node order | HEB-180, HEB-153 | Replace with an insertion-ordered MoonBit map; source not pinned |
| slotmap | 1.0.7 | bevy_ecs `SystemKey`, `SystemSetKey` | HEB-153 | Port in MoonBit (generational index table) |
| smallvec, arrayvec, nonmax, bumpalo | 1, 0.7.4, 0.5.4, 3 | bevy_ecs internal storage | none (no observable behaviour) | Replace with `Array` |
| bitflags | 2.3 | `SystemStateFlags` | HEB-042 | Replace with an integer flag set |
| thiserror, derive_more | 2, 2 | error display text | HEB-130..HEB-134, HEB-142 | Replace with `Show` impls |
| variadics_please | 2.0 | tuple impls (bevy_ecs, bevy_app, bevy_state) | HEB-042 | Replace with the pre-build generator (F2) |
| downcast-rs | 2 | `Plugin` downcast | HEB-193 | Replace with generated type ids (F3) |
| log, tracing | 0.4, 0.1 | error handler logging, `log_components`, parent validation warning | HEB-130, HEB-088, HEB-215 | Host extern: native stderr; wasm-gc console (bridge gap below) |
| serde | 1 | `bevy_time` and `bevy_ecs` serialization features | HEB-235..HEB-253 (value types) | Replace with MoonBit `ToJson`/`FromJson` derives |
| rand | 0.10 | seeded shuffle of schedule order | HEB-151 | Port a seeded PRNG in MoonBit; the order is stable per seed within Hearth, not equal to Bevy's order for the same seed |
| concurrent-queue, crossbeam-channel, crossbeam-queue, async-channel | 2.5.0 / 2.0.0, 0.5.0, 0.3, 2.3.0 | registered-system despawner, time channel, executors | HEB-252, HEB-258 | Replace with single-thread queues |
| async-executor, async-task, futures-lite, atomic-waker, heapless | 1.11, 4.4.0, 2.0.1, 1, 0.9 | `bevy_tasks` executors and futures | HEB-254..HEB-265 | Replace with MoonBit `async` and a ready queue |
| web-task | 1 | `bevy_tasks` on wasm32 | HEB-254 | Replace with the MoonBit wasm-gc async runtime |
| ctrlc | 3.4.4 | `TerminalCtrlCHandlerPlugin` (native only) | HEB-217 | Host extern on native (C signal handler through MoonBit native FFI); not built for wasm-gc, as in Bevy |
| wasm-bindgen, web-sys (Window) | 0.2, 0.3 | schedule runner loop on wasm32 (`setTimeout`) | HEB-205 | Host extern through Jenevelle (bridge gap below) |
| console_error_panic_hook | 0.1.6 | `PanicHandlerPlugin` on wasm32 | HEB-218 | Host extern through Jenevelle (bridge gap below) |
| subsecond, dioxus-devtools | 0.7.0-rc.0, 0.7.0-alpha.1 | hot patching | EXC-HEB-004 | Not ported (exception) |

## Jenevelle bridge ops

Op names follow `docs/jenevelle-wasm-gc/WIRING-GAPS.md` (ABI v3, `selune.web.v3`). Native builds use MoonBit native externs instead.

| Requirement | Ops used (existing) |
| --- | --- |
| HEB-205 | `raf_request`, `raf_cancel` when the wait is zero (one update per animation frame) |
| EXC-HEB-001 substitute (optional data jobs) | `worker_spawn_arena`, `worker_post_arena`, `worker_on_message`, `worker_on_error`, `worker_terminate`, `worker_self_post_arena`, `worker_self_on_message` |

### Bridge gaps

Ops these requirements need that the ABI v3 op table does not have. This change does not edit the wiring spec.

| Needed op (proposed name) | Web API | Requirements | Notes |
| --- | --- | --- | --- |
| `perf_now` | `performance.now()` | HEB-252, HEB-238 | No monotonic clock op exists; `raf_request` callback timestamps would cover only frames driven by animation frames |
| `timer_set_timeout`, `timer_clear_timeout` | `setTimeout`, `clearTimeout` | HEB-205 | Needed for a non-zero wait duration; Bevy uses `web_sys::Window::set_timeout_with_callback_and_timeout_and_arguments_0` (`bevy_app/src/schedule_runner.rs:123`) |
| `console_log` (levels error, warn, info, debug) | `console.error` and related | HEB-218, HEB-130, HEB-088, HEB-215 | No console op exists in the table |
| `navigator_hardware_concurrency` | `navigator.hardwareConcurrency` | HEB-265, HEB-216 | Without it the port reports 1, which the requirement allows for a host that cannot report its count |

Canvas 2D (JWG-008, owner decision pending): none of these crates needs canvas 2D ops, so this change adds no dependency on JWG-008.
