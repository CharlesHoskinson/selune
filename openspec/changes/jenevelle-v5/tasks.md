# Jenevelle v5 implementation tasks

## Wave 0

- [x] G0 Pin the clean RC4 base, this change's manifests, requirement count, fixture sources and toolchains. Record disk and memory admission and the upstream proof pin. Select the provider tuples, approved native target and external credential launcher contract.
- [x] G0 Entry gate Publish the typed coordinator plan with the grants and dependency IDs below. Verify leases, arm the read-only Warden at Tick 0 and attach its receipt. Run the brief and gameplan linters, native coordinator audit and Warden tick before dispatch.

Grants are relative to the future implementation checkout. A path ending in a slash grants the directory and its descendants. A file grant covers that file only. Freeze the v1–v4 ledgers and held-out suites. Preserve inherited package paths except for the specific v5 integration and proof-audit file grants below. The coordinator updates task checkboxes and holds the plan and Warden records outside the product grants. Workers send receipt paths and leave the checkboxes to the coordinator. Run implementation workers under the pinned fleet worker profile and load tokenoptimizer, MoonBit and the host disk skill. Cap heavy verification at 6 GiB memory and 2 GiB swap on the audit host. Formal workers load the relevant Quint, Lean, Veil and formal-swarm guidance.

| Owner | Scope | Exclusive paths |
| --- | --- | --- |
| N01 | Material IR and glTF | `libs/jenevelle/v5_material/`, `tools/jenevelle-v5-qa/material/`, `openspec/changes/jenevelle-v5/checks/acceptance/pbr-materials-and-extensions`, `receipts/jenevelle-v5/n01/` |
| N02 | Shader ABI and parity | `libs/jenevelle/v5_shader/`, `tools/jenevelle-v5-qa/shader/`, `receipts/jenevelle-v5/n02/` |
| N03 | Lights and shadows | `libs/jenevelle/v5_lighting/`, `tools/jenevelle-v5-qa/lighting/`, `openspec/changes/jenevelle-v5/checks/acceptance/lighting-and-shadow-maps`, `receipts/jenevelle-v5/n03/` |
| N04 | IBL and PMREM | `libs/jenevelle/v5_ibl/`, `tools/jenevelle-v5-qa/ibl/`, `openspec/changes/jenevelle-v5/checks/acceptance/ibl-and-pmrem-environments`, `receipts/jenevelle-v5/n04/` |
| N05 | HDR post graph | `libs/jenevelle/v5_postfx/`, `tools/jenevelle-v5-qa/postfx/`, `openspec/changes/jenevelle-v5/checks/acceptance/hdr-post-processing-and-lookdev`, `receipts/jenevelle-v5/n05/` |
| N06 | Blender and lookdev metrics | `libs/jenevelle/v5_lookdev/`, `tools/jenevelle-v5-lookdev/`, `receipts/jenevelle-v5/n06/` |
| N07 | Native WebGPU and recovery | `libs/jenevelle/v5_webgpu_hw/`, `tools/jenevelle-v5-hardware/`, `openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline`, `receipts/jenevelle-v5/n07/` |
| N08 | BrowserStack execution | `tools/jenevelle-v5-browserstack/`, `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix`, `receipts/jenevelle-v5/n08/` |
| N09 | Proofs and merge pins | `libs/jenevelle/v5_proofs/`, `spec/jenevelle_v5/`, `spec/JenevelleV5Kernels.lean`, `spec/JenevelleProofAudit.lean`, `spec/ProofAudit.lean`, `spec/lakefile.toml`, `openspec/changes/jenevelle-v5/obligations_v5.mars`, `tools/jenevelle-v5-qa/proofs/`, `receipts/jenevelle-v5/n09/`, `spec/lake-manifest.json` |
| N10 | Integration, semantic shell and release | `libs/jenevelle/v5_render/`, `libs/jenevelle/v5_browser/`, `tools/jenevelle-v5-qa/integration/`, `openspec/changes/jenevelle-v5/checks/requirement`, `openspec/changes/jenevelle-v5/checks/acceptance/render-contracts-and-release`, `receipts/jenevelle-v5/n10/`, `libs/jenevelle/moon.mod`, `tools/jenevelle-v5-qa/browser-harness.mjs`, `tools/jenevelle-v5-qa/server.mjs`, `tools/jenevelle-v5-qa/package.json`, `tools/jenevelle-v5-qa/package-lock.json`, `tools/jenevelle-v5-qa/loader-budget.mjs` |
| Coordinator | Task checkboxes and current-tree status | `openspec/changes/jenevelle-v5/tasks.md` |

