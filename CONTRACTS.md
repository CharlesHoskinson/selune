# MoonBit Agentic Platform — Workspace Contracts

Authoritative source specification: `/home/hoskinson/Downloads/MoonBit_Agentic_Platform_Architecture.pdf` (34 pages, 28 Nov 2026).

## 1. Repository Layout & Exclusive Ownership

Root: `/home/hoskinson/moonbit-agentic-platform`

| Worker | Owned Paths |
|---|---|
| `env-toolchain` | `~/.moon`, `toolchain.lock`, `docs/TOOLCHAIN-FACTS.md`, `tools/vendor/`, `libs/toolchain/`, root `README.md` |
| `syntax-identity` | `libs/syntax/`, `libs/identity/` |
| `facts-export` | `libs/facts/`, `libs/export/`, `schemas/` |
| `edit-replay` | `libs/edit/` |
| `evidence-sandbox` | `libs/evidence/`, `libs/cache/`, `libs/validate/` |
| `runtime-queue` | `libs/runtime/`, `libs/queue/` |
| `dst-quint` | `libs/sim/`, `spec/` |
| `policy-context` | `libs/policy/`, `libs/context/`, `libs/knowledge/` |
| `cli-mcp-plugins` | `libs/cli/`, `libs/mcp/`, `libs/telemetry/`, `libs/crypto_ffi/`, `plugins/` |
| `beta-bench-verify` | `beta-app/`, `benchmark/`, `reports/` |
| `worktree-cells` | `libs/cells/`, `spec/cell_lifecycle.qnt`, `docs/WORKTREE-CELLS-INTEGRATION.md` |

Each worker also owns `shards/<worker>/SHARD-REPORT.md` and `shards/<worker>/DONE`.

## 2. Module Independence & Compilation

Each library directory under `libs/<name>/` is a self-contained MoonBit module (with its own `moon.mod.json`, packages, and tests) so all 10 workers can run `moon check` and `moon test` concurrently without `_build`/`target` lock contention.
- Module naming convention: `hoskinson/agentic_<name>` (e.g., `hoskinson/agentic_toolchain`, `hoskinson/agentic_identity`, `hoskinson/agentic_facts`, etc.).
- Cross-library dependencies use relative local path deps in `moon.mod.json` (exact syntax verified by `@env-toolchain` in `docs/TOOLCHAIN-FACTS.md`).
- Pure MoonBit SHA-256 hashing uses `moonbitlang/x/crypto` (or exact pinned package verified in `docs/TOOLCHAIN-FACTS.md`).
- Where external binaries/tools are orchestrated (SQLite `sqlite3`, Bubblewrap `bwrap`, `tree-sitter`, `moon ide`, `quint`, `graphify`, stateless HTTP/stdio MCP), provide both:
  1. Pure MoonBit library APIs (compiled and unit-tested with `moon test`), AND
  2. Executable CLIs / host bridge runners (in MoonBit native/js target or thin Python/Node host bridge where MoonBit stdlib lacks direct POSIX/HTTP/SQLite bindings — `@env-toolchain` will confirm native C-FFI/sys capabilities in `TOOLCHAIN-FACTS.md`).

## 3. Canonical Data & Schema Versions (Must Match Exactly)

- `toolchain.lock`: TOML file pinning `[moonbit]` (`toolchain`, `core`), `[verification]` (`why3`, `solvers`), `[syntax]` (`tree_sitter_moonbit`, `moonbit_parser`), `[platform]` (`fact_extractor`, `fact_schema = "moonbit-source-facts/1"`, `quint`, `graphify`). `ToolchainDigest = "sha256:<hex>"` of canonicalized `toolchain.lock`.
- Identifiers (Sec 5):
  - `LogicalDefId`: `"def:<pkg>/<kind>/<stable-id>"`
  - `InterfaceDigest`: `"if:sha256:<hex>"` (hash of `.mbti` signature, visibility, trait impls)
  - `BodyDigest`: `"body:sha256:<hex>"` (hash of canonicalized body: ignores whitespace, comments, positions, local var names; preserves nominal types, imported def versions, foreign names, target, feature flags)
  - `ClosureDigest`: `"cl:sha256:<hex>"` (hash of sorted transitive dep digests)
  - `ToolchainDigest`: `"tc:sha256:<hex>"`
  - `RevisionId`: `"rev:<git-sha>"`
  - `EvidenceId`: `"ev:sha256:<hex>"`
  - `ContextPackId`: `"ctx:sha256:<hex>"`
  - `ManifestDigest`: `"man:sha256:<hex>"`
