# Selune Wiki Rolling Log

Append-only chronological log of Selune milestones, audits, decisions, and wiki ingests.

## [2026-11-28 11:30] build | Pin MoonBit 1.0 RC1 toolchain and verify M0 gate

- Installed MoonBit 1.0 RC1 (`moonc v1.0.0-rc1+3c0520448`, `moon 0.1.20261126`) on Linux `aarch64` and verified 3-run byte-identical `moon check` and `.mbti` reproducibility (`LC_ALL=C TZ=UTC`).
- Documented verified `.mod`/`.pkg` DSL rules, `moon.work` path dependencies, `moon ide` golden tests, and `moon prove` findings in `toolchain-facts` and `toolchain-lock`.

## [2026-11-28 15:40] audit | Complete Iteration 2 Wave A license, solver pin, and vendor hardening

- Replaced root `LICENSE` verbatim with canonical Apache-2.0 (`11,358` bytes) and removed 233 redistributed third-party study files (~4.0 MiB), recorded in `third-party-notices`.
- Aligned `toolchain.lock` with live Quint `0.35.0`, Lean `4.35.0`, Veil `2.0`, Z3 `5.3.3`, cvc5 `1.4.2`, Node `26.13.1`, and Python `3.14.8` (`ToolchainDigest` `87efd655...`) and verified 16/16 live `libs/toolchain` runner checks.

## [2026-11-28 16:05] audit | Record Round-1 Astra audit closure and bounded Veil MC proof handoff

- Recorded `round1-astra-audit` in `llm-wiki/sim/AUDITS.tsv` after independent Veil MC verification explored 15,939,310 cell states in 48.613s (`mcStateBound`) and 4,059,693 queue states with 0 violations alongside 14 Lean 4 kernel proofs.
- Captured core wire schemas, 21-library architecture, and MARS 1.0 obligation compiler summaries from `contracts`, `architecture-infrastructure`, `mars-guide`, `mars-next-summary`, and `mars-1-0-spec`.

## [2026-11-28 16:35] build | Ship Design Language v2, Tiered DevEx onboarding, and SeluneCraft playtest

- Verified 162/162 WCAG AA/AAA color pairs and 10/10 evidence states in `design-system` (`docs/brand/tokens.json`), plus 0-error headless Chromium verification across all doc pages and `play/index.html`.
- Published Tier 0/1/2 onboarding (`scripts/doctor.sh` READY on `muninn`) in `devex-onboarding` and recorded SeluneCraft playtest metrics (49 chunks in 1.0 to 1.5s, 60 FPS vsync cap, 0 errors) in `selunecraft-playtest-report`.

## [2026-11-28 17:20] ingest | Scaffold Selune llm-wiki knowledge base and Self-Improvement Memory

- Authored `docs/WIKI-LLM-WORKFLOW.md` (`wiki-llm-workflow`), repo-portable `llm-wiki/tools/{lint.py,sim.py}`, and stdlib collector `llm-wiki/tools/sim_collectors/selune_metrics.py`.
- Compiled 12 canonical source pages, 7 entity pages, 7 concept pages, 3 synthesis pages, `wiki/overview.md`, and 4 SIM root-cause entries under `llm-wiki/sim/` with `SIM.md` and `wiki/index.md` generated cleanly.

## [2026-11-28 17:25] build | Complete SeluneCraft polish, brand artwork, and HTML launcher

- Completed MoonBit and WebGL2 polish for [[SeluneCraft]] (20/20 MoonBit tests across `js`, `wasm`, and `wasm-gc`, alpha-blended translucent glass, `eye_in_water` underwater tint and fog, BFS emissive block lighting, and independent 5x median micro-bench).
- Installed custom landscape title logo and square emblem icon (`games/selunecraft/assets/selunecraft-logo.png`, `games/selunecraft/assets/selunecraft-icon.png`) and shipped the HTML Website and Launcher (`games/selunecraft/index.html`, `site/selunecraft-launcher.html`, `games/selunecraft/play.sh`) verified with 0 errors in headless Chromium.

## [2026-11-28 17:38] audit | Close Round-2 platform remediation across core libraries, MARS, and benchmarks

- Closed Round-2 audit findings across `libs/cli`, `libs/validate`, `libs/context`, `libs/export`, `libs/cells` (15/15 gates plus 108 live stepwise Quint projections), `libs/mcp` (per-principal RBAC, JSON Schema argument validation, and read-only `agentic_wiki_*` tools), and `libs/queue` (exact Why3 named obligation binding).
- Achieved 19/19 x 3 (57/57) multi-target tests and exact 12/12 `token_escrow` plus 10/10 `selune_commit_queue` canonical hash parity in native `libs/mars`, closed benchmark provenance and Stage 1 production-edit verification in `benchmark/`, and verified 0 broken relative links across `design/*.md`.

## [2026-11-28 17:46] qa | Approve MARS 1.0 Celestial Proof Orrery website (`mars-site/`)

- Built the offline Three.js Celestial Proof Orrery (`mars-site/`, mirrored to `site/mars-3d/`) to `mars-site/DESIGN-DIRECTION.md` with Astral Midnight and Celestial Vellum themes and live SHA-256 staleness verification.
- Passed independent multi-seat re-audit with P0=0, P1=0, P2=0 (VERDICT=APPROVE), hardware GPU WebGL pass, and 0 console, page, HTTP, or external network errors across desktop, tablet, and mobile viewports.

