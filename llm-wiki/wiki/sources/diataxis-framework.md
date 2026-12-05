---
title: Official Diataxis Documentation Corpus and Editorial Rubric
type: source
date: 2026-12-02
source_file: docs/diataxis-framework/DIATAXIS-RUBRIC.md
source_url: local
tags: diataxis, documentation, rubric, silverfire, devex, governance
sources: docs/diataxis-framework/DIATAXIS-RUBRIC.md; docs/diataxis-framework/README.md; docs/diataxis-framework/sources/MANIFEST.sha256
last_updated: 2026-12-02
---

## Summary

`docs/diataxis-framework/` stores a complete archival mirror of the official English Diataxis technical documentation framework (`18/18` official pages under `docs/diataxis-framework/sources/`, `18,086` words, `1,916` lines, pinned by `docs/diataxis-framework/sources/MANIFEST.sha256`, measured) together with `docs/diataxis-framework/DIATAXIS-RUBRIC.md`, an operational editorial checklist and page-audit rubric for authoring and auditing the Silverfire Developer Manual and **Selûne v0.3.1 ("Silverfire Crucible")** documentation.

## Key Claims

- **Complete pinned English corpus (measured)**: All `18/18` official English documentation pages (`index`, `start-here`, `application`, `tutorials`, `how-to-guides`, `reference`, `explanation`, `compass`, `how-to-use-diataxis`, `theory`, `foundations`, `map`, `quality`, `tutorials-how-to`, `reference-explanation`, `colophon`, `translation`, `news`) are mirrored under CC BY-SA 4.0 and verified by `docs/diataxis-framework/sources/MANIFEST.sha256` (`18,086` words via `wc -w`, measured).
- **Four-quadrant compass and anti-collapse rules (specified)**: `DIATAXIS-RUBRIC.md` operationalizes the two-axis Diataxis compass (`action`/`cognition` versus `acquisition`/`application`) into strict separation rules across tutorials (learning-oriented), how-to guides (goal-oriented), reference (information-oriented), and explanation (understanding-oriented), blocking quadrant collapse.
- **Functional versus deep quality gates (specified)**: Distinguishes objective, independent functional quality (accuracy, completeness, consistency, precision, usefulness) from subjective deep quality (flow, coherence, rhythm, anticipation of user need) and mandates incremental inside-out authoring rather than empty quadrant skeletons.
- **Indexed across knowledge layers (verified)**: All 18 source pages, `README.md`, `DIATAXIS-RUBRIC.md`, and `MANIFEST.sha256` are indexed in `graphify-out/GRAPH_REPORT.md` (community `Diataxis Documentation Framework`) and linked in `docs/architecture/selune-ontology.json` (`v7`, `kg:diataxis-corpus` and `doc:diataxis-rubric`, verified).

## Key Quotes

- Local archival mirror of the complete official English documentation of the Diataxis technical documentation framework, together with an actionable editorial rubric (`DIATAXIS-RUBRIC.md`) for authoring and auditing the Silverfire Developer Manual.

## Connections

- Indexed alongside `docs/architecture/selune-ontology.json` in [[selune-v031-ontology]] and tracked in [[WorkstreamStatus]], [[overview]], and [[devex-onboarding]].
- Complements [[SkillsAndAuditGovernance]] and [[WikiLlmBestPractices]] for technical documentation quality.

## Contradictions

- None recorded; upstream CC BY-SA 4.0 license and Daniele Procida attribution are preserved verbatim in `docs/diataxis-framework/README.md`.
