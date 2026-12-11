# Wave 3 Brief — `N10-C` (`worker-10`: Full 62/62 v5 + 74/74 v4 Acceptance Sweep, Production Bug-Hunt & RC1 Handoff)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files committed under `libs/`, `spec/`, `skills/`, or `tools/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. NEVER upgrade `unknown`, `unsupported`, `timeout`, or `cancelled` to `passed` or `proved`. Include `git_head`, `git_tree`, `working_tree_dirty`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed). Do NOT pin `obligations_v5.mars` in non-`N09` receipts.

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

## Deliverables (`SWB5-001..127` Full Sweep, v4 Carry-Forward, `WD-SF-016` Production Bug-Hunt Prep & Final Receipts)
1. **Full 62/62 `SWB5-*` Executable Acceptance Sweep (`WD-SF-003`):**
   - Execute `bash openspec/changes/jenevelle-v5/checks/requirement <CAPABILITY> <SWB5-NNN>` across ALL **62 requirements** (`SWB5-001..012`, `021..029`, `041..048`, `061..072`, `081..088`, `101..106`, `121..127`) and record exact raw exit codes, verdicts, and receipt links in `receipts/jenevelle-v5/n10/v5-acceptance-sweep.json` (NEVER upgrading any non-passing or `unknown` row!).
2. **Full v4 Carry-Forward & Workspace Hygiene:**
   - Run `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, and `moon info --frozen` across `js`, `native`, `wasm-gc` for ALL `libs/jenevelle/v5_*` AND `v4_*` packages (`0` warnings, `0` stale `.mbti`, `0` regressions!).
   - Re-verify live Brotli q11/w22 closure (`SWB5-124`: `app_fast` & `app_baseline` `<= 16,384 B`, delta `<= 147 B`), progressive hydration (`SWB5-123`), WCAG accessibility (`SWB5-125`), and evidence-tier gate (`SWB5-127`, referencing `N09-C`'s live `mars-status-wave3.json` without hand-writing computed status!).
3. **Production-Path Bug-Hunt Evidence Pack (`WD-SF-016`):**
   - Exercise every production entry point and changed boundary (material decode/refusal, shader ABI/packing/WGSL+GLSL, lighting/CSM/bias, IBL/PMREM/clamp/digest, HDR MSAA/bloom/tonemap/sRGB, lookdev comparator, native WebGPU qualification/recovery, host-agnostic cloud runner, and semantic shell/deferred loader) with adversarial edge inputs (NaN/Inf, zero-stride, max-unit boundary, stale generation, double-destroy, missing env, CSP injection) and save structured candidate-tree probe results in `receipts/jenevelle-v5/n10/pre-cut-bughunt-probes.json` ready for independent cross-family verifier classification (`REAL-ON-PATH` / `OFF-PATH` / `MITIGATED` / `FALSE` / `UNVERIFIABLE`)!
4. Confirm `0` `WD-ATTR-002` hits, `0` `.py` files in repo, `0` frozen-path diffs, and write `receipts/jenevelle-v5/n10/wave3-receipt.json`. Clean `/home/charl/.cache/ai-scratch/v5-w3-n10`.
