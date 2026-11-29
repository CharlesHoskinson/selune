---
title: MARS 1.0 Normative Language Specification
type: source
date: 2026-11-28
source_file: mars-next/spec/MARS-1.0-SPEC.md
source_url: local
tags: mars, specification, lean4, non-vacuity, trust-model
sources: mars-next/spec/MARS-1.0-SPEC.md
last_updated: 2026-11-28
---

## Summary

`mars-next/spec/MARS-1.0-SPEC.md` is the normative language specification for MARS 1.0 (`mars 1.0`). It defines strict UTF-8 lexing, SHA-256 pinned imports, typed subject binding, six formal verb contracts (`PROVE`/`ACCEPT`, `REFUSE`, `REFUSE ONLY`, `REFUTE`, `CERTIFY`, `DEFINE`), mandatory non-vacuity controls, and explicit trust catalogs.

## Key Claims

- **Content-addressed module identity**: Every `import` pins a 64-hex raw SHA-256 digest verified before resolution; each graph row carries the SHA-256 of canonical UTF-8 JSON (`kind`, `id`, `title`, `fields`, `the_form`), invalidating stale reviews whenever any dependency changes.
- **Typed subject composition**: Requirements introduce `subject` and `FOR` binders (`ALL`, `SOME ... INEFFECTIVE/EFFECTIVE/EXPLICIT`, `EVENTUALLY`, `FREQUENTLY`), resolve `GIVEN` premises and `USES` rows with explicit `rebinds`, and reject cycles or hidden existential substitutions.
- **Non-vacuity controls**: Every stubbed proposition requires a separate satisfiability `witness`, per-premise `drop` counterexamples for each `WHERE` guard, and closed-proposition checks (unless an explicit `trivial "reason"` exception is recorded).
- **Source fidelity and DrWatt interop**: Supports Markdown ID selectors (`R-001..R-003`, brace patterns) and DrWatt `sha256-ears-utf8-v1` statement digests; notes cannot contribute proof credit or coverage.
- **Explicit trust boundaries**: Trust catalogs distinguish `smt ... trusted`, `smt ... replayed`, `model-checker ... bounded`, `compiler native_decide`, and per-declaration exceptions; restrictions compose by intersection.

## Key Quotes

- A checker that lacks a required elaborator, artifact, or audit result must leave the affected obligation outstanding.
- A successful kernel proof of an implication alone does not show that its antecedents can hold.

## Connections

- Normative standard for [[MarsObligationCompiler]], [[ThreeLevelAssurance]], and [[NonUpgradableEvidence]].
- Summarized operationally in [[mars-guide]] and benchmarked in [[mars-next-summary]].

## Contradictions

- None; companion normative specs (`GRAMMAR.ebnf`, `QUINT-VEIL-LEAN-BINDING.md`, `MARS-TRUST-MODEL.md`, `DRWATT-OPENSPEC-INTEROP.md`) extend this document without conflicting.
