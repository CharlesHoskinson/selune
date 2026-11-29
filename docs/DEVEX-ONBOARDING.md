# Selûne Developer Onboarding & Progressive-Disclosure DevEx Guide

Welcome to **Selûne** (`CharlesHoskinson/selune`), a reproducible, compiler-backed agentic programming platform wrapping **MoonBit 1.0 RC1**.

A platform that spans 21 MoonBit libraries, a bubblewrap sandbox, a stateless MCP server, a formal-verification stack (`moon prove`, Quint, Veil 2.0, Lean 4), a MARS 1.0 obligation compiler, and a WebAssembly voxel demo can feel intimidating on a first `git clone` if every tool is presented as a day-one prerequisite. This guide solves that with a **3-Tier Progressive-Disclosure Onboarding Architecture** backed by a single self-diagnosing probe (`./scripts/doctor.sh` / `./bin/selune doctor`).

---

## 1. First-Time Developer Friction Audit

Auditing a fresh checkout of Selûne from the perspective of a first-time contributor surfaces eight concrete onboarding cliffs—and the exact DevEx countermeasures now in place:

| # | Onboarding Cliff | Observed Cause in Fresh Clone | Fix / Countermeasure |
|---|---|---|---|
| 1 | **12+ external tool sprawl** | `moon`, `python3`, `git`, `node`, `bwrap`, `sqlite3`, `clang`, `tree-sitter`, `z3`, `cvc5`, `quint`, `lean`, `veil`, `drwatt`, `graphify` look equally mandatory in flat checklists | Split strictly into **Tier 0** (2 tools: MoonBit + Python 3.11+), **Tier 1** (+ Git/Node/bwrap), and **Tier 2** (optional formal stack), enforced by `scripts/doctor.sh` |
| 2 | **21 libraries with scattered entry points** | Commands live across `libs/cli/bin/agentic`, `libs/mcp/bin/agentic-mcp.mjs`, `libs/cells/runner/cells_ctl.py`, `libs/toolchain/runner/moon_runner.py`, `libs/mars` (`mars1`), `games/selunecraft/play.sh` | Unified single entry point `./bin/selune` + matching `Makefile` & `justfile` recipes (`make help` / `./bin/selune --help`) |
| 3 | **MoonBit 1.0 RC1 manifest surprises** | Older MoonBit tutorials use `moon.mod.json` / `moon.pkg.json` (rejected in 1.0 RC1) and inline local `path` deps (replaced by per-module `moon.work`) | Documented concisely in [`docs/TOOLCHAIN-FACTS.md`](TOOLCHAIN-FACTS.md) and demonstrated in `examples/hello-selune/` |
| 4 | **Linux-only isolation assumptions** | `bwrap` namespaces, `systemd-run --user --scope` cgroup v2 caps, and btrfs `cp --reflink=auto` CoW `_build/` seeding do not exist natively on macOS (and vary in minimal containers) | `./bin/selune` and `scripts/doctor.sh` detect OS/WSL/systemd automatically: Tier 0 pure MoonBit & MARS run identically on Linux, macOS, and WSL2; Linux-only isolation degrades cleanly with explicit status instead of crashing |
| 5 | **Silent PATH shadowing** | Fresh shells omit `~/.moon/bin`, `~/.local/bin`, and `~/.elan/bin`; Linux distros ship `/usr/bin/node` (`26.12.0`) shadowing mise/nvm Node (`26.13.1`) | `scripts/doctor.sh` detects missing user bin paths and Node version mismatches, printing exact `export PATH=...` commands |
| 6 | **Empty `tools/vendor/` after clone** | `.gitignore` intentionally excludes third-party vendor repos (`tree-sitter-moonbit`, `parser`, `moonbit-agent-guide`) so the repo stays Apache-2.0 clean | Single-source-of-truth `./scripts/fetch-vendor.sh` reads commit pins straight from `toolchain.lock`, verifies clean remotes, and supports `--verify-only` |
| 7 | **No 60-second "Hello World"** | Jumping straight into `beta-app/ledgerflow` (7 packages) or `libs/queue` (36 tests + Git E2E) hides the core workflow behind multi-module scaffolding | Self-contained `examples/hello-selune/` runnable via `./bin/selune hello` in under 60 seconds |
| 8 | **Optional vs critical-path confusion** | Contributors assume Graphify, Neo4j, Lean 4, or DrWatt must be installed to run tests or open a PR | Explicit fail-open policy: **Tier 0 alone** compiles and tests every core MoonBit library and MARS 1.0; Tier 2 tools only activate formal proof gates |

---

## 2. Progressive-Disclosure 3-Tier Onboarding Architecture

