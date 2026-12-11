# Wave 1 Worker Brief — `N01-A` (`worker-01`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n01` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n01"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-01` ONLY)
- `libs/jenevelle/v5_material/`
- `tools/jenevelle-v5-qa/material/`
- `openspec/changes/jenevelle-v5/checks/acceptance/pbr-materials-and-extensions`
- `receipts/jenevelle-v5/n01/`

Read `openspec/changes/jenevelle-v5/design.md` (Material semantics and ABI, lines 32–66) and `openspec/changes/jenevelle-v5/specs/pbr-materials-and-extensions/spec.md` (`SWB5-001..003`, `005..008`, `010`).

### Deliverables (`N01-A`)
1. Create MoonBit 1.0 RC1 package `libs/jenevelle/v5_material/` (`moon.pkg` DSL, `types.mbt`, `schema.mbt`, `v5_material_wbtest.mbt`) defining the frozen immutable `MaterialIR`, per-slot `UvBinding`, `AlphaMode`, `ExtensionFlags`, `MaterialRefusal` (with field-path diagnostics), and glTF 2.0 channel/default/extension constants matching `design.md:36-65` (core metallic-roughness, MikkTSpace tangent contract, `KHR_texture_transform`, clearcoat, transmission/volume/IOR, specular, sheen, emissive_strength, unlit).
2. Create `tools/jenevelle-v5-qa/material/fixture-schema.json` pinning positive + malformed glTF material fixture schemas (including unsupported required extensions, NaN/Inf/out-of-range fields, invalid enum/ordinals).
3. Run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` and generate fresh `pkg.generated.mbti` via `moon info --frozen`.
4. Write `receipts/jenevelle-v5/n01/wave1-receipt.json` with exact SHA-256 digests of `pkg.generated.mbti`, `fixture-schema.json`, test counts, positive + negative control summary, and `verdict: "passed"`, `evidence_tier: "L0"`.
