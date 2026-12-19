///|
/// External file hash record supplied by host CLI for artifact & `--fresh` verification.
#derive(Eq, @debug.Debug)
pub(all) struct ExternalFileDigest {
  path : String
  actual_sha256 : String
  exists : Bool
}

///|
/// DrWatt manifest entry supplied by host CLI for source coverage and digest freshness.
/// Keeps both `statement_digest` (live computed from `statement`) and `manifest_digest`
/// (stated inside `requirements.json` or companion `identities.json`) so stale manifest
/// digests are flagged even when the sentence and MARS row pin still agree.
#derive(Eq, @debug.Debug)
pub(all) struct DrWattEntry {
  id : String
  uid : String
  statement_digest : String
  manifest_digest : String
  source_path : String
  module_prefix : String
}

///|
/// Recursively loaded pinned `import` module record supplied by host CLI.
#derive(Eq, @debug.Debug)
pub(all) struct ImportedModule {
  alias_name : String
  prefix : String
  module_name : String
  declared_path : String
  sha256 : String
  doc : @syntax.MarsDocument
}

///|
/// Extracted `TREE <oid>` lines from a measured evidence receipt file.
#derive(Eq, @debug.Debug)
pub(all) struct ReceiptTreeInfo {
  path : String
  exists : Bool
  tree_lines : Array[String]
}

///|
/// Raw UTF-8 contents of a `source markdown` file for exact standalone label verification.
#derive(Eq, @debug.Debug)
pub(all) struct MarkdownSourceFile {
  path : String
  exists : Bool
  content : String
}

///|
/// Raw UTF-8 contents of an implementation source file referenced by `code_pin` or `x-code-pin.file`.
#derive(Eq, @debug.Debug)
pub(all) struct CodePinFile {
  path : String
  exists : Bool
  content : String
}

///|
/// Result of declaration-aware symbol lookup for `code_pin` / `x-code-pin.symbol`.
#derive(Eq, @debug.Debug)
pub(all) enum SymbolMatchResult {
  Matched(String)
  NotFound
  Ambiguous(Array[String])
}

///|
/// Parsed structured metadata extracted from a JSON receipt / proof policy file on disk,
/// used to bind `code_pin` digests to receipt inputs (`B5`) and resolve `witness` / `drop`
/// control obligation IDs (`C7`).
#derive(Eq, @debug.Debug)
pub(all) struct ReceiptEvidenceInfo {
  path : String
  exists : Bool
  source_digest : String
  computed_source_digest : String
  canonical_source_files : Array[String]
  candidate_digest : String
  computed_candidate_digest : String
  candidate_files : Array[String]
  production_sources : Array[(String, String)]
  positive_ids : Array[(String, String)]
  negative_ids : Array[(String, String)]
  consumer_row : String
  uses_any_bindings : Array[UsesAnySelection]
  uses_any_bindings_errors : Array[String]
  q02_receipt : Q02EvidenceReceipt?
}

///|
/// Validated review gate sidecar record (`mars-gate-sidecar.v1`) with computed freshness.
#derive(Eq, @debug.Debug)
pub(all) struct GateRecord {
  schema_version : Int32
  module_name : String
  row : String
  row_hash : String
  module_sha256 : String
  seat : String
  family : String
  verdict : String
  freshness : String
}

///|
/// Resolved source entry (DrWatt or Markdown) across root and imported modules.
#derive(Eq, @debug.Debug)
pub(all) struct ResolvedSource {
  module_prefix : String
  module_name : String
  path : String
  label : String
  uid : String
  digest : String?
  obsolete : Bool
}

///|
/// Resolved block across root and recursively imported modules with exact defining-module SHA-256.
#derive(Eq, @debug.Debug)
pub(all) struct ResolvedBlock {
  qualified_id : String
  local_id : String
  prefix : String
  module_name : String
  module_sha256 : String
  block : @syntax.Block
}

///|
/// Host-supplied verification context for `check_document`.
#derive(Eq, @debug.Debug)
pub(all) struct CheckContext {
  file_digests : Array[ExternalFileDigest]
  drwatt_entries : Array[DrWattEntry]
  quint_symbols : Array[(String, String)]
  check_fresh : Bool
  imported_modules : Array[ImportedModule]
  receipt_trees : Array[ReceiptTreeInfo]
  markdown_files : Array[MarkdownSourceFile]
  code_pin_files : Array[CodePinFile]
  audited_rows : Array[String]
  failed_rows : Array[String]
  gates : Array[GateRecord]
  extra_diagnostics : Array[@syntax.Diagnostic]
  receipt_infos : Array[ReceiptEvidenceInfo]
  lean_import_files : Array[CodePinFile]
  strict_lattice : Bool
  strict_trust_catalog : Bool
  consumer_uses_any_receipts : Array[(String, Array[UsesAnySelection])]
  loaded_packs : Array[DomainPackRecord]
}

