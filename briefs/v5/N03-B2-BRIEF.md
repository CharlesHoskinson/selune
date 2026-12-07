# Wave 2B2 Brief — `N03-B2` (`worker-03`: Per-Depth-Format Bias Controls, Skinned vs Static Shadow Masks & Acceptance Runner)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Exclusive Write Grant
- `libs/jenevelle/v5_lighting`
- `tools/jenevelle-v5-qa/lighting`
- `openspec/changes/jenevelle-v5/checks/acceptance/lighting-and-shadow-maps`
- `receipts/jenevelle-v5/n03`

## Deliverables (`SWB5-021`..`SWB5-029`)
1. Execute full integrated positive + negative lighting & shadow controls (`tools/jenevelle-v5-qa/lighting/`) coupled with `N02-B`'s shader ABI & headless WebGL2 browser harness (read-only `tools/jenevelle-v5-qa/browser-harness.mjs`):
   - Per-depth-format (`depth32float`, `depth24plus`, `depth16unorm`) PCF & slope/normal bias controls (`SWB5-026`, proving faulty-bias mutant triggers acne/peter-panning failure!).
   - Dynamic skinned current-pose vs static-pose shadow mask divergence (`SWB5-024`), CSM frustum fitting stability (`SWB5-025`), bounded light selection & shadow capability/order controls (`SWB5-023`, `027`, `028`), punctual irradiance/ambient fill (`SWB5-021`, `022`), and spot/6-face point projections (`SWB5-029`).
2. Wire `openspec/changes/jenevelle-v5/checks/acceptance/lighting-and-shadow-maps` so `bash openspec/changes/jenevelle-v5/checks/requirement lighting-and-shadow-maps SWB5-021..029` executes live positive + negative checks for ALL 9 requirements (`passed`, exit `0`).
3. Re-verify `moon check`, `moon test`, `moon info` across `js`, `native`, `wasm-gc`, confirm `WD-SF-008` callsites (`owns_disjoint_slice`, `fits_byte_budget`) intact, and write `receipts/jenevelle-v5/n03/wave2b2-receipt.json` (`0` `WD-ATTR-002` hits). Clean `/home/charl/.cache/ai-scratch/v5-w2b2-n03`.
