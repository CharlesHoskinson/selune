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
/// Validated review gate sidecar record (`mars-gate-sidecar.v1`) with computed freshness.
#derive(Eq, @debug.Debug)
pub(all) struct GateRecord {
  schema_version : Int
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
  gates : Array[GateRecord]
  extra_diagnostics : Array[@syntax.Diagnostic]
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
  row_hash : String
  covers : Array[String]
  uses : Array[String]
  given : Array[String]
  proof_kind : String
  proof_target : String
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
    gates: [],
    extra_diagnostics: [],
  }
}

///|
/// Counts release-blocking requirements (open/owed/blocked/stale MUST rows,
/// and SHOULD rows without an applicable waiver; MAY rows are excluded).
/// Operates over ALL resolved rows (root and imported modules).
pub fn release_blocker_count(res : CheckResult) -> Int {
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
