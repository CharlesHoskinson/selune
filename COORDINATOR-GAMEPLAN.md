# Jenevelle v4 Implementation Coordinator Gameplan (`jenevelle-v4-impl-20261206`)

- **Run ID:** `jenevelle-v4-impl-20261206`
- **Workspace Root:** /home/charl/code/jenevelle-threejs/v4-integration
- **Frozen Paths:** `held_out_tests`, `openspec/changes/selune-web`, `openspec/changes/selune-web-v2`, `openspec/changes/selune-web-v3`, `libs/jenevelle/src`, `libs/jenevelle/net`, `libs/jenevelle/query`, `libs/jenevelle/idb`, `libs/jenevelle/canvas`, `libs/jenevelle/webgl2`, `libs/jenevelle/webaudio`, `libs/jenevelle/opfs`, `libs/jenevelle/worker`, `libs/jenevelle/proofs`
- **Host Budget:** RAM free 82240 MiB, disk free 238 GiB, cap 5120 MiB per worker cell (2048 MiB coordinator, 2048 MiB warden; sum 55296 MiB <= 61680 MiB 75% ceiling)
- **Standing Rules:** Enforce `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md` (OR-02), 4-skill Warden enforcement (`formal methods`, `spec`, `moonbit`, `coordinator`; OR-03), `<= 2 idle` workers while work is unblocked, `5-minute heartbeat` cron loop, `30-minute hang` recovery, zero Python in MoonBit repos, exact 10-value verdict vocabulary, and L0-L3 non-upgradable evidence lattice.
- **Gameplan JSON SHA-256:** 1bdb4d0e4afc21d2c3cc9d17b70e744283b52e1cf06b7799897cbd81c6e8fe91

## 1. Spec-to-Cell Coverage Matrix

| Requirement | Capability | Assigned Cell | Task ID | Wave | Verification Tier |
| --- | --- | --- | --- | --- | --- |
| SWB4-061..SWB4-068 | runtime-performance | worker-01 | V4-N01-BENCH | 1 | L0 |
| SWB4-001..SWB4-009 | scene-and-animation-runtime | worker-02 | V4-N02-SCENE | 2 | L0 |
| SWB4-021..SWB4-040 | frame-staging-and-render-backends | worker-03 | V4-N03-RENDER | 2 | L0 |
| 13 model + 66 impl MARS rows | formal-chain (Quint, moon prove, Lean 4, MARS) | worker-04 | V4-N04-FORMAL-INIT / V4-N04-FORMAL-CLOSURE | 1 / 3 | L1-L3 |
| SWB4-041..SWB4-048 | runtime-asset-loading | worker-05 | V4-N05-GLTF | 1 | L0 |
| SWB4-101..SWB4-105 | animator-skill-library | worker-06 | V4-N06-SKILLS | 1 | L0 |
| SWB4-121..SWB4-127 | motion-review-and-capture | worker-07 | V4-N07-REVIEW | 1 | L0 |
| SWB4-201..SWB4-206 | blender-authoring-jobs | worker-08 | V4-N08-BLENDER | 1 | L0 |
| SWB4-221..SWB4-225, SWB4-241..SWB4-246 | gltf-export-and-validation, asset-publication-and-round-trip | worker-09 | V4-N09-PUBLISH | 1 | L0 |
| D1..D5, P1..P3, CDP trace, Impeccable MD3 | v4_browser & visual-qa | worker-10 | V4-N10-BROWSER | 1 | L0 |

## 2. Active Fleet Roster (12 Disjoint Cells)

| Cell | Role | Write Paths | Cap MiB | State | Assignment |
| --- | --- | --- | --- | --- | --- |
| coordinator | coordinator | `COORDINATOR-GAMEPLAN.md`, `COORDINATOR-GAMEPLAN.json`, `briefs`, `receipts/v4-coordinator-summary.json` | 2048 | active | Orchestrate v4 waves, Warden gates, and audit loop |
| warden | warden | none | 2048 | active | Read-only 4-skill enforcement (Formal, Spec, MoonBit, Coordinator) |
| worker-01 | worker | `libs/jenevelle/v4_bench`, `openspec/changes/jenevelle-v4/checks/acceptance/runtime-performance` | 5120 | active | V4-N01-BENCH |
| worker-02 | worker | `libs/jenevelle/v4_scene`, `openspec/changes/jenevelle-v4/checks/acceptance/scene-and-animation-runtime` | 5120 | idle | Queued on V4-N01-BENCH |
| worker-03 | worker | `libs/jenevelle/v4_render`, `openspec/changes/jenevelle-v4/checks/acceptance/frame-staging-and-render-backends` | 5120 | idle | Queued on V4-N01-BENCH |
| worker-04 | worker | `spec/jenevelle_v4`, `libs/jenevelle/v4_proofs`, `openspec/changes/jenevelle-v4/obligations_v4.mars`, `spec/JenevelleV4Kernels.lean`, `spec/jenevelle_v4_model_proofs.lean`, `spec/lakefile.toml`, `spec/ProofAudit.lean` | 5120 | active | R2-N04-FORMAL |
| worker-05 | worker | `libs/jenevelle/v4_gltf`, `openspec/changes/jenevelle-v4/checks/acceptance/runtime-asset-loading` | 5120 | active | V4-N05-GLTF |
| worker-06 | worker | `skills/jenevelle-v4`, `openspec/changes/jenevelle-v4/checks/acceptance/animator-skill-library` | 5120 | active | V4-N06-SKILLS |
| worker-07 | worker | `libs/jenevelle/v4_review`, `tools/jenevelle-v4-review`, `openspec/changes/jenevelle-v4/checks/acceptance/motion-review-and-capture` | 5120 | active | V4-N07-REVIEW |
| worker-08 | worker | `tools/jenevelle-v4-blender/jobs`, `openspec/changes/jenevelle-v4/checks/acceptance/blender-authoring-jobs`, `openspec/changes/jenevelle-v4/design.md` | 5120 | active | R2-N08-PROFILE |
| worker-09 | worker | `tools/jenevelle-v4-blender/export`, `libs/jenevelle/v4_publish`, `openspec/changes/jenevelle-v4/checks/acceptance/gltf-export-and-validation`, `openspec/changes/jenevelle-v4/checks/acceptance/asset-publication-and-round-trip` | 5120 | active | V4-N09-PUBLISH |
| worker-10 | worker | `libs/jenevelle/v4_browser`, `tools/jenevelle-v4-browser-qa`, `target/visual-qa` | 5120 | active | V4-N10-BROWSER |

