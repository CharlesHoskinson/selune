---
name: Selûne
description: "Celestial-precision design system for the MoonBit 1.0 RC3 agentic programming platform — uniting Google Material Design 3 tonal architecture, Impeccable craft discipline, and Forgotten Realms Selûne cosmology."
colors:
  # Astral Midnight (Dark — Default Engineering Theme)
  moonglow-aquamarine: "#38E8C6"
  on-moonglow: "#04261F"
  moonglow-container: "#0C3D35"
  on-moonglow-container: "#A8F9E7"
  silverfire-cyan: "#38BDF8"
  on-silverfire: "#042235"
  silverfire-container: "#0C334D"
  on-silverfire-container: "#BAE6FD"
  astral-amethyst: "#B79CFF"
  on-amethyst: "#1E0B4B"
  amethyst-container: "#2C1F56"
  on-amethyst-container: "#E5DBFF"
  waxing-amber: "#FBBF24"
  on-waxing: "#2A1A02"
  waxing-container: "#422B05"
  on-waxing-container: "#FDE68A"
  shars-umbra: "#FF758F"
  on-umbra: "#380410"
  umbra-container: "#4C1020"
  on-umbra-container: "#FFD6DE"
  argentum-silver: "#DCE7F5"
  on-silver: "#0B1324"
  silver-container: "#182744"
  on-silver-container: "#E6EFFA"
  surface-container-lowest: "#050811"
  surface: "#070B16"
  surface-container-low: "#0B1222"
  surface-container: "#101A30"
  surface-container-high: "#162340"
  surface-container-highest: "#1D2D4F"
  on-surface: "#F0F5FC"
  on-surface-variant: "#B8C8DF"
  on-surface-muted: "#9BB0CF"
  outline: "#748EB5"
  outline-variant: "#2A3E63"
  inverse-surface: "#E8EFF8"
  inverse-on-surface: "#0B1324"
  inverse-primary: "#08665E"
  # Celestial Vellum (Light — House of the Moon White Marble Theme)
  vellum-primary: "#08665E"
  vellum-on-primary: "#FFFFFF"
  vellum-primary-container: "#CCF5EC"
  vellum-on-primary-container: "#043A35"
  vellum-secondary: "#035E91"
  vellum-on-secondary: "#FFFFFF"
  vellum-secondary-container: "#D6F0FD"
  vellum-on-secondary-container: "#072E4A"
  vellum-tertiary: "#6324C9"
  vellum-on-tertiary: "#FFFFFF"
  vellum-tertiary-container: "#EAE2FF"
  vellum-on-tertiary-container: "#2A0D5E"
  vellum-warning: "#8A3B0B"
  vellum-on-warning: "#FFFFFF"
  vellum-warning-container: "#FEF0C7"
  vellum-on-warning-container: "#451A03"
  vellum-error: "#AD1237"
  vellum-on-error: "#FFFFFF"
  vellum-error-container: "#FFE0E6"
  vellum-on-error-container: "#520518"
  vellum-silver: "#1E293B"
  vellum-on-silver: "#F7F9FC"
  vellum-surface-container-lowest: "#FFFFFF"
  vellum-surface: "#F7F9FC"
  vellum-surface-container-low: "#F0F4FA"
  vellum-surface-container: "#E7EEF7"
  vellum-surface-container-high: "#DEE7F3"
  vellum-surface-container-highest: "#D4E0EE"
  vellum-on-surface: "#0B1324"
  vellum-on-surface-variant: "#2E4260"
  vellum-on-surface-muted: "#405370"
  vellum-outline: "#556A8A"
  vellum-outline-variant: "#B8C8DC"
typography:
  display:
    fontFamily: "'Cinzel', 'Space Grotesk', system-ui, sans-serif"
    fontSize: "3.5rem"
    fontWeight: 600
    lineHeight: 1.12
    letterSpacing: "-0.02em"
  headline:
    fontFamily: "'Space Grotesk', 'Inter', system-ui, sans-serif"
    fontSize: "2rem"
    fontWeight: 600
    lineHeight: 1.22
    letterSpacing: "-0.02em"
  title:
    fontFamily: "'Inter', -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "1.25rem"
    fontWeight: 600
    lineHeight: 1.32
    letterSpacing: "-0.01em"
  body:
    fontFamily: "'Inter', -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "1rem"
    fontWeight: 400
    lineHeight: 1.55
    letterSpacing: "0em"
  label:
    fontFamily: "'Inter', -apple-system, BlinkMacSystemFont, sans-serif"
    fontSize: "0.75rem"
    fontWeight: 600
    lineHeight: 1.33
    letterSpacing: "0.04em"
  mono:
    fontFamily: "'JetBrains Mono', ui-monospace, SFMono-Regular, monospace"
    fontSize: "0.875rem"
    fontWeight: 500
    lineHeight: 1.5
    letterSpacing: "0em"
    fontFeature: "'tnum' 1, 'zero' 1"
