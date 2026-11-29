# Selûne Design System, Artwork & Architecture Diagrams

This directory is the canonical home for **Selûne**'s visual identity, design tokens, generated brand and architecture artwork, and code-verified ASCII dependency & infrastructure diagrams.

<p align="center">
  <img src="art/selune/01-selune-hero-emblem.png" alt="Selûne — The Astrolabe of Seven Stars, Two Silver Eyes, and Tears of Selûne" width="900">
</p>

## Contents

| Artifact | Purpose |
|---|---|
| [`DESIGN.md`](DESIGN.md) | **Selûne Design Language v2** — Stitch YAML frontmatter + 8 canonical Impeccable sections + Google Material Design 3 three-tier (`ref → sys → comp`) token architecture + Forgotten Realms Selûne cosmology (mirrored at repository root for Stitch/Impeccable tools). |
| [`DESIGN-LANGUAGE-GUIDE.md`](DESIGN-LANGUAGE-GUIDE.md) | Implementation guide and copy-paste `16×16` `1.5px`-stroke drawn lunar-phase SVG icon library. |
| [`tokens.json`](tokens.json) | W3C Design Tokens covering **Astral Midnight** (dark) and **Celestial Vellum** (white-marble light) — **162/162 color pairs verified WCAG AA/AAA**, M3 5-step tonal surface containers, shape/elevation/spring-motion tokens, 6 lunar cell phases, and all 10 `schemas/moonbit-evidence.v1.schema.json` states. |
| [`tokens.css`](tokens.css) | Drop-in CSS custom properties (`:root` / `[data-theme="vellum"]`), browser-surface theming (`::selection`, `:focus-visible`, custom scrollbars, `tabular-nums`), and `@media (prefers-reduced-motion: reduce)`. |
| [`ARCHITECTURE-INFRASTRUCTURE.md`](ARCHITECTURE-INFRASTRUCTURE.md) | Code-verified **ASCII Module & Bridge Dependency DAG** (all 21 MoonBit modules incl. `libs/mars`, bridges, `llm-wiki/` + SIM fail-open overlay, `mars-site/`, `games/selunecraft/`, plugins, and `beta-app/ledgerflow`) and **5-Plane Trust-Boundary Infrastructure Blueprint**. |

## Selûne Brand & Architecture Plates (`art/selune/`)

| Plate | Preview | Description |
|---|---|---|
| **Hero Emblem** | [`01-selune-hero-emblem.png`](art/selune/01-selune-hero-emblem.png) | The Astrolabe of Seven Stars cradling MoonBit's crescent, Two Silver Eyes (Compiler Oracle + Proof Oracle), and faceted Tears of Selûne crystal shards in circular ward rings. |
| **Constellation Architecture** | [`02-selune-constellation-architecture.png`](art/selune/02-selune-constellation-architecture.png) | Seven core Selûne subsystems orbiting MoonBit 1.0 RC1 + Git Hub (solid Trusted Commit Core) vs dotted-amethyst optional overlays and Gates of the Moon stateless MCP/CLI gateway. |
| **Worktree Cells & Lunar GC** | [`03-selune-lunar-cell-lifecycle.png`](art/selune/03-selune-lunar-cell-lifecycle.png) | Tears of Selûne isolated `bwrap` + private object-store cells, Shar's Umbra push veto, The Silver Path (`git merge-tree --write-tree` + CAS `update-ref`), and 6-phase lunar single-collector GC. |
| **Design System Specimen** | [`04-selune-design-system-sheet.png`](art/selune/04-selune-design-system-sheet.png) | Dual-theme specimen sheet contrasting Astral Midnight (dark) and Celestial Vellum (light), color tokens, typography, lunar glyphs, connector grammar, and evidence badges. |
| **SelûneCraft Title Logo** | [`05-selunecraft-logo.png`](art/selune/05-selunecraft-logo.png) | Landscape `1536×1024` voxel Moonstone Shrine title plate (`"SELÛNECRAFT"`) with crescent and seven stars, featured in the SelûneCraft HTML Website & Launcher (`../games/selunecraft/index.html`). |
| **SelûneCraft Emblem Icon** | [`06-selunecraft-icon.png`](art/selune/06-selunecraft-icon.png) | Square `1254×1254` text-free cracked moonstone crystal cube & seven-star crescent emblem used as the SelûneCraft favicon and navbar badge. |

## Related Interactive Surfaces & Knowledge Layer

- **Interactive MARS 1.0 3D Orrery (`mars-site/`)**: [`mars-site/index.html`](../mars-site/index.html) — Three.js **Celestial Proof Orrery** built on Selûne Design Language v2 tokens (`tokens.css`, Astral Midnight & Celestial Vellum) visualizing MARS 1.0 obligation graphs, Quint/Veil/Lean assurance tiers, and SHA-256 staleness detection offline.
- **Compiled Knowledge Base & SIM (`llm-wiki/`)**: [`llm-wiki/wiki/index.md`](../llm-wiki/wiki/index.md), [`llm-wiki/SIM.md`](../llm-wiki/SIM.md), and [`docs/WIKI-LLM-WORKFLOW.md`](../docs/WIKI-LLM-WORKFLOW.md) — optional, fail-open Karpathy-style compiled wiki and Self-Improvement Memory (`wcag-contrast-drift`, `stale-metric-drift`, `moon-mod-manifest-syntax`, `veil-mc-state-explosion`), exposed read-only via `libs/knowledge/wiki.mbt`, `./bin/selune wiki`, and MCP `agentic_wiki_*`.
- **SelûneCraft Launcher (`games/selunecraft/`)**: [`games/selunecraft/index.html`](../games/selunecraft/index.html) and [`games/selunecraft/play.sh`](../games/selunecraft/play.sh) — zero-install HTML Website & Launcher wrapping the pure MoonBit 1.0 RC1 Wasm-GC / WebGL2 voxel showcase.

## Five-Pillar Technical Convergence Plates (`art/five-pillars/`)

Visualizing the intersection of **Unison × Quint × Lean × TypeScript Effect × MoonBit**:

- [`01-five-pillars-intersection.png`](art/five-pillars/01-five-pillars-intersection.png) — Five-Pillar Architectural Convergence
- [`02-change-lifecycle-architecture.png`](art/five-pillars/02-change-lifecycle-architecture.png) — End-to-End Change Lifecycle
- [`03-assurance-and-identity-prism.png`](art/five-pillars/03-assurance-and-identity-prism.png) — Assurance & Content-Addressed Identity Prism
- [`04-trust-boundary-matrix.png`](art/five-pillars/04-trust-boundary-matrix.png) — Trust Boundary Matrix (Solid Core vs Dotted Overlays)

All reproducible GPT-6.2-Sol image generation prompts are stored alongside their plates in [`art/selune/_prompts/`](art/selune/_prompts/) and [`art/five-pillars/_prompts/`](art/five-pillars/_prompts/).
