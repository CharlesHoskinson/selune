///|
/// Frozen Selune v0.3.0 cross-cell contract types (`Tasks 1.1 & 1.2`).
/// Pure portable MoonBit with zero ambient I/O or FFI so all 4 targets
/// (`native`, `wasm`, `wasm-gc`, `js`) agree bit-for-bit (`SCR-007`, `SCR-008`).

///|
pub const CRYPTO_CONTRACT_VERSION : Int32 = 1

///|
#derive(Eq, Debug)
pub(all) enum TargetArch {
  Native
  Wasm
  WasmGc
  Js
}

///|
#derive(Eq, Debug)
pub(all) enum CryptoSuite {
  Sha256
  Ed25519Pure
  ChaCha20Poly1305
  X25519Wrap
  FrostEd25519
}

///|
pub fn CryptoSuite::wire_tag(self : CryptoSuite) -> Int32 {
  match self {
    Sha256 => 1
    Ed25519Pure => 2
    ChaCha20Poly1305 => 3
    X25519Wrap => 4
    FrostEd25519 => 5
  }
}

///|
pub fn CryptoSuite::from_wire_tag(tag : Int32) -> CryptoSuite? {
  match tag {
    1 => Some(Sha256)
    2 => Some(Ed25519Pure)
    3 => Some(ChaCha20Poly1305)
    4 => Some(X25519Wrap)
    5 => Some(FrostEd25519)
    _ => None
  }
}

///|
/// Stable cross-target error codes (`SCR-008`, `SCR-017`, `SCR-022`, `SCR-029`).
#derive(Eq, Debug)
pub(all) enum ProtocolErrorCode {
  Ok
  InvalidEncoding
  TrailingBytes
  NonMinimalLength
  InvalidFieldOrder
  DepthLimitExceeded
  SizeLimitExceeded
  UnauthorizedOperation
  ExportForbidden
  StaleKeyHandle
  RevokedKey
  NonceAlreadyReserved
  UnresolvedProviderOutcome
  OutOfGas
  MemoryLimitExceeded
  StackLimitExceeded
  HostCallLimitExceeded
  OutputLimitExceeded
  ForbiddenCapability
  StaleParent
  StaleTicket
  InvalidProof
  BoundaryMismatch
  ConflictDetected
}

///|
pub fn ProtocolErrorCode::code(self : ProtocolErrorCode) -> Int32 {
  match self {
    Ok => 0
    InvalidEncoding => 1001
    TrailingBytes => 1002
    NonMinimalLength => 1003
    InvalidFieldOrder => 1004
    DepthLimitExceeded => 1005
    SizeLimitExceeded => 1006
    UnauthorizedOperation => 2001
    ExportForbidden => 2002
    StaleKeyHandle => 2003
    RevokedKey => 2004
    NonceAlreadyReserved => 2005
    UnresolvedProviderOutcome => 2006
    OutOfGas => 3001
    MemoryLimitExceeded => 3002
    StackLimitExceeded => 3003
    HostCallLimitExceeded => 3004
    OutputLimitExceeded => 3005
    ForbiddenCapability => 3006
    StaleParent => 4001
    StaleTicket => 4002
    InvalidProof => 4003
    BoundaryMismatch => 5001
    ConflictDetected => 5002
  }
}

///|
/// 32-byte canonical digest (`SCR-017`, `SCR-018`, `SCR-023`).
#derive(Debug)
pub struct Digest32 {
  priv bytes : FixedArray[Byte]
}

///|
pub fn Digest32::zero() -> Digest32 {
  { bytes: FixedArray::make(32, b'\x00'), }
}

///|
pub fn Digest32::from_bytes(src : Bytes) -> Digest32? {
  if src.length() != 32 {
    return None
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = src[i]
  }
  Some({ bytes: out, })
}

///|
pub fn Digest32::from_fixed(src : FixedArray[Byte]) -> Digest32? {
  if src.length() != 32 {
    return None
  }
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = src[i]
  }
  Some({ bytes: out, })
}