## [2026-11-28 19:08] build | Complete pure MoonBit MARS 1.0 migration with zero Python in MARS

- Deleted all 13 legacy Python MARS scripts under `mars-next/` and `libs/mars/` (0 `.py` files remaining) and replaced them with pure MoonBit 1.0 RC1 Draft 2020-12 structural schema validation (`libs/mars/src/emit/schema_check.mbt`), `mars1 self-test`, and 10/10 `mars1 verify-checklist` passing 21/21 `wasm`, 21/21 `js`, and 23/23 `native` tests with zero Python on PATH.
- Updated CLI wrappers (`bin/selune`, `Makefile`, `justfile`), starter (`examples/hello-selune/README.md`), guides (`docs/MARS.md`, `docs/DEVEX-ONBOARDING.md`, `docs/ARCHITECTURE-INFRASTRUCTURE.md`, `design/ARCHITECTURE-INFRASTRUCTURE.md`, `CONTRIBUTING.md`, `libs/mars/*.md`, `mars-next/*.md`, `mars-next/examples/VERIFY-REPORT.md`), documentation websites (`site/`, `mars-site/`, `site/mars-3d/`), and `llm-wiki/` pages to invoke `./bin/selune mars` natively.

## [2026-11-28 19:45] build | Complete zero-Python pure-MoonBit rewrite inside Worktree Cells, 5 Agent CLI Adapters, and SeluneCraft v2

- Replaced and deleted all 59 Python files across the entire repository (`0` `.py` files and `0` Python shebangs remaining) using 11 isolated locked Selune Worktree Cells (`11/11` clean zero-checkout `git merge-tree` landings, `0` conflicts, `0` per-cell branches, `12/12` cells GC-reclaimed via 8-step Mark-and-Sweep GC with `0` orphans), and recorded 21 live self-hosting fixes in `docs/SELUNE-IMPROVEMENTS-LOG.md` plus `docs/TRUSTED-BASE.md` and pinned `Containerfile`.
- Dogfooded formal methods live across the pure-MoonBit replacements: `76` Z3 5.3.3 `moon prove` goals across `12/12` proof packages (`./bin/selune prove all`), reproducible `(cd spec && lake build)` (`1293` jobs, `0` errors, `0` sorry), Quint `cell_lifecycle_gc_hardened` (500 samples, `0` violations) plus `312` live conformance states, and all 5 Opus `01b` cell-GC race fixes plus legacy `registry.db` SQLite auto-migration.
- Shipped Fork + Language/Library Plugin Adapters (`AGENTS.md`, `llms.txt`, `.claude-plugin/`, `.mcp.json`, `.lsp.json`, `.agents/skills/selune/SKILL.md`, pure-MoonBit `libs/adapter` `13/13 x 3`, `scripts/selune-init.sh`) and 5 custom native Agent CLI Adapters (`adapters/{grok,codex,claude-code,muse,agy}/` + shared zero-Python `scripts/selune-guard-held-out.sh` hook passing `18/18` cleared-env tests).
- Shipped SeluneCraft v2 (`games/selunecraft/`, mirrored to `site/play/` and `site/selunecraft-launcher.html`): `8/8` Z3 `moon prove` survival kernel, 27-row MARS 1.0 ledger, `68/68` native and JS tests incl. 8 immutable `held_out_tests/` suites (`41/41`), 9-pass WebGL2 renderer, 23 mastered ElevenLabs audio cues in 3-bus HRTF mixer, 4 GPT-6.2-Sol illustrations, and pure-MoonBit JS verifiers (`0` errors in Chromium).

## [2026-11-28 21:04] qa | Verify the guided MARS orrery walkthrough

- Add the guided chapters and focused Three.js views for both audited modules in `mars-site/` and the Pages copy at `site/mars-3d/`.
- The MoonBit verifier passes on the Pages copy with all 15 assets, live walkthrough navigation and digest checks, and zero browser, request and overflow errors (measured).
- Local Chromium trials cover desktop, touch, reduced motion and the static diagram with WebGL disabled. The walkthrough and row inspector both work in fallback mode.

## [2026-11-28 21:46] qa | Trace MARS sources and inspect release blockers

- Ran the native `mars status --audit --json` command against the two example inputs at `eb405a6`. Escrow has three typed journal blockers. The queue has one open implementation refinement.
- Exercised the Three.js explorer and its HTML controls on the canonical and Pages copies. Each passed the Chromium verifier on 23 assets with zero console, page, request or overflow errors.

## [2026-11-28 21:58] qa | Review proof orrery annotations

- Desktop and phone screenshots showed name boxes covering graph edges. The scene now draws directional arrows and places the hovered or selected name in a caption below the graph.
- Checked row hover, source picking and the open queue refinement on a direct link.

## [2026-11-29 09:40] qa | Verify SelûneCraft startup and the first survival journey

