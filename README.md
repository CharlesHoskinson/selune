<p align="center">
  <img src="design/art/selune/01-selune-hero-emblem.png" alt="Selûne" width="380">
</p>

<h1 align="center">Selûne</h1>

<p align="center">
  Unison-inspired content-addressed identity, typed code ontologies, structured concurrency, isolated Git worktree cells, pure-MoonBit formal obligations (MARS 1.0), and a repository LLM wiki for fleets of coding agents on MoonBit.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-blue.svg" alt="Apache-2.0 License"></a>
  <a href="https://github.com/CharlesHoskinson/selune/actions/workflows/pages.yml"><img src="https://github.com/CharlesHoskinson/selune/actions/workflows/pages.yml/badge.svg" alt="GitHub Pages"></a>
  <a href="toolchain.lock"><img src="https://img.shields.io/badge/MoonBit-1.0%20RC1-38BDF8.svg" alt="MoonBit 1.0 RC1"></a>
</p>

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/"><strong>Documentation</strong></a> ·
  <a href="https://charleshoskinson.github.io/selune/mars-3d/"><strong>MARS Proof Orrery (3D)</strong></a> ·
  <a href="https://charleshoskinson.github.io/selune/selunecraft-launcher.html"><strong>SelûneCraft Launcher</strong></a> ·
  <a href="https://charleshoskinson.github.io/selune/play/"><strong>Play in Browser</strong></a> ·
  <a href="#quickstart"><strong>Quickstart</strong></a> ·
  <a href="#technology-stack-deep-dive"><strong>Stack Deep Dive</strong></a> ·
  <a href="CONTRIBUTING.md"><strong>Contributing</strong></a>
</p>

With agent fleets, writing code is cheap. The scarce resources are validation compute, human review attention, trustworthy evidence, and context tokens. Selûne lets dozens to thousands of coding agents modify one **MoonBit 1.0 RC1** repository concurrently while keeping ordinary Git source as the sole human-reviewable authority.

Every piece derived from source — compiler fact shards, ontology graphs, context packs, validation evidence, and caches — is an immutable, content-addressed build output. Nothing derived is edited by hand, and nothing optional sits in the path that decides whether a change lands.

---

## Quickstart

Clone the repository and verify the core MoonBit toolchain and pure-MoonBit MARS 1.0 compiler on Linux, macOS, or WSL2.

```bash
git clone https://github.com/CharlesHoskinson/selune.git
cd selune

# Install MoonBit if not already present and verify version 1.0 RC1
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
export PATH="$HOME/.moon/bin:$PATH"
moonc --version

# Inspect local toolchain readiness (exits 0 once Tier 0 tools are present)
./bin/selune doctor

# Run the guided starter: check, test, prove (when Z3/CVC5 exists), and MARS check
./bin/selune hello

# Check a worked MARS 1.0 obligation module with the native MoonBit compiler
./bin/selune mars check mars-next/examples/token_escrow/obligations.mars
```

Expected output from the final command:

```text
OK module=TokenEscrow rows=12 diagnostics=0 stale_sources=0
```

> **Where Python is used:** MARS 1.0 is pure MoonBit ([libs/mars/](libs/mars/)). Optional host tooling (`llm-wiki/tools/lint.py`, `libs/cells/runner/`, `libs/cli/bin/agentic`, and benchmark harnesses) uses Python 3.11 or newer.

<details>
<summary><strong>Tier 1: Local agent workflow, worktree cells, and stateless MCP (Linux or WSL2 recommended)</strong></summary>

Requires Git 2.38+ (`git merge-tree --write-tree`), Node.js 22+ (pinned `26.13.1` in [toolchain.lock](toolchain.lock)), Python 3.11+, and `bwrap` on Linux for hermetic sandboxing.

```bash
./bin/selune setup-vendor
./bin/selune setup-vendor --verify-only
./bin/selune doctor --strict-tier 1
./bin/selune e2e
./bin/selune agentic --help
./bin/selune mcp --help
```

</details>

<details>
<summary><strong>Tier 2: Formal verification stack (optional)</strong></summary>

Requires Z3 5.3.3 or CVC5 1.4.2 for `moon prove`, Quint 0.35.0, Veil 2.0, and Lean 4.35.0 via `elan`.

```bash
./bin/selune doctor --strict-tier 2
./bin/selune prove
quint typecheck spec/commit_queue.qnt
quint test spec/commit_queue_test.qnt
```

</details>

