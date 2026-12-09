# Design: selune-bevy-port

## Package name: Hearth (`libs/hearth`)

The port is named **Hearth**, package `libs/hearth`, MARS module `HearthCore`, requirement ids `HRT-nnn`.

Reason. Bevy v0.20.1 is dual-licensed MIT or Apache-2.0 (`README.md:103-113`, `LICENSE-MIT`, `LICENSE-APACHE`). Neither licence grants rights to the name: Apache-2.0 section 6 says the licence "does not grant permission to use the trade names, trademarks, service marks, or product names of the Licensor, except as required for reasonable and customary use in describing the origin of the Work" (`LICENSE-APACHE:138-141`). The README also carries the Bevy logo (`README.md:1`). The source tree has no separate trademark policy, and none was checked outside it. A package called "bevy" could read as an official Bevy project, so the port takes a neutral name and uses "Bevy" only to describe its origin, as Apache-2.0 section 6 allows. The change folder name `selune-bevy-port` and the attribution text below are such descriptive uses.

## Upstream attribution

This follows the pattern of `libs/jenevelle/README.md` ("Architecture & Upstream Attribution", line 51), which names the upstream project, its commit and its licence, and calls Jenevelle an attributed port and MoonBit reimplementation. When `libs/hearth` gets code (wave 2), its README carries:

> Hearth (`libs/hearth`) is an attributed architectural port and MoonBit reimplementation of the core of **Bevy** (`bevyengine/bevy`, release v0.20.1, source tarball sha256 `bcf6ddd02d5d45f162a3c43dbc6deca0fbd02a284115ff475272bc0283537867`), used under the MIT License option of Bevy's MIT or Apache-2.0 dual licence. Copyright notices are those in Bevy's `LICENSE-MIT`. Hearth is not affiliated with or endorsed by the Bevy project.

The same entry goes into `THIRD_PARTY_NOTICES.md` (the file that lists three.js today, line 16). Bevy assets under `assets/` carry other licences (`README.md:121-123`, `CREDITS.md`) and are not copied.

## Architecture of phase 1

- **World.** Entities are (index, generation) pairs from a free-list allocator; despawn bumps the generation (HRT-002). Bevy generations are a wrapping `u32` and can alias after many reuses of one index (`crates/bevy_ecs/src/entity/mod.rs:226-234`), so HRT-002 speaks of the despawned identifier only; Hearth keeps the same wrapping generation and documents the alias bound. Components are type-erased behind a per-world `ComponentId` registry; storage is one column per component in archetype tables. Resources are a map from `ComponentId` to a boxed value.
- **Systems.** A system is a MoonBit closure plus a declared access set (reads, writes, resources). MoonBit has no Rust-style trait specialisation or derive macros, so system parameters are built with explicit builder functions, not inferred from a function signature. Access conflicts are detected when the system is built (HRT-012).
- **Schedules.** A schedule is a graph of systems and sets with hierarchy (`in_set`) and dependency (`before`, `after`, `chain`) edges. Building topologically sorts both graphs and rejects cycles, cross-dependencies and intersecting ordered sets (HRT-032..HRT-035). Execution is the single-threaded executor on every target, with set conditions evaluated once per run (HRT-037, HRT-038).
- **App.** `App` holds the main world, a plugin registry and a runner. `Main` runs the startup labels once and then the frame labels in Bevy order, with `StateTransition` after `PreUpdate` and before `PreStartup` (HRT-039, HRT-040, HRT-053).
- **Time.** `Duration` is an integer nanosecond count, so the fixed-step accumulator is exact (HRT-057). Floating point appears only in speed scaling.
- **Tasks.** Only the single-threaded pool (Bevy `single_threaded_task_pool.rs`); wasm-gc has no threads.
- **Targets.** Phase 1 code uses no `extern`; it compiles for `native` and `wasm-gc` with the same `.mbti`.

## Evidence ceiling

| Tier | What can reach it in this change |
| --- | --- |
| L0 | Every requirement once `libs/hearth` tests exist; today nothing, because no code exists |
| L1 | HRT-029..HRT-031 and HRT-046..HRT-048 through the Quint model in `quint/` (bounded simulation) |
| L2 | Pure integer kernels (fixed-step accumulator HRT-057, timer arithmetic HRT-063..HRT-066, generation compare HRT-002) through `moon prove` in wave 2 |
| L3 | Not planned in phase 1 |

All MARS rows are `status open`, `scope implementation`, `role gap`.

## Checks

Each manifest record runs `bash checks/requirement <capability> <id>`. Today that script prints `verdict=unsupported` and exits 69, so `drwatt verify` cannot report a pass before the implementation exists. Wave 2 replaces its body with a call to the `libs/hearth` native test for that id.

## Quint model

`quint/hearth_phase1.qnt` models system and set ordering and the state-transition phases (HRT-029, HRT-030, HRT-031, HRT-046, HRT-047, HRT-048). Invariants: `inv_system_order`, `inv_set_order`, `inv_transition_order`, `inv_same_state_guard`, aggregate `inv_all`; reachability witness `wit_reentered`. Mutants in `quint/mutants/`: `enter_first` (breaks `inv_transition_order`), `no_guard_enter` (breaks `inv_same_state_guard`), `unordered` (breaks `inv_set_order`).

The model is not yet bound to MARS: no IR is compiled and pinned, and no Lean proof exists, so the ledger has no `quint` block. Binding it is a follow-up row in tasks.md. Note for that work: the state invariants are over the transition log, while HRT-046..HRT-048 are event sentences about one transition, so the Lean rows may need to be operation rows rather than `holds%` rows (see `skills/spec/references/quint-lean.md`).

## MARS ledger

`libs/hearth/obligations.mars`, `source drwatt` bound to this change's `requirements.json`, one `requirement` row per manifest record with `covers "<uid>" digest "<digest>"`. Verbs: `REFUSE` for HRT-012, HRT-032, HRT-033, HRT-034, HRT-035, HRT-041, HRT-043 (rejections); `PROVE` for the rest. The Bevy file and line of each row is in its `note`; its `trace` is the spec anchor.