- A visible Chromium test reproduced the unreachable audio prompt. A trusted click on the centered prompt activated 23 cues and sent soundtrack output to the laptop speaker sink.
- Prospector’s Camp took a new Survival world from supplies to a mined Moonsteel block. Held gear poses and tool drops rendered. Wall placement used the actual hit face.
- MoonBit discharged the new torch support-index contract. Browser checks covered audio entry, supported mounts, gear and save isolation.
- Added a comparative survival feature diff and a proposed OpenSpec change with 20 traceable EARS requirements.

## [2026-11-30 13:22] ingest | Ingest Selune v0.3.0 OpenSpec handoff and 15-cell plan

- Imported `openspec/changes/selune-v030/` (79 requirements, 86 scenarios, 146 MARS rows with 62 open model and 79 open implementation obligations, 0 diagnostics, measured) and compiled `selune-v030-spec` in `llm-wiki/wiki/sources/selune-v030-spec.md`.
- Built and hydrated unified Dreamscape knowledge graph `ws-selune-v030` (11 classes, 14 relations, 292 nodes, 612 edges, 0 isolated, measured on RAM tmpfs projection) covering every requirement, MARS obligation, goal, checklist task, and all 15 disjoint cells.
- Staged and checkpointed `PLAN-15-CELLS.md` and `GOALS.json` on the Dreamscape RAM drive (`/mnt/ai-scratch/workspaces/selune-v030-plan`, `ckpt-000001`).
- Next: freeze Phase 0 shared interfaces (`libs/crypto_types/`, `specs/crypto/`), lint all 15 `tokenoptimizer` briefs, start the 5-minute checklist/goal heartbeat loop, and launch Wave 1 cells.

## [2026-11-30 14:32] qa | Selune v0.3.0 15-cell implementation, Tasks 6.1-6.2 and clean-tree receipts

- Landed all 15 disjoint cells plus cross-capability `libs/ramdisk/v030_integration/` (`Tasks 6.1-6.2`) on `master` (`3b25e8b`, tree `30891a0e`, `186` files, zero Python).
- Generated 3 clean-tree (`GIT_DIRTY=false`) measured receipts bound in `openspec/changes/selune-v030/obligations.mars`: `libs/ramdisk` `362/362`, all 11 portable modules `4/4` targets, `libs/crypto_ffi` `11/11` + `3,218/3,218` C `-O2` & ASan/UBSan, `libs/sim` `71/71`, `libs/mars/src` `8/8` x 4 targets (`37/37` native), `moon prove` `33/63` Dreamscape + `15/15` crypto goals, and `verify-mars.sh --exercise` `3/3` Quint models + `9/9` negative mutants (`79/79` source coverage).
- Hydrated Dreamscape KG `ws-selune-v030` Gen 3 and checkpointed `/mnt/ai-scratch/workspaces/selune-v030-plan`; added Claude Fable 5.2 (`claude-fable-5-2` high) blinded review gate in parallel with Codex Sol (`GPT-6.2-Sol high`).

## [2026-11-30 16:48] qa | Selune v0.3.0 Round-1 remediation (34/34 blockers) and clean-tree R2 receipts

- Remediated all 4 Codex Sol blockers (`SOL-V030-01` to `SOL-V030-04`) and all 30 Claude Fable 5.2 blockers (`RB-01` to `RB-30`) across all 15 packages plus `bin/selune`, committed clean on `master` (`c4d5bf5`, tree `e44e433c`, zero Python).
- Regenerated 3 clean-tree (`GIT_DIRTY=false`) measured receipts bound in `openspec/changes/selune-v030/obligations.mars`: `libs/ramdisk` `405/405` (incl. native authority CLI and `AF_UNIX` daemon), all 11 portable modules `4/4` targets, `libs/crypto_ffi` `11/11` + `3,218/3,218` C `-O2` and ASan/UBSan, `libs/sim` `103/103`, `libs/mars` `41/41` native + `10/10` x 4 `src`, 12/12 live multi-process `./bin/selune dreamscape` CLI checks, 4 real cryptographic per-goal JSON `ProofReceipt` + `ProofGatePolicy` files verified via `./bin/selune mars verify-proof-receipt` (with negative control), and `verify-mars.sh --exercise` (`3/3` Quint models, `9/9` negative mutants, `79/79` source coverage).
- Hydrated Dreamscape KG `ws-selune-v030` Gen 4 using the new atomic `kg ingest --hydrate` CLI command, synced and checkpointed `/mnt/ai-scratch/workspaces/selune-v030-plan` (`ckpt-000004`, incl. `verification/dreamscape/`), and prepared parallel Confirm-of-Fix reviews with Codex Sol (`GPT-6.2-Sol high`) and Claude Fable 5.2 (`claude-fable-5-2` high).

## [2026-11-30 18:24] qa | Selune v0.3.0 Round-2 residual remediation and clean-tree R3 receipts