///|
/// Computed per-row semantic status, closure classification, and dependency edges.
#derive(Eq, @debug.Debug)
pub(all) struct RowStatus {
  id : String
  local_id : String
  prefix : String
  module_sha256 : String
  kind : String
  status : String
  priority : String
  scope : String
  closure : String
  evidence_level : String
  row_hash : String
  covers : Array[String]
  uses : Array[String]
  uses_any : Array[Array[String]]
  selected_uses_any : Array[UsesAnySelection]
  given : Array[String]
  proof_kind : String
  proof_target : String
  proof_direction : String
  stale_source : Bool
  has_waiver : Bool
}

///|
/// Complete semantic check output derived from one resolved module graph.
#derive(Eq, @debug.Debug)
pub(all) struct CheckResult {
  doc : @syntax.MarsDocument
  rows : Array[RowStatus]
  resolved_blocks : Array[ResolvedBlock]
  imported_modules : Array[ImportedModule]
  resolved_sources : Array[ResolvedSource]
  gates : Array[GateRecord]
  audited_rows : Array[String]
  diagnostics : Array[@syntax.Diagnostic]
  ok : Bool
  uncovered_sources : Array[String]
  stale_sources : Array[String]
}

///|
/// First-class implementation-level formal proof lanes supported by MARS 1.0:
/// - `lean_bv_decide` (Lean 4 `bv_decide` bitvector proof)
/// - `llvm_ct_smt` (LLVM-IR relational constant-time + SMT check)
/// - `cbmc` (C bounded model checking proof)
/// - `binsec_rel` (binary-level relational constant-time proof)
/// - `cryptoline` (algebraic + bitvector limb-arithmetic equivalence proof)
/// - `saw` (Galois SAW LLVM/binary equivalence proof)
pub fn is_impl_proof_lane(lane : String) -> Bool {
  lane == "lean_bv_decide" ||
  lane == "llvm_ct_smt" ||
  lane == "cbmc" ||
  lane == "binsec_rel" ||
  lane == "cryptoline" ||
  lane == "saw"
}

///|
/// Returns true iff `lane` is an SMT / bounded-model-checking / symbolic
/// implementation-proof lane capped at evidence level `L2` under the
/// non-upgradable lattice (cannot claim `L3` or discharge `status proved`).
pub fn is_smt_capped_impl_lane(lane : String) -> Bool {
  lane == "llvm_ct_smt" ||
  lane == "cbmc" ||
  lane == "binsec_rel" ||
  lane == "cryptoline" ||
  lane == "saw"
}

///|
/// Returns true iff `lane` is any recognized MARS 1.0 proof lane (`lean`, `veil`,
/// or one of the 6 implementation-level formal proof lanes).
pub fn is_known_proof_lane(lane : String) -> Bool {
  lane == "lean" || lane == "veil" || is_impl_proof_lane(lane)
}

///|
/// Non-upgradable evidence lattice tier for a proof lane:
/// - `lean` => `"kernel-algebra"`
/// - `veil` => `"model-bounded"`
/// - `lean_bv_decide | llvm_ct_smt | cbmc | binsec_rel | cryptoline | saw` => `"impl-formal"`
/// - anything else => `"unknown"`
pub fn proof_lane_tier(lane : String) -> String {
  if lane == "lean" {
    "kernel-algebra"
  } else if lane == "veil" {
    "model-bounded"
  } else if is_impl_proof_lane(lane) {
    "impl-formal"
  } else {
    "unknown"
  }
}

///|
/// Returns true iff `lane` belongs to the declared MARS 1.0 assurance evidence-lane enum.
pub fn is_declared_evidence_lane(lane : String) -> Bool {
  match lane {
    "lean4"
    | "moon-prove"
    | "quint"
    | "llvm-ct-smt"
    | "llvm_ct_smt"
    | "dudect"
    | "ct-receipt"
    | "oracle-replay"
    | "c-asan"
    | "c11-asan-canary"
    | "native-test"
    | "adt-compile-fail"
    | "architecture-diagram"
    | "cbmc"
    | "cryptoline"
    | "binsec"
    | "binsec_rel"
    | "saw"
    | "lean_bv_decide"
    | "NonUpgradableEvidence"
    | "runtime-gate"
    | "dual-host-scaling"
    | "sim-parity" => true
    _ => false
  }
}