Run `make help` or `./bin/selune --help` for every command, and see [docs/DEVEX-ONBOARDING.md](docs/DEVEX-ONBOARDING.md) for the Linux, WSL2, and macOS portability matrix.

---

## Intellectual lineage: what Selûne borrows and what it keeps

Selûne synthesizes ideas from five distinct systems while preserving Git and MoonBit source as the only editable authority:

| Inspiration | What Selûne borrows | What Selûne intentionally leaves behind |
|---|---|---|
| **Unison** ([The Big Idea](https://www.unison-lang.org/docs/the-big-idea/)) | Content-addressed semantic identity (`InterfaceDigest`, `BodyDigest`, `ClosureDigest`), name-independent alpha-normalized body hashes, persistent `LogicalDefId` across renames, and immutable content-addressed artifact stores | Replacing Git files with a proprietary binary codebase database; ordinary reviewable `.mbt` files in Git remain the compiler input |
| **Zerolang** | Typed structural `EditOp` operations (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`) and stale-edit read-set rejection | Making the semantic graph the primary compiler input |
| **Effect (TypeScript v4)** | Multi-reason typed `Outcome[A, E]` / `Cause` algebra, lexical `Scope`s, guaranteed `acquireRelease` finalizers, `TRef` STM transactions, and bounded backpressure queues ([libs/runtime/](libs/runtime/)) | Porting TypeScript's full Effect fiber runtime wholesale; Selûne builds these primitives idiomatically on MoonBit's checked errors and structured concurrency |
| **Neo4j OGS 1.1.0 & SCIP** | One canonical typed ontology vocabulary projected from compiler facts into Draft 2020-12 OGS 1.1.0 graphs and SCIP indexes ([libs/facts/](libs/facts/), [libs/export/](libs/export/)) | Putting a live graph database server on the critical correctness or commit path; embedded SQLite + immutable shards serve all critical queries |
| **Karpathy LLM Wiki & SIM** | Compiled, interlinked Markdown repository wiki (`llm-wiki/`) with immutable raw pointers, chronological rolling log, zero-LLM structural lint, and Self-Improvement Memory (`SIM.md`) | Query-time RAG re-deriving architecture context on every session; wiki stays strictly optional and off the commit path |

---

## Technology stack deep dive

```text
+---------------------------------------------------------------------------------+
| 5. INTERFACE & KNOWLEDGE PLANE (off commit path, fail-open)                     |
|    libs/cli · libs/mcp (Stateless MCP 2026-07-28) · llm-wiki/ + SIM · Graphify  |
+---------------------------------------------------------------------------------+
| 4. FORMAL ASSURANCE PLANE                                                       |
|    libs/mars (Pure MoonBit MARS 1.0) · Quint 0.35 · Veil/Lean 4.35 · moon prove |
+---------------------------------------------------------------------------------+
| 3. SWARM EXECUTION, CONCURRENCY & LANDING PLANE                                 |
|    libs/runtime (Outcome/Scope/STM) · libs/cells (Worktrees + Convergence + GC) |
|    libs/edit (Typed EditOps & Replay) · libs/queue (Speculative Batch Merge)    |
+---------------------------------------------------------------------------------+
| 2. VERIFICATION, POLICY, CONTEXT & OPERATIONS PLANE                             |
|    libs/evidence (10-Verdict Lattice) · libs/cache · libs/validate (bwrap)      |
|    libs/policy · libs/context (Redacted Packs) · libs/telemetry · crypto_ffi    |
+---------------------------------------------------------------------------------+
| 1. UNISON-INSPIRED IDENTITY, COMPILER FACT STORE & ONTOLOGY GRAPH PLANE         |
|    libs/toolchain · libs/syntax · libs/identity · libs/facts · libs/export      |
|    (MoonBit 1.0 RC1 .mbti + tree-sitter + SQLite Shards + OGS 1.1.0 + SCIP)     |
+---------------------------------------------------------------------------------+
```

Full ASCII dependency DAGs across all 21 MoonBit libraries live in [design/ARCHITECTURE-INFRASTRUCTURE.md](design/ARCHITECTURE-INFRASTRUCTURE.md).

### 1. Unison-inspired content-addressed identity (`libs/toolchain`, `libs/syntax`, `libs/identity`)

If a platform hashes an entire definition with one digest, changing one line inside a function body forces every downstream caller to be rechecked and retested. Borrowing Unison's split between names, types, and implementations — without leaving Git — Selûne assigns six distinct content-addressed identifiers to answer six separate questions:

| Identifier | Question it answers | Built from |
|---|---|---|
| `LogicalDefId` | Is this the same definition across revisions? | Assigned once; preserved across compiler-resolved `Rename` operations |
| `InterfaceDigest` | Did what callers can observe change? | Canonical UTF-8 SHA-256 of the definition's compiler `.mbti` interface entry |
| `BodyDigest` | Did the implementation change? | Canonical UTF-8 SHA-256 of the alpha-normalized implementation AST (invariant to local variable renaming, sensitive to literals, operators, and member names) |
| `ClosureDigest` | Did anything this depends on change? | Split into interface-only `build_closure` (compilation cache) and transitive-body `test_closure` (test/proof cache) |
| `ToolchainDigest` | Was this produced by the exact same compiler and tools? | SHA-256 of pinned [toolchain.lock](toolchain.lock) (`moonc`, `moon`, `core`, `moonbitlang/x`, parsers, provers) |
| `RevisionId` | Which accepted or candidate Git tree is this? | Git commit / tree OID |

Syntax parsing runs behind a pinned adapter combining `tree-sitter-moonbit`, `moonbitlang/parser`, and all nine `moon ide` semantic commands (`libs/toolchain`, `libs/syntax`). Because every derived shard, manifest, context pack, and evidence receipt carries these digests, immutable artifacts cache and replicate safely across thousands of concurrent readers.

### 2. Graphs, ontologies, and code fact stores (`libs/facts`, `libs/export`, `libs/knowledge`, `schemas/`)

Selûne keeps **compiler-resolved source graphs** strictly separate from **LLM-inferred documentation graphs**:

1. **Content-addressed Fact Store (`moonbit-source-facts/1`):** `libs/facts` compiles each Git revision into immutable per-package JSON shards (`shards/<sha256>.json`), a revision manifest, and an embedded SQLite relational index (`schemas/fact_store.sql`). No database server sits in the correctness path. Cold historical queries open commits through private-index `git read-tree` / `checkout-index` (never `git archive`), preserving tracked `export-ignore` files and isolating parent snapshots from child-commit symbols.
2. **Typed Ontology Graphs (Neo4j OGS 1.1.0) and SCIP Export:** `libs/export` projects compiler facts into:
   - **Neo4j Ontology Graph Specification (OGS 1.1.0):** Draft 2020-12 schema-validated ontology documents (`schemas/vendor/ogs-1.1.0.schema.json`) mapping typed nodes (`Package`, `Definition`, `Interface`, `TestSuite`, `Requirement`, `Obligation`, `Evidence`) and edges (`CONTAINS`, `DEPENDS_ON`, `IMPLEMENTS`, `COVERS`, `VERIFIES`). External Neo4j instances are optional projections for shared exploration, never required for commit safety.
   - **SCIP Indexes:** Deterministic symbol/reference indexes for IDE and cross-repo navigation.
3. **Optional Non-Code Knowledge Layer (`libs/knowledge`):** Covers design docs, ADRs, schemas, and prose that compiler indexes cannot see. An optional Graphify adapter emits `DESCRIBES` edges tagged `llm_inferred` behind a strict path gate that forbids `.mbt` code and `held_out_tests/`. If stale, corrupt, or missing, the layer fails open and tasks proceed on compiler facts.

### 3. Structured concurrency runtime (`libs/runtime`)

**Design study:** [docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md](docs/effect-concurrency-study/EFFECT-CONCURRENCY-FOR-MOONBIT.md)

Agent orchestrators break when abandoned candidates leak background processes, swallow cancellation signals, or corrupt shared queues on timeout. `libs/runtime` implements Effect v4's core structured concurrency abstractions natively in MoonBit:

- **Typed multi-reason `Outcome[A, E]` and `Cause` algebra:** Separates `Success(A)`, typed domain `Failure(E)`, unexpected `Defect`, cooperative `Interrupted`, and `Timeout` into composable sequential/parallel `Cause` trees so supervisors never lose root causes or cleanup failures.
- **Lexical `Scope`s and supervised OS process groups:** Every fiber and external command runs inside a lexical scope. Scope exit joins active work within a bounded deadline and kills surviving process groups cleanly even after pipes close.
- **Bracketed `acquireRelease` finalizers:** Locks, worktree handles, validation slots, and database connections run guaranteed finalizers on interruption or timeout; late finalizers execute or fail explicitly.
- **Software Transactional Memory (`TRef` / atomic STM) and bounded backpressure:** Queue state, validation slots, and lease counters update through composable `TRef` transactions that read staged writes and roll back atomically on abort, paired with bounded queues, semaphores, and retry schedules.

### 4. Structured edits, read-set concurrency, and the speculative merge queue (`libs/edit`, `libs/queue`, `libs/cli`)

A single compare-and-swap on the workspace revision invalidates every other agent in flight whenever one commit lands. Selûne replaces text patching with typed operations and semantic replay:

- **Typed `EditOp` plans (`libs/edit`):** Candidates submit structured operations (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `ReplaceFileRegion`) paired with their `read_set` (every definition's `InterfaceDigest` / `BodyDigest` observed while authoring the edit). Landed operations stay in an operation log.
- **Worked example — two agents, one package:** Agent 1 renames a helper function (`moon ide rename`). Agent 2, working from the exact same base commit, replaces the body of a caller using the old helper name. As text patches, these conflict. In Selûne, Agent 1 lands first; Agent 2's read-set check detects the helper's changed `InterfaceDigest`, replays Agent 2's `ReplaceBody` onto the new head, automatically applies the logged `Rename` to the reference inside Agent 2's new body, re-runs only the affected tests (cache hits for everything else), and lands both. Neither agent is asked to resolve anything.
- **Speculative batching and `O(log N)` bisection (`libs/queue`):** Compatible candidates merge into one speculative batch validated once. On failure, binary bisection isolates the exact failing candidate while preserving passing siblings.
- **Full-tree atomic CAS and WAL-journaled revert (`libs/cli`):** Publication builds candidate trees from the complete parent Git tree (`git read-tree` + `update-index` + `write-tree`), preserving untouched tracked files, modes, `export-ignore` paths, and symlinks (`120000`). Both commit and revert write an atomic write-ahead journal (`.agentic/journal/<landing_id>.json`) before `update-ref`, making crash recovery idempotent and recording evidence supersession without mutating prior receipts.

### 5. Worktree cells, object-store convergence, and 8-step Mark-and-Sweep GC (`libs/cells`, `libs/validate`)

**Formal spec:** [spec/cell_lifecycle.qnt](spec/cell_lifecycle.qnt) & [spec/cell_lifecycle_proofs.lean](spec/cell_lifecycle_proofs.lean) · **Integration guide:** [docs/WORKTREE-CELLS-INTEGRATION.md](docs/WORKTREE-CELLS-INTEGRATION.md)

Git's default pruning schedules (three months for missing worktree metadata, two weeks for unreachable objects) cause runaway disk exhaustion at swarm scale, while ad-hoc cleanup scripts risk deleting active work. Selûne isolates every agent inside a managed **Worktree Cell**:

```text
                       +---------------------------------------+
                       |  Trusted Supervisor & Bare Hub        |
                       |  hub.git (protected refs/heads/main)  |
                       |  SQLite lease & monotonic fence table |
                       +----------+-----------------+----------+
                                  |                 |
      RO object alternate         |                 |        RO object alternate
      + btrfs CoW _build seed     v                 v        + btrfs CoW _build seed
                 +-----------------------+   +-----------------------+
                 |  Cell A (detached)    |   |  Cell B (detached)    |
                 |  private .cell_objects|   |  private .cell_objects|
                 |  bwrap (--unshare-net)|   |  bwrap (--unshare-net)|
                 +-----------+-----------+   +-----------+-----------+
                             |                           |
                             +-----------> + <-----------+
                                           |
             Zero-checkout convergence: git merge-tree --write-tree in hub.git
             -> freeze ordered (candidate_id, commit_sha) batch receipt
             -> checkout ONLY into queue-owned validation_slots pool (bwrap)
             -> recheck frozen SHAs -> atomic git update-ref refs/heads/main
```

- **Isolation & private object stores:** Each cell runs in a locked detached worktree (`cells/<id>`) with a private `GIT_OBJECT_DIRECTORY` and read-only shared alternate into `hub.git`. Untrusted cells run inside network-disabled Linux `bwrap` namespaces (`--unshare-all --unshare-net --unshare-user`) with enforced process and memory caps (`systemd-run` / `prlimit` / `rlimit`). On btrfs, `_build/` caches seed instantaneously via copy-on-write reflinks (`cp --reflink=auto`).
- **Zero-checkout object-store convergence:** `git merge-tree --write-tree` merges candidate commits purely inside `hub.git`'s object store with zero disk checkout cost. Only merged batch heads check out into a small reusable pool of queue-owned `validation_slots` worktrees for whole-program `moon check` / `moon test`. Before landing, the supervisor freezes ordered `(candidate_id, commit_sha)` pairs in the receipt and rechecks every current candidate SHA before atomic `update-ref`.
- **8-step idempotent Mark-and-Sweep GC (for the 5 cell residues: processes, directory, hub metadata, refs, objects):**
  1. **Kill:** Write `cgroup.kill` and wait on fail-closed `observe_cgroup` until `populated 0` is confirmed (missing, truncated, or `EACCES` reads return `observation_error` / `unknown` and retain the cell).
  2. **Salvage:** Commit unsubmitted modified/untracked files to `refs/salvage/<cell>`.
  3. **Unlock:** Deliberate `git worktree unlock` by the single monotonic-fenced collector (never `remove -f -f`).
  4. **Quarantine:** Atomic same-volume `mv` into `.trash/<cell>.<pid>` to free the path immediately.
  5. **Drop metadata:** `git worktree prune`.
  6. **Delete:** Remove quarantined `.trash/` directory (including residual `.trash/<cid>.*` across crash restarts).
  7. **Drop refs:** Remove landed/rejected candidate refs and expired salvage refs.
  8. **Record & reconcile:** Mark `Reclaimed` in SQLite and run two-way host-start reconciliation that never touches unmanaged human worktrees.

### 6. Non-upgradable evidence, integrity policy, context packs, crypto FFI, and telemetry

**Packages:** [libs/evidence/](libs/evidence/), [libs/cache/](libs/cache/), [libs/policy/](libs/policy/), [libs/context/](libs/context/), [libs/crypto_ffi/](libs/crypto_ffi/), [libs/telemetry/](libs/telemetry/)

- **10-verdict evidence lattice (`moonbit-evidence/1`) & closure cache:** Every check records `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`. Timeouts, missing solvers, and sandbox failures never upgrade to pass/proved. Publication re-verifies every mandatory receipt against expected tree, method, specification digest, sandbox policy ID, toolchain digest, and closure hash.
- **Anti-weakening policy & immutable `held_out_tests/`:** Blocks deleted assertions, weakened contracts, and tampering with external acceptance suites. Test inventory discovery (`moon test --outline`) fails closed, matches every required test to an explicit executed outcome, and keeps infrastructure errors separate from killed mutants.
- **Hardened context packs (`moonbit-context-pack/1`):** Enforces hard total token budgets (`actual_tokens <= token_budget`), unified secret/credential redaction, untrusted-channel prompt-injection fencing, and SHA-256-authenticated expansion handles.
- **Cryptography & telemetry:** Pure MoonBit SHA-256 (`moonbitlang/x/crypto`) runs on every target with zero FFI on the critical path; optional C-ABI keyed HMAC FFI (`libs/crypto_ffi`) stays off the critical path. `libs/telemetry` exports OpenTelemetry traces and metrics for queue latency, cache hits, and cell churn.

### 7. Formal assurance ladder and pure-MoonBit MARS 1.0 (`libs/mars`, `mars-next/`, `spec/`, `libs/sim`)

**Interactive 3D Orrery:** **[Open MARS Proof Orrery (3D)](https://charleshoskinson.github.io/selune/mars-3d/)** ([source](mars-site/)) · **Guide:** [docs/MARS.md](docs/MARS.md)

Selûne combines four formal assurance layers and tracks every requirement-to-proof binding using **MARS 1.0 (Machine-Auditable Requirement Specification)**, implemented natively in pure MoonBit 1.0 RC1 ([libs/mars/](libs/mars/), invoked via `./bin/selune mars`):

1. **Deterministic Simulation Testing (`libs/sim`):** 1,000,000 seeded fault-injected schedules plus 34 Quint ITF traces (335 states) replayed deterministically against the transaction engine.
2. **MARS Level 1 — Bounded Search (Quint 0.35.0):** Simulation, finite-state search, reachability witnesses, and deliberate mutant matrices (every mutant must violate *exactly* its declared invariant set). Provides evidence and never discharges a proof obligation.
3. **MARS Level 2 — Inductive Model Proofs (Veil 2.0 + Lean 4.35.0):** Proves invariants across the entire reachable state space of a pinned Quint IR model (`0 sorry`, audited with `MarsAudit.lean`). Trusts the Quint-to-Veil translation and lists standard logical axioms (`propext`, `Classical.choice`, `Quot.sound`) separately from compiler hooks (`LeanRuntime`).
4. **MARS Level 3 — Implementation Refinement & Live `moon prove` (Why3 + Z3 5.3.3 / CVC5 1.4.2):** Binds Lean 4 implementation theorems and live `moon prove` Why3 session goals (verified by exact named obligation identity, never goal counts) to real MoonBit kernels. Unproved obligations remain visibly typed as `OWED` or recorded as open gaps.

Every MARS requirement pins a SHA-256 digest (`sha256-ears-utf8-v1:`) of its DrWatt EARS statement and supports ruling-authorized OpenSpec deltas (`add`, `update`, `supersede`, `retire`). Editing one word of a requirement immediately emits a deterministic `stale-source` diagnostic. MARS contains zero Selûne-specific identifiers and runs standalone on any repository.

### 8. Repository LLM wiki and Self-Improvement Memory (`llm-wiki/`, `libs/knowledge/wiki.mbt`)

**Guide:** [docs/WIKI-LLM-WORKFLOW.md](docs/WIKI-LLM-WORKFLOW.md) · **Wiki:** [llm-wiki/wiki/index.md](llm-wiki/wiki/index.md) · **SIM:** [llm-wiki/SIM.md](llm-wiki/SIM.md)

Query-time RAG makes every new agent session re-read raw documents and rediscover architecture context from scratch. Selûne integrates a **Karpathy-style compiled repository LLM wiki** paired with **Self-Improvement Memory (`SIM.md`)**:

- **Immutable raw pointers (`llm-wiki/raw/SOURCES.tsv`):** Repo-relative pointers to canonical docs and specs (never copied or edited by agents).
- **Compiled Markdown wiki (`llm-wiki/wiki/`):** Interlinked `overview.md`, `index.md`, append-only chronological `log.md`, and `sources/`, `entities/`, `concepts/`, and `syntheses/` pages validated offline with zero LLM calls via `llm-wiki/tools/lint.py`.
- **Self-Improvement Memory (`llm-wiki/SIM.md`):** Records recurring engineering root causes alongside the chosen edit, rationale, pre-deployment quantitative prediction (`metric op value`), evidence path, and live collector measurement so new sessions never repeat past regressions.
- **Native MoonBit, MCP, and CLI integration (off the commit path):** `libs/knowledge/wiki.mbt` parses frontmatter, wikilinks, indexes, logs, and query scores into fail-open `WikiContextBundle` records where Git source overrides wiki prose; `libs/mcp/` exposes three read-only, repo-confined tools (`agentic_wiki_index`, `agentic_wiki_lint`, `agentic_wiki_query`); `./bin/selune wiki <status|lint|query|log|sim>` runs locally.

### 9. Stateless MCP 2026-07-28 gateway and controlled A–G benchmark (`libs/mcp`, `plugins/`, `benchmark/`)

- **Stateless MCP 2026-07-28 (`libs/mcp/bin/agentic-mcp.mjs`):** Zero in-memory session state for horizontal scaling, strict HTTP `Origin` validation, canonicalized repo-root allowlists, recursive JSON Schema argument validation before dispatch, and per-principal `read_only` versus `publisher` bearer-token RBAC (`--auth-policy` / `MCP_AUTH_POLICY`) across 20 deterministic tools. [plugins/](plugins/) adds the coding-agent `SKILL.md`, editor/SARIF bridge, and Wasm Component WIT guest template.
- **Controlled Paired A–G Benchmark (`benchmark/`, `reports/`):** Optional layers earn default inclusion only by lowering total cost per accepted, validated task outside the bootstrap confidence interval. The harness compares 7 arms (`A` ripgrep → `B` +`moon ide` → `C` SQLite fact store → `D` +context packs → `E` +Graphify → `F` Neo4j OGS → `G` full stack with evidence cache and merge queue) across 9 task types × 4 workloads × 5 independent seeds (`810` deterministic trials) with strict separation of `MEASURED_LIVE` bytes, `ESTIMATED_FROM_BYTES`, `SENSITIVITY_MODEL`, and `NOT_MEASURED_OFFLINE` provenance labels.

---

## Architecture specification to implementation map

| Architecture specification area | Implemented in Selûne | Status & entry point |
|---|---|---|
| M0: Pinned reproducible toolchain & `moon ide` adapter | `toolchain.lock`, `libs/toolchain/` | Verified 3-run byte-identical M0 gate (`libs/toolchain/runner/test_runner.py`) |
| M1: Unison-inspired identity, parser adapter, SQLite fact store, OGS 1.1.0 & SCIP | `libs/syntax/`, `libs/identity/`, `libs/facts/`, `libs/export/`, `schemas/` | Verified 36/36 identity corpus, 12/12 ASan/UBSan C bridge, 21/21 fact store, 0-error OGS 1.1.0 |
| M2: Zerolang-inspired typed `EditOp` plans, read sets & semantic replay | `libs/edit/` | Verified 10/10 M2 edit & rename-replay gate |
| M3: 10-verdict evidence cache & network-disabled `bwrap` sandbox | `libs/evidence/`, `libs/cache/`, `libs/validate/` | Verified 14/14 sandbox escape + 13/13 mutant tests, mandatory memory/process cap enforcement |
| M4: Effect-inspired structured runtime, speculative read-set merge queue & DST | `libs/runtime/`, `libs/queue/`, `libs/sim/`, `spec/commit_queue.*` | Verified 7/7 Lean 4 proofs, 4.15M Veil states, 1M DST schedules, 4/4 live `moon prove` with exact Why3 identity |
| Worktree Cells: Isolation, `merge-tree` convergence & 8-step Mark-and-Sweep GC | `libs/cells/`, `spec/cell_lifecycle.*` | Verified 11/11 Lean 4 proofs, 7.29M Veil states, 15/15 live host gates, 108 live Quint-conformance projections |
| M5: Integrity policy & immutable `held_out_tests/` weakening gates | `libs/policy/`, `beta-app/ledgerflow/held_out_tests/` | Verified 17/17 attack blocks + 20/20 external held-out acceptance tests |
| M6: Prompt-injection/secret-hardened context packs & optional Graphify | `libs/context/`, `libs/knowledge/` | Verified 100% canary redaction, 0% false positives, SHA-256 expansion auth, hard token caps |
| M7 & M8: CLI, stateless MCP, crypto FFI, telemetry, LedgerFlow beta & paired A–G benchmark | `libs/cli/`, `libs/mcp/`, `libs/crypto_ffi/`, `libs/telemetry/`, `plugins/`, `beta-app/ledgerflow/`, `benchmark/` | Verified 22/22 CLI tests, 10/10 RBAC + schema MCP tests, 5/5 E2E stages, 810-trial deterministic benchmark |
| Platform extensions: Pure MoonBit MARS 1.0, `llm-wiki` + SIM, Design Language v2, 3D Orrery & SelûneCraft | `libs/mars/`, `mars-next/`, `mars-site/`, `llm-wiki/`, `design/`, `site/`, `games/selunecraft/` | Live on GitHub Pages (`site/`, `mars-3d/`, `selunecraft-launcher.html`), 0 lint failures, 0 browser errors |

---

## Verification status

Every figure below can be reproduced with the listed command. Protocol-model proofs verify the formal Quint/Veil state machines; full MoonBit code refinement for `QueueImplementation` remains an explicit Level 3 open obligation.

| Area | Measured result | Scope boundary and reproduce command |
|---|---|---|
| Core MoonBit libraries | 21 modules checked with `--frozen --deny-warn` across `wasm`, `native`, and `js` | `bwrap` namespaces and cgroup v2 caps require Linux or WSL2; run `make test` |
| Protocol formal models | 18/18 Lean 4.35.0 proofs (`0 sorry`, axioms `[propext, Classical.choice, Quot.sound]`), 11.44M Veil 2.0 states, 1M DST schedules | Proves [spec/commit_queue.qnt](spec/commit_queue.qnt) and [spec/cell_lifecycle.qnt](spec/cell_lifecycle.qnt); `QueueImplementation` stays open at Level 3 |
| Live `moon prove` | 10/10 Z3 5.3.3 goals proved (`4/4` queue helpers with exact Why3 goal binding, `6/6` LedgerFlow kernel under default and machine-int preludes) | Requires Z3 or CVC5; run `./bin/selune prove` |
| Worktree cells | 15/15 live gates plus 108 restarted controller projections checked against `spec/cell_lifecycle.qnt` | CoW `_build/` reflinks need btrfs; run `python3 libs/cells/runner/verify_gates.py` and `python3 libs/cells/runner/test_cell_conformance.py` |
| Pure MoonBit MARS 1.0 | `libs/mars` passes `wasm`/`native`/`js` tests plus native `self-test` and 10-step checklist verification (zero Python in MARS) | `token_escrow` keeps 3 typed `OWED` journal obligations and 1 standalone arithmetic lemma (`Debit`); run `./bin/selune mars self-test` |
| End-to-end LedgerFlow & OGS | 5/5 E2E stages pass through production CLI edit/validate/commit, transitive body cache invalidation, and Draft 2020-12 OGS 1.1.0 validation | Run `./bin/selune e2e` (`--inject-failure` exits nonzero) |
| Repository wiki and SIM | 29 compiled pages, 12 raw pointers, 4 SIM entries with live collectors, 0 lint failures, 0 orphans | Optional advisory layer; run `./bin/selune wiki lint` |
| Hosted websites & SelûneCraft | Zero console, page, HTTP, or external-request errors across docs, 3D orrery, launcher, and game in headless Chromium | Run `python3 site/verify_site.py` and `python3 mars-site/verify_mars_site.py` |

---

## Showcase: SelûneCraft

<p align="center">
  <a href="https://charleshoskinson.github.io/selune/selunecraft-launcher.html">
    <img src="games/selunecraft/assets/selunecraft-logo.png" alt="SelûneCraft logo" width="380">
  </a>
</p>

**SelûneCraft** is a playable browser voxel sandbox written in pure MoonBit 1.0 RC1 inside [games/selunecraft/](games/selunecraft/). It compiles to both JavaScript ESM and a 46 KB Wasm-GC binary, renders on raw WebGL2 with a mipmapped 16×16 procedural atlas, BFS silver-cyan emissive block lighting, translucent Starlight Glass, dynamic audio, and a collapsible `[B]` live micro-benchmark drawer.

- **Play online:** [Open the SelûneCraft Launcher](https://charleshoskinson.github.io/selune/selunecraft-launcher.html) · [Play Straight in Your Browser](https://charleshoskinson.github.io/selune/play/)
- **Launch locally:** `./games/selunecraft/play.sh` (or `./bin/selune play`; see [games/selunecraft/README.md](games/selunecraft/README.md) for local options and architecture)

---

## Repository map

| Entry point | Purpose |
|---|---|
| [bin/selune](bin/selune), [Makefile](Makefile), [justfile](justfile) | Unified CLI entry point and task recipes |
| [scripts/doctor.sh](scripts/doctor.sh), [scripts/fetch-vendor.sh](scripts/fetch-vendor.sh) | Tiered environment diagnostics and lock-verified upstream vendor fetcher |
| [libs/](libs/) | 21 MoonBit libraries spanning toolchain, identity, facts, export, edit, evidence, cache, validate, runtime, queue, cells, sim, policy, context, knowledge, mars, cli, mcp, telemetry, and optional C-ABI `crypto_ffi` |
| [mars-next/](mars-next/) & [mars-site/](mars-site/) | MARS 1.0 specification, EBNF grammar, Draft 2020-12 JSON schemas, Lean auditor, worked examples, and Three.js Celestial Proof Orrery ([live](https://charleshoskinson.github.io/selune/mars-3d/)) |
| [beta-app/ledgerflow/](beta-app/ledgerflow/) & [examples/hello-selune/](examples/hello-selune/) | Seven-package reference application with `held_out_tests/` and guided onboarding starter |
| [spec/](spec/), [specifications/](specifications/), [openspec/](openspec/) | Quint/Veil/Lean 4 formal models, DrWatt EARS requirements, and OpenSpec change packages |
| [llm-wiki/](llm-wiki/) | Compiled repository LLM wiki, rolling log, deterministic linter, and `SIM.md` |
| [design/](design/) & [site/](site/) | Design Language v2, Material 3 tokens, brand artwork, ASCII architecture diagrams, and GitHub Pages portal ([live](https://charleshoskinson.github.io/selune/)) |
| [games/selunecraft/](games/selunecraft/) | Standalone MoonBit WebGL2 voxel sandbox, HTML website launcher, and artwork |
| [benchmark/](benchmark/), [reports/](reports/), [schemas/](schemas/), [plugins/](plugins/) | Paired A–G benchmarks, E2E verifier, Draft 2020-12 schemas, SQLite DDL, OGS 1.1.0 ontology, and agent/IDE/Wasm plugins |

---

## Contributing, security, and license

Start with `./bin/selune hello`, pick a module under [libs/](libs/) or an open obligation in [mars-next/examples/](mars-next/examples/), and verify changes with `./bin/selune test <lib>`, `./bin/selune mars self-test`, and `./bin/selune wiki lint`. Read [CONTRIBUTING.md](CONTRIBUTING.md) for pull-request standards and [SECURITY.md](SECURITY.md) for vulnerability reporting and security boundaries.

Selûne is released under the [Apache License 2.0](LICENSE). Third-party notices for vendored libraries, fonts, and schemas appear in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
