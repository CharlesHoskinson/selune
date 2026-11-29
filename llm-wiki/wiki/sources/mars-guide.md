---
title: MARS Obligation Compiler Guide
type: source
date: 2026-11-28
source_file: docs/MARS.md
source_url: local
tags: mars, verification, obligations, quint, lean, veil
sources: docs/MARS.md
last_updated: 2026-11-28
---

## Summary

`docs/MARS.md` is the practitioner guide to Selune's MARS (Machine-Audited Requirement Specification) obligation compiler, showing how human requirements become typed Lean 4 proof obligations, bounded Quint/Veil model checks, non-vacuity witnesses, and audit-gated release checks.

## Key Claims

- **Requirement-to-proof traceability**: MARS compiles `.mars` modules into canonical JSON obligation graphs where every row carries a content-addressed SHA-256 digest and binds directly to source requirement IDs.
- **Three-level assurance separation**: Distinguishes bounded model checking (Quint/Veil), unbounded machine-checked mathematical proofs (Lean 4 kernel with only `propext`, `Classical.choice`, `Quot.sound`), and implementation refinement proofs linking the running program to the model.
- **Non-vacuity controls**: Every stubbed requirement requires a witness proving its antecedents are satisfiable plus drop counterexamples proving each `WHERE` premise is load-bearing.
- **Native MoonBit implementation**: Alongside the Python reference compiler (`mars-next/tools/mars1/mars1.py`), Selune includes a native MoonBit MARS library (`libs/mars`) targeting byte-identical canonical row hashing and release gating.
- **Fail-closed release policy**: Missing elaborators, stale sidecar reviews, or unresolved imported obligations leave requirements `OWED` and block release.

## Key Quotes

- An audited model invariant establishes a property over reachable model states; establishing the same claim for the running program requires a separate refinement row proving the program-to-model relation.

## Connections

- Explains [[MarsObligationCompiler]] and [[ThreeLevelAssurance]] in practice.
- Normatively specified by [[mars-1-0-spec]] and quantitatively evaluated in [[mars-next-summary]].

## Contradictions

- Round-2 Astra audit (Track R2-A, findings M1 through M11) identified gaps between the early native `libs/mars` implementation and the `mars1.py` reference regarding audit-gated proof credit and recursive pinned imports; remediation aligns `libs/mars` byte-for-byte with `mars1.py`.