///|
/// Returns true iff an `evidence` block's `kind` is compatible with a row's declared
/// `x-evidence.lane` / `x-lane` under the non-upgradable evidence lattice (`C7`).
pub fn is_evidence_kind_compatible_with_lane(
  ev_kind : String,
  lane : String,
) -> Bool {
  match lane {
    "NonUpgradableEvidence" => false
    "lean4" =>
      ev_kind == "lean4" ||
      ev_kind == "lean" ||
      ev_kind == "x-lean.audit" ||
      ev_kind.has_suffix(".lean4") ||
      ev_kind.has_suffix(".lean")
    "moon-prove" =>
      ev_kind == "moon-prove" ||
      ev_kind.has_suffix(".moon-prove") ||
      ev_kind.has_suffix(".proof-receipt")
    "quint" =>
      ev_kind == "model-check" ||
      ev_kind == "counterexample" ||
      ev_kind == "simulation" ||
      ev_kind == "quint" ||
      ev_kind.has_suffix(".quint")
    "oracle-replay" | "native-test" | "runtime-gate" =>
      ev_kind == "conformance" ||
      ev_kind == "test" ||
      ev_kind == "differential" ||
      ev_kind == "benchmark" ||
      ev_kind == "runtime-gate" ||
      ev_kind.has_prefix("x-test.") ||
      ev_kind.has_prefix("x-oracle.")
    "sim-parity" =>
      ev_kind == "simulation" ||
      ev_kind == "conformance" ||
      ev_kind == "test" ||
      ev_kind == "differential"
    "ct-receipt" | "dudect" =>
      ev_kind == "ct-receipt" ||
      ev_kind == "dudect" ||
      ev_kind == "measurement" ||
      ev_kind == "benchmark" ||
      ev_kind.has_suffix(".ct-receipt") ||
      ev_kind.has_suffix(".dudect")
    "c-asan" | "c11-asan-canary" =>
      ev_kind == "c-asan" ||
      ev_kind == "c11-asan-canary" ||
      ev_kind == "test" ||
      ev_kind == "conformance" ||
      ev_kind.has_suffix(".c11-asan-canary") ||
      ev_kind.has_suffix(".c-asan")
    "dual-host-scaling" =>
      ev_kind == "benchmark" ||
      ev_kind == "measurement" ||
      ev_kind == "dual-host-scaling" ||
      ev_kind.has_suffix(".benchmark") ||
      ev_kind.has_suffix(".scaling")
    "adt-compile-fail" =>
      ev_kind == "adt-compile-fail" ||
      ev_kind == "compile-fail" ||
      ev_kind == "test" ||
      ev_kind == "conformance" ||
      ev_kind.has_suffix(".adt-compile-fail")
    "architecture-diagram" =>
      ev_kind == "architecture-diagram" ||
      ev_kind == "diagram" ||
      ev_kind.has_suffix(".diagram") ||
      ev_kind.has_suffix(".architecture-diagram")
    "lean_bv_decide" => ev_kind == "lean_bv_decide"
    "llvm-ct-smt" | "llvm_ct_smt" =>
      ev_kind == "llvm_ct_smt" || ev_kind == "llvm-ct-smt"
    "cbmc" => ev_kind == "cbmc"
    "cryptoline" => ev_kind == "cryptoline"
    "binsec" | "binsec_rel" => ev_kind == "binsec_rel" || ev_kind == "binsec"
    "saw" => ev_kind == "saw"
    _ => false
  }
}

///|
/// Empty default CheckContext (structural check without external `--fresh` hashes).
pub fn CheckContext::empty() -> CheckContext {
  {
    file_digests: [],
    drwatt_entries: [],
    quint_symbols: [],
    check_fresh: false,
    imported_modules: [],
    receipt_trees: [],
    markdown_files: [],
    code_pin_files: [],
    audited_rows: [],
    failed_rows: [],
    gates: [],
    extra_diagnostics: [],
    receipt_infos: [],
    lean_import_files: [],
    strict_lattice: false,
    strict_trust_catalog: false,
    consumer_uses_any_receipts: [],
    loaded_packs: [],
  }
}

///|
/// Counts release-blocking requirements (open/owed/blocked/stale MUST rows,
/// and SHOULD rows without an applicable waiver; MAY rows are excluded).
/// Operates over ALL resolved rows (root and imported modules).
pub fn release_blocker_count(res : CheckResult) -> Int32 {
  let mut blockers = 0
  for row in res.rows {
    if row.kind != "requirement" {
      continue
    }
    if row.priority == "MAY" {
      continue
    }
    let closed = row.closure == "model-proved" ||
      row.closure == "implementation-proved"
    if !closed {
      if row.priority == "MUST" {
        blockers = blockers + 1
      } else if row.priority == "SHOULD" && !row.has_waiver {
        blockers = blockers + 1
      }
    }
  }
  blockers
}
