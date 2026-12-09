# Worker N10 (`worker-10`) Brief — Browser Experience, MD3/Impeccable UI & Visual QA (`D1-D5`, `P1-P3`, CDP, Brave)

Load and follow `tokenoptimizer`, `/home/charl/code/selune/skills/moonbit/SKILL.md`, `/home/charl/code/selune/skills/spec/SKILL.md`, `/home/charl/.gemini/skills/impeccable/SKILL.md`, and `/home/charl/code/jenevelle-threejs/v4-integration/briefs/SHARD-COMMON.md`.

## Exclusive Write Grants
- `/home/charl/code/jenevelle-threejs/v4-integration/libs/jenevelle/v4_browser`
- `/home/charl/code/jenevelle-threejs/v4-integration/tools/jenevelle-v4-browser-qa`
- `/home/charl/code/jenevelle-threejs/v4-integration/target/visual-qa`
- Private build cache: `/home/charl/.cache/ai-scratch/v4-build-worker-10`

## Authoritative Inputs (Read Windowed Excerpts)
- `/home/charl/code/jenevelle-threejs/specs/jenevelle-v4/DESIGN-PRINCIPLES.md`
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/design.md` (lines 80-145)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/frame-staging-and-render-backends/spec.md` (`SWB4-027`..`SWB4-039`)
- `/home/charl/code/jenevelle-threejs/v4-integration/openspec/changes/jenevelle-v4/specs/runtime-performance/spec.md` (`SWB4-064`, `SWB4-068`)
- Host browsers already installed on `odin`:
  - **Brave Browser 158.1.100.62**: `/usr/bin/brave-browser`
  - **Playwright browsers already cached in `/home/charl/.cache/ms-playwright/`**: `chromium-1248`, `firefox-1555`, `webkit-2370`!
  - Install matching `playwright-core` (or `playwright`) locally inside `tools/jenevelle-v4-browser-qa/` (`npm install --no-audit --no-fund playwright-core` — pin version compatible with `chromium-1248`/`firefox-1555`/`webkit-2370` or pass explicit `executablePath` to `/usr/bin/brave-browser` and cached binaries so ZERO redundant multi-GB browser downloads occur!). Check exact cached binary paths in `/home/charl/.cache/ms-playwright/` first!

