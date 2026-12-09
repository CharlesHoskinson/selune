# Implementation tasks

## 0. Specification validation

- [x] 0.1 Validate `requirements.json` shape, EARS grammar, digests and OpenSpec anchors via `drwatt validate` (`Validated 90 requirements.`, exit 0) and `drwatt ears --strict` (`90 requirements, 0 with defects (0 defects, 0 warnings)`, exit 0; `drwatt 0.3.0` rev `852be898`).
- [x] 0.2 Lint all ten `specs/*/spec.md` files via `ears_lint.py --openspec --require-ids --strict` (10 files x 9 = 90 requirements, 0 defects, 0 warnings, exit 0) and `ears_lint.py --manifest --drwatt --strict requirements.json` (90 requirements, 0 defects, 0 warnings, exit 0).
- [x] 0.3 Verify MARS 1.0 digest synchronization and 100% requirement coverage via `./bin/selune mars check openspec/changes/jenevelle-v6-threejs-parity/obligations_v6.mars --fresh` (`OK module=JenevelleV6ThreeJSParity rows=93 diagnostics=0 stale_sources=0`, `mars1 1.0.0`, exit 0). Acceptance `check` commands stay `NEEDS-RUN` until implementation waves land.

## 1. Scene graph math and per-view culling

- [ ] 1.1 [SWB6-001](specs/scene-math-and-culling/spec.md#requirement-swb6-001-atomic-graph-edit-rejection) Atomic graph edit rejection (MUST, ceiling L3m). Implement and run acceptance and negative controls.
- [ ] 1.2 [SWB6-002](specs/scene-math-and-culling/spec.md#requirement-swb6-002-dirty-subtree-matrix-recomputation) Dirty subtree matrix recomputation (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 1.3 [SWB6-003](specs/scene-math-and-culling/spec.md#requirement-swb6-003-backend-clip-depth-projection) Backend clip depth projection (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 1.4 [SWB6-004](specs/scene-math-and-culling/spec.md#requirement-swb6-004-per-view-frustum-culling) Per view frustum culling (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 1.5 [SWB6-005](specs/scene-math-and-culling/spec.md#requirement-swb6-005-layer-filtered-world-raycaster) Layer filtered world raycaster (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 1.6 [SWB6-006](specs/scene-math-and-culling/spec.md#requirement-swb6-006-dynamic-bvh-raycast-equivalence) Dynamic BVH raycast equivalence (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 1.7 [SWB6-007](specs/scene-math-and-culling/spec.md#requirement-swb6-007-distance-and-mask-lod-selection) Distance and mask LOD selection (MUST, ceiling L1). Implement and run acceptance and negative controls.
- [ ] 1.8 [SWB6-008](specs/scene-math-and-culling/spec.md#requirement-swb6-008-deterministic-rational-frame-time) Deterministic rational frame time (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 1.9 [SWB6-009](specs/scene-math-and-culling/spec.md#requirement-swb6-009-deterministic-draw-sorting-and-state-cache) Deterministic draw sorting and state cache (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 2. Geometry instancing and wide lines

- [ ] 2.1 [SWB6-010](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-010-checked-interleaved-vertex-layouts) Checked interleaved vertex layouts (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 2.2 [SWB6-011](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-011-instanced-mesh-constant-draw-count) Instanced mesh constant draw count (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 2.3 [SWB6-012](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-012-per-instance-color-and-transform-attributes) Per instance color and transform attributes (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 2.4 [SWB6-013](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-013-batched-mesh-multi-draw-index-ranges) Batched mesh multi draw index ranges (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 2.5 [SWB6-014](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-014-indexed-procedural-primitive-generation) Indexed procedural primitive generation (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 2.6 [SWB6-015](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-015-finite-curve-and-tube-frame-generation) Finite curve and tube frame generation (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 2.7 [SWB6-016](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-016-device-pixel-aware-wide-lines) Device pixel aware wide lines (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 2.8 [SWB6-017](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-017-crease-angle-edge-geometry-extraction) Crease angle edge geometry extraction (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 2.9 [SWB6-018](specs/geometry-instancing-and-lines/spec.md#requirement-swb6-018-cross-pass-instanced-geometry-coherence) Cross pass instanced geometry coherence (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 3. PBR materials and texture pipeline

- [ ] 3.1 [SWB6-019](specs/materials-pbr-and-textures/spec.md#requirement-swb6-019-material-extension-refusal-isolation) Material extension refusal isolation (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 3.2 [SWB6-020](specs/materials-pbr-and-textures/spec.md#requirement-swb6-020-per-slot-uv-set-and-affine-transform) Per slot UV set and affine transform (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 3.3 [SWB6-021](specs/materials-pbr-and-textures/spec.md#requirement-swb6-021-fragment-and-vertex-texture-unit-budget) Fragment and vertex texture unit budget (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 3.4 [SWB6-022](specs/materials-pbr-and-textures/spec.md#requirement-swb6-022-unlit-material-light-independence) Unlit material light independence (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 3.5 [SWB6-023](specs/materials-pbr-and-textures/spec.md#requirement-swb6-023-sheen-and-dielectric-specular-lobes) Sheen and dielectric specular lobes (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 3.6 [SWB6-024](specs/materials-pbr-and-textures/spec.md#requirement-swb6-024-independent-clearcoat-roughness-and-normal-maps) Independent clearcoat roughness and normal maps (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 3.7 [SWB6-025](specs/materials-pbr-and-textures/spec.md#requirement-swb6-025-production-pbr-brdf-and-multiscatter-ibl-parity) Production PBR BRDF and multiscatter IBL parity (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 3.8 [SWB6-026](specs/materials-pbr-and-textures/spec.md#requirement-swb6-026-transmission-refraction-smoothness-and-attenuation) Transmission refraction smoothness and attenuation (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 3.9 [SWB6-027](specs/materials-pbr-and-textures/spec.md#requirement-swb6-027-linear-texture-decode-and-single-display-encode) Linear texture decode and single display encode (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 4. Runtime ABI WebGPU backend and provenance

- [ ] 4.1 [SWB6-028](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-028-atomic-frame-envelope-pre-gpu-rejection) Atomic frame envelope pre GPU rejection (MUST, ceiling L3m). Implement and run acceptance and negative controls.
- [ ] 4.2 [SWB6-029](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-029-single-crossing-batched-frame-submission) Single crossing batched frame submission (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 4.3 [SWB6-030](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-030-retained-device-webgpu-frame-execution) Retained device WebGPU frame execution (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 4.4 [SWB6-031](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-031-qualified-backend-fallback-selection) Qualified backend fallback selection (MUST, ceiling L1). Implement and run acceptance and negative controls.
- [ ] 4.5 [SWB6-032](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-032-device-and-context-loss-recovery) Device and context loss recovery (MUST, ceiling L1). Implement and run acceptance and negative controls.
- [ ] 4.6 [SWB6-033](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-033-tested-render-target-format-and-sample-negotiation) Tested render target format and sample negotiation (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 4.7 [SWB6-034](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-034-cross-backend-uniform-abi-layout-parity) Cross backend uniform ABI layout parity (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 4.8 [SWB6-035](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-035-tracked-runtime-provenance-and-hardware-receipts) Tracked runtime provenance and hardware receipts (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 4.9 [SWB6-036](specs/renderer-abi-webgpu-and-provenance/spec.md#requirement-swb6-036-like-for-like-reference-comparison-and-gpu-dispose-hygiene) Like for like reference comparison and GPU dispose hygiene (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 5. Shaders typed node IR and compute

- [ ] 5.1 [SWB6-037](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-037-emitted-shader-digest-identity-and-stub-rejection) Emitted shader digest identity and stub rejection (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 5.2 [SWB6-038](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-038-typed-shader-node-graph-validation) Typed shader node graph validation (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 5.3 [SWB6-039](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-039-dual-wgsl-and-glsl-portable-lowering) Dual WGSL and GLSL portable lowering (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 5.4 [SWB6-040](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-040-typed-material-and-post-slot-hooks) Typed material and post slot hooks (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 5.5 [SWB6-041](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-041-shader-functions-branches-and-bounded-loops) Shader functions branches and bounded loops (SHOULD, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 5.6 [SWB6-042](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-042-structural-pipeline-variant-cache-identity) Structural pipeline variant cache identity (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 5.7 [SWB6-043](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-043-non-blocking-parallel-shader-compilation) Non blocking parallel shader compilation (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 5.8 [SWB6-044](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-044-webgpu-compute-dispatch-and-workgroup-synchronization) WebGPU compute dispatch and workgroup synchronization (SHOULD, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 5.9 [SWB6-045](specs/shaders-node-ir-and-compute/spec.md#requirement-swb6-045-portable-webgl2-ping-pong-compute-subset) Portable WebGL2 ping pong compute subset (SHOULD, ceiling L0). Implement and run acceptance and negative controls.

## 6. Lighting shadow arrays and IBL

- [ ] 6.1 [SWB6-046](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-046-deterministic-bounded-light-selection) Deterministic bounded light selection (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 6.2 [SWB6-047](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-047-canonical-multi-type-light-execution-and-unknown-refusal) Canonical multi type light execution and unknown refusal (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 6.3 [SWB6-048](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-048-point-light-inverse-square-falloff-parity) Point light inverse square falloff parity (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 6.4 [SWB6-049](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-049-rectangular-area-light-ltc-shading) Rectangular area light LTC shading (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 6.5 [SWB6-050](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-050-directional-cascaded-shadow-map-splits) Directional cascaded shadow map splits (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 6.6 [SWB6-051](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-051-layered-spot-shadow-projection) Layered spot shadow projection (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 6.7 [SWB6-052](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-052-six-face-point-shadow-occlusion) Six face point shadow occlusion (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 6.8 [SWB6-053](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-053-deterministic-shadow-layer-budget-degradation) Deterministic shadow layer budget degradation (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 6.9 [SWB6-054](specs/lighting-shadows-and-ibl/spec.md#requirement-swb6-054-rotated-ibl-irradiance-specular-and-skybox-background) Rotated IBL irradiance specular and skybox background (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 7. Post-processing graph anti-aliasing and temporal

- [ ] 7.1 [SWB6-055](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-055-composable-post-graph-dependency-admission) Composable post graph dependency admission (MUST, ceiling L3m). Implement and run acceptance and negative controls.
- [ ] 7.2 [SWB6-056](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-056-selective-hdr-bloom-and-ldr-fallback-refusal) Selective HDR bloom and LDR fallback refusal (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 7.3 [SWB6-057](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-057-three-pass-smaa-edge-blend-execution) Three pass SMAA edge blend execution (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 7.4 [SWB6-058](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-058-temporal-velocity-reprojection-and-disocclusion-rejection) Temporal velocity reprojection and disocclusion rejection (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 7.5 [SWB6-059](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-059-screen-space-reflections-with-planar-fallback) Screen space reflections with planar fallback (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 7.6 [SWB6-060](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-060-depth-of-field-circle-of-confusion-profile) Depth of field circle of confusion profile (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 7.7 [SWB6-061](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-061-stable-id-silhouette-outline-pass) Stable ID silhouette outline pass (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 7.8 [SWB6-062](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-062-three-dimensional-color-grading-lut-pass) Three dimensional color grading LUT pass (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 7.9 [SWB6-063](specs/postfx-graph-aa-and-temporal/spec.md#requirement-swb6-063-post-pass-hdr-ordering-and-jitter-coherence) Post pass HDR ordering and jitter coherence (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 8. Animation GPU skinning morph targets and spatial audio

- [ ] 8.1 [SWB6-064](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-064-rational-tick-gltf-clip-trs-sampling) Rational tick glTF clip TRS sampling (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 8.2 [SWB6-065](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-065-animation-mixer-loop-seek-and-crossfade-blending) Animation mixer loop seek and crossfade blending (MUST, ceiling L1). Implement and run acceptance and negative controls.
- [ ] 8.3 [SWB6-066](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-066-full-capacity-gpu-joint-palette-skinning) Full capacity GPU joint palette skinning (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 8.4 [SWB6-067](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-067-inverse-transpose-normal-skinning-under-nonuniform-scale) Inverse transpose normal skinning under nonuniform scale (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 8.5 [SWB6-068](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-068-pre-skinning-gpu-morph-target-deformation) Pre skinning GPU morph target deformation (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 8.6 [SWB6-069](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-069-cross-pass-posed-bounds-and-deformation-coherence) Cross pass posed bounds and deformation coherence (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 8.7 [SWB6-070](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-070-user-activation-audio-lifecycle-and-voice-headroom) User activation audio lifecycle and voice headroom (MUST, ceiling L1). Implement and run acceptance and negative controls.
- [ ] 8.8 [SWB6-071](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-071-scene-bound-hrtf-spatial-audio-emitter-tracking) Scene bound HRTF spatial audio emitter tracking (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 8.9 [SWB6-072](specs/animation-skinning-morphs-and-audio/spec.md#requirement-swb6-072-calibration-audio-fft-and-time-domain-inspection) Calibration audio FFT and time domain inspection (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 9. Asset pipeline compression and HDR environments

- [ ] 9.1 [SWB6-073](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-073-unified-gltf-binary-and-external-admission) Unified glTF binary and external admission (MUST, ceiling L2). Implement and run acceptance and negative controls.
- [ ] 9.2 [SWB6-074](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-074-meshopt-vertex-and-index-buffer-decoding) Meshopt vertex and index buffer decoding (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 9.3 [SWB6-075](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-075-draco-compressed-primitive-decoding) Draco compressed primitive decoding (SHOULD, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 9.4 [SWB6-076](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-076-ktx2-basis-transcoding-and-bounded-rgba-fallback) KTX2 Basis transcoding and bounded RGBA fallback (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 9.5 [SWB6-077](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-077-radiance-rgbe-hdr-environment-decoding) Radiance RGBE HDR environment decoding (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 9.6 [SWB6-078](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-078-bounded-openexr-scanline-hdr-decoding) Bounded OpenEXR scanline HDR decoding (SHOULD, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 9.7 [SWB6-079](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-079-punctual-lights-instancing-quantization-and-image-selection) Punctual lights instancing quantization and image selection (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 9.8 [SWB6-080](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-080-transactional-asset-loading-cancellation-and-cache-verification) Transactional asset loading cancellation and cache verification (MUST, ceiling L3m). Implement and run acceptance and negative controls.
- [ ] 9.9 [SWB6-081](specs/asset-pipeline-compression-and-hdr/spec.md#requirement-swb6-081-offline-file-url-and-strict-csp-asset-decoding) Offline file URL and strict CSP asset decoding (MUST, ceiling L0). Implement and run acceptance and negative controls.

## 10. Controls debug helpers live inspector and developer experience

- [ ] 10.1 [SWB6-082](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-082-multi-touch-pinch-pan-and-pointer-cancel-recovery) Multi touch pinch pan and pointer cancel recovery (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.2 [SWB6-083](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-083-keyboard-orbit-and-guarded-pointer-lock-controls) Keyboard orbit and guarded pointer lock controls (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.3 [SWB6-084](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-084-isolated-batched-debug-helper-overlay) Isolated batched debug helper overlay (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.4 [SWB6-085](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-085-scene-transactional-transform-gizmo-manipulation) Scene transactional transform gizmo manipulation (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.5 [SWB6-086](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-086-frame-coherent-live-scene-inspector) Frame coherent live scene inspector (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.6 [SWB6-087](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-087-deterministic-input-and-edit-replay-diagnostics) Deterministic input and edit replay diagnostics (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.7 [SWB6-088](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-088-typed-public-options-facade-and-typescript-package) Typed public options facade and TypeScript package (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.8 [SWB6-089](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-089-eager-loader-bundle-cap-and-tree-shaking-isolation) Eager loader bundle cap and tree shaking isolation (MUST, ceiling L0). Implement and run acceptance and negative controls.
- [ ] 10.9 [SWB6-090](specs/controls-helpers-inspector-and-dx/spec.md#requirement-swb6-090-strict-csp-and-offline-single-file-html-verification) Strict CSP and offline single file HTML verification (MUST, ceiling L0). Implement and run acceptance and negative controls.
