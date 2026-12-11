# Selûne v0.6.0 — Starlight Depth

*Jenevelle v6 unified MoonBit 3D runtime, dual-backend WebGL2 and WebGPU PBR rendering, 2D parallax with linear atmospheric perspective, and direct-production verification.*

This release adds the Jenevelle v4 through v6 rendering stack and the Jenevelle 2D parallax subsystem to `libs/jenevelle`. Every MoonBit package under `libs/jenevelle` compiles across `native`, `js`, and `wasm-gc` with `--frozen --deny-warn`. Public `.mbti` interfaces match byte for byte, and `libs/jenevelle` has zero external MoonBit dependencies.

The verified structural commit is `8740b15a451b7f19a0c6bb5fa2923cec2ccf33a1`. Its git tree is `b02d7c70ffb5a4d340bc7d93e8c5b4c3643ba24d`, and its `libs/jenevelle` subtree is `8aaf91dd2680175aa714625dbf7bef9114f605c1`. Machine receipts for that tree live under `receipts/jenevelle-v6/`.

## Jenevelle v6 Unified 3D Runtime

`libs/jenevelle/runtime` (`@jenevelle/runtime` `6.0.0`) pairs the MoonBit planning, admission, and shader packages with a WebGL2 and WebGPU browser engine. The release covers 90 requirements (`SWB6-001` through `SWB6-090`).

### Single-source MoonBit shaders and asset admission

- `libs/jenevelle/v5_shader` and `libs/jenevelle/v5_postfx` emit production GLSL ES 3.00 and WGSL shaders across nine material variants and five render passes.
- `libs/jenevelle/runtime/generated/shader-digests.json` pins 2,160 production shader tuples across all 48 runtime flag combinations. Those flags cover alpha modes, double-sided faces, skinning, morphs, and instancing.
- `JenevelleRuntime` checks every emitted vertex and fragment stage against that manifest before calling `gl.createShader` or `gl.createProgram`. Unlisted flags or modified source bytes refuse with zero GPU compiler calls.
- `libs/jenevelle/runtime/generated/v6_bridge.mjs` reproduces byte for byte from `moon build --target js --release v6_bridge`. Its SHA-256 digest is `70a002a998589feb67f0c35f7e16c83ac5d0f30ce33779183317404b39698565`.
- `decodeGlbPayload` is the sole glTF and GLB container decoder. It handles Meshopt decompression and transactional upload rollback with zero GPU deletes on refused replacements.

### WebGL2, WebGPU, lighting, post-processing, and compute

- **WebGPU execution (`JenevelleWebGPUBackend`):** Runs vertex and fragment pipelines with bind groups and `gpu_copyTextureToBuffer` readbacks for `shadow_depth`, `pbr_3d`, and `post_process`. Explicit empty mesh or instance lists refuse with `WEBGPU_NOT_EXECUTABLE`. Unknown or disabled readback passes refuse with typed error codes.
- **GPU compute (`SWB6-044`, `SWB6-045`):** `createCanonicalReductionKernelWGSL` keeps uniform control flow across `workgroupBarrier()` calls. `WebGPUComputeExecutor` binds uniform and storage buffers, reads back via `mapAsync`, and returns typed compilation or validation refusals. `WebGL2ComputeSubset` runs `RGBA32F` GLSL ES 3.00 ping-pong fragment passes on live WebGL2 contexts with zero GL errors. Unsupported storage atomics and scatter operations return typed refusals.
- **Lighting and shadows:** All lit PBR shaders sample fitted Heitz 2016 64x64 GGX LTC lookup tables on texture units 9 and 10. Every emitted variant stays within the 16-unit fragment sampler budget. The default 2048 shadow planner allocates 4 directional cascades, 1 spot layer, 6 point cube faces, or 11 mixed layers. Unmet layer requests report typed entries in `shadowDegradations`.
- **Scene, geometry, and animation:** The runtime supports cycle-checked scene graphs, per-view frustum culling, `BatchedMesh`, and multi-pass instancing. It adds device-pixel-aware `Line2` wide lines, 256-joint GPU skinning, and 32-target morphs.
- **Post-processing, assets, and developer tools:** The post pipeline runs SMAA, TRAA with velocity buffers, and matte-preserving SSR with glossy reflections. It also adds depth of field, stable-ID outlines, and 3D LUTs. Asset and DX paths add KTX2 texture upload, offline `file://` strict-CSP bundling, and a frame-coherent live inspector with context-loss fencing. Strict `any`-free TypeScript declarations cover all 12 export subpaths.

## Jenevelle 2D Parallax and Atmospheric Perspective

Two MoonBit packages add multi-plane 2D parallax and linear atmospheric perspective:

- `libs/jenevelle/v5_parallax_proofs` provides seven pure-integer verified kernels. They cover Euclidean floor phase, strip divisibility, overflow-safe offsets, inclusive chunk windows, capacity bounds, and foreground margins.
- `libs/jenevelle/v5_parallax` implements exact `BigInt` rational coordinates, independent scroll transforms, and `O(old + new)` transactional chunk recycling. It also provides deterministic sparse props, depth-coupled zoom with an invariant center pivot, and linear atmospheric haze against a 1px linear sky LUT.
- `libs/jenevelle/v5_parallax/js_export` compiles to a strict-CSP deferred ES module (`parallax-2d-bridge.mjs`). Default 3D boot does not fetch it until activation.