```
Tier 0: 2-Minute Core              Tier 1: Local Agent Workflow         Tier 2: Formal Verification
─────────────────────────────      ──────────────────────────────       ──────────────────────────────
moon 1.0 RC1 + python3 >= 3.11     + git >= 2.38, node >= 22,           + z3 / cvc5 (moon prove)
                                     bwrap (Linux), sqlite3, clang      + quint 0.35 + veil 2.0 + lean 4.35
Unlocks:                                                                + drwatt / graphify (optional)
• examples/hello-selune/           Unlocks:
• all 21 libs/* moon check/test    • ./bin/selune agentic CLI           Unlocks:
• MARS 1.0 (native libs/mars)      • stateless MCP server (+ wiki RO)   • live moon prove obligations
• llm-wiki/ + SIM (`selune wiki`)  • isolated worktree cells & GC       • 15.94M cell + 4.06M queue Veil MC
• SelûneCraft launcher (`play.sh`) • SQLite fact store & OGS/SCIP       • Lean 4 ProofAudit kernel proofs
• docs site & `mars-site/` orrery  • full E2E beta verifier             • DrWatt EARS spec governance
```

### Tier 0 — 2-Minute Core (Linux, macOS, WSL2)

**Required tools**: MoonBit 1.0 RC1 (`moon`, `moonc`) + Python 3.11+.

```bash
# 1. Install MoonBit 1.0 RC1
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
export PATH="$HOME/.moon/bin:$PATH"

# 2. Check your environment (exits 0 as soon as Tier 0 is ready)
./scripts/doctor.sh          # or: ./bin/selune doctor

# 3. Run the 60-second guided starter
./bin/selune hello           # or: make hello

# 4. Run pure MoonBit unit tests, MARS 1.0, and the compiled llm-wiki / SIM checks
./bin/selune test toolchain  # or: (cd libs/toolchain && moon test --frozen --deny-warn)
./bin/selune mars --help     # MARS 1.0 obligation compiler
./bin/selune wiki lint       # or: make wiki-lint (0 failures, 0 orphans; fail-open)
./bin/selune wiki query "MARS"
./bin/selune wiki sim        # Self-Improvement Memory lint + status
```

### Tier 1 — Local Agent Workflow (Linux / WSL2 recommended)

**Additional tools**: `git >= 2.38` (for `git merge-tree --write-tree`), `node >= 22` (pinned `26.13.1` for stateless MCP), `bwrap` (Linux namespace sandbox), plus optional `sqlite3`, `clang`, and `tree-sitter` for rebuilding native C bridges.

```bash
# 1. Reproducibly fetch pinned vendor grammars/parsers (reads toolchain.lock)
./bin/selune setup-vendor
./bin/selune setup-vendor --verify-only

# 2. Confirm Tier 1 readiness (strict exit check)
./scripts/doctor.sh --strict-tier 1

# 3. Exercise the agentic CLI, worktree cells, stateless MCP, and E2E verifier
./bin/selune agentic --help
./bin/selune cells --help
./bin/selune mcp --help
./bin/selune e2e             # or: make e2e
```

### Tier 2 — Formal Verification & Spec Governance (Optional / Proof Contributors)

**Additional tools**: `z3 5.3.3` or `cvc5 1.4.2` (for `moon prove`), `quint 0.35.0` + `quint veil install` (`veil 2.0`), `lean 4.35.0` (via `elan`), plus optional `drwatt` and `graphify`.

```bash
# 1. Install SMT solver (z3 or cvc5 into ~/.local/bin) + Quint 0.35 + Lean 4.35
npm install -g @informalsystems/quint@0.35.0
curl -sSf https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh | sh
elan default leanprover/lean4:v4.35.0
quint veil install

# 2. Confirm full Tier 2 readiness
export PATH="$HOME/.moon/bin:$HOME/.local/bin:$HOME/.elan/bin:$PATH"
./scripts/doctor.sh --strict-tier 2

# 3. Discharge MoonBit & Quint/Veil/Lean proofs
./bin/selune prove                         # moon prove on queue proofs & ledgerflow kernel
quint typecheck spec/commit_queue.qnt
quint test spec/commit_queue_test.qnt
```

---

## 3. Platform Portability Matrix

