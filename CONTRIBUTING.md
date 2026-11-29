# Contributing to Selûne (`CharlesHoskinson/selune`)

Thank you for contributing to **Selûne**, the reproducible, compiler-backed, content-addressed programming platform for MoonBit 1.0 RC1 agent fleets.

---

## 1. 60-Second Setup

Clone the repository and verify your local environment using the unified CLI:

```bash
export PATH="$HOME/.moon/bin:$HOME/.local/bin:$PATH"
export LC_ALL=C TZ=UTC

# 1. Inspect required & optional tools (moon, node, python3, bwrap, z3/cvc5, lean, quint)
./bin/selune doctor

# 2. Fetch or verify pinned vendor dependencies (tree-sitter-moonbit, parser, agent-guide)
./bin/selune setup-vendor --verify-only

# 3. Run the 60-second guided starter (multi-target moon test + moon prove)
./bin/selune hello

# 4. Validate the starter MARS 1.0 obligations directly (native MoonBit libs/mars)
./bin/selune mars check examples/hello-selune/obligations.mars --fresh
```

You can invoke every workflow through `./bin/selune`, `make <target>` (`make help`), or `just <recipe>` — all three share the same underlying scripts.

---

## 2. Repository Map

| Directory | Purpose |
|---|---|
| `bin/` | Unified ergonomic developer CLI (`bin/selune`) and top-level `Makefile` / `justfile` entrypoints |
| `design/` | Selûne Design Language v2 tokens (`tokens.json`, `tokens.css`), visual art plates, and architecture diagrams |
| `docs/` | Verified MoonBit 1.0 RC1 toolchain facts ([`TOOLCHAIN-FACTS.md`](docs/TOOLCHAIN-FACTS.md)), onboarding ([`DEVEX-ONBOARDING.md`](docs/DEVEX-ONBOARDING.md)), architecture ([`ARCHITECTURE-INFRASTRUCTURE.md`](docs/ARCHITECTURE-INFRASTRUCTURE.md)), MARS guide, and [`WIKI-LLM-WORKFLOW.md`](docs/WIKI-LLM-WORKFLOW.md) |
| `examples/` | Self-contained developer starters, beginning with the 60-second `examples/hello-selune/` bounded escrow example |
| `games/selunecraft/` | SelûneCraft HTML Website & Launcher (`index.html`, [`play.sh`](games/selunecraft/play.sh), `assets/selunecraft-{logo,icon}.png`, `verify_launcher.py`) wrapping the MoonBit 1.0 RC1 Wasm-GC / WebGL2 voxel engine |
| `libs/` | 21 core Selûne libraries (`toolchain`, `syntax`, `identity`, `facts`, `export`, `edit`, `evidence`, `cache`, `validate`, `runtime`, `queue`, `cells`, `sim`, `policy`, `context`, `knowledge` incl. `wiki.mbt`, `cli`, `mcp` incl. `agentic_wiki_*`, `telemetry`, `crypto_ffi`, `mars`) |
| `llm-wiki/` | Optional, fail-open Karpathy-style compiled knowledge base (`CLAUDE.md`, `raw/SOURCES.tsv`, `wiki/`, `sim/`, [`SIM.md`](llm-wiki/SIM.md), self-contained `tools/{lint,sim}.py`) |
| `mars-next/` | MARS 1.0 specification, Draft 2020-12 schemas, Lean 4 auditor (`MarsAudit.lean`), and worked examples (native MoonBit compiler lives in `libs/mars/`) |
| `mars-site/` | Interactive Three.js **Celestial Proof Orrery** ([`index.html`](mars-site/index.html), `js/`, `data/`, `verify_mars_site.py`) visualizing MARS 1.0 obligation graphs offline |
| `openspec/` | OpenSpec change proposals and EARS requirement deltas (`openspec/changes/*/specs/*/spec.md`) |
| `plugins/` | Agent skill (`moonbit-agentic-skill`), MCP client manifests (`mcp-plugin`), VS Code / LSP + SARIF plugin (`editor-ide-plugin`), and Wasm WIT component (`wasm-component-guest`) |
| `schemas/` | Canonical JSON Schema Draft 2020-12 definitions (`moonbit-source-facts.v1`, `moonbit-graph-manifest.v1`, `moonbit-context-pack.v1`, `moonbit-evidence.v1`, etc.) |
| `scripts/` | Environment health check (`doctor.sh`) and reproducible vendor checkout (`fetch-vendor.sh`) |
| `site/` | Dedicated static documentation website (`index.html`, `tools.html`, `architecture.html`, `verification.html`, `selunecraft.html`, playable `/play/`, headless Chromium verifier `verify_site.py`) |
| `spec/` | Quint 0.35.0 formal models (`commit_queue.qnt`, `cell_lifecycle.qnt`), Veil 2.0 / Lean 4.35.0 proofs (`*_proofs.lean`), and `SELUNE.mars` |
| `specifications/` | Normative human-readable specifications linked to `requirements.json` and `spec/SELUNE.mars` |
| `beta-app/` | Multi-package MoonBit beta-test application (`beta-app/ledgerflow`: 7 packages, external immutable `held_out_tests/`, design docs) |
| `benchmark/` | End-to-end beta verifier (`e2e_beta_verify.py`) and blinded paired A–G benchmark harness (`tasks.py`, `arms.py`, `stats.py`, `runner.py`) |

