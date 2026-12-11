# Jenevelle v5 Implementation Coordinator Gameplan (`jenevelle-v5-impl-20261206`)

- **Run ID:** `jenevelle-v5-impl-20261206`
- **Workspace Root:** /home/charl/code/jenevelle-threejs/v4-integration
- **Frozen Paths:** `held_out_tests`, `openspec/changes/selune-web`, `openspec/changes/selune-web-v2`, `openspec/changes/selune-web-v3`, `openspec/changes/jenevelle-v4`, `libs/jenevelle/src`, `libs/jenevelle/net`, `libs/jenevelle/query`, `libs/jenevelle/idb`, `libs/jenevelle/canvas`, `libs/jenevelle/webgl2`, `libs/jenevelle/webaudio`, `libs/jenevelle/opfs`, `libs/jenevelle/worker`, `libs/jenevelle/proofs`, `libs/jenevelle/kit`, `libs/jenevelle/wasm_bridge/arena`, `libs/jenevelle/v4_bench`, `libs/jenevelle/v4_scene`, `libs/jenevelle/v4_render`, `libs/jenevelle/v4_proofs`, `libs/jenevelle/v4_gltf`, `libs/jenevelle/v4_review`, `libs/jenevelle/v4_publish`, `libs/jenevelle/v4_browser`, `spec/jenevelle_v4`
- **Host Budget:** RAM free 82000 MiB, disk free 235 GiB, cap 5120 MiB per worker cell (2048 MiB coordinator, 2048 MiB warden; sum 55296 MiB <= 61500 MiB 75% ceiling)
- **Standing Rules:** Enforce `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md` (OR-02), 5-skill Warden enforcement (`warden-silverfire` + `formal methods`, `spec`, `moonbit`, `coordinator`; OR-03, OR-06), host-agnostic env-only cloud credentials (OR-05), `<= 2 idle` workers while work is unblocked, `5-minute heartbeat` cron loop, `30-minute hang` recovery, zero Python in MoonBit packages/spec, exact 10-value verdict vocabulary, and L0-L3 non-upgradable evidence lattice.
- **Gameplan JSON SHA-256:** 1c5c0d04dd69b6515bf43f483296f9d7d4e56f29a3b24d8763cc657233c2609e

## 1. Spec-to-Cell Coverage Matrix

| Requirement | Capability | Assigned Cell | Task ID | Wave | Verification Tier |
| --- | --- | --- | --- | --- | --- |
| SWB5-001..003, SWB5-005..008, SWB5-010 | pbr-materials-and-extensions | worker-01 | N01-A / N01-B / N01-B2 | 1 / 2 | L0 |
| SWB5-009, SWB5-011..012, SWB5-121..122 | pbr-materials, render-contracts | worker-02 | N02-A / N02-B / N02-B2 | 1 / 2 | L0 |
| SWB5-021..SWB5-029 | lighting-and-shadow-maps | worker-03 | N03-A / N03-B / N03-B2 | 1 / 2 | L0 |
| SWB5-041..SWB5-048 | ibl-and-pmrem-environments | worker-04 | N04-A / N04-B / N04-B2 | 1 / 2 | L0 |
| SWB5-061..SWB5-067, SWB5-072 | hdr-post-processing-and-lookdev | worker-05 | N05-A / N05-B / N05-B2 | 1 / 2 | L0 |
| SWB5-068..SWB5-071 | hdr-post-processing-and-lookdev | worker-06 | N06-A / N06-B / N06-B2 / N06-C | 1 / 2 / 3 | L0 |
| SWB5-081..SWB5-088 | native-webgpu-hardware-pipeline | worker-07 | N07-A / N07-B / N07-B2 / N07-C | 1 / 2 / 3 | L0 |
| SWB5-101..SWB5-106 | browserstack-cross-os-gpu-matrix | worker-08 | N08-A / N08-B / N08-B2 / N08-C | 1 / 2 / 3 | L0 |
| SWB5-126 + 25 Quint/Veil models + 8 dual-prelude kernels | render-contracts, formal-chain | worker-09 | N09-A / N09-B / N09-B2 / N09-C | 1 / 2 / 3 | L1-L3 |
| SWB5-004, SWB5-123..125, SWB5-127 | pbr-materials, render-contracts-and-release | worker-10 | N10-A / N10-B / N10-B2 / N10-C | 1 / 2 / 3 | L0 |

## 2. Active Fleet Roster (12 Disjoint Cells)