- Remediated every remaining Round-2 finding from Codex Sol (`SOL-V030-01`, `SOL-V030-02`, `SOL-V030-03`) and Claude Fable 5.2 (`RB-01`, `RB-02`, `RB-05`, `RB-09`, `RB-13`, `RB-15`, `RB-17`, `RB-22`, `RB-24`, `RB-26`, `RB-29`, `N-1`, `N-2`, `Note 6`, `Note 8`, `Note 10`), committed clean on `master` (`2beab44`, tree `85a5390d`, 78 files, zero Python).
- Regenerated 3 clean-tree (`GIT_DIRTY=false`) measured receipts bound in `openspec/changes/selune-v030/obligations.mars`: `libs/ramdisk` `423/423`, all 11 portable modules `4/4` targets (incl. genuine 2-nonce RFC 9591 FROST and POSIX fsynced custody/session journals), `libs/crypto_ffi` `11/11` + `CC=clang` + `3,218/3,218` C `-O2` and ASan/UBSan, `libs/sim` `106/106`, `libs/mars/src` `11/11` x 4 + full native CLI tests, 14/14 live multi-process `./bin/selune dreamscape` CLI checks (incl. competing concurrent `ca init` and idempotent double `tenant bootstrap`), 4 positive-leaf JSON `ProofReceipt` + independently derived `--derive-policy` `ProofGatePolicy` pairs (`33/33` default and `63/63` machine-int leaf VCs on `libs/ramdisk/proofs`; `15/15` on `proofs/crypto`; plus negative control), and `verify-mars.sh --exercise` (`3/3` Quint models, `9/9` negative mutants, `79/79` source coverage).
- Hydrated Dreamscape KG `ws-selune-v030` Gen 5, checkpointed `/mnt/ai-scratch/workspaces/selune-v030-plan` (`ckpt-000005`), and launched the final parallel sign-off with Codex Sol (`GPT-6.2-Sol high`) and Claude Fable 5.2 (`claude-fable-5-2` high).

## [2026-11-30 20:22] qa | Selune v0.3.0 Wave R4 core hardening (closing all R3 Sol + Fable 5.2 blockers) and clean-tree R4 receipts

- Closed all Round-3 findings from Codex Sol (`SOL-V030-01`, `SOL-V030-02`, `SOL-V030-03`) and Claude Fable 5.2 (`RB-01`, `RB-02`, `RB-09`, `RB-17`, `RB-22`, `RB-30`, `N-1`, plus Notes 2/5/8/9/10) cleanly on `master` (`d05d599`, tree `2f334ea4`, 47 files): `O_NOFOLLOW` broker `(dev, ino)` verification, multi-process witness refresh, unified state lock across `kg ingest --hydrate` / `migrate cutover` / legacy mutators + partial-state `trust_store.cbor` tamper detection, non-constant custody MAC seeds + atomic single-file `journal.v3`, RFC 9591 §4.1 OS-randomized FROST nonces + exclusive `flock` + WAL snapshot decode + prime-order subgroup check, embedded `GoalVerdictRecord.contract_digest`, and exact 63-leaf Why3 split enumeration in `derive-proof-policy`.
- Regenerated 3 clean-tree (`GIT_DIRTY=false`) measured receipts bound in `openspec/changes/selune-v030/obligations.mars`: `libs/ramdisk` `435/435`, all 11 portable modules `4/4` targets (`crypto_custody` `16/16` native, `crypto_sessions` `23/23` native, `protocol_vocab` `22/22` x 4), `libs/crypto_ffi` `11/11` + `CC=clang` + `3,218/3,218` C `-O2` & ASan/UBSan, `libs/sim` `106/106`, `libs/mars` `11/11` x 4 `src` + `45/45` native, 14/14 live CLI smoke, 4 exact-leaf JSON `ProofReceipt` + `ProofGatePolicy` pairs (`33/33` & `63/63` on `libs/ramdisk/proofs`; `15/15` on `proofs/crypto`; rejecting cross-prelude, `cut33`, and `extra`), and `verify-mars.sh --exercise` (`79/79` coverage, `3/3` Quint models, `9/9` mutants). Note: supersedes prior Round-2 log wording regarding earlier FROST nonce randomization and proof-leaf coverage.
- Hydrated Dreamscape KG `ws-selune-v030` Gen 6, checkpointed `/mnt/ai-scratch/workspaces/selune-v030-plan` (`ckpt-000006`), and scoped Option A closed-checklist Sol sign-off before holding `v0.3.0` for Dogfood #1 (ECDSA) and Dogfood #2 (Cardano ledger).

## [2026-11-30 22:15] build | Bounded audit Lyapunov proofs, governance KG, and Silverfire Category Theory HTML renderer

- Landed `bounded-audit` governance in `libs/policy/audit_termination.mbt` (`14/14` dual-prelude Lyapunov `moon prove` kernels, proved) backed by the 9-paper `graphify` knowledge graph and `docs/audit-governance/audit-ontology.json`, ingesting `bounded-audit-protocol`.
- Shipped `libs/silverfire_cat/` (`silverfire.cat.v1` canonical IR) and universal 1:1 HTML/SVG showcase at `site/silverfire-cat/` verified by `site/verify_mbt/` G1 to G6 Playwright visual geometry gates and `bounded-audit` episode `sf-cat-audit-01` (measured), ingesting `silverfire-category-diagrams`.
- Added reusable zero-Python mathematical writing and review stack in `skills/halmos/` (`51,640`-word corpus, pure-MoonBit `skills/halmos/lint_mbt/`, mandatory fresh-context Twin-Agent workflow) paired with zero-Python `skills/humanizer/`, ingesting `halmos-skill`.

