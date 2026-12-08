# Jenevelle v6 Three.js r187 parity and single-source runtime unification

## Why

A 10-cell audit across all 1,268 files in `mrdoob/three.js` `r187` and all 37 MoonBit packages plus the 9,709-line JavaScript `runtime/` in `parallax-2d/libs/jenevelle/` established that Jenevelle currently operates as two separate products sharing one name:

1. A verified MoonBit planning stack (`v4_*`, `v5_*`) that models scene graphs, glTF admission, materials, lights, shadow plans, post-processing graphs, and WebGPU qualification, but does not drive live 3D rendering.
2. A hand-written WebGL2 studio renderer (`libs/jenevelle/runtime/`, currently untracked at HEAD `4ec47a3`) that renders static GLB props with strong still-image lookdev (MSAA float HDR, PCSS shadows, GTAO, planar floor reflections, mipped transmission, AgX bloom), but imports no MoonBit modules, runs only on a SwiftShader software rasterizer in automated tests, and omits animation playback, GPU skinning, morph targets, KTX2/Meshopt decoding, instancing, frustum culling, spot/point/cascaded shadows, ray picking, context-loss recovery, and live WebGPU execution.

Cross-vendor critique from both Astra (`gpt-6.2-astra` high) and Fable (`claude-fable-5-2` high) converged on the same architectural root cause and sequencing hazard: wiring the existing MoonBit shader emitters (`v5_shader/shader_gen.mbt`, `v5_postfx/shaders.mbt`) directly into production today would degrade visual quality because those emitters are conformance scaffolds (single-light diffuse and constant-one occlusion), and internal ABIs already disagree (`v5_lighting` packs a 32-byte header plus 64 records of 80 bytes, whereas `v5_shader` declares a 16-byte header plus 16 records, and `v4_gltf` allows 256 joints against a 64-joint shader cap). Closing the gap to Three.js r187 therefore requires unifying MoonBit as the single source of truth for admission, layouts, and ported production shaders before cutting a real hardware WebGPU backend and full v6 feature surface.

## What Changes

