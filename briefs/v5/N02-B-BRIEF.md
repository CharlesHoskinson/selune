# Wave 2 Brief — `N02-B` (`worker-02`: ABI Packing, Binding Cache & Dual WGSL/GLSL Shader Variants)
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

- **Required `v5_proofs` symbols:** `align_up_checked`, `checked_record_offset` (called directly on production material/UV/uniform buffer packing, dynamic offset alignment, and ABI layout admission paths!).
## Exclusive Write Grant
- `libs/jenevelle/v5_shader`
- `tools/jenevelle-v5-qa/shader`
- `receipts/jenevelle-v5/n02`

## Spec Requirements Owned (`SWB5-009`, `SWB5-011`, `SWB5-012`, `SWB5-121`, `SWB5-122`)
Read `openspec/changes/jenevelle-v5/specs/pbr-materials-and-extensions/spec.md`, `openspec/changes/jenevelle-v5/specs/render-contracts-and-release/spec.md`, and `openspec/changes/jenevelle-v5/design.md` before coding.
1. Implement canonical binary ABI packing & reflection admission in `libs/jenevelle/v5_shader/`:
   - `SWB5-011` / `SWB5-121`: Emit the exact canonical 256 B material record + 48 B UV table entries matching frozen `abi-descriptor.json` (`3478f464...`) & `abi-vectors.json` (`48a3db5e...`). Call `v5_proofs::align_up_checked` and `v5_proofs::checked_record_offset` directly for rounded stride, dynamic offset, and record bounds checks (refusing overflow, out-of-range offsets, and mismatched shader reflection sentinels).
   - `SWB5-012`: Implement full-key material binding cache (keyed by shader variant, ABI hash, material digest, effective texture & sampler identities, transfer functions, format/sample profile, backend, and device generation; reject stale/colliding entries deterministically).
   - `SWB5-009`: Implement `KHR_materials_unlit` variant generation & shading path (base color * vertex color * alpha/coverage only, zero lighting/IBL/shadow/coat/sheen evaluation, 1 fragment unit).
   - `SWB5-122`: Implement matched dual **WGSL** (WebGPU, `[0,1]` depth, top-left texture `V`) and **GLSL ES 3.00** (WebGL2, `[-1,1]` depth, bottom-left texture `V` with explicit coordinate parity mapping) shader generators across all admitted variants (Unlit, Core Metallic-Roughness + IBL + Shadow, Clearcoat + Sheen + Specular, Transmission + Opaque Snapshot, SSAO unit 15 in opaque variants only per `SPEC-R2-L01`, all strictly `<= 16` fragment textures and `<= 16` samplers!).
2. Verify all 5 frozen `abi-vectors.json` golden SHA-256 vectors + positive & negative controls across `js`, `native`, `wasm-gc` (`moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen`), plus WGSL/GLSL syntax & reflection sanity tests in `tools/jenevelle-v5-qa/shader/`.
3. Write `receipts/jenevelle-v5/n02/wave2b-receipt.json` listing all file SHA-256s, exact `v5_proofs::align_up_checked` and `v5_proofs::checked_record_offset` production call-site `file:line` locations, test counts, and `0` `WD-ATTR-002` hits. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n02`.
