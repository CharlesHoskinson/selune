# Proposal: selune-bevy-port

## Why

Selune has a browser runtime (Jenevelle) but no game engine layer: no entity-component-system, no schedule with ordering and run conditions, no state machine and no fixed-timestep loop. Bevy v0.20.1 (Rust, dual MIT or Apache-2.0) has a small, well-tested core for all of these. This change specifies a MoonBit port of Bevy, named Hearth, that runs natively and on wasm-gc. It covers the whole engine in phases and states the phase-1 requirements in EARS form, each traced to a Bevy source file and line under `inputs/bevy-v0.20.1`.

The port is not narrowed to 2D. Every phase is listed below. Phase 6 may be declared out of scope, with reasons, in its own change.

## Phase plan

| Phase | Scope | Bevy crates | Host | Change |
| --- | --- | --- | --- | --- |
| 1 | Host-free core: ECS world, entities, components, resources, queries with filters, commands, messages, observers, change detection, system params; app and plugins; schedules with ordering, sets and run conditions; states with enter and exit; time, virtual clock, fixed timestep and timers; single-threaded tasks | bevy_ecs, bevy_app, bevy_state, bevy_time, bevy_tasks | none; native tests | this change, HRT-001..HRT-068 |
| 2 | Math, transform and hierarchy propagation, input (keyboard, mouse, touch, gamepad state) | bevy_math, bevy_transform, bevy_input, bevy_ecs hierarchy | none; native tests | follow-up change |
| 3 | Assets and images: handles, load states, asset events, image decode for PNG | bevy_asset, bevy_image | native file IO; wasm-gc fetch through Jenevelle | follow-up change |
| 4 | 2D rendering on Jenevelle wasm-gc: sprites, texture atlas, tilemap chunk, low-resolution render target with integer scaling, text | bevy_sprite, bevy_sprite_render, bevy_text, bevy_camera (2D parts) | Jenevelle wasm-gc WebGL2 (needs the wiring track, change jenevelle-wasm-gc-wiring) | follow-up change |
| 5 | Audio, UI, scenes | bevy_audio, bevy_ui, bevy_ui_render, bevy_scene | Jenevelle Web Audio and DOM | follow-up change |
| 6 | 3D and the rest: PBR, lights, meshes, glTF, animation, gizmos, picking, post-processing, render graph, diagnostics, reflection, remote protocol, windowing through winit | bevy_pbr, bevy_light, bevy_mesh, bevy_gltf, bevy_animation, bevy_render, bevy_reflect, bevy_winit and others | Jenevelle v6 runtime | its own change decides scope. Candidate out-of-scope reasons, not yet checked: Rust derive macros (bevy_reflect, bevy_derive) have no MoonBit counterpart; the wgpu render graph has no MoonBit host; the Jenevelle v6 runtime is driven from JavaScript and no MoonBit package binds it (inputs/seat-a-jenevelle.md section 5); winit is replaced by the Jenevelle host |

Phase 1 depends on no host and not on the wasm-gc wiring track. Phases 4 and 5 depend on it.

## Phase 1 scope

| Capability | Requirements | Bevy source | Delivery |
| --- | --- | --- | --- |
| ecs-world | HRT-001..HRT-006 (6) | bevy_ecs (world, entity, component) | specs/ecs-world/spec.md |
| ecs-query | HRT-007..HRT-014 (8) | bevy_ecs (query, system params) | specs/ecs-query/spec.md |
| ecs-commands | HRT-015..HRT-016 (2) | bevy_ecs (commands, apply-deferred) | specs/ecs-commands/spec.md |
| ecs-messages | HRT-017..HRT-019 (3) | bevy_ecs (message) | specs/ecs-messages/spec.md |
| ecs-observers | HRT-020..HRT-024 (5) | bevy_ecs (observer, lifecycle, event) | specs/ecs-observers/spec.md |
| ecs-change-detection | HRT-025..HRT-028 (4) | bevy_ecs (change_detection) | specs/ecs-change-detection/spec.md |
| schedule | HRT-029..HRT-040 (12) | bevy_ecs (schedule), bevy_app (main_schedule) | specs/schedule/spec.md |
| app-plugins | HRT-041..HRT-045 (5) | bevy_app (app, plugin) | specs/app-plugins/spec.md |
| states | HRT-046..HRT-055 (10) | bevy_state | specs/states/spec.md |
| time | HRT-056..HRT-066 (11) | bevy_time | specs/time/spec.md |
| tasks | HRT-067..HRT-068 (2) | bevy_tasks (single_threaded_task_pool) | specs/tasks/spec.md |

Total: 68 requirements, all `ADDED`.

Phase-1 areas deferred inside the phase (listed in tasks.md as follow-up rows): sub-states, state-scoped entities, relationships beyond the parent link used by event propagation, entity disabling, delayed commands, system stepping, and the multi-threaded executor (the single-threaded executor is the phase-1 executor on both targets).

## Non-goals

- No implementation code in this change. Package `libs/hearth` gets only its MARS ledger now.
- No API compatibility with Rust Bevy. Names follow Bevy where they read well in MoonBit; behaviour follows the requirements.
- No change to Jenevelle.

## Milestones

1. This change lints with a requirement count equal to the manifest length, and `libs/hearth/obligations.mars` passes `mars check`.
2. Wave 2: `libs/hearth` native implementation with one test per requirement, and `checks/requirement` calls it.
3. The Quint model in `quint/` is bound to MARS rows (IR pinned, Lean proofs), see design.md.
4. Phases 2 to 6 each get their own change.
