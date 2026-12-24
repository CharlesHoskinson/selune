# MARS 1.0 / 1.1 Site: Design Direction

This is the binding contract for the four builders. Each builder writes only its own files and depends only on the interfaces in this document. A change to an interface happens here first.

> **RC3 & `mars1 1.1.0` alignment (`28fdeb4c`, `2026-12-23`):** The compiler in `libs/mars/` targets **MoonBit 1.0 RC3** (`v1.0.0-rc3+59b6157b9`) and ships committed `mars1 1.1.0` accepting both `mars 1.0` and `mars 1.1` modules (`34` tracked `.mars` files: `21` `mars 1.0`, `13` `mars 1.1`; `21/21` EARS reader conformance vectors on Linux x86-64). The interactive orrery graphs showcase the pinned `mars 1.0` example modules from `eb405a6` (audited with Lean 4.35.0), and `#hero-title` keeps the exact string `"Trace Requirements to Machine-Checked Proofs with MARS 1.0"` asserted by `verify_mbt/verifier.mbt`. The site verifier runs in native MoonBit (`verify_mbt/`, invoked via `./bin/selune verify-mars-site`) with zero Python dependency.

## 1. North star

**The Celestial Proof Orrery.** The page is a precision instrument: a brass-and-silver orrery whose rings are the three assurance levels of MARS 1.0 and whose bodies are the real rows of two real modules. The prose around it is a workbench: exact, quiet and copyable. Light comes from the data. Aquamarine means a discharged proof, amber means a typed obligation that is still owed, crimson means a broken binding. Nothing glows for decoration.

The one authored motion is the orrery itself: slow ring rotation, amber obligations that breathe, and the crimson staleness pulse that runs along a filament. Everything else on the page is still.

## 2. Locked facts (the only numbers the site may state)

Sources: `mars-next/SUMMARY.md`, `mars-next/README.md`, the two `obligations.mars` modules, `mars-next/spec/*`, `libs/mars/README.md`, and the graphs emitted by `./bin/selune mars emit-graph` (native MoonBit `libs/mars`), which are saved in `mars-site/data/source/{token_escrow,selune_commit_queue}.graph.json` (read-only).

| Fact | token_escrow (`TokenEscrow` 1.0.0) | selune_commit_queue (`SeluneQueue` 1.0.0) |
|---|---|---|
| Rows in the resolved graph | 12: `LeanRuntime`, `Numerals`, `JournalRuntime` (trust and constants), `Protocol` (quint), 8 requirements | 10: `LeanRuntime` (trust), `Queue` (quint), 8 requirements |
| Edges in the graph | 16 (`models`, `proof`, `trust`) | 22 (`models`, `proof`, `trust`, 1 `row`: `QueueImplementation` → `CombinedSafety`) |
| Source requirements covered / present | 10 / 10 (`ESC-001`…`ESC-010`) | 1 / 18 (only `SEL-005` concerns the merge queue) |
| Inductive model proofs (audited) | 4: `Conservation`, `NoOverdraft`, `DeliveryReceipt`, `CombinedSafety` | 7: `SafeRevision`, `ReadSetAtCommit`, `ClosureEvidence`, `AcceptedHistory`, `CancelledPublication`, `FiveInvariants`, `CombinedSafety` |
| Implementation proofs (audited) | 1: `Debit` (`amount - 1 < amount` for a funded `Nat` balance; `witness` and `drop` certificates) | 0 |
| Outstanding | 3 typed `OWED` journal obligations: `JournalMonotone`, `JournalReplay`, `JournalReorder` (status `signature`, role `gap`, owner "Journal maintainers") | 1 open refinement: `QueueImplementation` (status `open`, role `gap`, owner "Merge queue maintainers") |
| Quint search | `mode exhaustive`, witness `wit_settled`, 2 mutants ("Duplicated lock" violates `inv_conserved`, `inv_all`; "Missing receipt" violates `inv_receipted`, `inv_all`), 12 matrix cells | `mode simulation`, bounds `max-steps = 4, max-samples = 100, seed = 2`, witness `w_cancelled`, no mutants |
| `LeanRuntime` budget | 77 flags | 78 flags (adds `Int.tdiv`) |

