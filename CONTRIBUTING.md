# Contributing to Selûne (`CharlesHoskinson/selune`)

Start with [the contributor checklist](docs/ISSUE-WORKFLOWS.md) and `./bin/selune checklist origin/master`. The [Containerfile](Containerfile) provides tier1 and tier2 build targets.

Thank you for contributing to **Selûne**, the reproducible, compiler-backed, content-addressed programming platform for MoonBit 1.0 RC3 (`v1.0.0-rc3+59b6157b9`) agent fleets.

---

## 1. 60-Second Setup

Clone the repository and install or verify the pinned MoonBit 1.0 RC3 toolchain from [`toolchain.lock`](toolchain.lock) (`moonc v1.0.0-rc3+59b6157b9`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 lock-set digest `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`):

```bash
# Optional on Linux x86-64 / AArch64: install locked RC3 MoonBit (and optional z3, cvc5, clang) into a private prefix
prefix="$HOME/.local/selune-rc3"
scripts/install-locked-tools.sh "$prefix" moonbit
export MOON_HOME="$prefix/moon"
export PATH="$MOON_HOME/bin:$prefix/bin:$HOME/.local/bin:$PATH"
# If RC3 is already installed in ~/.moon/bin, use: export PATH="$HOME/.moon/bin:$HOME/.local/bin:$PATH"
export LC_ALL=C TZ=UTC

# 1. Inspect required & optional tools (moon, git, node, sqlite3, bwrap, z3/cvc5, lean, quint)
./bin/selune doctor

# 2. Fetch or verify pinned vendor dependencies (tree-sitter-moonbit, parser, agent-guide)
./bin/selune setup-vendor --verify-only

# 3. Run the 60-second guided starter (multi-target moon test + moon prove)
./bin/selune hello

# 4. Validate the starter MARS obligations directly (native MoonBit mars1 1.1.0; accepts mars 1.0 and mars 1.1)
./bin/selune mars check examples/hello-selune/obligations.mars --fresh
```

You can invoke every workflow through `./bin/selune`, `make <target>` (`make help`), or `just <recipe>` — all three share the same underlying scripts.

On macOS, cells, the `bwrap` sandbox and capped proof runs need Linux: [`docs/MACOS.md`](docs/MACOS.md) runs them in an Apple `container` VM (`scripts/selune-macos.sh`).

---

## 2. Repository Map

