# Wave 1 Worker Brief — `N02-A` (`worker-02`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n02` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n02"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-02` ONLY)
- `libs/jenevelle/v5_shader/`
- `tools/jenevelle-v5-qa/shader/`
- `receipts/jenevelle-v5/n02/`

Read `openspec/changes/jenevelle-v5/design.md` (Material semantics and ABI lines 47–87 & Backend coordinate and depth conventions lines 120–133) and `openspec/changes/jenevelle-v5/specs/render-contracts-and-release/spec.md` (`SWB5-121`, `SWB5-122`).

### Deliverables (`N02-A` — Critical Wave 1 Fan-Out Unblocker!)
1. Create MoonBit 1.0 RC1 package `libs/jenevelle/v5_shader/` (`moon.pkg`, `abi.mbt`, `unit_budget.mbt`, `conventions.mbt`, `v5_shader_wbtest.mbt`) freezing:
   - Canonical 256 B little-endian all-`vec4` material UBO layout (offsets `0..240`), 48 B UV table entry (max 14 entries = 672 B at WGSL group 1 binding 1 / GLSL binding point 5; material UBO at group 1 binding 0 / GLSL point 4), 80 B light record (5 `vec4`), logical groups 0–3.
   - Fragment texture & sampler unit budget table (`<= 16` units each): units `0..10` material (with mixed packing rules: AO R -> metallic-roughness R, sheen roughness -> sheen color A, specular factor -> specular color A), units `11..13` IBL (irradiance, PMREM, BRDF LUT), unit `14` shadow depth array, **and per `FABLE-R2-L01`: assign unit `15` to the SSAO result in opaque variants (free because opaque snapshot binds ONLY in foreground transmissive/blended passes, which stay at `<= 16` without sampling SSAO!)**.
   - Explicit WebGPU `[0, 1]` vs WebGL2 `[-1, 1]` clip-space Z projection matrices, depth compare/clear, render-target V-flip, cube-face directions (`+X,-X,+Y,-Y,+Z,-Z`), and shadow depth formats (`depth32float` vs `DEPTH_COMPONENT24`).
2. Emit frozen machine-readable `tools/jenevelle-v5-qa/shader/abi-descriptor.json` and golden test vectors (`tools/jenevelle-v5-qa/shader/abi-vectors.json`, including positive & over-budget/duplicate-sampler negative vectors) for downstream workers (`N01-B`, `N03-B`, `N04-B`, `N05-B`, `N07-B`, `N09-B`, `N10-B`) to consume by SHA-256 digest!
3. Run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` and generate fresh `pkg.generated.mbti` via `moon info --frozen`.
4. Write `receipts/jenevelle-v5/n02/wave1-receipt.json` with exact SHA-256 digests of `abi-descriptor.json`, `abi-vectors.json`, `pkg.generated.mbti`, positive + negative controls, and `verdict: "passed"`, `evidence_tier: "L0"`.
