# MARS site

This folder holds a static, single-page site for MARS. The committed compiler on `master` (`28fdeb4c`, MoonBit 1.0 RC3 `v1.0.0-rc3+59b6157b9`) that produces its graphs is `mars1 1.1.0` (`./bin/selune mars --help` prints `mars1 — Native MoonBit MARS 1.0/1.1 CLI`; `--version` prints `mars1 1.1.0`) and accepts both `mars 1.0` and `mars 1.1` modules. Its centerpiece is the Celestial Proof Orrery: a Three.js view of two real MARS modules, `token_escrow` and `selune_commit_queue`. The three rings are the three assurance levels. Each body is a row of the resolved obligation graph, and its color shows the audited state of that row.

Choose **Trace a source** to read its exact sentence and digest. Select a covering row to inspect its proof and follow its graph relationships. **Inspect release gaps** lists the rows that still need work. For example, SEL-005 has a covering row, but that row, QueueImplementation, still needs a proof that the MoonBit code preserves the model's invariants.

Drag the graph to rotate it. Use the zoom buttons for a closer view and **Reset view** to return to the current framing. **Link to this view** puts the current module, question, source and selected row in the address bar. Opening that address restores the evidence selection. The simulator keeps statement edits local. Edit any source, including a statement with no covering row, to compare its new digest with the manifest and inspect exactly which rows go stale.

The walkthrough follows a requirement from the source statement through bounded search, model proof and implementation refinement. Its last chapter edits the statement and shows which binding becomes stale. The walkthrough and the inspector also work when the browser uses the static diagram.

The published examples use the inputs at [eb405a6](https://github.com/CharlesHoskinson/selune/tree/eb405a660df37ee5163e2cb84095f4db69eb0356/mars-next/examples). The structural graphs record source bindings before audit. The companion `*.audit.json` files contain the native compiler's `status --audit --json` output for those exact inputs. Both examples passed their checks and both report `release_ready: false`. The escrow audit lists three journal blockers. The queue audit lists one open implementation refinement. To reproduce the published results, run the current compiler against the pinned example checkout, including its manifest, proof files and Quint model.

The site has no build step and no external requests. Three.js and the fonts ship in `vendor/`.

## Run locally

Serve the site over HTTP, because the browser does not load ES modules from `file://`. With rsync and Node.js 22 or later installed, copy the folder into `site/` and start the documentation server from the repository root:

```bash
rsync -a --delete --exclude '_verify/' --exclude 'verify_mbt/' --exclude 'README.md' --exclude 'DESIGN-DIRECTION.md' --exclude 'AUDIT-VERDICT' --exclude 'OPUS-AUDIT-REPORT.md' mars-site/ site/mars-3d/
./bin/selune docs 8000
```

Open `http://127.0.0.1:8000/mars-3d/`. You need a browser with WebGL. Without WebGL, the page shows a static drawing of the orrery, and every other section still works.

## Publish on GitHub Pages

The Pages workflow publishes the repository's `site/` folder, and the `rsync` line above is the copy step. It leaves out the verifier and the design and audit notes, which stay in the repository. The site is then at `<pages-url>/mars-3d/`. All paths are relative, so the copy needs no edits. The footer link `../index.html` leads back to the Selûne documentation.

## Verify

`./bin/selune verify-mars-site` serves the folder on an ephemeral port, and its MoonBit verifier drives Chromium with WebGL through Playwright. The run fails on a console or page error, on a response of 400 or higher, on any request to another host, on horizontal overflow of more than one pixel at 1280, 768 or 375 px, on a blank canvas, or on a control or walkthrough step that does not respond. Run it from the repository root with MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`), Node.js, Playwright and Chromium installed.

```bash
./bin/selune verify-mars-site
```

## Layout

The page loads its data modules first, and the scene and the controls read from them. The graphs and audits under `data/source/` are the native compiler's output, `data/mars-data.js` is extracted from the graphs and the source manifests, and the page loads the audit receipts separately.

```
mars-site/
├── index.html            the page: hero and orrery, walkthrough, first check, assurance
│                         levels, grammar workbench, stale-source simulator, both modules
├── data/
│   ├── source/
│   │   ├── *.graph.json  ./bin/selune mars emit-graph output (libs/mars)
│   │   └── *.audit.json  status --audit --json output for the pinned inputs
│   ├── mars-data.js      rows, edges, sources and mutants, from the graphs and manifests
│   └── mars-story.js     walkthrough chapters and the nodes and sources each one focuses
├── js/
│   ├── mars-scene.js     the orrery: rings, bodies, filaments, camera, palette, stale pulse
│   ├── mars-audit.js     row closure and release blockers from the audit files
│   ├── mars-evidence.js  source traces, release gaps and graph relationships
│   ├── mars-permalink.js shareable evidence selections in the address bar
│   └── mars-ui.js        module switch, scope filter, inspector, grammar tabs, simulator, theme
├── css/
│   ├── tokens.css        Selûne Design Language v2: Astral Midnight and Celestial Vellum
│   └── mars-site.css     layout, components and responsive rules
├── verify_mbt/           the MoonBit verifier behind ./bin/selune verify-mars-site
└── DESIGN-DIRECTION.md   the contract between the data, the scene, the page and the controls
```


The `stale-source` simulator computes each statement digest in the browser with WebCrypto. The digest is `sha256-ears-utf8-v1:` followed by the lowercase hexadecimal SHA-256 of three parts: the ASCII text `drwatt:requirement-statement:v1`, one zero byte, and the UTF-8 statement. When you edit a statement, its digest changes, and every row that covers that statement becomes stale.

## Licenses

| Asset | License |
|---|---|
| `vendor/three.module.min.js` (Three.js r170) | MIT, © 2010–2024 Three.js Authors |
| `vendor/fonts/cinzel-*.woff2` | SIL Open Font License 1.1, `vendor/fonts/LICENSE-cinzel.txt` |
| `vendor/fonts/inter-*.woff2` | SIL Open Font License 1.1, `vendor/fonts/LICENSE-inter.txt` |
| `vendor/fonts/jetbrains-mono-*.woff2` | SIL Open Font License 1.1, `vendor/fonts/LICENSE-jetbrains-mono.txt` |