| Directory | Purpose |
|---|---|
| `bin/` | Unified ergonomic developer CLI (`bin/selune`) and top-level `Makefile` / `justfile` entrypoints |
| `design/` | Selûne Design Language v2 tokens (`tokens.json`, `tokens.css`), visual art plates, and architecture diagrams |
| `docs/` | Recorded MoonBit 1.0 RC3 toolchain facts ([`TOOLCHAIN-FACTS.md`](docs/TOOLCHAIN-FACTS.md)), onboarding ([`DEVEX-ONBOARDING.md`](docs/DEVEX-ONBOARDING.md)), architecture ([`ARCHITECTURE-INFRASTRUCTURE.md`](docs/ARCHITECTURE-INFRASTRUCTURE.md)), MARS guide ([`MARS.md`](docs/MARS.md)), and [`WIKI-LLM-WORKFLOW.md`](docs/WIKI-LLM-WORKFLOW.md) |
| `examples/` | Self-contained developer starters, beginning with the 60-second `examples/hello-selune/` bounded escrow example |
| `adapters/` | Native custom adapters for **Grok**, **Codex**, **Claude Code**, **Muse CLI**, and **Antigravity (`agy`)** with installers and shared `scripts/selune-guard-held-out.sh` hook |
| `games/selunecraft/` | SelûneCraft browser client, [launcher](games/selunecraft/play.sh), [web verifier](scripts/verify-web-v3.mjs) and [browser tests](games/selunecraft/tests/run_selunecraftqa.mjs) |
| `libs/` | `52` directories at `28fdeb4c`: `51` MoonBit `moon.mod` modules plus native `libs/crypto_jasmin` (`84` tracked `moon.mod` modules and `238` tracked `.mbti` files repo-wide), covering core platform (`toolchain`, `syntax`, `identity`, `facts`, `export`, `edit`, `evidence`, `cache`, `validate`, `runtime`, `queue`, `cells`, `ramdisk`, `dbos`, `sim`, `policy`, `context`, `knowledge`, `adapter`, `cli`, `mcp`, `telemetry`, `warden`, `coordinator`, `mars`, `formal_bridge`, `protocol_vocab`), cryptography & Silverfire (`crypto_*`, `silverfire_*`), Cardano (`cardano_cek`, `cardano_ledger`), and `jenevelle` |
| `skills/` | `10` core skills under `skills/*/SKILL.md` (`bootstrap`, `coordinator`, `crypto-assurance`, `halmos`, `humanizer`, `mars-drafting`, `moonbit`, `selunecraftqa`, `spec`, `warden`) indexed in [`skills/MANIFEST.json`](skills/MANIFEST.json) and [`skills/README.md`](skills/README.md), plus `3` platform/plugin skills (`13` first-party tracked skills). [`skills/bootstrap/SKILL.md`](skills/bootstrap/SKILL.md) sets up a multi-cell RC3 workspace in one call |
| `llm-wiki/` | Optional, fail-open Karpathy-style compiled knowledge base (`CLAUDE.md`, `raw/SOURCES.tsv`, `wiki/`, `sim/`, [`SIM.md`](llm-wiki/SIM.md), pure-MoonBit `tools/wiki-tool` / `tools/mbt/`) |
| `mars-next/` | MARS 1.0/1.1 specifications, Draft 2020-12 schemas, Lean 4 auditor (`MarsAudit.lean`), and worked examples (native MoonBit `mars1 1.1.0` compiler lives in `libs/mars/`) |
| `mars-site/` | Interactive Three.js **Celestial Proof Orrery** ([`index.html`](mars-site/index.html), `js/`, `data/`, pure-MoonBit JS verifier `verify_mbt/`) visualizing MARS obligation graphs offline |
| `openspec/` | OpenSpec change proposals and EARS requirement deltas (`openspec/changes/*/specs/*/spec.md`) |
| `plugins/` | Language Plugin Adapters (`language-adapters/`), Library Plugin Adapters (`library-adapters/`), Agent skill, MCP manifests, VS Code/LSP + pure-MoonBit SARIF plugin (`editor-ide-plugin/sarif_mbt/`), and Wasm WIT component |
| `schemas/` | Canonical JSON Schema Draft 2020-12 definitions and pure-MoonBit validator/OGS generator (`schemas/mbt/`) |
| `scripts/` | Locked-tool installer (`install-locked-tools.sh`), update program (`selune-update.sh`), environment health check (`doctor.sh`), fork bootstrapper (`selune-init.sh`), held-out guard hook (`selune-guard-held-out.sh`), and vendor checkout (`fetch-vendor.sh`) |
| `site/` | Dedicated static documentation website (`index.html`, `tools.html`, `architecture.html`, `verification.html`, `selunecraft-launcher.html`, playable `/play/`, pure-MoonBit JS verifier `verify_mbt/`) |
| `spec/` | Quint 0.35.0 formal models (`commit_queue.qnt`, `cell_lifecycle.qnt`), Veil 2.0 / Lean 4.36.0 proofs (`*_proofs.lean`, `lakefile.toml`), and `SELUNE.mars` |
| `specifications/` | Normative human-readable specifications linked to `requirements.json` and `spec/SELUNE.mars` |
| `beta-app/` | Multi-package MoonBit beta-test application (`beta-app/ledgerflow`: 7 packages, external immutable `held_out_tests/`, design docs) |
| `benchmark/` | Pure-MoonBit 5-stage E2E verifier and blinded paired A–G benchmark harness (`benchmark/mbt/`) |

---

## 3. Common Contribution Workflows

### Adding or Modifying a MoonBit Library (`libs/<name>/`)
1. Follow MoonBit 1.0 RC3 manifest conventions: `moon.mod` at module root, `moon.pkg` per package (see `docs/TOOLCHAIN-FACTS.md`).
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
- Keep `beta-app/ledgerflow/held_out_tests/` and `games/selunecraft/held_out_tests/` strictly outside context packs and fact indexes (verified automatically by `./bin/selune e2e`).
- Test structured edits and concurrent semantic replay through pure-MoonBit `libs/edit/cmd/` (`./bin/selune agentic propose`) rather than ad-hoc text patching.