| Cell | Role | Write Paths | Cap MiB | State | Assignment |
| --- | --- | --- | --- | --- | --- |
| coordinator | coordinator | `coordinator/v5`, `briefs/v5`, `receipts/v5-coordinator-summary.json`, `openspec/changes/jenevelle-v5/tasks.md` | 2048 | active | queued |
| warden | warden | none | 2048 | active | queued |
| worker-01 | worker | `libs/jenevelle/v5_material`, `tools/jenevelle-v5-qa/material`, `openspec/changes/jenevelle-v5/checks/acceptance/pbr-materials-and-extensions`, `receipts/jenevelle-v5/n01` | 5120 | idle | queued |
| worker-02 | worker | `libs/jenevelle/v5_shader`, `tools/jenevelle-v5-qa/shader`, `receipts/jenevelle-v5/n02` | 5120 | idle | queued |
| worker-03 | worker | `libs/jenevelle/v5_lighting`, `tools/jenevelle-v5-qa/lighting`, `openspec/changes/jenevelle-v5/checks/acceptance/lighting-and-shadow-maps`, `receipts/jenevelle-v5/n03` | 5120 | idle | queued |
| worker-04 | worker | `libs/jenevelle/v5_ibl`, `tools/jenevelle-v5-qa/ibl`, `openspec/changes/jenevelle-v5/checks/acceptance/ibl-and-pmrem-environments`, `receipts/jenevelle-v5/n04` | 5120 | idle | queued |
| worker-05 | worker | `libs/jenevelle/v5_postfx`, `tools/jenevelle-v5-qa/postfx`, `openspec/changes/jenevelle-v5/checks/acceptance/hdr-post-processing-and-lookdev`, `receipts/jenevelle-v5/n05` | 5120 | idle | queued |
| worker-06 | worker | `libs/jenevelle/v5_lookdev`, `tools/jenevelle-v5-lookdev`, `receipts/jenevelle-v5/n06` | 5120 | idle | queued |
| worker-07 | worker | `libs/jenevelle/v5_webgpu_hw`, `tools/jenevelle-v5-hardware`, `openspec/changes/jenevelle-v5/checks/acceptance/native-webgpu-hardware-pipeline`, `receipts/jenevelle-v5/n07` | 5120 | idle | queued |
| worker-08 | worker | `tools/jenevelle-v5-browserstack`, `openspec/changes/jenevelle-v5/checks/acceptance/browserstack-cross-os-gpu-matrix`, `receipts/jenevelle-v5/n08` | 5120 | idle | queued |
| worker-09 | worker | `libs/jenevelle/v5_proofs`, `spec/jenevelle_v5`, `spec/JenevelleV5Kernels.lean`, `spec/JenevelleProofAudit.lean`, `spec/ProofAudit.lean`, `spec/lakefile.toml`, `spec/lake-manifest.json`, `openspec/changes/jenevelle-v5/obligations_v5.mars`, `tools/jenevelle-v5-qa/proofs`, `receipts/jenevelle-v5/n09` | 5120 | idle | queued |
| worker-10 | worker | `libs/jenevelle/v5_render`, `libs/jenevelle/v5_browser`, `tools/jenevelle-v5-qa/integration`, `openspec/changes/jenevelle-v5/checks/requirement`, `openspec/changes/jenevelle-v5/checks/acceptance/render-contracts-and-release`, `receipts/jenevelle-v5/n10`, `libs/jenevelle/moon.mod`, `tools/jenevelle-v5-qa/browser-harness.mjs`, `tools/jenevelle-v5-qa/server.mjs`, `tools/jenevelle-v5-qa/package.json`, `tools/jenevelle-v5-qa/package-lock.json`, `tools/jenevelle-v5-qa/loader-budget.mjs` | 5120 | idle | queued |

## 3. Formal-Method QA, Silverfire Overlay & Evidence Rules

