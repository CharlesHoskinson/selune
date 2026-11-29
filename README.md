<p align="center">
  <img src="design/art/selune/01-selune-hero-emblem.png" alt="Selûne" width="360">
</p>

<h1 align="center">Selûne</h1>

<p align="center">
  A pure MoonBit 1.0 RC1 platform for concurrent coding agents: content-addressed identity, typed ontologies, structured edits, isolated Git worktree cells, formal obligations (MARS 1.0), and native CLI adapters.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-blue.svg" alt="Apache-2.0 License"></a>
  <a href="https://github.com/CharlesHoskinson/selune/actions/workflows/pages.yml"><img src="https://img.shields.io/badge/GitHub%20Pages-Live-38BDF8.svg" alt="GitHub Pages"></a>
  <a href="toolchain.lock"><img src="https://img.shields.io/badge/MoonBit-1.0%20RC1-38BDF8.svg" alt="MoonBit 1.0 RC1"></a>
  <a href="docs/SELUNE-IMPROVEMENTS-LOG.md"><img src="https://img.shields.io/badge/Python-0%20files%20(Pure%20MoonBit)-10B981.svg" alt="Pure MoonBit"></a>
</p>

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/"><strong>Documentation</strong></a> ·
  <a href="https://charleshoskinson.github.io/selune/mars-3d/"><strong>MARS Proof Orrery (3D)</strong></a> ·
  <a href="https://charleshoskinson.github.io/selune/selunecraft-launcher.html"><strong>SelûneCraft v2</strong></a> ·
  <a href="https://charleshoskinson.github.io/selune/play/"><strong>Play in Browser</strong></a> ·
  <a href="#fork--agent-adapters"><strong>Fork &amp; Adapters</strong></a> ·
  <a href="#quickstart"><strong>Quickstart</strong></a> ·
  <a href="#technology-stack-deep-dive"><strong>Stack Deep Dive</strong></a> ·
  <a href="CONTRIBUTING.md"><strong>Contributing</strong></a>
</p>

With coding-agent fleets, generating edits is cheap. The scarce resources are validation compute, human review attention, trustworthy evidence, and context tokens. Selûne lets concurrent coding agents work on one **MoonBit 1.0 RC1** repository while keeping ordinary Git source files as the sole human-reviewable authority.

Every artifact derived from source — compiler fact shards, ontology graphs, context packs, validation evidence, and caches — is an immutable, content-addressed build output. Nothing derived is edited by hand, and nothing optional sits in the path that decides whether a change lands. The entire codebase (22 core libraries, `agentic` CLI, Worktree Cells controller, `bwrap` sandbox runner, MARS 1.0 compiler, schema/OGS/SCIP toolchain, `llm-wiki` + SIM tools, paired benchmark harness, and site/game verifiers) is written in **pure MoonBit 1.0 RC1** with **zero Python code**.

---

## Quickstart

Clone the repository and verify the pinned MoonBit 1.0 RC1 toolchain, adapter validator, and native MARS 1.0 compiler on Linux, macOS, or WSL2.

```bash
git clone https://github.com/CharlesHoskinson/selune.git
cd selune

# Install MoonBit (pin to 1.0.0-rc1+3c0520448 per toolchain.lock; see Containerfile for a sealed image)
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
export PATH="$HOME/.moon/bin:$PATH"
moonc --version
# Expected: moonc v1.0.0-rc1+3c0520448 (2026-11-26)

# Check local toolchain readiness (Tier 0 exits 0 once moon/moonc/git are present)
./bin/selune doctor

# Run the guided starter: check, test, prove (when Z3/CVC5 is installed), and MARS check
./bin/selune hello

# Check a worked MARS 1.0 obligation module with the native MoonBit compiler
./bin/selune mars check mars-next/examples/token_escrow/obligations.mars
```

Expected output from the final command:

```text
OK module=TokenEscrow rows=12 diagnostics=0 stale_sources=0
```

> **Runtime footprint:** All platform logic, runners, tests, MARS 1.0, benchmarks, and wiki/SIM tools are **pure MoonBit 1.0 RC1** (`0` Python files in the repository; native host binaries link `libsqlite3` and minimal POSIX C stubs documented in [docs/TRUSTED-BASE.md](docs/TRUSTED-BASE.md)). Node.js 22+ is used only for the stateless MCP 2026-07-28 server (`libs/mcp/bin/agentic-mcp.mjs`), Playwright browser verifiers compiled from MoonBit `--target js`, and local static HTTP dev servers.

<details>
<summary><strong>Tier 1: Local agent workflow, worktree cells, and stateless MCP (Linux or WSL2 recommended)</strong></summary>

Requires Git 2.38+ (`git merge-tree --write-tree`), Node.js 22+ (pinned `26.13.1` in [toolchain.lock](toolchain.lock)), SQLite3 (`libsqlite3`), and `bwrap` on Linux for hermetic sandboxing.

```bash
./bin/selune setup-vendor
./bin/selune setup-vendor --verify-only
./bin/selune doctor --strict-tier 1
./bin/selune e2e
./bin/selune agentic --help
./bin/selune cells --help
./bin/selune mcp --help
```

</details>

<details>
<summary><strong>Tier 2: Formal verification stack (optional)</strong></summary>

Requires Z3 5.3.3 or CVC5 1.4.2 for `moon prove`, Quint 0.35.0, Veil 2.0, and Lean 4.35.0 via `elan`.

