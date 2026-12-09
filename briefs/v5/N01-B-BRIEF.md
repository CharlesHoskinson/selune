# Wave 2 Brief — `N01-B` (`worker-01`: PBR Material Decoder, Extensions & Refusals)
## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).
- Shared Wave 1 Frozen Digests:
  - `tools/jenevelle-v5-qa/shader/abi-descriptor.json`: `3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146`
  - `tools/jenevelle-v5-qa/shader/abi-vectors.json`: `48a3db5e3a3e1a2dde4ef4fc47b364f55239e099b1205b48de39c6d580494f1c`
  - `libs/jenevelle/v5_proofs/pkg.generated.mbti`: `0795149d96ab5c1865920a390b8fe0e50dcb7f9a07bf3eff9d8108140120783e`
  - `libs/jenevelle/v5_proofs/v5_kernels.mbt`: `a32170c1102f9fd3c2c7a4246ee5654b16615bb585b623511ea40aa5d7eb0d19`
  - `tools/jenevelle-v5-qa/browser-harness.mjs`: `446365c984eae2098127ee0aba098a4bac893dbe01b8ef42f06320100b988fb1`
  - `tools/jenevelle-v5-qa/server.mjs`: `55d9818e248b6dcd3e40f6dc4f9f7b3d40d18ea44a8436c2d7ad70c23d2d3e4a`
  - `openspec/changes/jenevelle-v5/obligations_v5.mars`: `d8aa6286a496010edfc76dce5942f1bddcbc6ba7f1643501d692960ed88ffa60`

## Exclusive Write Grant
- `libs/jenevelle/v5_material`
- `tools/jenevelle-v5-qa/material`
- `openspec/changes/jenevelle-v5/checks/acceptance/pbr-materials-and-extensions`
- `receipts/jenevelle-v5/n01`

## Spec Requirements Owned (`SWB5-001..003`, `SWB5-005..008`, `SWB5-010`)
Read `openspec/changes/jenevelle-v5/specs/pbr-materials-and-extensions/spec.md` and `openspec/changes/jenevelle-v5/design.md` (Material Record & Extensions section) before coding.
1. Implement the full production glTF 2.0 material decoder & compiler in `libs/jenevelle/v5_material/` against the frozen `N02-A` ABI (`tools/jenevelle-v5-qa/shader/abi-descriptor.json` & `abi-vectors.json`):
   - `SWB5-001`: Metallic-roughness linear decode (sRGB->linear for baseColor/emissive, exact linear preservation for metallicRoughness/normal/occlusion, exact factor clamping & defaults).
   - `SWB5-002`: Tangent basis construction (explicit `TANGENT` attribute with handedness `w in {-1,+1}`, MikkTSpace-compatible fallback orthonormal basis when absent, NaN/zero-length tangent refusal).
   - `SWB5-003`: `KHR_texture_transform` affine 2D UV matrix resolution (`T(offset) * R(-rotation) * S(scale)`, per-slot UV set selection `texCoord`, bounded `<= 14` UV table entries with 0..13 local indices matching frozen `N02-A` 48 B UV record layout).
   - `SWB5-005`: `KHR_materials_clearcoat` lobe encoding (factor, roughness, clearcoat normal scale & slot indices).
   - `SWB5-006`: `KHR_materials_transmission`, `KHR_materials_volume`, `KHR_materials_ior` (dielectric transport inputs, explicit presence flag for infinite `attenuationDistance`, finite positive `attenuationDistance` validation, `ior >= 1.0` or `ior == 0.0` per spec).
   - `SWB5-007`: `KHR_materials_specular` & `KHR_materials_sheen` lobe encoding (specular factor/color, sheen color/roughness, slot indices).
   - `SWB5-008`: `KHR_materials_emissive_strength` (unbounded nonnegative scene-linear HDR emissive multiplier `>= 0.0`, rejecting NaN/Inf/negative).
   - `SWB5-010`: Malformed material & unsupported `extensionsRequired` refusal (deterministic typed error codes, zero silent fallback, zero partial material mutation).
   - Emit typed variant keys and canonical 256 B material record inputs matching `N02-A` `abi-descriptor.json`.
2. Add comprehensive positive + negative MoonBit tests (`moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` cross-target `.mbti` parity across `js`, `native`, `wasm-gc`).
3. Keep `checks/acceptance/pbr-materials-and-extensions` honest (`unknown` exit `69` for shader/GPU-coupled assertions until `N01-B2`).
4. Write `receipts/jenevelle-v5/n01/wave2b-receipt.json` with SHA-256 digests of all modified/created files, `js`/`native`/`wasm-gc` test counts, and `0` `WD-ATTR-002` hits. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n01`.
