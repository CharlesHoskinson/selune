# Wave 3 Brief — `N07-C` (`worker-07`: Live Windows 11 Brave NVIDIA Blackwell Native WebGPU & Real Device-Loss Recovery)

## Mandatory Rules (Load & Follow First)
- Skills: `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, `wsl` (`/home/charl/.gemini/skills/wsl/SKILL.md`).
- Workspace root: `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`).
- PATH & tools: always set `export PATH="$HOME/.local/bin:$HOME/.moon/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"`. Note `rg` is not installed; use `grep -rn` / `grep -E`.
- Resource cap: wrap every build/test/node/proof command in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 <cmd>`.
- Shell & hygiene: write every `rm` target as a literal path or `"${VAR:?}"`. ZERO `.py` files committed under `libs/`, `spec/`, `skills/`, or `tools/`; ZERO `moon.pkg.json`; ZERO AI/model brand tokens (`WD-ATTR-002`: never write `fable`, `codex`, `claude`, `gemini`, `openai`, `anthropic`, `gpt-`, `co-authored-by`); NEVER touch frozen v1-v4 paths or files outside your exclusive write grant.
- Evidence discipline (`WD-SF-004` / `WD-SF-015`): use ONLY the 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`) and non-upgradable `L0`-`L3` tiers. NEVER upgrade `unknown`, `unsupported`, `timeout`, or `cancelled` to `passed` or `proved`. Include `git_head`, `git_tree`, `working_tree_dirty`, `run_id: "jenevelle-v5-impl-20261206"`, exact `files_sha256` for every deliverable, and clean scratch at end (reporting MiB freed). Do NOT pin `obligations_v5.mars` in non-`N09` receipts.

## Exclusive Write Grant
- `libs/jenevelle/v5_webgpu_hw`
- `tools/jenevelle-v5-hardware`
- `openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline`
- `receipts/jenevelle-v5/n07`

## Deliverables (`SWB5-081`..`SWB5-088` — Live Native Hardware WebGPU Execution)
- **Explicit Owner Authorization:** You are explicitly authorized to launch `/mnt/c/Program Files/BraveSoftware/Brave-Browser/Application/brave.exe` against the local HTTP server (`127.0.0.1`) serving the **real integrated Jenevelle v5 candidate** (`N10-B2`), using **EXCLUSIVELY** a fresh disposable profile under `C:\Users\Public\jenevelle-v5-webgpu-qa-<run>`. NEVER access, read, or copy the owner's personal Windows browser profile! Always close Brave cleanly via CDP `Browser.close` and delete the disposable profile afterward (`SWB5-086`).
1. **Live Native Hardware Shaded Execution (`SWB5-081`, `SWB5-082`, `SWB5-087`):**
   - Launch Windows 11 Brave with remote debugging (`--remote-debugging-port=<port> --user-data-dir=C:\Users\Public\jenevelle-v5-webgpu-qa-... --no-first-run --no-default-browser-check`), connect via CDP from Node (`tools/jenevelle-v5-hardware/run-native-webgpu.mjs`), and verify the real Jenevelle v5 shaded PBR WebGPU pipeline on BOTH Astral Midnight and Celestial Vellum themes!
   - Capture verbatim browser `adapter.info` (`vendor`, `architecture`, `device`, `description` — preserve empty `device`/`description` verbatim per `SPEC-R1-C01`!), `isFallbackAdapter === false`, real `GPUDevice` WGSL queue submission, non-blank shaded pixel readback & ABI sentinel readback, and host NVIDIA Blackwell graphics corroboration (`hardware_webgpu`, `L0`).
2. **Live Real `GPUDevice.destroy()` Recovery (`SWB5-083`, `SWB5-084`, `SWB5-085`):**
   - Trigger REAL `GPUDevice.destroy()` on the active native WebGPU device -> observe Dawn `device.lost` -> verify runtime refuses stale-generation handles (`v5_proofs::generation_equal` & `v5_proofs::owns_disjoint_slice`) -> verify replacement of the bound `<canvas>` with a **fresh `<canvas>`** acquiring live WebGL2 -> verify preserved focus ring, camera pose, theme, and non-blank shaded pixels after recovery!
3. **Wire `checks/acceptance/native-webgpu-hardware-pipeline` (`SWB5-081`..`088`):**
   - Verify all 8 requirements (`SWB5-081..088`) execute positive + negative controls and pass cleanly (`exit 0`, binding live `receipts/jenevelle-v5/n07/win-brave-v5-webgpu-receipt.json` & `receipts/jenevelle-v5/n07/wave3-receipt.json` with exact SHA-256s, zero personal-profile paths, zero `WD-ATTR-002` hits!).
4. Confirm disposable Windows profile deleted cleanly after `Browser.close`, clean `/home/charl/.cache/ai-scratch/v5-w3-n07`, and reply concisely with verbatim adapter facts, recovery telemetry, and receipt digests.
