# Proposal: hearth-render-core

## Why

Wave 1 (change selune-bevy-port, HRT-001..HRT-068) specified the host-free core of Hearth, the MoonBit port of Bevy v0.20.1, and deferred rendering, windowing and meshes to later phases with "phase 6 may be out of scope". The owner asked for full parity. This change states the observable behaviour of the nine render-core crates as EARS requirements so that Hearth can match Bevy on both targets, MoonBit native and wasm-gc. Behaviour must match; Rust names and APIs need not. Every public item and every `#[test]` of the nine crates in the coverage index maps to exactly one requirement, a NOT-API row or an exception (coverage.tsv).

## Scope

| Capability | Requirements | Bevy crates | Delivery |
| --- | --- | --- | --- |
| render-app | HRN-001..HRN-019, HRN-248..HRN-251 (23) | bevy_render (lib, renderer, settings, pipelined rendering, globals, error handler) | specs/render-app/spec.md |
| extract | HRN-020..HRN-033 (14) | bevy_extract | specs/extract/spec.md |
| render-resources | HRN-034..HRN-066, HRN-252..HRN-255 (37) | bevy_render (render_resource, storage, uniform, slab allocator), bevy_render macros | specs/render-resources/spec.md |
| render-assets | HRN-067..HRN-090, HRN-257..HRN-258 (26) | bevy_render (render_asset, mesh, texture, material bind groups, gpu readback, diagnostics) | specs/render-assets/spec.md |
| render-phases | HRN-091..HRN-110, HRN-259 (21) | bevy_render (render_phase, batching, occlusion culling) | specs/render-phases/spec.md |
| render-views | HRN-111..HRN-130, HRN-260..HRN-261 (22) | bevy_render (view, camera, window, screenshot) | specs/render-views/spec.md |
| camera | HRN-131..HRN-156, HRN-262..HRN-265 (30) | bevy_camera | specs/camera/spec.md |
| window | HRN-157..HRN-173, HRN-271 (18) | bevy_window | specs/window/spec.md |
| winit-host | HRN-174..HRN-184, HRN-266..HRN-270 (16) | bevy_winit | specs/winit-host/spec.md |
| core-pipeline | HRN-185..HRN-204, HRN-247, HRN-272..HRN-277 (27) | bevy_core_pipeline | specs/core-pipeline/spec.md |
| mesh | HRN-205..HRN-237, HRN-278..HRN-279 (35) | bevy_mesh | specs/mesh/spec.md |
| material | HRN-238..HRN-246, HRN-256 (10) | bevy_material, bevy_encase_derive | specs/material/spec.md |

Total: 279 requirements (247 after pass 1; 32 added by correction pass W4-HRN-PASS2 as HRN-248..HRN-279), all `ADDED`, sentences in DrWatt 0.3.0 form with `uid` and `statement_digest`.

Coverage denominator: 2147 rows from run/coverage/<crate>.tsv (bevy_render 1065, bevy_extract 44, bevy_camera 206, bevy_window 113, bevy_core_pipeline 166, bevy_mesh 398, bevy_material 89, bevy_encase_derive 0, bevy_winit 66). Mapping: HRN 2129, NOT-API 18. bevy_encase_derive has 0 rows in the index (its only item is the `implement!` macro expansion); its behaviour is still owned and stated as HRN-246.

Wave 1 choices that this change does not carry over: winit "not ported" (now capability winit-host, a Hearth host window backend over Jenevelle ops on wasm-gc and a native window host), Skybox "stubbed" (now HRN-200), "2D pass only" for bevy_core_pipeline (3D, prepass, deferred, OIT, tonemapping, upscaling and mip generation are specified), no pipelined rendering (specified for native; on wasm-gc the render sub-app runs after the main update in the same frame, as Bevy does on wasm32, council ruling Q1/EXC-HRN-001).

## Parity exceptions

Council rulings of 2026-12-09 (run/council/DECISIONS.md, advisory council adopted by the lead under the owner's delegation; merge and release stay with the owner) replaced the five pass-1 exception rows. EXC-HRN-001 (pipelined rendering on wasm-gc) is withdrawn: Bevy itself runs the render sub-app after the main update in the same frame on wasm32, now stated as a requirement (ruling Q1/EXC-HRN-001). EXC-HRN-003 (storage buffers), EXC-HRN-004 (mesh and task draws, ray tracing, raw Vulkan, indirect-count draws) and EXC-HRN-005 (OS window operations in a browser) are withdrawn and replaced by capability-gated, backend-keyed and winit-Web requirements (rulings Q1/EXC-HRN-003, Q1/EXC-HRN-004, Q1/EXC-HRN-005). EXC-HRN-002 is narrowed to GPU residency and performance (ruling Q1/EXC-HRN-002); the WebGL2 CPU paths with the same rendered output are requirements. Their ids are retired and not reused.

| ID | Bevy source | Behaviour lost | Reason (host limit, source) | Proposed substitute | Sign-off |
| --- | --- | --- | --- | --- | --- |
| EXC-HRN-002 | `crates/bevy_render/src/batching/gpu_preprocessing.rs:110` | GPU residency and compute-shader performance only, on the WebGL2 backend: preprocessing, culling, sparse scatter and mip downsampling run on the CPU or through full uploads instead of compute passes. Rendered output is kept, with one named deviation still open for the owner: WebGL2 mip generation through generateMipmap (HRN-277) matches Bevy's 2 by 2 average only on power-of-two levels and cannot filter 32-bit float formats | WebGL2 has no compute shader stage (Bevy: "No GPU preprocessing is supported on WebGL because of the lack of compute shader support", gpu_preprocessing.rs:110) | The capability-gated requirements for Bevy's WebGL2 paths: CPU batching (HRN-106), CPU frustum culling (HRN-152), full buffer uploads (HRN-039), per-view preprocessing mode (HRN-260) and mip generation through `gl_generate_mipmap` (HRN-277, a named deviation because Bevy queues compute mip passes unconditionally) | council ruling Q1/EXC-HRN-002 (narrowed); owner sign-off pending |

No coverage row maps to an exception id: each affected item maps to the requirement that states the behaviour. On the native target every gated behaviour is required where the device reports the feature; the native GPU, window and thread host is wgpu-native (webgpu.h) on Vulkan, SDL3 and pthreads through C FFI (council ruling Q2, design.md finding F-1), subject to the native thread probe.

## Non-goals

- No implementation code. Package `libs/hearth` gets only its MARS ledger `obligations_render_core.mars` now.
- No Rust API compatibility; names follow MoonBit idiom.
- No change to Jenevelle or to the wiring change jenevelle-wasm-gc-wiring. Missing host ops are listed as bridge gaps in design.md; council ruling Q3 sends them to a separate bridge change (WebGL2 slice first, WebGPU deferred), which this change does not create.
- No change to Wave 1 files.

## Milestones

1. This change: requirements, coverage map, MARS rows at status open (L0).
2. Council rulings of 2026-12-09 applied in correction pass W4-HRN-PASS2: exceptions (Q1), native host (Q2: wgpu-native, SDL3, pthreads through C FFI, thread probe first), bridge ops (Q3: separate change), canvas 2D dropped (Q4: MoonBit PNG encoder plus `canvas-set-cursor` and `download-blob`), Bevy bugs (Q5-rule), WebGL2 limits as backend-keyed requirements (Q6c). Owner sign-off on EXC-HRN-002 (narrowed) still pending.
3. Implementation waves per capability, each replacing `checks/requirement` with a native and wasm-gc runner.