```bash
./bin/selune doctor --strict-tier 2
./bin/selune prove all
quint typecheck spec/commit_queue.qnt spec/cell_lifecycle.qnt
quint test spec/commit_queue_test.qnt spec/cell_lifecycle_test.qnt
(cd spec && lake build)
```

</details>

Run `make help` or `./bin/selune --help` for every command, and see [docs/DEVEX-ONBOARDING.md](docs/DEVEX-ONBOARDING.md) for the Linux, WSL2, and macOS portability matrix or [Containerfile](Containerfile) for a pinned sealed container image.

---

## Fork & Agent Adapters

Fork `CharlesHoskinson/selune` (or attach Selûne to any existing repository) and use it out of the box across five coding-agent CLIs, five programming languages, and external documentation libraries — without putting untrusted library docs in the commit path.

### 1. Instant fork bootstrap (`./bin/selune init`)

Root discovery files already ship in this repository so agents recognize Selûne on first open: [AGENTS.md](AGENTS.md) (Linux Foundation Agentic AI Foundation standard), [CLAUDE.md](CLAUDE.md), [GEMINI.md](GEMINI.md), [llms.txt](llms.txt), [.mcp.json](.mcp.json), [.lsp.json](.lsp.json), [.claude-plugin/](.claude-plugin/), [.agents/skills/selune/SKILL.md](.agents/skills/selune/SKILL.md), and [.agents/plugins/selune/](.agents/plugins/selune/).

To bootstrap a fork or external repository in one command:

```bash
# Configure a target repo for any supported language and all 5 agent CLIs
./bin/selune init --target /path/to/repo --lang rust --agent all

# Verify installed fork configuration without modifying files
./bin/selune init --target /path/to/repo --lang rust --agent all --check

# Validate or inspect language and library plugin manifests (pure MoonBit libs/adapter)
./bin/selune adapter list plugins
./bin/selune adapter validate-dir plugins/language-adapters
./bin/selune adapter validate-dir plugins/library-adapters
```

### 2. Custom Agent CLI Adapters (`adapters/`)

Full reference: [docs/AGENT-CLI-ADAPTERS.md](docs/AGENT-CLI-ADAPTERS.md) · Index: [adapters/README.md](adapters/README.md) · Schema: [schemas/selune-agent-adapter.v1.schema.json](schemas/selune-agent-adapter.v1.schema.json)

Every CLI adapter wires Selûne's stateless 20-tool MCP server (`node libs/mcp/bin/agentic-mcp.mjs --transport stdio`), skill/rule auto-discovery, sandbox and privacy defaults, and the shared zero-Python defense-in-depth guard ([scripts/selune-guard-held-out.sh](scripts/selune-guard-held-out.sh)) that blocks direct edits and common mutating shell/git commands targeting `held_out_tests/` or `obligations.mars` across both snake_case and camelCase (`toolCall.args`) hook payloads (registered as a native `PreToolUse` hook on Claude Code, Codex, Muse, and `agy`, and bundled for workflow/verification checks on Grok CLI).

| Agent CLI | Repo auto-discovery | Adapter bundle & features | One-command install to any repo |
|---|---|---|---|
| **xAI Grok CLI (`grok`)** | [.grok/config.toml](.grok/config.toml), `.grok/personas/`, `.grok/workflows/selune_verify.rhai` | Project-allowlisted MCP & permission config, builder/auditor personas, `/workflow selune_verify` Rhai verification workflow (installs `scripts/selune-guard-held-out.sh` for manual/workflow invocation; Grok CLI has no native `PreToolUse` config key), `GROK_MEMORY=0` lane hygiene | `./adapters/grok/install.sh --target <repo>` |
| **OpenAI Codex CLI (`codex`)** | [.codex/config.toml](.codex/config.toml), [.codex/hooks.json](.codex/hooks.json), [AGENTS.md](AGENTS.md) | `required = false` MCP server, `network_access = false` workspace-write sandbox, Codex 0.134+ top-level lane profiles (`selune-{audit,impl,quick}.config.toml`), `$selune` skill | `./adapters/codex/install.sh --target <repo>` |
| **Anthropic Claude Code (`claude`)** | [CLAUDE.md](CLAUDE.md), [.claude/settings.json](.claude/settings.json), [.claude-plugin/](.claude-plugin/), [.mcp.json](.mcp.json), [.lsp.json](.lsp.json) | Forkable `/plugin marketplace add CharlesHoskinson/selune`, `PreToolUse` held-out guard, `.env*`/`**/*.pem` deny rules | `./adapters/claude-code/install.sh --target <repo>` |
| **Meta Muse Code CLI (`muse`)** | [.muse/hooks.json](.muse/hooks.json), [AGENTS.md](AGENTS.md), [.agents/skills/selune/SKILL.md](.agents/skills/selune/SKILL.md) | `schema_version: 1` settings template, `contributor_mode_enabled: false` privacy default, `mode: "optional"` MCP, `:ask-me` deny profile, `.agents/memory/MEMORY.md` kept absent | `./adapters/muse/install.sh --target <repo>` |
| **Google Antigravity CLI (`agy`)** | [GEMINI.md](GEMINI.md), [.agents/plugins/selune/](.agents/plugins/selune/) | Native plugin bundle (`plugin.json`, `mcp_config.json`, root `hooks.json` with camelCase guard, `rules/AGENTS.md`, `skills/selune/SKILL.md`) | `./adapters/agy/install.sh --target <repo>` |

