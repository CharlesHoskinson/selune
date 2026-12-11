# Wave 2B2 Brief — `N10-B2` (`worker-10`: Real Integrated Candidate Assembly, Live Brotli/A11y & Local Carry-Forward)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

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

## Deliverables (`SWB5-004`, `SWB5-121..127` Integration & Candidate Assembly)
1. Assemble the real integrated Jenevelle v5 browser candidate (`libs/jenevelle/v5_render/` + `libs/jenevelle/v5_browser/` + `tools/jenevelle-v5-qa/integration/`) wiring together the completed `v5_material`, `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, and `v5_proofs` packages (`moon build --target js --frozen --deny-warn`, `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` across `js`, `native`, `wasm-gc`).
2. Re-measure live Brotli q11/w22 closure on the REAL assembled candidate (`app_fast` & `app_baseline` strictly `<= 16,384 B`, delta `<= 147 B`, zero eager edges to deferred modules, verified live in Chromium & Brave), verify progressive hydration (`SWB5-123`), Midnight/Vellum WCAG accessibility (`SWB5-125`), and run integrated local v4 carry-forward checks (`v4_scene`, `v4_render`, `v4_gltf`, `v4_review`, `v4_publish`, `v4_browser` zero regressions!).
3. Wire `openspec/changes/jenevelle-v5/checks/acceptance/render-contracts-and-release` to delegate `SWB5-121`/`122` to `N02`'s runner and `SWB5-126` to `N09`'s runner (`tools/jenevelle-v5-qa/proofs/verify-swb5-126.sh`), while keeping `SWB5-127` honest for Wave 2 vs Wave 3 final release settlement.
4. Confirm `WD-SF-008` callsites (`align_up_checked`, `checked_record_offset`, `can_attach_evidence`) intact, `0` `WD-ATTR-002` hits, and write `receipts/jenevelle-v5/n10/wave2b2-receipt.json`. Clean `/home/charl/.cache/ai-scratch/v5-w2b2-n10`.
