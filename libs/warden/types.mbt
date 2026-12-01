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
}

///|
pub fn PolicyConfig::default() -> PolicyConfig {
  {
    max_scratch_pct: 80,
    max_tmp_mib: 1024,
    max_shm_mib: 1024,
    max_worktrees: 20,
    ignored_py_prefixes: [
      "spec/.lake/", ".lake/", "_build/", ".mooncakes/", ".git/", "node_modules/",
      "target/", "tools/vendor/",
    ],
    excluded_attr_prefixes: [
      "docs/audit-governance/papers/", "docs/formal-methods/sources/", "docs/crypto-assurance/sources/",
      "skills/halmos/corpus/", "docs/warden/", "docs/process-watcher/", "AGENTS.md",
      ".", "_build/", "spec/.lake/", "tools/vendor/",
    ],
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
