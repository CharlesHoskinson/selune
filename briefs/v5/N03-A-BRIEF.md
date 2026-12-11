# Wave 1 Worker Brief — `N03-A` (`worker-03`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n03` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n03"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-03` ONLY)
- `libs/jenevelle/v5_lighting/`
- `tools/jenevelle-v5-qa/lighting/`
- `openspec/changes/jenevelle-v5/checks/acceptance/lighting-and-shadow-maps`
- `receipts/jenevelle-v5/n03/`

Read `openspec/changes/jenevelle-v5/design.md` (Lighting and shadows lines 88–97 & Coordinate conventions lines 120–133) and `openspec/changes/jenevelle-v5/specs/lighting-and-shadow-maps/spec.md` (`SWB5-021..029`).

### Deliverables (`N03-A`)
1. Create MoonBit 1.0 RC1 package `libs/jenevelle/v5_lighting/` (`moon.pkg`, `types.mbt`, `profile.mbt`, `v5_lighting_wbtest.mbt`) freezing:
   - Punctual directional/point/spot + ambient/hemisphere light types, 80 B light record (`5 vec4`), deterministic bounded `LightList` priority/importance/ID tie-break contract, 3-cascade CSM practical split (`lambda=0.5`) profile, spot perspective & point 6-face (`+X,-X,+Y,-Y,+Z,-Z`) shadow projection types, and `ShadowPlan` dependency-ordered pass descriptors.
2. Create `tools/jenevelle-v5-qa/lighting/shadow-profile.json` freezing per-backend & per-depth-format (`depth32float` WebGPU, `DEPTH_COMPONENT24` WebGL2) depth bias, normal-offset slope bias, PCF footprint, edge-band exclusion masks, caster test contract, plus forced-zero-bias (acne) and forced-excess-bias (peter-panning) negative control definitions.
3. Run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` and generate fresh `pkg.generated.mbti` via `moon info --frozen`.
4. Write `receipts/jenevelle-v5/n03/wave1-receipt.json` with exact SHA-256 digests, test counts, positive + negative control summary, and `verdict: "passed"`, `evidence_tier: "L0"`.
