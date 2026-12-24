# Selûne Developer Onboarding & Progressive-Disclosure DevEx Guide

Welcome to **Selûne** (`CharlesHoskinson/selune`), a reproducible, compiler-backed agentic programming platform wrapping **MoonBit 1.0 RC3**.

Selûne spans 52 directories under `libs/` at `28fdeb4c` (51 MoonBit `moon.mod` modules plus native `libs/crypto_jasmin`; 84 tracked `moon.mod` modules and 238 `.mbti` interface files repo-wide), a bubblewrap sandbox, a stateless MCP server, a formal-verification stack (`moon prove`, Quint 0.35.0, Veil 2.0, Lean 4.36.0), the `mars1 1.1.0` MARS 1.0/1.1 obligation compiler, and a WebAssembly voxel demo. If every tool looks like a day-one prerequisite, a first `git clone` can feel intimidating. This guide answers that with a **3-Tier Progressive-Disclosure Onboarding Architecture** backed by a single self-diagnosing probe (`./scripts/doctor.sh` / `./bin/selune doctor`).

---

## 1. First-Time Developer Friction Audit

A first-time contributor meets eight setup cases in a fresh checkout. The table names each case, its cause in a fresh clone and the fix that Selûne ships for it:

| # | Setup case | Cause in a fresh clone | Fix |
|---|---|---|---|
| 1 | **12+ external tool sprawl** | `moon`, `git`, `node`, `bwrap`, `sqlite3`, `clang`, `tree-sitter`, `z3`, `cvc5`, `quint`, `lean`, `veil`, `drwatt`, `graphify` look equally mandatory in flat checklists | Split strictly into **Tier 0** (`moonc` + `moon` + `git`, with zero Python in the platform implementation and runtime; portable `--target wasm-gc` / `--target js` packages), **Tier 1** (+ C compiler `clang`/`cc`/`gcc`, `libsqlite3-dev`, `node >= 22`, `bwrap` on Linux for native `./bin/selune test`, SQLite-backed modules, and native CLIs), and **Tier 2** (optional formal stack), enforced by `scripts/doctor.sh` |
| 2 | **52 `libs/` directories with scattered entry points** | Commands live across `libs/cli`, `libs/mcp`, `libs/cells`, `libs/toolchain`, `libs/mars` (`mars1 1.1.0`), `libs/dbos`, `libs/warden`, `libs/coordinator`, `libs/ramdisk`, `games/selunecraft/play.sh` | Unified single entry point `./bin/selune` + matching `Makefile` & `justfile` recipes (`make help` / `./bin/selune --help`) |
| 3 | **MoonBit 1.0 RC3 manifest surprises** | Older MoonBit tutorials use `moon.mod.json` / `moon.pkg.json` (rejected in 1.0 RC3) and inline local `path` deps (replaced by per-module `moon.work`) | Documented concisely in [`docs/TOOLCHAIN-FACTS.md`](TOOLCHAIN-FACTS.md) and demonstrated in `examples/hello-selune/` |
| 4 | **Linux-only isolation assumptions** | `bwrap` namespaces, `systemd-run --user --scope` cgroup v2 caps, and btrfs `cp --reflink=auto` CoW `_build/` seeding do not exist natively on macOS (and vary in minimal containers) | `./bin/selune` and `scripts/doctor.sh` detect OS/WSL/systemd automatically: Tier 0 portable MoonBit packages run identically on Linux, macOS, and WSL2, native CLIs (including `mars1 1.1.0`) run at Tier 1, and Linux-only isolation degrades cleanly with explicit status instead of crashing |
| 5 | **Silent PATH shadowing** | Fresh shells omit `~/.moon/bin`, `~/.local/bin`, and `~/.elan/bin`; Linux distros ship `/usr/bin/node` (`26.12.0`) shadowing mise/nvm Node (`26.13.1`) | `scripts/doctor.sh` detects missing user bin paths and Node version mismatches, printing exact `export PATH=...` commands |
| 6 | **Empty `tools/vendor/` after clone** | `.gitignore` intentionally excludes third-party vendor repos (`tree-sitter-moonbit`, `parser`, `moonbit-agent-guide`) so the repo stays Apache-2.0 clean | Single-source-of-truth `./scripts/fetch-vendor.sh` reads commit pins straight from `toolchain.lock`, verifies clean remotes, and supports `--verify-only` |
| 7 | **No 60-second "Hello World"** | Jumping straight into `beta-app/ledgerflow` (7 packages) or `libs/queue` (36 tests + Git E2E) hides the core workflow behind multi-module scaffolding | Self-contained `examples/hello-selune/` runnable via `./bin/selune hello` in under 60 seconds |
| 8 | **Optional vs critical-path confusion** | Contributors assume Graphify, Neo4j, Lean 4, or DrWatt must be installed to run tests or open a PR | Explicit fail-open policy: **Tier 0** (`moon` + `git`) compiles and tests pure-MoonBit portable packages (`--target wasm-gc` / `--target js`), **Tier 1** (`clang`/`cc` + `libsqlite3-dev` + `node` + Linux `bwrap`) unlocks native test runs (`./bin/selune test`), SQLite-backed modules, and native CLIs (including `mars check`), and **Tier 2** tools only activate formal proof gates (`moon prove`, `mars audit`, Quint/Veil/Lean) |

