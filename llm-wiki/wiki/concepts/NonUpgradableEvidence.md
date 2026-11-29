---
title: Non-Upgradable Evidence
type: concept
tags: evidence, provenance, verification, honesty, schemas
sources: CONTRACTS.md; design/DESIGN.md; mars-next/spec/MARS-1.0-SPEC.md
last_updated: 2026-11-28
---

## Definition

Non-Upgradable Evidence is Selune's rule that verification outcomes, benchmark metrics, and review states occupy a strict lattice of distinct states and may never be silently promoted to a stronger claim. A cache hit cannot mint a whole-program pass, a prose note cannot establish a Lean theorem, a bounded model check cannot claim unbounded coverage, and a modeled benchmark cost cannot be reported as measured production telemetry.

## Enforcement Across Layers

- **Schema and CLI receipts (`CONTRACTS.md`)**: `schemas/moonbit-evidence.v1.schema.json` defines 10 explicit evidence states. Receipts bind `tree`, `method`, `specification`, `toolchain`, and `closure`; skipped commands and tool failures are recorded explicitly rather than collapsed into `PASS` (P0-04, P0-15).
- **MARS compiler (`mars-next/spec/MARS-1.0-SPEC.md`)**: Prose `note` fields carrying words like "proves" or "closed" are diagnosed and never add proof credit. Trusted SMT calls cannot emit `replayed` labels, and bounded model checkers must record explicit finite bounds.
- **Visual design system (`design/DESIGN.md`)**: All 10/10 evidence states in `docs/brand/tokens.json` map 1:1 to the JSON schema with distinct WCAG-verified badges so readers immediately distinguish kernel proofs, bounded checks, tests, and estimates.
- **Benchmark and wiki discipline**: Every numerical figure in `llm-wiki/` and reports carries its provenance label (`measured`, `modeled`, `estimated`, `projected`, or `upper bound`), directly countering [[SelfImprovementMemory]] `stale-metric-drift`.

## Related Pages

- Primary sources: [[contracts]], [[design-system]], [[mars-1-0-spec]].
- Related concepts: [[ThreeLevelAssurance]], [[ContentAddressedIdentity]], [[CompiledWikiVsRag]].
- Enforced by: [[MarsObligationCompiler]], [[SpeculativeCommitQueue]], [[LedgerFlow]].
