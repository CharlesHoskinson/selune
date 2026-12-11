# Wave 2B2 Brief — `N04-B2` (`worker-04`: PMREM Orientation, Clamp Count, Cache/Capacity/Digest Controls & Acceptance Runner)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Exclusive Write Grant
- `libs/jenevelle/v5_ibl`
- `tools/jenevelle-v5-qa/ibl`
- `openspec/changes/jenevelle-v5/checks/acceptance/ibl-and-pmrem-environments`
- `receipts/jenevelle-v5/n04`

## Deliverables (`SWB5-041`..`SWB5-048`)
1. Execute integrated IBL/PMREM controls (`tools/jenevelle-v5-qa/ibl/`) verifying:
   - `SWB5-041`: RGBE decode + exact counted half-float clamp (`65504.0`) against Three.js oracle + malformed `.hdr` refusals.
   - `SWB5-042` / `SWB5-043` / `SWB5-044`: Diffuse irradiance, PMREM roughness mip orientation & monotonicity (`roughness 0 -> 1` smooth blur progression, flipped-axis mutant fails!), and split-sum BRDF LUT accuracy + energy checks.
   - `SWB5-045` / `SWB5-046` / `SWB5-047` / `SWB5-048`: Atomic generation-matched environment publication (`v5_proofs::generation_equal`), analytic hemisphere fallback, memory budget refusal (`v5_proofs::fits_byte_budget`), and deferred HDR chunk SHA-256 verification against `N10-B`'s deferred manifest contract (tampered chunk MUST refuse!).
2. Wire `openspec/changes/jenevelle-v5/checks/acceptance/ibl-and-pmrem-environments` so `bash openspec/changes/jenevelle-v5/checks/requirement ibl-and-pmrem-environments SWB5-041..048` executes live positive + negative checks for ALL 8 requirements (`passed`, exit `0`).
3. Re-verify `moon check`, `moon test`, `moon info` across `js`, `native`, `wasm-gc`, confirm `WD-SF-008` callsites intact, and write `receipts/jenevelle-v5/n04/wave2b2-receipt.json` (`0` `WD-ATTR-002` hits). Clean `/home/charl/.cache/ai-scratch/v5-w2b2-n04`.