Other locked facts:
- Kernel axioms of the native Veil proofs: `propext`, `Classical.choice`, `Quot.sound`. The `LeanRuntime` flags are compiler hooks (`extern`, `implemented_by`, `unsafe`) reached by the audit. They are not logical axioms. State both, side by side.
- The canonical compiler is the native MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`) implementation in `libs/mars` (committed CLI `mars1 1.1.0`, accepting `mars 1.0` and `mars 1.1`, invoked via `./bin/selune mars` or built directly with `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)`), with zero Python dependency. Pure library tests run across `wasm`, `native`, and `js`; built-in `mars1 self-test` checks Draft 2020-12 schemas and live negative mutations; `mars1 verify-checklist` runs all 10 checklist steps (`SUMMARY.md`).
- Statement digest: `sha256-ears-utf8-v1:` + lowercase hex SHA-256 of the ASCII `drwatt:requirement-statement:v1`, one zero byte, then the UTF-8 statement. Test vector: the `ESC-001` statement "The escrow model shall conserve one token across the sender, escrow and recipient accounts." hashes to `a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053`. This was checked.
- `stale-source` marks **every covering row** of the changed source, and only those rows. It does not mark rows that merely depend on them. Real output after editing `ESC-001`:

```json
{
  "ok": false,
  "diagnostics": [
    {
      "file": "mars-next/examples/token_escrow/obligations.mars",
      "line": 123,
      "col": 3,
      "code": "stale-source",
      "block": "Conservation",
      "severity": "error",
      "message": "Changed requirement ESC-001.",
      "hint": "Review the revised statement and bind its current statement_digest."
    }
  ]
}
```

  For the queue, the covering row of `SEL-005` is `QueueImplementation` (its `covers` line is line 181, col 3).
- First check, real output. The module is the `Inventory` example from `mars-next/README.md`:
  - `./bin/selune mars check inventory.mars` (or `libs/mars/_build/native/release/build/cmd/cmd.exe check inventory.mars`) prints `OK module=Inventory rows=1 diagnostics=0 stale_sources=0`. Build it with `moon build --frozen --target native --release --deny-warn cmd` in `libs/mars`.
  - `./bin/selune mars audit inventory.mars` prints `OWED NextCount marsRow_4e657874436f756e74 : ∀ (count : Nat), Ne count.succ count`.
  - `./bin/selune mars check inventory.mars --format json` prints `{"ok":true,"diagnostics":[]}`.
- Repository: `https://github.com/CharlesHoskinson/selune`. Spec link: `https://github.com/CharlesHoskinson/selune/blob/HEAD/mars-next/spec/MARS-1.0-SPEC.md`.

A number may appear on the page if it traces verbatim to one of the Section 2 source files (Ruling R-3: e.g., Lean 4.35.0 on the pinned `eb405a6` example audits, Lean 4.36.0 in `toolchain.lock`, Quint 0.35.0, MoonBit 1.0 RC3, and the flag-kind split 64/6/8). Invented or derived statistics stay off the page. Where the brief and these facts disagree, these facts win, because they come from the source files.

## 3. Ownership

| Builder | Owns (writes only these) |
|---|---|
| Director | `DESIGN-DIRECTION.md`, `README.md`, `DONE`, `css/tokens.css` (copy of `design/tokens.css`), `vendor/fonts/*`, `data/source/*` |
| opus-threejs-orrery | `js/mars-scene.js` |
| opus-content-data | `index.html`, `data/mars-data.js` |
| opus-css-craft | `css/mars-site.css` |
| opus-ux-verifier | `js/mars-ui.js`, `verify_mbt/` (replaced legacy Python verifier; invoked by `./bin/selune verify-mars-site`) |

Read-only for everyone: `vendor/three.module.min.js` (r170, MIT), `vendor/fonts/*` (OFL, licenses beside them), `css/tokens.css`, `data/source/*`. No file outside `mars-site/` is written. No network request leaves the page: no CDN, no web font service, no analytics.

## 4. Module graph and load order

