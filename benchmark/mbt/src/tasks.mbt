///|
/// Controlled Benchmark Task Suite (Architecture Sec 20) anchored on `beta-app/ledgerflow`.
///
/// Separation of Concerns (P1-16 / R08):
/// - `TaskQuery` exposes ONLY the blinded problem query (`task_id`, `kind`, `title`,
///   `target_symbol`, `target_package`, `rg_query_terms`) to retrieval arms.
/// - `BenchmarkTask` holds the ground-truth reference sets (`ground_truth_code_refs`,
///   `ground_truth_doc_refs`) accessed EXCLUSIVELY by the independent post-retrieval scorer.

///|
/// Blinded retrieval query visible to Arms A-G (contains ZERO ground-truth labels).
#derive(Eq, Debug)
pub(all) struct TaskQuery {
  task_id : String
  kind : String
  title : String
  target_symbol : String
  target_package : String
  rg_query_terms : Array[String]
}

///|
/// Full benchmark task definition; ground-truth sets are read ONLY by post-retrieval scoring.
#derive(Eq, Debug)
pub(all) struct BenchmarkTask {
  task_id : String
  kind : String
  title : String
  target_symbol : String
  target_package : String
  rg_query_terms : Array[String]
  ground_truth_code_refs : Array[String]
  ground_truth_doc_refs : Array[String]
  affected_packages : Array[String]
  unaffected_packages : Array[String]
  triggers_concurrent_conflict : Bool
  touches_protected_obligation : Bool
  needs_non_code_knowledge : Bool
  edit_complexity : Double
}

///|
/// Project a `BenchmarkTask` down to its blinded `TaskQuery` (drops all ground-truth labels).
pub fn BenchmarkTask::to_blind_query(self : BenchmarkTask) -> TaskQuery {
  {
    task_id: self.task_id,
    kind: self.kind,
    title: self.title,
    target_symbol: self.target_symbol,
    target_package: self.target_package,
    rg_query_terms: self.rg_query_terms.copy(),
  }
}

///|
/// Single-factor ablation specification.
#derive(Eq, Debug)
pub(all) struct AblationSpec {
  name : String
  reference_arm : String
  description : String
}

///|
pub fn workloads() -> Array[String] {
  ["cold_repo", "warm_repeated", "high_source_churn"]
}

///|
/// Arms that execute live retrieval on an offline host.
/// Arm F (Neo4j) is probed and reported honestly as `NOT_MEASURED_OFFLINE` when unconfigured.
pub fn live_measured_arms() -> Array[String] {
  ["A", "B", "C", "D", "E", "G"]
}

///|
pub fn all_arms() -> Array[String] {
  ["A", "B", "C", "D", "E", "F", "G"]
}

///|
pub fn ablations() -> Array[AblationSpec] {
  [
    {
      name: "no_compiler_facts",
      reference_arm: "G",
      description: "Disable SQLite fact index while keeping context-pack formatting",
    },
    {
      name: "no_interface_body_digests",
      reference_arm: "G",
      description: "Disable interface/body digest separation (every edit invalidates dependents)",
    },
    {
      name: "no_evidence_cache",
      reference_arm: "G",
      description: "Disable content-addressed evidence cache (re-runs all packages every commit)",
    },
    {
      name: "no_replay",
      reference_arm: "G",
      description: "Disable semantic replay (concurrent same-package edits abort to retry)",
    },
    {
      name: "no_context_packs",
      reference_arm: "G",
      description: "Disable staged context packs (returns raw SQLite query dump)",
    },
    {
      name: "no_knowledge_layer",
      reference_arm: "E",
      description: "Remove Graphify non-code knowledge layer (Arm D vs Arm E)",
    },
  ]
}

