///|
/// Silverfire v1.0.0 Q05 Lock Model & Q14-30 Prelude Pin types and primitives.

///|
/// Sentinel hash value forbidden at release gates for any executed tool (Q05-06).
pub let needs_run_sentinel : String = "NEEDS-RUN"

///|
/// Canonical domain separator for sorted length-prefixed `ToolchainDigest` (Q05-01).
pub let toolchain_digest_domain : String = "silverfire-toolchain-digest/1"

///|
/// Pinned SHA-256 of the MoonBit 1.0 RC2 machine-integer proof prelude
/// (`prelude_proof_machine_int/moonbit_builtin_prelude.mlw`, Q14-30).
pub let pinned_machine_int_prelude_sha256 : String = "98d786c01f87a8eb14333f6a08128520a25a7c0b877d74490ee923e616177bea"

///|
/// Canonical filename of the machine-integer proof prelude inside `MOON_PROVE_PRELUDE_OVERRIDE` (`Q14-30`).
pub let machine_int_prelude_filename : String = "moonbit_builtin_prelude.mlw"

///|
/// Canonical SHA-256 of the published `libs/identity/corpus/ears_digest_vectors.json`
/// conformance vector corpus (`Q03-02`, `Q03-03`).
pub let published_ears_vectors_sha256 : String = "b7dc717795a4fe5e20c0bf07fb013232fc0c187d56010a9c112dbd95d43aacc1"

///|
/// Exact count of vectors in the published `ears_digest_vectors.json` corpus (`Q03-02`, `Q03-03`).
pub let published_ears_vectors_count : Int = 21

///|
/// Canonical EARS statement digest domain separator and prefix (`Q03-02`, `Q03-03`).
pub let ears_digest_domain : String = "drwatt:requirement-statement:v1"

///|
pub let ears_digest_prefix : String = "sha256-ears-utf8-v1:"

///|
/// Supported target host architectures for per-architecture binary pinning.
#derive(Debug, Eq)
pub(all) enum LockArch {
  LinuxX86_64
  LinuxAarch64
  Unsupported(String)
}

///|
/// Parse an architecture string (`x86_64`, `linux-x86_64`, `aarch64`, `linux-aarch64`).
pub fn parse_lock_arch(raw : String) -> LockArch {
  let s = raw.trim().to_owned()
  match s {
    "x86_64" | "linux-x86_64" | "amd64" => LinuxX86_64
    "aarch64" | "linux-aarch64" | "arm64" => LinuxAarch64
    _ => Unsupported(s)
  }
}

///|
/// Encode architecture to proved kernel integer code (`1 = x86_64`, `2 = aarch64`, `0 = unsupported`).
pub fn LockArch::to_code(self : LockArch) -> Int {
  match self {
    LinuxX86_64 => 1
    LinuxAarch64 => 2
    Unsupported(_) => 0
  }
}

///|
/// Canonical lockfile architecture key suffix.
pub fn LockArch::canonical_name(self : LockArch) -> String {
  match self {
    LinuxX86_64 => "linux-x86_64"
    LinuxAarch64 => "linux-aarch64"
    Unsupported(raw) => raw
  }
}

