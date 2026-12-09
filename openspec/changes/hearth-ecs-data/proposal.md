# Proposal: hearth-ecs-data

## Why

Wave 1 (change selune-bevy-port, HRT-001..HRT-068) stated a phase-1 slice of the Hearth port of Bevy v0.20.1. The run now targets full behavioural parity. This change states, in EARS form, the public behaviour of the ECS data layer and its support crates so that every public item and every test of those crates maps to a requirement, a Wave 1 requirement, a NOT-API reason or an exception that waits for owner sign-off. Parity means observable behaviour on MoonBit native and wasm-gc; names may follow MoonBit idiom.

Task W2-01-ECS-DATA, run selune-bevy-port-2026-12-09. Requirement prefix HEA.

## Scope

Owned Bevy v0.20.1 sources (`inputs/bevy-v0.20.1`):

- bevy_ecs: `src/world` (except `command_queue.rs` and `deferred_world.rs`), `src/entity`, `src/component`, `src/storage`, `src/bundle`, `src/archetype.rs`, `src/relationship`, `src/hierarchy.rs`, `src/spawn.rs`, `src/lifecycle.rs`, `src/entity_disabling.rs`, `src/name.rs`, `src/resource.rs`, `src/reflect`, `src/traversal.rs`, `src/template.rs`, `src/lib.rs`, `macros/` and `macro_logic/` (every bevy_ecs file not claimed by W2-02). bevy_ecs has no `src/world_serialization` in v0.20.1.
- bevy_ptr, bevy_utils, bevy_platform, bevy_derive, bevy_macro_utils (whole crates).

## Capabilities

| Capability | Requirements | Bevy sources | Delivery |
| --- | --- | --- | --- |
| ecs-entity | HEA-001..HEA-018, HEA-239 (19) | bevy_ecs | specs/ecs-entity/spec.md |
| ecs-entity-collections | HEA-019..HEA-023 (5) | bevy_ecs | specs/ecs-entity-collections/spec.md |
| ecs-component | HEA-024..HEA-034 (11) | bevy_ecs | specs/ecs-component/spec.md |
| ecs-lifecycle | HEA-035..HEA-042 (8) | bevy_ecs | specs/ecs-lifecycle/spec.md |
| ecs-required-components | HEA-043..HEA-049 (7) | bevy_ecs | specs/ecs-required-components/spec.md |
| ecs-storage | HEA-050..HEA-060 (11) | bevy_ecs | specs/ecs-storage/spec.md |
| ecs-bundle | HEA-061..HEA-065 (5) | bevy_ecs | specs/ecs-bundle/spec.md |
| ecs-world-access | HEA-066..HEA-107, HEA-225, HEA-228..HEA-231 (47) | bevy_ecs | specs/ecs-world-access/spec.md |
| ecs-resources | HEA-108..HEA-116, HEA-238 (10) | bevy_ecs | specs/ecs-resources/spec.md |
| ecs-relationships | HEA-117..HEA-137 (21) | bevy_ecs | specs/ecs-relationships/spec.md |
| ecs-entity-cloning | HEA-138..HEA-153 (16) | bevy_ecs | specs/ecs-entity-cloning/spec.md |
| ecs-disabling | HEA-154..HEA-155 (2) | bevy_ecs | specs/ecs-disabling/spec.md |
| ecs-templates | HEA-156..HEA-157 (2) | bevy_ecs | specs/ecs-templates/spec.md |
| ecs-reflect-integration | HEA-158..HEA-169 (12) | bevy_ecs | specs/ecs-reflect-integration/spec.md |
| codegen | HEA-170..HEA-185, HEA-240 (17) | bevy_ecs, bevy_derive | specs/codegen/spec.md |
| erased-pointers | HEA-186..HEA-191 (6) | bevy_ptr | specs/erased-pointers/spec.md |
| platform | HEA-192..HEA-214, HEA-227, HEA-232..HEA-234, HEA-236, HEA-237 (29) | bevy_platform | specs/platform/spec.md |
| utils | HEA-215..HEA-224, HEA-226, HEA-235 (12) | bevy_utils | specs/utils/spec.md |

Total: 240 requirements, all `ADDED`. The second correction pass added HEA-228..HEA-237 for council rulings Q1 and Q2, HEA-238 (split from HEA-108) and HEA-239..HEA-240 (Bevy bugs fixed under ruling Q5-rule).

## Coverage

File `coverage.tsv` has one row per row of the owned coverage TSVs (`run/coverage/<crate>.tsv`, bevy_ecs filtered to the owned paths): 2282 rows. Mapped to HEA requirements: 2088 (the row `len` of `entity/mod.rs:1082` moved from HEA-012 to HEA-239); to Wave 1 HRT requirements: 75; NOT-API: 119; exceptions: 0 (the 7 exception rows moved to HEA-088, HEA-110 and HEA-228..HEA-231 in the second correction pass). Checked by `bash checks/coverage_check.sh`.

NOT-API is used only for: items in private modules that are not re-exported (`storage/blob_array.rs`, `storage/thin_array_ptr.rs`, `bundle/spawner.rs`, `bundle/remove.rs`), derive-macro helpers (`macro_logic`, the helper files of `macros/src` and `bevy_derive/src`, all of `bevy_macro_utils`), autoderef specialization helpers used by derives, sealing or marker traits, and items declared inside test modules. Each row gives its reason.

Rust-only tests: tests that check a Rust memory layout or that only check that a declaration compiles (for example `entity_niche_optimization`, `relationship_with_multiple_non_target_fields_compiles`) are mapped to the behavioural requirement that their declaration exercises; the MoonBit test for that requirement replaces them.

