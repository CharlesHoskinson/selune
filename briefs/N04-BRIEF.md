# Worker N04 (`worker-04`) Brief — Formal Chain (`Quint`, `moon prove`, `Lean 4`, `MARS`)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, `/home/charl/code/selune/skills/formal-swarm/SKILL.md` (if present) or `/home/charl/.gemini/skills/formal-swarm/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/spec/jenevelle_v4`
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_proofs`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/obligations_v4.mars`
- `/home/charl/code/jenevelle-threejs/v4-integration/spec/JenevelleV4Kernels.lean`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-04`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/obligations_v4.mars` (read all model rows & key impl rows)
- `/home/charl/code/jenevelle-threejs/v4-integration/spec/jenevelle_v3/` (mirror existing Quint style, IR & mutants layout)
- `/home/charl/code/jenevelle-threejs/v4-integration/spec/JenevelleV3Kernels.lean` & `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/proofs/` (mirror existing dual-prelude `moon prove` and Lean 4 style)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 129-145)

## Deliverables (Wave 1: `V4-N04-FORMAL-INIT`)
1. **Quint Models + Pinned Raw IR + Strict Single-Fault Mutants (`spec/jenevelle_v4/`):**
   Inspect every `scope model` row in `obligations_v4.mars` (13 model rows: `SceneGraphModel`, `AnimationTransitionModel`, `WorkerReplyModel`, `RendererBackendModel`, `RendererRecoveryModel`, `ArenaLeaseModel`, `GlbAccessorModel`, `MotionReviewModel`, `BlenderJobModel`, `PublicationModel`, `HotReloadModel`, plus any remaining model rows in `obligations_v4.mars`).
   - Author clean, non-vacuous Quint v0.35.0 models (`spec/jenevelle_v4/*.qnt`), each with:
     - Ordered safety invariants matching the EARS/MARS claims
     - At least one non-trivial reachability witness (`quint run --invariant=<negated_witness>` finds reachable target state!)
     - Raw compiled IR (`quint compile ... --out spec/jenevelle_v4/ir/<model>.ir.json`)
     - At least one focused single-fault mutant per safety invariant under `spec/jenevelle_v4/mutants/`, verified via `quint run` to produce `counterexample`!
   - Run all Quint typechecks, positive simulations, reachability witnesses, and mutant checks inside `systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- ...`.
2. **Dual-Prelude MoonBit Proof Kernels (`libs/jenevelle/v4_proofs/`):**
   - `moon.pkg` with `proof_enabled = true` (mirroring `libs/jenevelle/proofs/moon.pkg`).
   - Write pure verified arithmetic & state-transition proof kernels for v4:
     - Scene graph parent-index acyclicity / topological order bounds (`v4_parent_valid`, `v4_topo_step_valid`)
     - Staging arena subtraction-based slice bounds & alignment & lease ownership fencing (`v4_slice_fits`, `v4_lease_transition_ok`)
     - Worker ticket generation/epoch/revision admission (`v4_worker_ticket_admit`)
     - GLB header/chunk/accessor stride overflow-safe byte-span arithmetic (`v4_glb_header_valid`, `v4_accessor_span_fits`)
     - Rational frame clock & review revision binding (`v4_rational_valid`, `v4_review_matches`)
     - Blender attempt settlement & monotonic publication/rollback (`v4_job_settle_valid`, `v4_publish_cas_valid`)
   - Prove 100% of goals under **BOTH** preludes:
     - Default mathematical prelude: `moon prove --frozen --deny-warn --target-dir /home/charl/.cache/ai-scratch/v4-build-worker-04 v4_proofs`
     - Machine-int prelude: `MOON_PROVE_PRELUDE_OVERRIDE=/home/charl/.moon/lib/prelude_proof_machine_int moon prove --frozen --deny-warn --target-dir /home/charl/.cache/ai-scratch/v4-build-worker-04 v4_proofs`
   - Also pass `moon check --frozen --deny-warn` & `moon test --frozen --deny-warn` on `js`, `native`, `wasm-gc`.
3. **Lean 4.35.0 Kernel Proofs (`spec/JenevelleV4Kernels.lean`):**
   - Author zero-`sorry` Lean 4 theorems (using standard axioms only, verified via `#print axioms`) covering the v4 model safety invariants and kernel predicates, INCLUDING explicit reachability witnesses AND one drop countermodel (`example ... := by ...`) per necessary premise!
   - Verify with `cd /home/charl/code/jenevelle-threejs/v4-integration/spec && systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -- lake env lean JenevelleV4Kernels.lean` (do NOT edit `spec/lakefile.toml` — coordinator/integrator handles shared manifest registration if needed, or verify standalone compilation via `lake env lean`).
4. **Keep `obligations_v4.mars` syntactically & coverage valid:**
   - Attach verified Quint model/mutant/IR artifacts and Lean/proof bindings incrementally ONLY for what was actually executed and proved in Wave 1; leave Wave 2/3 production-code bindings explicitly `open` until `V4-N04-FORMAL-CLOSURE`!
   - Run `/home/charl/code/selune/bin/selune mars check /home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/obligations_v4.mars --fresh` and `coverage --fresh` (must remain `0` diagnostics, `74/74` coverage!).
5. **Write `spec/jenevelle_v4/receipt.json`** with honest L1/L2/L3 tiers, exact verdicts, raw command outputs, and SHA-256 digests.
