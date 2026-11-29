# MARS 1.0 site

This folder holds a static, single-page site for MARS 1.0. Its centerpiece is the Celestial Proof Orrery: a Three.js view of two real MARS modules, `token_escrow` and `selune_commit_queue`. The three rings are the three assurance levels. Each body is a row of the resolved obligation graph, and its color shows the audited state of that row.

Choose **Trace a source** to read its exact sentence and digest. Select a covering row to inspect its proof and follow its graph relationships. **Inspect release gaps** lists the rows that still need work. For example, SEL-005 has a covering row, but that row, QueueImplementation, still needs a proof that the MoonBit code preserves the model's invariants.

Drag the graph to rotate it. Use the zoom buttons for a closer view and **Reset view** to return to the current framing. **Link to this view** puts the current module, question, source and selected row in the address bar. Opening that address restores the evidence selection. The simulator keeps statement edits local. Edit any source, including a statement with no covering row, to compare its new digest with the manifest and inspect exactly which rows go stale.

The walkthrough follows a requirement from the source statement through bounded search, model proof and implementation refinement. Its last chapter edits the statement and shows which binding becomes stale. The walkthrough and the inspector also work when the browser uses the static diagram.

The published examples use the inputs at [eb405a6](https://github.com/CharlesHoskinson/selune/tree/eb405a660df37ee5163e2cb84095f4db69eb0356/mars-next/examples). The structural graphs record source bindings before audit. The companion `*.audit.json` files contain the native compiler's `status --audit --json` output for those exact inputs. Both examples passed their checks and both report `release_ready: false`. The escrow audit lists three journal blockers. The queue audit lists one open implementation refinement. To reproduce the published results, run the current compiler against the pinned example checkout, including its manifest, proof files and Quint model.

The site has no build step and no external requests. Three.js and the fonts ship in `vendor/`.

## Run locally

Serve the folder over HTTP. The browser does not load ES modules from `file://`.

```bash
python3 -m http.server 8000 --bind 127.0.0.1 --directory mars-site
```

Open `http://127.0.0.1:8000/`. You need a browser with WebGL. Without WebGL, the page shows a static drawing of the orrery, and every other section still works.

## Publish on GitHub Pages

The Pages workflow publishes the repository's `site/` folder. Copy this folder into it:

```bash
rsync -a --delete --exclude '_verify/' mars-site/ site/mars-3d/
```

The site is then at `<pages-url>/mars-3d/`. All paths are relative, so the copy needs no edits. The footer link `../index.html` leads back to the Selûne documentation.

## Verify

`./bin/selune verify-mars-site` serves the folder on an ephemeral port. The MoonBit verifier drives Chromium with WebGL through Playwright. It fails on any of these:

- a console error or a page error
- a request with status 400 or higher, or any request to another host
- horizontal overflow at 1280, 768 or 375 px wide
- a blank canvas
- a broken control or walkthrough step

Run it from the repository root with MoonBit, Node.js, Playwright and Chromium installed.

```bash
./bin/selune verify-mars-site
```

## Layout

| Path | Contents |
|---|---|
| `index.html` | The page: hero and orrery, a five-step walkthrough of one requirement, the first check, the assurance levels and trust model, the grammar workbench, the `stale-source` simulator and the two modules |
| `data/mars-data.js` | The rows, edges, sources and mutants of both modules, and the `stale-source` demo strings |
| `data/mars-story.js` | Walkthrough chapters and the graph nodes and sources they focus |
| `data/source/*.graph.json` | The graphs from `./bin/selune mars emit-graph` (native MoonBit `libs/mars`). The data module is extracted from these files. |
| `js/mars-scene.js` | The orrery: rings, bodies, filaments, camera views, the theme palette and the staleness pulse |
| `js/mars-audit.js`, `data/source/*.audit.json` | Pinned audit outputs, row closure and release blockers |
| `js/mars-evidence.js`, `js/mars-permalink.js` | Source traces, release gaps, graph relationships and shareable evidence selections |
| `js/mars-ui.js` | The controls: module switch, scope filter, inspector and node list, grammar tabs, copy buttons, simulator and theme toggle |
| `css/tokens.css` | Selûne Design Language v2 tokens: Astral Midnight (dark) and Celestial Vellum (light) |
| `css/mars-site.css` | Layout, components and the responsive rules |
| `DESIGN-DIRECTION.md` | The contract between the data, the scene, the page and the controls |

The `stale-source` simulator computes each statement digest in the browser with WebCrypto. The digest is `sha256-ears-utf8-v1:` followed by the lowercase hexadecimal SHA-256 of three parts: the ASCII text `drwatt:requirement-statement:v1`, one zero byte, and the UTF-8 statement. When you edit a statement, its digest changes, and every row that covers that statement becomes stale.

## Licenses

| Asset | License |
|---|---|
| `vendor/three.module.min.js` (Three.js r170) | MIT, © 2010–2024 Three.js Authors |
| `vendor/fonts/cinzel-*.woff2` | SIL Open Font License 1.1, `vendor/fonts/LICENSE-cinzel.txt` |
| `vendor/fonts/inter-*.woff2` | SIL Open Font License 1.1, `vendor/fonts/LICENSE-inter.txt` |
| `vendor/fonts/jetbrains-mono-*.woff2` | SIL Open Font License 1.1, `vendor/fonts/LICENSE-jetbrains-mono.txt` |
