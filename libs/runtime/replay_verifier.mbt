///|
/// Core `ReplayVerifier` interface and pure cryptographic replay-outcome
/// verification helpers (`Q06-09`).
///
/// Strictly core-only: `libs/runtime` holds zero external replay-engine types
/// or imports so core modules compile independently of externalized adapters.

///|
#derive(Eq, Debug)
pub(all) struct ReplayClaim {
  tree_oid : String
  toolchain_digest : String
  subject : String
  command : Array[String]
  expected_result : EvidenceStatus
  expected_level : String
  evidence_receipt_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) enum ReplayCheckOutcome {
  ReplayMatched(
    tree_oid~ : String,
    toolchain_digest~ : String,
    result~ : EvidenceStatus,
    evidence_level~ : String,
    replay_log_bytes~ : Bytes,
    replay_log_sha256~ : String
  )
  ReplayDiverged(
    field~ : String,
    expected~ : String,
    actual~ : String,
    replay_log_sha256~ : String
  )
  ReplayUnavailable(reason~ : String)
}

///|
/// Typed replay divergence categories (`W2-06`).
#derive(Eq, Debug)
pub(all) enum ReplayDivergenceKind {
  ReplayTreeDivergence
  ReplayToolchainDivergence
  ReplayCommandDivergence
  ReplayReceiptDivergence
  ReplaySubjectDivergence
  ReplayExitCodeDivergence
  ReplayObservationsDivergence
  ReplayVerdictDivergence
  ReplayLevelDivergence
  ReplayMetadataDivergence(String)
}

///|
pub fn ReplayDivergenceKind::code(self : ReplayDivergenceKind) -> String {
  match self {
    ReplayTreeDivergence => "replay-tree-divergence"
    ReplayToolchainDivergence => "replay-toolchain-divergence"
    ReplayCommandDivergence => "replay-command-divergence"
    ReplayReceiptDivergence => "replay-receipt-divergence"
    ReplaySubjectDivergence => "replay-subject-divergence"
    ReplayExitCodeDivergence => "replay-exit-code-divergence"
    ReplayObservationsDivergence => "replay-observations-divergence"
    ReplayVerdictDivergence => "replay-verdict-divergence"
    ReplayLevelDivergence => "replay-level-divergence"
    ReplayMetadataDivergence(field) => "replay-" + field + "-divergence"
  }
}

///|
/// Specification for executing a cell command through a `CellRunner` (`Q06-09`, `W2-06`).
/// `execution_receipt_sha256` binds the launched run to its target receipt digest;
/// `execution_tree_oid` and `execution_toolchain_digest` are NEVER caller-supplied
/// here and MUST be captured live at run time by the `CellRunner`.
#derive(Eq, Debug)
pub(all) struct CellRunSpec {
  workflow_id : String
  cell_id : String
  subject : String
  command : Array[String]
  cwd : String?
  env : Map[String, String]
  timeout_ms : Int64
  execution_receipt_sha256 : String
}

///|
/// Completed execution record returned by a `CellRunner` (`Q06-09`, `W2-06`).
/// Captures verified live execution identity at run time:
/// - `execution_tree_oid` from live `git rev-parse HEAD^{tree}` in execution repo/cwd
/// - `execution_toolchain_digest` from live SHA-256 of `toolchain.lock`
/// - `execution_command` exact argv executed
/// - `execution_receipt_sha256` receipt digest bound when launched/recorded
#derive(Eq, Debug)
pub(all) struct CellRunRecord {
  workflow_id : String
  cell_id : String
  subject : String
  execution_command : Array[String]
  execution_tree_oid : String
  execution_toolchain_digest : String
  execution_receipt_sha256 : String
  exit_code : Int
  stdout : String
  stderr : String
  log_bytes : Bytes
  log_sha256 : String
  completed : Bool
}

///|
/// Core `CellRunner` interface implemented by externalized adapters (`Q06-08`/`Q06-09`).
pub(open) trait CellRunner {
  run_cell(Self, CellRunSpec) -> Result[CellRunRecord, String]
}

///|
/// Core content-addressed `ArtifactStore` interface implemented by externalized adapters (`Q06-08`/`Q06-09`).
pub(open) trait ArtifactStore {
  put_artifact(Self, Bytes) -> Result[String, String]
  get_artifact(Self, String) -> Result[Bytes, String]
  has_artifact(Self, String) -> Bool
}

