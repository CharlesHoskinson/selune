# Proposal: hearth-tooling

## Why

Hearth is the MoonBit port of Bevy v0.20.1. Wave 1 (`openspec/changes/selune-bevy-port`, HRT-001..HRT-068) covers the ECS, schedules, app, states, time and task pool. This change specifies, for full parity, the tooling layer on top of it: skeletal and property animation, immediate-mode and retained gizmos with their line renderer, the developer tools, the camera controllers, and the plugin groups and platform glue that assemble an app. Each requirement is an EARS statement traced to a Bevy file and line, so the implementation wave can build and check each behaviour on its own.

## Scope

Crates owned by this change, with their coverage rows (`run/coverage/<crate>.tsv`, Bevy v0.20.1):

| Crate | Coverage rows | Covered by |
| --- | --- | --- |
| `bevy_animation` | 166 | animation-clips, animation-playback, animation-graph, animation-evaluation |
| `bevy_gizmos` | 213 | gizmos-core, gizmos-shapes, gizmos-overlays |
| `bevy_gizmos_render` | 6 | gizmos-render |
| `bevy_dev_tools` | 120 | dev-overlays, dev-diagnostics |
| `bevy_camera_controller` | 94 | camera-controllers |
| `bevy_android` | 1 | platform-integration |
| `bevy_dylib` | 0 | platform-integration (no rows, see below) |
| `bevy_internal` | 2 | platform-integration |

Total: 185 requirements, HXT-001..HXT-185 (HXT-171..HXT-184 were split out of or added to earlier requirements by the W3-HXT-CORRECT pass, see corrections.tsv; HXT-185 was split out of HXT-172 by the W4-HXT-PASS2 pass, see corrections2.tsv).

`bevy_dylib` has no public items and no coverage rows: it only forces Bevy to link as a Rust dynamic library (`crates/bevy_dylib/src/lib.rs`). MoonBit has no Rust dylib form, so there is no behaviour to port; the crate is listed for completeness and needs no requirement and no exception.

## Capabilities

| Capability | Title | Crates | Requirements | Count | Coverage rows |
| --- | --- | --- | --- | --- | --- |
| animation-clips | Animation clips, targets and events | `bevy_animation` | HXT-001..HXT-006, HXT-171 | 7 | 27 |
| animation-playback | Animation playback, players and transitions | `bevy_animation` | HXT-007..HXT-021, HXT-172, HXT-185 | 17 | 50 |
| animation-graph | Animation graphs | `bevy_animation` | HXT-022..HXT-033 | 12 | 43 |
| animation-evaluation | Animation curves, blending and evaluation | `bevy_animation` | HXT-034..HXT-055, HXT-173 | 23 | 45 |
| gizmos-core | Gizmo configuration, buffers and contexts | `bevy_gizmos` | HXT-056..HXT-070 | 15 | 48 |
| gizmos-shapes | Gizmo drawing primitives | `bevy_gizmos` | HXT-071..HXT-087, HXT-178..HXT-179 | 19 | 118 |
| gizmos-overlays | Bounds, frustum and transform gizmos | `bevy_gizmos` | HXT-088..HXT-098 | 11 | 47 |
| dev-overlays | Developer overlays | `bevy_dev_tools` | HXT-099..HXT-116, HXT-180..HXT-181, HXT-184 | 21 | 48 |
| dev-diagnostics | Developer capture, testing and inspection tools | `bevy_dev_tools` | HXT-117..HXT-132 | 16 | 64 |
| camera-controllers | Camera controllers | `bevy_camera_controller` | HXT-133..HXT-160, HXT-182..HXT-183 | 30 | 94 |
| gizmos-render | Gizmo line rendering | `bevy_gizmos_render` | HXT-161..HXT-167, HXT-174..HXT-177 | 11 | 6 |
| platform-integration | Plugin groups and platform glue | `bevy_internal`, `bevy_android`, `bevy_dylib` | HXT-168..HXT-170 | 3 | 3 |

Total: 185 requirements, HXT-001..HXT-185.

## Targets

- Native: the MoonBit native backend with a native GPU host (bridge gap BG-06) for the render-facing requirements; every host-free requirement runs in the native test runner.
- wasm-gc: the browser through the `selune.web.v3` ABI (`docs/jenevelle-wasm-gc/WIRING-GAPS.md`), WebGL 2 only. Requirements that need ops ABI v3 lacks name their bridge gap; they stay blocked on wasm-gc until the gap closes, and are not exceptions.
- Android: only HXT-170 is Android-specific; it needs an Android NDK host (BG-10).

## Parity exceptions

Every row below waits for owner sign-off. This change proposes no exception: every behaviour in the eight crates can be ported, either host-free or through an existing or a missing bridge op (design.md, "Bridge gaps"). Target-specific behaviour that Bevy itself has is specified as a requirement (the WebGL frame time graph warning, the Windows screen recording warning, the embedded CI config on wasm, the target-width hash of animation target ids).

| ID | Bevy file:line | Behaviour lost | Reason (measured host limit, source) | Proposed substitute | Owner sign-off |
| --- | --- | --- | --- | --- | --- |
| (none) | n/a | n/a | n/a | n/a | n/a |

Bevy bugs are not exceptions. Under council rulings Q5-rule, Q5c and Q5d (`run/council/DECISIONS.md`), each requirement that departs from a Bevy v0.20.1 bug says so in a "Deviation from Bevy v0.20.1" paragraph (HXT-015, HXT-033, HXT-048, HXT-051, HXT-082, HXT-085, HXT-149, HXT-165, HXT-171, HXT-185), and each that keeps a Bevy quirk says so in a "Known Bevy quirk" paragraph (HXT-015, HXT-174).

## Non-goals

- Code. This change is specification only; `checks/requirement` reports `unsupported` (exit 69) for every requirement until the implementation wave replaces it.
- Wave 1 behaviour (ECS, schedules, states, time, task pool): referenced, not restated.
- Renderer internals owned by other changes (`hearth-render-core`, `hearth-3d`, `hearth-2d-ui-text`): this change states only the tooling behaviour that uses them.
- Rust dynamic linking (`bevy_dylib`).

## Milestones

1. Specification: this change, its four checks and two positive controls (receipt `run/receipts/W2-09-TOOLING.json`).
2. Host-free core: animation clips, playback, graphs and evaluation; gizmo config, buffers and shapes; camera controller math; dev tool logic (labels, CI events, schedule data).
3. Render-facing: gizmo line renderer, transform gizmo meshes, FPS and diagnostics overlays, infinite grid, render debug overlay, after the bridge gaps BG-01, BG-09 and BG-11 close.
4. Platform: DefaultPlugins and MinimalPlugins assembly once the other Wave 2 changes land; Android glue on an NDK host.
