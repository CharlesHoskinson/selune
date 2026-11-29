---
title: MARS Obligation Compiler
type: entity
tags: mars, verification, lean4, quint, veil, obligations
sources: docs/MARS.md; mars-next/SUMMARY.md; mars-next/spec/MARS-1.0-SPEC.md
last_updated: 2026-11-29
---

## Overview

MARS (Machine-Audited Requirement Specification) is Selune's obligation compiler (`mars 1.0`). It translates structured `.mars` requirement modules into content-addressed obligation graphs that link human specifications (Markdown or DrWatt) to Lean 4 kernel theorems, bounded Quint/Veil model checks, non-vacuity controls, and explicit trust catalogs.

## Native MoonBit 1.0 RC1 Implementation

- **Canonical compiler**: `libs/mars` (CLI `mars1`, invoked via `./bin/selune mars` or built with `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)`), governed by [[mars-1-0-spec]] with zero Python code in MARS.
- **Built-in verification**: Pure MoonBit multi-target packages (`src/syntax`, `src/checker`, `src/emit` including Draft 2020-12 structural schema validator `schema_check.mbt`, and `cmd`) pass 21/21 `wasm`, 21/21 `js`, and 23/23 `native` tests (65/65 total, 0 warnings), native `mars1 self-test` (canonical row hashes across `12/12` `token_escrow` and `10/10` `selune_commit_queue` rows, schema validation, and M1 through M11 regressions), and 10/10 project-agnostic checklist steps via `mars1 verify-checklist` with zero Python on PATH (measured; see [[mars-next-summary]]).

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
