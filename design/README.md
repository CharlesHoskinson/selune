# Selûne design system, artwork and architecture diagrams

This directory is the canonical location of Selûne's visual identity, design tokens, generated brand and architecture artwork, and code-verified ASCII dependency and infrastructure diagrams.

<p align="center">
  <img src="art/selune/01-selune-hero-emblem.png" alt="Selûne emblem: the Astrolabe of Seven Stars, Two Silver Eyes, and Tears of Selûne" width="900">
</p>

## Contents

| Artifact | Purpose |
|---|---|
| [`DESIGN.md`](DESIGN.md) | Selûne Design Language v2: Stitch YAML frontmatter, 8 Impeccable sections, the Material Design 3 three-tier token architecture (`ref → sys → comp`) and the Forgotten Realms Selûne cosmology. A mirror at the repository root serves the Stitch and Impeccable tools. |
| [`DESIGN-LANGUAGE-GUIDE.md`](DESIGN-LANGUAGE-GUIDE.md) | Implementation guide and copy-paste `16×16` `1.5px`-stroke drawn lunar-phase SVG icon library. |
| [`tokens.json`](tokens.json) | W3C Design Tokens for Astral Midnight (dark) and Celestial Vellum (white-marble light), with 162/162 color pairs checked against WCAG AA/AAA. Also M3 5-step tonal surface containers, shape/elevation/spring-motion tokens, 6 lunar cell phases, and all 10 `schemas/moonbit-evidence.v1.schema.json` states. |
| [`tokens.css`](tokens.css) | Drop-in CSS custom properties (`:root` / `[data-theme="vellum"]`), browser-surface theming (`::selection`, `:focus-visible`, custom scrollbars, `tabular-nums`), and `@media (prefers-reduced-motion: reduce)`. |
| [`ARCHITECTURE-INFRASTRUCTURE.md`](ARCHITECTURE-INFRASTRUCTURE.md) | Code-checked ASCII module and dependency DAG at commit `28fdeb4c` (`52` `libs/` dirs: `51` MoonBit `moon.mod` modules plus native `libs/crypto_jasmin`; `84` tracked `moon.mod` modules repo-wide, covering `mars1 1.1.0`, `libs/coordinator`, `libs/warden`, `libs/ramdisk`, `libs/dbos`, `libs/jenevelle`, `libs/crypto_*`, `libs/silverfire_*`, `libs/cardano_*`, `libs/formal_bridge`, `skills/bootstrap`, fail-open `llm-wiki/` + `graphify-out/` overlays, `mars-site/`, `games/selunecraft/`, plugins, and `beta-app/ledgerflow`) and the 5-plane trust-boundary infrastructure blueprint. |

## Selûne brand and architecture plates (`art/selune/`)

| Plate | Preview | Description |
|---|---|---|
| **Hero Emblem** | [`01-selune-hero-emblem.png`](art/selune/01-selune-hero-emblem.png) | The Astrolabe of Seven Stars cradling MoonBit's crescent, Two Silver Eyes (Compiler Oracle + Proof Oracle), and faceted Tears of Selûne crystal shards in circular ward rings. |
| **Constellation Architecture** | [`02-selune-constellation-architecture.png`](art/selune/02-selune-constellation-architecture.png) | Seven core Selûne subsystems orbiting MoonBit 1.0 RC3 + Git Hub (solid Trusted Commit Core) vs dotted-amethyst optional overlays and Gates of the Moon stateless MCP/CLI gateway. |
| **Worktree Cells & Lunar GC** | [`03-selune-lunar-cell-lifecycle.png`](art/selune/03-selune-lunar-cell-lifecycle.png) | Tears of Selûne isolated `bwrap` + private object-store cells, Shar's Umbra push veto, The Silver Path (`git merge-tree --write-tree` + CAS `update-ref`), and 6-phase lunar single-collector GC. |
| **Design System Specimen** | [`04-selune-design-system-sheet.png`](art/selune/04-selune-design-system-sheet.png) | Dual-theme specimen sheet contrasting Astral Midnight (dark) and Celestial Vellum (light), color tokens, typography, lunar glyphs, connector grammar, and evidence badges. |
| **SelûneCraft Title Logo** | [`05-selunecraft-logo.png`](art/selune/05-selunecraft-logo.png) | Landscape `1536×1024` voxel Moonstone Shrine title plate (`"SELÛNECRAFT"`) with crescent and seven stars, featured in the SelûneCraft HTML Website & Launcher (`../games/selunecraft/index.html`). |
| **SelûneCraft Emblem Icon** | [`06-selunecraft-icon.png`](art/selune/06-selunecraft-icon.png) | Square `1254×1254` text-free cracked moonstone crystal cube & seven-star crescent emblem used as the SelûneCraft favicon and navbar badge. |

## Subsystem and README plates (`art/{dreamscape,jenevelle,silverfire,readme}/`)