///|
/// Core `ReplayVerifier` interface implemented by externalized replay adapters
/// outside the core libraries (`Q06-08`/`Q06-09`).
pub(open) trait ReplayVerifier {
  verify_replay_claim(Self, ReplayClaim) -> ReplayCheckOutcome
}

///|
fn rt_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn rt_hex_nibble(n : UInt) -> Char {
  let d = (n & 0xFU).reinterpret_as_int()
  if d < 10 {
    (48 + d).unsafe_to_char()
  } else {
    (87 + d).unsafe_to_char()
  }
}

///|
/// Pure self-contained FIPS 180-4 SHA-256 over arbitrary bytes (zero external deps).
pub fn replay_sha256_bytes_hex(data : Bytes) -> String {
  let k : FixedArray[UInt] = [
    0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
    0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
    0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
    0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
    0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
    0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
    0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
    0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
    0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
    0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
    0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
  ]
  let mut h0 : UInt = 0x6a09e667U
  let mut h1 : UInt = 0xbb67ae85U
  let mut h2 : UInt = 0x3c6ef372U
  let mut h3 : UInt = 0xa54ff53aU
  let mut h4 : UInt = 0x510e527fU
  let mut h5 : UInt = 0x9b05688cU
  let mut h6 : UInt = 0x1f83d9abU
  let mut h7 : UInt = 0x5be0cd19U

  let len = data.length()
  let bit_len = len.to_uint64() * 8UL
  let rem = (len + 9) % 64
  let pad_zeros = if rem == 0 { 0 } else { 64 - rem }
  let total_len = len + 1 + pad_zeros + 8
  let buf = FixedArray::make(total_len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    buf[i] = data[i]
  }
  buf[len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf[total_len - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }

  let w = FixedArray::make(64, 0U)
  let mut off = 0
  while off < total_len {
    for i = 0; i < 16; i = i + 1 {
      let j = off + i * 4
      w[i] = (buf[j].to_uint() << 24) |
        (buf[j + 1].to_uint() << 16) |
        (buf[j + 2].to_uint() << 8) |
        buf[j + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = rt_rotr32(w[i - 15], 7) ^
        rt_rotr32(w[i - 15], 18) ^
        (w[i - 15] >> 3)
      let s1 = rt_rotr32(w[i - 2], 17) ^
        rt_rotr32(w[i - 2], 19) ^
        (w[i - 2] >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i = 0; i < 64; i = i + 1 {
      let s1 = rt_rotr32(e, 6) ^ rt_rotr32(e, 11) ^ rt_rotr32(e, 25)
      let ch = (e & f) ^ ((e ^ 0xFFFFFFFFU) & g)
      let t1 = h + s1 + ch + k[i] + w[i]
      let s0 = rt_rotr32(a, 2) ^ rt_rotr32(a, 13) ^ rt_rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let t2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + t1
      d = c
      c = b
      b = a
      a = t1 + t2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    off = off + 64
  }

  let words : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let sb = StringBuilder()
  for wi = 0; wi < 8; wi = wi + 1 {
    let v = words[wi]
    for s = 7; s >= 0; s = s - 1 {
      sb.write_char(rt_hex_nibble(v >> (s * 4)))
    }
  }
  sb.to_string()
}

///|
fn rt_is_hex_lower(s : String, start : Int, len : Int) -> Bool {
  if s.length() != start + len {
    return false
  }
  for i = start; i < start + len; i = i + 1 {
    let c = s.code_unit_at(i).to_int()
    let ok = (c >= 48 && c <= 57) || (c >= 97 && c <= 102)
    if !ok {
      return false
    }
  }
  true
}

///|
/// Normalize a valid SHA-256 digest (`<64-hex>`, `sha256:<64-hex>`, or `tc:sha256:<64-hex>`)
/// to its canonical 64-character lowercase hex string. Returns `None` if malformed.
pub fn normalize_replay_sha256_hex(s : String) -> String? {
  if rt_is_hex_lower(s, 0, 64) {
    return Some(s)
  }
  if s.has_prefix("sha256:") && rt_is_hex_lower(s, 7, 64) {
    return Some(s[7:].to_owned())
  }
  if s.has_prefix("tc:sha256:") && rt_is_hex_lower(s, 10, 64) {
    return Some(s[10:].to_owned())
  }
  None
}

///|
fn rt_commands_equal(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
/// Verify a `CellRunRecord`'s run-time captured identity (`execution_command`,
/// `execution_tree_oid`, `execution_toolchain_digest`, `execution_receipt_sha256`)
/// against expected values, returning the exact typed `ReplayDivergenceKind` on
/// mismatch (`W2-06`).
pub fn verify_cell_run_identity(
  record : CellRunRecord,
  expected_command~ : Array[String],
  expected_tree_oid~ : String,
  expected_toolchain_digest~ : String,
  expected_receipt_sha256~ : String,
  alternate_receipt_sha256? : String = "",
) -> Result[Unit, ReplayDivergenceKind] {
  if !rt_commands_equal(record.execution_command, expected_command) {
    return Err(ReplayDivergenceKind::ReplayCommandDivergence)
  }
  if record.execution_tree_oid == "" ||
    record.execution_tree_oid != expected_tree_oid {
    return Err(ReplayDivergenceKind::ReplayTreeDivergence)
  }
  match
    (
      normalize_replay_sha256_hex(record.execution_toolchain_digest),
      normalize_replay_sha256_hex(expected_toolchain_digest),
    ) {
    (Some(a), Some(b)) =>
      if a != b {
        return Err(ReplayDivergenceKind::ReplayToolchainDivergence)
      }
    _ => return Err(ReplayDivergenceKind::ReplayToolchainDivergence)
  }
  let rcpt_match = record.execution_receipt_sha256 != "" &&
    (
      record.execution_receipt_sha256 == expected_receipt_sha256 ||
      (
        alternate_receipt_sha256 != "" &&
        record.execution_receipt_sha256 == alternate_receipt_sha256
      )
    )
  if !rcpt_match {
    return Err(ReplayDivergenceKind::ReplayReceiptDivergence)
  }
  Ok(())
}

///|
/// Independent core verification through any `ReplayVerifier` implementation (`Q06-09`):
/// verifies that the returned outcome matches the claim's tree OID, toolchain digest,
/// expected verdict, expected evidence level, AND that `replay_log_bytes` hashes
/// strictly to `replay_log_sha256` (never trusting unverified caller booleans).
pub fn[V : ReplayVerifier] verify_replay_via_interface(
  verifier : V,
  claim : ReplayClaim,
) -> Result[ReplayCheckOutcome, String] {
  if claim.tree_oid == "" ||
    claim.toolchain_digest == "" ||
    claim.evidence_receipt_sha256 == "" {
    return Err("replay claim missing required tree_oid, toolchain_digest, or receipt sha256")
  }
  if claim.subject == "" {
    return Err("replay claim missing required subject")
  }
  if claim.command.length() == 0 || claim.command[0] == "" {
    return Err("replay claim missing required command")
  }
  let outcome = verifier.verify_replay_claim(claim)
  match outcome {
    ReplayUnavailable(reason~) => Err("replay unavailable: " + reason)
    ReplayDiverged(field~, expected~, actual~, ..) =>
      Err(
        "replay diverged on " +
        field +
        ": expected=" +
        expected +
        " actual=" +
        actual,
      )
    ReplayMatched(
      tree_oid~,
      toolchain_digest~,
      result~,
      evidence_level~,
      replay_log_bytes~,
      replay_log_sha256~
    ) => {
      if replay_log_bytes.length() == 0 {
        return Err("replay log bytes must be non-empty")
      }
      let actual_log_sha = replay_sha256_bytes_hex(replay_log_bytes)
      if actual_log_sha != replay_log_sha256 {
        return Err(
          "replay log SHA-256 mismatch: claimed=" +
          replay_log_sha256 +
          " actual=" +
          actual_log_sha,
        )
      }
      if tree_oid != claim.tree_oid {
        return Err(
          "replay-tree-divergence: expected=" +
          claim.tree_oid +
          " actual=" +
          tree_oid,
        )
      }
      if toolchain_digest != claim.toolchain_digest {
        return Err(
          "replay-toolchain-divergence: expected=" +
          claim.toolchain_digest +
          " actual=" +
          toolchain_digest,
        )
      }
      if result != claim.expected_result {
        return Err(
          "replay-verdict-divergence: expected=" +
          claim.expected_result.as_wire_string() +
          " actual=" +
          result.as_wire_string(),
        )
      }
      if evidence_level != claim.expected_level {
        return Err(
          "replay-level-divergence: expected=" +
          claim.expected_level +
          " actual=" +
          evidence_level,
        )
      }
      Ok(outcome)
    }
  }
}
