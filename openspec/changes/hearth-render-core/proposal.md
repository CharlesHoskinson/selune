# Proposal: hearth-render-core

## Why

Wave 1 (change selune-bevy-port, HRT-001..HRT-068) specified the host-free core of Hearth, the MoonBit port of Bevy v0.20.1, and deferred rendering, windowing and meshes to later phases with "phase 6 may be out of scope". The owner asked for full parity. This change states the observable behaviour of the nine render-core crates as EARS requirements so that Hearth can match Bevy on both targets, MoonBit native and wasm-gc. Behaviour must match; Rust names and APIs need not. Every public item and every `#[test]` of the nine crates in the coverage index maps to exactly one requirement, a NOT-API row or an exception (coverage.tsv).

## Scope

| Capability | Requirements | Bevy crates | Delivery |
| --- | --- | --- | --- |
| render-app | HRN-001..HRN-019 (19) | bevy_render (lib, renderer, settings, pipelined rendering, globals, error handler) | specs/render-app/spec.md |
| extract | HRN-020..HRN-033 (14) | bevy_extract | specs/extract/spec.md |
| render-resources | HRN-034..HRN-066 (33) | bevy_render (render_resource, storage, uniform, slab allocator), bevy_render macros | specs/render-resources/spec.md |
| render-assets | HRN-067..HRN-090 (24) | bevy_render (render_asset, mesh, texture, material bind groups, gpu readback, diagnostics) | specs/render-assets/spec.md |
| render-phases | HRN-091..HRN-110 (20) | bevy_render (render_phase, batching, occlusion culling) | specs/render-phases/spec.md |
| render-views | HRN-111..HRN-130 (20) | bevy_render (view, camera, window, screenshot) | specs/render-views/spec.md |
| camera | HRN-131..HRN-156 (26) | bevy_camera | specs/camera/spec.md |
| window | HRN-157..HRN-173 (17) | bevy_window | specs/window/spec.md |
| winit-host | HRN-174..HRN-184 (11) | bevy_winit | specs/winit-host/spec.md |
| core-pipeline | HRN-185..HRN-204, HRN-247 (21) | bevy_core_pipeline | specs/core-pipeline/spec.md |
| mesh | HRN-205..HRN-237 (33) | bevy_mesh | specs/mesh/spec.md |
| material | HRN-238..HRN-246 (9) | bevy_material, bevy_encase_derive | specs/material/spec.md |

Total: 246 requirements, all `ADDED`, sentences in DrWatt 0.3.0 form with `uid` and `statement_digest`.

Coverage denominator: 2147 rows from run/coverage/<crate>.tsv (bevy_render 1065, bevy_extract 44, bevy_camera 206, bevy_window 113, bevy_core_pipeline 166, bevy_mesh 398, bevy_material 89, bevy_encase_derive 0, bevy_winit 66). Mapping: HRN 2129, NOT-API 18. bevy_encase_derive has 0 rows in the index (its only item is the `implement!` macro expansion); its behaviour is still owned and stated as HRN-246.

Wave 1 choices that this change does not carry over: winit "not ported" (now capability winit-host, a Hearth host window backend over Jenevelle ops on wasm-gc and a native window host), Skybox "stubbed" (now HRN-200), "2D pass only" for bevy_core_pipeline (3D, prepass, deferred, OIT, tonemapping, upscaling and mip generation are specified), no pipelined rendering (specified for native, exception on wasm-gc).

## Parity exceptions

Every row waits for owner sign-off. None is signed off.

