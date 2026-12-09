# Proposal: hearth-3d

## Why

Hearth, the MoonBit port of Bevy v0.20.1 (change `selune-bevy-port`), has phase-1 requirements HRT-001..HRT-068 for the host-free core only. Its phase plan put 3D (PBR, lights, glTF, post-processing, ray tracing) in phase 6 and allowed phase 6 to be declared out of scope. Wave 2 replaces that with a full-parity target: Hearth must show Bevy's public behaviour on both MoonBit targets, native and wasm-gc. This change states that behaviour for six crates in EARS form, traces every requirement to a Bevy file and line under `inputs/bevy-v0.20.1`, and maps every public item and every `#[test]` of those crates to a requirement.

Parity here means observable behaviour, not Rust names or API shape. Names may follow MoonBit idiom.

## Scope

Crates: `bevy_pbr`, `bevy_light`, `bevy_gltf`, `bevy_anti_alias`, `bevy_post_process`, `bevy_solari`. Coverage denominator: `run/coverage/<crate>.tsv` from `run/coordinator/coverage_index.py`, 1056 rows (1036 public items, 20 tests): bevy_pbr 614, bevy_light 130, bevy_gltf 58, bevy_anti_alias 56, bevy_post_process 77, bevy_solari 121. The mapping is in `coverage.tsv` (one row per source row).

## Capabilities

| Capability | Bevy crates | Requirements | Count |
| --- | --- | --- | --: |
| `light-components` (Light components) | bevy_light, bevy_pbr | HTD-001..HTD-014, HTD-167..HTD-169 | 17 |
| `light-shadows` (Shadows) | bevy_light, bevy_pbr | HTD-015..HTD-027, HTD-170..HTD-171 | 15 |
| `light-clustering` (Clustered lighting) | bevy_light, bevy_pbr | HTD-028..HTD-033, HTD-172..HTD-173 | 8 |
| `environment-lighting` (Environment lighting, probes, lightmaps and atmosphere) | bevy_light, bevy_pbr | HTD-034..HTD-047, HTD-164 | 15 |
| `pbr-materials` (PBR materials) | bevy_pbr | HTD-048..HTD-065 | 18 |
| `pbr-mesh-pipeline` (Mesh pipeline, skinning, morphs and wireframes) | bevy_pbr | HTD-066..HTD-079, HTD-165 | 15 |
| `pbr-prepass-deferred` (Prepass and deferred lighting) | bevy_pbr | HTD-080..HTD-083 | 4 |
| `pbr-effects` (Fog, volumetrics and screen-space effects) | bevy_pbr, bevy_light | HTD-084..HTD-093 | 10 |
| `pbr-meshlet` (Meshlets) | bevy_pbr | HTD-094..HTD-101, HTD-174..HTD-175 | 10 |
| `gltf-loader` (glTF loading) | bevy_gltf | HTD-102..HTD-122, HTD-166, HTD-176..HTD-177 | 24 |
| `anti-aliasing` (Anti-aliasing) | bevy_anti_alias | HTD-123..HTD-131 | 9 |
| `post-processing` (Post-processing) | bevy_post_process | HTD-132..HTD-149, HTD-178 | 19 |
| `solari` (Solari ray-traced lighting) | bevy_solari | HTD-150..HTD-163 | 14 |
| Total | | HTD-001..HTD-178 | 178 |

Coverage by mapped kind: 154 of the 178 requirements receive the 1056 rows; no row maps to an HRT id, to NOT-API or to an exception id (every item has behaviour on at least the native target, so each maps to the requirement that states it). 24 requirements state behaviour that no single public item carries (for example a fallback path, a warning or a WebGL2 limit) and receive no coverage row.

## Targets

