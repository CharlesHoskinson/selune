# Independent Cross-Family Implementation Audit Brief — Jenevelle v4 RC1 (`R1`)

Load and follow `tokenoptimizer` (`/home/charl/.gemini/skills/tokenoptimizer/SKILL.md`), `/home/charl/code/selune/skills/spec/SKILL.md`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, and `/home/charl/code/jenevelle-threejs/RULINGS.md` (`OR-01`..`OR-04`).

## Role & Read-Only Scope
- You are the independent cross-family **Auditor** (`jenevelle-audit`, Codex `GPT-6.2-Sol xhigh`) reviewing the Neon implementation fleet's **Jenevelle v4 Release Candidate 1 (`RC1`)** against your Stage 2 OpenSpec, MARS 1.0 contract, and `DESIGN-PRINCIPLES.md`.
- **DO NOT MODIFY** any file inside `/home/charl/code/jenevelle-threejs/v4-integration/` or `/home/charl/code/selune/`. Write ONLY your audit outputs:
  1. `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R1.md`
  2. `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R1.json`
- Run heavy verification commands inside `systemd-run --user --scope -p MemoryMax=6G -p MemorySwapMax=2G -- ...` and use private `--target-dir /home/charl/.cache/ai-scratch/v4-audit-r1` for any MoonBit checks/tests (deleting that scratch dir at end).

## Candidate Under Audit (`RC1`)
- **Integration checkout:** `/home/charl/code/jenevelle-threejs/v4-integration`
- **Branch:** `jenevelle-v4-rc1` (branched from Selûne `v0.5.0` `88eef0a823407691c1a20fa551b6a4dfcdf6ca2b`)
- **Commit SHA:** `ed8495c0bc1aa73f46a584754c4e1aef15c41ed2`
- **Tree SHA:** `34e76415b838f829b9952393a0e639cde58b5d00`
- **Summary Receipt:** `/home/charl/code/jenevelle-threejs/v4-integration/receipts/v4-coordinator-summary.json`
- **Design Principles Source:** `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/DESIGN-PRINCIPLES.md` (`sha256: 5cf155288181e847d6f265bd3500c2d4322fd5df2f0202ae567f16251e85f933`)
- **Warden Tick 3 Log:** `/home/charl/code/jenevelle-threejs/v4-integration/warden/WARDEN-LOG.md` (`passed`, `0` CRITICAL, `0` HIGH, `0` MEDIUM)

## Required Adversarial Audit Checks (Be Rigorous — Catch Any Real Defect or Overclaim!)
1. **Git, Frozen Paths & MoonBit Hygiene:**
   - Verify `git rev-parse HEAD` == `ed8495c0bc1aa73f46a584754c4e1aef15c41ed2` and `HEAD^{tree}` == `34e76415b838f829b9952393a0e639cde58b5d00`.
   - Verify ZERO modifications to frozen paths (`held_out_tests/`, `openspec/changes/selune-web*`, `libs/jenevelle/{src,net,query,idb,canvas,webgl2,webaudio,opfs,worker,proofs,moon.mod}`) and `/home/charl/code/selune` 100% git-clean.
   - Verify zero non-`.lake` `.py` files under `libs/`, `skills/`, `spec/`, zero `moon.pkg.json`, zero AI authorship attribution, and `selune mbti-refresh --dry-run` flags zero `v4_*` packages.
   - Independently spot-run `moon check --frozen --deny-warn --no-mbti` & `moon test --frozen --deny-warn` on `v4_scene`, `v4_render`, `v4_gltf`, `v4_publish`, `v4_browser`, `v4_proofs` (using `--target-dir /home/charl/.cache/ai-scratch/v4-audit-r1`).
2. **Executable Acceptance Runners & Spec Traceability (`74/74`):**
   - Run `drwatt --root /home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4 validate` and `ears --strict`.
   - Inspect all 9 `checks/acceptance/<capability>` scripts and spot-execute representative requirements across EVERY capability (plus unknown-ID rejection) to verify REAL acceptance + negative controls (zero anchor-only stubs, zero skipped assertions!).