| ID | Bevy source | Behaviour lost | Reason (host limit, source) | Proposed substitute | Sign-off |
| --- | --- | --- | --- | --- | --- |
| EXC-HRN-001 | `crates/bevy_render/src/lib.rs:68` (`#[cfg(not(target_arch = "wasm32"))] pub mod pipelined_rendering`) | Pipelined rendering (render sub-app of frame N on a second thread while the main app runs frame N+1, HRN-011, HRN-012) on the wasm-gc target | MoonBit wasm-gc runs on one thread (docs/bevy-port/INVENTORY.md F7); Bevy itself compiles pipelined rendering out on wasm32 (lib.rs:68) | Render sub-app runs after the main update in the same frame (HRN-001); same frame output, one frame less latency hiding | pending owner |
| EXC-HRN-002 | `crates/bevy_render/src/batching/gpu_preprocessing.rs:110`; `crates/bevy_core_pipeline/src/mip_generation/mod.rs:414`; `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:64`; `crates/bevy_render/src/render_resource/sparse_buffer_vec.rs:194` | Compute-shader work on the wasm-gc target: GPU preprocessing and culling (HRN-108), GPU occlusion culling and the depth pyramid (HRN-110, HRN-204), compute mip downsampling (HRN-203), sparse buffer GPU scatter (HRN-039) | WebGL2 has no compute shader stage (WebGL 2.0 is OpenGL ES 3.0, which predates compute shaders; Bevy states "No GPU preprocessing is supported on WebGL because of the lack of compute shader support", gpu_preprocessing.rs:110; source of the ES 3.0 stage list not pinned) | Bevy's own WebGL2 paths: CPU batching (HRN-106), CPU frustum culling only (HRN-152), full buffer uploads instead of sparse scatter, mip generation through a new `gl_generate_mipmap` op (bridge gap) | pending owner |
| EXC-HRN-003 | `crates/bevy_render/src/lib.rs:625`; `crates/bevy_core_pipeline/src/oit/resolve/mod.rs:69`; `crates/bevy_render/src/render_resource/bindless.rs:94` | Storage-buffer features on the wasm-gc target: order-independent transparency (HRN-202), bindless material slabs (HRN-054, HRN-088), storage-buffer array buffers | WebGL2 exposes no shader storage buffers; wgpu reports max_storage_buffers_per_shader_stage = 0 for its WebGL2 downlevel limits (Bevy relies on this at lib.rs:625; wgpu source not pinned) | Bevy's own fallbacks: OIT plugin not loaded with a warning (HRN-201), uniform batched array buffers (HRN-043, HRN-044), non-bindless material bind groups (HRN-087) | pending owner |
| EXC-HRN-004 | `crates/bevy_render/src/render_phase/draw_state.rs:288`; `crates/bevy_material/src/bind_group_layout_entries.rs:579`; `crates/bevy_render/src/renderer/raw_vulkan_init.rs:12`; `crates/bevy_render/src/render_phase/draw_state.rs:518` | Mesh/task shader draws (HRN-097), ray-tracing acceleration structure bindings, raw Vulkan instance/device hooks (HRN-018) and multi-draw-indirect-count on the wasm-gc target | WebGL2 has no mesh or task stage, no ray tracing, no indirect draws and no Vulkan objects (WebGL 2.0 = OpenGL ES 3.0 feature set; source not pinned) | Each of these requirements is gated by a Where clause on device features, as in Bevy; on wasm-gc the device reports the features absent and the calls are never issued | pending owner |
| EXC-HRN-005 | `crates/bevy_window/src/window.rs:531`; `crates/bevy_window/src/window.rs:546`; `crates/bevy_window/src/window.rs:802`; `crates/bevy_window/src/window.rs:1392`; `crates/bevy_winit/src/winit_windows.rs:362` | OS-window operations in a browser: minimise, maximise, drag move and drag resize, window position, window level, video mode selection and more than one OS window (HRN-157, HRN-163, HRN-177, HRN-178) | A page canvas has no OS window: the browser exposes no API to move, minimise, maximise or reorder the browser window or change display modes beyond the Fullscreen API (source not pinned; winit 0.30 documents these as unsupported on Web) | Mirror winit on Web: accept the request, log once and leave the canvas unchanged; map WindowMode fullscreen to the Fullscreen API (bridge gap `fullscreen-request`) | pending owner |

These exceptions apply to the wasm-gc target only. On the native target the same behaviour is required and depends on a native GPU, window and thread host that no Selune package defines yet (design.md, finding F-1). No coverage row maps to an exception id: each affected item maps to the requirement that states the behaviour, and the exception records the target on which it cannot run.

## Non-goals

- No implementation code. Package `libs/hearth` gets only its MARS ledger `obligations_render_core.mars` now.
- No Rust API compatibility; names follow MoonBit idiom.
- No change to Jenevelle or to the wiring change jenevelle-wasm-gc-wiring. Missing host ops are listed as bridge gaps in design.md.
- No change to Wave 1 files.

## Milestones

1. This change: requirements, coverage map, MARS rows at status open (L0).
2. Owner rulings: the five parity exceptions, the native host (F-1) and JWG-008 (canvas 2D, needed by HRN-130, HRN-171, HRN-183).
3. Implementation waves per capability, each replacing `checks/requirement` with a native and wasm-gc runner.
