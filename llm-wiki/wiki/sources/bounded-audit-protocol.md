---
title: Bounded Risk-Tiered Audit Termination Protocol
type: source
date: 2026-11-30
source_file: docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md
source_url: local
tags: audit, governance, bounded-audit, lyapunov, moon-prove, arbitration
sources: docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md; libs/policy/audit_termination.mbt; docs/audit-governance/ONTOLOGY.md
last_updated: 2026-11-30
---

## Summary

`docs/audit-governance/BOUNDED-AUDIT-PROTOCOL.md` specifies Selune's finite-termination, risk-tiered (`T0` to `T3`) multi-model audit and blinded external arbitration protocol, enforced in pure MoonBit by `libs/policy/audit_termination.mbt` and backed by a 9-paper `graphify` knowledge graph and `docs/audit-governance/audit-ontology.json`.

## Key Claims

- **Mechanical risk tiering and hard round caps (specified / proved)**: Maps diffs to `T0` (cap 1), `T1` (cap 2), `T2` (cap 3), and `T3` (cap 3, Sol dissent 4) with monotonic tier escalation, 3-class Round 2+ admissibility, Root Replication Invariance, and zero prose Round `X+1`.
- **Dual-prelude Lyapunov proofs (proved)**: `libs/policy/proofs/audit_termination_proofs.mbt` discharges 14/14 dual-prelude `moon prove` Lyapunov termination and safety invariants over `libs/policy/audit_termination.mbt`.
- **Disjoint family arbitration and hard blocks (specified)**: Live multi-model smoke checks enforce strictly disjoint author, auditor, and blinded one-shot external arbiter families while preserving non-waivable deterministic hard blocks (`HardBlockEscalate`).
- **Research corpus and ontology (measured)**: Grounded in `docs/audit-governance/papers/` (9 curated papers), `docs/audit-governance/graphify-out/`, and `docs/audit-governance/audit-ontology.json`.

## Key Quotes

- Iterative code and specification audits without a formal termination protocol fail through unbounded oscillation, scope creep, and late stylistic nitpicking.

## Connections

- Primary source for [[SkillsAndAuditGovernance]], [[BoundedAuditAndHalmosCraft]], and [[WorkstreamStatus]].
- Governs audit episodes such as `sf-cat-audit-01` in [[silverfire-category-diagrams]] and pairs with [[halmos-skill]].

## Contradictions

- None recorded; explicit cross-seat design dissents (such as T3 cap 3 vs 4) are preserved transparently as opening policy knobs.