### Adding a MARS Obligation
1. Declare typed obligations in valid `mars 1.0` or `mars 1.1` syntax (`mars1 1.1.0` accepts both; source statuses are `open`, `claimed`, and `assumed`, with `proved` and `refuted` computed; see `examples/hello-selune/obligations.mars` for a minimal template, or `mars-next/examples/` for Quint + Lean proof bindings).
2. Avoid vacuous (`True`) conclusions or imperative prose inside non-`open` `THE ... SHALL PROVE` statements.
3. Validate freshly with the native MoonBit `mars1 1.1.0` compiler (`./bin/selune mars`):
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
   - Documentation site + playable `/play/`: `./bin/selune verify-site` (`make verify-site`).
   - Launch SelûneCraft with `./bin/selune play`. Run the web checks below from the repository root.
   - Interactive Three.js MARS **Celestial Proof Orrery**: serve [`mars-site/index.html`](mars-site/index.html) locally or run `./bin/selune verify-mars-site`.

---

## 4. Local Pre-PR Verification Checklist

Run the checks relevant to your change before opening a pull request (on Linux hosts with `systemd-run`, heavy test/proof runs are automatically memory-capped via `./bin/selune`):

```bash
# Core MoonBit libraries (multi-target --frozen --deny-warn)
make test

# Starter project (moon test + moon prove)
./bin/selune hello

# Formal MoonBit SMT proofs across all proof kernels
./bin/selune prove all

# End-to-end beta verification (5 stages, 8 fault injections, CLI, MCP, edit, cells)
./bin/selune e2e

# Pure-MoonBit benchmark statistical unit tests
(cd benchmark/mbt && moon test --frozen --deny-warn --target native src proofs cmd)

# Compiled llm-wiki + Self-Improvement Memory (0 failures, 0 orphans)
./bin/selune wiki lint      # or: make wiki-lint
./bin/selune wiki sim lint

# Warden, hygiene, and Halmos prose lint
./bin/selune warden gate
./bin/selune hygiene
./bin/selune halmos-lint --strict skills/README.md

# Documentation site, SelûneCraft JS and Wasm-GC, and MARS orrery
./bin/selune verify-site
node scripts/verify-web-v3.mjs --static --strict-clean
node scripts/verify-web-v3.mjs --live --frames 600 --flavor both --strict-clean
./bin/selune verify-mars-site

# Language & library adapter checks
./bin/selune adapter validate-dir plugins/language-adapters
./bin/selune adapter validate-dir plugins/library-adapters

# MARS checks (native MoonBit mars1 1.1.0 compiler; accepts mars 1.0 and mars 1.1)
./bin/selune mars check examples/hello-selune/obligations.mars --fresh
./bin/selune mars self-test
./bin/selune mars verify-checklist mars-next/examples/token_escrow/checklist.toml
```

If you modified `requirements.json`, `openspec/`, `specifications/`, or `spec/SELUNE.mars`, also run DrWatt validation, strict EARS lint, and MARS coverage checks.

---

## 5. Licensing & Commit Hygiene

- **License**: All contributions to `CharlesHoskinson/selune` are licensed under the **Apache License, Version 2.0** ([`LICENSE`](LICENSE)). Third-party attribution notices live in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
- **Zero-Python Platform Scope**: Zero Python files are tracked in the Selûne platform implementation and runtime (`libs/`, `bin/`, `scripts/`, `skills/`, `spec/`, `games/`, `beta-app/`, `benchmark/`, `mars-site/`, `site/`). Ten optional offline Blender `bpy` authoring scripts live in `tools/jenevelle-v4-blender/` under an explicit `WD-PY-001` exemption, and `plugins/language-adapters/` retains a Python language adapter.
- **Clean Commits**: Keep commits focused, reproducible, and descriptive. Do not commit local build caches (`_build/`, `.mooncakes/`, `.agentic/`, `__pycache__/`), temporary scratch directories, secrets, or AI tool authorship trailers (`Co-Authored-By:` for automated tools).
- **Determinism**: Pin `LC_ALL=C TZ=UTC` for reproducible artifact generation and verify that schema-governed JSON artifacts pass Draft 2020-12 validation cleanly.
