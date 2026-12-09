# Jenevelle v4 Capture & Motion Review Tool (`tools/jenevelle-v4-review/`)

Pure Node ESM CLI driving the compiled MoonBit `hoskinson/jenevelle/v4_review/js_export` ESM module (zero Python, zero external npm dependencies).

## Commands

### Generate deterministic evidence artifacts (`SWB4-122`, `SWB4-125`, `SWB4-126`)

```bash
node tools/jenevelle-v4-review/review-cli.mjs generate \
  --brief skills/jenevelle-v4/fixtures/shot-brief-01.json \
  --out-dir tools/jenevelle-v4-review/out \
  --target-dir /home/charl/.cache/ai-scratch/v4-build-worker-07
```

Emits:
- `contact-sheet-midnight.svg`, `contact-sheet-vellum.svg`
- `trail-overlay-midnight.svg`, `trail-overlay-vellum.svg`
- `metric-plots-midnight.svg`, `metric-plots-vellum.svg`
- `report-midnight.html`, `report-vellum.html` (scripts-disabled Read-mode semantic HTML, 72ch column, Selûne Midnight/Vellum `ref -> sys -> comp` tokens, 10-value SVG verdict badges)
- `review-bundle.json` and `surface-manifest.json` (SHA-256 digests + semantic audit results)

### Optional N10 browser capture hook

Pass `--browser-qa-hook tools/jenevelle-v4-browser-qa/run-case.mjs --invoke-browser-hook` to hand off the emitted `report-midnight.html` and `report-vellum.html` surfaces to N10's browser QA harness. When omitted or unavailable, the manifest records `"verdict": "unsupported"` honestly without faking browser execution.

### Verify individual requirements (`SWB4-121`..`SWB4-127`)

```bash
node tools/jenevelle-v4-review/review-cli.mjs verify SWB4-121
node tools/jenevelle-v4-review/review-cli.mjs verify all
```

Runs real positive acceptance fixtures and negative controls inside the compiled MoonBit JS module plus CLI-level SVG/HTML semantic audits.
