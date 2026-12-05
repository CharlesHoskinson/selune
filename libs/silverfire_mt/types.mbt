///|
/// Frozen public types and protocol constants for `hoskinson/silverfire_mt@0.3.0`.
/// Implements the 3-0 unanimous council specification (`SAFE-MULTICORE-SPEC.md`).

///|
pub const SFMT_MAGIC : UInt = 0x53464D54U

///|
pub const SFMT_VERSION : Int = 1

///|
/// Exact little-endian wire header size:
/// `magic(4) + version(2) + msg_type(2) + epoch(8) + op_kind(4) + start_slot(4) + item_count(4) + payload_len(4) = 32` bytes.
pub const SFMT_HEADER_BYTES : Int = 32

///|
pub const SFMT_READY_PAYLOAD_BYTES : Int = 72

///|
pub const MAX_FRAME_BYTES : Int = 4194304

///|
pub const MAX_WORKERS : Int = 32

///|
pub const DEFAULT_CHUNK_SIZE : Int = 16

///|
pub const DEFAULT_ECDSA_CHUNK_SIZE : Int = 64

///|
pub const DEFAULT_SCHNORR_CHUNK_SIZE : Int = 128

///|
pub const MAX_CHUNK_SIZE : Int = 256

///|
pub const DEFAULT_DEADLINE_MS : Int = 30000

///|
pub const MSG_READY : Int = 1

///|
pub const MSG_CHUNK_REQ : Int = 2

///|
pub const MSG_CHUNK_RESP : Int = 3

///|
pub const MSG_SHUTDOWN : Int = 4

///|
pub const MSG_ERROR : Int = 5

///|
pub const VERDICT_OK : Int = 0

///|
pub const VERDICT_INVALID_SIG : Int = 1

///|
pub const VERDICT_MALFORMED_CRYPTO : Int = 2

///|
pub const VERDICT_NOT_LINKED_YET : Int = 250

///|
pub const VERDICT_INVALID_ITEM : Int = 251

///|
/// BIP-340 chunk evaluation flag forcing 100% exact per-index verification with
/// zero probabilistic aggregate batch shortcut and zero OS CSPRNG draw.
/// Matches bit 0 (`SFJ_BATCH_FLAG_FORCE_NO_ENTROPY = 1U`) of the C ABI flags word
/// in `sfj_pub_verify_bip340_chunk`.
pub const SFJ_BATCH_FLAG_EXACT_ONLY : Int = 1

///|
#derive(Eq, Debug)
pub(all) enum MtOpKind {
  Sha256
  Ed25519Verify
  EcdsaSecp256k1Cip49
  EcdsaSecp256k1Der
  EcdsaP256Der
  ConwayUtxoPrecheck
  /// Unconditionally exact per-index BIP-340 Schnorr verification (wire tag `7U`).
  /// Always passes `SFJ_BATCH_FLAG_EXACT_ONLY`: evaluates every signature
  /// independently with zero probabilistic aggregate shortcut and zero OS CSPRNG
  /// assumption, satisfying `JASMIN-SF-032` across all `W` and chunk partitions.
  Bip340SchnorrVerify
  /// Explicitly opt-in probabilistic 128-bit OS-CSPRNG randomized GLV Pippenger
  /// XYZZ MSM batch BIP-340 Schnorr verification (wire tag `8U`).
  /// Soundness assumption: fresh 128-bit non-zero OS CSPRNG weights drawn after
  /// fixing the chunk (false-accept error bound `<= 1 / (2^128 - 1)`, strictly
  /// `< 2^-127` per chunk), with automatic exact per-index serial fallback
  /// whenever the aggregate equation fails or OS entropy is unavailable.
  Bip340SchnorrBatchProbabilistic
}

///|
pub fn MtOpKind::wire_tag(self : MtOpKind) -> UInt {
  match self {
    Sha256 => 1U
    Ed25519Verify => 2U
    EcdsaSecp256k1Cip49 => 3U
    EcdsaSecp256k1Der => 4U
    EcdsaP256Der => 5U
    ConwayUtxoPrecheck => 6U
    Bip340SchnorrVerify => 7U
    Bip340SchnorrBatchProbabilistic => 8U
  }
}

///|
pub fn MtOpKind::from_wire_tag(tag : UInt) -> MtOpKind? {
  match tag {
    1U => Some(Sha256)
    2U => Some(Ed25519Verify)
    3U => Some(EcdsaSecp256k1Cip49)
    4U => Some(EcdsaSecp256k1Der)
    5U => Some(EcdsaP256Der)
    6U => Some(ConwayUtxoPrecheck)
    7U => Some(Bip340SchnorrVerify)
    8U => Some(Bip340SchnorrBatchProbabilistic)
    _ => None
  }
}

