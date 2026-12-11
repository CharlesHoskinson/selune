# Wave 2B2 Brief — `N07-B2` (`worker-07`: Startup, Stale-Generation & Verbatim Adapter Controls — No Native Credit Yet)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, base commit `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1`, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files under `libs/`, `spec/`, or `skills/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-003` / `WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. Include `git_head`, `git_tree`, `working_tree_dirty: true`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed).

## Exclusive Write Grant
- `libs/jenevelle/v5_webgpu_hw`
- `tools/jenevelle-v5-hardware`
- `openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline`
- `receipts/jenevelle-v5/n07`

## Deliverables (`SWB5-081`..`SWB5-088` Offline & Local Browser Controls — ZERO Live Windows Brave Launch Yet)
1. Run integrated local controls (`tools/jenevelle-v5-hardware/`) against `N02-B` & `N10-B`'s shared browser harness (`tools/jenevelle-v5-qa/browser-harness.mjs` & `server.mjs`, read-only!) WITHOUT launching Windows Brave and WITHOUT claiming `hardware_webgpu` credit:
   - `SWB5-081` & `SWB5-087`: Validate verbatim raw browser `adapter.info` (`vendor`, `architecture`, `device`, `description` — empty strings preserved verbatim per `SPEC-R1-C01`), host graphics corroboration, and software-adapter/SwiftShader rejection (must NOT classify as `hardware_webgpu`!).
   - `SWB5-084`: Stale-generation resource & slice refusal controls via `v5_proofs::generation_equal` and `v5_proofs::owns_disjoint_slice` (including scratch kernel-fault control verifying production tests fail if either kernel is broken!).
   - `SWB5-085`: Post-binding WebGPU startup failure recovery onto a fresh replacement `<canvas>` for WebGL2 (proving canvas replacement, zero reused WebGPU-bound canvas, preserved focus ring & pose).
   - `SWB5-086` & `SWB5-088`: Disposable profile path enforcement (`C:\Users\Public\jenevelle-v5-webgpu-qa-*`, refusing personal profile paths) and honest `unknown` / inconclusive reporting when no eligible hardware GPU session exists on Linux WSL2.
2. Wire `openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline` so `SWB5-081`, `084`, `085`, `086`, `088` execute live local positive+negative controls (`passed`, exit `0`), while `SWB5-082`, `083`, `087` honestly report `unknown` (exit `69`) pending Wave 3 `N07-C` live Windows Brave NVIDIA Blackwell execution!
3. Re-verify `moon check`, `moon test`, `moon info` across `js`, `native`, `wasm-gc`, and write `receipts/jenevelle-v5/n07/wave2b2-receipt.json` (`live_hardware_runs: 0`, `hardware_credit_claimed: false`, `0` `WD-ATTR-002` hits). Clean `/home/charl/.cache/ai-scratch/v5-w2b2-n07`.
