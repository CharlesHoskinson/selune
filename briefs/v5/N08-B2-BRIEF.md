# Wave 2B2 Brief — `N08-B2` (`worker-08`: WebDriver Protocol, Local WebKit CSP, Redaction & Teardown Controls)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Exclusive Write Grant
- `tools/jenevelle-v5-browserstack`
- `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix`
- `receipts/jenevelle-v5/n08`

## Deliverables (`SWB5-101`..`SWB5-106` Local & Protocol Controls — ZERO Live BrowserStack Sessions Yet, Strictly Host-Agnostic `OR-05`)
1. Run end-to-end local protocol & browser controls (`tools/jenevelle-v5-browserstack/run-wave2b2-controls.mjs`) against `N10-B`'s real `tools/jenevelle-v5-qa/server.mjs` (read-only!) and local Playwright WebKit (if installed locally) + loopback W3C WebDriver mock server (`0` live BrowserStack calls!):
   - W3C WebDriver protocol session creation, `SPEC-R2-L02` early same-origin `/__jenevelle_diag_bootstrap.js` + pre-screenshot `Execute Script` CSP drain + `/csp-report`, and guaranteed `DELETE /session/{id}` teardown even on script error or timeout.
   - Local WebKit strict-CSP positive & negative controls (distinguishing clean page from Playwright `tool_injected_style` post-screenshot warnings and genuine page CSP violations).
   - Output & receipt secret redaction controls (raw username, access key, URL-encoded, and base64 HTTP Basic token MUST never appear in stdout, stderr, error stack, or receipt JSON; leaking-mutant control fails!).
   - Matrix completeness (`8` primary rows + `macos-webkit-csp-control`), sequential `concurrency = 1`, exit-75/missing/empty env `unknown`+`blocked` settlement, and emulated-iOS refusal.
2. Wire `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix` so `SWB5-101`, `102`, `103` pass live (`passed`, exit `0`), while `SWB5-104`, `105`, `106` run local controls and honestly return `unknown` (exit `69`) awaiting Wave 3 `N08-C` live BrowserStack runs!
3. Confirm `0` OR-05 host/keyring hits, `0` `WD-ATTR-002` hits, `0` `.py` files, `live_sessions_started: 0`, and write `receipts/jenevelle-v5/n08/wave2b2-receipt.json`. Clean `/home/charl/.cache/ai-scratch/v5-w2b2-n08`.