| Capability | Linux (Native) | WSL2 (Ubuntu/Arch) | macOS (Apple Silicon / Intel) |
|---|---|---|---|
| **Tier 0**: MoonBit `check`/`test`/`info`, `examples/hello-selune`, `libs/mars`, SelûneCraft | Native | Native | Native |
| **Tier 1**: `agentic` CLI, stateless MCP (`node`), SQLite fact store, Git object-store merge | Native | Native | Native |
| **Tier 1**: `bwrap` hermetic sandbox (`--unshare-all --unshare-net`) | Native | Native (WSL2 kernel) | Linux-only (`doctor.sh` reports `SKIP`; use Linux VM/container for sandbox escape tests) |
| **Tier 1**: `systemd-run --user --scope` memory cap & btrfs CoW `_build/` reflinks | Native (on btrfs/systemd) | Native (when `systemd=true` in `wsl.conf`) | Not used (`./bin/selune` falls back to direct execution & standard copies) |
| **Tier 2**: `moon prove` (Z3/CVC5), Quint 0.35, Veil 2.0, Lean 4.35 | Native | Native | Native |

---

## 4. Developer Journeys (5 Minutes / 30 Minutes / Day 2)

### First 5 Minutes (Verify & Explore)
1. `./bin/selune doctor` — confirm Tier 0 green, check `toolchain.lock` SHA-256, and view the non-blocking `llm-wiki` health row.
2. `./bin/selune hello` — compile, test, prove (when solver installed), and MARS-check `examples/hello-selune/`.
3. `./bin/selune wiki query "MARS"` (or browse [`llm-wiki/wiki/index.md`](../llm-wiki/wiki/index.md)) — explore Selûne's compiled knowledge base index-first without a vector database.
4. Explore the zero-install interactive web surfaces:
   - `./bin/selune docs` — local Selûne documentation site (`http://127.0.0.1:8780/`).
   - `./games/selunecraft/play.sh` (or `./bin/selune play`) — SelûneCraft HTML Website & Launcher (`games/selunecraft/index.html`, configurable seed/time-of-day/mode presets, embedded or fullscreen MoonBit Wasm-GC WebGL2 voxel engine).
   - `python3 -m http.server --directory mars-site 8781` — interactive Three.js **Celestial Proof Orrery** ([`mars-site/index.html`](../mars-site/index.html)) visualizing MARS 1.0 obligation graphs and proof digests offline.

### First 30 Minutes (Run Core Platform & Edit a Library)
1. `./bin/selune setup-vendor` — materialize `tools/vendor/` at exact `toolchain.lock` commits.
2. `./bin/selune test toolchain` and `./bin/selune test identity` — run multi-target MoonBit tests (`--frozen --deny-warn`).
3. Read [`CONTRACTS.md`](../CONTRACTS.md), [`docs/TOOLCHAIN-FACTS.md`](TOOLCHAIN-FACTS.md), and [`docs/WIKI-LLM-WORKFLOW.md`](WIKI-LLM-WORKFLOW.md) to learn canonical IDs (`def:`, `if:sha256:`, `body:sha256:`, `tc:sha256:`), per-module `moon.work` isolation, `@utf8.encode` hashing rules, and fail-open knowledge-base boundaries.
4. Run `./bin/selune agentic --help` and inspect `beta-app/ledgerflow/` to see the 7-package beta application.

### Day 2 (Contribute Code, Proofs, Specs, or Wiki Knowledge)
1. **Before changing workflow rules, manifests, proof bounds, design tokens, or metric surfaces**, read [`llm-wiki/SIM.md`](../llm-wiki/SIM.md) so you do not repeat a previously recorded root cause.
2. Make a scoped change in one `libs/<name>/` module and verify with `./bin/selune test <name>` (or `make test`).
3. If you changed a proof obligation or specification, run `./bin/selune prove` and `./bin/selune mars check <file> --fresh`.
4. After completing a milestone or architecture/doc change, append a chronological entry to `llm-wiki/wiki/log.md` and run `./bin/selune wiki lint` (or `make wiki-lint`) and `./bin/selune wiki sim` (and `./bin/selune wiki index` when adding pages).
5. Before opening a PR, run `./scripts/doctor.sh --json`, `./scripts/fetch-vendor.sh --verify-only`, `make test`, `make wiki-lint`, and (if docs changed) `./bin/selune verify-site`. See [`CONTRIBUTING.md`](../CONTRIBUTING.md) for PR standards and Apache-2.0 rules.

---

## 5. Top-Level Repository Map

