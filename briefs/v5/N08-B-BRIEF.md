# Wave 2 Brief — `N08-B` (`worker-08`: Host-Agnostic BrowserStack Cloud Runner, Local Tunnel Sentinel & Controls)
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

## Exclusive Write Grant
- `tools/jenevelle-v5-browserstack`
- `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix`
- `receipts/jenevelle-v5/n08`

## Spec Requirements Owned (`SWB5-101`..`SWB5-106`) — STRICTLY HOST-AGNOSTIC (`OR-05`) & ZERO LIVE SESSIONS IN `N08-B`
Read `openspec/changes/jenevelle-v5/specs/browserstack-cross-os-gpu-matrix/spec.md`, `tools/jenevelle-v5-browserstack/matrix-plan.json` (`8b1feb37...`), and `tools/jenevelle-v5-browserstack/csp-capture-contract.json` (`ada944ec...`) before coding.
- **CRITICAL (`OR-05`):** Jenevelle v5 MUST remain 100% host-agnostic. NEVER reference `odin`, GNOME Keyring, `secret-tool`, `secret-form-keyring`, or host-specific credential stores anywhere in `tools/jenevelle-v5-browserstack/`, acceptance runners, or receipts. Read `BROWSERSTACK_USERNAME` and `BROWSERSTACK_ACCESS_KEY` exclusively from injected process environment.
- **CRITICAL (Sequential Plan & Secret Hygiene):** Account allows `1` parallel session -> execute matrix rows strictly sequentially (`concurrency = 1`). Never pass `binarypath` to `browserstack-local` unless verified present on disk; redact username, access key, and base64 HTTP Basic tokens across ALL stdout, stderr, error objects, and receipts!
- **CRITICAL (No Live Cloud Sessions in `N08-B`):** Test all runner paths, local sentinel, launcher failure/missing-env settlement, W3C WebDriver protocol driver, Safari CSP bootstrap (`SPEC-R2-L02`), redaction, and teardown deterministically offline / against local loopback mock WebDriver & HTTP endpoints in `N08-B`! Live BrowserStack sessions run ONLY in Wave 3 `N08-C`.
1. Implement the complete production cloud runner (`tools/jenevelle-v5-browserstack/run-cloud-matrix.mjs` + supporting `.mjs` modules):
   - `SWB5-101` / `SWB5-102`: External credential launcher wrapper & env-only validation (closed stdin, exit-75 locked / ENOENT / exit-2 / missing or empty env settles every unstarted row as `unknown` + `blocked`, zero session requests, zero retries, zero secret prompts).
   - `SWB5-103`: Full enumeration of all required OS/browser/real-device rows from `matrix-plan.json` (rejecting emulated iOS or dropped rows).
   - `SWB5-104`: Observed renderer/adapter evidence classifier (strictly separating `hardware_webgpu`, `software_webgpu`, `webgl2_fallback`, `inconclusive` from observed telemetry — never from requested capabilities).
   - `SWB5-105`: Pixel, timing, and `SPEC-R2-L02` Safari W3C WebDriver early same-origin CSP bootstrap + pre-screenshot drain + optional `/csp-report` + separate Playwright WebKit `tool_injected_style` classification.
   - `SWB5-106`: Strict terminal matrix completeness, local tunnel sentinel start/verify/stop, and explicit session teardown status recording.
2. Run offline integration/protocol tests (`node tools/jenevelle-v5-browserstack/run-cloud-matrix.mjs --self-test` against loopback mock endpoints, `0` live BrowserStack calls) covering every positive & negative control across `SWB5-101..106`.
3. Write `receipts/jenevelle-v5/n08/wave2b-receipt.json` with SHA-256s, test counts, `0` OR-05 host-coupling hits, `0` `WD-ATTR-002` hits, and `live_sessions_started: 0`. Clean `/home/charl/.cache/ai-scratch/v5-w2b-n08`.