```
index.html
  <link rel="stylesheet" href="css/tokens.css">
  <link rel="stylesheet" href="css/mars-site.css">
  <script> (inline, in <head>) theme bootstrap, see section 8 </script>
  <script type="module" src="js/mars-ui.js"></script>

js/mars-ui.js      imports  ../data/mars-data.js   (named exports, section 5)
                   imports  ./mars-scene.js        (named exports, section 6)
js/mars-scene.js   imports  ../vendor/three.module.min.js
```

All paths are relative. The site works from `mars-site/` and unchanged when copied to `site/mars-3d/` for GitHub Pages. No build step.

## 5. Data contract: `data/mars-data.js`

An ES module with no imports and no side effects. Every value is extracted from the sources in section 2.

```js
export const DATASET_ORDER = ["token_escrow", "selune_commit_queue"];
export const DATASETS = { token_escrow: Dataset, selune_commit_queue: Dataset };
export const STALE_DEMO = { token_escrow: StaleDemo, selune_commit_queue: StaleDemo };
export const DIGEST_PREFIX = "sha256-ears-utf8-v1:";
export const DIGEST_DOMAIN = "drwatt:requirement-statement:v1"; // then one 0x00 byte, then UTF-8 statement
export const LEAN_RUNTIME_HOOKS = { selune_commit_queue: string[], token_escrow: string[], queue_only: string[] }; // Ruling R-4: feeds #hook-catalog
```

```ts
Dataset = {
  key: "token_escrow" | "selune_commit_queue",
  module: "TokenEscrow" | "SeluneQueue", version: "1.0.0",
  path: "mars-next/examples/<key>/obligations.mars",
  module_sha256: string,                 // from graph rows[*].module_sha256
  label: string,                         // "Token escrow" | "Selûne commit queue"
  summary: { rows, edges, sources, sources_covered, model_proofs, impl_proofs, outstanding: number, outstanding_label: string },
  nodes: Node[], edges: Edge[], sources: Source[], mutants: Mutant[],
}
Node = {
  id: string,                            // row id, unique in the dataset
  kind: "requirement" | "quint" | "trust" | "constants",
  level: 0 | 1 | 2 | 3,                  // 0 = trust hub, 1 = quint row, 2 = scope model, 3 = scope implementation
  state: "discharged" | "owed" | "open" | "evidence" | "recorded",
                                         // audited result (SUMMARY.md); quint row = "evidence"; trust/constants = "recorded"
  status: string,                        // declared status in the module: stubbed | signature | open | recorded
  scope: "model" | "implementation" | null,
  priority: "MUST" | null,
  proof: string | null,                  // e.g. "veil token_escrow.inv_conserved_holds from quint Protocol invariant inv_conserved"
  the: string | null,                    // the THE clause, verbatim
  covers: string[],                      // source labels, e.g. ["ESC-001","ESC-006"]
  row_hash: string,                      // graph rows[*].hash
  owner: string | null, note: string | null,
  detail: string | null,                 // quint: mode, witness, checks; trust: flag count; Debit: witness + drop
}
Edge   = { from: string, to: string, kind: "models" | "proof" | "trust" | "row" | "uses" | "covers" }
          // graph edges verbatim, plus one "covers" edge per (source label -> row id)
Source = { uid, label, statement, digest, covered_by: string[] }   // all sources, covered or not
Mutant = { name, file, expect: string[], parent: string }          // parent = quint row id
StaleDemo = {
  source_label: "ESC-001" | "SEL-005", statement: string, digest: string,
  rows: string[],                        // covering rows: ["Conservation"] | ["QueueImplementation"]
  line: number, col: number, block: string,
  message: string, hint: string,         // exact strings from section 2
}
```

## 6. Scene contract: `js/mars-scene.js`

```js
export function isWebGLAvailable(): boolean
export function createOrrery({ canvas, host, theme, reducedMotion }): Orrery | null  // null when WebGL2/1 fails
Orrery = {
  setDataset(dataset: Dataset): void,          // rebuilds bodies and filaments with a 600 ms cross-fade (instant if reduced motion)
  setTheme(theme: "midnight" | "vellum"): void,
  setScope(scope: "all" | 1 | 2 | 3): void,    // dims the other levels to 15 % and frames the level
  selectNode(id: string | null): void,          // highlights the node and its incident filaments
  setStale(rowIds: string[], sourceLabel: string): void,  // crimson pulse from the source to each covering row
  clearStale(): void,
  setView(name: ViewName): void,               // eased camera move, 900 ms, exponential ease-out
  setScrollProgress(p: number): void,          // 0..1 across the hero, dollies hero -> "top"
  on(event: "hover" | "select" | "ready", cb: (detail) => void): void,
          // hover/select detail: { id: string | null }; ready detail: { renderer: string }
  dispose(): void,
}
```

