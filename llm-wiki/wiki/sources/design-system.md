---
title: Selune Design Language v2
type: source
date: 2026-11-28
source_file: design/DESIGN.md
source_url: local
tags: design, tokens, accessibility, wcag, evidence-states
sources: design/DESIGN.md
last_updated: 2026-11-28
---

## Summary

`design/DESIGN.md` specifies Selune Design Language v2 across both the Midnight (dark) and Vellum (light) themes, paired with three-tier W3C DTCG tokens (`ref`, `sys`, `comp`) in `docs/brand/tokens.json` and `docs/brand/tokens.css`. Every interactive and evidence surface adheres to WCAG AA/AAA contrast ratios and maps directly to the 10-state `moonbit-evidence.v1.schema.json` vocabulary.

## Key Claims

- **Verified WCAG contrast (measured)**: All 162/162 foreground-background color pairs across Midnight and Vellum pass WCAG AA/AAA contrast thresholds with 0 failures.
- **Evidence state alignment (measured)**: All 10/10 evidence states in the design token system match the exact state names in `schemas/moonbit-evidence.v1.schema.json`, reinforcing [[NonUpgradableEvidence]] visually.
- **Three-tier token architecture**: Separates raw reference values (`ref`), semantic theme roles (`sys`), and component bindings (`comp`) for consistent documentation, CLI, and web UI rendering.
- **Resting input contrast (measured)**: Search control border contrast reaches 5.98:1 in Midnight and 4.63:1 in Vellum (both above the 3.0:1 non-text WCAG threshold).
- **Accessible docs and showcase**: Verified in headless Chromium by `site/verify_site.py` across 6 doc pages plus `play/index.html` with 0 console errors and 0 horizontal overflow at `1280x800` and `375x812` (measured).

## Key Quotes

- Visual badges mirror the evidence lattice: machine-checked proofs, bounded model checks, tests, and unverified estimates never share interchangeable styling.

## Connections

- Visualizes [[NonUpgradableEvidence]] for [[SelunePlatform]] and [[SeluneCraft]].
- Documents the contrast fix tracked in [[SelfImprovementMemory]] (`wcag-contrast-drift`).

## Contradictions

- Round-1 audit P2-04 caught low dark-theme muted label contrast and drifted status labels in Design v1; Design Language v2 and `docs/brand/tokens.json` resolved all 162 pairs.
