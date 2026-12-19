///| Core domain types for Selune Warden persistent process auditing.

///|
#derive(Eq, Debug)
pub(all) enum Severity {
  Critical
  High
  Medium
  Improvement
}

///|
pub fn Severity::to_string(self : Severity) -> String {
  match self {
    Critical => "CRITICAL"
    High => "HIGH"
    Medium => "MEDIUM"
    Improvement => "IMPROVEMENT"
  }
}

///|
pub fn Severity::rank(self : Severity) -> Int {
  match self {
    Critical => 0
    High => 1
    Medium => 2
    Improvement => 3
  }
}

///|
pub fn Severity::is_blocking(self : Severity, strict : Bool) -> Bool {
  match self {
    Critical | High => true
    Medium => strict
    Improvement => false
  }
}

///|
#derive(Eq, Debug)
pub(all) struct Finding {
  id : String
  category : String
  severity : Severity
  title : String
  evidence : String
  remediation : String
}

///|
#derive(Eq, Debug)
pub(all) struct HostSnapshot {
  stop_flag_present : Bool
  scratch_used_pct : Int
  /// Probed RAM-scratch path (host policy: SELUNE_WARDEN_SCRATCH_DIR, default /mnt/ai-scratch).
  scratch_path : String
  /// Device of the probed scratch path as "major:minor", or "absent" / "unknown".
  scratch_device : String
  /// Non-empty when the scratch path could not be measured (relative override,
  /// missing configured path, statvfs failure); reported as a HIGH.
  scratch_probe_error : String
  tmp_used_mib : Int
  shm_used_mib : Int
  worktree_count : Int
  git_head : String
  dirty_count : Int
}

