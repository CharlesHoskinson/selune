# Worker N05 (`worker-05`) Brief — Runtime GLB 2.0 Admission (`SWB4-041..048`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_gltf`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/checks/acceptance/runtime-asset-loading`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-05`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/runtime-asset-loading/spec.md` (`SWB4-041`..`SWB4-048`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 27-35)
- Reference v3 parser patterns if helpful (read-only): `libs/jenevelle/webgl2/gltf.mbt` and `libs/jenevelle/proofs/web_v3_prove.mbt` (`v3_upload_fits`)

## Deliverables
1. **Pure MoonBit package `libs/jenevelle/v4_gltf/`** (`moon.pkg`, `pkg.generated.mbti`, passes `moon check` & `moon test` with `--frozen --deny-warn` on `js`, `native`, `wasm-gc`):
   - `SWB4-041` Bounded GLB 2.0 envelope admission: validate magic (`0x46546C67`), version `2`, declared total length == buffer length, chunk order (`JSON` then optional `BIN`), 4-byte alignment & padding bytes BEFORE allocating from declared lengths. Typed refusal on truncation, bad magic, wrong version, bad chunk order, or invalid padding.
   - `SWB4-042` Overflow-safe accessor & bufferView bounds: subtraction-from-capacity checks on every offset, stride, count, component size, and element count; export pure arithmetic helper(s) for `N04` formal proof binding. Include boundary exact-fit positive fixture AND +1 element overflow mutant!
   - `SWB4-043` Core skinned asset profile: decode indexed triangle mesh, node TRS, skinned joints (up to 4 core influences with weight normalization within profile tolerance), morph targets, animation channels/samplers (STEP/LINEAR/CUBICSPLINE, finite numbers only), validating parent references, inverseBindMatrices counts, clip identities, and joint index bounds into normalized `V4NormalizedAsset` structures ready for `v4_scene` / `v4_render`.
   - `SWB4-044` Required extension support matrix: check `extensionsRequired` before invoking decoders; reject unsupported required extensions with a typed refusal listing the exact extension name; pin optional profile matrix (`EXT_meshopt_compression`, `KHR_draco_mesh_compression`, `KHR_texture_basisu`, `KHR_animation_pointer`).
   - `SWB4-045` Active asset demand: primary request loads ONLY core active clip/asset; secondary clips and optional payloads stay deferred until explicitly demanded.
   - `SWB4-046` Worker asset preparation & atomic frame-boundary activation: prepare decoded buffers via worker ticket (`scene_revision`, `clip_id`, `artifact_digest`, `request_gen`), stage via checked slice bounds, activate at next frame boundary, and preserve previous live asset across refusal, cancellation, or late decode.
   - `SWB4-047` Asset identity admission: verify publication manifest + SHA-256 payload digest BEFORE decoding; reject corrupted or mismatched digest with typed refusal.
   - `SWB4-048` Static refusal presentation model: produce structured refusal diagnostics (exact reason, requirement code, actual verdict `failed`/`counterexample`, recovery action) suitable for both workbench and viewport static fallback presentation without clearing the prior valid checkpoint.
2. **Executable runner `openspec/changes/jenevelle-v4/checks/acceptance/runtime-asset-loading`** (`chmod +x`):
   - Accepts `$1` in `SWB4-041`..`SWB4-048`, executes real positive fixtures AND negative controls/mutants in `v4_gltf` for the exact requested requirement ID, exits `0` on real pass and non-zero otherwise.
3. **`libs/jenevelle/v4_gltf/receipt.json`** (L0 empirical receipt, exact verdicts, raw commands, SHA-256 digests, and exact list of pure arithmetic helper functions exported for `N04`).