- Fact Schema (`moonbit-source-facts/1`, Sec 10):
  - Entities: `Repository`, `Snapshot`, `LogicalDefinition`, `DefinitionVersion`, `Service`, `Specification`, `ProofObligation`, `Evidence`, `EditCandidate`, `ContextPack`, `ForeignSymbol`, `BuildArtifact`, `Document`
  - Relationships: `CONTAINS`, `VERSION_OF`, `DEPENDS_ON`, `CALLS`, `REQUIRES_SERVICE`, `SPECIFIED_BY`, `CREATES_OBLIGATION`, `CHECKED_BY`, `DERIVED_FROM`, `CONTEXT_FOR`, `BINDS_FOREIGN_SYMBOL`, `DESCRIBES`
  - Provenance classes (NEVER merged): `compiler_resolved`, `parser_extracted`, `build_metadata`, `ffi_manifest`, `runtime_observed`, `formal_evidence`, `human_asserted`, `llm_inferred`
- Graph Manifest (`moonbit-graph-manifest/1`, Sec 11):
  `{ "schema": "moonbit-graph-manifest/1", "revision": "rev:...", "toolchain_digest": "tc:sha256:...", "fact_schema": "moonbit-source-facts/1", "shards": { "<pkg>": "sha256:..." }, "knowledge_layer": "sha256:..." | null }`
- Evidence Record (`moonbit-evidence/1`, Sec 8):
  - Required fields: `schema`, `evidence_id`, `subject` (`candidate`, `closure_digest`, `definitions`), `claim` (`obligation`, `specification_digest`), `method`, `toolchain_digest`, `limits`, `assumptions`, `result`, `receipt_digest`.
  - Exact 10-value status vocabulary (no upgrades ever): `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`.
- Context Pack (`moonbit-context-pack/1`, Sec 13):
  - Required fields: `schema`, `pack_id`, `revision`, `toolchain_digest`, `task`, `shared_prefix`, `authoritative`, `dependencies`, `dependents`, `tests`, `obligations`, `knowledge`, `excluded`, `unsupported`, `flagged`, `expansion_handles`, `limits`.
- Edit Operations & Plan (Sec 6):
  - `EditOp`: `Rename(SymbolHandle, String)`, `ReplaceBody(SymbolHandle, ExprPatch)`, `ChangeSignature(SymbolHandle, SignaturePatch)`, `ExtractFunction(ExprHandle, ExtractSpec)`, `AddDependency(PackageId, VersionConstraint)`, `RemoveDependency(PackageId)`, `ReplaceFileRegion(FileId, Anchor, Anchor, String)`.
  - `ReadEntry`: `{ logical: LogicalDefId, seen: Digest }`.
  - `EditPlan`: `{ base: RevisionId, operations: Array[EditOp], read_set: Array[ReadEntry] }`.
- Runtime Outcome (Sec 14):
  - `Outcome[A, E]`: `Success(A)`, `Failure(E)`, `Interrupted(CancelReason)`, `Defect(Defect)`, `FailureWithCleanup(E, Array[CleanupFailure])`.
  - `ValidationServices`: `store`, `compiler`, `tests`, `proofs`, `processes`, `clock`, `trace`.
- Five Global Commit Invariants (Sec 15, enforced across `queue`, `sim`, and `spec`):
  1. No accepted revision fails the whole-program check.
  2. Every committed candidate's read set matched the head at commit.
  3. Evidence used for a commit refers to that candidate's exact closure.
  4. No accepted commit is lost.
  5. A cancelled candidate never publishes.
- Agent CLI Surface (`agentic`, Sec 17):
  - `agentic context build --task <spec> --revision <rev>`
  - `agentic context expand --pack <id> --handles <h...>`
  - `agentic find --name <n> | --type <t>`
  - `agentic deps | dependents | impact --def <id> --depth <n>`
  - `agentic evidence --subject <id>`
  - `agentic propose --base <rev> --plan <file>`
  - `agentic validate --candidate <id>`
  - `agentic status --handle <h>`
  - `agentic commit --candidate <id>`
  - `agentic revert --revision <rev>`

## 4. Beta-Test Application Contract (`beta-app/ledgerflow`)

To allow `@beta-bench-verify` to exercise every platform mechanism end-to-end, `beta-app/ledgerflow` is a multi-package MoonBit application with:
- `packages/clock`: `Clock` trait/service (`now_ms`, deterministic fake clock + real clock).
- `packages/auth`: `Token`, `Claims`, `verify(token)` (initially 1-arg so Worked Example A migrates it to `verify(token, clock)`!), plus internal helper `normalize_subject` (for Worked Example B concurrent rename + caller body replacement!).
- `packages/ledger`: Double-entry accounting ledger (`Account`, `Posting`, `Entry`, `Ledger`, conservation-of-value invariants, quickcheck properties, proof contract annotations).
- `packages/ratelimit`: Token-bucket rate limiter calling `auth.verify` and `clock`.
- `packages/api`: Request router calling `auth.verify`, `ratelimit.allow`, and `ledger.post`.
- `packages/cli`: Runnable CLI entry point demonstrating `ledgerflow` end-to-end.
- `held_out_tests/`: Held-out acceptance tests stored outside context packs (Sec 9).
- `docs/`: Architecture & design notes (for optional Graphify non-code knowledge layer testing, Sec 12).