N10-A delivers the shared QA root harness, server, package manifest, lockfile and loader budget check. Other workers import the same harness read-only and use its single browser tooling install. N01 owns the material entry point and dispatches SWB5-004 to N10 and SWB5-009, 011 and 012 to N02. N05 owns the post and lookdev entry point and calls N06's comparator for SWB5-068–071. N10 owns the release entry point and calls N02's ABI checks for SWB5-121 and 122 and N09's merge check for SWB5-126. Run each executable check as `bash checks/requirement CAPABILITY SWB5-NNN`. The runner executes that requirement's positive and negative scenarios and reports an exact verdict and a current-tree receipt.

## Wave entries and dependencies

All ten interface tasks start after G0 with the design and source pins as input. Use the declared dependencies and disjoint grants to start subsequent work. N10-A publishes the shared harness as soon as its checked artifacts are ready. The Wave 1 loader stub gate measures both flavors before integration. The Wave 2 implementation step consumes frozen interfaces, and the following step runs feature-specific controls against completed implementation outputs. Transfer profiles and ABI descriptors by digest. Maintain the five-minute heartbeat. Review a worker stalled for 30 minutes.

| Wave | Task | Owner | Depends on | Output |
| --- | --- | --- | --- | --- |
| 1 | N01-A | N01 | G0 | Freeze typed material semantics and glTF fixture input schema |
| 1 | N02-A | N02 | G0 | Freeze the design ABI, UV group and binding, texture and sampler budget table and vectors |
| 1 | N03-A | N03 | G0 | Freeze the light and shadow profile, projection cases and per-format bias controls |
| 1 | N04-A | N04 | G0 | Freeze RGBE and half-float clamp fixtures and environment bake identity |
| 1 | N05-A | N05 | G0 | Freeze the typed pass graph and the MSAA, foreground and SSAO edge fixture |
| 1 | N06-A | N06 | G0 | Pin reference capture inputs, exact six-pair procedure, fault T0 and fixed magnitudes |
| 1 | N07-A | N07 | G0 | Pin native/loss adapters, qualification contract and graphics corroboration schema |
| 1 | N08-A | N08 | G0 | Define the environment-only launcher and row-settlement seam and resolve requested cloud tuples |
| 1 | N09-A | N09 | G0 | Deliver Quint sources and exact mutants plus callable v5_proofs kernels with positive and drop cases and both prelude receipts |
| 1 | N10-A | N10 | G0 | Own moon.mod and shared root harness/package/lockfile. Build and measure the one-root-digest and trigger stub at q11/w22 on both flavors |
| 2 | N01-B | N01 | N01-A, N02-A | Implement the material decoder, extension refusal and typed variants against the frozen ABI |
| 2 | N02-B | N02 | N02-A, N09-A | Implement ABI packing, binding cache and dual shader variants by calling the delivered kernels |
| 2 | N03-B | N03 | N03-A, N02-A, N09-A | Implement current-pose lighting, cascade, point and spot plans with the delivered admission kernels |
| 2 | N04-B | N04 | N04-A, N02-A, N09-A | Implement RGBE, counted clamp, PMREM, diffuse and LUT with the delivered bound and generation kernels |
| 2 | N05-B | N05 | N05-A, N02-A, N09-A | Implement HDR passes, separate SSAO replay and two MSAA color resolves with the delivered graph kernels |
| 2 | N06-B | N06 | N06-A, N01-A, N03-A, N04-A, N05-A, N09-A | Apply frozen schema digests as a profile amendment, then freeze reference captures/thresholds and implement the exact comparator |
| 2 | N07-B | N07 | N07-A, N02-A, N09-A | Implement native submission, qualified shader evidence and recovery with the delivered generation and slice kernels |
| 2 | N08-B | N08 | N08-A | Implement the cloud runner, local sentinel, launcher and missing-environment controls with no provider session |
| 2 | N09-B | N09 | N09-A, N02-A | Check delivered kernel proofs against the frozen ABI bounds, prepare dedicated Lean audit and keep shared upstream pins |
| 2 | N10-B | N10 | N10-A, N02-A, N09-A | Implement the shell, renderer orchestration and shared acceptance wiring against the frozen contract fixtures |
| 2 | N01-B2 | N01 | N01-B, N02-B | Run glTF extension and refusal fixtures with produced shaders and wire coverage/unlit delegation |
| 2 | N02-B2 | N02 | N02-B, N01-B, N03-B, N04-B, N05-B | Verify actual GPU ABI sentinels, mixed unit packing and independent Z/V parity mutants |
| 2 | N03-B2 | N03 | N03-B, N02-B | Run every depth-format bias control and compare dynamic skinned and static shadow masks |
| 2 | N04-B2 | N04 | N04-B, N02-B, N10-B | Run PMREM orientation, clamp count, cache identity, capacity and deferred digest controls |
| 2 | N05-B2 | N05 | N05-B, N02-B, N03-B, N04-B, N06-B | Capture per-pass silhouette and post parity results and wire lookdev comparator receipts |
| 2 | N06-B2 | N06 | N06-B, N02-B, N05-B | Replay frozen reference pairs, declared single faults and comparator rejection controls |
| 2 | N07-B2 | N07 | N07-B, N02-B, N10-B | Run startup and stale-generation controls and validate all raw adapter and graphics fields without earning native credit |
| 2 | N08-B2 | N08 | N08-B, N10-B | Run WebDriver protocol and local WebKit CSP fixtures, output redaction, row completeness and teardown controls |
| 2 | N09-B2 | N09 | N09-B, N02-B, N03-B, N04-B, N05-B, N07-B, N06-B, N10-B | Bind the Veil proofs to exact per-requirement invariants and verify that production calls the pinned proved kernel symbols |
| 2 | N10-B2 | N10 | N01-B, N02-B, N03-B, N04-B, N05-B, N06-B, N07-B, N08-B, N09-B, N10-B | Assemble the real candidate, compare live closure and accessibility and run integrated local carry-forward cases |
| 3 | N06-C | N06 | N06-B2, N10-B2 | Run full lookdev and the held RC4 round-trip case on the candidate |
| 3 | N07-C | N07 | N07-B2, N10-B2 | Run the approved native GPU case and actual device destruction and recovery |
| 3 | N08-C | N08 | N08-B2, N10-B2 | Run desktop and real device cases through the external credential launcher and settle every row |
| 3 | N09-C | N09 | N09-B2, N10-B2 | Run fresh audits on the actual candidate and verify the four upstream MARS gates |
| 3 | N10-C | N10 | N01-B2, N02-B2, N03-B2, N04-B2, N05-B2, N06-C, N07-C, N08-C, N09-C | Pin final receipts, v4 carry-forward, v5 acceptance and independent audit handoff |