---

## 3. Common Contribution Workflows

### Adding or Modifying a MoonBit Library (`libs/<name>/`)
1. Follow MoonBit 1.0 RC1 manifest conventions: `moon.mod` at module root, `moon.pkg` per package (see `docs/TOOLCHAIN-FACTS.md`).
2. Keep every package warning-free and reproducible:
   ```bash
   (cd libs/<name> && moon check --frozen --deny-warn)
   (cd libs/<name> && moon test --frozen --deny-warn --target wasm)
   (cd libs/<name> && moon test --frozen --deny-warn --target native)
   (cd libs/<name> && moon test --frozen --deny-warn --target js)
   ```
3. If your package proves invariants with `moon prove`, set `proof_enabled = true` in `moon.pkg`, put predicates in `*_spec.mbtp`, and verify both the default prelude and `prelude_proof_machine_int` with zero timeouts:
   ```bash
   (cd libs/<name> && moon prove)
   MOON_PROVE_PRELUDE_OVERRIDE="$HOME/.moon/lib/prelude_proof_machine_int" \
     moon prove --directory libs/<name>
   ```
4. Never weaken or delete existing tests, proof contracts, or `held_out_tests/` to make a check pass. Any intentional change to protected specs requires an explicit reviewer-signed policy token.

### Adding a Semantic Edit or Test
- Prefer whitebox tests (`*_wbtest.mbt`) for internal invariants and blackbox tests (`*_test.mbt`) for public API contracts.
- Keep `beta-app/ledgerflow/held_out_tests/` strictly outside context packs and fact indexes (verified automatically by `benchmark/e2e_beta_verify.py`).
- Test structured edits and concurrent semantic replay through `libs/edit/tools/edit_engine.py` rather than ad-hoc text patching.

### Adding a MARS 1.0 Obligation
1. Declare typed obligations in valid `mars 1.0` syntax (see `examples/hello-selune/obligations.mars` for a minimal template, or `mars-next/examples/` for Quint + Lean proof bindings).
2. Avoid vacuous (`True`) conclusions or imperative prose inside non-`open` `THE ... SHALL PROVE` statements.
3. Validate freshly with the native MoonBit MARS 1.0 compiler (`./bin/selune mars`):
   ```bash
   ./bin/selune mars check path/to/obligations.mars --fresh
   ```
4. When updating top-level requirements (`requirements.json`, `specifications/`, `openspec/`), keep `spec/SELUNE.mars` synchronized and run DrWatt + EARS lint before opening a PR.

### Maintaining the Compiled Knowledge Base (`llm-wiki/` & SIM)
Selûne ships an optional, fail-open Karpathy-style `llm-wiki/` and Self-Improvement Memory (`llm-wiki/sim/`), documented in [`docs/WIKI-LLM-WORKFLOW.md`](docs/WIKI-LLM-WORKFLOW.md). Primary code, specs, and receipts always take precedence over wiki prose, and `llm-wiki/` has zero commit-path dependency.