///|
pub fn Digest32::to_bytes(self : Digest32) -> Bytes {
  Bytes::from_array(self.bytes)
}

///|
pub fn Digest32::to_hex(self : Digest32) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=64)
  for i = 0; i < 32; i = i + 1 {
    let b = self.bytes[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
pub impl Eq for Digest32 with fn equal(self, other) {
  let mut diff = 0
  for i = 0; i < 32; i = i + 1 {
    diff = diff | (self.bytes[i].to_int() ^ other.bytes[i].to_int())
  }
  diff == 0
}

///|
/// Physical key + epoch + nonce identity (`SCR-035`, `SCR-036`, `seal.admit`, `seal.reserve`).
#derive(Eq, Debug)
pub(all) struct NonceIdentity {
  key_id : String
  key_epoch : Int64
  nonce_hex : String
}

///|
/// Opaque key capability policy (`SCR-001`, `SCR-022`).
#derive(Eq, Debug)
pub(all) enum KeyOperation {
  Sign
  Verify
  Seal
  Open
  Wrap
  Unwrap
  Derive
  ThresholdCommit
  ThresholdSign
}

///|
#derive(Eq, Debug)
pub(all) struct KeyPolicy {
  key_id : String
  suite : CryptoSuite
  key_epoch : Int64
  exportable : Bool
  revoked : Bool
  allowed_ops : Array[KeyOperation]
}

///|
pub fn KeyPolicy::allows(self : KeyPolicy, op : KeyOperation) -> Bool {
  if self.revoked {
    return false
  }
  for a in self.allowed_ops {
    if a == op {
      return true
    }
  }
  false
}

///|
/// Durable provider request identity & post-dispatch outcome (`SCR-022`, `SCR-035`, `ALG-007`).
#derive(Eq, Debug)
pub(all) struct RequestIdentity {
  request_id : String
  intent_digest : Digest32
  key_id : String
  key_epoch : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum ProviderOutcome {
  Pending
  Resolved(Digest32)
  Rejected(ProtocolErrorCode)
  Unresolved(String)
}

///|
/// Bounded admission limits shared across scheduler, VM, and codec (`SCR-009`, `SCR-017`, `SCR-030`).
#derive(Eq, Debug)
pub(all) struct ResourceCeiling {
  max_items : Int32
  max_bytes : Int32
  max_depth : Int32
  max_snapshots : Int32
  max_work_units : Int64
  max_gas : Int64
}

///|
pub fn ResourceCeiling::default_v030() -> ResourceCeiling {
  {
    max_items: 256,
    max_bytes: 1048576,
    max_depth: 32,
    max_snapshots: 64,
    max_work_units: 100000L,
    max_gas: 10000000L,
  }
}

///|
/// Versioned domain-separated transcript header (`SCR-017`, `SCR-037`).
#derive(Eq, Debug)
pub(all) struct TranscriptHeader {
  protocol_id : String
  version : Int32
  suite : CryptoSuite
  role : String
  message_type : String
}

///|
/// Proof receipt verdicts (`SCR-010`, `SCR-023`).
#derive(Eq, Debug)
pub(all) enum ProofGoalVerdict {
  Proved
  Timeout
  Unknown
  Unsupported
  Disproved
  ToolError
}

///|
#derive(Eq, Debug)
pub(all) enum ProofPrelude {
  DefaultUnbounded
  MachineInt
}

///|
#derive(Eq, Debug)
pub(all) struct GoalVerdictRecord {
  symbol : String
  goal_id : String
  source_span : String
  verdict : ProofGoalVerdict
  assumptions : Array[String]
  contract_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ProofReceipt {
  package_name : String
  target : TargetArch
  prelude : ProofPrelude
  toolchain_version : String
  solver_version : String
  whyml_digest : String
  candidate_digest : String
  dependencies : Array[String]
  goals : Array[GoalVerdictRecord]
}

///|
fn is_sha256_hex64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for ch in s {
    let ok = (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f')
    if !ok {
      return false
    }
  }
  true
}

///|
pub fn ProofReceipt::is_strictly_proved(
  self : ProofReceipt,
  required_prelude : ProofPrelude,
  expected_candidate_digest : String,
) -> Bool {
  if self.prelude != required_prelude {
    return false
  }
  if self.candidate_digest != expected_candidate_digest ||
    self.whyml_digest.length() == 0 ||
    self.toolchain_version.length() == 0 ||
    self.solver_version.length() == 0 {
    return false
  }
  if self.goals.is_empty() {
    return false
  }
  for g in self.goals {
    if g.verdict != Proved ||
      !g.assumptions.is_empty() ||
      g.goal_id.length() == 0 ||
      !is_sha256_hex64(g.contract_digest) {
      return false
    }
  }
  true
}

///|
pub fn ProofReceipt::is_strictly_proved_for_goals(
  self : ProofReceipt,
  required_prelude : ProofPrelude,
  expected_candidate_digest : String,
  expected_goal_ids : Array[String],
) -> Bool {
  if expected_goal_ids.is_empty() {
    return false
  }
  if !self.is_strictly_proved(required_prelude, expected_candidate_digest) {
    return false
  }
  // Reject duplicate goal_ids in receipt
  for i = 0; i < self.goals.length(); i = i + 1 {
    for j = i + 1; j < self.goals.length(); j = j + 1 {
      if self.goals[i].goal_id == self.goals[j].goal_id {
        return false
      }
    }
  }
  // Every expected goal_id must be present and Proved
  for req_id in expected_goal_ids {
    if req_id.length() == 0 {
      return false
    }
    let mut found = false
    for g in self.goals {
      if g.goal_id == req_id && g.verdict == Proved {
        found = true
        break
      }
    }
    if !found {
      return false
    }
  }
  true
}

///|
/// Strictly verify that `self` discharges the exact expected `(goal_id, contract_digest)`
/// inventory under `required_prelude` and `expected_candidate_digest`, with zero duplicate
/// goal IDs, zero unproved/assumption-bearing goals, and zero unexpected extra goals (`SOL-V030-03`).
pub fn ProofReceipt::is_strictly_proved_for_goal_contracts(
  self : ProofReceipt,
  required_prelude : ProofPrelude,
  expected_candidate_digest : String,
  expected_goal_contracts : Array[(String, String)],
) -> Bool {
  if expected_goal_contracts.is_empty() {
    return false
  }
  if !self.is_strictly_proved(required_prelude, expected_candidate_digest) {
    return false
  }
  // Reject duplicate goal_ids in expected_goal_contracts
  for i = 0; i < expected_goal_contracts.length(); i = i + 1 {
    if expected_goal_contracts[i].0.length() == 0 ||
      !is_sha256_hex64(expected_goal_contracts[i].1) {
      return false
    }
    for j = i + 1; j < expected_goal_contracts.length(); j = j + 1 {
      if expected_goal_contracts[i].0 == expected_goal_contracts[j].0 {
        return false
      }
    }
  }
  // Reject duplicate goal_ids in receipt
  for i = 0; i < self.goals.length(); i = i + 1 {
    for j = i + 1; j < self.goals.length(); j = j + 1 {
      if self.goals[i].goal_id == self.goals[j].goal_id {
        return false
      }
    }
  }
  // Exact 1-to-1 goal set match: no missing expected goals and no unexpected extra goals
  if self.goals.length() != expected_goal_contracts.length() {
    return false
  }
  for req in expected_goal_contracts {
    let (req_id, expected_cd) = req
    let mut found = false
    for g in self.goals {
      if g.goal_id == req_id &&
        g.verdict == Proved &&
        g.assumptions.is_empty() &&
        g.contract_digest == expected_cd {
        found = true
        break
      }
    }
    if !found {
      return false
    }
  }
  true
}