| Directory / File | Role | Tier |
|---|---|---|
| `bin/selune`, `Makefile`, `justfile` | Unified ergonomic CLI (`hello`, `test`, `prove`, `mars`, `wiki`, `play`, `docs`) and task-runner entry points | Tier 0–2 |
| `scripts/doctor.sh`, `scripts/fetch-vendor.sh` | Environment diagnostics (incl. non-blocking `llm-wiki` row) and lock-verified vendor fetcher | Tier 0–2 |
| `toolchain.lock`, `docs/TOOLCHAIN-FACTS.md` | Canonical pinned toolchain lock (`ToolchainDigest`) and verified MoonBit 1.0 RC1 rules | Tier 0–2 |
| `examples/hello-selune/` | Self-contained 60-second MoonBit + `moon prove` + MARS 1.0 starter | Tier 0 |
| `llm-wiki/`, [`docs/WIKI-LLM-WORKFLOW.md`](WIKI-LLM-WORKFLOW.md) | Optional, fail-open Karpathy-style compiled knowledge base (`wiki/`, `raw/SOURCES.tsv`), Self-Improvement Memory (`sim/`, [`SIM.md`](../llm-wiki/SIM.md)), and self-contained `tools/{lint,sim}.py` | Tier 0 |
| `libs/` (21 MoonBit modules) | Core platform libraries organized by layer: **Foundation** (`toolchain`, `syntax`, `identity`), **Facts & Export** (`facts`, `export`), **Edits & Validation** (`edit`, `evidence`, `cache`, `validate`), **Concurrency & Cells** (`runtime`, `queue`, `cells`, `sim`), **Governance & Context** (`policy`, `context`, `knowledge` incl. `wiki.mbt`, `mars`), **Interfaces & Optional FFI** (`cli`, `mcp` incl. `agentic_wiki_*`, `telemetry`, `crypto_ffi`) | Tier 0–1 |
| `mars-next/` | MARS 1.0 language specification (`GRAMMAR.ebnf`), Draft 2020-12 schemas, Lean auditor (`MarsAudit.lean`), and worked examples (`token_escrow`, `selune_commit_queue`); native MoonBit compiler lives in `libs/mars/` | Tier 0–2 |
| `beta-app/ledgerflow/` | Multi-package MoonBit beta-test application (7 packages + `held_out_tests/` + `docs/`) | Tier 0–1 |
| `benchmark/` & `reports/` | Paired A–G benchmark harness, E2E verifier, and provenance-labeled reports | Tier 1 |
| `spec/`, `specifications/`, `openspec/`, `requirements.json` | Quint/Veil/Lean 4 formal specs, DrWatt EARS requirements, OpenSpec change specs, and `SELUNE.mars` ledger | Tier 2 |
| `schemas/` | Authoritative Draft 2020-12 JSON Schemas, SQLite DDL, and OGS 1.1.0 ontology model | Tier 0–1 |
| `plugins/` | Agent skill (`SKILL.md`), stateless MCP manifests, Wasm Component guest template, and editor/SARIF bridge | Tier 1 |
| `design/`, `DESIGN.md`, `site/`, `mars-site/` | Selûne Design Language v2, artwork, ASCII diagrams, documentation website, and interactive Three.js **Celestial Proof Orrery** ([`mars-site/index.html`](../mars-site/index.html)) | Tier 0 |
| `games/selunecraft/` | SelûneCraft HTML Website & Launcher ([`index.html`](../games/selunecraft/index.html), `play.sh`, `assets/selunecraft-{logo,icon}.png`) wrapping the pure MoonBit 1.0 RC1 Wasm-GC / WebGL2 voxel engine | Tier 0 |
| `tools/vendor/` | Git-ignored upstream syntax/parser/guide checkouts reconstructed via `scripts/fetch-vendor.sh` | Tier 1 |

---

## 6. Using `scripts/doctor.sh` (`./bin/selune doctor`)

- **Human diagnostic summary** (exits `0` if Tier 0 is satisfied):
  ```bash
  ./scripts/doctor.sh
  ```
- **Machine-readable JSON** (for CI pipelines, IDE health panels, or agent preflight checks):
  ```bash
  ./scripts/doctor.sh --json
  ```
- **Strict tier gating** (e.g., fail CI if Tier 1 or Tier 2 tools are missing):
  ```bash
  ./scripts/doctor.sh --strict-tier 1
  ./scripts/doctor.sh --strict-tier 2
  ```
- **Troubleshooting common doctor findings**:
  - `moon: [MISS]` → run the printed `curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash` command and add `~/.moon/bin` to your shell profile (`~/.bashrc` / `~/.zshrc`).
  - `node: [WARN]` (system `/usr/bin/node` shadowing lock version) → put mise/nvm Node `26.13.1` ahead of `/usr/bin` on `PATH`.
  - `Vendors: 0/3` → run `./scripts/fetch-vendor.sh` (reads commits directly from `toolchain.lock`, zero duplicate pins).
  - `smt-solvers: [MISS]` → Tier 0 & Tier 1 remain fully usable; install `z3` or `cvc5` into `~/.local/bin` whenever you want live `moon prove` verification.
  - `llm-wiki: [WARN]` → non-blocking advisory health row; run `./bin/selune wiki lint` or `./bin/selune wiki index` to refresh `llm-wiki/wiki/index.md` and verify 0 failures / 0 orphans.