| Capability | Requirements | Priority Split | Observable Result |
| --- | --- | --- | --- |
| `scene-math-and-culling` | SWB6-001–009 | 9 MUST | Atomic cycle-rejecting scene graph, dirty subtree updates, backend clip projection, per-view frustum culling, raycaster + dynamic BVH, LOD/layers, rational frame time, draw sorting and state cache. |
| `geometry-instancing-and-lines` | SWB6-010–018 | 9 MUST | Checked interleaved vertex layouts, instanced and batched multi-draw submission, indexed procedural primitives, finite curves/tubes, device-pixel-aware wide lines, crease edges, and cross-pass instancing coherence. |
| `materials-pbr-and-textures` | SWB6-019–027 | 9 MUST | Fail-closed material admission, per-slot UV set and `KHR_texture_transform`, fragment+vertex unit budgeting, unlit, sheen, dielectric specular, independent clearcoat maps, production PBR/IBL parity, transmission smoothness, and linear/single-encode color pipeline. |
| `renderer-abi-webgpu-and-provenance` | SWB6-028–036 | 9 MUST | Atomic pre-GPU `FrameEnvelope` rejection, single-crossing batched submission, live retained-device WebGPU execution, qualified fallback, context/device loss recovery, tested target negotiation, cross-backend ABI sentinels, git-tracked hardware receipts, like-for-like benchmarks, and zero GPU leaks on dispose. |
| `shaders-node-ir-and-compute` | SWB6-037–045 | 6 MUST, 3 SHOULD (v6.5) | SHA-256 emitted shader digest identity with stub-killing controls, typed node IR validation, dual WGSL/GLSL lowering, typed material/post slot hooks, structural pipeline cache, non-blocking compilation, plus v6.5 control flow, WebGPU compute, and portable WebGL2 ping-pong compute subset. |
| `lighting-shadows-and-ibl` | SWB6-046–054 | 9 MUST | Deterministic 64-light selection, canonical directional/point/spot/ambient/hemisphere/rect execution with unknown-tag refusal, inverse-square point falloff parity, LTC area lights, 3–4 directional cascades, layered spot and 6-face point shadows, shadow budget degradation, and rotated IBL/skybox. |
| `postfx-graph-aa-and-temporal` | SWB6-055–063 | 9 MUST | Composable cycle/alias-free post graph, selective HDR bloom with 8-bit LDR refusal, three-pass SMAA, temporal velocity reprojection/disocclusion rejection, SSR with planar fallback, DOF, stable-ID outlines, 3D color LUTs, and HDR ordering + jitter coherence. |
| `animation-skinning-morphs-and-audio` | SWB6-064–072 | 9 MUST | Rational-tick glTF TRS sampling, mixer crossfade/seek/loop, 256-joint GPU skinning, inverse-transpose normal skinning, pre-skinning GPU morphs, cross-pass posed bounds and deformation coherence across all passes, guarded WebAudio lifecycle, scene-bound HRTF spatial audio, and FFT analyser inspection. |
| `asset-pipeline-compression-and-hdr` | SWB6-073–081 | 7 MUST, 2 SHOULD | One unified GLB/glTF admission decoder, Meshopt decoding, KTX2/Basis transcoding with bounded RGBA fallback, Radiance RGBE HDR decoding, punctual lights/instancing/quantization/WebP-AVIF realization, transactional loading/cancellation/cache verification, offline `file://` + strict CSP decoding, plus optional Draco and OpenEXR modules. |
| `controls-helpers-inspector-and-dx` | SWB6-082–090 | 9 MUST | Two-pointer touch pinch/pan with cancel recovery, keyboard/pointer-lock controls, isolated batched debug helpers, transactional transform gizmos, frame-coherent live inspector, deterministic replay, typed options-record `@jenevelle/runtime` ESM + strict `.d.ts`, eager-loader bundle cap + tree-shaking, and calibrated hosted + offline `file://` CSP verification. |

**Total:** 90 atomic EARS requirements (`85 MUST`, `5 SHOULD`), mapped 1:1 into `requirements.json` (DrWatt 0.3.0 native format with UUIDv4 + SHA-256 digests) and `obligations_v6.mars` (MARS 1.0 open gap ledger).

## Impact

- **Base repository pin (`parallax-2d`):** commit `4ec47a350615061fd0c74352e412bbf37eb84587`, tree `7adfe71820216130fd175bc145523f35f1fc7d1c`.
- **Protected paths (never modified):** `../v4-integration`, existing `openspec/changes/*` manifests, root `requirements.json`, `held_out_tests/`.
- **Packages unified or extended:** `libs/jenevelle/runtime/` (tracked in git at Phase 0), `v4_scene`, `v4_gltf`, `v4_render`, `v4_publish`, `v5_material`, `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_render`, `v5_webgpu_hw`, `v5_browser`, `v5_lookdev`, `webgl2`, `webaudio`, `canvas`, `wasm_bridge`, `src/devtools`.
- **Preserved Cross-Vendor Dissent:**
  - *Draco and OpenEXR (`SWB6-075`, `SWB6-078`):* Astra placed both in `v6.0 A` core parity; Fable recommended deferring both as optional modules behind Meshopt and `.hdr`. Both are specified as `Priority SHOULD` optional modules so `v6.0` core closure is not blocked by legacy codecs while keeping full specification coverage.
  - *Node-graph breadth and compute (`SWB6-041`, `SWB6-044`, `SWB6-045`):* Astra scoped typed node IR and compute to `v6.5`; Fable recommended shipping typed material/post slot hooks (`SWB6-040`) first in `v6.0`. Core slot hooks, node validation, and dual lowering are `MUST`; full control-flow breadth and compute profiles carry `Priority SHOULD` targeting the `v6.5` milestone.

## Non-Goals (Deliberate Exclusions)

