---
title: Speculative Commit Queue
type: entity
tags: queue, cas, replay, verification, quint, lean
sources: docs/ARCHITECTURE-INFRASTRUCTURE.md; CONTRACTS.md; mars-next/SUMMARY.md
last_updated: 2026-11-28
---

## Overview

The Speculative Commit Queue (`libs/queue`) serializes validated candidate changes from concurrent [[WorktreeCells]] onto the main repository branch using compare-and-swap (CAS) tree publication, batch validation, and [[ReadSetSemanticReplay]].

## Publication and Evidence Rules

- **Exact tree CAS landing**: Publication builds complete parent trees via Git index operations (preserving tracked files, symlinks, and `export-ignore` paths) and updates refs only when the expected parent matches the exact validated tree ID.
- **No false batch passes**: Round-1 remediation (P0-10, P0-11) fixed mixed-batch skipping and prefix attribution so passing evidence is recorded strictly for tree IDs that actually ran and passed validation.
- **Atomic revert journaling**: Reverts materialize the inverse tree before validation and record supersession as a separate immutable event after landing, preserving original evidence ID stability (P0-02, P0-05).

## Formal Verification Evidence

- **Bounded model checking (measured)**: Quint/Veil explored **4,059,693 states** with 0 violations of all 5 declared queue safety properties; 12/12 queue scenarios pass.
- **Unbounded Lean 4 proofs (measured)**: `spec/commit_queue_proofs.lean` certifies all 5 queue properties using only `propext`, `Classical.choice`, and `Quot.sound`.
- **MoonBit helper proofs (measured)**: `libs/queue/proofs/kernel.mbt` proves 4/4 helper goals under both unbounded and machine-integer models.
- **MARS obligation tracking (measured)**: `selune_commit_queue` records 7 model proofs and keeps 1 open implementation refinement obligation visibly `OWED` (IR SHA-256 prefix `e9e3cefa`; see [[mars-next-summary]]).

## Related Pages

- Core mechanisms: [[ReadSetSemanticReplay]], [[NonUpgradableEvidence]], [[WorktreeCells]].
- Verification framework: [[MarsObligationCompiler]], [[ThreeLevelAssurance]], [[SelunePlatform]].