### Level-by-level eligibility simulation

Start with G0 complete. At each level run every dependency-ready task with a distinct owner, then mark the whole level complete. Count idle seats as ten minus distinct eligible owners. This synchronous simulation measures dependency width.

| Level | Wave | Eligible work | Workers eligible | Workers idle |
| --- | --- | --- | ---: | ---: |
| 1 | 1 | N01-A through N10-A | 10 | 0 |
| 2 | 2 | N01-B through N10-B | 10 | 0 |
| 3 | 2 | N01-B2 through N10-B2 | 10 | 0 |
| 4 | 3 | N06-C, N07-C, N08-C, N09-C | 4 | 6 |
| 5 | 3 | N10-C | 1 | 9 |

All ten workers have eligible Wave 1 work immediately after G0. Maximum modeled idle seats through Wave 2 is zero. Wave 3 concentrates external evidence and the final integration gate. Release grants after a worker completes its last task.

- [x] Wave 1 exit Confirm every interface, disjoint grant and negative-control fixture. Verify the N09-A imported kernel artifacts and both prelude results. Require N10-A's measured RC4 roots, stub closure bytes and delta for each flavor at Brotli q11/w22. Run Warden on the current plan.
- [x] Wave 2 exit Confirm both shader backends through all admitted profiles and independent texture budget, coordinate, resolve, CSP and clamp controls. Freeze the lookdev profiles. Run the targeted MoonBit tests, both preludes, strict mutants and fresh MARS checks.
- [ ] Wave 3 exit Verify observed native and cloud provenance, v4 carry-forward acceptance, the isolated Jenevelle proof audit and the four upstream ledgers. Run the production-path bug-hunt before freeze. Hand the exact tree and current receipts to the independent auditor.

## Requirement acceptance ownership