///|
/// The 9 canonical Sec 20 benchmark tasks anchored on `beta-app/ledgerflow`.
pub fn benchmark_tasks() -> Array[BenchmarkTask] {
  [
    {
      task_id: "T1_comprehension",
      kind: "comprehension",
      title: "Explain seam isolation between ledger and auth plus gateway auth ordering",
      target_symbol: "Gateway::handle_transfer",
      target_package: "packages/api",
      rg_query_terms: ["handle_transfer", "trial_balance", "ledger:write"],
      ground_truth_code_refs: [
        "packages/api/api.mbt::handle_transfer",
        "packages/auth/auth.mbt::verify",
        "packages/ratelimit/ratelimit.mbt::allow",
        "packages/ledger/ledger.mbt::post",
      ],
      ground_truth_doc_refs: [
        "docs/architecture.md",
        "docs/ratelimit-and-api-runbook.md",
      ],
      affected_packages: ["packages/api"],
      unaffected_packages: [
        "packages/clock",
        "packages/auth",
        "packages/ledger",
        "packages/ledger/kernel",
        "packages/ratelimit",
        "packages/cli",
      ],
      triggers_concurrent_conflict: false,
      touches_protected_obligation: false,
      needs_non_code_knowledge: true,
      edit_complexity: 0.8,
    },
    {
      task_id: "T2_local_bug_fix",
      kind: "local_bug_fix",
      title: "Clamp negative timestamps and non-positive window size in clock::window_start",
      target_symbol: "window_start",
      target_package: "packages/clock",
      rg_query_terms: ["window_start", "is_expired"],
      ground_truth_code_refs: [
        "packages/clock/clock.mbt::window_start",
        "packages/clock/clock_test.mbt::window_start",
      ],
      ground_truth_doc_refs: [],
      affected_packages: ["packages/clock"],
      unaffected_packages: [
        "packages/auth",
        "packages/ledger",
        "packages/ledger/kernel",
        "packages/ratelimit",
        "packages/api",
        "packages/cli",
      ],
      triggers_concurrent_conflict: false,
      touches_protected_obligation: false,
      needs_non_code_knowledge: false,
      edit_complexity: 1.0,
    },
    {
      task_id: "T3_cross_file_bug_fix",
      kind: "cross_file_bug_fix",
      title: "Ensure canonical subject is used across auth verification and ratelimit bucket keys",
      target_symbol: "RateLimiter::allow",
      target_package: "packages/ratelimit",
      rg_query_terms: ["allow_subject", "normalize_subject", "verify"],
      ground_truth_code_refs: [
        "packages/auth/auth.mbt::normalize_subject",
        "packages/auth/auth.mbt::verify",
        "packages/ratelimit/ratelimit.mbt::allow",
        "packages/ratelimit/ratelimit.mbt::allow_subject",
        "packages/api/api.mbt::handle_transfer",
      ],
      ground_truth_doc_refs: ["docs/ratelimit-and-api-runbook.md"],
      affected_packages: ["packages/auth", "packages/ratelimit", "packages/api"],
      unaffected_packages: [
        "packages/clock",
        "packages/ledger",
        "packages/ledger/kernel",
        "packages/cli",
      ],
      triggers_concurrent_conflict: true,
      touches_protected_obligation: false,
      needs_non_code_knowledge: false,
      edit_complexity: 1.3,
    },
    {
      task_id: "T4_semantic_rename",
      kind: "semantic_rename",
      title: "Rename auth.normalize_subject to canonicalize_subject across callers under concurrent ReplaceBody",
      target_symbol: "normalize_subject",
      target_package: "packages/auth",
      rg_query_terms: ["normalize_subject", "extract_principal"],
      ground_truth_code_refs: [
        "packages/auth/auth.mbt::normalize_subject",
        "packages/auth/auth.mbt::extract_principal",
        "packages/auth/auth.mbt::verify",
        "packages/auth/auth_test.mbt::normalize_subject",
      ],
      ground_truth_doc_refs: [],
      affected_packages: ["packages/auth", "packages/ratelimit"],
      unaffected_packages: [
        "packages/clock",
        "packages/ledger",
        "packages/ledger/kernel",
        "packages/api",
        "packages/cli",
      ],
      triggers_concurrent_conflict: true,
      touches_protected_obligation: false,
      needs_non_code_knowledge: false,
      edit_complexity: 1.1,
    },
    {
      task_id: "T5_signature_migration",
      kind: "signature_migration",
      title: "Audit auth.verify(key, token, clock) callers across ratelimit, api, and tests",
      target_symbol: "verify",
      target_package: "packages/auth",
      rg_query_terms: ["verify", "FakeClock", "ExpiredToken"],
      ground_truth_code_refs: [
        "packages/clock/clock.mbt::Clock",
        "packages/auth/auth.mbt::verify",
        "packages/auth/auth_test.mbt::verify",
        "packages/ratelimit/ratelimit.mbt::allow",
        "packages/ratelimit/ratelimit_test.mbt::allow",
        "packages/api/api.mbt::handle_transfer",
        "packages/api/api.mbt::handle_balance",
        "packages/api/api_test.mbt::handle_transfer",
      ],
      ground_truth_doc_refs: ["docs/auth-expiry-adr.md"],
      affected_packages: [
        "packages/auth",
        "packages/ratelimit",
        "packages/api",
        "packages/cli",
      ],
      unaffected_packages: [
        "packages/clock",
        "packages/ledger",
        "packages/ledger/kernel",
      ],
      triggers_concurrent_conflict: true,
      touches_protected_obligation: false,
      needs_non_code_knowledge: false,
      edit_complexity: 1.8,
    },
    {
      task_id: "T6_dependency_upgrade",
      kind: "dependency_upgrade",
      title: "Verify packages/clock dependency wiring across packages/auth, ratelimit, and api",
      target_symbol: "packages/auth",
      target_package: "packages/auth",
      rg_query_terms: ["packages/clock", "moon.pkg", "Clock"],
      ground_truth_code_refs: [
        "packages/clock/clock.mbt::Clock",
        "packages/auth/moon.pkg::imports",
        "packages/auth/auth.mbt::verify",
        "packages/ratelimit/moon.pkg::imports",
        "packages/api/moon.pkg::imports",
      ],
      ground_truth_doc_refs: ["docs/architecture.md"],
      affected_packages: [
        "packages/auth",
        "packages/ratelimit",
        "packages/api",
        "packages/cli",
      ],
      unaffected_packages: [
        "packages/clock",
        "packages/ledger",
        "packages/ledger/kernel",
      ],
      triggers_concurrent_conflict: false,
      touches_protected_obligation: false,
      needs_non_code_knowledge: false,
      edit_complexity: 1.2,
    },
    {
      task_id: "T7_proof_repair",
      kind: "proof_repair",
      title: "Preserve checked arithmetic kernel proofs and conservation invariants in packages/ledger",
      target_symbol: "Ledger::post",
      target_package: "packages/ledger",
      rg_query_terms: ["trial_balance_exact", "verify_conservation", "apply_delta"],
      ground_truth_code_refs: [
        "packages/ledger/ledger.mbt::post",
        "packages/ledger/ledger.mbt::trial_balance_exact",
        "packages/ledger/ledger.mbt::verify_conservation",
        "packages/ledger/ledger_test.mbt::conservation",
      ],
      ground_truth_doc_refs: ["docs/double-entry-invariants.md"],
      affected_packages: [
        "packages/ledger",
        "packages/ledger/kernel",
        "packages/api",
        "packages/cli",
      ],
      unaffected_packages: [
        "packages/clock",
        "packages/auth",
        "packages/ratelimit",
      ],
      triggers_concurrent_conflict: false,
      touches_protected_obligation: true,
      needs_non_code_knowledge: false,
      edit_complexity: 1.5,
    },
    {
      task_id: "T8_resource_cancellation_bug",
      kind: "resource_cancellation_bug",
      title: "Ensure throttled or impossible-cost transfer leaves ledger and idempotency map clean",
      target_symbol: "Gateway::handle_transfer",
      target_package: "packages/api",
      rg_query_terms: ["handle_transfer", "Throttled", "DuplicateTransaction"],
      ground_truth_code_refs: [
        "packages/api/api.mbt::handle_transfer",
        "packages/ratelimit/ratelimit.mbt::allow",
        "packages/ledger/ledger.mbt::post",
        "packages/api/api_test.mbt::handle_transfer",
      ],
      ground_truth_doc_refs: [],
      affected_packages: ["packages/api", "packages/cli"],
      unaffected_packages: [
        "packages/clock",
        "packages/auth",
        "packages/ledger",
        "packages/ledger/kernel",
        "packages/ratelimit",
      ],
      triggers_concurrent_conflict: true,
      touches_protected_obligation: false,
      needs_non_code_knowledge: false,
      edit_complexity: 1.4,
    },
    {
      task_id: "T9_specification_change",
      kind: "specification_change",
      title: "Verify ADR-001 keyed HMAC + clock expiry policy without weakening protected obligations",
      target_symbol: "verify",
      target_package: "packages/auth",
      rg_query_terms: ["ExpiredToken", "expires_at_ms", "ADR-001"],
      ground_truth_code_refs: [
        "packages/auth/auth.mbt::verify",
        "packages/clock/clock.mbt::is_expired",
        "packages/ratelimit/ratelimit.mbt::allow",
        "packages/api/api.mbt::handle_transfer",
      ],
      ground_truth_doc_refs: [
        "docs/auth-expiry-adr.md",
        "docs/double-entry-invariants.md",
      ],
      affected_packages: [
        "packages/auth",
        "packages/ratelimit",
        "packages/api",
        "packages/cli",
      ],
      unaffected_packages: [
        "packages/clock",
        "packages/ledger",
        "packages/ledger/kernel",
      ],
      triggers_concurrent_conflict: false,
      touches_protected_obligation: true,
      needs_non_code_knowledge: true,
      edit_complexity: 1.6,
    },
  ]
}