See [docs/JENEVELLE-PARALLAX-2D-GUIDE.md](docs/JENEVELLE-PARALLAX-2D-GUIDE.md) for parallax uniform layouts, shader bindings, and verification commands.

## Jenevelle v5 Core Packages and Formal Kernels

Ten MoonBit packages under `libs/jenevelle/` provide the core rendering layers: `v5_proofs`, `v5_material`, `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, `v5_render`, and `v5_browser`. Twelve pure-integer kernels in `libs/jenevelle/v6_proofs` check dirty-subtree bounds, rational ticks, vertex layouts, procedural budgets, UV slots, and unit limits. Those kernels also check light offsets, shader dependencies, cache keys, light caps, shadow spans, and glTF accessor bounds across five production packages.

## Verification Evidence and Scope

The tables below separate machine-checked proofs, bounded models, and live software-rasterized browser runs from items not yet tested on physical hardware.

### Jenevelle v6 (`SWB6-001` through `SWB6-090`)

| Evidence tier | Artifact | Result |
|---|---|---|
| **L2 Dual-Prelude SMT Proofs** | `libs/jenevelle/v6_proofs` | `56/56` goals `proved` under default math-Int prelude and `56/56` goals `proved` under `prelude_proof_machine_int` (`0` axioms, `0` `sorry`), run uncached on every L2 check. |
| **L1 Bounded Quint Models** | `libs/jenevelle/quint/` (`receipts/jenevelle-v6/quint-suite-8740b15.json`) | Quint `0.35.0` typechecked `12/12` modules and `passed` `9/9` invariants, `9/9` witnesses, `9/9` mutants, and `27/27` isolation cells (`seed=0x21296517`, 2,000 samples, 20 steps). Apalache was unavailable on this host. |
| **L0 Direct-Production DrWatt Gate** | `drwatt --root libs/jenevelle verify --revision 8740b15` (`receipts/jenevelle-v6/drwatt-verify-8740b15.json`) | `passed` (`VERIFIED`): `90/90` requirements pass (`69` L0, `9` L1, `12` L2) directly against committed production files with zero mirror copies. Production-only break tests (`renderFrame` throw, zeroed LTC tables, broken `v6_proofs` kernel, no-op WebGPU compute dispatch, removed WebGL2 draw calls) all fail the gate. |
| **L0 MoonBit Tests and Multi-Target Check** | `libs/jenevelle` (`native`, `js`, `wasm-gc`) | `579/579` MoonBit tests `passed`, all three targets check cleanly with `--frozen --deny-warn`, and `games/selunecraft` builds cleanly against `libs/jenevelle`. |
| **L0 Strict-CSP Hosted and Offline `file://` Smoke** | `libs/jenevelle/runtime/test_runtime_chromium.mjs` | `passed` (`ok: true`, `0` CSP violations, `0` console errors, `0` GL errors, `fileDemoBundled: true`). |
| **Hardware GPU and Second Browser Engine** | Native physical GPU (`H-01`) and non-Chromium engine (`H-02`) | `unknown`. Headless Linux Chromium on WSL2 exposes software ANGLE SwiftShader and Dawn Vulkan SwiftShader only (`qualifiedHardware: false`). Physical-GPU comparison receipts and second-browser checks stay open until run on a native GPU machine. |

### 2D Parallax (`SWBP-001` through `SWBP-046`) and MARS Ledgers

| Evidence tier | Artifact | Result |
|---|---|---|
| **L2 Dual-Prelude SMT Proofs** | `libs/jenevelle/v5_parallax_proofs` | `24/24` goals `proved` on default math-Int prelude and `24/24` goals `proved` on `prelude_proof_machine_int`. |
| **L1 Bounded Quint Model** | `spec/jenevelle_parallax/chunk_zoom_lifecycle/` | `5/5` invariants, `5/5` witnesses, `5/5` single-fault mutants, and `3/3` behavioral negative controls `passed`. |
| **MARS Ledger Integrity** | `./bin/selune mars check --fresh` (all 25 ledgers) | `25/25` ledgers `passed` with `0` diagnostics and `0` stale sources. Implementation rows in `obligations_v6.mars` remain `open` until native physical-GPU runs and Lean proof discharge complete. |

## Quick Verification

Clone or fetch the release tag with the pinned MoonBit `1.0.0-rc1+3c0520448` toolchain from `toolchain.lock`, then run these checks:

```bash
git fetch --tags
git checkout v0.6.0
(cd libs/jenevelle && moon test --frozen --deny-warn)
drwatt --root libs/jenevelle verify --revision HEAD --jobs 4
./bin/selune mars check openspec/changes/jenevelle-v6-threejs-parity/obligations_v6.mars --fresh
```
