# Selûne Design Language v2 — Implementation & Asset Guide

This companion guide documents practical adoption of [`DESIGN.md`](../../DESIGN.md), [`docs/brand/tokens.json`](tokens.json), and [`docs/brand/tokens.css`](tokens.css) across web consoles, CLI reports, documentation, and technical diagrams.

---

## 1. Three-Tier Token Resolution (`ref -> sys -> comp`)

Following Material Design 3's token model:
1. **Reference tokens (`ref.*`)**: Raw tonal steps and font stacks (`#050811`..`#F0F5FC`, `#FFFFFF`..`#0B1324`, Moonglow/Silverfire/Amethyst/Waxing/Umbra/Silver scales). Never reference `ref.*` directly in component CSS.
2. **System tokens (`--selune-sys-*` / `sys.*`)**: Semantic color roles (`primary`, `on-primary`, `primary-container`, `on-primary-container`), 5-step tonal surface containers (`surface-container-lowest`..`surface-container-highest`), type scale, shape scale, elevation levels, and physics-based spring motion tokens.
3. **Component tokens (`comp.*` and `DESIGN.md` frontmatter `components`)**: Map specific UI primitives, 6 lunar-phase cell indicators, 10 evidence status badges, and 5 diagram connectors onto system roles.

Switch themes at the root element with `data-theme="midnight"` (default dark) or `data-theme="vellum"` (white marble light). Every foreground/background pair in both themes passes WCAG AA (`>= 4.5:1` text/muted, `>= 3.0:1` UI outline).

---

## 2. Authored SVG Lunar-Phase Icons (`16×16`, `1.5px` Stroke)

Per the Impeccable craft floor, UI surfaces render drawn vector icons with uniform `1.5px` stroke weight rather than raw Unicode emoji:

| Cell State | Lunar Phase | Inline SVG (`viewBox="0 0 16 16"`, `stroke="currentColor"`, `fill="none"`) |
|---|---|---|
| `Created` | New Moon | `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="8" cy="8" r="5.5"/></svg>` |
| `Running` | Waxing Crescent | `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="8" cy="8" r="5.5" opacity="0.35"/><path d="M8 2.5A5.5 5.5 0 0 1 8 13.5A3.8 5.5 0 0 0 8 2.5Z" fill="currentColor" stroke="none"/></svg>` |
| `Submitted` | Full Moon | `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="8" cy="8" r="5.5" fill="currentColor"/></svg>` |
| `Abandoned` | Lunar Eclipse | `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="8" cy="8" r="5.5"/><circle cx="8" cy="8" r="2.5" fill="currentColor" stroke="none"/><path d="M4.2 11.8L11.8 4.2"/></svg>` |
| `Sealed` | Waning Crescent | `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5"><circle cx="8" cy="8" r="5.5" opacity="0.35"/><path d="M8 2.5A5.5 5.5 0 0 0 8 13.5A3.8 5.5 0 0 1 8 2.5Z" fill="currentColor" stroke="none"/></svg>` |
| `Reclaimed` | Dark of the Moon | `<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-dasharray="2.5 2.5"><circle cx="8" cy="8" r="5.5"/></svg>` |

---

## 3. Evidence Badge Contract (`schemas/moonbit-evidence.v1.schema.json`)

Every badge must display the exact canonical string from the schema's 10-value `result` enum and pair container + on-container tokens from `docs/brand/tokens.json`:
- `proved` -> `primaryContainer` / `onPrimaryContainer`
- `passed` -> `secondaryContainer` / `onSecondaryContainer`
- `timeout`, `unknown`, `unsupported`, `cancelled` -> `warningContainer` / `onWarningContainer` (non-cacheable)
- `failed`, `disproved`, `counterexample`, `tool-error` -> `errorContainer` / `onErrorContainer`

---

## 4. Art Direction & Provenance

When generating Selûne technical illustrations or brand diagrams:
- Blend astronomical observatory silver-and-slate cartography with Swiss systems-engineering clarity (`3:2` landscape for banners/star charts, `16:9` for slides, `1:1` for emblems).
- Use controlled moonlight rim lighting over `#070B16`–`#101A30` (Astral Midnight) or `#F7F9FC` marble (Celestial Vellum), reserving Moonglow `#38E8C6`, Silverfire `#38BDF8`, and Amethyst `#B79CFF` strictly for trust/verification semantics.
- Store generated assets under `docs/brand/art/` and `docs/art/` with repository-relative paths only.
