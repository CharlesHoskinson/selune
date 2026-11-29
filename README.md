<p align="center">
  <img src="design/art/selune/01-selune-hero-emblem.png" alt="Selûne emblem" width="760">
</p>

# Selûne

Selûne is a compiler-backed programming platform for autonomous software agents targeting MoonBit 1.0 RC1. It provides content-addressed compiler identity, read-set concurrency, isolated Git worktree cells, and scoped verification evidence. The repository also ships the MARS 1.0 obligation language and a repository-native LLM wiki.

Explore the hosted properties and reference archives:

- Documentation portal: [site/index.html](site/index.html) (`https://charleshoskinson.github.io/selune/`)
- Interactive MARS 1.0 Three.js website (Celestial Proof Orrery): [mars-site/index.html](mars-site/index.html) (`https://charleshoskinson.github.io/selune/mars-3d/`)
- SelûneCraft HTML website and launcher: [games/selunecraft/index.html](games/selunecraft/index.html) (`https://charleshoskinson.github.io/selune/selunecraft-launcher.html`)
- Brand tokens, artwork, and architecture diagrams: [design/README.md](design/README.md)
- Repository LLM wiki and Self-Improvement Memory: [llm-wiki/wiki/overview.md](llm-wiki/wiki/overview.md) and [llm-wiki/SIM.md](llm-wiki/SIM.md)

## What Selûne solves

Autonomous coding agents fail in predictable ways when they treat a repository as plain text. Concurrent workers overwrite unrelated lines on the same file. Stale patches break when the main branch moves. Prompt context fills with unverified snippets, and weak runners report green builds after timeouts or skipped checks.

Selûne derives every platform artifact from Git revisions and the MoonBit 1.0 RC1 compiler. Source files stay the single authority. Every definition gets a canonical SHA-256 interface digest, body digest, and closure digest bound to a pinned toolchain lock. Agents execute inside isolated Git worktree cells with private object stores and Linux namespace sandboxes. A speculative merge queue checks semantic read-set conflicts and replays stale candidates onto the moved head. Publication succeeds only when every required receipt matches the exact tree, specification, and toolchain.

## Launch SelûneCraft

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/selunecraft-launcher.html">
    <img src="games/selunecraft/assets/selunecraft-logo.png" alt="SelûneCraft logo" width="620">
  </a>
</p>

SelûneCraft is a browser voxel sandbox written in pure MoonBit 1.0 RC1 inside [games/selunecraft/](games/selunecraft/README.md). The engine compiles to both JavaScript ESM and a 46 KB WebAssembly GC binary. Its raw WebGL2 renderer draws a procedural 16x16 mipmapped atlas with BFS emissive block lighting and translucent glass. Web Audio synthesizes block, footstep, water, and ambient sound. Pressing `B` opens a live benchmark drawer that times raycasts, physics steps, and chunk meshing independently.