| Collection | Plates | Subsystem |
|---|---|---|
| **Dreamscape** | [`01-dreamscape-hero-emblem.png`](art/dreamscape/01-dreamscape-hero-emblem.png) | Dreamscape tmpfs scratch, local-SSD workspace authority, and tiered recall (`../libs/ramdisk/`). |
| **Jenevelle** | [`01-jenevelle-hero-emblem.png`](art/jenevelle/01-jenevelle-hero-emblem.png) | Jenevelle MoonBit 1.0 RC3 web runtime across `native`, `js`, and `wasm-gc` (`../libs/jenevelle/`). |
| **Silverfire** | [`silverfire-logo-hero.png`](art/silverfire/silverfire-logo-hero.png), [`silverfire-icon.png`](art/silverfire/silverfire-icon.png), [`01-smc-string-diagram.jpg`](art/silverfire/01-smc-string-diagram.jpg), [`02-projective-quotient.jpg`](art/silverfire/02-projective-quotient.jpg), [`03-commutative-verification.jpg`](art/silverfire/03-commutative-verification.jpg), [`04-assurance-prisms-horizon.jpg`](art/silverfire/04-assurance-prisms-horizon.jpg), [`silverfire-curve-preview.webp`](art/silverfire/silverfire-curve-preview.webp) | Silverfire cryptography, custody, category-theory diagrams, and multicore stack (`../libs/crypto_*`, `../libs/crypto_jasmin/`, `../libs/silverfire_*`). |
| **README workflow plates** | [`01-staged-change-workflow.png`](art/readme/01-staged-change-workflow.png), [`02-assurance-ladder.png`](art/readme/02-assurance-ladder.png), [`03-why-moonbit.png`](art/readme/03-why-moonbit.png), [`04-worktree-cell-lifecycle.png`](art/readme/04-worktree-cell-lifecycle.png) | Companion diagrams referenced from [`../README.md`](../README.md). |

## Related interactive surfaces and knowledge layer

- Interactive MARS 3D orrery (`mars-site/`): [`mars-site/index.html`](../mars-site/index.html) is the Three.js Celestial Proof Orrery, built on Selûne Design Language v2 tokens (`tokens.css`, Astral Midnight & Celestial Vellum). It draws MARS obligation graphs (`mars1 1.1.0`), Quint/Veil/Lean assurance tiers, and SHA-256 staleness detection offline.
- Jenevelle web runtime (`libs/jenevelle/`): [`libs/jenevelle/README.md`](../libs/jenevelle/README.md) documents the zero-external-dependency MoonBit 1.0 RC3 browser runtime (WebIDL bindings, Wasm-GC DOM bridge, TEA `QueryCache`, transactional `IndexedDB`, and headless widget kit).
- Compiled knowledge base and SIM (`llm-wiki/`): [`llm-wiki/wiki/index.md`](../llm-wiki/wiki/index.md), [`llm-wiki/SIM.md`](../llm-wiki/SIM.md), and [`docs/WIKI-LLM-WORKFLOW.md`](../docs/WIKI-LLM-WORKFLOW.md) hold the optional, fail-open Karpathy-style compiled wiki and Self-Improvement Memory (`wcag-contrast-drift`, `stale-metric-drift`, `moon-mod-manifest-syntax`, `veil-mc-state-explosion`), exposed read-only via `libs/knowledge/knowledge.mbt`, `./bin/selune wiki`, and MCP `agentic_wiki_*`.
- Structural code graph (`graphify-out/`): [`graphify-out/GRAPH_REPORT.md`](../graphify-out/GRAPH_REPORT.md) holds the optional fail-open Graphify + MoonBit/formal structural graph built at `d742cbd9` (`2026-12-23`: `38,343` nodes, `71,790` edges, `1,276` communities across `2,434` tracked paths).
- SelûneCraft launcher (`games/selunecraft/`): [`games/selunecraft/index.html`](../games/selunecraft/index.html) and [`games/selunecraft/play.sh`](../games/selunecraft/play.sh) are the zero-install HTML website and launcher for the MoonBit 1.0 RC3 Wasm-GC / WebGL2 voxel game.

## Five-pillar technical convergence plates (`art/five-pillars/`)

Plates of the intersection of Unison × Quint × Lean × TypeScript Effect × MoonBit:

- [`01-five-pillars-intersection.png`](art/five-pillars/01-five-pillars-intersection.png): five-pillar architectural convergence
- [`02-change-lifecycle-architecture.png`](art/five-pillars/02-change-lifecycle-architecture.png): end-to-end change lifecycle
- [`03-assurance-and-identity-prism.png`](art/five-pillars/03-assurance-and-identity-prism.png): assurance and content-addressed identity prism
- [`04-trust-boundary-matrix.png`](art/five-pillars/04-trust-boundary-matrix.png): trust boundary matrix (solid core vs dotted overlays)

The image generation prompts that reproduce each plate are stored next to the plates in [`art/selune/_prompts/`](art/selune/_prompts/) and [`art/five-pillars/_prompts/`](art/five-pillars/_prompts/).