## Deliverables
1. **Pure MoonBit Browser Shell & HTML-First SSR Package (`libs/jenevelle/v4_browser/`, ZERO `.py`):**
   - `moon.pkg` importing `hoskinson/jenevelle/src` (reusing `HtmlServer` / `RouteTable` / `Hydrator` / TEA patterns) and `hoskinson/jenevelle/kit` where helpful without modifying frozen v1-v3 packages.
   - Passes `moon check --frozen --deny-warn` & `moon test --frozen --deny-warn` on `js`, `native`, `wasm-gc` with fresh `pkg.generated.mbti`.
   - Implements the complete Jenevelle v4 Browser Shell:
     - **HTML-first SSR response (`SWB4-029`):** meaningful heading, navigation, shot/clip/checkpoint links, description/transcript, revision SHA-256 digest, validation summary, static checkpoint SVG/PNG image, and full no-JS reading route.
     - **Exact Selûne + MD3 Token System (`SWB4-033`, `SWB4-039`):** `ref -> sys -> comp` CSS custom properties (`--selune-sys-*`) for BOTH **Astral Midnight** (`#070B16` surface, `#050811`..`#1D2D4F` containers, `#F0F5FC` / `#B8C8DF` text, `#38E8C6` Moonglow, `#38BDF8` Silverfire, `#B79CFF` Amethyst, `#FBBF24` Amber, `#FF758F` Umbra) AND **Celestial Vellum** (`#F7F9FC` surface, `#FFFFFF`..`#D4E0EE` containers, `#0B1324` / `#2E4260` text, `#08665E` Moonglow, `#035E91` Silverfire, `#6324C9` Amethyst, `#8A3B0B` Amber, `#AD1237` Umbra). Zero-Halo Rule, Trust-Hue Separation, exact 10-value evidence badge variants with distinct shapes + labels, Cinzel / Space Grotesk / Inter / JetBrains Mono font stacks (tabular-nums + slashed-zero), authored 16x16 1.5px stroke SVG icons.
     - **Four Impeccable Surface Modes (`SWB4-036`):** Experience (dominant 100dvh canvas + bottom timeline + collapsible inspector), Operate (flat tonal workbench panes, 16px outer padding, 12-16px gutters, zero nested cards), Read (65-75ch semantic tables & captioned figures), Persuade (single clear "Open Scene" entry action).
     - **Strict Accessibility, Responsive & Reduced-Motion Controls (`SWB4-028`, `SWB4-030`..`SWB4-035`, `SWB4-037`):**
       - Strict CSP (zero `eval`, zero `new Function`, zero inline `<script>`, zero `innerHTML`).
       - Progressive startup ordering: first HTML paint -> hydrate controls -> defer GPU/GLB work behind `requestAnimationFrame`/post-paint performance marks.
       - Full keyboard parity (roving tabindex tabs with arrows/Home/End + `aria-controls`/`aria-selected`; menu/popover Escape & arrows; modal FocusTrap with focus return; timeline Space/Enter/Left/Right/PageUp/PageDown + named Previous/Next Keyframe buttons).
       - Semantic live state: `aria-live="polite"` for discrete checkpoints/backends, `aria-live="assertive"` for validation refusal & GPU context loss, ZERO per-frame counter chatter inside live regions!
       - `prefers-reduced-motion: reduce`: deterministic Step mode, 0ms spatial transitions, no autoplay.
       - Responsive CSS Grid (`Compact <600px`, `Medium 600-839px`, `Expanded 840-1199px`, `Large 1200-1599px`, `XL >=1600px`), zero horizontal overflow, `48x48 CSS px` interactive hit areas with `>= 8px` gaps, `>= 4.5:1` text contrast, `>= 3:1` UI/outline/disabled contrast, 2px `focus-visible` ring with 2px offset.
       - Clean state-event adapter interface accepting N03 backend/recovery/refusal/suspension events (`backend_selected`, `context_lost`, `context_restored`, `hidden_suspended`, `refusal_recorded`).
2. **Real Multi-Browser Visual QA & CDP Harness (`tools/jenevelle-v4-browser-qa/` & `target/visual-qa/`):**
   - Local zero-external-network loopback server serving the strict-CSP Jenevelle v4 shell.
   - `tools/jenevelle-v4-browser-qa/run-matrix.mjs` & `tools/jenevelle-v4-browser-qa/run-case.mjs` (callable by `N01`, `N03`, `N07`!):
     - Executes **D1..D5** at `1280x720` and `1920x1080`, and **P1..P3** at `390x844` and `844x390` with touch emulation, across **Astral Midnight** and **Celestial Vellum**, on **Brave 158.1.100.62** (`/usr/bin/brave-browser`), **Chromium**, **Firefox**, and **WebKit** (recording honest actual engine/backend availability!).
     - Programmatically verifies DOM contrast ratios, `48x48` bounding box + `>=8px` spacing, zero horizontal overflow, keyboard traversal, focus return, no-JS D1 rendering, D4 reduced-motion/context-loss fallback, D5 refusal badge display (`failed`/`counterexample`).
     - Saves rendered PNG panels under `target/visual-qa/` AND directly inspects key panels using `read_file` to verify zero clipping, legible contrast, and dominant canvas!
   - `tools/jenevelle-v4-browser-qa/run-cdp-trace.mjs` (callable by `N01` for `SWB4-064`!):
     - Captures real Chromium/Brave CDP traces (`1280x720` desktop + throttled `390x844` mobile) covering cold navigation, FCP, LCP, progressive startup marks, worker GLB decode simulation, 60 playback frames, 5 keyframe seeks, clip switch, VirtualList scroll, and tab switches; reports exact p50/p95/p99, long-task count (>50ms), lab interaction latency (explicitly distinguished from field INP), browser version, OS, CPU, viewport, backend, and revision SHA-256 into `target/visual-qa/cdp-trace.json`.
   - Run `impeccable detect --json` on the browser shell surfaces and record findings cleanly.
3. **`target/visual-qa/receipt.json`** & **`libs/jenevelle/v4_browser/receipt.json`** (L0 empirical, exact verdicts, raw commands, SHA-256 digests of PNG panels + CDP trace + matrix results).
