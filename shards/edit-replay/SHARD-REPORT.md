# Shard Report: `edit-replay` (`libs/edit`, M2 Acceptance Gate)

- **Worker**: `@edit-replay`
- **Status**: COMPLETE — M2 Acceptance Gate **PASS** (10/10 seeded replay corpus scenarios incl. Astra Round 1 `P1-01` two-package same-spelling regression + live `beta-app/ledgerflow` Worked Example B verification)
- **Owned Paths**:
  - `~/moonbit-agentic-platform/libs/edit/` (`hoskinson/agentic_edit` + native CLI `hoskinson/agentic_edit/cmd` + host bridge `tools/edit_engine.py` + M2 runner `tools/run_m2_gate.py`)
  - `~/moonbit-agentic-platform/shards/edit-replay/` (`DESIGN.md`, `M2-GATE-RESULTS.json`, `SHARD-REPORT.md`, `DONE`)

---

## 1. Phase 1 Research Findings

- **`vercel-labs/zerolang`** (inspected via `gh api`: `README.md`, `docs/articles/concepts/{semantic-vs-text,graph-architecture}.md`, `docs/articles/cli-reference.md`, `native/zero-c/src/program_graph_patch.{h,c}`, `program_graph_reconcile_apply.h`):
  - Adopted explicit hash/digest preconditions (`ReadEntry` + optional `expected_digest`, inspired by Zerolang's `GPH002`), unique-occurrence checked snippet replacement (`ExprPatch::ReplaceSnippet`, inspired by `--replace-in-fn`), structured error taxonomy (`EDIT001`..`EDIT008` with `expected`/`actual`/`logical`), dry-run vs apply, and identity preservation across renames.
- **MoonBit `moon ide rename`** (inspected via `scrapling` on `docs.moonbitlang.com/en/latest/toolchain/moonide/index.html`, `moonbitlang.com/blog/moonbit-1-0-rc`, `gh` on `moonbitlang/moonbit-agent-guide`, and verified against live `moon ide rename --help` in MoonBit 1.0 RC1):
  - Verified preview mode (`*** Begin Patch` / `*** Update File: <path>` / `*** End Patch`), `--loc path[:line[:col]]` disambiguation, and `--apply` compiler-resolved cross-package rewrites.

---

## 2. Deliverables Implemented

### 2.1 Pure MoonBit Library (`libs/edit/`, `hoskinson/agentic_edit`)
- `moon.mod`, `moon.pkg`, `pkg.generated.mbti` (MoonBit 1.0 RC1 DSL; `moonbitlang/x@0.5.9` UTF-8 SHA-256).
- `types.mbt`: Exact Sec 6 / `CONTRACTS.md` types: `EditOp` (all 7 variants: `Rename`, `ReplaceBody`, `ChangeSignature`, `ExtractFunction`, `AddDependency`, `RemoveDependency`, `ReplaceFileRegion`), `ReadEntry`, `EditPlan` (`fallback_count`, `fallback_ratio`, `requires_full_revalidation`, `touched_definitions`, deterministic content-addressed `candidate_id`), `EditResult`, `ConflictReport`, `ChangedDefinition`, `ConflictKind` (9 fail-closed conflict classes), `AppliedRename`, `EditError`.
- `lexer_rewrite.mbt`: MoonBit-aware lossless lexer (`lex_moonbit`), balanced-delimiter validator (`check_balanced_delimiters`), local binding collector (`collect_local_bindings`), and scope-safe identifier/qualified-reference rewriter (`rewrite_symbol_refs`) that preserves strings, multiline `#|` literals, char literals, and comments untouched while rejecting variable-capture shadowing collisions (`ShadowingConflict`).
- `source_ops.mbt`: Syntax-anchored transformation engine for all 7 `EditOp` variants (including MoonBit 1.0 RC1 `moon.mod` DSL dependency updates, private `fn` syntax, and unique-anchor `ReplaceFileRegion` checks).
- `oplog.mbt`: Append-only `OperationLog` (`LandedRecord` including `rename_affected_defs` tracking mechanical call-site updates caused by `moon ide rename --apply`, revision range traversal `records_between`, and transitive rename chain composition `compose_renames`).
- `replay.mbt`: `ReplayEngine` (`replay`, `propose`, `check_read_set`) implementing read-set validation, landed `OperationLog` analysis, fail-closed semantic conflict reporting with exact `LogicalDefId`s, scope-safe rename lifting into in-flight `ReplaceBody`/`ChangeSignature`/`ExtractFunction` payloads, and atomic reapplication onto moved heads.
- `moon_ide_patch.mbt`: `build_moon_ide_rename_args` and `parse_moon_ide_patch` parser for live `moon ide rename` preview diffs.
- `json_codec.mbt`: Full JSON serialization and deserialization (`moonbit-edit-plan/1`, `moonbit-edit-oplog/1`, `moonbit-edit-snapshot/1`, `moonbit-edit-conflict/1`) matching `agentic propose --base <rev> --plan <file>` (including `--base` override).
- `cmd/main.mbt` + `cmd/moon.pkg`: Compiled MoonBit native CLI (`_build/native/debug/build/cmd/cmd.exe`) exposing `validate-plan`, `apply`, `replay`, and `parse-rename-patch`.
- `edit_wbtest.mbt` + `consumer_test.mbt`: 11 unit & public-consumer tests.

### 2.2 Host Bridge & M2 Gate Verifier (`libs/edit/tools/`)
- `tools/edit_engine.py`: Bridges compiled MoonBit `cmd.exe` with real Git repos, real `moon ide rename --apply` (preview -> MoonBit patch parser -> `--apply`), real `moon info` `.mbti` `InterfaceDigest` extraction (with fail-closed fallback if `moon info` fails so stale `.mbti` files are never trusted), automatic `rename_affected_defs` capture, and real `moon check` + `moon test` backstop.
- `tools/run_m2_gate.py`: Reproducible 9-scenario real-Git + real-MoonBit M2 Acceptance Gate corpus runner.

---

## 3. Verification Commands & Pass/Fail Results

| Check | Command | Result |
|---|---|---|
| Typecheck (strict) | `moon check --frozen --deny-warn` (in `libs/edit`) | **PASS** (0 errors, 0 warnings) |
| MoonBit tests (wasm) | `moon test --frozen` | **PASS** (12/12) |
| MoonBit tests (native) | `moon test --frozen --target native` | **PASS** (12/12) |
| MoonBit tests (js) | `moon test --frozen --target js` | **PASS** (12/12) |
| Native CLI build | `moon build --frozen --target native` | **PASS** (`_build/native/debug/build/cmd/cmd.exe`) |
| Interface generation | `moon info --frozen` | **PASS** (`pkg.generated.mbti`) |
| M2 Acceptance Gate (10 scenarios incl. `P1-01`) | `python3 libs/edit/tools/run_m2_gate.py` | **PASS** (10/10 in 12.17s; `shards/edit-replay/M2-GATE-RESULTS.json`) |
| Live `beta-app/ledgerflow` Worked Example B smoke (isolated scratch copy) | `apply_plan_to_repo` (`moon ide rename`) + `replay_plan_onto_repo` + `moon check && moon test` | **PASS** (14/14 tests across 6 packages; `beta-app/ledgerflow` untouched) |

### M2 Seeded Corpus Summary (`shards/edit-replay/M2-GATE-RESULTS.json`)
- **S1 (Worked Example B)**: `moon ide rename` `normalize_subject -> canonicalize_subject` + concurrent caller `ReplaceBody` -> `git merge-file` FAILS (`git_merge_file_conflict`); semantic replay SUCCEEDS (`moon check` + `moon test` PASS).
- **S2 (Adjacent-Line Body Edits)**: `git merge-file` FAILS (`git_merge_file_conflict`); semantic replay SUCCEEDS (`moon check` + `moon test` PASS).
- **S3 (Transitive Chained Cross-Package Renames `compute -> evaluate -> score` + String/Comment Preservation)**: `git merge-file` FAILS; semantic replay composes chain across packages, preserves `"compute="` and `// compute` untouched, passes `moon check` + `moon test`.
- **S4 (`ChangeSignature` + Unrelated Adjacent Body Edit)**: `git merge-file` FAILS (`git_merge_file_conflict`); semantic replay sees disjoint read set, succeeds, passes `moon check` + `moon test`.
- **S5 (`ExtractFunction` + Concurrent Helper Rename `tax_rate -> vat_rate`)**: `git merge-file` FAILS; semantic replay composes rename into extracted helper, passes `moon check` + `moon test`.
- **S6 (True Conflict — Concurrent Body Edit)**: Fails closed (`concurrent_body_edit`, `stale_body_read`) reporting exact `def:root/fn/compute_fee`.
- **S7 (True Conflict — Incompatible `ChangeSignature` in Read Set)**: Fails closed (`incompatible_signature_change`) reporting exact `def:root/fn/verify`.
- **S8 (True Conflict — Local Shadowing / Variable Capture After Rename)**: Fails closed (`shadowing_conflict`) reporting exact `def:root/fn/fmt_id` — zero silent semantic change.
- **S9 (Divergent Rename + `AddDependency`/`RemoveDependency` + `ReplaceFileRegion`)**: Rejects divergent rename (`divergent_rename`, exact `def:root/fn/helper`), edits real `moon.mod` cleanly (`moon check` PASS), tracks `fallback_ratio = 1.0` & `requires_full_revalidation = true`.
- **S10 (`P1-01` Two-Package Same-Spelling Compiler-Resolved Rename & Replay)**: `packages/left::measure` + independent `packages/right::measure` returning `"measure"` + `packages/app` importing both; renaming `def:packages/left/fn/measure` via compiler-resolved `moon ide workspace-symbols` + `moon ide rename --loc` + pre-apply scope audit updates ONLY `left` and `@left.measure()` in `app`, leaving `right.mbt` and `"measure"` byte-identical; concurrent `ReplaceBody` replay passes `moon check` + `moon test`.

---

## 4. Real Bugs Discovered & Fixed During Verification (incl. Iteration 2 `P1-01`)

1. **Caller `BodyDigest` drift from `moon ide rename`**: Real `moon ide rename --apply` rewrites call sites inside callers, mutating caller `BodyDigest`s. Added `rename_affected_defs` to `LandedRecord` (computed automatically during rename apply) so `ReplayEngine` distinguishes compiler-resolved rename fallout from untracked mutations without loosening fail-closed guarantees.
2. **Stale `.mbti` masking signature changes**: When `moon info` fails on an uncompiled intermediate tree, reading leftover `.mbti` files can mask an interface digest change. Fixed `edit_engine.py` to ignore `.mbti` unless `moon info` exits 0, and added defense-in-depth `touched_signatures` checking in `replay.mbt`.
3. **MoonBit 1.0 RC1 private function syntax**: `priv fn` is rejected in MoonBit 1.0 RC1 (private functions use bare `fn`). Fixed `format_fn_header` in `source_ops.mbt` so `ExtractFunction` / `ChangeSignature` emit valid `fn` headers.
4. **Iteration 2 `P1-01` (Compiler-resolved package-scoped edits)**:
   - `libs/edit/lexer_rewrite.mbt`: Enforced exact `pkg_context == target_pkg` (never equating distinct packages sharing a leaf directory name like `services/a/util` vs `services/b/util`) and added `rewrite_symbol_refs_scoped` respecting verified `moon.pkg` import aliases.
   - `libs/edit/source_ops.mbt` & `replay.mbt`: Added `resolve_symbol_identity` (refuses mismatched `@pkg.` qualifiers or mismatched `file` package paths with `EDIT003`) and `resolve_pkg_import_alias` (skips any package whose `moon.pkg` does not import `target_pkg`).
   - `libs/edit/tools/edit_engine.py`: Switched `build_workspace_snapshot` to canonical full-package IDs (`def:{pkg}/fn/{name}`), added compiler-resolved `resolve_symbol_in_repo` (`moon ide workspace-symbols --json` scoped strictly to `target_pkg`), added pre-apply patch-scope audit + repo-root containment check in `apply_rename_via_moon_ide`, and exposed direct `edit_engine.py rename --repo ... --symbol def:<pkg>/<kind>/<name> --new-name ...` for CLI delegation.

---

## 5. Open Risks & Notes for Downstream Consumers

- **External names / string reflection**: Per Architecture Sec 6, `Rename` updates compiler-resolved MoonBit bindings and intentionally leaves string literals and comments untouched; callers relying on reflected/protocol string names require contract tests.
- **Multi-segment packages & `LogicalDefId` registry**: `edit_engine.py` accepts `logical_map` to map renamed definitions back to their stable `LogicalDefId` (preserving identity across renames when integrated with `libs/identity`'s `LogicalIdRegistry` / `libs/facts`).
- **Disk hygiene**: Temporary scratch under `/mnt/ai-scratch/mbt-work/edit-replay` deleted (~9.8 MiB freed); deliverables retained: `libs/edit` (39 MiB incl. `_build/`), `shards/edit-replay` (20 KiB); `beta-app/ledgerflow` clean/untouched; btrfs `Free (estimated)` ~3,345 GiB (`Global reserve used: 0`).
