# Wave 1 Worker Brief — `N10-A` (`worker-10`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n10` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n10"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-10` ONLY)
- `libs/jenevelle/v5_render/`
- `libs/jenevelle/v5_browser/`
- `tools/jenevelle-v5-qa/integration/`
- `openspec/changes/jenevelle-v5/checks/requirement`
- `openspec/changes/jenevelle-v5/checks/acceptance/render-contracts-and-release`
- `receipts/jenevelle-v5/n10/`
- `libs/jenevelle/moon.mod`
- `tools/jenevelle-v5-qa/browser-harness.mjs`
- `tools/jenevelle-v5-qa/server.mjs`
- `tools/jenevelle-v5-qa/package.json`
- `tools/jenevelle-v5-qa/package-lock.json`
- `tools/jenevelle-v5-qa/loader-budget.mjs`

Read `openspec/changes/jenevelle-v5/design.md` (Browser startup and qualifications lines 163–177) and `openspec/changes/jenevelle-v5/specs/render-contracts-and-release/spec.md` (`SWB5-123..125`, `127`).

### Deliverables (`N10-A` — Critical Wave 1 Shared Harness & `16,384 B` Brotli Stub Gate!)
1. Verify `libs/jenevelle/moon.mod` remains clean and compatible with all `v5_*` subpackages (do NOT modify v1–v4 frozen package code).
2. Create starter MoonBit 1.0 RC1 interface packages `libs/jenevelle/v5_render/` and `libs/jenevelle/v5_browser/` (`moon.pkg`, `types.mbt`, `v5_*_wbtest.mbt`) defining the v5 integration frame-input tuple `(tree, scene_revision, artifact_sha256, clip, rational_sample, scene_ticket, renderer_generation, profile_sha256)` and deferred manifest root-digest verification types; check/test across `js`, `native`, `wasm-gc` and run `moon info --frozen`.
3. Create the shared QA root harness under `tools/jenevelle-v5-qa/` (for all other workers to import read-only, reusing the existing system Playwright without installing redundant multi-GB browsers!):
   - `package.json`, `package-lock.json`, `browser-harness.mjs`, `server.mjs` (strict CSP, semantic SSR + static checkpoint + content-addressed deferred chunks), and `loader-budget.mjs`.
4. **Wave 1 Mandatory Brotli q11/w22 Stub Loader Gate (`FABLE-M05` / `SWB5-124`):**
   - Measure the inherited RC4 roots (`16,237 B` baseline) AND the new v5 eager stub loader (carrying one SHA-256 root digest + one post-hydration deferred-manifest trigger, keeping ALL v5 shader/IBL/recovery/post code strictly deferred!) at **Brotli quality 11 / window 22** on BOTH flavors (`app_fast` and `app_baseline`).
   - Verify BOTH flavors stay strictly **`<= 16,384 B`** (delta `<= 147 B`) AND verify zero eager import edges into any deferred module!
5. Write `receipts/jenevelle-v5/n10/wave1-receipt.json` with exact measured RC4 bytes, v5 stub bytes, delta per flavor, SHA-256s of all shared harness files & `.mbti` files, positive + negative controls (eager-edge detection & over-cap rejection), and `verdict: "passed"`, `evidence_tier: "L0"`.