## [2026-11-30 22:50] build | Cardano Conway ledger formal verification, browser lab, and 4-epoch multicore parity

- Completed Cardano Conway ledger modeling and implementation across `libs/cardano_ledger/`, `proofs/cardano/`, `models/quint/cardano_conway.qnt` (8 `invAll` invariants, model-checked), `spec/cardano_conway_proofs.lean` (proved), and interactive `site/cardano-lab/`, ingesting `cardano-conway-workflow` and refreshing `third-party-notices`.
- Verified bit-identical 4-epoch Sparse Merkle Tree `final_root` parity across `W=1..16` workers via `libs/cardano_ledger/conway_multicore.mbt` while preserving explicit `OOS-01` to `OOS-04` boundaries (measured).

## [2026-11-30 23:25] build | Silverfire 51x to 57x ECDSA hillclimb, N=20,000 dudect CT admission, and Safe Multicore Core USP

- Completed the pure-MoonBit 9x29 flat zero-allocation field hillclimb (`51x` to `57x` single-core speedup: `secp256k1_verify` `94.17 us` native / `89.32 us` `wasm-gc`, `secp256k1_sign_ct` `155.80 us` with mandatory self-verify, `p256_verify` `160.67 us`, `sha256_32b` `0.11 us`, measured), `1,938/1,938` Wycheproof exact, 100% 8-engine Matt Corallo interop (tested), and `N=20,000` `dudect` CT receipt `Admitted` (`max |t|=3.525 < 4.5`, `0 udiv/sdiv`, leaky control `|t|=2223.464`, measured), ingesting `ecdsa-modeling-workflow`.
- Landed the unanimous 3-0 Safe Multicore Core USP (`libs/silverfire_mt/`, `libs/silverfire_mt_web/`, `libs/crypto_execution/mt_dispatch.mbt`, `libs/crypto_ffi/` guarded page-aligned `mmap` with `PROT_NONE` + `MADV_DONTFORK` + `MADV_DONTDUMP` and live `fork()` `SIGSEGV` canary, `models/quint/silverfire_multicore.qnt` `6/6` invariants and `6/6` mutants killed, `obligations.mars` 24 rows `0` diagnostics, measured), ingesting `silverfire-multicore-obligations`.
- Curated 12 primary cryptographic assurance sources under `docs/crypto-assurance/sources/` (`MANIFEST.sha256`) ahead of the planned online Crypto Hard-Gate Checklist and `libs/formal_bridge/` (`moonc prove #1384`).

## [2026-11-30 23:42] ingest | Sync llm-wiki entities, concepts, sources, and 4 new SIM root causes ahead of 3-family audit

- Added 6 primary source pages (`ecdsa-modeling-workflow`, `silverfire-category-diagrams`, `silverfire-multicore-obligations`, `cardano-conway-workflow`, `bounded-audit-protocol`, `halmos-skill`), refreshed `third-party-notices`, added 4 entity and 2 concept pages, and updated `overview.md`, `SelunePlatform.md`, and `WorkstreamStatus.md`.
- Recorded 4 new SIM memory root causes under `llm-wiki/sim/` (`native-boxed-struct-alloc-storm`, `formal-to-impl-verification-gap`, `moonbit-nonatomic-rc-multicore`, `single-pass-prose-confirmation-bias`), rebuilt `SIM.md` and `wiki/index.md` via pure-MoonBit `./bin/selune wiki`, and verified zero lint errors before the 3-family crypto and multicore audit.

## [2026-12-01 00:05] build | Land Selune Warden, Implementation-Verification Bridge, MARS 6 impl-proof lanes, and 36-gate CAG checklist

- Landed pure-MoonBit persistent process watcher `libs/warden/` (`./bin/selune warden <init|tick|gate|status|brief>`, `skills/warden/`, `AGENTS.md`/`CLAUDE.md` Session-Start Protocol, `docs/warden/WARDEN-LOG.md`, permanent `WD-CAG-001` to `WD-CAG-003` guard), ingesting `selune-warden-skill`.
- Shipped `libs/formal_bridge/` (`./bin/selune formal <probe|dogfood|verify>`) and 6 native MARS 1.0 implementation-proof lanes (`lean_bv_decide`, `llvm_ct_smt`, `cbmc`, `binsec_rel`, `cryptoline`, `saw`): `openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json` proves `12/12` `L3` obligations and refutes `6/6` negative controls, `spec/silverfire_field_bv_proofs.lean` proves `25` Lean 4 theorems (`0 sorry`), `proofs/crypto/mont_fe9_kernels.mbt` discharges `30/30` `moon prove`, zero-drift `libs/cardano_ledger/kernels/` (`proof_enabled = true`) discharges `14/14` `moon prove`, and all 4 `.mars` ledgers pass with `0` diagnostics (proved / measured), ingesting `closing-implementation-gap`.
- Published the 36-gate Cryptographic Hard-Gate Checklist (`docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md`, `crypto-hard-gate-checklist.json`, `skills/crypto-assurance/`, indexed in `docs/audit-governance/audit-ontology.json`); pre-audit internal gating caught 3 genuine P0 defects (`fe9` raw array boundary fixed via opaque `Fe9` with `0` perf regression, `inv_mod_odd_u256_public(0)` infinite loop, and `sign.mbt` epoch/journal fail-open, measured), ingesting `crypto-audit-checklist` and `crypto-assurance-skill`.