rounded:
  none: "0px"
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "28px"
  full: "9999px"
spacing:
  "1": "4px"
  "2": "8px"
  "3": "12px"
  "4": "16px"
  "5": "24px"
  "6": "32px"
  "7": "48px"
  "8": "64px"
components:
  button-primary:
    backgroundColor: "{colors.moonglow-aquamarine}"
    textColor: "{colors.on-moonglow}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "10px 20px"
    height: "40px"
  button-primary-hover:
    backgroundColor: "{colors.on-moonglow-container}"
    textColor: "{colors.on-moonglow}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "10px 20px"
    height: "40px"
  button-secondary:
    backgroundColor: "{colors.silverfire-container}"
    textColor: "{colors.on-silverfire-container}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "10px 20px"
    height: "40px"
  button-ghost:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "10px 16px"
    height: "40px"
  card-surface:
    backgroundColor: "{colors.surface-container-low}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
    rounded: "{rounded.md}"
    padding: "24px"
  card-elevated:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
    rounded: "{rounded.lg}"
    padding: "24px"
  input-field:
    backgroundColor: "{colors.surface-container-highest}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body}"
    rounded: "{rounded.sm}"
    padding: "10px 14px"
    height: "40px"
  nav-item:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.on-surface-variant}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "8px 16px"
    height: "36px"
  nav-item-active:
    backgroundColor: "{colors.silverfire-container}"
    textColor: "{colors.on-silverfire-container}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "8px 16px"
    height: "36px"
  badge-proved:
    backgroundColor: "{colors.moonglow-container}"
    textColor: "{colors.on-moonglow-container}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "4px 10px"
    height: "24px"
  badge-passed:
    backgroundColor: "{colors.silverfire-container}"
    textColor: "{colors.on-silverfire-container}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "4px 10px"
    height: "24px"
  badge-inconclusive:
    backgroundColor: "{colors.waxing-container}"
    textColor: "{colors.on-waxing-container}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "4px 10px"
    height: "24px"
  badge-rejected:
    backgroundColor: "{colors.umbra-container}"
    textColor: "{colors.on-umbra-container}"
    typography: "{typography.label}"
    rounded: "{rounded.full}"
    padding: "4px 10px"
    height: "24px"
  cell-chip:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface}"
    typography: "{typography.mono}"
    rounded: "{rounded.sm}"
    padding: "6px 12px"
    height: "32px"
---

# Design System: Selûne

## Overview

**Creative North Star: "The Celestial Astrolabe"**