### 3.1 Silverfire Overlay Variables & Baseline Pins
- **`$run_id`:** `jenevelle-v5-impl-20261206`
- **`$change`:** `openspec/changes/jenevelle-v5`
- **`$ledger`:** `openspec/changes/jenevelle-v5/obligations_v5.mars`
- **`$plan`:** `coordinator/v5/COORDINATOR-GAMEPLAN-V5.json` (human plan: `coordinator/v5/COORDINATOR-GAMEPLAN-V5.md`)
- **`$warden_log`:** `warden/WARDEN-V5-LOG.md`
- **`$scratch`:** `/home/charl/.cache/ai-scratch/v5-warden`
- **`$base`:** `c6aaaa1dcedb2206585b2d3c4ecc7154a5383fb1` (branch `jenevelle-v5-dev` G0 baseline, tree `7ecf85cad429c3ed63304690dc56358b718c51b5`; upstream Selûne merge base for `spec/ProofAudit.lean` is `88eef0a8`, SHA-256 `e5ff986eae4c95e1d1d60579d3e891014f73337b72a6f53bebadab6d51ad2ef7`)
- **`$run_paths`:** `libs/jenevelle/v5_material`, `libs/jenevelle/v5_shader`, `libs/jenevelle/v5_lighting`, `libs/jenevelle/v5_ibl`, `libs/jenevelle/v5_postfx`, `libs/jenevelle/v5_lookdev`, `libs/jenevelle/v5_webgpu_hw`, `libs/jenevelle/v5_proofs`, `libs/jenevelle/v5_render`, `libs/jenevelle/v5_browser`, `libs/jenevelle/moon.mod`, `spec/jenevelle_v5`, `spec/JenevelleV5Kernels.lean`, `spec/JenevelleProofAudit.lean`, `spec/ProofAudit.lean`, `spec/lakefile.toml`, `spec/lake-manifest.json`, `openspec/changes/jenevelle-v5`, `tools/jenevelle-v5-qa`, `tools/jenevelle-v5-lookdev`, `tools/jenevelle-v5-hardware`, `tools/jenevelle-v5-browserstack` (plus imported frozen `libs/jenevelle/{src,net,query,idb,canvas,webgl2,webaudio,opfs,worker,proofs,kit,wasm_bridge/arena,v4_*}` packages)
- **`$proof_pkg`:** `libs/jenevelle/v5_proofs`
- **`$lean_root`:** `spec`
- **`$project_audit`:** `JenevelleProofAudit` (`spec/JenevelleProofAudit.lean`)
- **`$shared_audit_files`:** `spec/ProofAudit.lean` (currently v4 RC4 SHA-256 `29311816b03e7f2b79b4b07e72d882cf14f991d93e4523ed3ad74008a34fedab`; `N09-B`/`N09-B2` restores exact upstream SHA-256 `e5ff986eae4c95e1d1d60579d3e891014f73337b72a6f53bebadab6d51ad2ef7` per `SWB5-126`), `spec/lakefile.toml` (baseline SHA-256 `f77c9a8c8088954f75374d79b04032610546b3a0d3989002c8e17e4cc1771f0a`)
- **`$upstream_ledgers`:** the 4 upstream Selûne MARS change directories (`openspec/changes/selune-ecdsa/`, `openspec/changes/selunecraft-v3/`, `openspec/changes/selune-wasm-signing/`, `openspec/changes/selune-cardano-ledger/`) discovered via `WD-SF-014` reverse-pin search against `spec/ProofAudit.lean`
- **Runnable Checks Contract (`WD-SF-003`):** Every requirement `SWB5-001`..`SWB5-127` (`62` requirements) is mapped 1:1 to an executable runner under `openspec/changes/jenevelle-v5/checks/requirement/` (scaffolded in Wave 1 by `N10-A` with honest `unknown` + nonzero exit for later-wave cases, integrated in Wave 2 `N10-B`/`N10-B2`, and executed across all `62/62` v5 + `74/74` v4 requirements in Wave 3 `N10-C`) plus capability acceptance suites under `openspec/changes/jenevelle-v5/checks/acceptance/` (`pbr-materials-and-extensions`, `lighting-and-shadow-maps`, `ibl-and-pmrem-environments`, `hdr-post-processing-and-lookdev`, `native-webgpu-hardware-pipeline`, `browserstack-cross-os-gpu-matrix`, `render-contracts-and-release`). Due gates: Wave 1 runner contract (`N10-A`), Wave 2 integrated checks (`N01-B2`..`N10-B2`), Wave 3 live hardware/cloud/lookdev/full acceptance (`N06-C`..`N10-C`).

