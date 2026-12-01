# Graph Report - Audit Governance & Crypto/Multicore Assurance KG (2026-12-01)

## Corpus & Artifact Scope
- 9 archived audit-governance papers (`docs/audit-governance/papers/`, ~83,625 words)
- Primary-source crypto hard-gate checklist (`docs/crypto-assurance/crypto-hard-gate-checklist.json`: 8 domains `D1`-`D8`, 36 hard-gate checks `CAG-01`..`CAG-36`, 72 adversarial attack prompts)
- Silverfire v0.3.0 optimized crypto stack & receipts (`libs/crypto_codec`, `libs/crypto_field`, `libs/crypto_curve`, `libs/crypto_ecdsa/verify.mbt`, `ecdsa-benchmarks.json`, `ecdsa-native-ct-receipt.json`)
- Safe Multicore Core USP (`libs/silverfire_mt`, `libs/silverfire_mt_web`, `libs/crypto_execution/mt_dispatch.mbt`, `libs/cardano_ledger/conway_multicore.mbt`, `libs/crypto_ffi`, `models/quint/silverfire_multicore.qnt`, `openspec/changes/selune-v030/verification/multicore/obligations.mars`)
- Reusable governance, diagram, and formal assurance frameworks (`skills/halmos`, `skills/humanizer`, `libs/silverfire_cat` + `site/verify_mbt`, `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md` -> `libs/formal_bridge/`, `libs/mars`)

## Summary
- **116 nodes · 275 edges · 11 communities · 7 hyperedges**
- Integrity: `0` dangling edge endpoints · `0` duplicate node IDs · `0` duplicate undirected pairs · `0` self-loops · `0` orphan nodes
- Confidence breakdown: `244` `EXTRACTED` (`88.7%`) · `29` `INFERRED` (`10.5%`) · `2` `AMBIGUOUS` (`0.7%`)

## Communities (11)
| ID | Community | Nodes |
|---|---|---|
| 0 | Evidential Dependence & Weighted DAG Aggregation | 13 |
| 1 | Risk-Tiered Assurance, Fagan & Selune Hard Stop | 8 |
| 2 | Agentic Security Code Review (SecPRBench) | 7 |
| 3 | Stance Entropy & Debate Decision Protocols | 7 |
| 4 | Meta-Cognitive Moderation & Adaptive Stopping | 6 |
| 5 | Judge Role Asymmetry & Downward Bias | 6 |
| 6 | Adversarial Judge Defense & Score Sanitization | 6 |
| 7 | Crypto Hard-Gate Assurance Checklist (CAG-01..CAG-36) | 45 |
| 8 | Silverfire Optimized Crypto Stack (51x-57x Hillclimb & CT) | 6 |
| 9 | Safe Multicore Isolation & Guarded Secret Arena (MADV_DONTFORK) | 7 |
| 10 | Exposition, Diagram Studio & Formal Implementation-Proof Lanes | 5 |

## Top God Nodes (by degree)
1. `Silverfire Z-Inversion-Free ECDSA Verify (X == r * Z^2)` (`C8`) — 23 edges
2. `MARS 1.0 Checker & Implementation-Proof Lanes (libs/mars/)` (`C10`) — 17 edges
3. `Lyapunov Hard-Stop Termination Measure & Blinded Disjoint Arbiter` (`C1`) — 12 edges
4. `Silverfire Primary-Source Crypto Hard-Gate Checklist (36 Gates, 8 Domains, 72 Attack Prompts)` (`C7`) — 12 edges
5. `Silverfire Jacobian 3M+4S/3M+5S, GLV & 16x16 L1 CT Comb` (`C8`) — 11 edges
6. `Silverfire 9x29 Zero-Alloc Field, Solinas & Binary GCD` (`C8`) — 11 edges
7. `Guarded Secret Arena (mmap + PROT_NONE + MADV_DONTFORK/DONTDUMP + SIGSEGV Canary)` (`C9`) — 10 edges
8. `Silverfire Native aarch64 CT Receipt (N=20,000, Admitted, 0 udiv/sdiv)` (`C8`) — 10 edges
9. `Formal Bridge Implementation-Proof Architecture (LeanBvDecide + LlvmCtSmt + CBMC/BINSEC/CryptoLine/SAW)` (`C10`) — 9 edges
10. `Replication or Corroboration: Evidential Dependence in MAD (arXiv:2610.36151)` (`C0`) — 8 edges
11. `CAG-30: Four-Target Bit-Identical Determinism (native == wasm-gc == wasm == js)` (`C7`) — 8 edges
12. `Selune Bounded Audit Tiers (T0-T3) & Monotone Tier Latch` (`C1`) — 8 edges

## Hyperedges (7)
1. `he_bounded_audit_termination_mechanisms` — Bounded Multi-Agent Audit Termination Mechanisms (5 nodes)
2. `he_evidential_independence_and_dedup` — Evidential Independence, Root Deduplication, and Structural Aggregation (5 nodes)
3. `he_judge_integrity_and_hard_gates` — Judge Integrity, Anti-Bias Blinding, and Deterministic Hard Gates (5 nodes)
4. `he_silverfire_crypto_hillclimb_and_ct` — Silverfire 51x-57x ECDSA Hillclimb & Native CT Verification Chain (6 nodes)
5. `he_silverfire_safe_multicore_isolation` — Silverfire Safe Multicore Isolation, Guarded Arena & W-Invariant Determinism (7 nodes)
6. `he_crypto_hard_gate_eight_domains` — 36 Primary-Source Crypto Hard Gates (`CAG-01`..`CAG-36`) Across 8 Domains (10 nodes)
7. `he_reusable_exposition_and_impl_proof_frameworks` — Reusable Selune Exposition, Diagram Studio & Implementation-Proof Frameworks (6 nodes)

## Key Cross-Domain Bridges
- `Silverfire Primary-Source Crypto Hard-Gate Checklist` (`C7`) -> `Selune Bounded Audit Tiers (T0-T3)` (`C1`), `Non-Waivable Deterministic Hard Blocks` (`C1`), `Criteria-First Root-Cause Judge` (`C2`), and `MARS 1.0 Checker & Implementation-Proof Lanes` (`C10`).
- `Halmos Exposition Skill (Twin-Agent + lint_mbt)` (`C10`) -> `Lyapunov Hard-Stop Termination Measure & Blinded Disjoint Arbiter` (`C1`) via bounded `<=2`-cycle convergence.
- `Formal Bridge Implementation-Proof Architecture` (`C10`) -> `Guarded Secret Arena (MADV_DONTFORK)` (`C9`, CBMC target) and `Silverfire Native aarch64 CT Receipt` (`C8`, `LlvmCtSmt` / `BINSEC/Rel` extension).
- `Silverfire Z-Inversion-Free ECDSA Verify` (`C8`) -> `Deterministic Multicore Dispatch` (`C9`) -> `Cardano Conway Multicore Ledger (W=1..16 SMT)` (`C9`).
