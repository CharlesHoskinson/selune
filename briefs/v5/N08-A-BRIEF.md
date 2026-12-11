# Wave 1 Worker Brief — `N08-A` (`worker-08`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n08` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n08"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-08` ONLY)
- `tools/jenevelle-v5-browserstack/`
- `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix`
- `receipts/jenevelle-v5/n08/`

Read `openspec/changes/jenevelle-v5/design.md` (BrowserStack execution and credential boundary lines 186–208) and `openspec/changes/jenevelle-v5/specs/browserstack-cross-os-gpu-matrix/spec.md` (`SWB5-101..106`).
CRITICAL OWNER RULING (`OR-05`): Keep everything **100% host-agnostic** — ZERO references to `odin`, GNOME Keyring, `secret-tool`, or `secret-form-keyring` anywhere!

### Deliverables (`N08-A` — Includes `FABLE-R2-L02` Resolution!)
1. Create `tools/jenevelle-v5-browserstack/matrix-plan.json` enumerating all 8 stable rows (`win11-chrome-wgpu`, `win11-chrome-gl`, `win11-edge-wgpu`, `win11-edge-gl`, `macos-safari-wgpu`, `macos-chrome-wgpu`, `ios-safari-real`, `android-chrome-real`) with explicit client (`webdriver` for Safari rows; `playwright` for Chromium/CSP comparison rows), requested capability tuples, and terminal-status schema.
2. Create `tools/jenevelle-v5-browserstack/launcher-seam.mjs` & `tools/jenevelle-v5-browserstack/csp-capture-contract.json`:
   - Environment-only credential boundary (`BROWSERSTACK_USERNAME` & `BROWSERSTACK_ACCESS_KEY` exclusively from injected process environment, noninteractive closed stdin, sanitized child start-ack, exit `75` -> `credential_launcher_locked`, unstartable launcher ENOENT or other non-zero -> `credential_launcher_error`, missing/empty env -> `credential_environment_missing`; ZERO session requests, ZERO retries, ZERO prompts, strict redaction of values and derived Basic auth tokens).
   - **Per `FABLE-R2-L02`:** Define the concrete Safari W3C WebDriver diagnostic capture mechanism (early same-origin bootstrap listener buffering `securitypolicyviolation`, `error`, and `unhandledrejection` events in page memory read via WebDriver Execute Script BEFORE any screenshot call, plus optional fixture-server `/csp-report` endpoint, recording `console_text: "unavailable_webdriver"` when WebDriver provides no native console endpoint) AND strict separation of post-screenshot `tool_injected_style` on Playwright WebKit comparison rows.
3. Run offline unit self-test (`node tools/jenevelle-v5-browserstack/launcher-seam.mjs --self-test` — ZERO live BrowserStack sessions in Wave 1!) verifying positive env-injection, exit-75, ENOENT/exit-2, missing/empty env, poisoned-file refusal, and redaction controls.
4. Write `receipts/jenevelle-v5/n08/wave1-receipt.json` with exact SHA-256 digests, self-test counts, and `verdict: "passed"`, `evidence_tier: "L0"`.