### 3.2 Installed Formal Tools Assignment & Exclusions (`WD-SF-001`)
| Installed Tool | Version | Status | Assignment / Exclusion Reason |
| --- | --- | --- | --- |
| `drwatt` | 0.3.0 | Assigned | EARS linting, OpenSpec manifest validation & requirement verification (`WD-SF-002`, `WD-SF-003`) |
| `selune mars` | 1.0 | Assigned | MARS ledger checks, strict-mutant exercise, proof audit, coverage & status (`WD-SF-002`, `005`, `006`, `009`, `011`..`015`) |
| `moon prove` (+ `z3`, `cvc5`) | Moon 0.1.20261126 / Z3 5.3.3 / cvc5 1.4.2 | Assigned | L2 dual-prelude SMT proofs on `libs/jenevelle/v5_proofs` (default + `prelude_proof_machine_int`, Tier-2 SMT backends `z3`/`cvc5`, `WD-SF-007`, `WD-SF-008`) |
| `quint` | 0.35.0 | Assigned | L1 bounded model checking, IR compilation & 25 single-fault strict mutants across 9 modules in `spec/jenevelle_v5/` (`WD-SF-005`) |
| `lean` / `lake` (+ Veil 2.0) | Lean 4.35.0 / Lake 5.0.0 | Assigned | L3 Veil `quint_module`/`#gen_steps`/`reachable_induction` proofs for all 25 model rows + `spec/JenevelleV5Kernels.lean` in `spec/JenevelleProofAudit.lean` (`WD-SF-011`..`014`) |
| `apalache-mc` | 0.63.0 | Excluded | Bounded model exercise is handled by Quint 0.35.0 (`--exercise --strict-mutants`) at L1 and unbounded inductive proofs are handled by Veil 2.0 + Lean 4.35.0 at L3 |
| `cbmc` | 6.11.0 | Excluded (`WD-SF-010` N/A) | Zero C/H/C11 shim files in `$run_paths` (`git ls-files -- libs/jenevelle/` returns 0 `.c/.h/.rs/.s/.S/.jazz` files) |
| `bitwuzla` | 0.11.0 | Excluded (`WD-SF-010` N/A) | No C/LLVM-IR/CT/crypto SMT boundary in Jenevelle v5 browser/JS/WGSL packages |
| `binsec` | 0.11.3 | Excluded (`WD-SF-010` N/A) | No compiled native ELF/x86/ARM binary or constant-time relational boundary in `$run_paths` |
| `saw` | 1.6 | Excluded (`WD-SF-010` N/A) | No LLVM bitcode/C/cryptographic primitive equivalence boundary in `$run_paths` |
| `cryptoline` (`cv`) | installed | Excluded (`WD-SF-010` N/A) | No finite-field/limb assembly arithmetic boundary in `$run_paths` |
| `cryptol` | 3.6.0 | Excluded (`WD-SF-010` N/A) | No cryptographic specification or SAW/Cryptol refinement target in `$run_paths` |
| `why3` | 1.7.2 | Excluded (`WD-SF-010` N/A) | Deductive proof obligations in Jenevelle v5 are handled by dual-prelude `moon prove` (L2) and Lean 4.35.0 / Veil 2.0 (L3); no WhyML boundary exists |
| `yices` | 2.6.5 | Excluded (`WD-SF-010` N/A) | SMT discharge for `moon prove` uses `z3` / `cvc5`; no SAW/Cryptol/Yices native-crypto lane exists in `$run_paths` |