## Parity exceptions

The owner delegated these decisions to the council (run/council/DECISIONS.md); the Sign-off column cites the ruling.

| Id | Bevy file:line | Behaviour lost | Reason (measured or cited) | Proposed substitute | Sign-off |
| --- | --- | --- | --- | --- | --- |
| EXC-HEA-001 | `crates/bevy_ecs/src/lib.rs:143` (feature `hotpatching` = `dep:subsecond`, `crates/bevy_ecs/Cargo.toml:76`) | Hot patching of running system code and the HotPatched message that announces a patch | subsecond 0.7.0-rc.0 patches native Rust machine code through a jump table built by its own CLI; a wasm-gc module cannot replace the code of an instantiated module (WebAssembly JS API: a WebAssembly.Instance has fixed exports, source not pinned), and no MoonBit toolchain step patches a running native binary (none found in this repository) | A reload driver rebuilds the module, snapshots world state through the scene serialization of W2-04/W2-05, restarts and writes a HotPatched-equivalent message once | Accepted by council ruling Q1/EXC-HEA-001 (owner-delegated, run/council/DECISIONS.md); substitute stated as HEA-228 |
| EXC-HEA-002 | `crates/bevy_ecs/src/world/mod.rs:4211`, `crates/bevy_ecs/src/lib.rs:1596` (catch_unwind in tests), `crates/bevy_platform/src/sync/mutex.rs:6` (std builds re-export `std::sync`) | Only recovery after a fatal MoonBit panic or trap: state restored after a panic inside a resource, world or reborrow scope, cleanup after a panicking drop, and the real lock poisoning of std builds (a lock held by a panicking thread reports poisoned). Raised MoonBit errors are not excepted: scope restoration, cleanup and error propagation are required (HEA-088, HEA-110, HEA-229, HEA-230, HEA-231). The no_std fallback lock interface stays as HEA-227 | Measured in this cell on moon 0.1.20261126: a panic() inside try ... catch is not caught; wasm-gc ends with RuntimeError unreachable (exit 1) and native aborts with PanicError (exit 134), and the code after the catch never runs (probe source sha256 in the receipt). Poisoning needs a panic that unwinds while a guard is held, so it cannot be observed | Scopes restore state and propagate a raised MoonBit error (HEA-088, HEA-110, HEA-229, HEA-230); an overwrite whose drop closure raises cleans up once (HEA-231); locks follow the no_std fallback (HEA-227); tests that expect a panic become MoonBit panic tests | Accepted, limited to fatal panic or trap, by council ruling Q1/EXC-HEA-002 (owner-delegated) |
| EXC-HEA-003 | `crates/bevy_platform/src/sync/barrier.rs:13`, `crates/bevy_utils/src/buffered_channel.rs:72`, `crates/bevy_platform/src/future.rs:14`, `crates/bevy_platform/src/thread.rs:20` | On wasm-gc only: a blocking wait of the browser main thread on another thread (barrier participants, blocking send and receive, block_on of a future that a worker completes). Not excepted: immediate completions (HEA-232), cooperative waits that yield to the browser (HEA-233), and every native behaviour: native barrier, channel and block_on across OS threads are required (HEA-234, HEA-235, HEA-236) pending the C-FFI thread probe (HEA-237, council ruling Q2) | MoonBit code runs on one thread: `~/.moon/lib/core/async/README.md:43` (moon 0.1.20261126) says core/async has "a single-threaded, cooperative multitasking model" and `integration.mbt:49` says "all MoonBit code are still run in the main thread". Browsers forbid Atomics.wait on the main thread (MDN Atomics.wait, source not pinned) and the ABI v3 worker ops pass arena bytes only (`worker_post_arena`, docs/jenevelle-wasm-gc/WIRING-GAPS.md) | On wasm-gc, waits suspend the async task and yield to the browser (HEA-233); cross-worker work uses message passing through the worker ops; a wait that no task on the main thread can complete reports a typed error. A failed native probe (HEA-237) returns the native half to the owner as a new exception | wasm-gc main-thread half accepted by council ruling Q1/EXC-HEA-003 (modify, owner-delegated); native half not excepted |

Wave 1 choices do not carry over: reflection integration (HEA-158..HEA-169), multi-thread primitives on native (HEA-201..HEA-205, HEA-234..HEA-236), and the derive macros (HEA-170..HEA-185) are stated as requirements here.

## Non-goals

- No implementation code. `libs/hearth` gets only the ledger `obligations_ecs_data.mars`.
- No edit to Wave 1 files (selune-bevy-port, jenevelle-wasm-gc-wiring, `libs/hearth/obligations.mars`, `docs/`).
- Queries, systems, schedules, change detection, observers, events, messages, commands and errors are W2-02 scope; this change cites HRT ids where an owned test exercises that behaviour.

## Milestones

1. Lint: factory EARS linter on every spec.md with 0 defects; `drwatt --root openspec/changes/hearth-ecs-data validate` reports 240; `./bin/selune mars check libs/hearth/obligations_ecs_data.mars` reports 240 rows; `bash checks/coverage_check.sh` reports 0 unmapped.
2. Council rulings on EXC-HEA-001..003 applied (owner-delegated); the native thread probe HEA-237 runs before HEA-234..HEA-236 are implemented.
3. Implementation in `libs/hearth` with one native and one wasm-gc test per requirement, wired through `checks/requirement`.
