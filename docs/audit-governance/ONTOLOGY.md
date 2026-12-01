# Selune Audit Governance Knowledge Base & Ontology

This directory holds the permanent research corpus, `graphify` knowledge graph, and Dreamscape-compatible typed ontology governing Selune's bounded risk-tiered audit termination (`libs/policy/audit_termination.mbt` and the `bounded-audit` fleet skill) and its 3-family Cryptographic + Safe Multicore hard-gate assurance suite (`CAG-01`..`CAG-36`).

## 1. Archived Research Corpus (`papers/`)

All 9 sources in `docs/audit-governance/papers/` are archived as cleaned Markdown with provenance frontmatter and verified by `docs/audit-governance/papers/MANIFEST.sha256` (`sha256sum -c MANIFEST.sha256`):

| File | Source | Core Audit-Governance Contribution |
|---|---|---|
| `arxiv-2611.39096-stance-entropy-judge-evaluation.md` | Bilgin et al. (Nov 2026) | Shannon stance-entropy termination (`H < H_max*(1 - exp(-0.14*n))`) and selective 8-dimension Round-2 judge stability; shows protocol-task mismatch degrades MAD. |
| `arxiv-2610.36151-evidential-dependence-mad.md` | Cao et al. (Oct 2026) | Axiomatic Root Replication Invariance (RRI), Information Necessity Boundary (Thm. 5), Lineage Quotient `q_L`, and `LQ-DF-QuAD` (`FASR=0` vs occurrence DF-QuAD `0.98` on AVeriTeC). |
| `arxiv-2608.30373-beyond-consensus-downward-bias.md` | Song et al. (EMNLP 2026) | Strict-stance dominance and downward bias under asymmetric judge roles (`RMSE 0.935` vs Single Judge `0.644`); persists across cross-model swaps; Symmetric MAD largely recovers alignment. |
| `arxiv-2608.23029-meta-moderator-mad.md` | Hu et al. (Aug 2026) | Decouples debate from a Monitoring-Control-Adjudication decision layer (`CONTINUE`/`STOP` + forced decision at `T_max`); cuts mis-aggregation `77->15` (MMLU) and `42->9` (StrategyQA). |
| `arxiv-2610.33509-secprbench-agentic-code-review.md` | Yang et al. (Oct 2026) | SecPRBench (265 real bug-introducing PRs + fixed companions): frontier recall `32.5%-78.1%` (oracle `91.3%`), 68% of misses are mechanism misdiagnoses in the right file, harness asymmetry (`-8.3` vs `+7.7` pts), criteria-first judge + 3-snapshot PoC oracle. |
| `arxiv-2610.16814-stablejudge-adversarial-defense.md` | Hu et al. (Oct 2026) | Externalized 0.13B Tagger-Verifier Sentry (`99.97%` unseen char IoU, `0.00%` clean FPR) + deterministic logit readout (`r: 0.0213->0.2026`) defending LLM judges from score-hijacking prompt injection. |
| `arxiv-2607.27783-reasoning-consensus-weighted-dag.md` | Parulekar et al. (Jul 2026) | Bundle-preserving AND/OR DAG merging and cross-trace attestation weighting; beats matched-budget majority vote on all 6 benchmarks while exposing auditable proof subgraphs. |
| `fagan-inspection.md` | Fagan (1976, 1986) | Formal pre-specified entry/exit criteria, major vs minor defect classification, bounded rework, and moderator follow-up verification. |
| `do178c-nasa-ivv-risk-tiers.md` | Reference Note | Maps DO-178C DAL A-E and NASA-STD-8739.8 IV&V independence to Selune's mechanical `T0`-`T3` audit tiers, non-waivable hard blocks, and Lyapunov hard stop. |

## 2. `graphify` Knowledge Graph (`graphify-out/`)

Built over `docs/audit-governance/papers/`, `docs/crypto-assurance/crypto-hard-gate-checklist.json`, and the landed Selune v0.3.0 / Silverfire crypto, multicore, diagram, and formal-assurance artifacts:

- **Outputs:**
  - `graphify-out/graph.json` — GraphRAG-ready NetworkX JSON (**116 nodes, 275 edges, 11 communities, 7 hyperedges**, `0` dangling endpoints, `0` duplicate node IDs, `0` duplicate pairs, `0` self-loops, `0` orphans).
  - `graphify-out/GRAPH_REPORT.md` — full summary (`244` `EXTRACTED`, `29` `INFERRED`, `2` `AMBIGUOUS`), 11 community hubs, top 12 god nodes, 7 hyperedges, and cross-domain bridges.
  - `graphify-out/graph.html` — interactive `vis-network` visualization regenerated directly from `graph.json`.
  - `graphify-out/.graphify_labels.json` & `graphify-out/manifest.json` — community labels (`0..10`) and ingested source hashes.