Launch SelûneCraft online through the hosted HTML website and launcher at [https://charleshoskinson.github.io/selune/selunecraft-launcher.html](https://charleshoskinson.github.io/selune/selunecraft-launcher.html), or jump straight to the WebGL2 canvas at [https://charleshoskinson.github.io/selune/play/](https://charleshoskinson.github.io/selune/play/).

Launch the local HTML website and launcher in your browser with one command:

```bash
./games/selunecraft/play.sh
# Or through the unified CLI:
./bin/selune play
```

Pass `--direct` to open the WebGL2 game canvas without the launcher page. Pass `--no-open --port 8766` when you want a headless local server. SelûneCraft stays in its own self-contained directory at [games/selunecraft/](games/selunecraft/README.md) with its MoonBit sources, HTML launcher, logo artwork, and EARS/OpenSpec specifications.

## Quickstart

Selûne groups prerequisites into three tiers. You can run the core MoonBit libraries, MARS 1.0, the repository wiki, and SelûneCraft in under two minutes. Formal provers and Linux sandbox tools stay optional until you need them.

### Tier 0: Two-minute core (Linux, macOS, WSL2)

Install MoonBit 1.0 RC1 (`moon`, `moonc`) and Python 3.11 or newer.

```bash
# Install MoonBit 1.0 RC1 if needed
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
export PATH="$HOME/.moon/bin:$PATH"

# Check your environment (exits 0 once Tier 0 is ready)
./bin/selune doctor

# Run the 60-second starter: compile, test, prove when a solver exists, and MARS check
./bin/selune hello

# Test a core library across wasm, native, and js targets
./bin/selune test toolchain

# Lint the repository LLM wiki and Self-Improvement Memory
./bin/selune wiki lint
```

### Tier 1: Local agent workflow (Linux or WSL2 recommended)

Add Git 2.38 or newer, Node.js 22 or newer (lock pin `26.13.1`), `bwrap` on Linux, and optional `sqlite3` and `clang`.

```bash
# Fetch pinned upstream grammars and parsers read from toolchain.lock
./bin/selune setup-vendor
./bin/selune setup-vendor --verify-only

# Verify Tier 1 tools strictly against toolchain.lock
./bin/selune doctor --strict-tier 1

# Run the LedgerFlow end-to-end verifier and inspect the agentic CLI and MCP server
./bin/selune e2e
./bin/selune agentic --help
./bin/selune mcp --help
```

### Tier 2: Formal verification stack (optional)

Add Z3 5.3.3 or CVC5 1.4.2 for `moon prove`, Quint 0.35.0, Veil 2.0, and Lean 4.35.0 via `elan`.

```bash
./bin/selune doctor --strict-tier 2
./bin/selune prove
quint typecheck spec/commit_queue.qnt
quint test spec/commit_queue_test.qnt
```

Run `make help` or `./bin/selune --help` to list every command. Read [docs/DEVEX-ONBOARDING.md](docs/DEVEX-ONBOARDING.md) for the platform portability matrix across Linux, WSL2, and macOS.

## Core architecture

Selûne enforces five invariants across 21 MoonBit libraries. Code-verified ASCII dependency graphs and five-plane diagrams live in [design/ARCHITECTURE-INFRASTRUCTURE.md](design/ARCHITECTURE-INFRASTRUCTURE.md).

Git source stays authoritative. SQLite fact stores, context packs, OGS/SCIP exports, and wiki pages are derived artifacts that rebuild deterministically from Git commits.

Every artifact is content addressed. Each definition carries canonical UTF-8 SHA-256 `InterfaceDigest`, `BodyDigest`, and `ClosureDigest` hashes paired with `ToolchainDigest` (`tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41` in [toolchain.lock](toolchain.lock)).

Concurrency resolves by semantic read set. Agents submit typed `EditOp` plans with observed symbol read sets (`libs/edit`). The speculative queue (`libs/queue`) accepts non-overlapping edits concurrently and replays stale candidates onto moved heads. Atomic compare-and-swap Git tree updates land changes without dropping untouched symlinks or tracked files (`libs/cli`).

Verification evidence does not upgrade. Every check records one of ten verdicts in `libs/evidence`: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`. Timeouts, missing solvers, and incomplete observations do not convert into a pass.

Worktree cells isolate untrusted execution. Each worker runs inside a locked detached worktree (`libs/cells`) with a private `GIT_OBJECT_DIRECTORY` and a read-only shared alternate. Validation runs inside an exclusive slot under a network-disabled `bwrap` sandbox (`libs/validate`). Supervisor publication rechecks frozen member commit SHAs before compare-and-swap landing. Incomplete or unreadable cgroup process checks fail closed as `unknown`.

Optional components stay outside the commit path. Graphify exports, Neo4j OGS graphs, C-ABI crypto FFI, Lean proofs, and the repository LLM wiki fail open when absent.

### CLI, stateless MCP server, and context packs

`libs/cli` provides the local `agentic` command for indexing, context packs, edits, validation, commit, revert, and Draft 2020-12 OGS 1.1.0 export. Revert writes a durable journal before updating refs so crash recovery stays idempotent.

`libs/mcp` runs a stateless MCP 2026-07-28 server (`agentic-mcp.mjs`) with zero in-memory session state. It validates HTTP `Origin` headers, repository-root allowlists, and JSON Schema argument types before dispatch. Per-principal bearer policies separate `read_only` and `publisher` roles per repository across a lexicographically sorted 20-tool catalog.

`libs/context` builds `moonbit-context-pack/1` payloads with unified secret redaction, prompt-injection fencing, and hard total token limits. Expansion handles authenticate stored payloads against their original SHA-256 digest and disclosure policy. `libs/policy` blocks weakening edits, protects immutable `held_out_tests/`, and separates tool errors from killed mutants.

## MARS 1.0 formal obligation language

MARS 1.0 (Machine-Auditable Requirement Specification) connects human requirements to machine-checked verification artifacts. The language and compilers carry zero project-specific names. You can run MARS 1.0 on any Markdown, DrWatt EARS, OpenSpec, Quint, or Lean 4 repository without Selûne.

MARS 1.0 separates assurance into three explicit levels:

1. Level 1 (Bounded search) runs Quint simulation, finite-state search, witness reachability, and mutant detection. Bounded search provides evidence and does not discharge a proof obligation.
2. Level 2 (Inductive model proof) uses Veil 2.0 and Lean 4.35.0 to prove invariants across the reachable state space of a pinned Quint IR model. This level trusts the Quint-to-Veil translation and separates kernel axioms (`propext`, `Classical.choice`, `Quot.sound`) from Lean compiler hooks (`LeanRuntime`).
3. Level 3 (Implementation refinement) attaches separate Lean 4 theorems to implementation code. Unproved obligations stay explicitly typed as `OWED` or recorded as open gaps.

Each requirement row pins a SHA-256 statement digest (`sha256-ears-utf8-v1:`). Editing one word of an EARS requirement triggers a deterministic `stale-source` diagnostic naming the affected covering rows. Two compilers ship in this repository and produce byte-identical canonical row hashes and module digests:

- Standard-library Python reference compiler: `python3 -B mars-next/tools/mars1/mars1.py` ([mars-next/README.md](mars-next/README.md))
- Native MoonBit 1.0 RC1 compiler: `(cd libs/mars && moon build --frozen --target native --release --deny-warn cmd)` ([libs/mars/README.md](libs/mars/README.md))

Read the language guide in [docs/MARS.md](docs/MARS.md), inspect the EBNF grammar in [mars-next/spec/GRAMMAR.ebnf](mars-next/spec/GRAMMAR.ebnf), or open the Three.js Celestial Proof Orrery at [mars-site/index.html](mars-site/index.html).

## Repository LLM wiki and Self-Improvement Memory

Selûne ships a Karpathy-style repository LLM wiki ([llm-wiki/CLAUDE.md](llm-wiki/CLAUDE.md)) paired with Self-Improvement Memory ([llm-wiki/SIM.md](llm-wiki/SIM.md)). Agents compile architecture notes, invariants, and workflow lessons into cross-linked Markdown once and update pages incrementally. New sessions read `wiki/index.md` first to find compiled pages quickly.

Three structural rules keep the wiki reliable:

1. Immutable raw pointers live in `llm-wiki/raw/SOURCES.tsv` as repo-relative paths. Agents read source files without copying or editing them.
2. Compiled Markdown pages live under `llm-wiki/wiki/` (`overview.md`, `index.md`, append-only chronological `log.md`, `sources/`, `entities/`, `concepts/`, and `syntheses/`).
3. Deterministic tools enforce hygiene with zero LLM calls. `python3 llm-wiki/tools/lint.py --write-index` checks index sync, wikilinks, frontmatter, source paths, rolling log entries, and status freshness. `llm-wiki/tools/sim.py` tracks recurring root causes alongside each edit, pre-deployment quantitative prediction, evidence path, and live collector measurement.

Selûne wires `llm-wiki/` into its MoonBit libraries, MCP server, and developer CLI while keeping it fail-open and off the commit path. `libs/knowledge/wiki.mbt` parses frontmatter, wikilinks, index tables, rolling logs, and deterministic query scores into `WikiContextBundle` records where source code overrides wiki prose (`source_wins = true`, `commit_path_affected = false`). `libs/mcp/` exposes three read-only, repo-confined tools: `agentic_wiki_index`, `agentic_wiki_lint`, and `agentic_wiki_query`. Run `./bin/selune wiki status`, `./bin/selune wiki lint`, `./bin/selune wiki query "MARS"`, `./bin/selune wiki sim`, or `make wiki-lint` from the terminal.

Read [docs/WIKI-LLM-WORKFLOW.md](docs/WIKI-LLM-WORKFLOW.md) for the complete `ingest`, `query`, `lint`, `log`, `sync`, and `SIM` operating guide.

## Verification status and boundaries

Every figure below comes from commands run directly on this repository.

| Area | Measured result | Scope boundary |
|---|---|---|
| Core MoonBit libraries | 21 modules in `libs/`, checked with `--frozen --deny-warn` across `wasm`, `native`, and `js` | `bwrap` namespaces and cgroup v2 scope caps require Linux or WSL2; macOS runs Tier 0 and Tier 2 natively |
| Protocol formal models | 18/18 Lean 4.35.0 proofs (`spec/commit_queue_proofs.lean`, `spec/cell_lifecycle_proofs.lean`, 0 `sorry`, axioms `[propext, Classical.choice, Quot.sound]`), 11.44M Veil 2.0 states, 1M DST schedules (`libs/sim`) | Proves the protocol models; MoonBit implementation refinement (`QueueImplementation`) remains an open Level 3 obligation |
| Live `moon prove` | 10/10 Z3 5.3.3 goals proved (`4/4` `libs/queue/proofs`, `6/6` `beta-app/ledgerflow/packages/ledger/kernel` under default and `prelude_proof_machine_int`) | Requires a local Z3 or CVC5 binary (Tier 2) |
| Worktree cells and conformance | 15/15 live gates (`libs/cells/runner/verify_gates.py`), 108 restarted live controller projections checked against `spec/cell_lifecycle.qnt` (`libs/cells/runner/test_cell_conformance.py`) | CoW `_build/` reflinks require btrfs; other filesystems copy cleanly |
| MARS 1.0 compilers | 29 Python compiler tests (`mars-next/`), 57 MoonBit test runs (`19/19` on `wasm`, `native`, `js`), identical canonical hashes on `token_escrow` (12/12) and `selune_commit_queue` (10/10) | `token_escrow` retains 3 typed `OWED` journal obligations and 1 standalone implementation arithmetic lemma (`Debit`) |
| LLM wiki and SIM | 29 compiled wiki pages, 12 raw pointers, 4 SIM root-cause entries with 4 live collectors, 0 lint failures, 0 orphans | Optional advisory layer off the commit path; source code wins on conflict |
| Websites and SelûneCraft | Zero console, page, HTTP, or external-request errors across `site/`, `mars-site/`, `games/selunecraft/`, and `site/selunecraft-launcher.html` in headless Chromium | SelûneCraft browser runtime loads JS ESM alongside the compiled 46 KB Wasm-GC artifact |

## Repository map

| Path | Contents |
|---|---|
| `bin/selune`, `Makefile`, `justfile` | Unified CLI entry point and task recipes |
| `scripts/doctor.sh`, `scripts/fetch-vendor.sh` | Tiered environment diagnostics and lock-verified upstream vendor fetcher |
| `toolchain.lock`, `docs/TOOLCHAIN-FACTS.md` | Pinned MoonBit 1.0 RC1 and formal verifier lockfile (`ToolchainDigest`) |
| `libs/` | 21 MoonBit modules: `toolchain`, `syntax`, `identity`, `facts`, `export`, `edit`, `evidence`, `cache`, `validate`, `runtime`, `queue`, `cells`, `sim`, `policy`, `context`, `knowledge`, `mars`, `cli`, `mcp`, `telemetry`, `crypto_ffi` |
| `mars-next/` | MARS 1.0 specification, EBNF grammar, Draft 2020-12 schemas, Python reference compiler, Lean auditor, and worked examples |
| `mars-site/` | Standalone Three.js Celestial Proof Orrery website for MARS 1.0 |
| `llm-wiki/` | Compiled repository LLM wiki, append-only rolling log, deterministic linter, and `SIM.md` |
| `design/` | Design Language v2, Material 3 tokens (`tokens.json`, `tokens.css`), brand artwork, and ASCII architecture diagrams |
| `site/` | Static documentation website, hosted SelûneCraft launcher, playable build, and mirrored `mars-3d/` for GitHub Pages |
| `games/selunecraft/` | Pure MoonBit 1.0 RC1 WebGL2 voxel sandbox, HTML launcher, logo artwork, and local `play.sh` launcher |
| `beta-app/ledgerflow/` | Seven-package MoonBit reference application with `held_out_tests/` and live `moon prove` kernel |
| `examples/hello-selune/` | Self-contained 60-second onboarding starter |
| `benchmark/`, `reports/` | Paired A through G benchmark harness, E2E fault verifier, and provenance-labeled reports |
| `spec/`, `specifications/`, `openspec/`, `requirements.json` | Quint/Veil/Lean 4 formal specs, DrWatt EARS requirements, and OpenSpec changes |
| `schemas/`, `plugins/` | Authoritative Draft 2020-12 JSON Schemas, SQLite DDL, OGS 1.1.0 ontology, and agent/IDE/Wasm plugins |

## Contributing and license

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request. Run `./bin/selune doctor`, `make test`, and `./bin/selune wiki lint` to verify your changes locally.

Selûne is licensed under the [Apache License 2.0](LICENSE). Third-party attributions for vendored libraries, fonts, and schemas appear in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