## [2026-12-01 00:26] build | Multi-language FFI, dual-host multicore benchmarks, and Cardano Ledger v0.4.0+ spec-conformant roadmap

- Verified `ffi/c/` (`18/18` `sf_*` C ABI symbols under ASan/UBSan/TSan) and `bindings/{cpp,ts,rust,haskell}/`, dual-host benchmarks (`muninn` ARMv9 `93.2k/s` `secp256k1`, `58.5k/s` `P-256`, `3,572 tx/s` Conway 4k-tx, `99.4k/s` zero-SAB `wasm-gc`; `huginn` Intel `x86_64` `74.3 us`, `2.13x` OpenSSL, measured), and 29-row multicore MARS ledger (`0` diagnostics), refreshing `silverfire-multicore-obligations`.
- Published `docs/CARDANO-LEDGER-V040-REQUIREMENTS.md` defining 60 EARS requirements (`CL-REQ-001` to `CL-REQ-067`) across Milestones `M1` to `M6` (Intersect Conway/Dijkstra CDDL + Agda + conformance pinning, CBOR, `PULSER`/`RUPD`, Plutus V1 to V3 CEK, Silverfire `BIP-340` Schnorr + `BLS12-381` + VRF/KES, planned), ingesting `cardano-v040-requirements`.

## [2026-12-01 00:38] ingest | Sync llm-wiki and SIM.md with Warden, Formal Bridge, Multi-Language FFI, CAG-01..36, and Cardano v0.4.0+

- Added 5 source pages (`selune-warden-skill`, `closing-implementation-gap`, `crypto-audit-checklist`, `crypto-assurance-skill`, `cardano-v040-requirements`), refreshed `silverfire-multicore-obligations`, added 3 entity pages (`SeluneWarden`, `FormalVerificationBridge`, `CryptoAssuranceChecklist`) and 1 concept page (`DirectProofEnabledKernels`), and updated `overview.md`, `SelunePlatform.md`, `WorkstreamStatus.md`, and peer subsystem pages.
- Deployed and observed `formal-to-impl-verification-gap`, refreshed `moonbit-nonatomic-rc-multicore` evidence digest, added 4 new SIM root-cause entries (`pre-audit-cag-gate-p0-catch`, `warden-session-start-hygiene-drift`, `proof-mirror-implementation-drift`, `svg-geometry-misses-visual-overlap`), rebuilt `SIM.md` and `wiki/index.md` via `./bin/selune wiki`, and verified zero lint errors and zero orphans.

## [2026-12-01 00:41] decision | Owner permanent design ruling: Classic Algebraist (tikz-cd / Mac Lane) diagram standard for Silverfire Category Studio

- Adopted the permanent Classic Algebraist (`tikz-cd` / Mac Lane) standard for every `libs/silverfire_cat` diagram: mathematical serif fonts (`STIX Two Text`/`Cambria Math`/`Latin Modern Math`/Georgia), true Unicode math notation (`𝔽ₚ`, `𝔽ₙ`, `𝔾₁ ⊗ℤ 𝔾₂`, `∘`, `≠`, `≅`, `η`, `Δ`), genuine SVG `↠`/`↪`/`⇒` arrowheads (zero bracketed ASCII tags `[»]`/`[↪]`/`[≅]`), open-canvas algebraic objects on commutative and functor diagrams (no heavy dark-blue UI boxes), crisp Frobenius/comonoid spider dots strictly on the public wire they copy, and a standalone 2x Retina PNG download gallery (`site/silverfire-cat/gallery.html`).
- Recorded the ruling in `SilverfireCrypto.md`, `silverfire-category-diagrams.md`, `DirectProofEnabledKernels.md`, `WorkstreamStatus.md`, and `llm-wiki/sim/svg-geometry-misses-visual-overlap.md`.

## [2026-12-01 04:22] qa | Pre-Round-3 hardening wave, refreshed CT/formal/multicore receipts, SIM entry, and Dreamscape KG hydration

- Refreshed pinned SHA-256 receipts and deploy evidence across `llm-wiki/raw/SOURCES.tsv`, `llm-wiki/sim/`, and subsystem pages: `ecdsa-native-ct-receipt.json` (`db68627fd25ec172`), `ecdsa-native-ct-saturated-receipt.json` (`9bf49f427ca486cd`), `formal-bridge-impl-receipt.json` (`aad161911114b7d6`), `openspec/changes/selune-v030/verification/multicore/obligations.mars` (`47ba782fc35934e1`, 29 rows `0` diagnostics), and `libs/silverfire_mt/cmd/selune_mcw/moon.pkg` (`873f70406c899b7a`).
- Added SIM root-cause entry `round2-crypto-multicore-hardening` recording `R2-01` dynamic worker binary SHA-256 pinning, mandatory durable custody sink, strict guarded arena vault and C11 RFC 6979, replacement-generation startup quiescence, independent release manifest with live proof replay, unconditional MARS `witness`/`drop` vacuity checks with explicit evidence levels and Lean `#mars_audit_impl`, and headless subagent audit ceiling configuration.
- Verified `./bin/selune wiki lint` (`0` failures, `0` orphans, `0` stale sources) and `./bin/selune wiki sim lint` (`0` failures), and hydrated Dreamscape KG `ws-selune-v030` ahead of Round-3 review.