The scene never touches the DOM outside `canvas` and `host`. It sizes itself from `host` with a `ResizeObserver`, caps the device pixel ratio at 2, pauses its render loop when `host` leaves the viewport or the tab is hidden, and releases every geometry, material and the renderer in `dispose()`. A click on a body emits `select`. A click on empty space emits `select` with `id: null`.

### Geometry

| Element | Geometry | Color (midnight / vellum) |
|---|---|---|
| Level 1 ring: Bounded search, simulation and mutant matrix | torus, radius 6.0, tilt +18° on X, brushed silver with amber engraved ticks | silver `#DCE7F5` + amber `#FBBF24` / `#475569` + `#B45309` |
| Level 2 ring: Quint IR and Veil/Lean 4 inductive model proofs | torus, radius 4.0, tilt +12° on X, +8° on Z (Ruling R-1: avoids edge-on collapse from the hero camera elevation) | silverfire `#38BDF8` / `#0369A1` |
| Level 3 core: implementation refinement and typed obligations | torus, radius 2.2, tilt +6° on X | amethyst `#A78BFA` + silver / `#6D28D9` + `#475569` |
| Trust hub (level 0) | small polished sphere on the axis; trust rows are bearings around it | silver / `#475569` |
| Source halo | thin flat ring of points, radius 8.2, one point per source | amethyst `#A78BFA` / `#6D28D9`; uncovered sources at 30 % opacity |
| Mutants | small satellites orbiting their quint body | umbra `#F43F5E` / `#BE123C` |

Bodies sit on their ring, evenly spaced, in dataset order. Body color follows `state`: discharged = moonglow `#38E8C6` / `#0F766E`; owed = amber, breathing (opacity and emissive 0.55↔1.0, 2.4 s); open = amber, wireframe shell, breathing; evidence = silverfire; recorded = silver. Stale rows = umbra `#F43F5E` / `#BE123C`, and that overrides everything else. Filaments are thin lines colored by edge kind: covers = amethyst, models/proof = silverfire, trust = silver at 35 %, row/uses = moonglow. A selected node raises its incident filaments to full opacity and dims the rest to 12 %.

Clear color: midnight `#070B16` with a radial falloff to `#0D1528`; vellum `#F6F8FC`. There is no bloom pass and no post-processing. Emissive glow is a soft additive sprite behind bright bodies.

### Camera presets (`ViewName`)

| Name | Position | Target | FOV |
|---|---|---|---|
| `hero` | direction (0, 3.4, 14.5), scaled to fit halo r=8.2 with 8 % margin (Ruling R-2) | (0, 0, 0) | 38 |
| `level1` | (7.2, 4.2, 9.6) | (2.0, 0, 0) | 38 |
| `level2` | (0, 6.8, 9.0) | (0, 0, 0) | 36 |
| `level3` | (0, 2.4, 6.2) | (0, 0, 0) | 34 |
| `top` | direction (0, 16.5, 0.01), scaled to fit halo r=8.2 with 8 % margin (Ruling R-2) | (0, 0, 0) | 40 |
| `stale` | fits the owning ring's bounding sphere with a 15 % margin, holds owning-ring spin, fades other rings to 35 % (Ruling R-2) | the owning ring / stale row | 34 |

Mouse parallax: up to ±0.35 units on X and Y, eased. Hero composition on a 1280×800 desktop: the rings sit right of center and the text column sits left. At widths under 768 px, the stage stacks below the hero text at `aspect-ratio: 4 / 3` and parallax is off.

### Reduced motion and fallback

With `prefers-reduced-motion: reduce`, render on demand only. Rings do not rotate, obligations do not breathe (they show a static halo), camera moves are instant, and the stale pulse is replaced by an instant color change. Without WebGL, `createOrrery` returns `null` and the UI shows `#orrery-fallback`.

