# Jenevelle v5

## Why

Jenevelle v4 RC4 established the skinned glTF, staged upload, durable publication and browser fallback paths. It rendered a solid rig in WebGL2 and exercised WebGPU startup and loss with a context probe. v5 adds the material, light and post-processing pipeline needed for shaded animation review. It also requires a native GPU run and a cross-OS browser matrix whose receipts identify the hardware and software that actually executed each case.

The carry-forward pin is branch `jenevelle-v4-rc4`, commit `b293717f8aff26363f127119de67e349597f124a`, tree `8df7c34972fb64e36e3077615f60eacffb264426`. The R4 audit returned `ACCEPT`. Its Markdown SHA-256 is `84a1e0f87540d0e424aea918cef4af02c8bd9e9a4666c45d34d4445c01576fed`. Native hardware WebGPU in that audit was `unknown`. The later Windows Brave v4 receipt records native device-loss recovery with an isolated profile. Both the Windows and observed macOS browser probes preserve blank device and description fields. Native qualification uses observed vendor and architecture, a real device, native pass evidence and separate graphics corroboration. A separate v4 BrowserStack receipt records three passes and one failure. These historical runs inform the v5 controls and qualification criteria.

## What changes

| Capability | Requirements | Observable result |
| --- | --- | --- |
| PBR materials and extensions | SWB5-001–012 | Typed glTF material records, deterministic GPU bytes, cache identity and malformed-input refusal |
| Lighting and shadow maps | SWB5-021–029 | Bounded light list and stable skinned and static shadow passes |
| IBL and PMREM environments | SWB5-041–048 | Verified RGBE import, diffuse irradiance, filtered specular mips and analytic fallback |
| HDR post processing and look development | SWB5-061–072 | Resource-safe linear HDR graph, display output and paired Blender shade comparison |
| Native WebGPU hardware pipeline | SWB5-081–088 | Native adapter and pipeline evidence, fresh-canvas fallback after real device loss |
| BrowserStack cross OS GPU matrix | SWB5-101–106 | Environment-injected sessions with an exact outcome for every planned desktop and real-device row |
| Render contracts and release gates | SWB5-121–127 | WGSL and GLSL ABI parity, semantic startup, accessible fallback, loader size and isolated proof registration |

## Carry-forward contracts

- Keep the v4 active tuple of scene revision, artifact digest, clip and rational sample time. Retain ticket and generation checks, immutable staged bytes, a single publication CAS authority and monotonic rollback.
- Keep semantic SSR and readable evidence in both Astral Midnight and Celestial Vellum. Preserve strict CSP, reduced-motion Step mode, the v4 contrast and hit-target floors, and focus through loss and recovery.
- Keep the order WebGPU → WebGL2 → static checkpoint. Preserve the preferred renderer when it is available. A backend change retains the snapshot and selects resources owned by the new generation.
- Keep the initial loader at or below 16,384 B per flavor at Brotli q11/w22. Allocate shaders, PMREM work and optional post-processing only when the current scene requires them.
- Keep the pinned Blender 5.3.0 fixture, namespace and publication controls and the existing v4 round-trip pose and silhouette checks. Treat the separate Blender 5.2 LTS profile according to its own evidence.

## Reference map

The inventory `repos/THREEJS-MANIFEST.json` records 32 non-shallow repositories. Its SHA-256 is `124da02cd1c1653f5e0a60c08d2856869a143ef188e0304a99ea0c5e8312a722`. The selected core reference is `mrdoob/three.js@fd2bd09ef84abb6c80d825066d193812aed1e1e4`.

| Contract | Pinned source or observed project boundary |
| --- | --- |
| Render device and shader separation | Core `src/renderers/webgpu/WebGPURenderer.js`, `WebGPUBackend.js`, `src/renderers/webgl-fallback/WebGLBackend.js` and the TSL node and builder sources. The live Graphify graph resolves the v4 staging and WebGL2 upload boundary. |
| glTF and physical materials | Core `examples/jsm/loaders/GLTFLoader.js`, `src/materials/MeshPhysicalMaterial.js`, `src/nodes/functions/PhysicalLightingModel.js` and `examples/jsm/libs/mikktspace.module.js`. Use Khronos channel, units, extension and default semantics. |
| Lighting, shadows and IBL | Core `src/nodes/lighting/LightUtils.js`, `examples/jsm/csm/CSM.js`, `examples/jsm/loaders/HDRLoader.js` and `src/renderers/common/extras/PMREMGenerator.js`. |
| Post and visual comparison | Core `examples/jsm/postprocessing/EffectComposer.js`, `OutputPass.js`, `examples/jsm/tsl/display/BloomNode.js`, `src/nodes/display/ToneMappingFunctions.js` and `mrdoob/glTF-Render-Fidelity-Generator@48cbfc50197f0b40f4820e6fd98c7c6fe213f846`. The live Dreamscape graph connects `stage:blender-job` to `stage:validated-glb`. |
| Asset transformation and fixtures | `threejs/test-models@aad036cbf26eb74ee71da0e697cc83fcf735e33f` and `donmccurdy/glTF-Transform@8e2a94a2616d293c4b503d0fb6a4b42e6ec7c62f` supplement fixture selection. A fixture enters the acceptance set with source, license, input hash and exact expected profile. |
| Cross-OS evidence | The v4 R4 audit and design principles remain the browser evidence contract. Public WebGPU and BrowserStack documentation guide the observation fields and requested platform capabilities. A requested capability does not establish the GPU that ran a case. |

## Scope boundaries

The release targets the stated glTF materials, real-time lighting and authored animation review. Path tracing, global illumination beyond the stated IBL, a general-purpose TSL graph editor and arbitrary Three.js API compatibility are out of scope. The runtime ships its own MoonBit data and shaders. The reference renderers and Blender are fixture oracles. Native and cloud qualification use recorded host or service results. The specification receipt covers document checks.

## Delivery

| Wave | Entry and exit |
| --- | --- |
| 0 · plan | Pin RC4 and the source requirements. Reserve disjoint write paths, baseline proofs, hardware targets and the external credential launcher contract. Record Tick 0 before dispatch. |
| 1 · interfaces | Start all ten interface tasks after G0. Freeze the renderer ABI, input profiles and capture plan. Deliver the callable policy kernels and their dual-prelude proofs. Measure the stub loader and root digest on both flavors. |
| 2 · rendering | Implement both shader backends and run the independent feature and regression checks in two parallel steps. Freeze the reference-derived lookdev envelopes and keep the v4 startup, publication and loader gates green. |
| 3 · evidence and merge | Run real device loss, record hardware and fallback outcomes, settle every cloud case and verify current-tree receipts. Run the four upstream MARS checks before a merge. |

See [design.md](design.md) for profiles, layouts and evidence definitions and [tasks.md](tasks.md) for the ten-worker plan.