- **wasm-gc**: rendering goes through the Jenevelle ABI v3 bridge (`selune.web.v3`), which exposes WebGL2 only (`docs/jenevelle-wasm-gc/WIRING-GAPS.md`, op table rows 6 and 19-69). Hearth on wasm-gc behaves as Bevy built with its `webgl` feature: one directional light with one cascade (HTD-023, HTD-015), uniform-buffer clustering (HTD-031), CPU clustering and CPU mesh building (HTD-032, HTD-076), uniform-buffer skinning (HTD-073), one texture per bloom mip (HTD-136). Per council ruling Q6c these limits are requirements keyed on the backend ("Where the render backend is WebGL2, ..."), matching Bevy's own webgl or device-limit gates: one directional light and one cascade (HTD-170, HTD-171), uniform-buffer and CPU clustering (HTD-031..HTD-033, HTD-173), uniform skinning and CPU mesh building (HTD-073, HTD-076), SSAO off below 5 storage textures (HTD-091), SSR off (HTD-092), TAA off (HTD-127, HTD-128), depth of field off (HTD-178). There is no blanket wasm-gc exception.
- **native**: every requirement applies. No native GPU host exists for MoonBit yet (bridge gap BG-15 in design.md).

Features that Bevy itself gates on compute shaders (GPU clustering, GPU preprocessing, SSAO, auto exposure, procedural atmosphere, environment map generation) are not exceptions: they can be built on wasm-gc by fragment-shader passes or by a WebGPU bridge family (BG-12). That choice is an owner decision recorded in design.md. Bevy itself marks several of these examples `wasm = false` in `Cargo.toml` (for example `auto_exposure` at :1341 and `ssao` at :1398, "Requires compute shaders, which are not supported by WebGL."; `anti_aliasing` at :1296, "TAA not supported by WebGL"; `wireframe` at :1683; `irradiance_volumes` at :1696; `ssr` at :4948; `depth_of_field` at :4994; `reflection_probes` at :4502; `clustered_decals` at :5436). This change still writes them as requirements on both targets, because the limit is in the bridge (ABI v3 is WebGL2 only) or in Bevy's WebGL2 backend, not in the host; the owner may convert any of them into an exception row.

## Parity exceptions

The owner delegated these decisions to the council of 2026-12-09 (`run/council/DECISIONS.md`); each row records its ruling. Merge and release stay with the owner.