## 7. DOM contract: `index.html`

IDs are unique and stable. The UI and the verifier select only by these IDs and the `data-*` hooks.

| Region | IDs and hooks |
|---|---|
| Header | `#site-header`, `#site-nav` (anchor links to the sections), `#theme-toggle` (button, `aria-pressed`, label "Switch to Vellum" / "Switch to Midnight") |
| Hero | `#hero`, `#hero-title`, `#hero-lead`, CTAs `#cta-walkthrough` (href `#story`), `#cta-explore` (href `#orrery`), `#cta-spec` (spec URL) |
| Orrery stage | `#orrery` (section), `#orrery-stage` (host), `#orrery-canvas` (canvas, `aria-hidden="true"`), `#orrery-fallback` (hidden by default; inline SVG of the three rings and a note), `#orrery-status` (`aria-live="polite"`) |
| Controls | `#dataset-switch` (`role="radiogroup"`) with `button.seg-btn[data-dataset="token_escrow"|"selune_commit_queue"]` (`role="radio"`, `aria-checked`); `#scope-filter` with `button.seg-btn[data-scope="all"|"1"|"2"|"3"]` (`aria-pressed`); `#btn-stale-sim`, `#btn-stale-reset` |
| Summary | `#dataset-summary` (`dl`; the UI fills `dd[data-stat="rows|edges|sources|model_proofs|impl_proofs|outstanding"]`) |
| Inspector | `#inspector` (`aside`, `aria-live="polite"`), `#insp-empty`, `#insp-body` (hidden until a selection), `dd` elements `#insp-id`, `#insp-kind`, `#insp-state`, `#insp-status`, `#insp-scope`, `#insp-priority`, `#insp-proof`, `#insp-covers`, `#insp-hash` |
| Node list | `#node-list` (`ul`). The UI renders `li > button.node-item[data-node-id]` with a `.state-dot` and the id. This is the keyboard and screen-reader path to every body. |
| Story | `#story` (five steps for one requirement: EARS prose, Quint model, Veil/Lean proof, MARS obligation graph, typed `OWED` refinement) |
| First check | `#first-check`, and inside it `#standalone` (MARS 1.0 without Selûne) |
| Scope and trust | `#scope`, `button.level-select[data-level="1"|"2"|"3"]` (drives the orrery), `#trust-axioms` (logical axioms beside the runtime hook catalog), `details#hook-catalog` (all 78 `LeanRuntime` flags of the queue module, with a note on the escrow module's 77) |
| Grammar | `#grammar`, `#grammar-tabs` (`role="tablist"`), `button.grammar-tab[data-tab="module"|"quint"|"nonvacuity"|"ears"|"openspec"|"trust"]` (`role="tab"`, `aria-controls="panel-<tab>"`), `div.grammar-panel#panel-<tab>` (`role="tabpanel"`) |
| Simulator | `#simulator`, `#sim-dataset` (shows which source is edited), `textarea#sim-statement`, `#sim-run`, `#sim-reset`, `#sim-digest-pinned`, `#sim-digest-current`, `pre#sim-diagnostic > code`, `#sim-status` (`aria-live="polite"`) |
| Cases | `#cases`, `#implementations` |
| Footer | `#site-footer` (links: GitHub source, spec, grammar, Selûne docs `../index.html`) |
| Utilities | `#announcer` (`aria-live="polite"`, `.visually-hidden`); an SVG sprite at the top of `body` with `<symbol>` ids `i-copy`, `i-check`, `i-sun`, `i-moon`, `i-github`, `i-arrow-right`, `i-play`, `i-reset`, `i-alert`, `i-orbit`, `i-layers`, `i-chevron` (16×16 viewBox, `stroke="currentColor"`, `stroke-width="1.5"`, `fill="none"`, round caps and joins) |
| Code | `div.code-block > button.copy-btn[data-copy-target="<pre id>"]` + `pre#<id> > code`. Each copy button holds `<svg class="icon"><use href="#i-copy"/></svg>` and a text label "Copy". |

Section order: header, hero with the orrery, story, first check (with standalone), scope and trust, grammar, simulator, cases and implementations, footer. Each section has an `h2`. No text sits above a heading.

## 8. Theme

- `<html data-theme="midnight">` is the default. The other value is `vellum`. Both theme blocks come from `css/tokens.css`.
- The inline head script reads `localStorage["mars-theme"]` inside `try/catch` and sets `data-theme` before first paint.
- `#theme-toggle` flips the attribute, writes the key, updates `aria-pressed` and the label, and calls `orrery.setTheme()`.

## 9. CSS class hooks: `css/mars-site.css`

`.wrap` (max-width 1200px, 24px gutters, 16px under 480px), `.prose` (max 70ch), `.section`, `.btn`, `.btn-primary`, `.btn-ghost`, `.seg` and `.seg-btn` (segmented control; `[aria-pressed="true"]` and `[aria-checked="true"]` are the selected states), `.icon` (16×16, `currentColor`), `.code-block`, `.copy-btn` (`.is-copied` state), `.state-dot` with `.state-discharged|owed|open|evidence|recorded|stale`, `.data-table` (tabular numbers), `.steps` (the story `ol`), `.level-select`, `.diagnostic` (JSON block; `.is-error` state), `.visually-hidden`, `.is-active`, `.is-stale`.

Fonts are self-hosted in `vendor/fonts/` with `font-display: swap`: Cinzel 500/600 (display, headings only), Inter 400/500/600 (text), JetBrains Mono 400/500 (code, hashes and data only).

Rules:
- The header is sticky and opaque, with no backdrop blur.
- Each container declares one elevation: a border or a shadow, never both.
- No card sits inside a card. No eyebrow or kicker text sits above a heading. No gradient text. No emoji. Icons are the SVG sprite only.
- Use `font-variant-numeric: tabular-nums` on data and stats. Theme `::selection`, `:focus-visible` (2px outline, offset 2px), the scrollbars and the caret.
- Add a `prefers-reduced-motion` block. Body text meets ≥ 4.5:1 contrast in both themes; inputs and outlines meet ≥ 3:1.
- Breakpoints: 1280, 768 and 375. There is no horizontal overflow at 375.

## 10. Copy rules

- The voice is the system's own, in the present tense. It states what MARS does. It never mentions how the site or the language was made: no journey, no sprint, no agent, no reviewer, no "we built".
- No hype words and no status chips. Claims come only from section 2. A missing feature gets one plain line, or nothing.
- The hero headline is exactly "Trace Requirements to Machine-Checked Proofs with MARS 1.0". The lead is two sentences.
- Use the level names everywhere: **Level 1: Bounded search** (evidence only, never discharges an obligation), **Level 2: Model proof** (Veil/Lean 4 proves the invariant for every reachable state of the pinned Quint model, and trusts the Quint→Veil embedding), **Level 3: Implementation refinement** (a separate Lean obligation about the implementation; in the examples, one arithmetic lemma is proved and the journal obligations remain typed `OWED`).
- Commands are portable. Use `./bin/selune mars …` and the native `mars1` binary (`libs/mars/_build/native/release/build/cmd/cmd.exe`). Never use host wrappers (`capped`, `systemd-run`, `agent-env.sh`).
- Every MARS snippet must parse under `mars-next/spec/GRAMMAR.ebnf`. Snippets that are lifted from the two modules or from the spec are preferred to invented ones.

## 11. Verification gate

`./bin/selune verify-mars-site` (implemented in MoonBit under `verify_mbt/`, zero Python) serves `mars-site/` on an ephemeral port, drives headless Chromium with WebGL through Playwright, and fails on any of these:
- a console error, a page error, a request with status ≥ 400, or any request to a host other than the local server
- horizontal overflow (> 1 px) at 1280×800, 768×1024, or 375×812
- a blank canvas (pixel variance below the threshold) or missing Midnight→Vellum clear-color luminance shift
- a broken control: dataset switch, scope filter, node select (in both directions), the stale simulator (a real WebCrypto digest independently checked against pure MoonBit SHA-256), walkthrough chapters, grammar tabs, copy feedback, or the theme toggle (with persistence and a scene clear-color change)

Canvas screenshots are decoded in memory with zero temporary screenshot files written to disk.