## [2026-12-01 05:43] qa | Post-arbitration Step-6 FixThenGateRecheck closures, refreshed receipts, SIM entry, and Dreamscape KG hydration
- Refreshed drifted SHA-256 digests in `llm-wiki/raw/SOURCES.tsv`, `llm-wiki/sim/formal-to-impl-verification-gap.md`, `llm-wiki/sim/moonbit-nonatomic-rc-multicore.md`, `llm-wiki/sim/round2-crypto-multicore-hardening.md`, `llm-wiki/wiki/entities/SilverfireCrypto.md`, `llm-wiki/wiki/entities/FormalVerificationBridge.md`, and `llm-wiki/wiki/syntheses/WorkstreamStatus.md` (`ecdsa-native-ct-receipt.json` `a3858b086e339bbb`, `ecdsa-native-ct-saturated-receipt.json` `f7ee3fe70bb7962a`, `formal-bridge-impl-receipt.json` `af960ff4b2a9acb6`, `release-manifest.json` `8d6579cf8cbf1031`, `obligations.mars` `ef3c8e9b5beade8c`).
- Added zero-model-name SIM entry `step6-arbitration-fix-recheck` (`llm-wiki/sim/step6-arbitration-fix-recheck.md`) covering bounded-audit Step-6 `FixThenGateRecheck` closures `F-01` (sealed `DurableJournalSink`), `F-02` (sealed `GuardedSecretVault` private fields and `open_native_strict()`), `F-03` (manifest `expected_target_sha256`, `expected_theorem_type`, and mandatory `--manifest`), `F-04` (exact-type `#mars_audit_impl` on receipt-backed `L3` Lean targets), and `SIM-9` cross-repo CT receipt symbol/registry sync check.
- Verified `./bin/selune wiki lint` (`0` failures, `0` orphans, `0` stale sources) and `./bin/selune wiki sim lint` (`0` failures), and hydrated Dreamscape KG `ws-selune-v030`.

## [2026-12-01 09:02] audit | Warden Ticks 0 to 81 process audit, live SIM collection, and SIM-1 to SIM-6 plus PROC-01/PROC-06 promotion

- Audited all 81 ticks of `docs/warden/WARDEN-LOG.md` (Ticks 0 to 79 session delta audits plus Tick 81 automated sweep; Tick 80 skipped), measuring `7` Critical, `30` High, `23` Medium, and `8` Improvement entries across `6h 32m` of active v0.3.0 work plus CI failure analysis across all 3 `.github/workflows/ci.yml` jobs and independent process audit findings `PROC-01` and `PROC-06` (measured).
- Executed live pure-MoonBit `./bin/selune wiki sim collect` (`llm-wiki/sim/observations/2026-12-01-collect.txt`: `moon_manifest_syntax_errors=0`, `stale_metric_drift_count=7`, `veil_mc_unbounded_oom=0`, `wcag_contrast_failures=0`) and `./bin/selune wiki sim observe-due` (`0` windows due), and pinned immutable commit evidence `912a0b3` on `warden-session-start-hygiene-drift`.
- Registered 8 new metrics in `llm-wiki/sim/metrics.json` and promoted 8 proposed root-cause entries via `./bin/selune wiki sim`: `pre-commit-hygiene-gate-drift` (`SIM-1`), `optimization-cell-mars-pin-drift` (`SIM-2`), `end-of-wave-scratch-reaping` (`SIM-3`), `silverfire-6surface-abi-parity` (`SIM-4`), `crypto-raw-fixedarray-unsafe-ban` (`SIM-5`), `ci-host-portability-drift` (`SIM-6`), `shell-errexit-swallowed-test-failures` (`PROC-01`), and `receipt-producer-consumer-fanout-drift` (`PROC-06` / `SIM-9`).
- Rebuilt `llm-wiki/SIM.md` (`22` entries: `3` fixed, `1` regressed, `18` open) and verified `./bin/selune wiki lint` (`0` failures, `0` orphans) and `./bin/selune wiki sim lint` (`0` failures).

## [2026-12-01 12:00] qa | Atomic post-audit evidence sync across Cleanup, ADT, Security Audit, and Halmos Docs waves

