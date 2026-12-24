# `libs/mars` (`hoskinson/agentic_mars`) — Native MoonBit 1.0 RC3 MARS 1.0/1.1 (`mars1 1.1.0`) Implementation Contract

Authoritative specification:
- `mars-next/spec/GRAMMAR.ebnf`
- `mars-next/spec/MARS-1.0-SPEC.md`
- `mars-next/spec/MARS-1.1.md`
- `mars-next/spec/QUINT-VEIL-LEAN-BINDING.md`
- `mars-next/spec/DRWATT-OPENSPEC-INTEROP.md`
- `mars-next/schemas/mars-{graph,diagnostic,gate-sidecar}.v1.schema.json`

## Package Structure & Dependency Order
- `libs/mars/src/syntax/` (`moon.pkg`, `tokens.mbt`, `lexer.mbt`, `ast.mbt`, `parser.mbt`, `syntax_wbtest.mbt`) — ZERO internal deps; pure `moonbitlang/core` + `x/crypto` (for canonical SHA-256 row digests via `@utf8.encode`).
- `libs/mars/src/checker/` (`moon.pkg`, `types.mbt`, `checker.mbt`, `delta.mbt`, `checker_wbtest.mbt`) — imports `hoskinson/agentic_mars/src/syntax`.
- `libs/mars/src/emit/` (`moon.pkg`, `json_emit.mbt`, `lean_emit.mbt`, `schema_check.mbt`, `emit_wbtest.mbt`) — imports `hoskinson/agentic_mars/src/syntax`, `hoskinson/agentic_mars/src/checker`.
- `libs/mars/cmd/` (`moon.pkg` with `pkgtype(kind: "executable")`, `main.mbt`, `backends.mbt`, `proc_native.mbt`, `proc_nonnative.mbt`, `proc_stub.c`, `selftest.mbt`, `self_test_fixtures.json`, `verify_checklist.mbt`, `verify_native_wbtest.mbt`) — imports `syntax`, `checker`, `emit`, `moonbitlang/x/fs`, `moonbitlang/x/crypto`, `moonbitlang/core/env`.

## Core AST & Diagnostic Contract (`src/syntax`)
- `pub(all) struct Span { file : String; line : Int; col : Int }`
- `pub(all) struct Diagnostic { severity : String; code : String; message : String; span : Span; block_id : String; hint : String }`
- `pub(all) struct ArtifactRef { path : String; sha256 : String; span : Span }`
- `pub(all) struct FieldEntry { key : String; raw_args : Array[String]; span : Span }` (preserves exact parsed structure AND rich typed fields on `Block`!)
- `pub(all) struct Directive { kind : String; alias_name : String; target_path : String; sha256 : String; identities_path : String; identities_sha256 : String; selectors : Array[String]; span : Span }`
- `pub(all) struct Block { kind : String; id : String; title : String; fields : Array[FieldEntry]; row_hash : String; span : Span }`
- `pub(all) struct DeltaItem { section : String; block : Block?; target_id : String; reason : String; successor : String; rename_to : String; auth_id : String; auth_sha256 : String; span : Span }`
- `pub(all) struct MarsDocument { lang_version : String; is_delta : Bool; name : String; version : String; directives : Array[Directive]; blocks : Array[Block]; delta_items : Array[DeltaItem]; diagnostics : Array[Diagnostic] }`
- `pub fn parse_mars(file : String, source : String) -> MarsDocument`
- `pub fn canonical_row_hash(block : Block) -> String` (UTF-8 SHA-256 over normalized block fields!)
- `pub fn expand_selector(sel : String) -> Array[String]` (supports plain IDs, numeric ranges `A-001..A-010`, and brace patterns `IL-010{A,B}`!)

## Checker Contract (`src/checker`)
- `pub(all) struct ExternalFileDigest { path : String; actual_sha256 : String; exists : Bool }`
- `pub(all) struct DrWattEntry { id : String; uid : String; statement_digest : String }`
- `pub(all) struct CheckContext { file_digests : Array[ExternalFileDigest]; drwatt_entries : Array[DrWattEntry]; quint_symbols : Array[(String, String)]; check_fresh : Bool }`
- `pub(all) struct RowStatus { id : String; kind : String; status : String; priority : String; scope : String; closure : String; row_hash : String; covers : Array[String]; uses : Array[String]; proof_kind : String; proof_target : String; stale_source : Bool }`
- `pub(all) struct CheckResult { doc : @syntax.MarsDocument; rows : Array[RowStatus]; diagnostics : Array[@syntax.Diagnostic]; ok : Bool; uncovered_sources : Array[String]; stale_sources : Array[String] }`
- `pub fn check_document(doc : @syntax.MarsDocument, ctx : CheckContext) -> CheckResult`
- `pub fn apply_delta(base : @syntax.MarsDocument, delta : @syntax.MarsDocument) -> (@syntax.MarsDocument, Array[@syntax.Diagnostic])`
- `pub fn diff_documents(base : @syntax.MarsDocument, revised : @syntax.MarsDocument) -> Array[String]`

## Emitter Contract (`src/emit`)
- `pub fn emit_diagnostics_json(diags : Array[@syntax.Diagnostic]) -> String` (matches `mars-next/schemas/mars-diagnostic.v1.schema.json`!)
- `pub fn emit_status_json(res : @checker.CheckResult) -> String`
- `pub fn emit_graph_json(res : @checker.CheckResult) -> String` (matches `mars-next/schemas/mars-graph.v1.schema.json`!)
- `pub fn emit_lean_scaffold(res : @checker.CheckResult) -> String` (emits strict Lean 4 obligation & non-vacuity scaffold + typed `OWED` entries on partial modules!)

## Quality Bar
- Zero project-specific hardcodings (no `k15`, `sherlock`, or `selune` identifiers in `libs/mars/src/`!).
- All packages must pass `moon check --frozen --deny-warn` and `moon test --frozen --deny-warn` across `native`, `wasm`, and `js` (except `cmd/` native executable)!
- Pure MoonBit native verification (`mars1 self-test`, `mars1 verify-checklist`, and `cmd/verify_native_wbtest.mbt`) validates live CLI output against `mars-next/examples/token_escrow/obligations.mars`, `mars-next/examples/selune_commit_queue/obligations.mars`, and Draft 2020-12 JSON schemas in `mars-next/schemas/` via `src/emit/schema_check.mbt` with zero Python dependency.
