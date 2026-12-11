# Jenevelle v6.0.0-rc1 Release Notes

- **Tag:** `jenevelle-v6.0.0-rc1`
- **Branch:** `jenevelle-v6-threejs-parity`
- **Verified Structural Commit:** `8740b15a451b7f19a0c6bb5fa2923cec2ccf33a1`
- **Verified Git Tree:** `b02d7c70ffb5a4d340bc7d93e8c5b4c3643ba24d`
- **Verified `libs/jenevelle` Subtree:** `8aaf91dd2680175aa714625dbf7bef9114f605c1` (byte-identical to the tagged release commit)
- **Package Version:** `@jenevelle/runtime` `6.0.0` (`libs/jenevelle/runtime/package.json`)

## Scope & Highlights

Jenevelle v6 unifies the verified MoonBit planning, shader, and asset stack (`libs/jenevelle/`) with the browser WebGL2 and WebGPU 3D runtime (`libs/jenevelle/runtime/`) across all 90 requirements (`SWB6-001`..`SWB6-090`) in 10 capabilities:

1. **Unified MoonBit Shader & Bridge Architecture:**
   - All live PBR, shadow, prepass, planar reflection, velocity, instanced, skinned, and morphed mesh draws compile MoonBit-emitted GLSL ES 3.00 and WGSL verified against `libs/jenevelle/runtime/generated/shader-digests.json` (`2,160` pinned production tuples across 9 variants, 5 passes, and 48 runtime flag combinations including `alpha ∈ {0, 1, 2}`, double-sided, skinned, morphed, and instanced). Unlisted flags or tampered digests refuse before any `gl.createShader` or `gl.createProgram` call.
   - `libs/jenevelle/runtime/generated/v6_bridge.mjs` (SHA-256 `70a002a998589feb67f0c35f7e16c83ac5d0f30ce33779183317404b39698565`) is byte-reproducible from `moon build --target js --release v6_bridge`.
   - Single MoonBit glTF/GLB admission and Meshopt decoding pipeline (`decodeGlbPayload`) with transactional upload rollback (zero GPU handle deletes on refused replacement).

2. **WebGL2 & WebGPU Rendering, Lighting, Shadows, PostFX & Compute:**
   - **Real WebGPU backend (`JenevelleWebGPUBackend`):** Executes real Dawn vertex/fragment pipelines, bind groups, explicit empty-selection refusal (`WEBGPU_NOT_EXECUTABLE`), and 3 pairwise-distinct `gpu_copyTextureToBuffer` readbacks (`shadow_depth`, `pbr_3d`, `post_process`) with immediate refusal of unknown (`UNSUPPORTED_READBACK_PASS`) or disabled (`SHADOW_PASS_DISABLED`) passes.
   - **Real WebGPU & WebGL2 Compute (`SWB6-044`, `SWB6-045`):** Uniformity-safe `createCanonicalReductionKernelWGSL` and bind-group-wired `WebGPUComputeExecutor.dispatch` executing real GPU compute passes + `mapAsync` readbacks with typed `WGSL_COMPILATION_ERROR` / `WEBGPU_VALIDATION_ERROR` refusals; real `RGBA32F` ping-pong GLSL ES 3.00 fragment shaders in `WebGL2ComputeSubset.dispatch` with zero GL errors and typed `UNSUPPORTED_COMPUTE_OPERATION` refusals.
   - **Lighting & Shadows:** Fitted Heitz 2016 64×64 GGX LTC lookup tables sampled at `UNIT_LTC_MAT = 9` and `UNIT_LTC_AMP = 10` (within the 16-unit fragment sampler budget across all 2,160 variants), verified against an independent 128×128 numerical GGX quadrature oracle; default-`2048` shadow array budget planner supporting directional CSM (4 layers), spot (1 layer), point cube (6 layers), mixed 11-layer allocation, and typed `shadowDegradations` reporting.
   - **Post-Processing, Animation, Assets & DX:** Real SMAA, TRAA with velocity pass, matte-preserving SSR composite with glossy reflections, DOF, outline, 3D LUT, joint-255 skinning, 32-target morphs, instancing, `BatchedMesh`, `Line2` wide lines, KTX2/Basis WebGL2 texture upload, offline `file://` strict-CSP bundling, frame-coherent `LiveSceneInspector` with context-loss generation fencing, and strict `any`-free TypeScript declarations across all 12 package export subpaths.

