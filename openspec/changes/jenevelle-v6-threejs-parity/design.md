# Jenevelle v6 Three.js r187 parity architecture and assurance design

## Source pins

Paths starting with `workflow/` are relative to `/home/charl/code/jenevelle-threejs/`. Other repository paths are relative to `/home/charl/code/jenevelle-threejs/parallax-2d/` at commit `4ec47a350615061fd0c74352e412bbf37eb84587` (tree `7adfe71820216130fd175bc145523f35f1fc7d1c`).

| Source Path | SHA-256 | Role |
| --- | --- | --- |
| `workflow/threejs-r187-gap/threejs-r187-files.json` | `cc8cade2d52b867b597c9ed466fa0db4b62eda9fc6a8be0e3c7a04c339d33f98` | Upstream `mrdoob/three.js` `r187` complete tree manifest (6,091 files; 1,268 audited in `src/` + `examples/jsm/`). |
| `workflow/threejs-r187-gap/jenevelle-inventory.txt` | `1d1db87a28cf3ca5c079ad1ca92e57fe01b5f7e509b1b063b5a543ce22e595d1` | Jenevelle 37 MoonBit packages + 9,709-line `runtime/` inventory. |
| `workflow/threejs-r187-gap/cells/cell-01-report.md` | `d62fe6838e7a78b53cdb1b79503a7855755cd1c186348d745fd9980d6d50d83e` | Core math, scene graph, cameras, raycasting, culling (60 rows). |
| `workflow/threejs-r187-gap/cells/cell-02-report.md` | `f9fba222faeddd6f92cbf06711303772a8e0a36740b942e55e063540a68e773f` | Geometries, curves, modifiers, instancing (56 rows). |
| `workflow/threejs-r187-gap/cells/cell-03-report.md` | `8b98f4b1e37f5d56aff1b9efb2acc928792622def16fdf3ca07bd730df8b29db` | Materials, PBR lobes, textures, color pipeline (56 rows). |
| `workflow/threejs-r187-gap/cells/cell-04-report.md` | `49818e1cecd8f6e20d204248f9861a7eb71dfbb8db74ef0285ed667dda857587` | Renderers, WebGL2 + WebGPU backends, lifecycle (38 rows). |
| `workflow/threejs-r187-gap/cells/cell-05-report.md` | `baea3ec4e598bea43bfc7c6f92e5884950d6218132c4978ad20d6ac5ef70cc669` | Shaders, TSL node graph, GPGPU compute (25 rows). |
| `workflow/threejs-r187-gap/cells/cell-06-report.md` | `72cd5866dd32ba0ff41ffd30673866717c587e6af7e518ac93c27cbed9a51037` | Lighting, shadows, IBL, GI (42 rows). |
| `workflow/threejs-r187-gap/cells/cell-07-report.md` | `c0fa614b6e8e696154e918a851e33fc9286efa9c6c4bfc3df172f498e002da40` | Post-processing, AA, tone mapping, temporal/volumetrics (34 rows). |
| `workflow/threejs-r187-gap/cells/cell-08-report.md` | `4077d85099aedd65294029d4ce8d0ec776a3fcf66e403503fc35b673fc097eea` | Animation, skinning, morphs, physics, audio (24 rows). |
| `workflow/threejs-r187-gap/cells/cell-09-report.md` | `d12edfb054fde0f14d1bf42acb1f5825ca2b64ff0cc9d2c74c0d583552c05f7c` | Loaders, compression, HDR/EXR, exporters, streaming (43 rows). |
| `workflow/threejs-r187-gap/cells/cell-10-report.md` | `b77c5e4ee0618ddf2b01378d1758dc02681fce1ba1db0d329e63abd259994c31` | Controls, helpers, inspector, packaging, Jenevelle moats (46 rows). |
| `workflow/threejs-r187-gap/ASTRA-SYNTHESIS.md` | `867d96e45fd36d9505269235780bf0422cadc627ed21929f35655a0e7abd874b` | Astra (`gpt-6.2-astra` high) independent architectural synthesis and 80-row scope. |
| `workflow/threejs-r187-gap/FABLE-SYNTHESIS.md` | `a37389b626e449d331d5ba156b47c1ce23096c0260c47bce9cbef68e3922719c` | Fable (`claude-fable-5-2` high) independent critique, provenance audit, and 12-domain topic matrix. |

## Single-source MoonBit to GPU architecture