Owners submit the exact result and artifact receipts. The coordinator checks each item against the current tree and its required negative control.

### N01

- [x] N01 [SWB5-001](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-001-metallic-roughness-material) When a glTF metallic roughness material is decoded, the Jenevelle material decoder shall construct the linear material record specified by the glTF profile.
- [x] N01 [SWB5-002](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-002-normal-map-tangent-basis) When a primitive uses a normal map, the Jenevelle material compiler shall construct the profiled tangent basis for that primitive.
- [x] N01 [SWB5-003](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-003-material-texture-coordinates) When a material uses KHR_texture_transform, the Jenevelle material compiler shall resolve the effective coordinates for each texture slot.
- [x] N01 [SWB5-005](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-005-clearcoat-lobe) When a material declares KHR_materials_clearcoat, the Jenevelle material compiler shall encode the profiled clearcoat lobe.
- [x] N01 [SWB5-006](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-006-transmission-volume-and-ior) When a material declares transmission, volume or IOR, the Jenevelle material compiler shall encode the profiled dielectric transport inputs.
- [x] N01 [SWB5-007](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-007-specular-and-sheen-lobes) When a material declares KHR_materials_specular or KHR_materials_sheen, the Jenevelle material compiler shall encode the profiled lobe inputs.
- [x] N01 [SWB5-008](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-008-emissive-strength) When a material declares KHR_materials_emissive_strength, the Jenevelle material compiler shall encode emissive intensity in scene-linear units.
- [x] N01 [SWB5-010](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-010-malformed-material-refusal) If a material references malformed fields or an unsupported required extension, then the Jenevelle material decoder shall refuse material admission.

### N02

