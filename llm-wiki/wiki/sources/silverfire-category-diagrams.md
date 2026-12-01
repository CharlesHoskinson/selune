---
title: Silverfire Category Theory and Universal 1:1 HTML Diagram Spec
type: source
date: 2026-11-30
source_file: openspec/changes/selune-ecdsa/category-diagrams-spec.md
source_url: local
tags: silverfire, category-theory, diagrams, svg, html, verification
sources: openspec/changes/selune-ecdsa/category-diagrams-spec.md; openspec/changes/selune-ecdsa/html-diagram-rendering-spec.md
last_updated: 2026-12-01
---

## Summary

`openspec/changes/selune-ecdsa/category-diagrams-spec.md` specifies `libs/silverfire_cat/`, Selune's pure-MoonBit category-theoretic modeling, validation, deterministic integer-coordinate SVG generation, and accessible 1:1 interactive HTML rendering engine deployed at `site/silverfire-cat/` (paired with the standalone 2x Retina PNG download gallery `site/silverfire-cat/gallery.html`).

## Key Claims

- **Substructural monoidal and effect discipline (specified / tested)**: Enforces wire multiplicities (`One`, `AtMostOne`, `AtLeastOne`, `Many`), effect tiers (`Pure`, `Causal`, `Effectful(state_rails)`), guarded `Feedback`, restricted `Dagger`, and segregated `CounterfactualOverlay` structures outside the accepted semantic digest.
- **Honest algebraic boundaries (specified / tested)**: Separates `Commutes`, `NonCommutingWitness` (such as the forgetful Set-map crossing `F_79 -> F_67`), and monotone assurance functors enforcing `NonUpgradableBoundary` (ECDSA assumptions `A1` to `A5`) algebraically.
- **Canonical IR and Classic Algebraist (`tikz-cd` / Mac Lane) rendering standard (decided / measured)**: `silverfire.cat.v1` JSON serialization is permutation-invariant, float-free, and bit-identical across `native`, `wasm`, `wasm-gc`, and `js`. Under the Owner Permanent Design Ruling, every emitted diagram enforces mathematical serif typography (`STIX Two Text`/`Cambria Math`/`Latin Modern Math`/Georgia), true Unicode math notation (`𝔽ₚ`, `𝔽ₙ`, `𝔾₁ ⊗ℤ 𝔾₂`, `∘`, `≠`, `≅`, `η`, `Δ`), genuine SVG `↠`/`↪`/`⇒` arrowheads (zero bracketed ASCII tags `[»]`/`[↪]`/`[≅]`), open-canvas algebraic objects on commutative and functor diagrams (no heavy dark-blue UI boxes around algebraic objects), crisp Frobenius/comonoid spider dots strictly on the public wire they copy, standalone 2x Retina PNG download gallery (`site/silverfire-cat/gallery.html`), and WAI-ARIA 1.2 HTML composite controls with zero `innerHTML`.
- **Visual geometry gate, 2x Chromium inspection, and bounded audit (measured)**: Verified via `site/verify_mbt/` G1 to G6 Playwright SVG visual geometry checks, direct 2x Chromium visual SVG inspection, and `bounded-audit` episode `sf-cat-audit-01`.

## Key Quotes

- Canonical JSON bytes (`silverfire.cat.v1`) preserve boundary and state-rail ordering, contain zero floats and zero geometry in the semantic digest, and are bit-identical across all four targets.

## Connections

- Feeds [[SilverfireCrypto]], [[CardanoConwayLedger]], [[NonUpgradableEvidence]], and [[halmos-skill]].
- Grounded by [[BoundedAuditAndHalmosCraft]] (`sf-cat-audit-01`) and [[WorkstreamStatus]].

## Contradictions

- None recorded; explicitly states that `silverfire.cat.v1` provides permutation-invariant canonical serialization rather than normal form up to arbitrary SMC isomorphism.
