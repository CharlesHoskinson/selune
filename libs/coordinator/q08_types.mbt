///|
/// Silverfire Q08 core types: unified `Cell` record (`Q08-01`), total typed
/// plan<->runtime state map (`Q08-02`), cell closure gates (`Q08-03`, `Q08-04`),
/// unified MARS/Warden check registry with single severity and scope classes
/// (`Q08-05`, `Q08-06`, `Q08-07`), and `WardenFinding` run-scope metadata
/// (`Q08-20`, `Q08-21`).

///|
let q08_sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
fn q08_rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn q08_hex_nibble(v : UInt) -> Char {
  let n = (v & 0xFU).reinterpret_as_int()
  if n < 10 {
    (48 + n).unsafe_to_char()
  } else {
    (87 + n).unsafe_to_char()
  }
}

///|
/// Pure-MoonBit FIPS 180-4 SHA-256 returning 64-char lowercase hex.
pub fn q08_sha256_hex(data : Bytes) -> String {
  let len = data.length()
  let bit_len : UInt64 = len.to_uint64() * 8UL
  let rem = (len + 9) % 64
  let pad_zero = if rem == 0 { 0 } else { 64 - rem }
  let total = len + 1 + pad_zero + 8
  let buf = FixedArray::make(total, b'\x00')
  for i = 0; i < len; i = i + 1 {
    buf[i] = data[i]
  }
  buf[len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    let shift = (7 - i) * 8
    buf[total - 8 + i] = ((bit_len >> shift) & 0xFFUL).to_byte()
  }
  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U
  let w = FixedArray::make(64, 0U)
  for off = 0; off < total; off = off + 64 {
    for i = 0; i < 16; i = i + 1 {
      let p = off + i * 4
      w[i] = (buf[p].to_uint() << 24) |
        (buf[p + 1].to_uint() << 16) |
        (buf[p + 2].to_uint() << 8) |
        buf[p + 3].to_uint()
    }
    for i = 16; i < 64; i = i + 1 {
      let s0 = q08_rotr32(w[i - 15], 7) ^
        q08_rotr32(w[i - 15], 18) ^
        (w[i - 15] >> 3)
      let s1 = q08_rotr32(w[i - 2], 17) ^
        q08_rotr32(w[i - 2], 19) ^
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
      let s1 = q08_rotr32(e, 6) ^ q08_rotr32(e, 11) ^ q08_rotr32(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + s1 + ch + q08_sha256_k[i] + w[i]
      let s0 = q08_rotr32(a, 2) ^ q08_rotr32(a, 13) ^ q08_rotr32(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
  }
  let words : FixedArray[UInt] = [h0, h1, h2, h3, h4, h5, h6, h7]
  let sb = StringBuilder()
  for i = 0; i < 8; i = i + 1 {
    let v = words[i]
    for s = 7; s >= 0; s = s - 1 {
      sb.write_char(q08_hex_nibble(v >> (s * 4)))
    }
  }
  sb.to_string()
}

///|
/// SHA-256 of UTF-8 encoded string bytes.
pub fn q08_sha256_utf8_hex(s : String) -> String {
  q08_sha256_hex(@utf8.encode(s))
}

///|
/// Six-state runtime cell lifecycle matching `hoskinson/agentic_cells::CellState` (`Q08-01`).
#derive(Eq, Debug)
pub(all) enum RuntimeCellState {
  Created
  Running
  Submitted
  Abandoned
  Sealed
  Reclaimed
}

///|
pub fn RuntimeCellState::to_tag(self : RuntimeCellState) -> String {
  match self {
    Created => "created"
    Running => "running"
    Submitted => "submitted"
    Abandoned => "abandoned"
    Sealed => "sealed"
    Reclaimed => "reclaimed"
  }
}

///|
pub fn RuntimeCellState::from_tag(s : String) -> RuntimeCellState? {
  match s {
    "created" => Some(Created)
    "running" => Some(Running)
    "submitted" => Some(Submitted)
    "abandoned" => Some(Abandoned)
    "sealed" => Some(Sealed)
    "reclaimed" => Some(Reclaimed)
    _ => None
  }
}

///|
pub fn RuntimeCellState::to_code(self : RuntimeCellState) -> Int32 {
  match self {
    Created => 0
    Running => 1
    Submitted => 2
    Abandoned => 3
    Sealed => 4
    Reclaimed => 5
  }
}

///|
pub fn RuntimeCellState::is_terminal(self : RuntimeCellState) -> Bool {
  match self {
    Reclaimed => true
    _ => false
  }
}

///|
/// Encodes plan state (`CellState`) into the integer code used by proved Q08 kernels.
pub fn plan_state_code(state : CellState) -> Int32 {
  match state {
    Idle => 0
    Active => 1
    Done => 2
    Hung => 3
    Killed => 4
  }
}

///|
/// Total typed map relating every plan state to its allowed runtime states (`Q08-02`).
pub fn allowed_runtime_states(
  plan_state : CellState,
) -> Array[RuntimeCellState] {
  match plan_state {
    Idle => [Created]
    Active => [Created, Running, Submitted, Sealed, Reclaimed]
    Done => [Submitted, Sealed, Reclaimed]
    Hung => [Created, Running, Abandoned, Sealed, Reclaimed]
    Killed => [Abandoned, Sealed, Reclaimed]
  }
}

///|
/// Canonical default runtime state for each plan state, backed by proved kernel
/// `@proofs.q08_canonical_runtime_for_plan` (`Q08-02`, `Q08-29`).
pub fn canonical_runtime_for_plan(plan_state : CellState) -> RuntimeCellState {
  let code = @proofs.q08_canonical_runtime_for_plan(plan_state_code(plan_state))
  match code {
    0 => Created
    1 => Running
    2 => Submitted
    3 => Abandoned
    4 => Sealed
    _ => Reclaimed
  }
}

///|
/// Returns `true` iff `(plan_state, runtime_state)` is permitted by the total
/// typed cell state map. Directly invokes proved kernel `@proofs.q08_cell_state_pair_allowed`
/// (`Q08-02`, `Q08-29`).
pub fn cell_state_pair_allowed(
  plan_state : CellState,
  runtime_state : RuntimeCellState,
) -> Bool {
  @proofs.q08_cell_state_pair_allowed(
    plan_state_code(plan_state),
    runtime_state.to_code(),
  )
}

///|
/// Unified `Cell` record holding one `cell_id`, one plan state, and one runtime
/// state as separate typed fields (`Q08-01`).
#derive(Eq, Debug)
pub(all) struct UnifiedCell {
  cell_id : String
  role : CellRole
  plan_state : CellState
  runtime_state : RuntimeCellState
  owned_paths : Array[String]
  assigned_task : String
  repair_for : String?
  blocked_by : Array[String]
  last_progress_s : Int64
  memory_cap_mb : Int32
  write_lease_fence : Int64
}

///|
/// Validates a `UnifiedCell` record for `Q08-01` and `Q08-02`:
/// non-empty identity, valid `(plan_state, runtime_state)` pairing via
/// `@proofs.q08_cell_state_pair_allowed`, valid Int64 timestamp, valid normalized
/// relative owned paths, and Warden zero-write-path rule.
pub fn validate_unified_cell(cell : UnifiedCell) -> Result[Unit, String] {
  if !valid_identity(cell.cell_id) {
    return Err("invalid or empty cell_id: " + cell.cell_id)
  }
  if !cell_state_pair_allowed(cell.plan_state, cell.runtime_state) {
    return Err(
      "disallowed (plan_state, runtime_state) pair for cell " +
      cell.cell_id +
      ": (" +
      cell.plan_state.to_tag() +
      ", " +
      cell.runtime_state.to_tag() +
      ")",
    )
  }
  if cell.last_progress_s < 0L {
    return Err("negative Int64 epoch timestamp last_progress_s for " + cell.cell_id)
  }
  if cell.write_lease_fence < 0L {
    return Err("negative write_lease_fence for " + cell.cell_id)
  }
  if cell.memory_cap_mb < 0 {
    return Err("negative memory_cap_mb for " + cell.cell_id)
  }
  if cell.role == Warden && !cell.owned_paths.is_empty() {
    return Err("Warden cell must have empty owned_paths: " + cell.cell_id)
  }
  for raw in cell.owned_paths {
    match normalize_write_claim(raw) {
      Ok(_) => ()
      Err(e) => return Err("cell " + cell.cell_id + " invalid owned_path: " + e)
    }
  }
  match cell.repair_for {
    Some(fid) if !valid_identity(fid) =>
      return Err("cell " + cell.cell_id + " has invalid repair_for id: " + fid)
    _ => ()
  }
  Ok(())
}

///|
/// Strict JSON schema validator/parser for a `UnifiedCell` record (`Q08-01`, `Q08-02`, `Q08-25`).
/// Rejects split or incomplete records missing `cell_id`, `plan_state`, or `runtime_state`,
/// rejects disallowed `(plan_state, runtime_state)` pairs, and enforces Int64 epoch seconds.
pub fn parse_unified_cell_json(raw : String) -> Result[UnifiedCell, String] {
  let parsed = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err("invalid JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("UnifiedCell must be a JSON object")
  }
  let cell_id = match j_req_str(obj, "cell_id") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let role_s = match j_req_str(obj, "role") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let role = match CellRole::from_tag(role_s) {
    Some(r) => r
    None => return Err("invalid role: " + role_s)
  }
  let plan_s = match j_req_str(obj, "plan_state") {
    Ok(s) => s
    Err(e) => return Err("missing or invalid plan_state: " + e)
  }
  let plan_state = match CellState::from_tag(plan_s) {
    Some(p) => p
    None => return Err("invalid plan_state: " + plan_s)
  }
  let rt_s = match j_req_str(obj, "runtime_state") {
    Ok(s) => s
    Err(e) => return Err("missing or invalid runtime_state: " + e)
  }
  let runtime_state = match RuntimeCellState::from_tag(rt_s) {
    Some(r) => r
    None => return Err("invalid runtime_state: " + rt_s)
  }
  let owned_paths = match j_req_str_arr(obj, "owned_paths") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let assigned_task = match j_req_str(obj, "assigned_task") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let repair_for = match obj.get("repair_for") {
    None | Some(Null) => None
    Some(String(s)) => if s.is_empty() { None } else { Some(s) }
    _ => return Err("invalid repair_for field")
  }
  let blocked_by = match obj.get("blocked_by") {
    None => []
    Some(_) =>
      match j_req_str_arr(obj, "blocked_by") {
        Ok(a) => a
        Err(e) => return Err(e)
      }
  }
  let last_progress_s = match j_req_i64_epoch(obj, "last_progress_s") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let memory_cap_mb = match j_req_int(obj, "memory_cap_mb") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let write_lease_fence = match obj.get("write_lease_fence") {
    None => 0L
    Some(_) =>
      match j_req_i64_epoch(obj, "write_lease_fence") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
  }
  let cell : UnifiedCell = {
    cell_id,
    role,
    plan_state,
    runtime_state,
    owned_paths,
    assigned_task,
    repair_for,
    blocked_by,
    last_progress_s,
    memory_cap_mb,
    write_lease_fence,
  }
  match validate_unified_cell(cell) {
    Ok(_) => Ok(cell)
    Err(e) => Err(e)
  }
}

///|
/// Parses a strict non-negative base-10 Int64 integer from a preserved JSON number repr (`Q08-25`).
pub fn parse_i64_epoch_str(raw : String) -> Result[Int64, String] {
  if raw.length() == 0 {
    return Err("empty epoch integer")
  }
  let max_div10 : Int64 = 922337203685477580L
  let mut value : Int64 = 0L
  for i in 0..<raw.length() {
    let ch = raw[i].to_int()
    if ch < 48 || ch > 57 {
      return Err("expected base-10 Int64 epoch seconds, got: " + raw)
    }
    let digit : Int64 = (ch - 48).to_int64()
    if value > max_div10 || (value == max_div10 && digit > 7L) {
      return Err("Int64 overflow in epoch seconds: " + raw)
    }
    value = value * 10L + digit
  }
  Ok(value)
}

///|
fn j_req_i64_epoch(
  obj : Map[String, Json],
  key : String,
) -> Result[Int64, String] {
  match obj.get(key) {
    Some(Number(_, repr=Some(raw))) => parse_i64_epoch_str(raw)
    Some(String(s)) =>
      Err("time field '" + key + "' must be Int64 epoch seconds, not string: " + s)
    Some(_) => Err("time field '" + key + "' must be Int64 epoch seconds integer")
    None => Err("missing required Int64 epoch time field: " + key)
  }
}

///|
/// Audit approval evidence required to close a cell (`Q08-03`).
#derive(Eq, Debug)
pub(all) enum AuditApproval {
  Pending
  Approved(audit_receipt_sha256~ : String)
  ChangesRequested(reason~ : String)
}

///|
/// ReplayVerifier verification outcome required to close a cell (`Q08-04`).
#derive(Eq, Debug)
pub(all) enum ReplayOutcome {
  NotReplayed
  Matched(replay_log_sha256~ : String)
  Diverged(reason~ : String)
}

///|
/// Core ReplayVerifier interface decoupling coordinator closure from DBOS (`Q08-04`, `Q06-09`).
pub(open) trait ReplayVerifier {
  verify_replay(
    Self,
    cell_id : String,
    tree_oid : String,
    toolchain_digest : String,
  ) -> ReplayOutcome
}

///|
/// Evaluates cell closure (`Active -> Done`) enforcing BOTH `Q08-03` (APPROVED audit)
/// and `Q08-04` (matching ReplayVerifier replay), regardless of runtime cleanup state.
/// Directly invokes proved kernel `@proofs.q08_can_close_cell` (`Q08-29`).
pub fn close_unified_cell(
  cell : UnifiedCell,
  audit : AuditApproval,
  replay : ReplayOutcome,
) -> Result[UnifiedCell, String] {
  let audit_ok = match audit {
    Approved(audit_receipt_sha256~) => is_sha256(audit_receipt_sha256)
    Pending | ChangesRequested(_) => false
  }
  let replay_ok = match replay {
    Matched(replay_log_sha256~) => is_sha256(replay_log_sha256)
    NotReplayed | Diverged(_) => false
  }
  let allowed = @proofs.q08_can_close_cell(
    plan_state_code(cell.plan_state),
    cell.runtime_state.to_code(),
    audit_ok,
    replay_ok,
  )
  if !allowed {
    if !audit_ok {
      return Err("cell closure refused (Q08-03): missing valid APPROVED audit for " + cell.cell_id)
    }
    if !replay_ok {
      return Err("cell closure refused (Q08-04): missing matching ReplayVerifier replay for " + cell.cell_id)
    }
    return Err(
      "cell closure refused: incompatible state (" +
      cell.plan_state.to_tag() +
      ", " +
      cell.runtime_state.to_tag() +
      ") for " +
      cell.cell_id,
    )
  }
  Ok({ ..cell, plan_state: Done })
}

///|
/// Closes a cell by running `verifier.verify_replay` and checking `close_unified_cell` (`Q08-03`, `Q08-04`).
pub fn close_unified_cell_with_verifier(
  cell : UnifiedCell,
  audit : AuditApproval,
  verifier : &ReplayVerifier,
  tree_oid : String,
  toolchain_digest : String,
) -> Result[UnifiedCell, String] {
  let replay = verifier.verify_replay(cell.cell_id, tree_oid, toolchain_digest)
  close_unified_cell(cell, audit, replay)
}

///|
/// Warden check scope classes (`Q08-07`).
/// `Host` and `Run` are global checks; `Cell` and `Path` are scoped (non-global) checks.
#derive(Eq, Debug)
pub(all) enum CheckScopeClass {
  Host
  Run
  Cell
  Path
}

///|
pub fn CheckScopeClass::to_tag(self : CheckScopeClass) -> String {
  match self {
    Host => "host"
    Run => "run"
    Cell => "cell"
    Path => "path"
  }
}

///|
pub fn CheckScopeClass::from_tag(s : String) -> CheckScopeClass? {
  match s {
    "host" => Some(Host)
    "run" => Some(Run)
    "cell" => Some(Cell)
    "path" => Some(Path)
    _ => None
  }
}

///|
/// True iff this check has global scope (`Host` or `Run`), decided at dispatch Test 3.
pub fn CheckScopeClass::is_global(self : CheckScopeClass) -> Bool {
  match self {
    Host | Run => true
    Cell | Path => false
  }
}

///|
/// Family that minted a check or obligation id in the unified namespace (`Q08-05`).
#derive(Eq, Debug)
pub(all) enum CheckOrigin {
  MarsObligation
  WardenCheck
}

///|
pub fn CheckOrigin::to_tag(self : CheckOrigin) -> String {
  match self {
    MarsObligation => "mars"
    WardenCheck => "warden"
  }
}

///|
pub fn CheckOrigin::from_tag(s : String) -> CheckOrigin? {
  match s {
    "mars" => Some(MarsObligation)
    "warden" => Some(WardenCheck)
    _ => None
  }
}

///|
/// Canonical registered check/obligation definition (`Q08-05`, `Q08-06`, `Q08-07`).
#derive(Eq, Debug)
pub(all) struct CheckDefinition {
  id : String
  origin : CheckOrigin
  severity : FindingSeverity
  scope_class : CheckScopeClass
  aliases : Array[String]
  description : String
}

///|
/// Parses and validates a `CheckDefinition` JSON object (`Q08-07`).
/// Rejects omitted or unrecognized `scope_class`, invalid `severity`, or invalid `origin`.
pub fn parse_check_definition_json(
  raw : String,
) -> Result[CheckDefinition, String] {
  let parsed = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err("invalid JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("CheckDefinition must be JSON object")
  }
  let id = match j_req_str(obj, "id") {
    Ok(s) if valid_identity(s) => s
    Ok(s) => return Err("invalid check id: " + s)
    Err(e) => return Err(e)
  }
  let origin_s = match j_req_str(obj, "origin") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let origin = match CheckOrigin::from_tag(origin_s) {
    Some(o) => o
    None => return Err("invalid check origin: " + origin_s)
  }
  let sev_s = match j_req_str(obj, "severity") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let severity = match severity_from_tag(sev_s) {
    Some(sv) => sv
    None => return Err("invalid check severity: " + sev_s)
  }
  let scope_s = match j_req_str(obj, "scope_class") {
    Ok(s) => s
    Err(_) => return Err("missing required scope_class on check " + id)
  }
  let scope_class = match CheckScopeClass::from_tag(scope_s) {
    Some(sc) => sc
    None =>
      return Err("unrecognized scope_class '" + scope_s + "' on check " + id)
  }
  let aliases = match obj.get("aliases") {
    None => []
    Some(_) =>
      match j_req_str_arr(obj, "aliases") {
        Ok(a) => a
        Err(e) => return Err(e)
      }
  }
  let description = match obj.get("description") {
    None => ""
    Some(_) =>
      match j_req_str(obj, "description") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
  }
  Ok({ id, origin, severity, scope_class, aliases, description })
}

///|
pub fn severity_from_tag(s : String) -> FindingSeverity? {
  match s {
    "CRITICAL" | "critical" => Some(Critical)
    "HIGH" | "high" => Some(High)
    "MEDIUM" | "medium" => Some(Medium)
    "INFO" | "info" => Some(Info)
    _ => None
  }
}

///|
/// Unified collision-free check and obligation registry (`Q08-05`, `Q08-06`, `Q08-07`).
/// Mints MARS obligation ids and Warden check ids in one namespace, maps legacy
/// aliases to their canonical id, enforces one severity per id, and records a
/// scope class (`host`, `run`, `cell`, or `path`) for every check.
pub struct CheckRegistry {
  definitions : Map[String, CheckDefinition]
  alias_to_canonical : Map[String, String]
}

///|
pub fn CheckRegistry::new() -> CheckRegistry {
  { definitions: Map([]), alias_to_canonical: Map([]) }
}

///|
/// Registers a check or obligation definition in the single namespace (`Q08-05`, `Q08-06`, `Q08-07`).
/// Fails if `def.id` or any alias collides with an existing canonical id or alias.
pub fn CheckRegistry::register(
  self : CheckRegistry,
  def : CheckDefinition,
) -> Result[Unit, String] {
  if !valid_identity(def.id) {
    return Err("invalid check/obligation id: " + def.id)
  }
  if self.definitions.contains(def.id) || self.alias_to_canonical.contains(def.id) {
    return Err("namespace collision: id already registered: " + def.id)
  }
  let seen_aliases : Map[String, Bool] = Map([])
  for alias_id in def.aliases {
    if !valid_identity(alias_id) || alias_id == def.id {
      return Err("invalid alias '" + alias_id + "' for " + def.id)
    }
    if seen_aliases.contains(alias_id) ||
      self.definitions.contains(alias_id) ||
      self.alias_to_canonical.contains(alias_id) {
      return Err("namespace collision on alias: " + alias_id)
    }
    seen_aliases[alias_id] = true
  }
  self.definitions[def.id] = def
  for alias_id in def.aliases {
    self.alias_to_canonical[alias_id] = def.id
  }
  Ok(())
}

///|
/// Registers an alias row referencing `canonical_id` and checks single-severity
/// consistency (`Q08-05`, `Q08-06`). Rejects colliding ids and conflicting severities.
pub fn CheckRegistry::register_alias(
  self : CheckRegistry,
  alias_id : String,
  canonical_id : String,
  declared_severity : FindingSeverity,
) -> Result[Unit, String] {
  if !valid_identity(alias_id) {
    return Err("invalid alias id: " + alias_id)
  }
  let canonical = match self.definitions.get(canonical_id) {
    Some(d) => d
    None => return Err("unknown canonical check id for alias: " + canonical_id)
  }
  if declared_severity != canonical.severity {
    return Err(
      "conflicting severity for alias " +
      alias_id +
      ": declared " +
      declared_severity.to_tag() +
      " != canonical " +
      canonical.severity.to_tag(),
    )
  }
  if self.definitions.contains(alias_id) ||
    self.alias_to_canonical.contains(alias_id) {
    return Err("namespace collision on alias id: " + alias_id)
  }
  self.alias_to_canonical[alias_id] = canonical.id
  canonical.aliases.push(alias_id)
  Ok(())
}

///|
/// Validates that a proposed severity assignment for an existing id or alias
/// does not conflict with the single severity recorded in the registry (`Q08-06`).
pub fn CheckRegistry::verify_single_severity(
  self : CheckRegistry,
  id_or_alias : String,
  severity : FindingSeverity,
) -> Result[Unit, String] {
  match self.resolve(id_or_alias) {
    None => Err("unregistered check id: " + id_or_alias)
    Some(def) =>
      if def.severity == severity {
        Ok(())
      } else {
        Err(
          "severity conflict for " +
          id_or_alias +
          ": expected " +
          def.severity.to_tag() +
          ", got " +
          severity.to_tag(),
        )
      }
  }
}

///|
/// Resolves any canonical MARS/Warden id or legacy alias in the unified namespace.
pub fn CheckRegistry::resolve(
  self : CheckRegistry,
  id_or_alias : String,
) -> CheckDefinition? {
  match self.definitions.get(id_or_alias) {
    Some(def) => Some(def)
    None =>
      match self.alias_to_canonical.get(id_or_alias) {
        Some(canon) => self.definitions.get(canon)
        None => None
      }
  }
}

///|
pub fn CheckRegistry::severity_of(
  self : CheckRegistry,
  id_or_alias : String,
) -> FindingSeverity? {
  match self.resolve(id_or_alias) {
    Some(def) => Some(def.severity)
    None => None
  }
}

///|
pub fn CheckRegistry::scope_of(
  self : CheckRegistry,
  id_or_alias : String,
) -> CheckScopeClass? {
  match self.resolve(id_or_alias) {
    Some(def) => Some(def.scope_class)
    None => None
  }
}

///|
/// Builds the canonical Silverfire coordinator check registry with single-severity
/// `WD-COORD-001..008` checks and their legacy `COORD_001..008` aliases plus
/// host/run checks (`Q08-05`, `Q08-06`, `Q08-07`).
pub fn CheckRegistry::with_default_coordinator_checks() -> CheckRegistry {
  let reg = CheckRegistry::new()
  let defaults : Array[CheckDefinition] = [
    {
      id: "WD-HOST-STOP",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Host,
      aliases: [],
      description: "Host disk-governor STOP flag active",
    },
    {
      id: "WD-TICK0-ARMING",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Run,
      aliases: [],
      description: "Invalid or missing Tick-0 Warden arming receipt",
    },
    {
      id: "WD-COORD-001",
      origin: WardenCheck,
      severity: High,
      scope_class: Run,
      aliases: ["COORD_001"],
      description: "Backfill saturation invariant (idle workers <= 2 with backlog)",
    },
    {
      id: "WD-COORD-002",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Run,
      aliases: ["COORD_002"],
      description: "Unauthorized coordinator edits or lost worker capacity",
    },
    {
      id: "WD-COORD-003",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Run,
      aliases: ["COORD_003"],
      description: "Active Warden and Tick-0 arming required before Wave 1",
    },
    {
      id: "WD-COORD-004",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Path,
      aliases: ["COORD_004"],
      description: "Disjoint write-path ownership and frozen tree protection",
    },
    {
      id: "WD-COORD-005",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Run,
      aliases: ["COORD_005"],
      description: "Task and blocker DAG acyclicity and schema validity",
    },
    {
      id: "WD-COORD-006",
      origin: WardenCheck,
      severity: High,
      scope_class: Cell,
      aliases: ["COORD_006"],
      description: "Formal tool inventory scheduling coverage",
    },
    {
      id: "WD-COORD-007",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Cell,
      aliases: ["COORD_007"],
      description: "Non-upgradable L0-L3 evidence lattice and positive control",
    },
    {
      id: "WD-COORD-008",
      origin: WardenCheck,
      severity: High,
      scope_class: Cell,
      aliases: ["COORD_008"],
      description: "Worker hang cutoff (1800s) and heartbeat freshness (300s)",
    },
    {
      id: "WD-COORD-RAM",
      origin: WardenCheck,
      severity: High,
      scope_class: Host,
      aliases: [],
      description: "Host 75% RAM budget admission check",
    },
    {
      id: "WD-COORD-DISK",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Host,
      aliases: [],
      description: "Host disk STOP or below 50 GiB floor",
    },
  ]
  for def in defaults {
    let _ = reg.register(def)
  }
  reg
}

///|
/// Run-scope classification attached to a `UnifiedWardenFinding` (`Q08-20`, `Q08-21`).
#derive(Eq, Debug)
pub(all) enum RunScopeFlag {
  OutOfScope
  InScope
  UnknownScope
}

///|
pub fn RunScopeFlag::to_code(self : RunScopeFlag) -> Int32 {
  match self {
    OutOfScope => 0
    InScope => 1
    UnknownScope => 2
  }
}

///|
pub fn RunScopeFlag::to_tag(self : RunScopeFlag) -> String {
  match self {
    OutOfScope => "out_of_scope"
    InScope => "in_scope"
    UnknownScope => "unknown"
  }
}

///|
/// Fail-closed effective run scope classification (`Q08-21`).
/// Unknown scope ALWAYS evaluates as in-scope via proved kernel
/// `@proofs.q08_effective_in_scope` (`Q08-29`).
pub fn RunScopeFlag::effective_in_scope(self : RunScopeFlag) -> Bool {
  @proofs.q08_effective_in_scope(self.to_code())
}

///|
/// Typed Warden finding carrying explicit `scope_class`, `in_run_scope`, and
/// affected repository `paths` (`Q08-07`, `Q08-20`, `Q08-21`, `Q08-22`).
#derive(Eq, Debug)
pub(all) struct UnifiedWardenFinding {
  finding_id : String
  check_id : String
  severity : FindingSeverity
  scope_class : CheckScopeClass
  in_run_scope : RunScopeFlag
  paths : Array[String]
  message : String
}

///|
/// Emits a `UnifiedWardenFinding` populated with an explicit `in_run_scope`
/// (`InScope` or `OutOfScope`, never omitted) derived from the registered check
/// and the run's owned paths (`Q08-05`, `Q08-06`, `Q08-07`, `Q08-20`).
pub fn emit_warden_finding(
  registry : CheckRegistry,
  finding_id : String,
  check_id_or_alias : String,
  run_owned_paths : Array[String],
  finding_paths : Array[String],
  message : String,
) -> Result[UnifiedWardenFinding, String] {
  if !valid_identity(finding_id) {
    return Err("invalid finding_id: " + finding_id)
  }
  let def = match registry.resolve(check_id_or_alias) {
    Some(d) => d
    None => return Err("unregistered check id: " + check_id_or_alias)
  }
  let norm_finding_paths : Array[String] = []
  for p in finding_paths {
    match normalize_write_claim(p) {
      Ok(np) => norm_finding_paths.push(np)
      Err(e) => return Err("invalid finding path: " + e)
    }
  }
  let norm_run_paths : Array[String] = []
  for p in run_owned_paths {
    match normalize_write_claim(p) {
      Ok(np) => norm_run_paths.push(np)
      Err(e) => return Err("invalid run_owned_path: " + e)
    }
  }
  let in_scope = if def.scope_class.is_global() || norm_finding_paths.is_empty() {
    InScope
  } else {
    let mut intersects = false
    for fp in norm_finding_paths {
      for rp in norm_run_paths {
        if normalized_paths_overlap(fp, rp) {
          intersects = true
          break
        }
      }
      if intersects {
        break
      }
    }
    if intersects {
      InScope
    } else {
      OutOfScope
    }
  }
  Ok({
    finding_id,
    check_id: def.id,
    severity: def.severity,
    scope_class: def.scope_class,
    in_run_scope: in_scope,
    paths: norm_finding_paths,
    message,
  })
}

///|
/// Serializes a `UnifiedWardenFinding` including explicit `in_run_scope` (`Q08-20`).
pub fn UnifiedWardenFinding::to_json(self : UnifiedWardenFinding) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"finding_id\":")
  write_json_escaped(buf, self.finding_id)
  buf.write_string(",\"check_id\":")
  write_json_escaped(buf, self.check_id)
  buf.write_string(",\"severity\":")
  write_json_escaped(buf, self.severity.to_tag())
  buf.write_string(",\"scope_class\":")
  write_json_escaped(buf, self.scope_class.to_tag())
  buf.write_string(",\"in_run_scope\":")
  match self.in_run_scope {
    InScope => buf.write_string("true")
    OutOfScope => buf.write_string("false")
    UnknownScope => write_json_escaped(buf, "unknown")
  }
  buf.write_string(",\"paths\":")
  write_str_array_json(buf, self.paths)
  buf.write_string(",\"message\":")
  write_json_escaped(buf, self.message)
  buf.write_char('}')
  buf.to_string()
}

///|
/// Validates a lowercase hexadecimal git object/tree OID (40..64 hex chars, non-zero).
fn is_git_oid(value : String) -> Bool {
  let len = value.length()
  if len < 40 || len > 64 {
    return false
  }
  let mut all_zero = true
  for i in 0..<len {
    let c = value[i].to_int()
    if !((48 <= c && c <= 57) || (97 <= c && c <= 102)) {
      return false
    }
    if c != 48 {
      all_zero = false
    }
  }
  !all_zero
}

///|
/// Strict JSON object decoder for `UnifiedWardenFinding` (`Q08-20`).
fn parse_warden_finding_obj(
  obj : Map[String, Json],
) -> Result[UnifiedWardenFinding, String] {
  let finding_id = match j_req_str(obj, "finding_id") {
    Ok(s) if valid_identity(s) => s
    Ok(s) => return Err("invalid finding_id: " + s)
    Err(e) => return Err(e)
  }
  let check_id = match j_req_str(obj, "check_id") {
    Ok(s) if valid_identity(s) => s
    Ok(s) => return Err("invalid check_id: " + s)
    Err(e) => return Err(e)
  }
  let sev_s = match j_req_str(obj, "severity") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let severity = match severity_from_tag(sev_s) {
    Some(sv) => sv
    None => return Err("invalid severity: " + sev_s)
  }
  let scope_s = match j_req_str(obj, "scope_class") {
    Ok(s) => s
    Err(e) => return Err("missing or invalid scope_class: " + e)
  }
  let scope_class = match CheckScopeClass::from_tag(scope_s) {
    Some(sc) => sc
    None => return Err("invalid scope_class: " + scope_s)
  }
  let in_run_scope = match obj.get("in_run_scope") {
    None | Some(Null) =>
      return Err(
        "WardenFinding missing required in_run_scope metadata (Q08-20)",
      )
    Some(True) => InScope
    Some(False) => OutOfScope
    Some(String("in_scope")) => InScope
    Some(String("out_of_scope")) => OutOfScope
    Some(String("unknown")) => UnknownScope
    Some(_) => return Err("invalid in_run_scope value")
  }
  let paths = match obj.get("paths") {
    None => []
    Some(_) =>
      match j_req_str_arr(obj, "paths") {
        Ok(a) => a
        Err(e) => return Err(e)
      }
  }
  let message = match obj.get("message") {
    None => ""
    Some(_) =>
      match j_req_str(obj, "message") {
        Ok(s) => s
        Err(e) => return Err(e)
      }
  }
  Ok({
    finding_id,
    check_id,
    severity,
    scope_class,
    in_run_scope,
    paths,
    message,
  })
}

///|
/// Decodes a finding entry inside raw verified tick JSON bytes.
/// Accepts either canonical `UnifiedWardenFinding` objects (`finding_id`, `check_id`,
/// `severity`, `scope_class`, `in_run_scope`) or native `selune.warden.tick.v1`
/// finding objects (`id`, `severity`, optional `paths`/`title`/`evidence`),
/// failing closed on any unrecognized or malformed entry.
fn parse_tick_finding_obj(
  obj : Map[String, Json],
) -> Result[UnifiedWardenFinding, String] {
  if obj.contains("finding_id") {
    return parse_warden_finding_obj(obj)
  }
  let id = match j_req_str(obj, "id") {
    Ok(s) if valid_identity(s) => s
    Ok(s) => return Err("invalid tick finding id: " + s)
    Err(_) =>
      return Err("tick finding object missing 'finding_id' or 'id'")
  }
  let sev_s = match j_req_str(obj, "severity") {
    Ok(s) => s
    Err(e) => return Err("tick finding missing severity: " + e)
  }
  let severity = match severity_from_tag(sev_s) {
    Some(sv) => sv
    None =>
      if sev_s == "IMPROVEMENT" || sev_s == "improvement" {
        Info
      } else {
        return Err("invalid tick finding severity: " + sev_s)
      }
  }
  let scope_class = match obj.get("scope_class") {
    None => Run
    Some(String(sc_s)) =>
      match CheckScopeClass::from_tag(sc_s) {
        Some(sc) => sc
        None => return Err("invalid tick finding scope_class: " + sc_s)
      }
    Some(_) => return Err("non-string tick finding scope_class")
  }
  let in_run_scope = match obj.get("in_run_scope") {
    None | Some(Null) => InScope
    Some(True) => InScope
    Some(False) => OutOfScope
    Some(String("in_scope")) => InScope
    Some(String("out_of_scope")) => OutOfScope
    Some(String("unknown")) => UnknownScope
    Some(_) => return Err("invalid tick finding in_run_scope")
  }
  let paths = match obj.get("paths") {
    None => []
    Some(_) =>
      match j_req_str_arr(obj, "paths") {
        Ok(a) => a
        Err(e) => return Err(e)
      }
  }
  let message = match obj.get("message") {
    Some(String(s)) => s
    Some(_) => return Err("non-string tick finding message")
    None =>
      match obj.get("title") {
        Some(String(s)) => s
        _ => ""
      }
  }
  Ok({
    finding_id: id,
    check_id: id,
    severity,
    scope_class,
    in_run_scope,
    paths,
    message,
  })
}

///|
/// Strict JSON schema validator/parser for `UnifiedWardenFinding` (`Q08-20`).
/// Rejects any serialized finding omitting `in_run_scope` or carrying an invalid
/// `scope_class` or `severity`.
pub fn parse_warden_finding_json(
  raw : String,
) -> Result[UnifiedWardenFinding, String] {
  let parsed = @json.parse(
    raw,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    err => return Err("invalid JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("WardenFinding must be JSON object")
  }
  parse_warden_finding_obj(obj)
}