| ID | Bevy file:line | Behaviour lost | Reason (measured host limit, source) | Proposed substitute | Owner sign-off |
| --- | --- | --- | --- | --- | --- |
| EXC-HTD-001 | `crates/bevy_solari/src/lib.rs:52` | Solari real-time lighting, path tracer, BLAS and TLAS builds and scene bindings on wasm-gc (HTD-153, HTD-154, HTD-156, HTD-158, HTD-163) | Solari requires `EXPERIMENTAL_RAY_QUERY` and binding arrays (`crates/bevy_solari/src/lib.rs:52-56`; shader `crates/bevy_solari/src/realtime/bindings.wesl:5` `enable wgpu_ray_query`), and Bevy marks its Solari examples `wasm = false` (`Cargo.toml:1580`, `Cargo.toml:1592`). WebGL2, the only API behind ABI v3, has no ray queries or compute (`WIRING-GAPS.md` op table, WebGL2 ops 19-69 only). WebGPU has no ray-query feature either: the `GPUFeatureName` enum of the W3C WebGPU Candidate Recommendation Draft of 16 November 2026 (https://www.w3.org/TR/webgpu/, section 3.6.1.1, fetched 2026-12-09) lists no ray tracing or acceleration-structure feature. | On wasm-gc, HTD-151 applies (warning naming the missing features, Solari systems unregistered); scenes fall back to rasterised PBR lighting with environment maps and light probes (HTD-034..HTD-047). | accepted by owner-delegated council ruling Q1/EXC-HTD-001 (2026-12-09, 3-0); native Solari stays required on capable devices |
| EXC-HTD-002 | `crates/bevy_anti_alias/src/dlss/mod.rs:5` | DLSS super resolution and ray reconstruction on wasm-gc (HTD-130) | Bevy: "Requires a NVIDIA RTX GPU, and the Windows/Linux Vulkan rendering backend. Does not work on other platforms." (`dlss/mod.rs:5`; feature `dlss` pulls `dlss_wgpu` 6.0.0 and `bevy_render/raw_vulkan_init`, `crates/bevy_anti_alias/Cargo.toml:16`). A browser page reaches neither Vulkan nor the NVIDIA NGX runtime: ABI v3 exposes WebGL2 only, and the WebGPU `GPUFeatureName` list cited for EXC-HTD-001 has no vendor upscaler feature. | On wasm-gc, HTD-131 applies (no DLSS pass); use contrast adaptive sharpening (HTD-129) with FXAA or SMAA (HTD-124..HTD-126); TAA (HTD-127) is off on the WebGL2 backend under Q6c. Native DLSS is an optional feature, off by default, with a user-supplied NGX SDK (Q6b, HTD-130). | accepted by owner-delegated council ruling Q1/EXC-HTD-002 (2026-12-09, 2-1; codex modify recorded) |
| EXC-HTD-003 | `crates/bevy_pbr/src/meshlet/mod.rs:121` | GPU meshlet culling, visibility-buffer rasterisation and meshlet buffers where the render backend is WebGL2 (HTD-098, HTD-099); narrowed by Q1/EXC-HTD-003: asset conversion and loading are not excepted | The meshlet renderer requires `TEXTURE_INT64_ATOMIC`, `TEXTURE_ATOMIC`, `SHADER_INT64` and `SUBGROUP` (`meshlet/mod.rs:121-126`). Bevy's own example metadata says "Requires compute shaders and WGPU extensions, not supported by WebGL nor WebGPU." (`Cargo.toml:1708-1709`). WebGL2 has no compute shaders, storage textures or 64-bit integers. Caveat for the owner: the WebGPU CRD of 16 November 2026 lists `atomic-vec2u-min-max` (same source as EXC-HTD-001), which might allow an emulation if BG-12 option (b) adds a WebGPU bridge; this exception then needs a re-check. | Where the device lacks the meshlet features (WebGL2), HTD-100 and HTD-101 apply as fixed by Q5e/Q6d/D14 (one error, meshlet systems unregistered, process keeps running) and HTD-174 holds: meshlet asset conversion and load (HTD-094..HTD-097) still run and Mesh3d entities render through the standard mesh pipeline. Re-check if a WebGPU bridge is added. | modified by owner-delegated council ruling Q1/EXC-HTD-003 (2026-12-09, 3-0) |

Earlier Wave 1 choices (stubbed Skybox, lighting deferred to phase 6, "phase 6 may be out of scope") do not carry over: Skybox is HTD-036 and lighting is HTD-001..HTD-047.

## Non-goals

- No implementation code. `libs/hearth` gets only the ledger `obligations_3d.mars`.
- No edit to the frozen Wave 1 change, the wiring spec, `libs/hearth/obligations.mars` or `docs/`.
- Render graph, camera, mesh, image, shader and material-trait crates (`bevy_render`, `bevy_core_pipeline`, `bevy_camera`, `bevy_mesh`, `bevy_image`, `bevy_shader`, `bevy_material`) belong to other Wave 2 cells; requirements here name their behaviour only where these six crates depend on it.

## Milestones

1. This change lints with 0 defects and a requirement count equal to the manifest length, `drwatt validate` accepts it, `libs/hearth/obligations_3d.mars` passes `mars check`, and `checks/coverage_check.mjs` reports 0 unmapped rows.
2. The owner signs or rejects EXC-HTD-001..003 and rules on BG-12 (fragment emulation or WebGPU bridge) and BG-15 (native GPU host).
3. Implementation wave: one native test per requirement behind `checks/requirement`, then the wasm-gc frame-loop tests once the wiring track lands.