Selûne (*Our Lady of Silver*) is an agentic programming platform wrapping **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218`), uniting Git-authoritative semantic editing, content-addressed facts, isolated worktree cells, Effect-inspired structured concurrency, and machine-checked formal verification (`moon prove`, `mars1 1.1.0`, Quint, Veil 2.0, Lean 4.36.0). Its design system fuses **Google Material Design 3**'s three-tier token architecture and tonal surface elevation with **Impeccable**'s craft discipline and **Forgotten Realms Selûne**'s astronomical cosmology.

In Forgotten Realms lore, Selûne governs moon, stars, navigation, and seekers. Her Waterdeep temple, the **House of the Moon**, pairs polished white marble with deep sea-blue paneling, moonglow aquamarine vaults, a rooftop terrace of interlocked lunar-phase tiles, and the **Eye of Selûne** scrying mirror, while the **Tears of Selûne** trail her orbit in breathable crystalline envelopes. Selûne translates that cosmology 1:1 into engineering architecture—never painterly fantasy, always calibrated optical-instrument precision:

| Forgotten Realms Motif | Selûne Architecture Subsystem | Geometric Expression |
|---|---|---|
| **The Moon (Selûne)** | **MoonBit 1.0 RC3 Compiler & Git Hub** (single source of truth) | Luminous silver crescent ring anchoring diagram centers |
| **Two Silver Eyes** | **Dual Oracles**: Compiler Oracle (`moon ide`/`check`/`.mbti`) + Formal Proof Oracle (`moon prove`/`mars1 1.1.0`/Quint/Veil/Lean 4) | Dual concentric astrolabe optical apertures |
| **Circle of Seven Silver Stars** | **Seven Core Subsystems**: Syntax & Identity, Facts & Export, Semantic Edit & Replay, Sandboxed Evidence & Cache, Worktree Cells & GC, Structured Runtime & Queue, Policy & Formal Assurance | Seven 4-point silver stars spaced at `51.43°` on a calibrated ring |
| **Tears of Selûne** | **Content-Addressed Shards & Isolated Worktree Cells** (`bwrap` wards + `.mbti` shards + context packs) | Faceted silver-aquamarine shards inside clean containment rings |
| **Lunar Phases** | **6-State Worktree Cell Lifecycle** (`Created`, `Running`, `Submitted`, `Abandoned`, `Sealed`, `Reclaimed`) | Six authored 16×16 SVG lunar-phase icons (1.5px stroke) |
| **Eye of Selûne** | **Deterministic Context Packs & Fact Store** (exact semantic lens, held-out isolation) | Concentric silver aperture with calibrated hairline ticks |
| **Silver Fire / Moonfire** | **Machine-Checked Formal Proofs & Attestations** (`moon prove`, `mars1 1.1.0`, Quint, Veil 2.0, Lean 4) | Moonglow & Amethyst semantic states reserved exclusively for discharged `proved` obligations |
| **Wall of Moonlight** | **`bwrap` Hermetic Sandbox & Anti-Cheat Policy Engine** | Double-ringed aquamarine-silver containment perimeter |
| **The Silver Path** | **Semantic Replay & Object-Store Convergence** (`git merge-tree --write-tree` + CAS `update-ref`) | Continuous unbroken cyan-silver trajectory through concurrent edits |
| **Gates of the Moon** | **Stateless MCP 2026-07-28 & `agentic` CLI Gateway** | Radial astrolabe portal ring with coordinate tick marks |
| **Shar's Umbra** | **Policy Veto, Cache Drift, Sandbox Escape, Proof Failure, Prompt Injection** | High-contrast umbra crimson stop bar / eclipse occlusion |

Every surface declares one of four **Impeccable Surface Modes** so density and restraint stay calibrated to context:
- **Persuade** (landing pages, launch decks, overview banners): generous whitespace, display scale headlines, single focal astrolabe diagram.
- **Operate** (merge-queue consoles, worktree cell monitors, benchmark dashboards): tight 8pt data rhythm, tabular monospace metrics, calm tonal stepping with zero decorative motion.
- **Read** (architecture specs, `TOOLCHAIN-FACTS.md`, formal audit reports): `65–75ch` body measure, Celestial Vellum light mode ready for print, high-contrast prose hierarchy.
- **Experience** (interactive SelûneCraft / live graph explorer): purposeful physics-driven spatial motion, immediate state feedback, strict reduced-motion fallback.

**Confirmed Visual Rejections**: No painterly medieval parchment, no neon-cyberpunk magenta/orange gradients, no zero-offset colored neon halos, no decorative glassmorphism blur, no ghost cards combining borders with wide shadows, no emoji standing in for an icon system, and no gradient text.

**Key Characteristics:**
- **Dual-theme parity**: Astral Midnight (dark, engineering default) and Celestial Vellum (House of the Moon white marble, print/spec default), both mathematically verified at 100% WCAG AA/AAA across all 5 tonal surface container steps.
- **Material 3 three-tier tokens**: Normative YAML frontmatter + W3C `ref -> sys -> comp` tokens in [`docs/brand/tokens.json`](docs/brand/tokens.json) and [`docs/brand/tokens.css`](docs/brand/tokens.css).
- **Trust boundaries encoded optically**: Solid silver/aquamarine for the trusted commit core; dotted amethyst for optional/derived layers; blunt umbra bars for hard vetoes.
- **Wordmark convention**: Spell **Selûne** (`U+00FB`) in prose and visual headings; use ASCII `selune` in package slugs, CLI flags, and repository identifiers.

## Colors

Selûne organizes color on Material Design 3's **Reference -> System -> Component** three-tier model: neutral indigo-slate and white-marble tonal palettes anchor 90% of every viewport, while five semantic accent families encode verification state and architectural trust boundaries. All color values are normative in the YAML frontmatter above and exported in [`docs/brand/tokens.json`](docs/brand/tokens.json) and [`docs/brand/tokens.css`](docs/brand/tokens.css).

### Primary
- **Moonglow Aquamarine** (Midnight `moonglow-aquamarine` / Vellum `vellum-primary`): Primary brand accent, primary action buttons, trusted `bwrap` sandbox walls, DSSE/SLSA passes, `Submitted` cells, and discharged `proved` formal obligations. Paired with `on-moonglow` (`10.39:1` dark) / `vellum-on-primary` (`6.83:1` light) and container tones `moonglow-container` / `on-moonglow-container` (`10.01:1` dark; `10.74:1` light).

### Secondary
- **Silverfire Cyan** (Midnight `silverfire-cyan` / Vellum `vellum-secondary`): Active navigation pills, structured concurrency (`libs/runtime`), semantic edit replay (`libs/edit`), speculative commit queue trajectories, `Running` cells, and `passed` test verdicts. Paired with `on-silverfire` (`7.63:1` dark) / `vellum-on-secondary` (`6.97:1` light) and container tones (`9.91:1` dark; `11.84:1` light).

### Tertiary
- **Astral Amethyst** (Midnight `astral-amethyst` / Vellum `vellum-tertiary`): Formal methods metadata (`mars1 1.1.0`, Quint, Veil 2.0, Lean 4), content-addressed digest badges, `Sealed` worktree cells, and dotted connectors for optional/derived layers (`graphify-out/` knowledge graph, `llm-wiki/` + SIM, Neo4j/OGS export). Paired with `on-amethyst` (`7.65:1` dark) / `vellum-on-tertiary` (`8.00:1` light) and container tones (`11.07:1` dark; `12.77:1` light).

### Semantic Status Roles
- **Waxing Amber** (Midnight `waxing-amber` / Vellum `vellum-warning`): Provisional, stale, or non-conclusive states (`timeout`, `unknown`, `unsupported`, `cancelled`, pending replay). Paired with `on-waxing` (`10.09:1` dark) / `vellum-on-warning` (`7.75:1` light) and container tones (`10.68:1` dark; `13.20:1` light).
- **Shar's Umbra** (Midnight `shars-umbra` / Vellum `vellum-error`): Hard failures, policy vetoes, test weakening, sandbox escape blocks, prompt injection flags, `Abandoned` cells, and rejected verdicts (`failed`, `disproved`, `counterexample`, `tool-error`). Paired with `on-umbra` (`6.87:1` dark) / `vellum-on-error` (`7.20:1` light) and container tones (`11.36:1` dark; `12.24:1` light).
- **Argentum Silver** (Midnight `argentum-silver` / Vellum `vellum-silver`): MoonBit 1.0 RC3 core and Git-authoritative source connectors (`14.82:1` dark; `13.87:1` light).

### Neutral & 5-Step Tonal Surface Container Ramp
Both themes step cleanly across Material 3's five tonal surface containers so hierarchy reads through luminance alone before a shadow or hairline is ever added:

| M3 Surface Role | Astral Midnight (Dark) | Celestial Vellum (Light) | Architectural Usage |
|---|---|---|---|
| `surface-container-lowest` | Deepest void (`surface-container-lowest`) | Polished marble (`vellum-surface-container-lowest`) | Inset code wells, recessed console panes (dark); elevated cards on tinted canvas (light) |
| `surface` | Astral canvas (`surface`) | Marble facade (`vellum-surface`) | Primary viewport canvas |
| `surface-container-low` | Resting slate (`surface-container-low`) | Pale marble (`vellum-surface-container-low`) | Level 1 resting cards, navigation rails, sidebars |
| `surface-container` | Calibrated indigo (`surface-container`) | Cool plaster (`vellum-surface-container`) | Level 2 standard panels, top app bars, cell chips |
| `surface-container-high` | Sea-blue vault (`surface-container-high`) | Aquamarine stone (`vellum-surface-container-high`) | Level 3 dialogs, menus, active inspector drawers |
| `surface-container-highest` | High slate (`surface-container-highest`) | Deep vellum (`vellum-surface-container-highest`) | Level 4–5 active inputs, popovers, selected filter chips |
| `on-surface` / `on-surface-variant` / `on-surface-muted` | Primary `>=12.45:1` / Secondary `>=8.03:1` / Muted `>=6.17:1` | Primary `>=13.86:1` / Secondary `>=7.60:1` / Muted `>=5.84:1` | Guaranteed WCAG AA (`>=4.5:1`) for muted and AAA (`>=7:1`) for primary & secondary across every surface step |
| `outline` / `outline-variant` | UI frame `>=4.08:1` / Hairline inlay | Granite frame `>=4.11:1` / Marble vein | Interactive boundaries (`>=3.0:1` AA) and non-interactive hairline dividers |

### Named Rules
**The Moonlight Restraint Rule.** Chromatic accents (`Moonglow`, `Silverfire`, `Amethyst`, `Waxing`, `Umbra`) occupy `<= 10%` of any viewport and always encode verification state, active focus, or trust boundary. Their rarity gives status signals immediate optical authority.

**The Dual-Tone Pairing Rule.** Never pair an accent foreground on a raw container without using its matched `on-*` or `on-*-container` token. Secondary text on colored containers tints from that role's hue rather than neutral gray, maintaining `>= 4.5:1` contrast everywhere.

**The Trust-Hue Separation Rule.** Never use `Moonglow` or `Silverfire` for unverified or LLM-inferred output, and never style an inconclusive `timeout` or `unknown` record with passing colors.

## Typography

**Display Font:** `Cinzel` and `Space Grotesk` (with `system-ui, sans-serif` fallback)
**Body Font:** `Inter` (with `-apple-system, BlinkMacSystemFont, sans-serif` fallback)
**Label/Mono Font:** `JetBrains Mono` (with `ui-monospace, SFMono-Regular, monospace` fallback)

**Character:** Engraved geometric precision paired with crisp technical legibility. `Cinzel` carries ceremonial astronomical authority solely on the `SELÛNE` wordmark and flagship display moments, `Space Grotesk` anchors structural headings, `Inter` sustains dense reading and console scanning, and tabular `JetBrains Mono` aligns content digests, `.mbti` signatures, and proof metrics down to the pixel.

### Hierarchy
Selûne implements Material Design 3's five-role type scale (`Display`, `Headline`, `Title`, `Body`, `Label` in Large/Medium/Small steps in [`docs/brand/tokens.json`](docs/brand/tokens.json)) plus tabular `Mono`:
- **Display** (600 weight, Large `3.5rem` / Medium `2.75rem` / Small `2.25rem`, `1.12–1.18` line-height, `-0.02em` tracking; hard ceiling `6rem`): Flagship hero banners and `SELÛNE` wordmark lockup (`+0.08em` uppercase tracking reserved exclusively for the wordmark).
- **Headline** (600 weight, Large `2rem` / Medium `1.75rem` / Small `1.5rem`, `1.22–1.28` line-height, `-0.02em` tracking): Page titles and primary section headers (`text-wrap: balance`).
- **Title** (600 weight, Large `1.25rem` / Medium `1rem` / Small `0.875rem`, `1.32–1.4` line-height, `-0.01em` tracking): Card titles, modal headers, panel toolbars, and diagram cluster names.
- **Body** (400 weight, Large `1rem` / Medium `0.875rem` / Small `0.75rem`, `1.5–1.55` line-height, `0em` tracking): Long-form architecture prose constrained to `65–75ch` measure for effortless scanning; compact `0.875rem` body inside Operate dashboards.
- **Label** (600 weight, Large `0.875rem` / Medium `0.75rem` / Small `0.6875rem`, `1.33` line-height, `+0.04em` tracking): Buttons, navigation items, evidence badges, and table column headers.
- **Mono** (500 weight, `0.875rem` default / `0.75rem` dense, `1.5` line-height, `font-variant-numeric: tabular-nums slashed-zero`): `def:<pkg>/<kind>/<id>`, `tc:sha256:...`, `.mbti` interfaces, Quint/Lean obligations, and benchmark latency columns.

### Named Rules
**The Tracking Floor Rule.** Negative letter-spacing never tightens past `-0.04em` (prefer `-0.02em` on display/headline). Never use monospace as a decorative "tech costume" for prose headings—reserve it strictly for code, hashes, identifiers, and numeric telemetry.

**The Tabular Evidence Rule.** Every table of digests, proof counts, queue latencies, or benchmark confidence intervals sets `tabular-nums` so decimal points and hex prefixes align vertically across rows.

## Layout

Selûne builds spatial rhythm on a strict **8pt spacing grid** (`4px` micro half-step, `8px`, `12px`, `16px`, `24px`, `32px`, `48px`, `64px`) aligned to Material Design 3's responsive window-size classes:

| Window Class | Width | Columns | Margin | Gutter | Typical Navigation |
|---|---|---|---|---|---|
| **Compact** | `< 600px` | 4 | `16px` | `16px` | Bottom navigation bar |
| **Medium** | `600px – 839px` | 8 | `24px` | `16px` | Collapsed navigation rail (`80px`) |
| **Expanded** | `840px – 1199px` | 12 | `24px` | `24px` | Expanded rail or persistent drawer |
| **Large** | `1200px – 1599px` | 12 | `32px` | `24px` | Two-pane canonical workspace (list + detail) |
| **Extra-Large** | `>= 1600px` | 12 | `32px` | `24px` | Three-pane console (nav + queue/graph + evidence inspector) |

**Density by Surface Mode**:
- **Persuade**: `48–64px` inter-section rhythm, `1200px` centered max container, `3:2` landscape star charts.
- **Read**: `65–75ch` prose column, `24px` paragraph/table separation, generous `32–48px` top heading margin vs `12–16px` bottom margin.
- **Operate**: `16px` outer workspace padding, `12–16px` panel gutters, `36–40px` control heights, sticky table headers with zero nested cards.
- **Experience**: Edge-to-edge interactive canvas (`100dvh`) with floating compact HUD overlays pinned to corners.

### Named Rules
**The Generous Separation Rule.** Keep tightly related elements close (`4–8px`), separate sibling groups generously (`24–32px`), and always place more whitespace above a heading than below it so ownership is unmistakable without extra divider lines.

## Elevation & Depth

Selûne adopts Material Design 3's **tonal-first elevation architecture** across six calibrated levels (`Level 0` through `Level 5`). Resting panels communicate depth through stepped tonal surface containers rather than heavy drop shadows. Shadows appear strictly on floating overlays (`Level 3–5`) or elevated hover states, always using real vertical offset and soft blur.

| Level | Tonal Surface Role | Offset + Blur Shadow (Midnight / Vellum) | Where Used |
|---|---|---|---|
| **Level 0** (`0dp`) | `surface` | None | Primary canvas, flat full-bleed panes |
| **Level 1** (`1dp`) | `surface-container-low` | None (resting tonal step) | Resting cards, sidebars, documentation callouts |
| **Level 2** (`3dp`) | `surface-container` | None (resting); subtle hover lift on interactive tiles | Navigation bars, toolbars, worktree cell tables |
| **Level 3** (`6dp`) | `surface-container-high` | `0 4px 14px -2px rgba(2, 6, 18, 0.45)` / `0 4px 12px -2px rgba(11, 19, 36, 0.10)` | Menus, inspector drawers, elevated interactive buttons |
| **Level 4** (`8dp`) | `surface-container-highest` | `0 8px 22px -4px rgba(2, 6, 18, 0.55)` / `0 8px 20px -4px rgba(11, 19, 36, 0.14)` | Floating action controls, active popovers |
| **Level 5** (`12dp`) | `surface-container-highest` | `0 14px 34px -6px rgba(2, 6, 18, 0.65)` / `0 14px 30px -6px rgba(11, 19, 36, 0.18)` | Blocking confirmation modals (used sparingly) |

### Named Rules
**The Single-Declaration Elevation Rule.** Declare elevation once per surface: use a tonal surface step, OR a crisp `1px` `outline-variant` border, OR an offset-and-blur shadow—never combine a `1px` border with a wide soft shadow (no "ghost cards"), and never stack nested cards inside cards.

**The Zero-Halo Rule.** Every shadow carries a positive vertical offset and soft neutral blur. Zero-offset colored neon glows (`0 0 24px rgba(...)`) are banned from UI surfaces and containers.

## Shapes

Selûne maps its corner geometry onto Material Design 3's explicit **seven-step shape scale** (`none` through `full`), balancing crisp astronomical precision with clear interactive affordance:

- **Sharp (`none`, `0px`)**: Full-bleed canvases, terminal viewports, split-pane edges, and divider hairlines.
- **Extra Small (`xs`, `4px`)**: Inline code spans, compact diff markers, keyboard shortcut caps, and scrollbar thumbs.
- **Small (`sm`, `8px`)**: Text inputs, search fields, worktree cell chips, dropdown menu items, and tooltips.
- **Medium (`md`, `12px`)**: Default cards, code blocks, evidence panels, and inspector containers.
- **Large (`lg`, `16px`)**: Elevated feature containers, dialogs, and drawer sheets.
- **Extra Large (`xl`, `28px`)**: Hero modal sheets and flagship showcase frames.
- **Full (`full`, `9999px`)**: Small interactive controls only—buttons, navigation active indicators, filter chips, and 10-state evidence status pills.

### Named Rules
**The Calibrated Corner Rule.** Card and container radii stay strictly within `12–16px` (`md`–`lg`). Full pill rounding (`9999px`) is reserved for compact controls (`height <= 40px`) and status badges—never for multi-line cards or dialogs.

## Components

Every component is defined in the normative YAML frontmatter (Stitch 8-prop schema) and extended in [`docs/brand/tokens.json`](docs/brand/tokens.json) and [`docs/brand/tokens.css`](docs/brand/tokens.css). All interactive components must implement **default, hover, focus-visible, active, disabled, loading, empty, and error** states.

### Buttons
- **Character:** Confident, tactile, single-action controls with exact verb labels.
- **Shape:** Full pill (`9999px`), `40px` height (`32px` compact), `10px 20px` horizontal padding.
- **Primary:** `moonglow-aquamarine` fill with `on-moonglow` label (`10.39:1` dark; `6.83:1` light); hover transitions cleanly to `on-moonglow-container` tint without layout shift.
- **Secondary / Tonal:** `silverfire-container` fill with `on-silverfire-container` label (`9.91:1` dark; `11.84:1` light).
- **Ghost / Outlined:** Transparent or `surface-container` fill with `1px solid` `outline` border (`>= 4.08:1` contrast) and `on-surface` label.
- **Focus:** `2px solid` `silverfire-cyan` (dark) / `vellum-secondary` (light) outline with `2px` offset (`:focus-visible` only).

### Cards / Containers
- **Character:** Calm tonal plates that hold grouped telemetry or prose without nested card clutter.
- **Corner Style:** `12px` (`md`) resting, `16px` (`lg`) elevated.
- **Background & Depth:** `surface-container-low` (Level 1) or `surface-container-high` (Level 3), following **The Single-Declaration Elevation Rule**.
- **Internal Padding:** `24px` standard (`16px` dense Operate panels).

### Inputs / Fields
- **Character:** High-contrast recessed or filled entry fields with unambiguous validation feedback.
- **Style:** `surface-container-highest` fill, `8px` (`sm`) radius, `40px` height, `1px solid` `outline-variant` stroke shifting to `2px solid` `silverfire-cyan` on focus.
- **Error / Disabled:** `shars-umbra` (`vellum-error`) border + explicit inline problem and recovery copy; disabled reduces surface opacity while preserving `>= 3:1` label legibility.

### Navigation
- **Character:** Persistent spatial orientation across compact bars, medium rails, and expanded drawers.
- **States:** Inactive items use `on-surface-variant` on `surface`; active destination receives a full-pill (`9999px`) `silverfire-container` indicator with `on-silverfire-container` label and filled SVG icon.

### Signature Component: Lunar-Phase Worktree Cell Indicators
Worktree Cell lifecycle states (from `libs/cells` & `spec/cell_lifecycle.qnt`) are rendered using **authored 16×16 SVG lunar icons (`1.5px` stroke, consistent optical weight)**—never raw system emoji as an icon system (Unicode glyphs are permitted solely as plain-text CLI fallbacks in non-graphical terminals). Exact SVG paths are published in [`docs/brand/DESIGN-LANGUAGE-GUIDE.md`](docs/brand/DESIGN-LANGUAGE-GUIDE.md).

| Cell State | Lunar Phase | Drawn SVG Geometry (`16×16`, `1.5px` stroke) | Role Token | Plain-Text CLI Fallback |
|---|---|---|---|---|
| `Created` | New Moon | Hollow circle (`r=6`), open interior | `on-surface-muted` | `○` / `🌑` |
| `Running` | Waxing Crescent | Right-lit geometric crescent arc inside hairline orbit | `silverfire-cyan` | `☽` / `🌒` |
| `Submitted` | Full Moon | Solid filled disc (`r=6`) with calibrated outer tick ring | `moonglow-aquamarine` | `●` / `🌕` |
| `Abandoned` | Lunar Eclipse | Umbra ring occluding inner core with diagonal veto slash | `shars-umbra` | `⊗` / `◉` |
| `Sealed` | Waning Crescent | Left-lit geometric crescent arc inside hairline orbit | `astral-amethyst` | `☾` / `🌘` |
| `Reclaimed` | Dark of the Moon | Dashed circular orbit (`stroke-dasharray="2.5 2.5"`) | `outline` | `◌` |

### Signature Component: 10-State Evidence Status Badges
Badges map 1:1 to the exact 10-value `result` enum in [`schemas/moonbit-evidence.v1.schema.json`](schemas/moonbit-evidence.v1.schema.json#L107-L118). No UI or adapter may collapse or upgrade one verdict into a stronger one:

| Schema `result` Value | Visual Tier | Component Variant | Color Role (Midnight / Vellum) | Semantics |
|---|---|---|---|---|
| `proved` | Discharged | `badge-proved` | `moonglow-container` / `vellum-primary-container` | Formal proof discharged (`moon prove`, Veil/Lean 4) |
| `passed` | Passed | `badge-passed` | `silverfire-container` / `vellum-secondary-container` | Tests, typechecks, or simulation checks passed |
| `timeout` | Inconclusive | `badge-inconclusive` | `waxing-container` / `vellum-warning-container` | Execution or solver timed out (non-cacheable) |
| `unknown` | Inconclusive | `badge-inconclusive` | `waxing-container` / `vellum-warning-container` | Solver returned unknown (non-cacheable) |
| `unsupported` | Inconclusive | `badge-inconclusive` | `waxing-container` / `vellum-warning-container` | Obligation unsupported by backend/extractor |
| `cancelled` | Inconclusive | `badge-inconclusive` | `waxing-container` / `vellum-warning-container` | Run cancelled before terminal verdict |
| `failed` | Rejected | `badge-rejected` | `umbra-container` / `vellum-error-container` | Compiler, test, or check failed |
| `disproved` | Rejected | `badge-rejected` | `umbra-container` / `vellum-error-container` | Specification or assertion disproved |
| `counterexample` | Rejected | `badge-rejected` | `umbra-container` / `vellum-error-container` | Concrete counterexample witness found |
| `tool-error` | Rejected | `badge-rejected` | `umbra-container` / `vellum-error-container` | Missing solver, sandbox error, or infrastructure fault |

### Signature Component: Diagram Connector Grammar
- **Solid Argentum Silver (`2px`)**: Authoritative Git and MoonBit compiler dataflow (`.mbt` -> `.mbti` -> commit queue -> `refs/heads/main`).
- **Solid Moonglow Aquamarine (`2px`)**: Signed evidence, sandbox attestation, CAS `update-ref`, discharged `proved` obligations.
- **Solid Silverfire Cyan (`2px`)**: Structured concurrency, fiber supervision, semantic edit replay.
- **Dotted Astral Amethyst (`1.5px`, `4 4` dash)**: Non-authoritative optional layers (Graphify `llm_inferred` edges, OGS/Neo4j export, SCIP).
- **Blunt Shar's Umbra Bar (`2px`, T-terminator)**: Hard security boundary, policy veto, sandbox containment wall.

### Browser Surface Theming
Shipped in [`docs/brand/tokens.css`](docs/brand/tokens.css) so unstyled browser chrome carries Selûne's palette seamlessly:
- `::selection`: `moonglow-container` background with `on-moonglow-container` text (dark) / `vellum-primary-container` with `vellum-on-primary-container` (light).
- `caret-color`: `moonglow-aquamarine` (dark) / `vellum-primary` (light).
- `:focus-visible`: `2px solid` `silverfire-cyan` / `vellum-secondary` with `2px` offset.
- Scrollbars: `scrollbar-color` themed from `outline-variant` thumb over `surface-container-lowest` track (`8px` slim track, `4px` thumb radius).
- Links & Numerals: `text-underline-offset: 0.2em` on inline links; `font-variant-numeric: tabular-nums` on all tables, badges, and metric readouts.

## Do's and Don'ts

### Do:
- **Do** enforce Material 3's three-tier token chain (`ref -> sys -> comp`) and verify `>= 4.5:1` contrast for all body/muted text and `>= 3.0:1` for UI outlines across both Astral Midnight and Celestial Vellum.
- **Do** declare elevation once per component—tonal container step OR crisp `1px` border OR offset+blur shadow (**The Single-Declaration Elevation Rule**).
- **Do** use Material 3's physics-based spring motion tokens (`standard` scheme for Operate/Read utilitarian views; `expressive` scheme for Persuade/Experience hero transitions), separating **spatial** springs (position/size/scale) from zero-overshoot **effects** springs (color/opacity) at `fast`, `default`, and `slow` speeds, and always honor `@media (prefers-reduced-motion: reduce)` by snapping spatial motion to `0ms` and keeping only minimal instant opacity cues.
- **Do** draw all icons—including the 6 lunar-phase worktree cell states and 10 evidence markers—as authored `16×16` SVG vectors with uniform `1.5px` stroke weight.
- **Do** theme native browser surfaces (`::selection`, `caret-color`, scrollbars, `:focus-visible`, `text-underline-offset`, `tabular-nums`) using [`docs/brand/tokens.css`](docs/brand/tokens.css).
- **Do** separate authoritative solid connectors from dotted amethyst optional-layer connectors and preserve all 10 distinct evidence verdicts from `schemas/moonbit-evidence.v1.schema.json`.
- **Do** constrain prose body copy to `65–75ch`, balance headings, and state exact measured provenance alongside every benchmark or performance claim.

### Don't:
- **Don't** place kicker or eyebrow labels above headings—let the heading carry its own hierarchy.
- **Don't** use gradient text, zero-offset colored neon halos, decorative `backdrop-filter` glass blur, or `border-left`/`border-right` callout stripes thicker than `1px`.
- **Don't** nest cards inside cards, build same-size icon+heading+text card grids as a default page scaffold, or pair a `1px` border with a wide soft shadow ("ghost card").
- **Don't** use raw Unicode emoji as a UI icon system or monospace fonts as decorative styling for non-code prose.
- **Don't** tighten tracking past `-0.04em`, apply pill (`9999px`) radius to cards/dialogs, or use uncalibrated gray text on colored containers.
- **Don't** collapse or upgrade evidence statuses (e.g., never render `timeout`, `unknown`, `unsupported`, or `tool-error` with `passed` or `proved` styling).
- **Don't** animate every section with identical scroll-reveal entrances—limit motion to one authored moment per view and keep defaults immediately visible.