`JenevelleRuntime` remains the public façade for callers, while MoonBit becomes the sole authority for asset admission, scene state, ABI layouts, shader generation, and frame planning. Browser TypeScript/JavaScript owns only GPU device objects, DOM events, audio contexts, and resource lifetimes.

```text
Application (typed options records)
  -> MoonBit Asset Admission (unified v4_gltf + v5_material + Meshopt + RGBE)
  -> MoonBit Scene & Pose Revision (v4_scene rational clock, dirty transforms, per-view bounds)
  -> MoonBit Frame & Pass Planner (v5_lighting, v5_postfx, v5_shader ABI + digest-pinned GLSL/WGSL)
  -> Atomic FrameEnvelope (one boundary crossing; ABI digest + renderer/arena generation fencing)
  -> Host GPU Adapter (WebGL2 or retained-device WebGPU; queried limits, sentinel verification)
  -> Measured Evidence & Inspector Telemetry (git tree, module hashes, verbatim adapter, frame time)
```

### Mandatory ABI reconciliations before execution wiring

1. **Light uniform block (`SWB6-034`, `SWB6-046`, `SWB6-047`):** Standardize both WGSL and GLSL ES 3.00 declarations on the `v5_lighting` canonical layout: a 32-byte header followed by 64 records of 80 bytes (`5,152` bytes total). Eliminate the conflicting 16-byte header / 16-record layout in `v5_shader/shader_gen.mbt` and the 4-light directional-aliasing dispatch in `runtime/jenevelle-runtime.mjs`.
2. **Joint palette capacity (`SWB6-066`, `SWB6-067`):** `V4_CORE_MAX_JOINTS = 256` requires `256 * 64 = 16,384` bytes of `mat4<f32>` matrices, saturating the minimum portable UBO ceiling. Transport joint palettes via a dedicated storage buffer (WebGPU) or `RGBA32F` data texture (WebGL2) budgeted explicitly against vertex-stage and combined texture-unit limits (`SWB6-021`), removing the conflicting 64-joint UBO declaration in `v5_shader/shader_gen.mbt`.
3. **Shader source-of-truth inversion guard (`SWB6-025`, `SWB6-026`, `SWB6-037`):** Port production GGX BRDF, multiscatter IBL, screen-space transmission, PCSS shadow sampling, indirect GTAO, and selective bloom math from `libs/jenevelle/runtime/` into the MoonBit shader emitter BEFORE removing hand-written JS shader strings. Enforce SHA-256 digest verification of every compiled program against the emitter digest and run stub-killing negative controls (single-light diffuse and constant-one occlusion must fail).
4. **Unified glTF admission (`SWB6-073`, `SWB6-079`):** Merge the matrix-node, non-indexed triangle, tangent/normal generation, and image handling of `runtime/gltf-pbr.mjs` into the checked bounds, Meshopt, skins, clips, morphs, and extension-refusal pipeline of `v4_gltf/decoder.mbt` and retire `webgl2/gltf.mbt` from the 3D production path.

### Cross-pass deformation and post-processing coherence matrices

1. **Deformation matrix (`SWB6-018`, `SWB6-066`, `SWB6-068`, `SWB6-069`):** Every vertex geometry mode `{static, instanced, skinned, morphed}` MUST execute coherently across every render pass `{color, shadow, depth-normal prepass, planar reflection, velocity}` and ray picking using the same committed pose revision and conservative deformed bounds.
2. **Post-processing order and fallback ladder (`SWB6-056`, `SWB6-063`):**
   - Opaque color + depth-normal prepass + planar reflection + opaque transmission snapshot share the active subpixel jitter when temporal anti-aliasing is enabled.
   - Temporal accumulation (TRAA) and selective masked bloom execute in linear HDR BEFORE AgX / ACES / Neutral tone mapping.
   - When float render targets are unavailable and the allocator falls back to `RGBA8`, selective bloom MUST be disabled (`0` bloom draws).
   - Post-tonemap edge smoothing (FXAA or three-pass SMAA) executes after tone mapping, and sRGB display encoding occurs exactly once.

### Dual-artifact delivery and offline CSP invariant

Both hosted strict-CSP ESM builds (`default-src 'self'`) and zero-server single-file `file://` HTML artifacts MUST be generated from the same runtime sources (`SWB6-081`, `SWB6-089`, `SWB6-090`).