- **Communities (11):**
  - `C0`-`C6` — Original 7 audit-governance literature communities (53 nodes).
  - `C7` — `Crypto Hard-Gate Assurance Checklist (CAG-01..CAG-36)` (45 nodes: checklist hub, 8 domains `D1`-`D8`, all 36 gates `CAG-01`..`CAG-36` with 72 adversarial attack prompts).
  - `C8` — `Silverfire Optimized Crypto Stack (51x-57x Hillclimb & CT)` (6 nodes: `crypto_codec`, `crypto_field`, `crypto_curve`, `crypto_ecdsa/verify.mbt`, `ecdsa-benchmarks.json`, `ecdsa-native-ct-receipt.json`).
  - `C9` — `Safe Multicore Isolation & Guarded Secret Arena (MADV_DONTFORK)` (7 nodes: `silverfire_mt`, `silverfire_mt_web`, `mt_dispatch.mbt`, `conway_multicore.mbt`, `crypto_ffi`, `silverfire_multicore.qnt`, `multicore/obligations.mars`).
  - `C10` — `Exposition, Diagram Studio & Formal Implementation-Proof Lanes` (5 nodes: `skills/halmos`, `skills/humanizer`, `libs/silverfire_cat` + `site/verify_mbt`, planned `libs/formal_bridge/` blueprint in `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`, `libs/mars`).
- **Live Query Examples** (run from `docs/audit-governance/`):
  ```bash
  graphify path "CAG-23: Native ScopedSecretBuffer Guarded Arena (mmap + PROT_NONE + mlock + MADV_DONTFORK/DONTDUMP)" "Non-Waivable Deterministic Hard Blocks" --undirected
  graphify path "Silverfire Z-Inversion-Free ECDSA Verify (X == r * Z^2)" "Cardano Conway Multicore Ledger (Bit-Identical 4-Epoch SMT final_root W=1..16)" --undirected
  graphify explain "Silverfire Primary-Source Crypto Hard-Gate Checklist (36 Gates, 8 Domains, 72 Attack Prompts)"
  ```

## 3. Dreamscape-Compatible Audit Governance Ontology (`audit-ontology.json`)

`docs/audit-governance/audit-ontology.json` (`source_rev: "audit-governance-v2-2026-12-01"`) follows Dreamscape's exact JSON ontology schema (`ontology_version`, `source_id`, `source_rev`, `classes`, `relations`, `nodes`, `edges`) with **15 classes, 22 strictly typed unique relations, 142 entities, and 406 edges** (`0` dangling endpoints, `0` domain/range violations, `0` duplicate IDs, `0` orphan entities).

### Classes (15)

| Class | Count | Purpose |
|---|---|---|
| `Paper` | 9 | Primary research papers and standards archived in `papers/`, pinned by `sha256` from `MANIFEST.sha256`. |
| `EmpiricalFailureMode` | 9 | Quantified failure modes of multi-agent debates, judges, and agentic code review. |
| `StoppingRule` | 11 | Formal stopping, aggregation, deduplication, and grading mechanisms from literature and Selune policy. |
| `AuditTier` | 4 | Mechanical risk tiers `T0`, `T1`, `T2`, `T3` with round caps and independence floors. |
| `FindingClass` | 4 | `Discovery` (Round 1) and Round `>= 2` 3-class admissibility (`FixVerification`, `FixRegression`, `LateWithReproducer`). |
| `EvidenceStatus` | 10 | Machine gate outcomes (`Proved`, `Passed`, `Failed`, `Disproved`, `Counterexample`, `Timeout`, `Unknown`, `Unsupported`, `Cancelled`, `ToolError`). |
| `ArbitrationRole` | 5 | Disjoint roles: `Author`, `PrimaryAuditor`, `SecondaryAuditor`, `ExternalArbiter`, `OwnerAuthority`. |
| `TieBreakerVerdict` | 5 | Typed arbitration verdicts: `Dismiss`, `DeferToLedger`, `UpholdFixRequired`, `UpholdEscalate`, `HardBlockEscalate`. |
| `NonWaivableCondition` | 5 | Deterministic hard blocks that override any arbiter `Dismiss` or `DeferToLedger`. |
| `PolicyInvariant` | 8 | Formal obligations proved/tested on `libs/policy/audit_termination.mbt` and pinned in MARS. |
| `AssuranceDomain` | 8 | Primary-source cryptographic and multicore assurance domains `D1`-`D8` from `crypto-hard-gate-checklist.json`. |
| `CryptoAuditGate` | 36 | Hard-gate checks `CAG-01`..`CAG-36` (`33 HardBlock`, `3 Required`, `72` adversarial attack prompts). |
| `TargetArtifact` | 19 | Landed Silverfire crypto modules/receipts (6), Safe Multicore & guarded-arena modules/models (7), and governance/diagram/formal artifacts (6). |
| `AssuranceFramework` | 5 | Reusable Selune subsystems (`silverfire-crypto-stack`, `silverfire-safe-multicore`, `crypto-hard-gate-assurance`, `halmos-humanizer-exposition`, `formal-bridge-mars-lanes`). |
| `PrimaryStandard` | 4 | External cryptographic, timing, and formal implementation-verification primary standard groups. |

