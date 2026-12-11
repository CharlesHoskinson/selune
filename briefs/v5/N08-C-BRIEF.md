# Wave 3 Brief — `N08-C` (`worker-08`: Live BrowserStack Cross-OS GPU Matrix via Host-Agnostic Env Injection)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files committed under `libs/`, `spec/`, `skills/`, or `tools/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. NEVER upgrade `unknown`, `unsupported`, `timeout`, or `cancelled` to `passed` or `proved`. Include `git_head`, `git_tree`, `working_tree_dirty`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed). Do NOT pin `obligations_v5.mars` in non-`N09` receipts.

## Exclusive Write Grant
- `tools/jenevelle-v5-browserstack`
- `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix`
- `receipts/jenevelle-v5/n08`

## Deliverables (`SWB5-101`..`SWB5-106` — Live BrowserStack Matrix, Strictly Host-Agnostic `OR-05`)
- **CRITICAL (`OR-05`):** Jenevelle files (`tools/jenevelle-v5-browserstack/*`, acceptance runners, and receipts) MUST remain 100% host-agnostic — ZERO references to `odin`, GNOME Keyring, `secret-tool`, or `secret-form-keyring` anywhere in any repo file or receipt!
- **Operator Env Injection at Shell Invocation Only:** To invoke the host-agnostic runner live against the BrowserStack Automate account (explicitly authorized by the owner), inject `BROWSERSTACK_USERNAME` and `BROWSERSTACK_ACCESS_KEY` purely at shell command invocation via subshell lookup (NEVER printing, echoing, logging, or writing either value anywhere; NEVER writing any keyring reference into the repo!).
- **CRITICAL (Sequential Plan & Secret Hygiene):** The BrowserStack account allows **`1` parallel session** -> run every row strictly sequentially (`concurrency = 1`), verify local tunnel (`browserstack-local`) WITHOUT passing a nonexistent `binarypath` (to prevent `spawnargs` printing!), wrap all stdout/stderr/errors with secret redaction, and guarantee `DELETE /session/{id}` teardown on every session!
1. Execute the full planned matrix from `tools/jenevelle-v5-browserstack/matrix-plan.json` against the **real integrated Jenevelle v5 candidate** (`N10-B2`, served by `tools/jenevelle-v5-qa/server.mjs` through BrowserStack Local):
   - Desktop rows (`macos-chrome` Apple Silicon Metal-3 WebGPU, `win11-chrome`, `win11-edge`, `macos-safari` via W3C WebDriver + `SPEC-R2-L02` early same-origin CSP bootstrap & pre-screenshot drain, `macos-webkit-csp-control`, etc.) + real mobile device rows enumerated in `matrix-plan.json` (NEVER substituting emulated iOS for real iOS!).
   - Classify EVERY row strictly from observed browser/renderer telemetry (`SWB5-104`), capture pixel & timing & CSP evidence (`SWB5-105`), and settle EVERY row with its exact observed terminal status & teardown state (`SWB5-106`: if any real mobile device SKU is unavailable/unsupported on the BrowserStack plan, record its exact honest terminal verdict — NEVER forge a pass!).
2. Update `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix` to validate the live `receipts/jenevelle-v5/n08/browserstack-v5-matrix-receipt.json` alongside the offline negative controls (`SWB5-101..106`).
3. Verify ZERO secret leaks in all logs & receipts, ZERO `OR-05` host/keyring tokens in repo files & receipts, ZERO `WD-ATTR-002` hits, ZERO `.py` files, and write `receipts/jenevelle-v5/n08/wave3-receipt.json`. Clean `/home/charl/.cache/ai-scratch/v5-w3-n08`.