- Pure MoonBit-compiled-to-JS decoders (Meshopt, Radiance RGBE) run directly in memory with zero workers and zero network fetches.
- Third-party WebAssembly transcoders (KTX2/Basis, optional Draco) MUST be self-hosted, verified against pinned SHA-256 digests, and tested under the pinned strict CSP and `file://` profile (without `blob:` workers) or report a typed refusal where Wasm compilation is disallowed.
- The eager entry loader MUST remain within the pinned compressed bundle ceiling (`16 KiB` compressed from the v5 render/browser contract), loading heavy codecs, post passes, helpers, and inspector panels as deferred modules.

## Honest L0–L3 evidence ceilings

Under the Selûne non-upgradable evidence lattice (`L0`, `L1`, `L2`, `L3`), browser execution, GPU shaders, pixel comparisons, frame-time measurements, and hardware receipts remain **L0** even on a physical GPU. Hardware receipts strengthen L0 evidence through `label measured`, matching `TREE`, verbatim adapter fields, and sensitivity-proving negative controls, but never upgrade an L0 row to L1–L3. Committed-tree verification executes directly against production sources via `drwatt --root libs/jenevelle verify --revision <COMMIT> --jobs 4`.

| Evidence Ceiling | Applicable `SWB6-*` Requirements | Proof / Verification Mechanism |
| --- | --- | --- |
| **L3 (model scope; currently L1 Quint executed)** (implementation row stays `open`/`role gap` until audited Lean refinement proof exists) | `SWB6-001`, `SWB6-028`, `SWB6-055`, `SWB6-080` | Quint state machine + reachable witness + killed strict mutants (L1); future Lean/Veil model invariant proof (L3 at model scope only) for atomic scene rejection, pre-GPU `FrameEnvelope` rejection, post-graph acyclicity/non-aliasing, and transactional asset publication. |
| **L2** (`moon prove` on pinned MoonBit integer/layout kernels + L0 public-path check) | `SWB6-002`, `SWB6-008`, `SWB6-010`, `SWB6-014`, `SWB6-019`, `SWB6-021`, `SWB6-034`, `SWB6-038`, `SWB6-042`, `SWB6-046`, `SWB6-053`, `SWB6-073` | Bounded arithmetic, dirty-subtree invariants, rational time, vertex layout bounds, procedural index bounds, material admission, fragment+vertex texture-unit budgeting, uniform ABI byte offsets, DAG type checking, structural cache identity, light/shadow slot allocation, and glTF buffer bounds. |
| **L1** (bounded Quint protocol model with witness + killed mutants + L0 runtime check) | `SWB6-007`, `SWB6-031`, `SWB6-032`, `SWB6-065`, `SWB6-070` | LOD/mask state selection, backend qualification/fallback ladder, context/device generation fencing and loss recovery, mixer state transitions, and WebAudio user-activation headroom admission. |
| **L0** (CPU numeric oracle, GL/WebGPU call log, calibrated hardware pixel tolerances, negative controls, tool checks) | All remaining 69 requirements (`SWB6-003`–`006`, `009`, `011`–`013`, `015`–`018`, `020`, `022`–`027`, `029`–`030`, `033`, `035`–`037`, `039`–`041`, `043`–`045`, `047`–`052`, `054`, `056`–`064`, `066`–`069`, `071`–`072`, `074`–`079`, `081`–`090`) | Executed JS/WebGL2/WebGPU shaders, floating-point BRDF/skinning/culling/audio, hardware GPU receipts with pinned tolerance mutants, TypeScript strict builds, bundle caps, and `file://` CSP verification. |

## Constants pinned from repository sources

The MARS 1.0 ledger (`obligations_v6.mars`) pins numeric bounds from existing repository contracts rather than inventing arbitrary thresholds:

- `0, 1, 2, 3, 4, 6` — clip depth endpoints, cascade counts (3–4), cube-shadow faces (6), joint influences per vertex (4).
- `16, 32, 64, 80, 256` — fragment texture-unit baseline (`16`), light header bytes (`32`) and max morph targets (`32`), max light count (`64`), light record stride bytes (`80`), `V4_CORE_MAX_JOINTS` (`256`).
- `5152, 16384` — canonical 64-light block bytes (`32 + 64 * 80 = 5152`), 256-joint palette bytes (`256 * 64 = 16384`) and eager-loader compressed cap (`16 KiB = 16384` bytes).
- Visual tolerances, frame-time budgets, and lookdev envelopes inherit from `libs/jenevelle/v5_lookdev` and `tools/jenevelle-v5-qa/` and require an owner ruling before changing.
