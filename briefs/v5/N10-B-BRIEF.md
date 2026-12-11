# Wave 2 Brief — `N10-B` (`worker-10`: Production Semantic Shell, Renderer Orchestration, Coverage/Sidedness & Shared Wiring)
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

- **Required `v5_proofs` symbols:** `align_up_checked`, `checked_record_offset`, `can_attach_evidence` (called directly on production renderer uniform/record upload orchestration in `libs/jenevelle/v5_render/` and evidence-gate attachment in `libs/jenevelle/v5_browser/` or `libs/jenevelle/v5_render/`!).
## Exclusive Write Grant
- `libs/jenevelle/v5_render`
- `libs/jenevelle/v5_browser`
- `tools/jenevelle-v5-qa/integration`
- `openspec/changes/jenevelle-v5/checks/requirement`
- `openspec/changes/jenevelle-v5/checks/acceptance/render-contracts-and-release`
- `receipts/jenevelle-v5/n10`
- `libs/jenevelle/moon.mod`
- `tools/jenevelle-v5-qa/browser-harness.mjs`
- `tools/jenevelle-v5-qa/server.mjs`
- `tools/jenevelle-v5-qa/package.json`
- `tools/jenevelle-v5-qa/package-lock.json`
- `tools/jenevelle-v5-qa/loader-budget.mjs`

## Spec Requirements Owned (`SWB5-004`, `SWB5-123`, `SWB5-124`, `SWB5-125`, `SWB5-127`)
Read `openspec/changes/jenevelle-v5/specs/pbr-materials-and-extensions/spec.md` (`SWB5-004`), `openspec/changes/jenevelle-v5/specs/render-contracts-and-release/spec.md`, and `openspec/changes/jenevelle-v5/design.md` before coding.
1. **Production Renderer Orchestration (`libs/jenevelle/v5_render/`):**
   - `SWB5-004`: Material coverage (`OPAQUE`, `MASK` with exact `alphaCutoff`, `BLEND` transparent/transmissive) and sidedness (`singleSided` back-face cull vs `doubleSided` with fragment normal flip) depth/write/sort policy admission.
   - Orchestrate material/ABI upload offsets calling `v5_proofs::align_up_checked` and `v5_proofs::checked_record_offset` directly.
   - `SWB5-127`: Evidence-tier & receipt attachment gate calling `v5_proofs::can_attach_evidence` directly (enforcing matching tree, matching scope, exact observed 10-value verdict, and non-upgraded L0–L3 tier).
2. **Production Semantic Browser Shell (`libs/jenevelle/v5_browser/` + `tools/jenevelle-v5-qa/integration/`):**
   - `SWB5-123`: Strict progressive startup order — first HTML/JS response paints semantic checkpoint & hydrates controls BEFORE fetching/compiling deferred shaders, PMREM/IBL, or heavy renderer chunks (verified with deferred root SHA-256 manifest).
   - `SWB5-124`: Preserve `<= 16,384 B` Brotli q11/w22 eager initial closure (and `<= 147 B` root-stub delta) on BOTH `app_fast` and `app_baseline` flavors, re-measured live via `tools/jenevelle-v5-qa/loader-budget.mjs`!
   - `SWB5-125`: Preserve full v4 accessibility contract across Midnight & Vellum themes (WCAG AA contrast, `>= 48px` hit targets, `>= 8px` spacing, keyboard focus ring & live-region announcements on renderer backend/fallback/status changes).
3. Verify `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` across `js`, `native`, `wasm-gc` for both `v5_render` and `v5_browser`, plus `loader-budget.mjs` and browser integration tests in `tools/jenevelle-v5-qa/integration/`. Keep `libs/jenevelle/moon.mod` clean.
4. Write `receipts/jenevelle-v5/n10/wave2b-receipt.json` with SHA-256s, exact `v5_proofs::align_up_checked`, `v5_proofs::checked_record_offset`, & `v5_proofs::can_attach_evidence` production call-site `file:line` locations, live Brotli byte measurements, test counts, and `0` `WD-ATTR-002` hits. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n10`.