1. **Read SIM before workflow edits**: Check [`llm-wiki/SIM.md`](llm-wiki/SIM.md) before modifying manifests, proof bounds, design tokens, or metric reporting so prior root causes are never repeated.
2. **Navigate index-first**: Query compiled architecture pages via `./bin/selune wiki query "<terms>"` or `llm-wiki/wiki/index.md` rather than scanning every raw doc.
3. **Log finished steps**: After completing a milestone, audit, or doc/spec change, append a chronological entry (`## [YYYY-MM-DD HH:MM] <op> | <title>`) to [`llm-wiki/wiki/log.md`](llm-wiki/wiki/log.md) and update affected pages using repo-relative paths only.
4. **Lint deterministically**: Verify 0 failures and 0 orphans with `./bin/selune wiki lint` (or `make wiki-lint`), `./bin/selune wiki index`, and `./bin/selune wiki sim`.

### Adding or Updating Documentation & Interactive Showcases (`site/`, `mars-site/`, `games/selunecraft/`, `docs/`)
1. Build styles strictly on Selûne Design Language v2 custom properties (`design/tokens.css` / `site/css/site.css`, supporting both `data-theme="midnight"` and `data-theme="vellum"`).
2. Add new libraries, CLI commands, MCP tools, or plugins to `site/data/catalog.js` so instant search and category filters stay accurate.
3. Maintain honest provenance badges: explicitly distinguish **`Measured Live`**, **`Sensitivity Model`**, and **`Not Measured Offline`** — never present modeled or offline estimates as measured production outcomes.
4. Launch and verify interactive surfaces offline:
   - Documentation site + playable `/play/`: `make verify-site` (`python3 site/verify_site.py`).
   - SelûneCraft HTML Website & Launcher: `./games/selunecraft/play.sh` (or `python3 games/selunecraft/verify_launcher.py`).
   - Interactive Three.js MARS 1.0 **Celestial Proof Orrery**: serve [`mars-site/index.html`](mars-site/index.html) locally or run `python3 mars-site/verify_mars_site.py`.

---

## 4. Local Pre-PR Verification Checklist

Run the checks relevant to your change before opening a pull request (on Linux hosts with `systemd-run`, heavy test/proof runs are automatically memory-capped via `./bin/selune`):

```bash
# Core MoonBit libraries (multi-target --frozen --deny-warn)
make test

# Starter project (moon test + moon prove)
./bin/selune hello

# Formal MoonBit SMT proofs (queue kernel + ledgerflow kernel)
./bin/selune prove

# End-to-end beta verification (5 stages, 8 fault injections, CLI, MCP, edit_engine, cells)
./bin/selune e2e

# Benchmark statistical unit tests
python3 -m unittest -v benchmark/test_benchmark.py

# Compiled llm-wiki + Self-Improvement Memory (0 failures, 0 orphans)
./bin/selune wiki lint      # or: make wiki-lint
./bin/selune wiki sim

# Documentation site + SelûneCraft launcher + MARS orrery headless Chromium checks
make verify-site
python3 games/selunecraft/verify_launcher.py
python3 mars-site/verify_mars_site.py

# MARS 1.0 checks (pure MoonBit libs/mars compiler)
./bin/selune mars check examples/hello-selune/obligations.mars --fresh
./bin/selune mars self-test
./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml
```

If you modified `requirements.json`, `openspec/`, `specifications/`, or `spec/SELUNE.mars`, also run DrWatt validation, strict EARS lint, and MARS coverage checks.

---

## 5. Licensing & Commit Hygiene

- **License**: All contributions to `CharlesHoskinson/selune` are licensed under the **Apache License, Version 2.0** ([`LICENSE`](LICENSE)). Third-party attribution notices live in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
- **Clean Commits**: Keep commits focused, reproducible, and descriptive. Do not commit local build caches (`_build/`, `.mooncakes/`, `.agentic/`, `__pycache__/`), temporary scratch directories, secrets, or AI tool authorship trailers (`Co-Authored-By:` for automated tools).
- **Determinism**: Pin `LC_ALL=C TZ=UTC` for reproducible artifact generation and verify that schema-governed JSON artifacts pass Draft 2020-12 validation cleanly.