- WebGL1 paths, legacy `ShaderChunk` string patching, `onBeforeCompile` source mutation, and arbitrary JS shader callbacks.
- Legacy interchange loaders in core runtime (Collada, FBX, 3DS, VRML, LWO, AMF, KMZ, MD2, PDB, VTK, MaterialX, DDS/PVR/KTX1) and exporters beyond a future standalone GLB exporter.
- Classic non-PBR material zoo (`MeshLambertMaterial`, `MeshPhongMaterial`, `MeshToonMaterial`, `MeshMatcapMaterial`), `SVGRenderer`, `CSS3DRenderer`, novelty stereo/anaglyph filters, NURBS/subdivision authoring, voxel GI, and Gaussian splats.
- In-core rigid-body physics engine (integrate external engines through scene IDs and committed transforms), WebXR, and React/Drei framework wrappers.

## Delivery Milestones

| Stage | Scope | Exit Gate |
| --- | --- | --- |
| **Phase 0 · Provenance & Hardware Baseline** | Commit and pin `libs/jenevelle/runtime/`. Capture hardware WebGL2 receipts, median frame times, and like-for-like parity rules (`SWB6-035`, `SWB6-036`). | Clean-tree hardware WebGL2 receipt with matching `TREE` and loaded module hashes; zero SwiftShader masquerading. |
| **v5.2 A · ABI & Decoder Unification** | Repair the MoonBit light ABI mismatch (32-byte header + 64×80-byte records), collapse three GLB parsers into `v4_gltf`, wire Meshopt/RGBE/material admission and `FrameEnvelope` (`SWB6-019`, `028`, `029`, `034`, `073`, `074`, `077`). | One production decode path, one `FrameEnvelope` crossing, uniform ABI sentinel readbacks match on linked programs. |
| **v5.2 B · Shader Source-of-Truth Flip** | Port shipping GGX, multiscatter IBL, transmission, PCSS, GTAO, and bloom math into MoonBit emitters; gate on SHA-256 source identity and stub-killing controls (`SWB6-025`, `026`, `037`). | Runtime compiles only emitter-published source digests; single-light diffuse and constant-one AO scaffolds fail negative controls. |
| **v6.0 A · Motion, Scale, Lighting & Assets** | Ship 256-joint GPU skinning + inverse-transpose normals, GPU morphs, cross-pass deformation coherence, instancing/batching, culling, sorting, 64 lights + LTC + CSM/spot/point shadows, KTX2/Basis, spatial audio, raycaster + BVH (`SWB6-001`–`024`, `046`–`054`, `064`–`081`). | One compressed animated scene supports picking an instance, moving joint 255, morphing, casting off-camera shadows, and surviving context loss in hosted and `file://` builds. |
| **v6.0 B · Hardware WebGPU, Post/Temporal & DX** | Deliver retained-device hardware WebGPU backend, composable post graph, selective HDR bloom with LDR refusal, SMAA, TRAA/velocity, SSR, DOF, outline, LUT, typed material hooks, controls, helpers, gizmos, inspector, and `@jenevelle/runtime` npm/TS package (`SWB6-027`, `030`–`033`, `038`–`043`, `055`–`063`, `082`–`090`). | Hardware WebGPU and WebGL2 render matching calibrated fixtures; strict CSP hosted and offline `file://` artifacts pass without network or blank-frame escapes. |
| **v6.5 · Full TSL Breadth & Compute** | Complete portable functions/branches/loops, native WebGPU compute synchronization, and WebGL2 ping-pong compute subset (`SWB6-041`, `044`, `045`) plus optional Draco/OpenEXR modules (`SWB6-075`, `078`). | Cross-backend compute and control-flow suites pass with typed refusal for unsupported WebGL2 atomics. |

See [design.md](design.md) for source pins, ABI layouts, cross-pass matrices, CSP/offline delivery constraints, and honest L0–L3 evidence ceilings. Committed-tree verification runs directly against production `libs/jenevelle/` via `drwatt --root libs/jenevelle verify --revision <COMMIT> --jobs 4`.