### 3. Language & Library Plugin Adapters (`plugins/`, `libs/adapter/`)

Full reference: [docs/FORK-AND-PLUGIN-ADAPTERS.md](docs/FORK-AND-PLUGIN-ADAPTERS.md)

- **Language Plugin Adapters ([plugins/language-adapters/](plugins/language-adapters/)):** Draft 2020-12 manifests ([schemas/selune-language-adapter.v1.schema.json](schemas/selune-language-adapter.v1.schema.json)) for **MoonBit** (Tier-0 native reference), **Rust**, **TypeScript**, **Python**, and **Go**, mapping Tree-sitter grammars, LSP servers, SCIP indexers, check/test/prove commands, and how each language maps onto `LogicalDefId`, `InterfaceDigest`, and `BodyDigest`.
- **Library Plugin Adapters ([plugins/library-adapters/](plugins/library-adapters/)):** Draft 2020-12 manifests ([schemas/selune-library-adapter.v1.schema.json](schemas/selune-library-adapter.v1.schema.json)) for `moonbit-core`, `moonbitlang-x`, `threejs-r170`, and `context7-mcp` (`llms.txt`, Context7 MCP, SCIP, and `.mbti`/`.d.ts`/`.pyi` stubs).
- **Enforced Trust Boundary (`libs/adapter/`):** The pure-MoonBit validator rejects any library adapter attempting `authoritative_commit_gate: true` or `prompt_injection_filter: false`. Library docs feed only `llm-wiki/` and `libs/knowledge/` as advisory context; compiler facts and Git source always win. Wasm Component extensibility contracts live in [plugins/wasm-component-guest/wit/world.wit](plugins/wasm-component-guest/wit/world.wit).

---

## Intellectual lineage: what Selûne borrows and what it keeps