---

## 2. Progressive-Disclosure 3-Tier Onboarding Architecture

```
Tier 0: 2-Minute Core              Tier 1: Local Agent Workflow         Tier 2: Formal Verification
─────────────────────────────      ──────────────────────────────       ──────────────────────────────
moonc 1.0 RC3 + moon + git         + clang 23.1.3 / cc / gcc            + z3 5.5.0 / cvc5 1.5.0
(zero Python in platform runtime)  + libsqlite3-dev, git >= 2.51        + bitwuzla 0.11.1 / cbmc 6.11.0
                                   + node 26.13.1, bwrap 0.13.1         + quint 0.35.0 + veil 2.0
Unlocks:                           + sqlite3 / tree-sitter CLI (opt.)   + lean 4.36.0
• pure-MoonBit portable libs                                            + drwatt / openspec / graphify
  (--target wasm-gc / --target js) Unlocks:
• examples/hello-selune/           • ./bin/selune test (native)         Unlocks:
  (portable moon check/test)       • ./bin/selune hello & mars1 1.1.0   • live moon prove obligations
• SelûneCraft Wasm-GC engine       • SQLite modules: facts, cells,      • mars audit / --exercise
• docs site & mars-site orrery       export, validate, knowledge        • 15.94M cell + 4.06M queue
                                   • ./bin/selune agentic / wiki / mcp    Veil MC & Lean ProofAudit
                                   • ./bin/selune update & dbos plan    • DrWatt EARS governance
                                   • worktree cells & E2E verifier
```

### Tier 0 — 2-Minute Core (Linux, macOS, WSL2)