3. **Direct-Production Verification Root & Formal Proofs:**
   - Canonical DrWatt verification root lives directly at `libs/jenevelle/` (zero duplicated `checks/inputs/` mirror), executing uncached dual-prelude `moon prove` (`56/56` math prelude + `56/56` `prelude_proof_machine_int` on `v6_proofs`, all 12 kernels called by production packages) and live Chromium WebGL2/Dawn/offline `file://` acceptance suites.

## Machine Verification Receipts (Bound to `8740b15`)

| Check | Outcome | Evidence |
| --- | --- | --- |
| `drwatt --root libs/jenevelle --json verify --revision 8740b15 --jobs 4` | `passed` (`VERIFIED`) | `90/90 PASS`, `0 FAIL` (`69 L0`, `9 L1`, `12 L2`, `0 L3m`), receipt SHA-256 `fbcb9ded58f954f2a1b6ba8ef90ecf9a60e59432ff68b95727de616546415105` |
| `moon test --frozen --deny-warn` (`libs/jenevelle`) | `passed` | `579/579 passed, 0 failed` |
| `moon prove` (`v6_proofs`, dual prelude, uncached) | `proved` | `56/56` default math prelude + `56/56` `prelude_proof_machine_int` |
| `bash libs/jenevelle/quint/run_quint_suite.sh` | `passed` | Quint `0.35.0` (`mode=bounded_simulation_seeded`, `apalache_unavailable`): `12/12` typecheck, `9/9` invariants/witnesses/mutants, `27/27` isolation matrix |
| `./bin/selune mars check openspec/changes/jenevelle-v6-threejs-parity/obligations_v6.mars --fresh` | `passed` | `rows=93, diagnostics=0, stale_sources=0` (implementation rows remain `open` pending hardware qualification & Lean proofs) |
| `node libs/jenevelle/runtime/test_runtime_chromium.mjs` | `passed` | `ok: true`, `0` CSP violations, `0` console errors, `0` GL errors, `fileDemoBundled: true` |
| Production-only mutation controls | `passed` | `renderFrame` throw killed under `drwatt verify` (`49 FAIL`), zeroed LTC tables killed by `SWB6-049`, broken `v6_proofs` kernel killed by `SWB6-002`, no-op WebGPU `dispatchWorkgroups` killed by `SWB6-044`, deleted WebGL2 `drawArrays` killed by `SWB6-045` |

## Honest Scope Boundary & Deferred Items (`rc1` Qualification)

This release is tagged **`rc1`** (Release Candidate 1) rather than final `v6.0.0` GA for two explicit, host-gated reasons:

1. **Physical Hardware GPU Qualification (`H-01`, `unknown` on WSL2):** All live browser verification ran in headless Chromium on WSL2 using software ANGLE SwiftShader (WebGL2) and Dawn Vulkan SwiftShader (WebGPU). Both software and virtual mock adapters honestly classify as `qualifiedHardware: false` (`software_webgl2`, `software_webgpu`, `virtual_mock`). Final GA requires running `drwatt --root libs/jenevelle verify` and the hardware 3-pass `SWB6-030` comparison on a native physical GPU host.
2. **Second Browser Engine & Unbounded Formal Checks (`H-02`, `D-06`, `D-07`):** Only Chromium was tested on this host; Quint ran in seeded bounded simulation (`apalache_unavailable`); MARS `obligations_v6.mars` implementation rows remain `open` (`release_ready=false`) until native hardware qualification and Lean proof discharge.