3. **Formal Verification, Refinement & Anti-Overclaim Scrutiny (CRITICAL FOCUS!):**
   - Independently execute:
     - `/home/charl/code/selune/bin/selune mars check .../obligations_v4.mars --fresh --exercise --strict-mutants --format json`
     - `/home/charl/code/selune/bin/selune mars coverage .../obligations_v4.mars --fresh --json`
     - `/home/charl/code/selune/bin/selune mars audit .../obligations_v4.mars --fresh --format json`
     - `/home/charl/code/selune/bin/selune mars status .../obligations_v4.mars --fresh --audit --json`
     - Dual-prelude `moon prove` on `libs/jenevelle/v4_proofs` (default prelude + `MOON_PROVE_PRELUDE_OVERRIDE=/home/charl/.moon/lib/prelude_proof_machine_int`)
     - `cd spec && lake env lean JenevelleV4Kernels.lean`
   - Scrutinize EVERY ONE of the `16` `implementation-proved` rows (`SWB4_001`, `022`, `024`, `025`, `038`, `040`, `041`, `042`, `123`, `124`, `126`, `127`, `241`, `242`, `243`, `246`) and `14` `model-proved` rows:
     - Does the Lean 4 theorem actually match the real MoonBit production function (`code_pin`) and EARS statement, or are there vacuous hypotheses, mismatched arguments, or hand-waved abstractions?
     - Are the `50` open `L0` rows honestly preserved without any false `proved` claims?
     - Do `spec/lakefile.toml` and `spec/ProofAudit.lean` need registration for `JenevelleV4Kernels` (or is standalone `lake env lean` sufficient/should integrator register it)? Call this out clearly!
4. **Phase 0 Benchmarks, Blender 5.3.0, glTF, Animator Skills & Visual QA Audit:**
   - Review `libs/jenevelle/v4_bench/phase0-decision.json` (`SWB4-061..068`) — are the staging feasibility probe, opaque GC array negative control, Brotli loader budget, and backend selection sound?
   - Review `tools/jenevelle-v4-blender/{jobs,export}/receipt.json` — verify real Blender 5.3.0 slotted actions, honest 5.3.0 vs 5.2 LTS documentation, Khronos `gltf-validator`, and round-trip checks.
   - Review `skills/jenevelle-v4/` (all 16 portable skill packages, frozen `shot-brief-01.json`, zero `.py`).
   - Review `target/visual-qa/{matrix-results.json,cdp-trace.json,impeccable-detect.json}` and inspect representative PNG panels in `target/visual-qa/panels/` against `DESIGN-PRINCIPLES.md` (Astral Midnight & Celestial Vellum tokens, 4 Impeccable modes, unobstructed D5 rig, unclipped Operate inspector, mobile P1–P3, lab vs field INP honesty).
5. **Stage 2 Neo4j Namespace Fix Re-Verification:**
   - Run a read-only Cypher check on `jenevelle-neo4j` (`127.0.0.1:7688`) confirming `MATCH ()-[r]->() WHERE r.namespace IS NULL RETURN count(r)` == `0` (verifying closure of Stage 2 Handoff Audit Check #3).

## Required Output Format
Write BOTH `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R1.md` and `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/IMPL-AUDIT-R1.json` containing:
- `schema: "jenevelle-v4-impl-audit/1"`, `round: 1`, `candidate_commit`, `candidate_tree`, `verdict` (10-value vocabulary), `decision`: **`"ACCEPT"`** (only if `0` CRITICAL and `0` HIGH findings!) or **`"REQUEST_CHANGES"`**.
- `counts: { critical, high, medium, low }`
- `findings: [{ id, severity, area, file, requirement_ids, summary, evidence, required_fix }]`
- `checks`: structured results for every check 1–5 above with exact exit codes, commands, and digests.
- Reply concisely with your `decision`, finding counts, and SHA-256 digests of `IMPL-AUDIT-R1.md` and `IMPL-AUDIT-R1.json`.
