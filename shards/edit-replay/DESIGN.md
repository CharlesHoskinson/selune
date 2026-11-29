# `libs/edit` (`hoskinson/agentic_edit`) — Architecture & M2 Design

Status: Phase 1 Design Complete (pre-`TOOLCHAIN_READY`)
Owner: `@edit-replay` (`libs/edit/`, `shards/edit-replay/`)
Spec references: `MoonBit_Agentic_Platform_Architecture.pdf` Secs 5, 6, 7, 17, 19A, 19B, 21 (M2); `CONTRACTS.md` Sec 3.

---

## 1. Phase 1 Research Synthesis

### 1.1 Lessons from `vercel-labs/zerolang`
Inspected via `gh api`: `README.md`, `docs/articles/concepts/semantic-vs-text.md`, `docs/articles/concepts/graph-architecture.md`, `docs/articles/cli-reference.md`, `native/zero-c/src/program_graph_patch.h`, `program_graph_patch.c`, `program_graph_reconcile_apply.h`.

Key mechanisms adapted into `libs/edit`:
1. **Explicit hash/digest preconditions (`GPH002`)**: Every `EditPlan` carries `base: RevisionId` plus per-definition `read_set: Array[ReadEntry]` (`InterfaceDigest` or `BodyDigest`). Any stale digest fails closed unless provably replayable through the landed `OperationLog`.
2. **Checked unique sub-expression replacement (`--replace-in-fn`)**: In addition to full body replacement (`WholeBody`), `ExprPatch` supports `ReplaceSnippet { old_snippet, new_snippet }` which verifies that `old_snippet` matches **uniquely** (count == 1) inside the target function body, failing with occurrence count otherwise.
3. **Structured per-operation diagnostics**: Every failure returns a machine-readable error code (`EDIT001`..`EDIT008`), expected vs actual values, and exact `LogicalDefId`s (`ChangedDefinition`) so the agent or merge queue can act deterministically without parsing prose.
4. **Dry-run / check-only vs apply**: Every edit plan can be validated/previewed without mutating the workspace, and applied atomically in an isolated worktree.
5. **Identity preservation across refactors**: Just as Zerolang reconciles node IDs across graph edits, our `OperationLog` preserves `LogicalDefId` stability across `Rename` operations and records `old_name -> new_name` edges per revision.

### 1.2 Lessons from MoonBit `moon ide rename` Documentation
Inspected via `scrapling` (`docs.moonbitlang.com/en/latest/toolchain/moonide/index.html`, `moonbitlang.com/blog/moonbit-1-0-rc`) and `gh` (`moonbitlang/moonbit-agent-guide/ide.md`, `SKILL.md`).

Verified CLI contract (to be re-confirmed against installed binary in `docs/TOOLCHAIN-FACTS.md`):
- Preview mode: `moon ide rename <symbol> <new_name> [--loc path[:line[:col]]]`
  - Emits structured `*** Begin Patch` / `*** Update File: <path>` / `@@` / `-old` / `+new` / `*** End Patch` diff.
- Apply mode: `moon ide rename <symbol> <new_name> [--loc path[:line[:col]]] --apply`
  - Uses the compiler's own name resolution to update definition and all references across packages (including test blocks and qualified `@pkg.sym` usages).
- Symbol syntax: `[@pkg.]symbol`, `[@pkg.]Type::member`, `Trait::method for Type`.
- `--loc path:line:col` disambiguates shadowed or overloaded names.

---

## 2. MoonBit Library Architecture (`hoskinson/agentic_edit`)

