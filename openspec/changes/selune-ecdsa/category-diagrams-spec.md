# Silverfire Category Theory & Algebraic Visualization Specification (`libs/silverfire_cat`)

## Purpose

Defines the general-purpose category-theoretic modeling, validation, layout, and accessible HTML/SVG visualization specification for **Silverfire** (Selûne's cryptographic building library) and protocol/ledger models built on Selûne.

Synthesized from two independent blinded mathematical & architecture reviews covering symmetric monoidal categories, Freyd/premonoidal effect disciplines, multi-arrows for bilinear cryptography, 2-cells and non-commuting witnesses, monotone assurance functors, deterministic cross-target SVG generation, and WAI-ARIA 1.2 interactive HTML rendering.

## 1. Categorical Core (`libs/silverfire_cat`, `hoskinson/silverfire_cat@0.3.0`)

### 1.1 Separation of Mathematical Axes
Every modeled diagram strictly separates orthogonal categorical properties rather than conflating them:
1. **Category Doctrine (`Doctrine`):** Per-category flags declaring `symmetric`, `values_cartesian`, `effects`, `feedback`, `dagger`, `concrete`, base ring/field parameter (e.g. `Mod_R`, `Vect_k`), and admitted limits/properties. Categories are genuine mathematical categories: `Set`, `Grp`, `Ab`, `Ring`, `Field(p)`, `Mod(R)`, `Vect(k)`, `Rel`, `StateTransition(semantics)`, `DiscreteIndex`, and `Custom(doctrine)`. Elliptic curves are objects in `Ab`; pairings are 2-ary multi-arrows `(G_1, G_2) -> G_T` (or `G_1 ⊗_Z G_2 -> G_T` in `Ab`/`Mod_R`), never unary group homomorphisms out of `G_1 × G_2`.
2. **Object Multiplicity vs. Visibility:**
   - Multiplicity: `One` (linear, exact 1 use), `AtMostOne` (affine, `<= 1`), `AtLeastOne` (relevant, `>= 1`), `Many` (copyable + discardable comonoid `(Δ, !)`).
   - Visibility: `Secret` vs. `Public` (independent of multiplicity — e.g. a long-lived secret key is reusable & secret; an ephemeral nonce `k` is one-use & secret; a signature `(r, s)` is public and marks an explicit declassification boundary when produced from secret inputs).
3. **Generator / Box Classes (Freyd / Markov Discipline):**
   - `Pure`: deterministic & total — slides through both `Copy (Δ)` and `Discard (!)`.
   - `Causal`: total & randomized (Markov category: nonce sampling, Fiat-Shamir / interactive challenges) — slides through `Discard (!)` only (`Δ ∘ sample ≠ (sample ⊗ sample) ∘ Δ`).
   - `Effectful(state_rails)`: slides through neither. Each effect alias (e.g., nonce reservation store, append-only custody journal, authenticated key store, ledger UTxO/cert/gov state) threads an explicit ordered linear **state rail** recorded inside the semantic digest. Two boxes interchange if and only if they share no state rail.
4. **No Generic Frobenius `Merge` / `Unit`:** Avoids collapsing Cartesian categories via wire-bending cups/caps. Group addition is an ordinary generator; branch joins use explicit per-case validated diagrams.
5. **Guarded Feedback & Doctrine-Scoped Dagger:**
   - Iterative retries and stateful transition chains use guarded `Feedback(guard, init_state)` forbidden on `One` (one-use) wires (unless explicitly re-indexed per retry/epoch).
   - `Dagger` (`f†`) is admitted ONLY when `doctrine.has_dagger == true`, and NEVER on `Effectful` boxes or `One` wires.

### 1.2 Commutative Diagrams, Three-State 2-Cells & Non-Commuting Witnesses
- Every diagram panel declares a single category (`CategoryKind`) displayed as a text chip. Forgetful crossings write `U(F_p)` explicitly in `Set`; no raw `SetMap` connects ring/field objects inside a `Ring` or `Field` panel.
- A `Homomorphism` arrow between `Field(p)` and `Field(n)` where `p != n` is rejected statically (`CharacteristicMismatch`).
- Every 2-cell (`Cell2`) between parallel composable paths carries one of **three** explicit states:
  1. `Commutes` (evidenced `=` with status badge & theorem/receipt link),
  2. `NonCommuting(witness)` (accepted mathematical proof `≠` with concrete counterexample witness — e.g., `(78, 1)` on `E(F_79)` showing `78 + 1 ≡ 0 (mod 79)` while `11 + 1 = 12 (mod 67)` — drawn in Amethyst tertiary, NEVER error Rose!),
  3. `Unknown` (`?` — absence of a `PathEq` never reads as "commutes").
- **Consistency check:** The validator rejects any diagram where an accepted `PathEq` identifies the two sides of a `NonCommutingWitness` (`ContradictoryWitness`).

### 1.3 Monotone Assurance Functors & Counterfactual Overlays
- Assurance claims form a dependency graph mapped into a total status poset (including `Unsupported` as an explicit object, with `passed` and `proved` incomparable).
- Functor validation enforces status monotonicity `σ(conclusion) <= meet(σ(premises))`, making `NonUpgradableBoundary` (such as ECDSA assumptions `A1`–`A5`) an algebraic consequence rather than a decorative label.
- Rejected edits (`IllegalCopy`, `IllegalDiscard`, `ErasedTag`, `UnlicensedCycle`, `BrokenCommutativity`, `CrossedBoundary`) live in segregated `CounterfactualOverlay` structures outside the accepted semantic digest and can never be cited as evidence.

### 1.4 Cross-Target Canonical IR (`silverfire.cat.v1`) & Pure-MoonBit SVG
- Canonical JSON bytes (`silverfire.cat.v1`) are invariant under node/wire-table permutation, preserve boundary and state-rail ordering, contain zero floats and zero geometry in the semantic digest, and are bit-identical across `native`, `wasm`, `wasm-gc`, and `js`. (Honest claim: permutation-invariant canonical serialization, not canonical normal form up to alpha-renaming or SMC isomorphism.)
- Pure-MoonBit SVG generation uses **exact integer coordinates** (avoiding JS vs. native/Wasm float formatting divergence), XML-escapes all labels, namespaces every element `id` per figure (preventing marker/`<title>`/`<desc>` collisions when multiple diagrams appear on one HTML page), and embeds a `<style>` block with literal Midnight/Vellum fallbacks so standalone `.svg` exports render cleanly outside a browser.

## 2. Visual Notation & Design Language v2 Tokens

| Role | Token | Midnight | Vellum |
| --- | --- | --- | --- |
| Proved equality / verified path | `--selune-sys-color-primary` | `#38E8C6` | `#08665E` |
| Passing control / keyboard focus | `--selune-sys-color-secondary` | `#38BDF8` | `#035E91` |
| Evidenced `≠` / model / evidence ref | `--selune-sys-color-tertiary` | `#B79CFF` | `#6324C9` |
| Assumption scope / `unsupported` | `--selune-sys-color-warning` | `#FBBF24` | `#8A3B0B` |
| Rejected counterfactual / failed control | `--selune-sys-color-error` | `#FF758F` | `#AD1237` |

- **Wire weights & glyphs:** `One` (linear) `2.5px` + `1` badge; `AtMostOne` (affine) `1.75px` + `≤1`; `Many` (Cartesian) `1.25px` + `ω`; `AtLeastOne` `1.75px` + `≥1`; lock glyph on `Secret` ports; explicit declassification tag on `Secret -> Public` outputs; ordered **state rails** along the bottom lane of effectful SMC figures.
- **Four distinct frame borders:** Functor box (double border + boundary beads), Substitution group (hairline), Assumption region (hatched + text label), Counterfactual overlay (dashed error stroke + explicit status badge).
- **WAI-ARIA 1.2 Interactive HTML:** `role="img"` on SVG with namespaced `aria-labelledby`/`aria-describedby`; parallel HTML composite control layer (roving tabindex + arrow keys) built strictly via `createElementNS`/`textContent` (zero `innerHTML`, CSP `default-src 'self'`, zero external CDN requests); reading-order outline generated straight from the IR; polite throttled live-region announcements; `prefers-reduced-motion` instant transitions; responsive `1280 / 768 / 375` layout with zero overflow and >= 4.5:1 text contrast.

## 3. Initial Four-Domain Cryptographic & Protocol Atlas

1. **Silverfire ECDSA (`secp256k1` + `P-256`):** 8-stage custody signing SMC (lifted via `protocol_vocab` bridge + illegal-$\Delta$ & curve-erasure counterfactuals); Projective RCB refinement square + non-homomorphic $\mathbb{F}_p \to \mathbb{F}_n$ Set-map witness; L1 Verification square + L2 $C_2$-quotient & `StrictLowS` section; 5-lane assurance functor with `A1`–`A5` boundary.
2. **Schnorr / $\Sigma$-Protocol + Fiat-Shamir:** Linear witness/nonce SMC (counterfactual illegal nonce copy $\Delta_r$ extracting $x = (z_1-z_2)/(c_1-c_2)$) + Special Soundness Forking Pullback square.
3. **BLS Bilinear Pairing Signatures:** 2-ary multi-arrow bilinear verification commuting square ($e(\sigma, g_2) = e(H(m), \mathrm{pk})$) + Proof-of-Possession rogue-key naturality.
4. **Cardano Conway Ledger STS:** Pre-`CERTS` `UTXOW` vs. `CERTS -> GOV` monoidal pipeline (with `Phase2Invalid` collateral-only counterfactual) + CIP-1694 `RATIFY -> ENACT` lineage-pruning & obligation-conservation functor.
