# Wave 1 Worker Brief — `N06-A` (`worker-06`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n06` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n06"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-06` ONLY)
- `libs/jenevelle/v5_lookdev/`
- `tools/jenevelle-v5-lookdev/`
- `receipts/jenevelle-v5/n06/`

Read `openspec/changes/jenevelle-v5/design.md` (Blender paired shade comparison lines 134–162) and `openspec/changes/jenevelle-v5/specs/hdr-post-processing-and-lookdev/spec.md` (`SWB5-068..071`).

### Deliverables (`N06-A` — Includes `FABLE-R2-M01` Resolution!)
1. Create MoonBit 1.0 RC1 package `libs/jenevelle/v5_lookdev/` (`moon.pkg`, `types.mbt`, `calibration_schema.mbt`, `v5_lookdev_wbtest.mbt`) freezing:
   - Full `LookdevCaptureIdentity` (scene/asset digest, renderer profile digest, fixture/mask digests, clip, rational sample, camera transform, resolution, HDR env, lights, exposure, primaries, transfer, tonemapper), `LookdevMetricRecord` (mean/max linear RGB, CIEDE2000 on D65 Lab, local Gaussian `1 - SSIM`), six-pair positive calibration structure (`T0/T1`, `B0/B1`, `T0/B0`, `T0/B1`, `T1/B0`, `T1/B1`), and midpoint threshold `(P + N) / 2` with `P < N` guard.
2. Create `tools/jenevelle-v5-lookdev/calibration-procedure.json` pinning Blender 5.3.0 (`baaa36cb...`) Cycles & EEVEE profiles, Three.js (`fd2bd09ef8`) reference profile, all 5 fixtures (Macbeth chart, Grayball, Chrome sphere, Material ball, Animated asymmetric rig), AND **per `FABLE-R2-M01`**: map a concrete pinned single-fault magnitude to **EVERY required ROI** (adding pinned faults for Chrome sphere: env yaw `+15 deg` / specular mip bias `+1`; Material ball texture-lobe ROI: swapped base-color sRGB/linear transfer; Animated asymmetric rig shade & caster ROIs: `-30%` key light intensity / disabled primary shadow caster — in addition to the 4 baseline faults in `design.md:154-160`), ensuring ZERO unmapped ROIs!
3. Run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` and generate fresh `pkg.generated.mbti` via `moon info --frozen`.
4. Write `receipts/jenevelle-v5/n06/wave1-receipt.json` with exact SHA-256 digests, test counts, positive + negative control summary, and `verdict: "passed"`, `evidence_tier: "L0"`.