Package layout under `libs/edit/`:
- `moon.mod.json` (`name: "hoskinson/agentic_edit"`)
- `types.mbt` — Canonical identifiers, `SymbolHandle`, `ExprPatch`, `SignaturePatch`, `ExtractSpec`, `Anchor`, `EditOp`, `ReadEntry`, `EditPlan`, `EditResult`, `ConflictReport`, `ChangedDefinition`, `ConflictKind`, `EditError`.
- `json_codec.mbt` — Deterministic JSON serialization & parsing matching `agentic propose --base <rev> --plan <file>` (`schema: "moonbit-edit-plan/1"`), plus `OperationLog` and `ConflictReport` JSON codecs.
- `lexer_rewrite.mbt` — MoonBit-aware lexical scanner & scope-checked identifier rewriter (skips string literals, multiline `#|`/`$|` literals, char literals, `//` & `///` comments; handles unqualified `sym`, package-qualified `@pkg.sym`, and method `Type::sym`; detects local binding shadowing collisions before rewriting!).
- `source_ops.mbt` — Pure MoonBit syntax-anchored source transformation engine for all 7 `EditOp` variants (`Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `RemoveDependency`, `ReplaceFileRegion`) operating over an in-memory `WorkspaceFiles` map so pure MoonBit unit tests, `@runtime-queue`, and `@dst-quint` deterministic simulation run with zero I/O or subprocess overhead.
- `oplog.mbt` — Append-only `OperationLog` storing `LandedRecord { revision, candidate_id, plan, renamed_symbols, touched_defs }` with revision range queries `(base, head]` and transitive rename chain composition (`a -> b -> c` => `a -> c`).
- `replay.mbt` — `ReplayEngine` implementing:
  1. Read-set verification against current head `WorkspaceSnapshot`.
  2. Classification of every stale `ReadEntry` against landed `OperationLog` entries in `(base, head]`.
  3. Soundness / conflict analysis (fail closed on `ConcurrentBodyEdit`, `StaleBodyRead`, `IncompatibleSignatureChange`, `DivergentRename`, `ShadowingConflict`, `TargetDeleted`, `AnchorConflict`, `UntrackedMutation`, `DependencyConflict`).
  4. Semantic plan lifting: rewrites in-flight `SymbolHandle`, `ReplaceBody`, `ChangeSignature`, and `ExtractFunction` operations with composed rename mappings (checking for local shadowing/capture!).
  5. Reapplication onto head `H` producing `ReplayedPlan` (`base = H`, refreshed `read_set`, rewritten `operations`, `applied_renames`, `fallback_ratio`, `requires_full_revalidation`).
- `moon_ide_patch.mbt` — Parser for `moon ide rename` `*** Begin Patch` output (preview verification & affected-file extraction) and command-line builder for `moon ide rename`.
- `edit_test.mbt` — Comprehensive pure MoonBit test suite covering all 7 `EditOp` variants, JSON round-trips, fallback ratio, lexer/shadowing safety, transitive rename chains, and all replay/conflict scenarios.
- `tools/edit_runner.py` — Executable host bridge orchestrating real Git worktrees, real `moon ide rename --apply`, real `moon check` + `moon test`, `git merge-file` comparison, and JSON CLI (`apply`, `replay`, `m2-gate`) used by `@cli-mcp-plugins` (`agentic propose`), `@beta-bench-verify`, and our M2 Acceptance Gate verification!

---

## 3. Core Data Types (Exact Contract Alignment)

```moonbit
pub(all) enum EditOp {
  Rename(SymbolHandle, String)
  ReplaceBody(SymbolHandle, ExprPatch)
  ChangeSignature(SymbolHandle, SignaturePatch)
  ExtractFunction(ExprHandle, ExtractSpec)
  AddDependency(PackageId, VersionConstraint)
  RemoveDependency(PackageId)
  ReplaceFileRegion(FileId, Anchor, Anchor, String)
}

pub(all) struct ReadEntry {
  logical : LogicalDefId
  seen : Digest
}

pub(all) struct EditPlan {
  base : RevisionId
  operations : Array[EditOp]
  read_set : Array[ReadEntry]
}
```

Key derived metrics on `EditPlan`:
- `fallback_count(plan) -> Int`: count of `ReplaceFileRegion` operations.
- `fallback_ratio(plan) -> Double`: `0.0` if `operations.is_empty()`, else `fallback_count / operations.length()`.
- `requires_full_revalidation(plan) -> Bool`: `true` iff `fallback_count(plan) > 0` or any `AddDependency`/`RemoveDependency` is present.

---

## 4. Semantic Replay Soundness Rules ("Zero Silent Semantic Change")

Given candidate plan `C` (base `B`, head `H`, landed log `L` over `(B, H]`):
1. **No-conflict fast path**: Every `(logical, seen)` in `C.read_set` matches `snapshot(H, logical)` -> `NoReplayNeeded(C)`.
2. **Stale read-set analysis**: For each `entry` where `digest_at(H, entry.logical) != entry.seen`:
   - Collect all landed operations in `L` touching `entry.logical` (or its package).
   - **Rule R1 (Body-only change under Interface read)**: If `entry.seen` is an `InterfaceDigest` (`"if:sha256:..."`) and `interface_digest_at(H, entry.logical) == entry.seen`, the read is NOT invalidated!
   - **Rule R2 (Landed Rename chain)**: If the ONLY landed operations affecting `entry.logical` are `Rename` ops composing `old_name -> final_name`, record `(entry.logical, pkg, old_name -> final_name)` in the active rename map.
     - Reject with `DivergentRename` if `C` itself renames `entry.logical` to a different name `other != final_name`.
   - **Rule R3 (Concurrent Body Edit)**: If a landed op modified the body of a definition whose body `C` also edits (`ReplaceBody` / `ExtractFunction`) OR whose `BodyDigest` (`"body:sha256:..."`) is in `C.read_set` -> **REJECT** (`ConcurrentBodyEdit` / `StaleBodyRead`).
   - **Rule R4 (Incompatible Signature Change)**: If a landed `ChangeSignature` changed the interface of `entry.logical` -> **REJECT** (`IncompatibleSignatureChange`). Never fabricate arguments or alter return-type handling silently.
   - **Rule R5 (Deleted Target / Dependency)**: If a landed op removed a symbol or dependency referenced by `C` -> **REJECT** (`TargetDeleted` / `DependencyConflict`).
   - **Rule R6 (Untracked / Unexplained Mutation)**: If `digest_at(H, entry.logical)` changed without an explaining landed `OperationLog` entry -> **REJECT** (`UntrackedMutation`, fail closed!).
3. **Scope-safe rename lifting**:
   - Before rewriting `old_name -> final_name` inside any `ReplaceBody`, `ChangeSignature`, or `ExtractFunction` payload, collect all bound local names (function parameters, `let`/`let mut` bindings, `for` loop vars, `match` arm bindings) in that payload and surrounding target signature.
   - If `final_name` collides with a local binding in scope where `old_name` is called -> **REJECT** (`ShadowingConflict`)! This guarantees zero silent variable capture.
   - Never rewrite inside string literals, char literals, or comments.
4. **Target reapplication onto `H`**:
   - Reapply lifted `C'.operations` to `H`'s files.
   - For `ReplaceFileRegion`, both anchors MUST match uniquely at `H`, otherwise **REJECT** (`AnchorConflict`).
   - Verify syntactic well-formedness (balanced delimiters, valid header/manifest JSON).
   - In host mode, run real `moon check` + `moon test` on the replayed worktree as the final compiler-trusted backstop (Sec 6 & Sec 22).

---

## 5. M2 Acceptance Gate Corpus (9 Scenarios)

| # | Scenario | Text Merge / `git apply` | Semantic Replay | Compiler Verification |
|---|---|---|---|---|
| 1 | **Worked Example B**: Agent 1 renames helper `normalize_subject -> canonicalize_subject`; Agent 2 replaces body of caller `verify_claim` from same base | Fails (conflict or broken symbol reference) | **Succeeds** (composes rename into `ReplaceBody`) | `moon check` + `moon test` PASS |
| 2 | **Adjacent-Line Body Edits**: Agent 1 & Agent 2 edit adjacent functions in same `.mbt` file | Fails (`git merge-file` conflict markers) | **Succeeds** (syntax-anchored `ReplaceBody`) | `moon check` + `moon test` PASS |
| 3 | **Transitive Chained Renames (`a -> b -> c`) + Cross-Package `@pkg.a` + Literal/Comment Preservation** | Fails (broken symbol + naive sed corrupts string/comment) | **Succeeds** (composes `a -> c`, preserves `"a"` & `// a`) | `moon check` + `moon test` PASS |
| 4 | **Signature Migration (`ChangeSignature`) + Unrelated Adjacent Body Edit** | Fails (context conflict) | **Succeeds** (disjoint read set) | `moon check` + `moon test` PASS |
| 5 | **ExtractFunction + Concurrent Rename of Called Helper** | Fails (broken ref in extracted body) | **Succeeds** (composes rename into extracted helper) | `moon check` + `moon test` PASS |
| 6 | **True Conflict — Concurrent Body Edit on Same Function** | Conflicts | **Rejects** (`ConcurrentBodyEdit`, exact `LogicalDefId`) | Fail-closed verified |
| 7 | **True Conflict — Incompatible `ChangeSignature` on Read-Set Callee** | Silent break or conflict | **Rejects** (`IncompatibleSignatureChange`, exact `LogicalDefId`) | Fail-closed verified |
| 8 | **True Conflict — Variable Capture / Local Shadowing After Rename** | Silent semantic bug! | **Rejects** (`ShadowingConflict`, exact `LogicalDefId`) | Zero silent semantic change verified |
| 9 | **Divergent Rename + Dependency Edits + `ReplaceFileRegion` Anchor Checks & `fallback_ratio`** | N/A | Rejects divergent rename & stale anchor; tracks `fallback_ratio` & `requires_full_revalidation` | `moon check` + `moon test` PASS on valid ops |