### 3.3 L2 Dual-Prelude Callable Production Kernels (`libs/jenevelle/v5_proofs/`, Delivered in Wave 1 `N09-A`)
| Kernel Symbol | Package | Wave 1 Task | Supported Requirements | Production Consumers (Wave 2 Edges -> `N09-A`) | Contract Summary |
| --- | --- | --- | --- | --- | --- |
| `align_up_checked` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-011`, `SWB5-121` | `v5_shader` (`N02-B`), `v5_render` (`N10-B`) | Least aligned result `>= value` within admitted limit; rejects invalid alignment & overflow |
| `checked_record_offset` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-011`, `SWB5-121` | `v5_shader` (`N02-B`), `v5_render` (`N10-B`) | Admits `base + index * stride + record_len` only within capacity with no overflow |
| `owns_disjoint_slice` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-023`, `SWB5-027`, `SWB5-028` | `v5_lighting` (`N03-B`) | Requires bounded slices with current ownership and non-overlapping write spans |
| `fits_byte_budget` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-023`, `SWB5-047` | `v5_lighting` (`N03-B`), `v5_ibl` (`N04-B`) | Accepts only nonnegative `used + requested <= limit` with no overflow |
| `graph_admissible` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-061`..`063`, `SWB5-072` | `v5_postfx` (`N05-B`) | Admits only capability-compatible ordered pass graph with distinct write attachments & resolve edges |
| `capture_identity_equal` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-068` | `v5_lookdev` (`N06-B`) | Exact equality of normalized capture identity fields, canonical rational sample & color profile |
| `generation_equal` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-045`, `SWB5-072`, `SWB5-084` | `v5_ibl` (`N04-B`), `v5_postfx` (`N05-B`), `v5_webgpu_hw` (`N07-B`) | Admits handle only when handle generation equals active generation |
| `can_attach_evidence` | `libs/jenevelle/v5_proofs` | `N09-A` | `SWB5-127` | `v5_browser`/`v5_render` (`N10-B`) | Requires matching tree/scope, exact observed verdict, and non-upgraded evidence tier |

### 3.4 WD-SF-010 Boundary Inventory & Declared Open Gaps
- **WD-SF-010 Native/Crypto/FFI Inventory:** Scanned `$run_paths` (all `libs/jenevelle/**` including imported v1–v4 packages). Native source scan (`\.(c|h|rs|s|S|jazz)$`): **0 files**. FFI/symbol scan (`extern "[cC]"|no_mangle`): **0 matches**. Crypto/signing/custody/linear-memory secret paths: **none** (cloud credentials are external operator-injected env vars consumed only by Node host runner `tools/jenevelle-v5-browserstack/`, never inside MoonBit/browser packages). Result: **`WD-SF-010` is `not_applicable`** for native/crypto/FFI lanes (Warden verifies live at Tick 0 and Wave 2/3 gates).
- **Declared Open Gaps & Owners:**
  - All `62` `scope implementation` rows (`SWB5-001`..`SWB5-127`) are open at Wave 0 (`role gap`, owners `worker-01`..`worker-10` per Section 1). Empirical/L0 + L2 callable-kernel evidence closes L0/L2 gates; L3 implementation refinement proofs are NOT claimed without explicit refinement correspondence (`WD-SF-013`).
  - All `25` `scope model` rows are open at Wave 0 (`owner: worker-09`, due L1 at Wave 1 `N09-A` and L3 Veil `holds%` proofs at Wave 2/3 `N09-B`/`N09-B2`/`N09-C`).
  - Shared `spec/ProofAudit.lean` currently holds v4 RC4 registrations (`29311816...`); `worker-09` owns isolating RC4 + v5 into `spec/JenevelleProofAudit.lean` and restoring `spec/ProofAudit.lean` to upstream `e5ff986e...` by Wave 2/3 (`SWB5-126`, `WD-SF-014`).
  - Pre-cut production-path bug-hunt (`WD-SF-016`) is owned jointly by `worker-10` (`N10-C`) and the independent cross-family verifier (`jenevelle-audit`) before freeze/tag cut.

### 3.5 Evidence Lattice & Vocabulary Rules
- L0 Empirical: MoonBit 1.0 RC1 `moon check --frozen --deny-warn`, `moon test --frozen --deny-warn`, executable `checks/requirement` across all 62 `SWB5-*` + 74 `SWB4-*` carry-forward requirements, paired Blender/Three.js lookdev, Windows Brave native hardware WebGPU, and BrowserStack cross-OS matrix.
- L1 Bounded Model Checking: 9 Quint v0.35.0 models in `spec/jenevelle_v5/` with 25 named per-requirement invariants and 25 distinct single-fault mutants (`selune mars check obligations_v5.mars --fresh --exercise --strict-mutants`, zero surviving mutants).
- L2 SMT Kernel Proofs: Dual-prelude `moon prove` on `libs/jenevelle/v5_proofs` (default prelude AND `MOON_PROVE_PRELUDE_OVERRIDE=/home/charl/.moon/lib/prelude_proof_machine_int`) directly imported and called by `v5_shader`, `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, and `v5_render`/`v5_browser` (plus negative drop controls).
- L3 Kernel-Checked Proofs & Upstream Pin Isolation: Genuine Veil 2.0 `quint_module` + `#gen_steps` + `reachable_induction` proofs for all 25 model obligations + `spec/JenevelleV5Kernels.lean` registered in dedicated `spec/JenevelleProofAudit.lean` (`0 sorry`, standard axioms only), restoring upstream `spec/ProofAudit.lean` (`e5ff986e...`) so all 4 upstream Selune ledgers report 0 stale pins (`SWB5-126`).
- Never upgrade verdicts across L0-L3 boundaries; use only the exact 10-value vocabulary (`proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).

## 4. Ordered Backfill Queue

| Task | Wave | Priority | Depends On | Assigned Cell | Status |
| --- | --- | --- | --- | --- | --- |
| N01-A | 1 | Q2 | none | worker-01 | done |
| N02-A | 1 | Q1 | none | worker-02 | done |
| N03-A | 1 | Q2 | none | worker-03 | done |
| N04-A | 1 | Q2 | none | worker-04 | done |
| N05-A | 1 | Q2 | none | worker-05 | done |
| N06-A | 1 | Q2 | none | worker-06 | done |
| N07-A | 1 | Q2 | none | worker-07 | done |
| N08-A | 1 | Q2 | none | worker-08 | done |
| N09-A | 1 | Q1 | none | worker-09 | done |
| N10-A | 1 | Q1 | none | worker-10 | done |
| N01-B | 2 | Q2 | N01-A, N02-A | worker-01 | done |
| N02-B | 2 | Q1 | N02-A, N09-A | worker-02 | done |
| N03-B | 2 | Q2 | N03-A, N02-A, N09-A | worker-03 | done |
| N04-B | 2 | Q2 | N04-A, N02-A, N09-A | worker-04 | done |
| N05-B | 2 | Q2 | N05-A, N02-A, N09-A | worker-05 | done |
| N06-B | 2 | Q2 | N06-A, N01-A, N03-A, N04-A, N05-A, N09-A | worker-06 | done |
| N07-B | 2 | Q2 | N07-A, N02-A, N09-A | worker-07 | done |
| N08-B | 2 | Q2 | N08-A | worker-08 | done |
| N09-B | 2 | Q1 | N09-A, N02-A | worker-09 | done |
| N10-B | 2 | Q2 | N10-A, N02-A, N09-A | worker-10 | done |
| N01-B2 | 2 | Q2 | N01-B, N02-B | worker-01 | done |
| N02-B2 | 2 | Q1 | N02-B, N01-B, N03-B, N04-B, N05-B | worker-02 | done |
| N03-B2 | 2 | Q2 | N03-B, N02-B | worker-03 | done |
| N04-B2 | 2 | Q2 | N04-B, N02-B, N10-B | worker-04 | done |
| N05-B2 | 2 | Q2 | N05-B, N02-B, N03-B, N04-B, N06-B | worker-05 | done |
| N06-B2 | 2 | Q2 | N06-B, N02-B, N05-B | worker-06 | done |
| N07-B2 | 2 | Q2 | N07-B, N02-B, N10-B | worker-07 | done |
| N08-B2 | 2 | Q2 | N08-B, N10-B | worker-08 | done |
| N09-B2 | 2 | Q1 | N09-B, N02-B, N03-B, N04-B, N05-B, N06-B, N07-B, N10-B | worker-09 | done |
| N10-B2 | 2 | Q1 | N01-B, N02-B, N03-B, N04-B, N05-B, N06-B, N07-B, N08-B, N09-B, N10-B | worker-10 | done |
| N06-C | 3 | Q2 | N06-B2, N10-B2 | worker-06 | done |
| N07-C | 3 | Q1 | N07-B2, N10-B2 | worker-07 | done |
| N08-C | 3 | Q1 | N08-B2, N10-B2 | worker-08 | done |
| N09-C | 3 | Q1 | N09-B2, N10-B2 | worker-09 | done |
| N10-C | 3 | Q1 | N01-B2, N02-B2, N03-B2, N04-B2, N05-B2, N06-C, N07-C, N08-C, N09-C | worker-10 | done |

## 5. Heartbeat, Stall Recovery & Exit Gates

- 5-minute heartbeat cron checks disk, RAM, STOP flag, `jenevelle-neo4j`, active subagents, refreshes timestamps in `COORDINATOR-GAMEPLAN-V5.json`, and dispatches unblocked waves.
- Any worker with zero file or receipt progress for 30 minutes is recovered inside its exclusive write grant; zero coordinator direct edits (`coordinator_direct_edits == 0`).
- Persistent read-only Warden enforces `warden` + `warden-silverfire` at Tick 0, Wave 1 exit, Wave 2 exit, Wave 3 exit, and Pre-Audit.
- Release exit requires 62/62 v5 + 74/74 v4 acceptance, 0 MoonBit warnings, 25/25 Veil model proofs + strict mutants + dual-prelude `v5_proofs` production callsites + isolated `JenevelleProofAudit.lean` (`0` upstream `WD-MARS-002`), live Windows Brave native WebGPU + BrowserStack receipts, Warden final pass, and independent cross-family `ACCEPT` from `jenevelle-audit`.