///|
/// Closed 10-word Silverfire EvidenceVerdict vocabulary.
#derive(Debug, Eq)
pub(all) enum LockVerdict {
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
/// Map a `LockVerdict` to its proved kernel integer code (`0..9`).
pub fn LockVerdict::to_code(self : LockVerdict) -> Int {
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
/// Map a proved kernel integer code (`0..9`) back to `LockVerdict` (fail-closed to `ToolError`).
pub fn lock_verdict_from_code(code : Int) -> LockVerdict {
  match code {
    0 => Proved
    1 => Passed
    2 => Failed
    3 => Disproved
    4 => Counterexample
    5 => Timeout
    6 => Unknown
    7 => Unsupported
    8 => Cancelled
    _ => ToolError
  }
}

///|
/// Exact canonical lowercase word from the 10-word EvidenceVerdict vocabulary.
pub fn LockVerdict::as_word(self : LockVerdict) -> String {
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
/// Parse an exact canonical word from the closed 10-word EvidenceVerdict vocabulary.
pub fn parse_lock_verdict(raw : String) -> LockVerdict? {
  match raw.trim().to_owned() {
    "proved" => Some(Proved)
    "passed" => Some(Passed)
    "failed" => Some(Failed)
    "disproved" => Some(Disproved)
    "counterexample" => Some(Counterexample)
    "timeout" => Some(Timeout)
    "unknown" => Some(Unknown)
    "unsupported" => Some(Unsupported)
    "cancelled" => Some(Cancelled)
    "tool-error" => Some(ToolError)
    _ => None
  }
}

///|
/// Classified state of a binary or prelude SHA-256 pin string.
#derive(Debug, Eq)
pub(all) enum PinDigestState {
  Missing
  NeedsRun
  InvalidFormat(String)
  ConcreteSha256(String)
}

///|
/// Map pin state to proved kernel integer code (`0..3`).
pub fn PinDigestState::to_code(self : PinDigestState) -> Int {
  match self {
    Missing => 0
    NeedsRun => 1
    InvalidFormat(_) => 2
    ConcreteSha256(_) => 3
  }
}

///|
/// Compute lowercase hex SHA-256 of raw bytes.
pub fn sha256_bytes_hex(data : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(data))
}

///|
/// Check whether `s` is a strict 64-character lowercase hex SHA-256 digest.
pub fn is_valid_sha256_hex(s : String) -> Bool {
  let bytes = @utf8.encode(s)
  if bytes.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let b = bytes[i].to_int()
    let is_digit = b >= 48 && b <= 57
    let is_lower_hex = b >= 97 && b <= 102
    if !is_digit && !is_lower_hex {
      return false
    }
  }
  true
}

///|
/// Check whether `s` is a canonical `ToolchainDigest` (`tc:sha256:<64-lower-hex>`).
pub fn is_valid_toolchain_digest(s : String) -> Bool {
  match s.strip_prefix("tc:sha256:") {
    Some(rest) => is_valid_sha256_hex(rest.to_owned())
    None => false
  }
}

///|
/// Check whether a raw pin string is the `NEEDS-RUN` placeholder.
pub fn is_needs_run_pin(s : String) -> Bool {
  s.trim().to_owned() == needs_run_sentinel
}

///|
/// Classify an optional pin value into `Missing`, `NeedsRun`, `InvalidFormat`, or `ConcreteSha256`.
pub fn classify_pin_digest(raw : String?) -> PinDigestState {
  match raw {
    None => Missing
    Some(v) => {
      let trimmed = v.trim().to_owned()
      if trimmed.is_empty() {
        InvalidFormat(trimmed)
      } else if trimmed == needs_run_sentinel {
        NeedsRun
      } else if is_valid_sha256_hex(trimmed) {
        ConcreteSha256(trimmed)
      } else {
        InvalidFormat(trimmed)
      }
    }
  }
}

///|
/// Canonical UTF-8 byte-lexicographic string comparison (NOT MoonBit shortlex).
pub fn compare_utf8_lex(a : String, b : String) -> Int {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let min_len = if ba.length() < bb.length() {
    ba.length()
  } else {
    bb.length()
  }
  for i = 0; i < min_len; i = i + 1 {
    let ca = ba[i].to_int()
    let cb = bb[i].to_int()
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if ba.length() < bb.length() {
    -1
  } else if ba.length() > bb.length() {
    1
  } else {
    0
  }
}

///|
/// Non-short-circuiting byte equality over UTF-8 representations of digest strings.
pub fn constant_time_hex_eq(a : String, b : String) -> Bool {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  if ba.length() != bb.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < ba.length(); i = i + 1 {
    diff = diff | (ba[i].to_int() ^ bb[i].to_int())
  }
  diff == 0
}

///|
/// Single `(path, sha256)` lockfile entry included in `ToolchainDigest` (Q05-01).
#derive(Debug, Eq)
pub(all) struct LockFileEntry {
  path : String
  sha256 : String
}

///|
/// Build a `LockFileEntry` by hashing raw lockfile bytes with SHA-256.
pub fn lock_file_entry_from_bytes(
  path : String,
  raw_bytes : Bytes,
) -> LockFileEntry {
  { path, sha256: sha256_bytes_hex(raw_bytes) }
}

///|
/// Build a `LockFileEntry` by hashing exact UTF-8 bytes of lockfile text.
pub fn lock_file_entry_from_text(path : String, text : String) -> LockFileEntry {
  { path, sha256: sha256_utf8_hex(text) }
}

///|
/// Per-architecture binary SHA-256 pins (`linux-x86_64` and `linux-aarch64`).
#derive(Debug, Eq)
pub(all) struct ArchBinaryPins {
  x86_64 : String?
  aarch64 : String?
}

///|
/// Select the pinned binary digest for a specific host architecture.
pub fn ArchBinaryPins::pin_for_arch(
  self : ArchBinaryPins,
  arch : LockArch,
) -> String? {
  match arch {
    LinuxX86_64 => self.x86_64
    LinuxAarch64 => self.aarch64
    Unsupported(_) => None
  }
}

///|
/// Canonical tool pin entry owned by the core lock registry (Q05-02).
#derive(Debug, Eq)
pub(all) struct ToolPinEntry {
  tool : String
  version : String
  pins : ArchBinaryPins
  artifact_url : String?
}

///|
/// Lane lock binding recorded inside the core lock (`path` + exact `sha256`, Q05-01).
#derive(Debug, Eq)
pub(all) struct LaneLockBinding {
  lane : String
  path : String
  sha256 : String
}

///|
/// Scoped lane override explicitly authorized and recorded by the core lock (Q05-03).
#derive(Debug, Eq)
pub(all) struct ScopedOverrideRecord {
  lane : String
  tool : String
  version : String
  pins : ArchBinaryPins
  reason : String
}

///|
/// Verified reader conformance record binding a pinned requirement-identity
/// reader tool (`drwatt`, `dw`, `mars`, `mars1`, or any declared reader) to
/// passing evidence against the published `ears_digest_vectors.json` corpus (`Q03-03`).
#derive(Debug, Eq)
pub(all) struct ReaderConformanceRecord {
  reader_name : String
  reader_binary_sha256 : String
  vectors_sha256 : String
  verdict : LockVerdict
  passed_count : Int
  total_count : Int
  failures : Array[String]
  corpus_bytes : Bytes?
}

///|
/// Core lock registry owning canonical shared tool pins, lane bindings,
/// scoped override records, declared requirement readers, verified reader
/// conformance records, and the `Q14-30` machine-integer prelude pin.
#derive(Debug, Eq)
pub(all) struct CoreLockRegistry {
  lock_path : String
  lock_sha256 : String
  supported_arches : Array[LockArch]
  tools : Array[ToolPinEntry]
  lane_bindings : Array[LaneLockBinding]
  scoped_overrides : Array[ScopedOverrideRecord]
  machine_int_prelude_sha256 : String?
  declared_readers : Array[String]
  reader_conformance : Array[ReaderConformanceRecord]
}

///|
/// Override requested inside a scoped lane lock file (Q05-03).
#derive(Debug, Eq)
pub(all) struct LaneToolOverrideRequest {
  tool : String
  version : String
  pins : ArchBinaryPins
}

///|
/// Scoped lane lock file referencing core tools and/or requesting recorded overrides.
#derive(Debug, Eq)
pub(all) struct LaneLockFile {
  lane : String
  path : String
  sha256 : String
  referenced_tools : Array[String]
  overrides : Array[LaneToolOverrideRequest]
}

///|
/// Resolved effective tool pin for a core or lane context.
#derive(Debug, Eq)
pub(all) struct ResolvedToolPin {
  tool : String
  version : String
  pins : ArchBinaryPins
  source_lane : String?
  overridden : Bool
}

///|
/// Fully validated and resolved toolchain lock bound by one `ToolchainDigest`.
#derive(Debug, Eq)
pub(all) struct ResolvedLock {
  lane : String?
  toolchain_digest : String
  lock_entries : Array[LockFileEntry]
  tools : Array[ResolvedToolPin]
  machine_int_prelude_sha256 : String?
}

///|
/// Q05-01 canonical lock-set digest result (digest + canonical lock entries only;
/// cannot be passed to tool execution or doctor gates, which require `ResolvedLock`).
#derive(Debug, Eq)
pub(all) struct LockSetDigestResult {
  toolchain_digest : String
  core_lock_path : String
  lock_entries : Array[LockFileEntry]
}

///|
/// Typed errors raised by the Q05 lock manager and Q14-30 prelude validator.
#derive(Debug, Eq)
pub(all) suberror LockModelError {
  InvalidDigestFraming(msg~ : String)
  UnregisteredTool(lane~ : String, tool~ : String)
  UnauthorizedOverride(lane~ : String, tool~ : String, detail~ : String)
  CrossLaneLeakage(
    requested_lane~ : String,
    recorded_lane~ : String,
    tool~ : String
  )
  LaneBindingMismatch(
    lane~ : String,
    path~ : String,
    expected_sha256~ : String,
    actual_sha256~ : String
  )
  UnknownLaneLock(lane~ : String, path~ : String)
  DuplicateLockPath(path~ : String)
  DuplicateToolPin(tool~ : String)
  InvalidPinFormat(tool~ : String, arch~ : String, value~ : String)
  NeedsRunRejected(tool~ : String, arch~ : String)
  BinaryHashMismatch(
    tool~ : String,
    arch~ : String,
    expected_sha256~ : String,
    actual_sha256~ : String
  )
  BinaryMissing(tool~ : String, path~ : String)
  UnpinnedInstall(context~ : String, tool~ : String, detail~ : String)
  PreludePinMismatch(expected_sha256~ : String, actual_sha256~ : String)
  PreludeMissing(path~ : String)
  ReaderConformanceRejected(tool~ : String, detail~ : String)
  IoFailure(path~ : String, detail~ : String)
}