## 3. Formal-Method QA & Evidence Rules

- L0 Empirical: MoonBit 1.0 RC1 `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, executable `drwatt run` across all 74 `SWB4-*` requirements, Blender 5.3.0 headless jobs, glTF validation, Brave/Chromium/Firefox/WebKit visual QA (`D1-D5`, `P1-P3`), CDP traces, and `impeccable detect --json`.
- L1 Bounded Model Checking: Quint v0.35.0 models in `spec/jenevelle_v4/` with pinned raw IR, reachability witnesses, and strict single-fault mutants per invariant (`counterexample` negative controls).
- L2 SMT Kernel Proofs: Dual-prelude `moon prove` on `libs/jenevelle/v4_proofs` (default mathematical prelude AND `MOON_PROVE_PRELUDE_OVERRIDE=/home/charl/.moon/lib/prelude_proof_machine_int`) bound to production v4 kernels.
- L3 Kernel-Checked Proofs & MARS Audit: Lean 4.35.0 zero-`sorry` theorems in `spec/JenevelleV4Kernels.lean` with drop countermodels for premises, audited via `/home/charl/code/selune/bin/selune mars check/coverage/exercise/audit` on `openspec/changes/jenevelle-v4/obligations_v4.mars`.
- Never upgrade verdicts across L0-L3 boundaries; use only the 10-value vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

## 4. Ordered Backfill Queue

| Task | Wave | Priority | Depends On | Assigned Cell | Status |
| --- | --- | --- | --- | --- | --- |
| V4-N01-BENCH | 1 | Q1 | none | worker-01 | running |
| V4-N04-FORMAL-INIT | 1 | Q1 | none | worker-04 | running |
| V4-N05-GLTF | 1 | Q2 | none | worker-05 | running |
| V4-N06-SKILLS | 1 | Q2 | none | worker-06 | running |
| V4-N07-REVIEW | 1 | Q2 | none | worker-07 | running |
| V4-N08-BLENDER | 1 | Q2 | none | worker-08 | running |
| V4-N09-PUBLISH | 1 | Q2 | none | worker-09 | running |
| V4-N10-BROWSER | 1 | Q2 | none | worker-10 | running |
| V4-N02-SCENE | 2 | Q1 | V4-N01-BENCH | worker-02 | queued |
| V4-N03-RENDER | 2 | Q1 | V4-N01-BENCH | worker-03 | queued |
| V4-N04-FORMAL-CLOSURE | 3 | Q1 | V4-N01-BENCH, V4-N02-SCENE, V4-N03-RENDER, V4-N04-FORMAL-INIT, V4-N05-GLTF, V4-N07-REVIEW, V4-N09-PUBLISH | worker-04 | queued |

## 5. Heartbeat, Stall Recovery & Exit Gates

- 5-minute heartbeat cron (`task-280`) checks disk, RAM, STOP flag, `jenevelle-neo4j`, active subagents, `jenevelle-audit`, refreshes timestamps in `COORDINATOR-GAMEPLAN.json`, and advances unblocked waves.
- Any worker with zero file or receipt progress for 30 minutes is inspected and recovered or respawned inside its exclusive write grant.
- Zero coordinator direct edits to worker write grants (`coordinator_direct_edits == 0`).
- Wave 1 exit (`V4-N01-BENCH` done) immediately unblocks `V4-N02-SCENE` (`worker-02`) and `V4-N03-RENDER` (`worker-03`).
- Release candidate exit requires: 74/74 `drwatt run` pass, zero MoonBit warnings across all `v4_*` packages (`--frozen --deny-warn`), dual-prelude `moon prove` + strict Quint mutants + Lean 4 + MARS `check/coverage/exercise/audit`, Brave + Playwright D1-D5/P1-P3 visual inspection, 5 v3 carry-forward checks, Warden final tick (`0` CRITICAL, `0` HIGH), and independent cross-family acceptance from `jenevelle-audit` (`w2:pJ`, Codex GPT-6.2-Sol xhigh).