| Inspiration | What Selûne adopts | What Selûne intentionally leaves behind |
|---|---|---|
| **Unison** ([The Big Idea](https://www.unison-lang.org/docs/the-big-idea/)) | Content-addressed semantic identity (`InterfaceDigest`, `BodyDigest`, `ClosureDigest`), alpha-normalized body hashes, persistent `LogicalDefId` across recorded renames, and immutable derived stores | Replacing Git files with a binary codebase database; ordinary `.mbt` files in Git stay the sole compiler input |
| **Zerolang** (typed structural edit lineage) | Typed `EditOp` plans (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `RemoveDependency`, `ReplaceFileRegion`), operation log, and read-set replay | Making a semantic graph the primary compiler input |
| **Effect (TypeScript v4)** ([design study](docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md)) | Structured concurrency contracts (`Outcome[A, E]` with cleanup errors, flat chronological `Cause`, `Scope::acquire_release`, `TxRef`/`run_tx` STM) implemented idiomatically in [libs/runtime/](libs/runtime/) | Porting Effect's computation monad or TypeScript fiber runtime wholesale |
| **Neo4j OGS 1.1.0 & SCIP** | One canonical typed ontology vocabulary projected from compiler facts into Draft 2020-12 OGS 1.1.0 documents and binary `.scip` Proto3 indexes ([libs/facts/](libs/facts/), [libs/export/](libs/export/)) | Putting a live graph database server on the critical commit path; embedded SQLite + immutable shards serve all critical queries |
| **Karpathy LLM Wiki & SIM** | Compiled, interlinked Markdown repository wiki (`llm-wiki/`) with immutable raw pointers, chronological rolling log, zero-LLM pure-MoonBit linter, and Self-Improvement Memory (`SIM.md`) | Query-time RAG re-deriving architecture context on every session; wiki stays optional and off the commit path |

---

## Technology stack deep dive

```text
+-----------------------------------------------------------------------------------+
| 5. INTERFACE, ADAPTERS & KNOWLEDGE PLANE (off commit path, fail-open)             |
|    libs/cli · libs/mcp (Stateless MCP 2026-07-28) · libs/adapter · adapters/*     |
|    llm-wiki/ + SIM (pure MoonBit wiki-tool) · optional Graphify (libs/knowledge)  |
+-----------------------------------------------------------------------------------+
| 4. FORMAL ASSURANCE PLANE                                                         |
|    libs/mars (Pure MoonBit MARS 1.0) · Quint 0.35 · Veil/Lean 4.35 · moon prove   |
+-----------------------------------------------------------------------------------+
| 3. SWARM EXECUTION, CONCURRENCY & LANDING PLANE                                   |
|    libs/runtime (Outcome/Scope/TxRef) · libs/cells (Worktrees + Merge-Tree + GC)  |
|    libs/edit (Typed EditOps & Replay) · libs/queue (Speculative Batch Merge)      |
+-----------------------------------------------------------------------------------+
| 2. VERIFICATION, POLICY, CONTEXT & OPERATIONS PLANE                               |
|    libs/evidence (10-Verdict Lattice) · libs/cache · libs/validate (bwrap)        |
|    libs/policy · libs/context (Redacted Packs) · libs/telemetry · crypto_ffi      |
+-----------------------------------------------------------------------------------+
| 1. UNISON-INSPIRED IDENTITY, COMPILER FACT STORE & ONTOLOGY GRAPH PLANE           |
|    libs/toolchain · libs/syntax · libs/identity · libs/facts · libs/export        |
|    (MoonBit 1.0 RC1 .mbti + tree-sitter + SQLite Shards + OGS 1.1.0 + SCIP)       |
+-----------------------------------------------------------------------------------+
```

Full ASCII dependency DAGs across the platform live in [design/ARCHITECTURE-INFRASTRUCTURE.md](design/ARCHITECTURE-INFRASTRUCTURE.md).

### 1. Unison-inspired content-addressed identity (`libs/toolchain`, `libs/syntax`, `libs/identity`)

Hashing an entire definition with one digest forces every caller to recheck and retest whenever a single implementation line changes. Selûne separates six content-addressed identifiers:

| Identifier | Question it answers | Built from |
|---|---|---|
| `LogicalDefId` | Is this the same definition across revisions? | Assigned once; preserved across compiler-resolved `Rename` operations (raw text edits allocate a fresh ID) |
| `InterfaceDigest` | Did what callers can observe change? | Canonical UTF-8 SHA-256 of the definition's compiler `.mbti` entry, visibility, and trait implementations |
| `BodyDigest` | Did the implementation change? | Canonical UTF-8 SHA-256 of the alpha-normalized AST (invariant to whitespace, comments, and local names; equal digests mean equal canonical text, not semantic equivalence) |
| `ClosureDigest` | Did anything in this subject's dependency closure change? | Sorted, deduplicated SHA-256 over `logical\|interface\|body` triples in [libs/identity/closure.mbt](libs/identity/closure.mbt) (separate interface-only build vs. transitive-body test closures are tracked in the benchmark/E2E cache model) |
| `ToolchainDigest` | Was this produced by the exact same compiler and tools? | SHA-256 of pinned [toolchain.lock](toolchain.lock) |
| `RevisionId` | Which accepted or candidate Git tree is this? | Git commit / tree OID |

Syntax parsing runs behind a pinned adapter combining `tree-sitter-moonbit` (`libs/syntax/bridge/mbt_ts_bridge.c`) and all **10** `moon ide` semantic commands (`libs/toolchain`).

### 2. Graphs, ontologies, and code fact stores (`libs/facts`, `libs/export`, `libs/knowledge`, `schemas/`)

Selûne separates compiler-resolved source graphs from LLM-inferred documentation graphs:

1. **Content-addressed Fact Store (`moonbit-source-facts/1`):** `libs/facts` compiles each Git revision into immutable per-package JSON shards (`shards/<sha256>.json`, keyed with dependency interface digests for structural sharing across revisions), a revision manifest, expiring candidate overlays, and an embedded SQLite index (`schemas/fact_store.sql` via `libsqlite3`). Cold historical commits open through private-index `git read-tree` / `checkout-index` (never `git archive`), preserving `export-ignore` paths and isolating parent snapshots.
2. **Typed Ontology Graphs (OGS 1.1.0) & SCIP Proto3 Export:** `libs/export` and `schemas/mbt` project compiler facts into Draft 2020-12 schema-validated **Neo4j OGS 1.1.0** documents (`13` entity types, `12` relationship types, `8` provenance classes; no unqualified `PROVES`), Cypher statements, and **both JSON and binary Proto3 `.scip`** indexes. External Neo4j servers remain optional exploration projections off the commit path.
3. **Optional Non-Code Knowledge Layer (`libs/knowledge`):** Covers design docs, ADRs, and schemas outside `.mbt` code. Graphify outputs are keyed by `(doc_hash, model, prompt_version)` and emit `DESCRIBES` edges tagged `llm_inferred` behind a path gate that forbids `.mbt` files and `held_out_tests/`. If stale or missing, tasks proceed on compiler facts.

### 3. Structured concurrency runtime (`libs/runtime`)

**Design study:** [docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md](docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md)

`libs/runtime` adopts Effect v4's structured-concurrency contracts idiomatically in MoonBit without porting the Effect computation monad:

- `Outcome[A, E]` distinguishes `Success(A)`, `Failure(E)`, `FailureWithCleanup(E, Array[CleanupFailure])`, `Interrupted(CancelReason)` (including `Interrupted(TimedOut)`), and `Defect`, paired with a flat chronological `Cause` list so primary failures and cleanup failures are never lost.
- `ResourceScope` / `Scope::acquire_release` and `bracket_protected` register finalizers at acquisition time, shield cleanup from cancellation with bounded deadlines, and supervise external OS process groups (`libs/runtime/host_proc/`).
- `TxRef` and `run_tx` provide composable software transactional memory for shared state transitions, while explicit `ValidationServices` parameter records let `libs/sim` swap in deterministic simulated clocks, traces, and fault injectors.

### 4. Structured edits, read-set concurrency, and the speculative merge queue (`libs/edit`, `libs/queue`, `libs/cli`)

- **Typed `EditOp` plans (`libs/edit`):** Candidates submit structured operations (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `RemoveDependency`, `ReplaceFileRegion`) paired with their `read_set` (`InterfaceDigest` / `BodyDigest` values observed while authoring the change). Landed operations persist in an operation log.
- **Worked example — two agents, one package:** Agent 1 renames a helper with `moon ide rename`. Agent 2, starting from the same base commit, replaces the body of a caller referencing the old name. Text patching conflicts; Selûne detects the changed `InterfaceDigest`, replays Agent 2's `ReplaceBody` onto the new head, applies the logged `Rename` inside Agent 2's body, re-runs only affected tests, and lands both cleanly.
- **Speculative batching & `O(log N)` bisection (`libs/queue`):** Compatible candidates validate together once and bisect on failure. Production `libs/cli/cmd/` (`agentic commit`) routes directly through the verified MoonBit `CommitQueue`, supports multi-module monorepos (`--module` and child `moon.mod` auto-discovery), builds full-tree Git commits (`read-tree` + `update-index` + `write-tree` preserving symlinks and `export-ignore`), and writes atomic WAL journals before `update-ref` for idempotent crash recovery and revert.

### 5. Worktree cells, object-store convergence, and 8-step Mark-and-Sweep GC (`libs/cells`, `libs/validate`)

**Formal spec:** [spec/cell_lifecycle.qnt](spec/cell_lifecycle.qnt) & [spec/cell_lifecycle_proofs.lean](spec/cell_lifecycle_proofs.lean) · **Integration guide:** [docs/WORKTREE-CELLS-INTEGRATION.md](docs/WORKTREE-CELLS-INTEGRATION.md)

Git's default pruning timers (three months for missing worktree metadata, two weeks for unreachable objects) cause disk exhaustion under parallel agent work, while branch-per-agent workflows create hundreds of stale branches. Selûne isolates every agent in a locked detached **Worktree Cell** managed by pure-MoonBit `libs/cells/cmd/` (wired directly to `libs/cells/*.mbt`):

```text
                       +---------------------------------------+
                       |  Trusted Supervisor & Bare Hub        |
                       |  hub.git (protected refs/heads/main)  |
                       |  SQLite lease & monotonic fence table |
                       +----------+-----------------+----------+
                                  |                 |
       RO object alternate        |                 |        RO object alternate
       + btrfs CoW _build/.mooncakes                v        + btrfs CoW _build/.mooncakes
                  +-----------------------+   +-----------------------+
                  |  Cell A (detached)    |   |  Cell B (detached)    |
                  |  private .cell_objects|   |  private .cell_objects|
                  |  bwrap (--unshare-all)|   |  bwrap (--unshare-all)|
                  +-----------+-----------+   +-----------+-----------+
                              |  submit -> refs/candidates/<cell>
                              +-----------> + <-----------+
                                            |
              Zero-checkout convergence: git merge-tree --write-tree in hub.git
              -> freeze ordered (candidate_id, commit_sha) batch receipt
              -> checkout ONLY into queue-owned validation_slots pool (bwrap)
              -> recheck frozen SHAs -> atomic git update-ref refs/heads/main
```

- **Isolation, lifecycle, and zero branch sprawl:** Every cell uses `git worktree add --detach --lock` (zero branches per cell), a private `GIT_OBJECT_DIRECTORY` (`<cell>/.cell_objects`) with a read-only shared alternate into `hub.git`, and btrfs CoW reflink seeding for `_build/` and `.mooncakes/`. Cells move through explicit CAS-versioned states (`created` -> `running` -> `submitted` | `abandoned` -> `sealed` -> `reclaimed`). Only the supervisor renews leases (`renew-lease`); work submits by create-only ref (`refs/candidates/<cell>`). Unresolvable merge conflicts return as fresh cells rather than mutating active ones. (Jujutsu `jj` workspaces are a documented alternative in the worktree architecture paper for teams not standardized on Git.)
- **Sandboxing & convergence:** Untrusted cell runs and queue-owned `validation_slots` run inside network-disabled Linux `bwrap --unshare-all` namespaces with cgroup/rlimit caps (`libs/validate/cmd/`). `git merge-tree --write-tree` merges candidates inside `hub.git`'s object store with zero checkout; before atomic `update-ref refs/heads/main`, the supervisor rechecks every frozen `(candidate_id, commit_sha)` pair.
- **8-step idempotent Mark-and-Sweep GC:** GC retains cells covered by active leases, `main` history, waiting candidates, or retention holds. Reclaimable cells run: (1) `cgroup.kill` + fail-closed `populated 0` check (starting cells stay protected until cgroup observation succeeds), (2) salvage dirty/untracked files to `refs/salvage/<cell>` (recovering existing salvage refs across crashes), (3) monotonic-fenced `git worktree unlock` with crashed-collector lease takeover, (4) atomic same-volume `mv` into `.trash/<cell>.<pid>`, (5) `git worktree prune`, (6) delete `.trash/<cell>.<pid>` (reclaiming private `<cell>/.cell_objects` immediately without `git gc --prune=now` while live cells exist), (7) delete landed/rejected candidate and expired salvage refs, (8) mark `reclaimed` in SQLite and run two-way reconciliation with SQLite re-check that never touches unmanaged human worktrees.

### 6. Non-upgradable evidence, integrity policy, context packs, crypto FFI, and telemetry

- **10-verdict evidence lattice (`libs/evidence`, `libs/cache`):** Every check records `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`. Timeouts, missing solvers, and sandbox failures never upgrade to pass/proved; at least 1% of cache hits are re-run for drift detection.
- **Integrity policy & immutable `held_out_tests/` (`libs/policy`):** Blocks deleted/skipped tests, weakened contracts, and edits to held-out suites, supports an independent reviewer who never sees the implementation diff (`saw_implementation_diff: false`), and runs scoped `bwrap` mutation testing.
- **Bounded context packs (`libs/context`):** Enforces hard total token budgets (`actual_tokens <= token_budget`), unified secret redaction, delimited untrusted-text injection fencing, and SHA-256-authenticated expansion handles.
- **Cryptography & telemetry (`libs/crypto_ffi`, `libs/telemetry`):** Pure MoonBit SHA-256 (`moonbitlang/x/crypto`) runs on every target; optional keyed HMAC FFI (`libs/crypto_ffi`) is implemented as a C-ABI library with generation-counted handles and zeroize-on-free (note: the original architecture spec proposed binding an audited Rust/C library such as `libcrux` or `aws-lc`). `libs/telemetry` writes OTel-compatible JSONL trace spans and metric snapshots (not live OTLP push).

### 7. Formal assurance ladder and pure-MoonBit MARS 1.0 (`libs/mars`, `mars-next/`, `spec/`, `libs/sim`)

**Interactive 3D Orrery:** **[Open MARS Proof Orrery (3D)](https://charleshoskinson.github.io/selune/mars-3d/)** ([source](mars-site/)) · **Guide:** [docs/MARS.md](docs/MARS.md)

1. **Deterministic Simulation Testing (`libs/sim`):** 1,000,000 fault-injected schedules plus 34 Quint ITF traces (335 states) replayed deterministically against `CommitQueue`.
2. **MARS Level 1 — Bounded Search (Quint 0.35.0):** Simulation, reachability witnesses, and deliberate mutant matrices (each mutant must violate *exactly* its declared invariants). Never discharges a proof obligation.
3. **MARS Level 2 — Inductive Model Proofs (Veil 2.0 + Lean 4.35.0):** Reproducible via `(cd spec && lake build)` (`1293` jobs, `0 sorry`, standard axioms `[propext, Classical.choice, Quot.sound]`).
4. **MARS Level 3 — Implementation Refinement & Live `moon prove` (Why3 + Z3 5.3.3 / CVC5 1.4.2):** Verifies pure-MoonBit kernels by exact named obligation identity; `moon prove` stays advisory by default on merge queues (`strict_proof_gate` opt-in). Unproved obligations stay explicitly typed as `OWED` or `open`.

MARS 1.0 (`libs/mars/`, `./bin/selune mars`) is 100% pure MoonBit with zero Selûne-specific identifiers, pins `sha256-ears-utf8-v1:` digests on DrWatt EARS requirements, and emits deterministic `stale-source` diagnostics on any requirement edit.

### 8. Repository LLM wiki and Self-Improvement Memory (`llm-wiki/`, `libs/knowledge/wiki.mbt`)

**Guide:** [docs/WIKI-LLM-WORKFLOW.md](docs/WIKI-LLM-WORKFLOW.md) · **Wiki:** [llm-wiki/wiki/index.md](llm-wiki/wiki/index.md) · **SIM:** [llm-wiki/SIM.md](llm-wiki/SIM.md)

`llm-wiki/` maintains compiled, interlinked Markdown pages backed by immutable raw source pointers (`raw/SOURCES.tsv`), an append-only chronological `wiki/log.md`, and Self-Improvement Memory (`SIM.md`) tracking root causes, edits, quantitative predictions, and live metric collectors. All linting, indexing, querying, and SIM collection run offline with zero LLM calls and zero Python via pure MoonBit [llm-wiki/tools/wiki-tool](llm-wiki/tools/wiki-tool) (`./bin/selune wiki`), exposed read-only over MCP (`agentic_wiki_{index,lint,query}`). Git source always overrides wiki prose.

### 9. Stateless MCP 2026-07-28 gateway and controlled A–G benchmark (`libs/mcp`, `benchmark/`)

- **Stateless MCP 2026-07-28 (`libs/mcp/bin/agentic-mcp.mjs`):** Zero in-memory session state, strict HTTP `Origin` validation, canonicalized repo-root allowlists, recursive JSON Schema validation before dispatch, and per-principal `read_only` versus `publisher` bearer-token RBAC across 20 deterministic tools (verified by pure-MoonBit `libs/mcp/cmd/test_stateless/` across `10/10` groups, `117/117` assertions).
- **Controlled Paired A–G Benchmark (`benchmark/mbt/`, `reports/`):** Pure MoonBit native harness running **6 live arms (`A` ripgrep, `B` +`moon ide`, `C` SQLite fact store, `D` +context packs, `E` +Graphify, `G` full stack) × 9 task kinds × 3 workloads (`cold`, `warm`, `churn`) × 5 independent seeds = 810 deterministic paired trials**. Arm `F` (Neo4j OGS) is explicitly labeled `NOT_MEASURED_OFFLINE`, multi-agent fleet scale (`10/100/1,000`) is modeled analytically rather than run live, and task acceptance uses a seeded recall-threshold sensitivity model (`MEASURED_LIVE`, `ESTIMATED_FROM_BYTES`, `SENSITIVITY_MODEL`, `NOT_MEASURED_OFFLINE`). Under the decision rule, Graphify raised retrieval recall (~95%) while staying opt-in on cost.

---

## Limits and trust boundary

Full inventory: [docs/TRUSTED-BASE.md](docs/TRUSTED-BASE.md) · Engineering log: [docs/SELUNE-IMPROVEMENTS-LOG.md](docs/SELUNE-IMPROVEMENTS-LOG.md)

- **Open formal scope:** Level 2 Lean/Veil proofs verify the formal Quint state machines (`commit_queue.qnt`, `cell_lifecycle.qnt`); full MoonBit implementation refinement (`QueueImplementation`) remains an explicit Level 3 open obligation, and SelûneCraft v2 Level 2 Veil/Lean proofs stay open.
- **Trusted translation & tooling:** Inductive model proofs trust the Quint-to-Veil translation, Lean 4.35.0 kernel, MoonBit 1.0 RC1 compiler, Linux `bwrap`/cgroups, `git`, `libsqlite3`, and minimal POSIX C FFI stubs (`proc_stub.c` / `cells_stub.c`).
- **`moon prove` maturity:** `moon prove` is experimental, defaults to advisory evidence (not a hard merge gate), and reasons over mathematical integers unless the machine-int prelude override is run.
- **Cryptography & signing keys:** `libs/crypto_ffi` uses a hand-written C-ABI HMAC/SHA-256 implementation rather than an audited library (`libcrux`/`aws-lc`), and local attestations/manifests currently use symmetric HMAC. Production multi-tenant deployments require asymmetric signing keys behind an HSM or foreign-interface boundary.
- **Held-out guard vs. server-side enforcement:** `scripts/selune-guard-held-out.sh` is a client-side, pattern-based defense-in-depth guardrail (evadable by adversarial shell obfuscation), and the active worktree cell `bwrap` sandbox mounts the working tree writable so agents can edit code. Authoritative enforcement of `held_out_tests/` immutability and test/proof anti-weakening lives in the server-side `libs/policy` diff/integrity gate evaluated before any landing onto `main`.
- **Measurement scope:** All benchmarks, cell gates, and verification runs were measured on a single Linux host (`btrfs`, `bwrap`, `z3`). Fleet concurrency scale and live multi-model LLM agent costs are modeled rather than benchmarked across live LLM APIs.

---

## Verification status

Reproducible locally (Linux with `bwrap` and `btrfs` required for sandbox/CoW checks; `z3` or `cvc5` required for `moon prove`):

| Area | Measured result | Reproduce command |
|---|---|---|
| Zero-Python codebase | `0` `.py` files and `0` Python shebangs across the repository (all pure MoonBit 1.0 RC1) | `find . -name '*.py' -not -path './.git/*' -not -path '*/_build/*' -not -path './tools/vendor/*' -not -path '*/node_modules/*'` |
| Core MoonBit libraries | 22 libraries (`libs/`) passing `--deny-warn` across `native` (plus `wasm` and `js` for portable packages) | `./bin/selune test` |
| Live `moon prove` (Z3 5.3.3) | `76` Z3 goals proved (`12/12` packages) across `libs/{queue,cells,toolchain,facts,policy,context,cli}/proofs`, `llm-wiki`, `benchmark`, `site`, `ledgerflow`, and `selunecraft` (`8/8` survival kernel) | `./bin/selune prove all` |
| Protocol models & Lean 4.35.0 | `18/18` Lean proofs (`0 sorry`, `cd spec && lake build`: `1293` jobs), `11.44M` Veil states, `1M` DST schedules, Quint `cell_lifecycle_gc_hardened` (500 samples, `0` violations) | `(cd spec && lake build)` and `quint test spec/*.qnt` |
| Pure-MoonBit Worktree Cells & Sandbox | `16/16` host gates (incl. 1,000 concurrent cells & all 5 Opus GC race regressions), `312` live Quint conformance states, `14/14` live `bwrap` escape tests | `./bin/selune cells verify-gates` |
| Pure-MoonBit MARS 1.0 | `23/23` native tests, `self-test` PASS, `10/10` checklist steps PASS (verified with zero Python on `PATH`) | `./bin/selune mars self-test` |
| Fork & 5 Agent CLI Adapters | `libs/adapter` `13/13 × 3`, `5/5` schema & installer checks, `18/18` cleared-env `PreToolUse` hook tests, `117/117` pure-MoonBit stateless MCP assertions | `./bin/selune adapter list plugins` |
| Paired A–G Benchmark & E2E | `810` deterministic trials (`6 × 9 × 3 × 5`, Arm F offline) and `5/5` LedgerFlow E2E stages (`--inject-failure` exits nonzero) | `./bin/selune e2e` and `./bin/selune bench` |
| Wiki, SIM, Websites & SelûneCraft v2 | `29` wiki pages / `4` SIM entries (`0` failures, `0` orphans); `0` console/page/HTTP/overflow errors across docs, 3D orrery, launcher, and SelûneCraft v2 (23/23 ElevenLabs MP3 cues decoded) | `./bin/selune wiki lint`, `./bin/selune verify-site`, `./bin/selune verify-mars-site` |

---

## Showcase: SelûneCraft v2

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/selunecraft-launcher.html">
    <img src="games/selunecraft/assets/selunecraft-v2-keyart.png" alt="SelûneCraft v2 panoramic key art — Moonstone Shrine overlooking Moonmeadow, Silverpine Highlands, and Starlight Canyon" width="680">
  </a>
</p>

**SelûneCraft v2** ([games/selunecraft/](games/selunecraft/)) is a playable Survival and Creative voxel game built in pure MoonBit 1.0 RC1 as a full-stack dogfood test of Selûne itself (authored from DrWatt EARS `SC2-001..SC2-016`, OpenSpec, Quint + 2 mutants, and a 27-row MARS 1.0 ledger):

- **Verified Survival Kernel & Gameplay:** Pure-`Int` `src/survival/kernel/` (`8/8` `moon prove` Z3 goals) powering Survival/Creative modes, health/hunger/oxygen/fall damage/respawn, 36-slot inventory, 27-slot Moonstone Chests, 2×2 & 3×3 crafting (24+ recipes, 4 tool tiers), Silverfire Furnace smelting, hold-to-break 4-stage mining, 32 blocks across 3 biomes (Moonmeadow, Silverpine Highlands, Starlight Canyon) with caves, 4 ore bands, flowing water, gravity sand, torches, doors, 4 living mobs with A* pathfinding & combat, 8 Selûne lunar phases, and `selunecraft-save/2` delta saves (`470` bytes fresh).
- **WebGL2, ElevenLabs Studio Audio & GPT Artwork:** 9-pass WebGL2 renderer (stride-11 sky + block lighting, 256×256 8×8 atlas, cutout pass, instanced mobs/items, crack decals), 23 mastered ElevenLabs audio cues (`music_v2_5` + `eleven_text_to_sound_v3`) in a 3-bus HRTF spatial Web Audio mixer with 4s dusk/dawn crossfade and 800 Hz underwater low-pass, and GPT-6.2-Sol key art & biome preset cards.
- **Play online:** [Open the SelûneCraft v2 Launcher](https://charleshoskinson.github.io/selune/selunecraft-launcher.html) · [Play Straight in Your Browser](https://charleshoskinson.github.io/selune/play/) · [Live GPU Playtest Report](games/selunecraft/V2-PLAYTEST-REPORT.md)
- **Launch locally:** `./bin/selune play` (or `./games/selunecraft/play.sh`; see [games/selunecraft/README.md](games/selunecraft/README.md))

---

## Repository map

| Entry point | Purpose |
|---|---|
| [bin/selune](bin/selune), [Makefile](Makefile), [justfile](justfile), [Containerfile](Containerfile) | Unified zero-Python CLI entry point, task recipes, and sealed OCI image |
| [adapters/](adapters/), [plugins/](plugins/), [AGENTS.md](AGENTS.md), [llms.txt](llms.txt) | Custom native adapters for Grok, Codex, Claude Code, Muse, and `agy`; Language & Library plugin manifests; universal fork discovery |
| [scripts/doctor.sh](scripts/doctor.sh), [scripts/selune-init.sh](scripts/selune-init.sh), [scripts/selune-guard-held-out.sh](scripts/selune-guard-held-out.sh) | Tiered environment diagnostics, instant fork bootstrapper, and shared `PreToolUse` held-out test guard |
| [libs/](libs/) | 22 pure-MoonBit libraries (`toolchain`, `syntax`, `identity`, `facts`, `export`, `edit`, `evidence`, `cache`, `validate`, `runtime`, `queue`, `cells`, `sim`, `policy`, `context`, `knowledge`, `mars`, `adapter`, `cli`, `mcp`, `telemetry`, optional C-ABI `crypto_ffi`) |
| [mars-next/](mars-next/) & [mars-site/](mars-site/) | MARS 1.0 specification, EBNF grammar, schemas, Lean auditor, worked examples, and 3D Celestial Proof Orrery ([live](https://charleshoskinson.github.io/selune/mars-3d/)) |
| [beta-app/ledgerflow/](beta-app/ledgerflow/) & [examples/hello-selune/](examples/hello-selune/) | Seven-package reference application with `held_out_tests/` and 60-second onboarding starter |
| [spec/](spec/), [specifications/](specifications/), [openspec/](openspec/) | Quint/Veil/Lean 4 models (`spec/lakefile.toml`), DrWatt EARS requirements, and OpenSpec packages |
| [llm-wiki/](llm-wiki/) | Compiled repository LLM wiki, rolling log, pure-MoonBit `tools/wiki-tool`, and `SIM.md` |
| [design/](design/) & [site/](site/) | Design Language v2, Material 3 tokens, brand artwork, ASCII architecture diagrams, and GitHub Pages portal ([live](https://charleshoskinson.github.io/selune/)) |
| [games/selunecraft/](games/selunecraft/) | Standalone pure-MoonBit SelûneCraft v2 WebGL2 game, verified kernel, `held_out_tests/`, ElevenLabs audio, launcher, and artwork |
| [benchmark/](benchmark/), [reports/](reports/), [schemas/](schemas/), [docs/](docs/) | Pure-MoonBit paired A–G benchmark & E2E verifier, Draft 2020-12 schemas & native validator (`schemas/mbt/`), [TRUSTED-BASE.md](docs/TRUSTED-BASE.md), and [SELUNE-IMPROVEMENTS-LOG.md](docs/SELUNE-IMPROVEMENTS-LOG.md) |

---

## Contributing, security, and license

Start with `./bin/selune hello`, pick a module under [libs/](libs/) or an open obligation in [mars-next/examples/](mars-next/examples/), and verify changes with `./bin/selune test <lib>`, `./bin/selune mars self-test`, `./bin/selune prove all`, and `./bin/selune wiki lint`. Read [CONTRIBUTING.md](CONTRIBUTING.md) for pull-request standards and [SECURITY.md](SECURITY.md) for vulnerability reporting and security boundaries.

Selûne is released under the [Apache License 2.0](LICENSE). Third-party notices for vendored libraries, fonts, and schemas appear in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
