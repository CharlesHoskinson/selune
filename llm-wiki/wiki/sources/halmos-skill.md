---
title: Halmos Mathematical Exposition and Twin-Agent Review Skill
type: source
date: 2026-12-01
source_file: skills/halmos/SKILL.md
source_url: local
tags: halmos, skills, prose, twin-agent, humanizer, linter, category-theory
sources: skills/halmos/SKILL.md; skills/humanizer/SKILL.md
last_updated: 2026-12-01
---

## Summary

`skills/halmos/SKILL.md` defines Selune's reusable mathematical prose and diagram-narration skill grounded in Paul R. Halmos's craft, combining a 51,640-word verified corpus (`skills/halmos/corpus/`), a pure-MoonBit deterministic linter (`skills/halmos/lint_mbt/`), a mandatory fresh-context Twin-Agent workflow (`halmos-drafter` + `halmos-editor`) capped at 2 cycles, a 15-point Red-Pencil Rubric, and a companion zero-Python `skills/humanizer/` final pass.

## Key Claims

- **Verified primary corpus (measured)**: `skills/halmos/corpus/` holds 51,640 words across primary Halmos essays and book prefaces pinned by `MANIFEST.sha256`.
- **Mandatory Twin-Agent separation (specified)**: Separates `halmos-drafter` (6-Beat Halmos Spiral, minimal notation, concrete examples and non-examples, `claims.tsv` accuracy ledger) from an independent `halmos-editor` (15-point Red-Pencil Rubric, 7 binary hard-fails, surgical redlines, hard stop at `<= 2` cycles) to eliminate single-pass self-confirmation bias.
- **Zero-Python deterministic linting (measured)**: Inside MoonBit repositories, mechanical checks run via pure-MoonBit `skills/halmos/lint_mbt/` alongside the zero-Python `skills/humanizer/` prose de-slop skill.
- **Diagram Rule Zero (specified)**: Every category-theory diagram or ledger card must read coherently with the picture covered up, walk the exact `reading_order_outline`, match visible tokens verbatim, and state explicitly what the diagram does not prove.

## Key Quotes

- Good mathematical writing communicates one exact idea to one real reader; its tone stays calm and direct, and its mathematical content never bends for charm.

## Connections

- Primary source for [[SkillsAndAuditGovernance]], [[BoundedAuditAndHalmosCraft]], and [[SelfImprovementMemory]] (`single-pass-prose-confirmation-bias`).
- Guides diagram narration for [[silverfire-category-diagrams]] and [[CardanoConwayLedger]].

## Contradictions

- None recorded; explicitly forbids Halmos caricature (persona meta-references, archaic connectives, or non-proof tombstones).