///|
pub fn HostSnapshot::clean() -> HostSnapshot {
  {
    stop_flag_present: false,
    scratch_used_pct: 10,
    scratch_path: "/mnt/ai-scratch",
    scratch_device: "absent",
    scratch_probe_error: "",
    tmp_used_mib: 64,
    shm_used_mib: 32,
    worktree_count: 1,
    git_head: "0000000",
    dirty_count: 0,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PolicyConfig {
  max_scratch_pct : Int
  max_tmp_mib : Int
  max_shm_mib : Int
  max_worktrees : Int
  ignored_py_prefixes : Array[String]
  excluded_attr_prefixes : Array[String]
  cli_adapter_attr_prefixes : Array[String]
  strict_deliverable_prefixes : Array[String]
  binary_asset_extensions : Array[String]
}

///|
pub fn PolicyConfig::default() -> PolicyConfig {
  let root_adapter_doc_a = decode_ascii_codes([
    67, 76, 65, 85, 68, 69, 46, 109, 100,
  ])
  let root_adapter_doc_b = decode_ascii_codes([
    71, 69, 77, 73, 78, 73, 46, 109, 100,
  ])
  {
    max_scratch_pct: 80,
    max_tmp_mib: 1024,
    max_shm_mib: 1024,
    max_worktrees: 20,
    ignored_py_prefixes: [
      "spec/.lake/", ".lake/", "_build/", ".mooncakes/", ".git/", "node_modules/",
      "target/", "tools/vendor/", "games/selunecraft/audit/",
    ],
    excluded_attr_prefixes: [
      "docs/audit-governance/papers/", "docs/formal-methods/sources/", "docs/crypto-assurance/sources/",
      "docs/effect-concurrency-study/raw/", "docs/quint-veil-study/raw/", "docs/smt-solvers-study/raw/",
      "skills/halmos/corpus/", "docs/warden/", "docs/process-watcher/", "AGENTS.md",
      ".", "_build/", "spec/.lake/", "tools/vendor/", "games/selunecraft/audit/",
    ],
    cli_adapter_attr_prefixes: [
      "adapters/", "libs/adapter/", "libs/ramdisk/", "libs/cells/commands.mbt",
      "libs/validate/sandbox.mbt", "libs/validate/cmd/test_escape.mbt", "plugins/",
      "schemas/selune-agent-adapter.v1.schema.json", "scripts/selune-init.sh",
      "scripts/selune-guard-held-out.sh", "scripts/test-guard-held-out.sh",
      "llm-wiki/", "skills/humanizer/CHANGELOG.md", "skills/humanizer/README.md",
      "skills/humanizer/UPSTREAM.md", root_adapter_doc_a, root_adapter_doc_b,
      "docs/AGENT-CLI-ADAPTERS.md", "docs/FORK-AND-PLUGIN-ADAPTERS.md",
    ],
    strict_deliverable_prefixes: [
      "libs/crypto_", "libs/silverfire_", "libs/cardano_ledger/", "libs/formal_bridge/",
      "spec/", "proofs/", "ffi/", "bindings/", "site/silverfire/", "site/ecdsa-lab/",
      "site/cardano-lab/", "site/play/",
    ],
    binary_asset_extensions: [
      ".png", ".jpg", ".jpeg", ".webp", ".ico", ".wav", ".ogg", ".mp3", ".woff2",
      ".ttf", ".bin",
    ],
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ReceiptEntry {
  path : String
  exists : Bool
  content : String
}

///|
#derive(Eq, Debug)
pub(all) struct AbiSurface {
  path : String
  kind : String
  exists : Bool
  content : String
}

///|
#derive(Eq, Debug)
pub(all) struct CollectionStatus {
  walk_truncated : Bool
  walk_depth_capped : Bool
  walk_io_error : Bool
  truncated_reads : Array[String]
  failed_reads : Array[String]
  host_probe_errors : Array[String]
}

///|
pub fn CollectionStatus::clean() -> CollectionStatus {
  {
    walk_truncated: false,
    walk_depth_capped: false,
    walk_io_error: false,
    truncated_reads: [],
    failed_reads: [],
    host_probe_errors: [],
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MarsCodePin {
  mars_path : String
  line_no : Int
  raw_target : String
  resolved_target : String
  expected_sha256 : String
  symbol : String
}

///|
#derive(Eq, Debug)
pub(all) struct MarsFileSummary {
  mars_path : String
  pins : Array[MarsCodePin]
  requirement_count : Int
  drop_count : Int
  witness_count : Int
  /// Sum over stubbed requirement blocks of max(0, WHERE lines - drop lines).
  undropped_premises : Int
  /// Name of the first stubbed requirement with more WHERE premises than drops ("" if none).
  first_undropped_requirement : String
}

///|
#derive(Eq, Debug)
pub(all) struct MtimePair {
  source_path : String
  source_mtime : Int64
  derived_path : String
  derived_mtime : Int64
  label : String
}

///|
#derive(Eq, Debug)
pub(all) struct MirrorDigestPair {
  source_path : String
  source_sha256 : String
  mirror_path : String
  mirror_exists : Bool
  expected_source_sha256 : String
  pin_origin : String
}

///|
#derive(Eq, Debug)
pub(all) struct ChecklistReceiptRef {
  gate_id : String
  path : String
  from_receipt_paths : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AuditMetrics {
  scope : String
  cag_ids_present : Int
  cag_ids_expected : Int
  cag_receipts_verified : Int
  cag_receipts_total : Int
  mars_pins_verified : Int
  mars_pins_total : Int
  mirror_digests_verified : Int
  mirror_digests_total : Int
}

///|
pub fn AuditMetrics::empty() -> AuditMetrics {
  {
    scope: "all",
    cag_ids_present: 0,
    cag_ids_expected: 36,
    cag_receipts_verified: 0,
    cag_receipts_total: 0,
    mars_pins_verified: 0,
    mars_pins_total: 0,
    mirror_digests_verified: 0,
    mirror_digests_total: 0,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SkippedCheckEntry {
  id : String
  pack : String
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct OverlayTickRecord {
  id : String
  pack : String
  has_native_handler : Bool
  result : String
  level : String
  credited_gate_proof : Bool
  receipt_sha256 : String
  detail : String
}

///|
#derive(Eq, Debug)
pub(all) struct TickCheckInventory {
  enabled_packs : Array[String]
  executed_checks : Array[String]
  skipped_checks : Array[SkippedCheckEntry]
  overlay_records : Array[OverlayTickRecord]
}

///|
pub fn TickCheckInventory::empty() -> TickCheckInventory {
  {
    enabled_packs: ["core"],
    executed_checks: [],
    skipped_checks: [],
    overlay_records: [],
  }
}

///|
#derive(Eq, Debug)
pub(all) struct TickReport {
  timestamp_utc : String
  tick_number : Int
  repo_root : String
  host : HostSnapshot
  findings : Array[Finding]
  critical_count : Int
  high_count : Int
  medium_count : Int
  improvement_count : Int
  metrics : AuditMetrics
  inventory : TickCheckInventory
}

///|
#derive(Eq, Debug)
pub(all) struct LogStatus {
  log_exists : Bool
  total_ticks : Int
  latest_header : String
  latest_critical : Int
  latest_high : Int
  latest_medium : Int
  latest_improvement : Int
}
