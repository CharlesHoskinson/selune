---
title: MARS Obligation Compiler
type: entity
tags: mars, verification, lean4, quint, veil, obligations
sources: docs/MARS.md; mars-next/SUMMARY.md; mars-next/spec/MARS-1.0-SPEC.md
last_updated: 2026-11-28
---

## Overview

MARS (Machine-Audited Requirement Specification) is Selune's obligation compiler (`mars 1.0`). It translates structured `.mars` requirement modules into content-addressed obligation graphs that link human specifications (Markdown or DrWatt) to Lean 4 kernel theorems, bounded Quint/Veil model checks, non-vacuity controls, and explicit trust catalogs.

## Reference and Native Implementations

- **Reference compiler**: `mars-next/tools/mars1/mars1.py`, governed by [[mars-1-0-spec]] and passing 29/29 regression tests and 10/10 checklist items (measured; see [[mars-next-summary]]).
- **Native MoonBit library**: `libs/mars`, undergoing Round-2 audit alignment (Track R2-A, findings M1 through M11) to achieve byte-identical canonical row digests (`12/12` `token_escrow` and `10/10` `selune_commit_queue` rows), audit-gated proof credit, and recursive pinned `import` resolution.

## Measured Case Studies

- **`token_escrow` (measured)**: 10/10 requirements covered across 12 graph rows, 4 model proofs, 1 implementation proof, 3 owed journal obligations, pinned Quint IR SHA-256 prefix `b561d04a`.
- **`selune_commit_queue` (measured)**: 1/18 requirements covered across 10 graph rows, 7 model proofs, 1 open implementation refinement obligation, pinned Quint IR SHA-256 prefix `e9e3cefa`.

## Core Rules

- **Fail-closed release gate**: Any missing elaborator, unverified proof, stale review, or unresolved imported `MUST` row remains `OWED` and blocks release.
- **Non-vacuity controls**: Every stubbed requirement carries a satisfiability `witness`, per-premise `drop` counterexamples for each `WHERE` guard, and closed-proposition checks unless an explicit `trivial "reason"` exception is recorded.
- **Explicit trust boundaries**: Distinguishes `smt ... trusted`, `smt ... replayed`, `model-checker ... bounded`, `compiler native_decide`, and standard Lean kernel axioms (`propext`, `Classical.choice`, `Quot.sound`).

## Related Pages

- Conceptual framework: [[ThreeLevelAssurance]], [[NonUpgradableEvidence]], [[ContentAddressedIdentity]].
- Primary docs: [[mars-guide]], [[mars-1-0-spec]], [[mars-next-summary]].
- Target systems: [[SpeculativeCommitQueue]], [[SelunePlatform]].