///|
/// Recommended per-worker chunk size for each operation (`R9`).
/// Uses 64 for ECDSA (`secp256k1`, `P-256`) and 128 for BIP-340 Schnorr
/// (exact per-index and opt-in probabilistic batch MSM) to amortize IPC and
/// batch inversion across 16–24 cores.
pub fn MtOpKind::default_chunk_size(self : MtOpKind) -> Int {
  match self {
    Sha256 => DEFAULT_CHUNK_SIZE
    Ed25519Verify => 32
    EcdsaSecp256k1Cip49 => DEFAULT_ECDSA_CHUNK_SIZE
    EcdsaSecp256k1Der => DEFAULT_ECDSA_CHUNK_SIZE
    EcdsaP256Der => DEFAULT_ECDSA_CHUNK_SIZE
    ConwayUtxoPrecheck => DEFAULT_CHUNK_SIZE
    Bip340SchnorrVerify => DEFAULT_SCHNORR_CHUNK_SIZE
    Bip340SchnorrBatchProbabilistic => DEFAULT_SCHNORR_CHUNK_SIZE
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MtBatchConfig {
  workers : Int
  chunk_size : Int
  deadline_ms : Int
  worker_bin : String
}

///|
pub fn MtBatchConfig::default(
  workers? : Int = 1,
  chunk_size? : Int = 0,
  deadline_ms? : Int = DEFAULT_DEADLINE_MS,
  worker_bin? : String = "",
) -> MtBatchConfig {
  { workers, chunk_size, deadline_ms, worker_bin }
}

///|
#derive(Eq, Debug)
pub(all) struct MtSlotVerdict {
  slot : Int
  code : Int
  payload : Bytes
}

///|
/// Typed `clone3` / isolated worker route unavailability reasons (`SFC-016`).
/// Distinguishes kernel absence or seccomp `ENOSYS`, policy denial `EPERM`, and
/// unsupported arguments/ABI `EINVAL` (such as missing `CLONE_AUTOREAP`).
#derive(Eq, Debug)
pub(all) enum WorkerRouteUnavailableReason {
  SyscallUnavailable
  PolicyDenied
  UnsupportedAbi
}

///|
pub impl Show for WorkerRouteUnavailableReason with output(self, logger) {
  match self {
    SyscallUnavailable => logger.write_string("SyscallUnavailable(ENOSYS)")
    PolicyDenied => logger.write_string("PolicyDenied(EPERM)")
    UnsupportedAbi => logger.write_string("UnsupportedAbi(EINVAL)")
  }
}

///|
/// Explicit execution route recorded on every `MtBatchReceipt` (`SFC-016`).
/// Serial execution is admitted ONLY when explicitly configured by the caller
/// and emits `route=serial`.
#derive(Eq, Debug)
pub(all) enum MtExecutionRoute {
  Serial
  IsolatedClone3
}

///|
pub fn MtExecutionRoute::marker(self : MtExecutionRoute) -> String {
  match self {
    Serial => "route=serial"
    IsolatedClone3 => "route=isolated_clone3"
  }
}

///|
pub impl Show for MtExecutionRoute with output(self, logger) {
  logger.write_string(self.marker())
}

///|
pub const SFMT_SPAWN_FAIL_NONE : Int = 0

///|
pub const SFMT_SPAWN_FAIL_CLONE3_ENOSYS : Int = 1

///|
pub const SFMT_SPAWN_FAIL_CLONE3_EPERM : Int = 2

///|
pub const SFMT_SPAWN_FAIL_CLONE3_EINVAL : Int = 3

///|
pub const SFMT_SPAWN_FAIL_CLONE3_OTHER : Int = 4

///|
pub const SFMT_SPAWN_FAIL_EXEC : Int = 5

///|
pub const SFMT_SPAWN_FAIL_ARG : Int = 6

///|
#derive(Eq, Debug)
pub(all) enum MtBatchError {
  InvalidConfig(String)
  SpawnFailed(String)
  WorkerRouteUnavailable(WorkerRouteUnavailableReason, Int, String)
  HandshakeMismatch(String)
  WorkerLost(Int, Int, Int)
  DeadlineExceeded(Int)
  ProtocolError(String)
  Cancelled
}

///|
pub impl Show for MtBatchError with output(self, logger) {
  match self {
    InvalidConfig(msg) => logger.write_string("InvalidConfig(\{msg})")
    SpawnFailed(msg) => logger.write_string("SpawnFailed(\{msg})")
    WorkerRouteUnavailable(reason, rc, msg) =>
      logger.write_string("WorkerRouteUnavailable(\{reason}, rc=\{rc}, \{msg})")
    HandshakeMismatch(msg) => logger.write_string("HandshakeMismatch(\{msg})")
    WorkerLost(w, s, c) => logger.write_string("WorkerLost(\{w}, \{s}, \{c})")
    DeadlineExceeded(ms) => logger.write_string("DeadlineExceeded(\{ms})")
    ProtocolError(msg) => logger.write_string("ProtocolError(\{msg})")
    Cancelled => logger.write_string("Cancelled")
  }
}

///|
/// Classify a failed worker launch into a distinct typed `WorkerRouteUnavailable`
/// error for `ENOSYS`/`EPERM`/`EINVAL` from `clone3`, or `SpawnFailed` otherwise (`SFC-016`).
pub fn classify_clone3_spawn_error(
  rc : Int,
  fail_class : Int,
  detail : String,
) -> MtBatchError {
  if fail_class == SFMT_SPAWN_FAIL_CLONE3_ENOSYS {
    WorkerRouteUnavailable(SyscallUnavailable, rc, detail)
  } else if fail_class == SFMT_SPAWN_FAIL_CLONE3_EPERM {
    WorkerRouteUnavailable(PolicyDenied, rc, detail)
  } else if fail_class == SFMT_SPAWN_FAIL_CLONE3_EINVAL {
    WorkerRouteUnavailable(UnsupportedAbi, rc, detail)
  } else {
    SpawnFailed(detail)
  }
}

///|
#derive(Eq, Debug)
pub(all) struct MtBatchReceipt {
  workers_used : Int
  chunk_size : Int
  epoch : UInt64
  item_count : Int
  first_error_slot : Int
  canonical_digest : Bytes
  verdicts : Array[MtSlotVerdict]
  route : MtExecutionRoute
}

///|
/// Return the explicit route marker string (`"route=serial"` or `"route=isolated_clone3"`).
pub fn MtBatchReceipt::route_marker(self : MtBatchReceipt) -> String {
  self.route.marker()
}

///|
/// Direction-indexed wire opcode tag for Host -> Worker messages (`E2`).
/// Adding a variant without handling it in `HostToWorkerTag::wire_code` or
/// `decode_host_to_worker_parts` is a compile error (exhaustive match).
#derive(Eq, Debug)
pub(all) enum HostToWorkerTag {
  ChunkReq
  Shutdown
}

///|
pub fn HostToWorkerTag::wire_code(self : HostToWorkerTag) -> Int {
  match self {
    ChunkReq => MSG_CHUNK_REQ
    Shutdown => MSG_SHUTDOWN
  }
}

///|
pub fn HostToWorkerTag::from_wire_code(code : Int) -> HostToWorkerTag? {
  match code {
    2 => Some(ChunkReq)
    4 => Some(Shutdown)
    _ => None
  }
}

///|
/// Direction-indexed wire opcode tag for Worker -> Host messages (`E2`).
/// Adding a variant without handling it in `WorkerToHostTag::wire_code` or
/// `decode_worker_to_host_parts` is a compile error (exhaustive match).
#derive(Eq, Debug)
pub(all) enum WorkerToHostTag {
  Ready
  ChunkResp
  Error
}

///|
pub fn WorkerToHostTag::wire_code(self : WorkerToHostTag) -> Int {
  match self {
    Ready => MSG_READY
    ChunkResp => MSG_CHUNK_RESP
    Error => MSG_ERROR
  }
}

///|
pub fn WorkerToHostTag::from_wire_code(code : Int) -> WorkerToHostTag? {
  match code {
    1 => Some(Ready)
    3 => Some(ChunkResp)
    5 => Some(Error)
    _ => None
  }
}

///|
/// Parent-side verification policy for worker `VERDICT_OK` replies (`A8` / Quint `C8`).
/// - `TrustWorker`: accept worker `OK` verdicts without parent re-verification (fast path).
/// - `SpotCheckEvery(stride)`: parent deterministically re-verifies every `OK` verdict where
///   `(slot + epoch) % stride == 0` (`stride >= 1`; `stride == 1` verifies every `OK` verdict).
/// - `FullReverify`: parent deterministically re-verifies EVERY worker `VERDICT_OK` verdict
///   against `eval_op_item`, defeating forged/lying worker `OK` replies (`lyingReply`) fail-closed.
#derive(Eq, Debug)
pub(all) enum WorkerOkVerifyPolicy {
  TrustWorker
  SpotCheckEvery(Int)
  FullReverify
}

///|
/// Validate `MtBatchConfig` strictly before opening a pool.
pub fn validate_batch_config(
  cfg : MtBatchConfig,
  require_worker_bin : Bool,
) -> Result[(Int, Int, Int), MtBatchError] {
  if cfg.workers < 1 || cfg.workers > MAX_WORKERS {
    return Err(InvalidConfig("workers must be in 1..=32"))
  }
  let eff_chunk = if cfg.chunk_size == 0 {
    DEFAULT_CHUNK_SIZE
  } else {
    cfg.chunk_size
  }
  if eff_chunk < 1 || eff_chunk > MAX_CHUNK_SIZE {
    return Err(InvalidConfig("chunk_size must be in 1..=256"))
  }
  let eff_deadline = if cfg.deadline_ms == 0 {
    DEFAULT_DEADLINE_MS
  } else {
    cfg.deadline_ms
  }
  if eff_deadline < 0 {
    return Err(InvalidConfig("deadline_ms must be >= 0"))
  }
  if require_worker_bin && cfg.workers > 1 {
    if cfg.worker_bin.length() == 0 {
      return Err(InvalidConfig("worker_bin must be a pinned absolute path"))
    }
    if !cfg.worker_bin.has_prefix("/") {
      return Err(
        InvalidConfig("worker_bin must be an absolute path starting with '/'"),
      )
    }
  }
  Ok((cfg.workers, eff_chunk, eff_deadline))
}