### Typed Relations (22)

- **Original 14 bounded-audit relations:**
  - `DISCOVERS` (`Paper -> EmpiricalFailureMode`)
  - `FORMALIZES` (`Paper -> StoppingRule`)
  - `MITIGATES` (`StoppingRule -> EmpiricalFailureMode`)
  - `OVERRIDES` (`NonWaivableCondition -> TieBreakerVerdict`)
  - `TRIGGERS` (`EvidenceStatus -> NonWaivableCondition`)
  - `REQUIRES_DISJOINT` (`ArbitrationRole -> ArbitrationRole`)
  - `GUARANTEES_TERMINATION` (`StoppingRule -> PolicyInvariant`)
  - `MAPS_TO_POLICY` (`AuditTier -> PolicyInvariant`)
  - `ADMITS_FINDING_CLASS` (`StoppingRule -> FindingClass`)
  - `GOVERNED_BY_RULE` (`AuditTier -> StoppingRule`)
  - `EMITS_VERDICT` (`ArbitrationRole -> TieBreakerVerdict`)
  - `ENFORCES_INVARIANT` (`PolicyInvariant -> NonWaivableCondition`)
  - `SETTLES_BY_VERDICT` (`PolicyInvariant -> TieBreakerVerdict`)
  - `SATISFIES_GATE` (`EvidenceStatus -> PolicyInvariant`)
- **Added 8 crypto/multicore hard-gate & framework relations:**
  - `BELONGS_TO_DOMAIN` (`CryptoAuditGate -> AssuranceDomain`)
  - `COVERS_ARTIFACT` (`CryptoAuditGate -> TargetArtifact`)
  - `ENFORCED_AT_TIER` (`CryptoAuditGate -> AuditTier`)
  - `HARD_BLOCKS_VIA` (`CryptoAuditGate -> NonWaivableCondition`)
  - `GROUNDED_IN_STANDARD` (`AssuranceDomain -> PrimaryStandard`)
  - `PART_OF_FRAMEWORK` (`TargetArtifact -> AssuranceFramework`)
  - `GOVERNS_FRAMEWORK` (`AuditTier -> AssuranceFramework`)
  - `VALIDATES_INVARIANT` (`AssuranceFramework -> PolicyInvariant`)

## 4. How `bounded-audit`, `libs/policy`, and the 3-Family Crypto + Multicore Audit Consume This Knowledge Base

1. **Tier Classification & Hard-Gate Wiring (`CryptoAuditGate -> AuditTier / NonWaivableCondition`):** Every cryptographic and multicore hard gate `CAG-01`..`CAG-36` maps to `tier:T3`, and all `33 HardBlock` gates bind directly to `NonWaivableCondition` nodes so no prose arbitration round can waive a failing cryptographic, memory-safety, CT disassembly, or `nm` zero-secret gate.
2. **Evidence Coverage Across Landed Artifacts (`CryptoAuditGate -> TargetArtifact -> AssuranceFramework`):** Auditors traverse directly from any gate (`CAG-01`..`CAG-36`) to the exact Silverfire crypto modules (`libs/crypto_codec`, `libs/crypto_field`, `libs/crypto_curve`, `libs/crypto_ecdsa/verify.mbt`), measured receipts (`ecdsa-benchmarks.json`, `ecdsa-native-ct-receipt.json`), Safe Multicore isolation stack (`libs/silverfire_mt`, `libs/silverfire_mt_web`, `libs/crypto_ffi`, `conway_multicore.mbt`, `silverfire_multicore.qnt`, `multicore/obligations.mars`), and reusable governance/formal frameworks (`skills/halmos`, `skills/humanizer`, `libs/silverfire_cat`, `libs/mars`, and planned `libs/formal_bridge/`).
3. **Disjoint Arbitration & Lyapunov Hard Stop:** Unresolved Critical/High findings at round `X` emit one blinded Arbitration Packet to a disjoint `ExternalArbiter`, subject to strict `NonWaivableCondition` dominance (`HardBlockEscalate -> EscalatedToOwner`) and strictly decreasing `M(s) = 2 * rounds_left + (0 if arbitration_used else 1)`.
