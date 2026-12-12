---
title: Three-Level Assurance
type: concept
tags: assurance, formal-verification, quint, veil, lean4, testing
sources: docs/MARS.md; mars-next/SUMMARY.md; mars-next/spec/MARS-1.0-SPEC.md
last_updated: 2026-11-29
---

## Definition

Three-Level Assurance structures verification in Selune into three complementary, non-interchangeable tiers so every claim matches the exact mathematical strength of its artifact:

1. **Level 1 (Executable Tests and Deterministic Simulation)**: Unit/integration suites across `wasm`, `native`, and `js`, headless browser checks (`site/verify_site.py`), and deterministic simulation testing (DST: 1,000,000 runtime schedules reproducing checksum `5500458998222363781`, measured).
2. **Level 2 (Bounded Model Checking via Quint and Veil)**: Exhaustive explicit-state exploration under declared finite bounds (for example `spec/cell_lifecycle_test.qnt` exploring **15,939,310 states in 48.613 seconds** under `mcStateBound` and `spec/commit_queue.qnt` exploring **4,059,693 states**, both measured with 0 invariant violations).
3. **Level 3 (Unbounded Machine-Checked Proofs and Refinement)**: Lean 4 kernel proofs certifying parametric invariants over all reachable states using only `propext`, `Classical.choice`, and `Quot.sound` (14 audited obligations across queue and cells), paired with `moon prove` solver proofs (`z3 5.3.3`) and explicit MARS refinement rows connecting models to production code.

## Non-Vacuity and Refinement Discipline

- Model invariants alone never close implementation rows in [[MarsObligationCompiler]]; the author must prove the refinement relation between the running program and the model.
- Every stubbed MARS requirement carries a non-vacuity `witness` and its own `drop` for each `WHERE` premise so vacuous implications cannot masquerade as strong guarantees.
- Explicitly documents remaining gaps, such as the 1 open implementation refinement row in `selune_commit_queue` and 3 owed journal obligations in `token_escrow` (see [[mars-next-summary]]).

## Related Pages

- Core compiler and principles: [[MarsObligationCompiler]], [[NonUpgradableEvidence]], [[ContentAddressedIdentity]].
- Verified systems: [[WorktreeCells]], [[SpeculativeCommitQueue]], [[LedgerFlow]].
- Primary sources: [[mars-guide]], [[mars-1-0-spec]], [[mars-next-summary]].
