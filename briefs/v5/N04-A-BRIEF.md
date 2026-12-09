# Wave 1 Worker Brief — `N04-A` (`worker-04`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n04` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n04"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-04` ONLY)
- `libs/jenevelle/v5_ibl/`
- `tools/jenevelle-v5-qa/ibl/`
- `openspec/changes/jenevelle-v5/checks/acceptance/ibl-and-pmrem-environments`
- `receipts/jenevelle-v5/n04/`

Read `openspec/changes/jenevelle-v5/design.md` (Environment and PMREM lines 98–105) and `openspec/changes/jenevelle-v5/specs/ibl-and-pmrem-environments/spec.md` (`SWB5-041..048`).

### Deliverables (`N04-A`)
1. Create MoonBit 1.0 RC1 package `libs/jenevelle/v5_ibl/` (`moon.pkg`, `types.mbt`, `rgbe_fixtures.mbt`, `v5_ibl_wbtest.mbt`) freezing:
   - `EnvironmentSource`, `EnvironmentGenerationKey` (HDR digest, orientation, exposure, cube resolution, sample-table & LUT digests, backend, device generation), `EnvironmentPlan`, `AnalyticHemisphereProfile`, `HalfFloatClampStats` (clamping finite values to `[-65504, 65504]` matching `three.js/src/extras/DataUtils.js:147-156` with exact clamp count), and deferred chunk identity manifest types.
2. Create `tools/jenevelle-v5-qa/ibl/rgbe-fixtures.json` & real synthetic binary `.hdr` fixtures (valid uncompressed, valid RLE, outdoor sun texel with exactly 1 finite component `> 65504`, plus malformed/truncated/nonfinite negative controls).
3. Run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` and generate fresh `pkg.generated.mbti` via `moon info --frozen`.
4. Write `receipts/jenevelle-v5/n04/wave1-receipt.json` with exact SHA-256 digests, test counts, positive + negative control summary, and `verdict: "passed"`, `evidence_tier: "L0"`.
