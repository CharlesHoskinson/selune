# Wave 2 Brief — `N03-B` (`worker-03`: Punctual/Ambient Lighting, Bounded Selection, CSM & Punctual Shadows)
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

## Mandatory `WD-SF-008` Callable Kernel Rule
- Add `"hoskinson/jenevelle/v5_proofs"` to your package `moon.pkg` `import` block and **directly call** the assigned `v5_proofs::*` symbol(s) on the production admission/planning path.
- NEVER duplicate the kernel guard logic inline beside the proved function.
- Verify with `moon ide analyze` (0 unused warnings on the imported kernel) and document exact `file:line` production call sites plus a kernel-fault control plan in your receipt so `N09-B2` and `Warden-V5` can replay `WD-SF-008` directly.

- **Required `v5_proofs` symbols:** `owns_disjoint_slice`, `fits_byte_budget` (called directly on production light-buffer / shadow-atlas slice ownership admission and shadow resource budget checks!).
## Exclusive Write Grant
- `libs/jenevelle/v5_lighting`
- `tools/jenevelle-v5-qa/lighting`
- `openspec/changes/jenevelle-v5/checks/acceptance/lighting-and-shadow-maps`
- `receipts/jenevelle-v5/n03`

## Spec Requirements Owned (`SWB5-021`..`SWB5-029`)
Read `openspec/changes/jenevelle-v5/specs/lighting-and-shadow-maps/spec.md` and `openspec/changes/jenevelle-v5/design.md` (Lighting & Shadow Maps section) before coding.
1. Implement production lighting & shadow planning/evaluation in `libs/jenevelle/v5_lighting/` against frozen `tools/jenevelle-v5-qa/lighting/shadow-profile.json` (`aca5c473...`) and `abi-descriptor.json` (`3478f464...`):
   - `SWB5-021`: Directional, point (inverse-square distance + smooth range windowing), and spot (outer/inner cone angular attenuation) linear irradiance evaluation.
   - `SWB5-022`: Ambient and hemisphere (`skyColor`, `groundColor`, `up` dot normal blend) diffuse fill evaluation.
   - `SWB5-023`: Deterministic bounded light selection when active lights exceed profile limit (priority/rank ordering + stable tie-break + `v5_proofs::fits_byte_budget` & `v5_proofs::owns_disjoint_slice` admission).
   - `SWB5-024`: Per-frame current-pose shadow caster submission (including skinned dynamic mesh current-frame bone pose vs static pose divergence check).
   - `SWB5-025`: Cascaded Shadow Map (CSM) frustum splitting (practical/logarithmic split scheme, texel snapping stability on camera motion, WebGPU `[0,1]` and WebGL2 `[-1,1]` projection matrices).
   - `SWB5-026`: Shadow PCF filtering & per-depth-format (`depth32float`, `depth24plus`, `depth16unorm`) slope/normal bias rule.
   - `SWB5-027`: Backend shadow resource capability & byte-budget gate calling `v5_proofs::fits_byte_budget` and `v5_proofs::owns_disjoint_slice` (refusing allocations exceeding observed backend layer/resolution/memory limits).
   - `SWB5-028`: Deterministic topological shadow pass ordering (all shadow passes before shaded color passes, disjoint write slices verified by `v5_proofs::owns_disjoint_slice`, stable order across permutation inputs).
   - `SWB5-029`: Punctual shadow projections (spot perspective frustum + 6-face point cubemap array layer selection matching WGSL/GLSL comparison-sampled shadow depth array unit 14).
2. Verify `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` across `js`, `native`, `wasm-gc` with full positive & negative controls. Keep `checks/acceptance/lighting-and-shadow-maps` honest (`unknown` exit `69` for GPU/shader parity assertions until `N03-B2`).
3. Write `receipts/jenevelle-v5/n03/wave2b-receipt.json` with SHA-256s, exact `v5_proofs::owns_disjoint_slice` & `v5_proofs::fits_byte_budget` production call-site `file:line` locations, test counts, and `0` `WD-ATTR-002` hits. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n03`.
