# Universal HTML Diagram Rendering Architecture (`libs/silverfire_cat`, `site/`, `site/verify_mbt/`)

## Normative Requirement

All Silverfire and Selûne category-theoretic and algebraic diagrams SHALL render cleanly, legibly, and accessibly in HTML across `1280px`, `768px`, and `375px` viewports in both **Midnight** and **Vellum** themes, with zero external CDN dependencies, zero `innerHTML`, strict CSP (`default-src 'self'`), and automated geometry verification in `./bin/selune verify-site`.

Synthesized from a unanimous 3-seat cross-family engineering review.

## 1. Root Cause Fixed: Eliminate Text-Shrinking `width: 100%` Scaling

Applying `.svg-viewport svg { width: 100%; max-width: 100% }` to wide multi-stage string diagrams (e.g., an 8-stage ECDSA custody SMC at ~2,900 user units) crushes 14px SVG typography down to 5.6px at 1280px and 1.4px at 375px. Simultaneously, `html, body { overflow-x: hidden }` masks layout overflow from verification gates.

**Mandated Architecture — Width-Budgeted 1:1 Semantic Reflow:**
1. **Scale 1:1 invariant:** Every mounted inline SVG uses exact integer coordinates where 1 viewBox unit = 1 CSS pixel (`width` and `height` attributes match `viewBox`; resting `getScreenCTM().a >= 0.999`). Text NEVER shrinks below `12px` effective CSS size (`14px` primary labels, `>= 12px` secondary/badge labels).
2. **Quantized width budgets (`W`):** `libs/silverfire_cat` accepts an integer width budget `W` (`0` = unconstrained full-width standalone export; quantized responsive budgets `1152`, `672`, `280` chosen by `ResizeObserver` on `.svg-viewport`).
3. **Horizontal band wrapping + paired continuation chips:** Wide SMCs pack consecutive topological stages into stacked horizontal bands within budget `W`. Every wire and state rail crossing a band cut emits a paired continuation chip (`wN ▸` / `▸ wN`) carrying wire type, multiplicity (`1`/`≤1`/`≥1`/`ω`), and secret lock glyph, preserving exact tensor boundary and rail ordering across bands.
4. **Vertical orientation below two stages per band:** On narrow viewports (`W <= 420`, e.g. `375px` mobile), wide SMCs automatically switch to top-to-bottom stage flow with state rails rendered as a clean side gutter so every label stays `>= 12px` with zero horizontal overflow.
5. **Compact diagrams:** Commutative squares and assurance walls render at natural 1:1 scale (centred, never upscaled); at narrow budgets, side-by-side panels stack vertically.
6. **Semantic digest invariance:** Layout budget, orientation, instance namespace, and theme NEVER alter the canonical `semantic_digest` (`silverfire.cat.v1`).

## 2. SVG vs. HTML Responsibility Split & Strict CSP

- **Pure-MoonBit SVG (`libs/silverfire_cat`):**
  - Dual render modes:
    - `inline`: semantic `<g>` groups with `data-sf-id`, `data-sf-kind`, `data-sf-in`; classes styled by page `--selune-sys-color-*` tokens scoped to `[data-theme]` (zero embedded `<style>`, zero `style=`, zero `<defs>` collisions via explicit geometric arrowheads or caller-supplied `instance_prefix` rewriting EVERY `id`, `url(#...)`, `href`, `aria-labelledby`, `aria-describedby`). Theme switching flips `data-theme` with zero full re-render.
    - `standalone`: self-contained `.svg` file with literal Midnight/Vellum `<style>` fallbacks for offline viewing and download.
  - Strictly XML-escaped, rejecting or sanitizing XML 1.0 forbidden C0 control characters (`SF-CAT-19`), zero `<script>`, zero `foreignObject`, zero `on*` handlers.
- **Interactive HTML Companion Shell (`site/silverfire-cat/`, `site/ecdsa-lab/`, `site/cardano-lab/`):**
  - Strict `<meta http-equiv="Content-Security-Policy" content="default-src 'self'">`, zero inline `style=`, zero `innerHTML`/`outerHTML`/`insertAdjacentHTML` (`DOMParser` + allowlisted subtree import + `createElement`/`textContent` only).
  - Shared selection state keyed by `data-sf-id`: clicking/hovering SVG nodes/wires OR using the keyboard roving-tabindex reading-order rail highlights the entity and updates the HTML inspector + native MathML equation cards + counterfactual diff bar.
  - Optional full-graph zoom/pan/1:1/Fit modal/toggle available strictly as a secondary enhancement (never as a crutch for shrunk resting text).

## 3. Automated Playwright Visual Quality Gate (`site/verify_mbt/` -> `./bin/selune verify-site`)

Run deterministically at `1280`, `768`, and `375` px across both **Midnight** and **Vellum** themes (`deviceScaleFactor: 1`, reduced motion) on every `.svg-viewport svg`:
- **G1 (Scale & Aspect):** `m = svg.getScreenCTM()`: `m.a >= 0.999`, `|m.a - m.d| < 0.001`, finite positive `viewBox`.
- **G2 (Effective Text Size):** Every visible `<text>` satisfies `computedFontSize * text.getScreenCTM().a >= 12` (primary labels `>= 13`, badges `>= 11`).
- **G3 (No Overflow / No Clipping):** `documentElement.scrollWidth <= innerWidth + 1` (with `overflow-x: hidden` removed on `html, body`!), every `<text>` rect inside SVG viewport bounds and enclosing `data-sf-in` box.
- **G4 (Zero Text Overlap):** Pairwise `getBoundingClientRect()` sweep across visible `<text>` elements in each SVG has zero non-parent overlap (`<= 0.5px` tolerance).
- **G5 (DOM ID & Reference Integrity):** Zero duplicate `id` attributes document-wide; every `url(#x)`, `href="#x"`, `marker-end`, `aria-labelledby`, and `aria-describedby` resolves uniquely inside the owning SVG; `role="img"` + non-empty `<title>`.
- **G6 (Contrast & CSP Hygiene):** Text contrast `>= 4.5:1` in both themes; zero `securitypolicyviolation` events, zero console/page errors, zero external requests, zero `innerHTML` in lab JS, and positive verification on seeded negative-control bad SVGs (shrunk SVG, overlapping labels, duplicate ID, dangling `url(#...)`).
