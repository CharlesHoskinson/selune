# Wave 1 Worker Brief — `N05-A` (`worker-05`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n05` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n05"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-05` ONLY)
- `libs/jenevelle/v5_postfx/`
- `tools/jenevelle-v5-qa/postfx/`
- `openspec/changes/jenevelle-v5/checks/acceptance/hdr-post-processing-and-lookdev`
- `receipts/jenevelle-v5/n05/`

Read `openspec/changes/jenevelle-v5/design.md` (Linear HDR and post graph lines 106–119) and `openspec/changes/jenevelle-v5/specs/hdr-post-processing-and-lookdev/spec.md` (`SWB5-061..067`, `072`).

### Deliverables (`N05-A`)
1. Create MoonBit 1.0 RC1 package `libs/jenevelle/v5_postfx/` (`moon.pkg`, `types.mbt`, `graph_schema.mbt`, `v5_postfx_wbtest.mbt`) freezing:
   - Typed pass graph IR (`PostPassNode`, `AttachmentHandle`, `PostPlan`, `TargetProfile`, `ToneMapOperator`: `AgX`/`ACESFilmic`/`Neutral`/`Reinhard`, `OptionalPassDecision`), encoding the exact pass order from `design.md:108-112` (opaque/masked MSAA -> opaque color snapshot resolve -> separate single-sample SSAO replay -> transmissive/transparent foreground in original MSAA color+depth -> final color resolve -> scene-linear bloom -> tone mapping -> optional SDR AA -> single sRGB presentation).
   - Explicit capability probe schema (`rgba16float` / `RGBA16F` + `HALF_FLOAT` + renderability/blending/resolve/completeness) and graph hazard error types (unresolved read, cycle, read/write attachment feedback, early resolve, MSAA depth blit refusal).
2. Create `tools/jenevelle-v5-qa/postfx/post-fixture-schema.json` pinning the silhouette-edge MSAA + transmissive + blended + SSAO fixture schema and positive/negative graph test vectors.
3. Run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` and generate fresh `pkg.generated.mbti` via `moon info --frozen`.
4. Write `receipts/jenevelle-v5/n05/wave1-receipt.json` with exact SHA-256 digests, test counts, positive + negative control summary, and `verdict: "passed"`, `evidence_tier: "L0"`.
