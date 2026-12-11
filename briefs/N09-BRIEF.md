# Worker N09 (`worker-09`) Brief — glTF Export, Validation & Atomic Publication (`SWB4-221..225`, `SWB4-241..246`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/tools/jenevelle-v4-blender/export`
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_publish`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/gltf-export-and-validation`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/asset-publication-and-round-trip`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-09`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/gltf-export-and-validation/spec.md` (`SWB4-221`..`SWB4-225`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/asset-publication-and-round-trip/spec.md` (`SWB4-241`..`SWB4-246`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 66-79)
- Read-only v3 references: `libs/jenevelle/opfs/codec.mbt` (`v3_next_revision`), `libs/jenevelle/opfs/pkg.generated.mbti`, `libs/jenevelle/proofs/web_v3_prove.mbt`.

## Deliverables
1. **Blender glTF Export & Khronos Validation Pipeline (`tools/jenevelle-v4-blender/export/`):**
   - Install or invoke pinned Khronos `gltf-validator` locally inside `tools/jenevelle-v4-blender/export/` (e.g., `npm install --no-audit --no-fund gltf-validator` into `tools/jenevelle-v4-blender/export/`, pinning exact version & SHA-256 in `export-profile.json`!). Use `Blender 5.3.0` (`/home/charl/.local/bin/blender --background --factory-startup`) to export an asymmetric rigged GLB with meters + pinned Blender-to-glTF (`+Y` up, `-Z` forward) axis transform.
   - `SWB4-221` Export coordinate contract: verify meters scale, Blender-to-glTF axis matrix on an asymmetric rig after re-import, AND negative control injecting an axis/handedness error (must reject!).
   - `SWB4-222` Exported clip identity: map `clip_id -> glTF animation index` deterministically, verify re-import preserves every clip ID, AND negative control rejecting renamed/missing clip mapping.
   - `SWB4-223` Invalid export artifact refusal: run real Khronos `gltf-validator` BEFORE and AFTER any optimization step; reject corrupted/invalid GLB bytes (negative control with mutated GLB must fail validator with non-zero errors!).
   - `SWB4-224` Publishable artifact provenance manifest: emit manifest binding `scene_revision`, `glb_sha256`, `validation_sha256`, `extension_profile`, `clip_map`, `duration`, `sample_rate`, and `tool_digests` (Blender + validator + exporter script SHA-256).
   - `SWB4-225` Optional export profile gating: require both exporter AND loader to declare the exact optional profile (`EXT_meshopt_compression` / `KHR_draco_mesh_compression` / VAT) before publishing; negative control rejects mismatched exporter/loader profile!
2. **Pure MoonBit Atomic Publication & Round-Trip Package (`libs/jenevelle/v4_publish/`, ZERO `.py`):**
   - `moon.pkg` importing `hoskinson/jenevelle/proofs` (reusing `v3_next_revision`!) and `hoskinson/jenevelle/opfs` / `hoskinson/jenevelle/idb` where appropriate without modifying frozen v3 packages.
   - Passes `moon check --frozen --deny-warn` & `moon test --frozen --deny-warn` on `js`, `native`, `wasm-gc` with fresh `pkg.generated.mbti`.
   - `SWB4-241` Refuse publishing unvalidated artifact (missing/mismatched validation digest or payload digest).
   - `SWB4-242` Atomic revision publication: write immutable content-addressed bytes in dedicated `v4_assets` namespace -> readback SHA-256 verify -> single transactional compare-and-swap advancing monotonic revision via `v3_next_revision`. Export pure CAS/revision predicates for `N04`.
   - `SWB4-243` Stale hot-reload refusal: hot-reload offer checked at publish time AND decode ticket checked at activation time; stale revision/digest/epoch offer MUST be discarded leaving prior active asset intact.
   - `SWB4-244` Synchronized round-trip review: verify Blender source pose/silhouette metrics match runtime sample at the same rational clock `(scene_revision, artifact_digest, clip_id, frame/rate)` within declared tolerances (shading excluded from silhouette comparator), PLUS negative control injecting joint/silhouette drift!
   - `SWB4-245` Publication failure recovery: simulate interrupted commit / readback mismatch / storage fault and verify active pointer remains unchanged on previous good revision with typed recovery diagnostic.
   - `SWB4-246` Artifact rollback selection: restore a prior known-good payload ONLY by issuing a NEW validated monotonic revision (never decrementing revision counter!), verified with negative control rejecting non-monotonic/unvalidated rollback.
3. **BOTH executable runners (`chmod +x`):**
   - `openspec/changes/jenevelle-v4/checks/acceptance/gltf-export-and-validation` (`SWB4-221`..`SWB4-225`)
   - `openspec/changes/jenevelle-v4/checks/acceptance/asset-publication-and-round-trip` (`SWB4-241`..`SWB4-246`)
4. **Receipts:** `tools/jenevelle-v4-blender/export/receipt.json` and `libs/jenevelle/v4_publish/receipt.json` (L0 empirical, exact verdicts, SHA-256 digests).
