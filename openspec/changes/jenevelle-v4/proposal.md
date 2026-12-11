# Jenevelle v4

## Why

Jenevelle v4 adds a 3D scene and animation pipeline to the MoonBit browser runtime. It joins three deliverables on one skinned GLB fixture. MoonBit evaluates the scene and animation, the skill library specifies how to author and review a shot, and Blender produces a validated artifact for the browser.

## What changes

| Part | OpenSpec capability | Allocated requirements | Delivery |
| --- | --- | --- | --- |
| 1 | scene-and-animation-runtime | SWB4-001–009 | Scene graph, transforms, sampling, skinning, simulation, save compatibility |
| 1 | frame-staging-and-render-backends | SWB4-021–040 | Byte staging, generated host boundary, browser shell, accessibility and GPU fallback |
| 1 | runtime-asset-loading | SWB4-041–048 | Bounded GLB decoding and admission |
| 1 | runtime-performance | SWB4-061–068 | Backend selection evidence and browser verification |
| 2 | animator-skill-library | SWB4-101–105 | Sixteen portable skills with runnable checks and shot criteria |
| 2 | motion-review-and-capture | SWB4-121–127 | Deterministic captures, motion metrics and review gates |
| 3 | blender-authoring-jobs | SWB4-201–206 | Headless jobs, slotted actions and attempt settlement |
| 3 | gltf-export-and-validation | SWB4-221–225 | Core exporter profile, validation and artifact manifest |
| 3 | asset-publication-and-round-trip | SWB4-241–246 | Atomic publication, hot reload and cross-renderer evidence |

Part 3 publishes the validated bytes with a scene revision, digest and clip map. Part 1 admits the pinned asset and produces deterministic frame captures. Part 2 compares technical metrics and records human approval against the same identity. The shared fixture gates integration after each part can validate its own controls.

## v3 production contracts

| Gate | v4 release obligation |
| --- | --- |
| SWB3-004 | Compare the integer ABI version and all 256 bits of the domain-separated import manifest SHA-256 before application start. |
| SWB3-052 | Discard v3 worker replies with a mismatched world epoch, chunk key, residency or request generation. Add v4 asset tickets without relaxing those checks. |
| SWB3-062 | Keep the retired handwritten renderer module out of the Selunecraft web release closure. |
| SWB3-066 | Preserve v2-to-v3 save migration and menu save, reload and resume. Verify terrain, edits, inventory and player position. |
| SWB3-071 | Preserve zero handwritten production game JavaScript. Test both public shell roots with strict CSP and both v3 WasmGC bootstrap profiles. |

Preserve v3 public port compatibility and the generated-loader closure budget of 16,384 Brotli bytes per flavor. Keep third-party renderer references in the benchmark or explicit research boundary until dependency, licensing and production gates permit adoption. Preserve the existing v3 source identities and audit those requirements on their own terms.

## Phase 0 admission

Compare plain JS, MoonBit JS, MoonBit WasmGC and MoonBit linear Wasm on the same deterministic fixtures. Cover a 10,000-node hierarchy, 100 skinned rigs, a 64³ voxel mesher and a 100,000-particle update. Include host crossings, packing, upload and full-frame cost. Compare outputs before comparing timing. Record unsupported profiles explicitly.

Select an execution target per kernel after the WasmGC byte-staging probe and the paired measurements. Favor the compatible baseline when a candidate lacks equivalent outputs or a measured improvement on the target workload. Treat the 60 fps fixture and 1.5× optional renderer CPU improvement as candidate targets. Pin the device, browser, scene, comparator and statistic before using either as a release gate.

## Non-goals

- A complete three.js API clone or unrestricted glTF extension coverage.
- Replacement of the v3 save authority, public bridge contract or generated adapter protections.
- Mandatory cloud motion or rigging services, or automated final artistic approval.
- General-purpose Blender script execution from inspection tooling.
- Performance or formal closure claims before the corresponding candidate runs.

See the [December 2026 feasibility report](../../../../../inputs/wasm-gc-threejs-moonbit-blender-feasibility-2026-12.md) and [Stage 1 readiness outline](../../../READINESS.md).
