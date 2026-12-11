# Wave 2 Brief — `N07-B` (`worker-07`: Native WebGPU Submission, Qualified Evidence & Real Device-Loss Recovery)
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

- **Required `v5_proofs` symbols:** `generation_equal`, `owns_disjoint_slice` (called directly on production GPU device-generation resource fencing and command/buffer slice ownership admission!).
## Exclusive Write Grant
- `libs/jenevelle/v5_webgpu_hw`
- `tools/jenevelle-v5-hardware`
- `openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline`
- `receipts/jenevelle-v5/n07`

## Spec Requirements Owned (`SWB5-081`..`SWB5-088`)
Read `openspec/changes/jenevelle-v5/specs/native-webgpu-hardware-pipeline/spec.md` and `openspec/changes/jenevelle-v5/design.md` (Native WebGPU Hardware section) before coding.
1. Implement production WebGPU hardware lifecycle, submission fencing, and recovery runtime in `libs/jenevelle/v5_webgpu_hw/`:
   - `SWB5-081` / `SWB5-087`: Preserve verbatim browser `adapter.info` (`vendor`, `architecture`, `device`, `description` — empty `device`/`description` preserved verbatim per `SPEC-R1-C01`), corroborate with host/provider graphics telemetry, classify exact evidence class (`hardware_webgpu`, `software_webgpu`, `webgl2_fallback`, `inconclusive`), and bind every receipt to observed run identity.
   - `SWB5-082`: Native WGSL shaded pipeline submission & pixel/sentinel readback contract (verifying real `GPUDevice` queue submission, non-blank shaded output, and ABI sentinel readback).
   - `SWB5-083`: Real `GPUDevice.destroy()` -> `device.lost` recovery state machine restoring the active scene snapshot (camera pose, focus ring, theme, active material/environment generation) through the profiled fallback chain onto a **fresh replacement `<canvas>`** (never reusing a WebGPU-bound canvas for WebGL2!).
   - `SWB5-084`: Stale GPU resource refusal calling `v5_proofs::generation_equal` and `v5_proofs::owns_disjoint_slice` on every resource submission (rejecting any handle/slice from a retired or mismatched device generation).
   - `SWB5-085`: Post-binding WebGPU startup failure recovery onto a fresh replacement `<canvas>` for WebGL2.
   - `SWB5-086` / `SWB5-088`: Disposable Windows Brave hardware runner (`tools/jenevelle-v5-hardware/run-native-webgpu.mjs`) using ONLY a disposable profile under `C:\Users\Public\jenevelle-v5-webgpu-qa-*` (NEVER accessing the owner's personal profile!), clean CDP `Browser.close` teardown, and honest `unknown` / inconclusive reporting when no eligible native GPU session is available. Note: **DO NOT launch live Windows Brave yet in `N07-B`** (live hardware execution is Wave 3 `N07-C` after `N10-B2` assembles the candidate!).
2. Verify `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, `moon info --frozen` across `js`, `native`, `wasm-gc` + offline runner self-tests (`--self-test`, zero live Windows Brave launch).
3. Write `receipts/jenevelle-v5/n07/wave2b-receipt.json` with SHA-256s, exact `v5_proofs::generation_equal` & `v5_proofs::owns_disjoint_slice` production call-site `file:line` locations, test counts, and `0` `WD-ATTR-002` hits. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n07`.