- Finalized the Cleanup, ADT hardening, dual-family external security audit, and Halmos documentation waves with one atomic downstream receipt and MARS 1.0 pin sync (`PROC-06`): refreshed `proofs-crypto.{default,machine-int}.policy.json` (`255cc642130c3158` / `70f544b3b91b9015`, `31/31` goals verified with `0` rejections), `ecdsa-native-ct-receipt.json` (`b1c1f6ebf145c539`, `19/19` signing, field, and RFC 6979 workloads, idle `max|t|=2.599`, `65` live `objdump` symbols with `0` leaks), `ecdsa-native-ct-saturated-receipt.json` (`ed3a9a380db9ee39`, 16-worker saturated `max|t|=3.785` across `984,064` signatures at `66,088/s`), `ecdsa-quint-mutants-receipt.json` (`20f05117e39643c5`, `17/17` mutants killed), `spec/receipts/lean-build-receipt.json` (`124f77a18e35261a`, `128/128` Lean 4.35.0 theorems, `0` sorry), and `libs/formal_bridge/fixtures/release-manifest.json` (`d95e519fe463af93`, live replay `20/20` green).
- Synced downstream consumers (`libs/silverfire_cat`, `site/silverfire-cat/{silverfire_cat_mbt.mjs,atlas-presets.json}`, `site/ecdsa-lab/{ecdsa_mbt.mjs,data/lab-data.json}`, `site/silverfire/index.html`, and `README.md`), zeroed all stale `code_pin` and evidence digests across all 12 `.mars` ledgers (`fe9_eq_mask` updated to `fe9_secp_eq_mask`), refreshed stale SIM deploy evidence in `llm-wiki/sim/` and `llm-wiki/SIM.md`, and verified `./bin/selune wiki lint` (`0` failures) and `./bin/selune wiki sim lint` (`0` failures).

## [2026-12-01 15:50] qa | Wave 5C Phase-2 atomic MARS 36/36 sync, mutation campaign, downstream sync, and v0.3.1 release gating

- Executed the standing cryptographic mutation campaign (`openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json`, `89277300a2e712cc`) against a green baseline, killing `13/13` (`100%`) seeded mutants across field, curve, codec, custody, `moon prove`, MARS 1.0, and Lean audit layers with `0` survivors, `0` tool errors, and verified byte-exact source and `.olean` restoration (measured).
- Completed atomic MARS 1.0 synchronization across all `12/12` ledgers (`424/424` verified 64-hex pins): covered all `36/36` `CAG-01` to `CAG-36` gates in `openspec/changes/selune-ecdsa/obligations.mars` with `16/16` live Quint custody invariants and `16/16` mutants killed, closed all `7` multicore `MARS-E063` rows with `8/8` live invariants and `8/8` mutants killed, refreshed dual-prelude Cardano `moon prove` receipts (`14/14` each), fixed `mars1 audit` drop-status parity (`disproved` / `counterexample`) and `libs/warden` quoted mutant label parsing, and passed all `12/12` `mars check --fresh`, `2/2` `--exercise`, and `6/6` `mars audit --fresh` gates (proved / measured).
- Synced `docs/crypto-assurance/crypto-hard-gate-checklist.json`, `libs/silverfire_cat` (`231/231` native, `199/199` JS), `site/` bundles (`verify-site` `0` errors), `bin/selune` and `README.md` (`v0.3.1`), `libs/ramdisk` (`455/455`) and `libs/sim` (`115/115`) integration tests (`46/46` libraries green), and `llm-wiki/sim/` deploy evidence hashes, clearing all 12 release gates with `0` critical or high Warden findings (measured).

## [2026-12-01 17:38] build | Wave 6 v0.3.1 sync: 3D Curve docs, linear-memory WASM signing, 28 Lean blinding proofs, Quint/Playwright verification, and 13/13 MARS closure

- Integrated Wave 6 deliverables on top of `f0726b1`: interactive 3D elliptic-curve explorer and animated preview (`site/silverfire/curve/`, `site/silverfire/assets/silverfire-curve-poster.webp`, `design/art/silverfire/silverfire-curve-preview.webp`, `site/site-manifest.json`, `.github/workflows/pages.yml`), linear-memory Wasm signing engine (`libs/crypto_wasm_signer/`, `207/207` native, `178/178` wasm, `16/16` dual-prelude `moon prove`, `2/2` compile-fail fixtures, `195,828` B fixed 64-page unshared `.wasm`), and zero-dependency browser custody runtime (`bindings/wasm-signer/`, `11/11` Node conformance, `5/5` live Playwright Chromium 159 E2E, scoped timing leaky control `|t|=22.6831` vs Wasm `|t|=2.2205` with `promotesToConstantTimeProof=false`, measured / tested).
- Verified `spec/wasm_signing_algebra_proofs.lean` (+28 audited `WasmSigningAlgebra` theorems bringing `EcdsaProofAudit` to `145/145` and `ProofAudit` to `215/215`, `0` sorry, standard axioms only) and `models/quint/wasm_signing_custody.qnt` (`20,000x40` clean simulation, `7/7` witnesses reached, `8/8` live mutants killed, proved / model-checked).
- Closed MARS 1.0 ledger #13 (`openspec/changes/selune-wasm-signing/obligations.mars`, `51/51` DrWatt coverage, 4 kernel-audited Lean blinding rows with existential witnesses and 7 premise-drop controls, 8 live Quint mutant controls, and 4 permanently open `NonUpgradableEvidence` trust boundaries `WasmSign030/047/048/049`), refreshed all cross-ledger SHA-256 pins (`selune-cardano-ledger`, `selune-ecdsa`, `spec/receipts/lean-build-receipt.json`, `openspec/changes/selune-ecdsa/receipts/lean-build-receipt.json`), wired `.gitignore`, `.github/workflows/ci.yml`, and `README.md`, and verified all `13/13` platform gates green (`47/47` `libs/` passing, measured).