**Required tools**: MoonBit 1.0 RC3 (`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, vendored `moonbitlang/x@0.5.10` in `vendor/moonbitlang_x`) + `git`. Zero Python files are tracked in the Selûne platform implementation and runtime (`libs/`, `bin/`, `scripts/`, `skills/`, `spec/`, `games/`, `beta-app/`, `benchmark/`, `mars-site/`, `site/`).

**Exact Tier 0 vs Tier 1 scope**: Tier 0 (`moon` + `git`) compiles and tests **pure-MoonBit portable packages** (`--target wasm-gc` / `--target js`) with no C compiler, SQLite headers or Node/sandbox tooling required. Native test runs (`./bin/selune test`, which defaults to `--target native`) and SQLite-backed modules (`facts`, `cells`, `export`, `validate`, `knowledge`) require **Tier 1** (`clang`/`cc` + `libsqlite3-dev`). So do native CLIs (including the `mars` native CLI, `agentic`, `wiki` and `./bin/selune hello` end-to-end with `mars check`).

```bash
# 1. From this checkout on Linux x86-64 or AArch64, choose a fresh prefix.
prefix="$HOME/.local/selune-rc3"
scripts/install-locked-tools.sh "$prefix" moonbit
export MOON_HOME="$prefix/moon"
export PATH="$MOON_HOME/bin:$prefix/bin:$PATH"

# 2. Check your environment (exits 0 as soon as Tier 0 is ready;
#    use --strict-tier 0 to also enforce exact moon/moonc lock pins)
./scripts/doctor.sh          # or: ./bin/selune doctor

# 3. Compile and test pure-MoonBit portable packages (zero C compiler / zero libsqlite3)
(cd examples/hello-selune && moon check --frozen --deny-warn --no-mbti && moon test --frozen --target wasm-gc --deny-warn)
# The toolchain command uses native process and temporary directory helpers.
# Run the library here and the complete native suite in Tier 1.
(cd libs/toolchain && moon test --frozen --target wasm-gc --deny-warn -p hoskinson/agentic_toolchain)
(cd libs/identity && moon test --frozen --target wasm-gc --deny-warn)
```

The [installer](../scripts/install-locked-tools.sh) needs Bash, curl, tar, gzip and GNU coreutils. It verifies the archives before unpacking and refuses to replace existing tools. Use a new prefix when changing releases. On macOS, see [the development image](MACOS.md). To use an existing installation, set `MOON_HOME` to its root and put `$MOON_HOME/bin` first on `PATH`. For ongoing locked toolchain updates after setup, use `./bin/selune update <scan|candidate|vet|pin|hold|freshness|validate-receipt>`.

The doctor rejects a detected Clang whose version or binary hash differs from `toolchain.lock`, even for a Tier 0 invocation. On Linux x86-64 the optional Clang install downloads the LLVM archive (about 2 GB) and extracts the compiler, headers and runtimes. It requires `xz`. Choose the same prefix as above.

```bash
scripts/install-locked-tools.sh "$prefix" clang
export PATH="$prefix/llvm/bin:$PATH"
```

### Tier 1 — Local Agent Workflow (Linux / WSL2 recommended)

**Additional required tools**: a C compiler (`clang`, `cc` or `gcc`) and SQLite development headers and library (`libsqlite3-dev` / `sqlite3.h` + `-lsqlite3`, probed via a compile/link check in `doctor.sh`). This tier also requires `git >= 2.51` (2.38 for `git merge-tree --write-tree`, 2.51 so that cells `git gc` can run `prune_now`), `node >= 22` (pinned `26.13.1` for stateless MCP and site verifiers) and `bwrap` (`0.13.1`, Linux namespace sandbox). Optional helpers: `sqlite3` CLI and `tree-sitter` CLI.

Tier 1 enables native test runs (`./bin/selune test`), SQLite-backed modules (`facts`, `cells`, `export`, `validate`, `knowledge`) and all native CLIs (`agentic`, `mars` via `mars1 1.1.0`, `wiki`, `cells`, `facts`, `mcp`, `update`, `dbos plan`, `warden`, `coordinator`, `dreamscape`, `e2e`). The commands `./bin/selune hello` and `./bin/selune mars check <file> --fresh` run cleanly at Tier 1 **without** Lean 4.36.0 or Quint (Tier 2).

```bash
# 1. Reproducibly fetch pinned vendor grammars/parsers (reads toolchain.lock)
./bin/selune setup-vendor
./bin/selune setup-vendor --verify-only

# 2. Confirm Tier 1 readiness (strict exit check: checks moon/moonc, git, node, bwrap, c-compiler, libsqlite3)
./scripts/doctor.sh --strict-tier 1

# 3. Run the 60-second starter, native tests, MARS check, compiled wiki, and agent CLIs
./bin/selune hello           # or: make hello (runs without Lean/Quint)
./bin/selune test toolchain  # native test run (--target native --deny-warn)
./bin/selune mars check examples/hello-selune/obligations.mars --fresh
./bin/selune update scan     # read-only toolchain lag check (update also supports candidate|vet|pin|hold|freshness|validate-receipt)
./bin/selune dbos plan test toolchain HEAD run-001   # offline workflow plan (never starts workers)
./bin/selune wiki lint       # compiled llm-wiki & SIM checks (fail-open)
./bin/selune agentic --help
./bin/selune cells --help
./bin/selune mcp --help
./bin/selune e2e             # or: make e2e
```

### Multi-Cell Agent Bootstrap (`skills/bootstrap/SKILL.md`) & Offline DBOS Planning

For multi-cell agent sessions, use [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md) with `bootstrap [target] ["goal"]`:

- Loads `tokenoptimizer`, `moonbit`, `coordinator`, and `warden` in fixed cache-preserving order before volatile host probes (cell workers load `tokenoptimizer` and `moonbit` only).
- Verifies MoonBit 1.0 RC3 dependencies with `./bin/selune doctor --strict-tier 1 --json`.
- Checks the 16 GiB Dreamscape ramdisk (`/mnt/ai-scratch`) and probes all three SQLite database families read-only (Dreamscape workspaces with v0.3 cutover guard, observe-only DBOS SQLite files, and `$CELLS_ROOT/registry.db`).
- Runs Warden Tick 0 (`warden init`, `warden tick`, `warden gate`), provisions up to 10 worktree cells once Tick 0 passes, and provides journaled teardown (`selune-bootstrap teardown --run "$RUN" [--apply]`).
- For offline workflow planning without starting workers, run `./bin/selune dbos plan KIND SUITE REVISION RUN_ID` (supports `test LIB`, `verify dbos|queue|coordinator|ramdisk`, and `dreamscape status`).

### Tier 2 — Formal Verification & Spec Governance (Optional / Proof Contributors)

**Additional tools**: `z3 5.5.0` or `cvc5 1.5.0` (for `moon prove`), `quint 0.35.0` + `quint veil install` (`veil 2.0`), `lean 4.36.0` (via `elan`), plus optional `drwatt` and `graphify`.

```bash
# 1. Add the solvers to the same prefix. Requires unzip.
# The x86-64 Z3 release requires glibc 2.43. To install only cvc5, omit z3.
scripts/install-locked-tools.sh "$prefix" z3 cvc5
npm install -g @informalsystems/quint@0.35.0
curl -sSf https://raw.githubusercontent.com/leanprover/elan/master/elan-init.sh | sh
elan default leanprover/lean4:v4.36.0
quint veil install

# 2. Confirm full Tier 2 readiness
export PATH="$MOON_HOME/bin:$prefix/bin:$HOME/.elan/bin:$PATH"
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
| **Tier 0**: Portable MoonBit `check`/`test`/`info` (`--target wasm-gc` / `--target js`), `examples/hello-selune` portable tests, SelûneCraft Wasm-GC | Native | Native | Native |
| **Tier 1**: Native `./bin/selune test`, `libs/mars` native CLI, `agentic` CLI, `wiki-tool`, stateless MCP, SQLite-backed modules (`facts`, `cells`, `export`, `validate`, `knowledge`), Git object-store merge | Native | Native | Native |
| **Tier 1**: `bwrap` hermetic sandbox (`--unshare-all --unshare-net`) | Native | Native (WSL2 kernel) | Linux-only (`doctor.sh` reports `SKIP`); run it in the Apple `container` VM from [`MACOS.md`](MACOS.md) |
| **Tier 1**: `systemd-run --user --scope` memory cap & btrfs CoW `_build/` reflinks | Native (on btrfs/systemd) | Native (when `systemd=true` in `wsl.conf`) | Not available. `./bin/selune` falls back to direct execution, but `libs/cells` validation needs it: use [`MACOS.md`](MACOS.md) |
| **Tier 2**: `moon prove` (Z3/CVC5), Quint 0.35, Veil 2.0, Lean 4.36 | Native | Native | Native |

---

## 4. Developer Journeys (5 Minutes / 30 Minutes / Day 2)

### First 5 Minutes (Verify & Explore)
1. Run `./bin/selune doctor` to confirm Tier 0 readiness (`READY`), check the `toolchain.lock` file SHA-256 (`tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`), then view the non-blocking `llm-wiki` health row.
2. Run `./bin/selune hello` to compile, test, prove (when a solver is installed) and MARS-check `examples/hello-selune/` with `mars1 1.1.0`.
3. Run `./bin/selune wiki query "MARS"` (or browse [`llm-wiki/wiki/index.md`](../llm-wiki/wiki/index.md)) to explore Selûne's compiled knowledge base index-first without a vector database.
4. Explore the zero-install interactive web surfaces:
   - Run `./bin/selune docs` for the local Selûne documentation site (`http://127.0.0.1:8780/`).
   - Run `./games/selunecraft/play.sh` (or `./bin/selune play`) for the SelûneCraft HTML Website & Launcher (`games/selunecraft/index.html`, configurable seed/time-of-day/mode presets, embedded or fullscreen MoonBit Wasm-GC WebGL2 voxel engine).
   - Run `./bin/selune docs` and open `/mars-3d/` for the interactive Three.js **Celestial Proof Orrery** ([`mars-site/index.html`](../mars-site/index.html)). It visualizes MARS 1.0/1.1 obligation graphs and proof digests offline.

### First 30 Minutes (Run Core Platform & Edit a Library)
1. Run `./bin/selune setup-vendor` to materialize `tools/vendor/` at exact `toolchain.lock` commits.
2. Run `./bin/selune test toolchain` and `./bin/selune test identity` for multi-target MoonBit tests (`--frozen --deny-warn`).
3. Read [`CONTRACTS.md`](../CONTRACTS.md), [`docs/TOOLCHAIN-FACTS.md`](TOOLCHAIN-FACTS.md) and [`docs/WIKI-LLM-WORKFLOW.md`](WIKI-LLM-WORKFLOW.md). They define canonical IDs (`def:`, `if:sha256:`, `body:sha256:`, `tc:sha256:`), per-module `moon.work` isolation, `@utf8.encode` hashing rules and fail-open knowledge-base boundaries.
4. Run `./bin/selune agentic --help` and inspect `beta-app/ledgerflow/` to see the 7-package beta application.

### Day 2 (Contribute Code, Proofs, Specs, or Wiki Knowledge)
1. **Before changing workflow rules, manifests, proof bounds, design tokens or metric surfaces**, read [`llm-wiki/SIM.md`](../llm-wiki/SIM.md) so you do not repeat a previously recorded root cause.
2. Make a scoped change in one `libs/<name>/` module and verify with `./bin/selune test <name>` (or `make test`).
3. If you changed a proof obligation or specification, run `./bin/selune prove` and `./bin/selune mars check <file> --fresh`.
4. After a milestone or architecture/doc change, append a chronological entry to `llm-wiki/wiki/log.md`. Then run `./bin/selune wiki lint` (or `make wiki-lint`) and `./bin/selune wiki sim` (and `./bin/selune wiki index` when adding pages).
5. Before opening a PR, run `./scripts/doctor.sh --json`, `./scripts/fetch-vendor.sh --verify-only`, `make test`, `make wiki-lint` and (if docs changed) `./bin/selune verify-site`. See [`CONTRIBUTING.md`](../CONTRIBUTING.md) for PR standards and Apache-2.0 rules.

---

## 5. Top-Level Repository Map

| Directory / File | Role | Tier |
|---|---|---|
| `bin/selune`, `Makefile`, `justfile` | Unified ergonomic CLI (`hello`, `test`, `prove`, `mars`, `update`, `dbos plan`, `warden`, `coordinator`, `dreamscape`, `hygiene`, `mbti-refresh`, `halmos-lint`, `wiki`, `play`, `docs`) and task-runner entry points | Tier 0–2 |
| `scripts/doctor.sh`, `scripts/fetch-vendor.sh`, `scripts/install-locked-tools.sh` | Environment diagnostics (incl. non-blocking `llm-wiki` row), lock-checked vendor fetcher, and pinned Linux tool installer (`moonbit`, `z3`, `cvc5`, `clang`) | Tier 0–2 |
| `toolchain.lock`, `docs/TOOLCHAIN-FACTS.md` | Canonical pinned toolchain lock (`toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 lock-set digest `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`) and pinned MoonBit 1.0 RC3 rules | Tier 0–2 |
| `examples/hello-selune/` | Self-contained 60-second MoonBit + `moon prove` + MARS 1.0 starter checked by `mars1 1.1.0` (portable `wasm-gc`/`js` at Tier 0; native `./bin/selune hello` + `mars check` at Tier 1) | Tier 0–1 |
| `skills/` | `10` core tracked skills under `skills/*/SKILL.md` (`bootstrap`, `coordinator`, `crypto-assurance`, `halmos`, `humanizer`, `mars-drafting`, `moonbit`, `selunecraftqa`, `spec`, `warden`) plus `3` platform/plugin skills = `13` first-party tracked skills at `28fdeb4c`; see [`skills/bootstrap/SKILL.md`](../skills/bootstrap/SKILL.md) | Tier 0–2 |
| `llm-wiki/`, [`docs/WIKI-LLM-WORKFLOW.md`](WIKI-LLM-WORKFLOW.md) | Optional, fail-open Karpathy-style compiled knowledge base (`wiki/`, `raw/SOURCES.tsv`), Self-Improvement Memory (`sim/`, [`SIM.md`](../llm-wiki/SIM.md)), and native MoonBit `tools/wiki-tool` (`tools/mbt/`, zero Python) | Tier 1 |
| `libs/` (52 directories at `28fdeb4c`) | `51` MoonBit `moon.mod` modules plus native `libs/crypto_jasmin` (`84` tracked `moon.mod` modules and `238` `.mbti` interface files repo-wide), covering **Foundation** (`toolchain`, `syntax`, `identity`, `protocol_vocab`), **Facts & Export** (`facts`, `export`), **Edits & Validation** (`edit`, `evidence`, `cache`, `validate`), **Concurrency, Orchestration & State** (`runtime`, `queue`, `cells`, `sim`, `warden`, `coordinator`, `coordinator_neg_control`, `dbos`, `ramdisk`), **Governance & Context** (`policy`, `context`, `knowledge` incl. `wiki.mbt`, `mars`), **Interfaces & Adapters** (`cli`, `mcp` incl. `agentic_wiki_*`, `adapter`, `telemetry`), and **Cryptography, Cardano & Formal** (`crypto_*`, `crypto_jasmin`, `cardano_cek`, `cardano_ledger`, `silverfire_*`, `formal_bridge`, `jenevelle`); portable root packages build/test at Tier 0 (`wasm-gc`/`js`), while native tests, native CLIs, and SQLite-backed modules require Tier 1 | Tier 0–1 |
| `mars-next/` | MARS 1.0/1.1 language specification (`GRAMMAR.ebnf`), Draft 2020-12 schemas, Lean auditor (`MarsAudit.lean`), and worked examples (`token_escrow`, `selune_commit_queue`); native MoonBit `mars1 1.1.0` compiler lives in `libs/mars/` (`34` tracked `.mars` files at `28fdeb4c`: `21` `mars 1.0`, `13` `mars 1.1`; Tier 1 for `check`/`--fresh`, Tier 2 for `--exercise`/`audit`) | Tier 1–2 |
| `beta-app/ledgerflow/` | Multi-package MoonBit beta-test application (7 packages + `held_out_tests/` + `docs/`) | Tier 0–1 |
| `benchmark/` & `reports/` | Paired A–G benchmark harness, E2E verifier, and provenance-labeled reports | Tier 1 |
| `spec/`, `specifications/`, `openspec/`, `requirements.json` | Quint/Veil/Lean 4 formal specs, DrWatt EARS requirements, OpenSpec change specs, and `SELUNE.mars` ledger | Tier 2 |
| `schemas/` | Authoritative Draft 2020-12 JSON Schemas, SQLite DDL, and OGS 1.1.0 ontology model | Tier 0–1 |
| `plugins/` | Agent skill (`SKILL.md`), stateless MCP manifests, Wasm Component guest template, and editor/SARIF bridge | Tier 1 |
| `design/`, `DESIGN.md`, `site/`, `mars-site/` | Selûne Design Language v2, artwork, ASCII diagrams, documentation website, and interactive Three.js **Celestial Proof Orrery** ([`mars-site/index.html`](../mars-site/index.html)) | Tier 0 |
| `games/selunecraft/` | SelûneCraft HTML Website & Launcher ([`index.html`](../games/selunecraft/index.html), `play.sh`, `assets/selunecraft-{logo,icon}.png`) wrapping the pure MoonBit 1.0 RC3 Wasm-GC / WebGL2 voxel engine | Tier 0 |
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
  - If MoonBit is missing, follow Tier 0 and persist `MOON_HOME` and `PATH` in your shell profile.
  - If doctor prints `node: [WARN]` (system `/usr/bin/node` shadowing lock version), put mise/nvm Node `26.13.1` ahead of `/usr/bin` on `PATH`.
  - If doctor prints `Vendors: 0/3`, run `./scripts/fetch-vendor.sh` (reads commits directly from `toolchain.lock`, zero duplicate pins).
  - If the solver is missing, follow Tier 2 to install `z3` or `cvc5` for `moon prove`.
  - If doctor prints `llm-wiki: [WARN]`, treat it as a non-blocking advisory health row. Run `./bin/selune wiki lint` or `./bin/selune wiki index` to refresh `llm-wiki/wiki/index.md` and verify 0 failures / 0 orphans.
