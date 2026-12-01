---
title: Direct Proof-Enabled Kernels and Visual SVG Verification
type: concept
tags: moon-prove, proof-enabled, zero-drift, formal-bridge, svg, visual-audit
sources: docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md; openspec/changes/selune-ecdsa/category-diagrams-spec.md
last_updated: 2026-12-01
---

## Definition

Selune eliminates two recurring verification blind spots by verifying the shipped artifact directly rather than relying solely on separate mirrors or structural assertions:

1. **Direct `proof_enabled = true` kernel subpackages**: Placing verified transition kernels in a dedicated subpackage compiled with `proof_enabled = true` under MoonBit `moon.work` (demonstrated by `libs/cardano_ledger/kernels/` discharging `14/14` `moon prove` contracts directly) removes model-versus-implementation mirror drift completely, because production code imports the exact proved functions (see [[FormalVerificationBridge]] and [[SelfImprovementMemory]] `proof-mirror-implementation-drift`).
2. **Visual 2x Chromium inspection and Classic Algebraist (`tikz-cd` / Mac Lane) SVG standard**: Automated Playwright geometric gates (`site/verify_mbt/` G1 to G6) catch bounding-box clipping and DOM errors, while direct visual inspection of rendered 2x Chromium SVGs catches subtle layout and semantic overlaps (`Delta_c` copy spider overlapping the secret `r` wire, cross-band counterfactual slash crossings, and continuation-chip truncation) that structural geometry tests alone miss. Under the Owner Permanent Design Ruling, every `libs/silverfire_cat` diagram enforces classic algebraist presentation: mathematical serif fonts (`STIX Two Text`/`Cambria Math`/`Latin Modern Math`/Georgia), true Unicode math notation (`𝔽ₚ`, `𝔽ₙ`, `𝔾₁ ⊗ℤ 𝔾₂`, `∘`, `≠`, `≅`, `η`, `Δ`), genuine SVG `↠`/`↪`/`⇒` arrowheads (zero bracketed ASCII tags `[»]`/`[↪]`/`[≅]`), open-canvas algebraic objects on commutative and functor diagrams (no heavy dark-blue UI boxes), crisp Frobenius/comonoid spider dots strictly on the public wire they copy, and a standalone 2x Retina PNG download gallery (`site/silverfire-cat/gallery.html`; see [[SelfImprovementMemory]] `svg-geometry-misses-visual-overlap`).

## Related Pages

- Implementing subsystems: [[FormalVerificationBridge]], [[CardanoConwayLedger]], [[SilverfireCrypto]], [[SeluneWarden]].
- Assurance foundations: [[ThreeLevelAssurance]], [[NonUpgradableEvidence]].
