///|
/// Silverfire v1.0.0 Q01 closed evidence vocabulary synced with `hoskinson/agentic_evidence`.
///
/// Enforces:
/// - `Q01-01`: `silverfire-evidence/2` receipt schema tag
/// - `Q01-06`: closed 3-word `ReceiptKind` (`evidence`, `gate`, `run-open`)
/// - `Q01-10`: closed exact 10-word `EvidenceVerdict` set where
///   `timeout`, `unknown`, `unsupported`, `cancelled`, and `tool-error`
///   are NEVER passing verdicts, and `NEEDS-RUN` is rejected as a Receipt result word.

///|
pub const SILVERFIRE_EVIDENCE_SCHEMA_V2 : String = "silverfire-evidence/2"

///|
/// Closed exact 10-word evidence verdict vocabulary (Q01-10).
/// `NEEDS-RUN` is a coordinator status for an absent Receipt, never a Receipt result word.
#derive(Eq, Debug)
pub(all) enum EvidenceVerdict {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
/// Canonical wire string for `EvidenceVerdict`.
pub fn EvidenceVerdict::as_str(self : EvidenceVerdict) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
/// Alias matching Silverfire wire-string conventions across modules.
pub fn EvidenceVerdict::to_wire_string(self : EvidenceVerdict) -> String {
  self.as_str()
}

///|
/// Canonical 0..9 code aligned with `hoskinson/agentic_evidence/proofs`.
pub fn EvidenceVerdict::code(self : EvidenceVerdict) -> Int {
  match self {
    Proved => 0
    Passed => 1
    Failed => 2
    Disproved => 3
    Counterexample => 4
    Timeout => 5
    Unknown => 6
    Unsupported => 7
    Cancelled => 8
    ToolError => 9
  }
}

///|
/// Strictly parse a wire string into one of the exact 10 `EvidenceVerdict` words.
/// Rejects `NEEDS-RUN`, `skipped`, `ok`, empty strings, and any other unlisted word.
pub fn EvidenceVerdict::parse(s : String) -> Result[EvidenceVerdict, String] {
  match s {
    "proved" => Ok(Proved)
    "passed" => Ok(Passed)
    "failed" => Ok(Failed)
    "disproved" => Ok(Disproved)
    "counterexample" => Ok(Counterexample)
    "timeout" => Ok(Timeout)
    "unknown" => Ok(Unknown)
    "unsupported" => Ok(Unsupported)
    "cancelled" => Ok(Cancelled)
    "tool-error" => Ok(ToolError)
    _ => Err("invalid EvidenceVerdict result word: " + s)
  }
}

///|
/// Optional parser for the exact 10 `EvidenceVerdict` words.
pub fn parse_evidence_verdict(s : String) -> EvidenceVerdict? {
  match EvidenceVerdict::parse(s) {
    Ok(v) => Some(v)
    Err(_) => None
  }
}

///|
/// All 10 `EvidenceVerdict` variants in canonical order (codes 0..9).
pub fn all_evidence_verdicts() -> Array[EvidenceVerdict] {
  [
    Proved,
    Passed,
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
}

///|
/// True iff this verdict is a passing outcome (`Proved` or `Passed`).
/// `timeout`, `unknown`, `unsupported`, `cancelled`, and `tool-error` are NEVER passing.
pub fn EvidenceVerdict::is_passing(self : EvidenceVerdict) -> Bool {
  match self {
    Proved | Passed => true
    Failed
    | Disproved
    | Counterexample
    | Timeout
    | Unknown
    | Unsupported
    | Cancelled
    | ToolError => false
  }
}

///|
/// True iff this verdict is one of the 5 inconclusive non-verdict words
/// (`timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`).
pub fn EvidenceVerdict::is_inconclusive(self : EvidenceVerdict) -> Bool {
  match self {
    Timeout | Unknown | Unsupported | Cancelled | ToolError => true
    Proved | Passed | Failed | Disproved | Counterexample => false
  }
}

///|
/// True iff this verdict is deterministic and eligible for read-set cache serving.
pub fn EvidenceVerdict::is_cache_servable(self : EvidenceVerdict) -> Bool {
  !self.is_inconclusive()
}

///|
/// Closed 3-word Receipt kind enumeration (Q01-06).
#derive(Eq, Debug)
pub(all) enum ReceiptKind {
  Evidence
  Gate
  RunOpen
}

///|
pub fn ReceiptKind::as_str(self : ReceiptKind) -> String {
  match self {
    Evidence => "evidence"
    Gate => "gate"
    RunOpen => "run-open"
  }
}

///|
pub fn ReceiptKind::code(self : ReceiptKind) -> Int {
  match self {
    Evidence => 0
    Gate => 1
    RunOpen => 2
  }
}

///|
pub fn ReceiptKind::parse(s : String) -> Result[ReceiptKind, String] {
  match s {
    "evidence" => Ok(Evidence)
    "gate" => Ok(Gate)
    "run-open" => Ok(RunOpen)
    _ => Err("invalid ReceiptKind: " + s)
  }
}

///|
pub fn all_receipt_kinds() -> Array[ReceiptKind] {
  [Evidence, Gate, RunOpen]
}

///|
/// Non-upgradable four-tier evidence lattice level (`L0`..`L3`).
#derive(Eq, Debug)
pub(all) enum EvidenceLevel {
  L0
  L1
  L2
  L3
}

///|
pub fn EvidenceLevel::as_str(self : EvidenceLevel) -> String {
  match self {
    L0 => "L0"
    L1 => "L1"
    L2 => "L2"
    L3 => "L3"
  }
}

///|
pub fn EvidenceLevel::to_rank(self : EvidenceLevel) -> Int {
  match self {
    L0 => 0
    L1 => 1
    L2 => 2
    L3 => 3
  }
}

///|
pub fn EvidenceLevel::parse(s : String) -> Result[EvidenceLevel, String] {
  match s {
    "L0" => Ok(L0)
    "L1" => Ok(L1)
    "L2" => Ok(L2)
    "L3" => Ok(L3)
    _ => Err("invalid EvidenceLevel: " + s)
  }
}