- [x] N02 [SWB5-009](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-009-unlit-material) When a material declares KHR_materials_unlit, the Jenevelle renderer shall shade its base color through the unlit path.
- [x] N02 [SWB5-011](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-011-canonical-material-bytes) When a validated material is compiled, the Jenevelle material packer shall emit the canonical binary material layout.
- [x] N02 [SWB5-012](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-012-material-binding-cache-identity) When a material binding is requested, the Jenevelle binding cache shall resolve the entry for the full material binding key.
- [x] N02 [SWB5-121](specs/render-contracts-and-release/spec.md#requirement-swb5-121-renderer-abi-layout-compatibility) When a shader variant is linked, the Jenevelle renderer shall admit only the profiled ABI layout.
- [x] N02 [SWB5-122](specs/render-contracts-and-release/spec.md#requirement-swb5-122-renderer-backend-parity) When a fixture is designated for backend parity, the Jenevelle parity verifier shall compare the matched WGSL and GLSL outputs.

### N03

- [x] N03 [SWB5-021](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-021-punctual-light-evaluation) When directional point or spot lights are visible, the Jenevelle light evaluator shall compute their profiled linear irradiance.
- [x] N03 [SWB5-022](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-022-hemisphere-and-ambient-fill) While an ambient or hemisphere light is active, the Jenevelle light evaluator shall compute the configured diffuse fill.
- [x] N03 [SWB5-023](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-023-bounded-light-selection) When the light planner receives a list above the active resource limit, the Jenevelle light planner shall select the deterministic bounded light list.
- [x] N03 [SWB5-024](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-024-per-frame-shadow-casters) When a shadow map is rendered, the Jenevelle shadow planner shall submit the profiled caster set for the current pose.
- [x] N03 [SWB5-025](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-025-cascaded-shadow-fitting) When the active camera changes, the Jenevelle shadow planner shall fit the configured directional cascades to its current frustum.
- [x] N03 [SWB5-026](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-026-shadow-filtering-and-bias) When a shadowed surface is sampled, the Jenevelle shadow evaluator shall apply the profiled PCF and slope bias rule.
- [x] N03 [SWB5-027](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-027-shadow-resource-capability-gate) If a shadow allocation exceeds the active backend resource profile, then the Jenevelle shadow planner shall refuse that shadow allocation.
- [x] N03 [SWB5-028](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-028-shadow-pass-order) When the shadow planner schedules a frame, the Jenevelle pass planner shall emit shadow passes in stable dependency order.
- [x] N03 [SWB5-029](specs/lighting-and-shadow-maps/spec.md#requirement-swb5-029-punctual-shadow-projections) When a point or spot light casts a shadow, the Jenevelle shadow renderer shall use the profiled light projection.

### N04

- [x] N04 [SWB5-041](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-041-radiance-rgbe-decoding) When an HDR environment is decoded, the Jenevelle environment decoder shall emit the profiled scene-linear equirectangular pixels.
- [x] N04 [SWB5-042](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-042-diffuse-environment-irradiance) When an admitted HDR environment is convolved, the Jenevelle irradiance pipeline shall produce the profiled diffuse irradiance map.
- [x] N04 [SWB5-043](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-043-specular-environment-prefilter) When an HDR environment is prefiltered, the Jenevelle PMREM pipeline shall produce its profiled GGX roughness mip sequence.
- [x] N04 [SWB5-044](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-044-split-sum-brdf-lookup) When an IBL shader evaluates the specular environment lobe, the Jenevelle IBL shader shall apply the profiled split sum BRDF lookup.
- [x] N04 [SWB5-045](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-045-environment-generation-identity) When an environment bake completes, the Jenevelle environment cache shall publish one complete bake matching the active generation identity.
- [x] N04 [SWB5-046](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-046-analytic-environment-fallback) If the active scene has no admitted HDR environment, then the Jenevelle IBL renderer shall select the profiled analytic hemisphere environment.
- [x] N04 [SWB5-047](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-047-environment-resource-admission) If an environment bake exceeds the profiled memory budget, then the Jenevelle IBL planner shall refuse the bake request.
- [x] N04 [SWB5-048](specs/ibl-and-pmrem-environments/spec.md#requirement-swb5-048-environment-chunk-identity) When the first HDR environment is requested, the Jenevelle environment loader shall verify its deferred chunk identity before admitting the bake.

### N05

- [x] N05 [SWB5-061](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-061-hdr-target-capability-admission) When a render backend is selected, the Jenevelle post planner shall select a render target profile supported by the observed format capabilities.
- [x] N05 [SWB5-062](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-062-msaa-resolve-order) While HDR multisampling is enabled, the Jenevelle post planner shall resolve the multisampled color before post sampling.
- [x] N05 [SWB5-063](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-063-post-graph-resource-hazards) If a post graph contains an unresolved edge or a resource feedback hazard, then the Jenevelle post planner shall refuse the graph.
- [x] N05 [SWB5-064](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-064-linear-hdr-bloom) While bloom is enabled, the Jenevelle bloom pass shall filter profiled highlights in scene-linear HDR.
- [x] N05 [SWB5-065](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-065-tone-mapping-profiles) When a tone mapping operator is selected, the Jenevelle output pass shall apply the pinned transfer for that operator.
- [x] N05 [SWB5-066](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-066-output-color-encoding) When the final linear frame reaches the output pass, the Jenevelle output pass shall encode sRGB exactly once.
- [x] N05 [SWB5-067](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-067-optional-post-effect-degradation) Where SSAO or post anti-aliasing is configured, the Jenevelle post planner shall give each optional pass an explicit availability decision.
- [x] N05 [SWB5-072](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-072-post-frame-target-lifecycle) When the post graph changes size or device generation, the Jenevelle target pool shall publish a complete generation-compatible target set.

### N06

- [x] N06 [SWB5-068](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-068-shaded-capture-pairing) If two shaded captures differ in the declared capture identity, then the Jenevelle lookdev comparator shall refuse the pair.
- [x] N06 [SWB5-069](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-069-radiometric-and-perceptual-comparison) When a shaded capture pair is admitted, the Jenevelle lookdev comparator shall report the profiled radiometric and perceptual metrics.
- [x] N06 [SWB5-070](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-070-lookdev-envelope-freeze) When a lookdev acceptance profile is generated, the Jenevelle lookdev calibrator shall pin the reference-derived tolerance envelope before candidate comparison.
- [x] N06 [SWB5-071](specs/hdr-post-processing-and-lookdev/spec.md#requirement-swb5-071-runtime-round-trip-preservation) When the pinned v4 rig is rendered through the v5 lookdev path, the Jenevelle verifier shall preserve the v4 round trip acceptance results.

### N07

- [x] N07 [SWB5-081](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-081-hardware-evidence-classification) When a GPU run is classified, the Jenevelle hardware verifier shall record one evidence class from observed adapter and renderer data.
- [x] N07 [SWB5-082](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-082-native-shaded-gpu-execution) When a qualified hardware adapter is available, the Jenevelle hardware runner shall verify the native WGSL shaded pipeline.
- [x] N07 [SWB5-083](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-083-real-device-loss-recovery) When an active native GPUDevice is destroyed, the Jenevelle runtime shall recover the active snapshot through the profiled fallback chain.
- [x] N07 [SWB5-084](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-084-stale-gpu-resource-refusal) If a GPU resource belongs to an inactive device generation, then the Jenevelle submitter shall reject that resource.
- [x] N07 [SWB5-085](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-085-post-binding-startup-recovery) If WebGPU startup fails after binding the canvas, then the Jenevelle runtime shall attempt WebGL2 on a replacement canvas.
- [x] N07 [SWB5-086](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-086-isolated-windows-browser-run) When the Windows Brave hardware lane runs, the Jenevelle hardware runner shall use its disposable browser profile.
- [x] N07 [SWB5-087](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-087-native-run-evidence-binding) When a native render case settles, the Jenevelle hardware runner shall bind its receipt to the observed run identity.
- [x] N07 [SWB5-088](specs/native-webgpu-hardware-pipeline/spec.md#requirement-swb5-088-native-hardware-availability-reporting) If no eligible native GPU session can execute the case, then the Jenevelle hardware runner shall report an inconclusive native verdict.

### N08

- [x] N08 [SWB5-101](specs/browserstack-cross-os-gpu-matrix/spec.md#requirement-swb5-101-environment-injected-session-credentials) When BrowserStack automation starts, the Jenevelle cloud runner shall read BrowserStack session credentials exclusively from its injected process environment.
- [x] N08 [SWB5-102](specs/browserstack-cross-os-gpu-matrix/spec.md#requirement-swb5-102-missing-or-blocked-credential-environment-settlement) If the credential launcher exits unsuccessfully or a required credential environment value is missing or empty, then the Jenevelle cloud runner shall emit an unknown blocked outcome for every unstarted cloud case.
- [x] N08 [SWB5-103](specs/browserstack-cross-os-gpu-matrix/spec.md#requirement-swb5-103-required-cloud-target-records) When the BrowserStack matrix is planned, the Jenevelle cloud runner shall enumerate each required operating system browser and device case.
- [x] N08 [SWB5-104](specs/browserstack-cross-os-gpu-matrix/spec.md#requirement-swb5-104-cloud-execution-class-evidence) When a BrowserStack case finishes, the Jenevelle cloud runner shall classify its observed renderer evidence.
- [x] N08 [SWB5-105](specs/browserstack-cross-os-gpu-matrix/spec.md#requirement-swb5-105-cloud-pixel-and-timing-evidence) When a cloud case renders the pinned fixture, the Jenevelle cloud runner shall capture the profiled pixel and timing evidence.
- [x] N08 [SWB5-106](specs/browserstack-cross-os-gpu-matrix/spec.md#requirement-swb5-106-session-and-matrix-completeness) When a cloud matrix case cannot complete, the Jenevelle cloud runner shall record its exact terminal verdict.

### N09

- [x] N09 [SWB5-126](specs/render-contracts-and-release/spec.md#requirement-swb5-126-isolated-jenevelle-proof-audit) When Jenevelle proof registration is integrated, the Selune merge gate shall verify the four upstream ledgers with unchanged proof pins.

### N10

- [x] N10 [SWB5-004](specs/pbr-materials-and-extensions/spec.md#requirement-swb5-004-material-coverage-and-sidedness) When the render planner admits a primitive, the Jenevelle render planner shall assign the profiled coverage and depth policy.
- [x] N10 [SWB5-123](specs/render-contracts-and-release/spec.md#requirement-swb5-123-semantic-startup-order) When a viewport route first loads, the Jenevelle browser shell shall deliver the profiled semantic startup sequence.
- [x] N10 [SWB5-124](specs/render-contracts-and-release/spec.md#requirement-swb5-124-initial-brotli-loader-budget) When the initial loader closure is measured, the Jenevelle budget verifier shall enforce the 16384 byte Brotli limit.
- [x] N10 [SWB5-125](specs/render-contracts-and-release/spec.md#requirement-swb5-125-accessible-renderer-states) When renderer status or controls change, the Jenevelle browser shell shall preserve the v4 accessibility contract.
- [x] N10 [SWB5-127](specs/render-contracts-and-release/spec.md#requirement-swb5-127-evidence-tier-and-receipt-gate) When a v5 gate settles, the Jenevelle release verifier shall record the audited evidence tier and exact verdict for the candidate tree.
