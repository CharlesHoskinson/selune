# Wave 1 Worker Brief — `N09-A` (`worker-09`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/.gemini/skills/wsl/SKILL.md`, `/home/charl/workflowskills/skills/warden-silverfire/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-06`).

- **Workspace Root:** `/home/charl/code/jenevelle-threejs/v4-integration` (branch `jenevelle-v5-dev`, G0 base `c6aaaa1d`)
- **Run ID:** `jenevelle-v5-impl-20261206` · **Wave 1 (Interface & Formal-Kernel Freeze)**
- **Strict Rules:** Write ONLY inside your exclusive grant paths below. Never touch `/home/charl/code/selune/`, `held_out_tests/`, v1–v4 ledgers/packages, or `openspec/changes/jenevelle-v5/tasks.md` checkboxes. Zero `.py` files under `libs/`, `skills/`, `spec/` (outside `.lake`). Zero `moon.pkg.json` (DSL `moon.pkg` only). Zero AI authorship attribution. Use exact 10-value verdict vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
- **Build & Memory Cap:** Run heavy commands under `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...` with `--target-dir /home/charl/.cache/ai-scratch/v5-w1-n09` and clean that scratch dir using literal `rm -rf "/home/charl/.cache/ai-scratch/v5-w1-n09"` at end, reporting MiB/GiB freed.

## Exclusive Write Grants (`worker-09` ONLY)
- `libs/jenevelle/v5_proofs/`
- `spec/jenevelle_v5/`
- `spec/JenevelleV5Kernels.lean`
- `spec/JenevelleProofAudit.lean`
- `spec/ProofAudit.lean`
- `spec/lakefile.toml`
- `spec/lake-manifest.json`
- `openspec/changes/jenevelle-v5/obligations_v5.mars`
- `tools/jenevelle-v5-qa/proofs/`
- `receipts/jenevelle-v5/n09/`

Read `openspec/changes/jenevelle-v5/design.md` (Formal plan and claim limits lines 209–266), `/home/charl/code/selune/skills/spec/SKILL.md`, and `/home/charl/workflowskills/skills/formal-swarm/SKILL.md`.

### Deliverables (`N09-A` — CRITICAL SILVERFIRE FORMAL METHODS WAVE 1!)
**PRIORITY ORDER (per Fable Coordinator Note):** Build and verify Step 1 (`libs/jenevelle/v5_proofs/`) FIRST so Wave 2 workers can import them immediately, then complete Step 2 (all 9 Quint models + 25 strict mutants)!
1. **Callable Dual-Prelude Production Kernels (`libs/jenevelle/v5_proofs/`, `proof_enabled = true` in `moon.pkg`):**
   - Implement ALL 8 exact public functions specified in `design.md:251-260`:
     1. `align_up_checked` (`SWB5-011`, `121`)
     2. `checked_record_offset` (`SWB5-011`, `121`)
     3. `owns_disjoint_slice` (`SWB5-023`, `027`, `028`)
     4. `fits_byte_budget` (`SWB5-023`, `047`)
     5. `graph_admissible` (`SWB5-061`, `062`, `063`, `072`)
     6. `capture_identity_equal` (`SWB5-068`)
     7. `generation_equal` (`SWB5-045`, `072`, `084`)
     8. `can_attach_evidence` (`SWB5-127`)
   - Verify with `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` across `js`, `native`, `wasm-gc` (including positive + individual one-premise drop witnesses for ALL 8 functions!), generate `pkg.generated.mbti` via `moon info --frozen`, AND run **BOTH `moon prove` preludes**:
     - Default prelude: `moon prove --frozen --deny-warn --target-dir /home/charl/.cache/ai-scratch/v5-w1-n09 v5_proofs`
     - Machine-int prelude: `MOON_PROVE_PRELUDE_OVERRIDE=/home/charl/.moon/lib/prelude_proof_machine_int moon prove --frozen --deny-warn --target-dir /home/charl/.cache/ai-scratch/v5-w1-n09 v5_proofs`
   - Save raw prelude logs under `receipts/jenevelle-v5/n09/moon-prove-{default,machine-int}.log`.
2. **All 9 Quint Models & All 25 Single-Fault Mutants (`spec/jenevelle_v5/<module>/<module>.qnt` & `mutants/*.qnt`):**
   - Author all 9 Quint 0.35.0 models matching the exact module names, invariant names & order (`inv_*`, followed by `inv_all`), reachability witnesses, and **exact 25 single-fault mutant paths** listed in `design.md:213-243`:
     - `material_admission` (3 mutants), `light_budget` (3), `environment_publication` (3), `post_graph` (4), `capture_pair` (2), `gpu_lifecycle` (3), `cloud_evidence` (5 — keeping SWB5-081 native classifier and SWB5-104 cloud settlement strictly separate!), `progressive_startup` (1), `evidence_gate` (1).
   - Exercise every model + witness + mutant via `quint run` (capped in `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G`), confirming EVERY base model holds all invariants + reaches its witness, and EVERY ONE of the 25 single-fault mutants violates its exact targeted invariant + `inv_all` (`25/25` `counterexample`!).
3. Write `receipts/jenevelle-v5/n09/wave1-receipt.json` with exact SHA-256 digests of `v5_proofs/pkg.generated.mbti`, both `moon prove` logs, all 9 `.qnt` files, all 25 mutant `.qnt` files, `verdict: "passed"`, `evidence_tier: "L2"` (for dual-prelude `v5_proofs`) and `"L1"` (for Quint + 25 mutants). Do NOT touch `obligations_v5.mars` or `ProofAudit.lean` until `N09-B` / `N09-B2`!
