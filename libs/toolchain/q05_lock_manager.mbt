///|
/// Silverfire v1.0.0 Q05-01..Q05-03 Lock Manager:
/// - Q05-01: Canonical sorted length-prefixed `ToolchainDigest` over core + lane locks.
/// - Q05-02: Core lock owns the canonical tool pin registry.
/// - Q05-03: Scoped lane lock overrides allowed ONLY through core-recorded entries.
///
/// Directly invokes proved kernels from `hoskinson/agentic_toolchain/proofs` (`@proofs`).

///|
fn sort_lock_entries_utf8(entries : Array[LockFileEntry]) -> Array[LockFileEntry] {
  let out : Array[LockFileEntry] = []
  for e in entries {
    out.push(e)
  }
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i
    while j > 0 && compare_utf8_lex(out[j - 1].path, key.path) > 0 {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = key
  }
  out
}

///|
fn verify_sorted_lock_entries(
  sorted : Array[LockFileEntry],
) -> (Bool, Bool, Bool) raise LockModelError {
  let mut all_paths_nonempty = true
  let mut all_strictly_sorted = true
  let mut all_hashes_valid = true
  for i = 0; i < sorted.length(); i = i + 1 {
    let e = sorted[i]
    let path_bytes = @utf8.encode(e.path)
    let sha_bytes = @utf8.encode(e.sha256)
    if path_bytes.is_empty() {
      all_paths_nonempty = false
    }
    if !is_valid_sha256_hex(e.sha256) {
      all_hashes_valid = false
    }
    if !@proofs.q05_length_prefix_entry_bounds(
        path_bytes.length(),
        sha_bytes.length(),
      ) {
      raise InvalidDigestFraming(
        msg="invalid length-prefix bounds for entry path='" +
        e.path +
        "' sha256='" +
        e.sha256 +
        "'",
      )
    }
    if i > 0 {
      let cmp = compare_utf8_lex(sorted[i - 1].path, e.path)
      if cmp == 0 {
        raise DuplicateLockPath(path=e.path)
      }
      if cmp > 0 {
        all_strictly_sorted = false
      }
    }
  }
  (all_paths_nonempty, all_strictly_sorted, all_hashes_valid)
}

///|
/// Q05-01: Encode a lock entry set into canonical sorted length-prefixed UTF-8 bytes.
/// Format:
///   "silverfire-toolchain-digest/1\n"
///   "<N>\n"
///   For each entry sorted by UTF-8 byte-lexicographic `path`:
///     "<path_utf8_len>:<path_utf8_bytes>,<sha_utf8_len>:<sha_utf8_bytes>\n"
pub fn encode_length_prefixed_lock_entries(
  entries : Array[LockFileEntry],
) -> Bytes raise LockModelError {
  if entries.is_empty() {
    raise InvalidDigestFraming(msg="lock entry set cannot be empty")
  }
  let sorted = sort_lock_entries_utf8(entries)
  let (all_nonempty, all_strictly_sorted, all_hashes_valid) = verify_sorted_lock_entries(
    sorted,
  )
  if !@proofs.q05_digest_framing_valid(
      sorted.length(),
      true,
      all_nonempty,
      all_strictly_sorted,
      all_hashes_valid,
      true,
    ) {
    raise InvalidDigestFraming(
      msg="failed proved digest framing preconditions",
    )
  }
  let buf = Buffer(capacity=256)
  buf.write_bytesview(@utf8.encode(toolchain_digest_domain + "\n")[:])
  buf.write_bytesview(@utf8.encode(sorted.length().to_string() + "\n")[:])
  for e in sorted {
    let path_bytes = @utf8.encode(e.path)
    let sha_bytes = @utf8.encode(e.sha256)
    buf.write_bytesview(@utf8.encode(path_bytes.length().to_string() + ":")[:])
    buf.write_bytesview(path_bytes[:])
    buf.write_bytesview(@utf8.encode("," + sha_bytes.length().to_string() + ":")[:])
    buf.write_bytesview(sha_bytes[:])
    buf.write_byte(b'\n')
  }
  buf.to_bytes()
}

///|
/// Q05-01: Compute deterministic `ToolchainDigest` (`tc:sha256:<hex>`) over
/// the core lock and all active referenced lane locks using canonical sorted
/// length-prefixed `(path, sha256)` framing.
pub fn compute_toolchain_digest(
  core : LockFileEntry,
  lane_locks : Array[LockFileEntry],
) -> String raise LockModelError {
  let all_entries : Array[LockFileEntry] = [core]
  for lane in lane_locks {
    all_entries.push(lane)
  }
  let sorted = sort_lock_entries_utf8(all_entries)
  let (all_nonempty, all_strictly_sorted, all_hashes_valid) = verify_sorted_lock_entries(
    sorted,
  )
  if !@proofs.q05_digest_framing_valid(
      sorted.length(),
      true,
      all_nonempty,
      all_strictly_sorted,
      all_hashes_valid,
      true,
    ) {
    raise InvalidDigestFraming(
      msg="core + lane lock framing rejected by proved digest kernel",
    )
  }
  let framed = encode_length_prefixed_lock_entries(sorted)
  "tc:sha256:" + sha256_bytes_hex(framed)
}

///|
/// Q05-01: Verify that a core lock + lane lock set reproduces `expected_digest`.
pub fn verify_toolchain_digest(
  core : LockFileEntry,
  lane_locks : Array[LockFileEntry],
  expected_digest : String,
) -> Bool {
  if !is_valid_toolchain_digest(expected_digest) {
    return false
  }
  try {
    let actual = compute_toolchain_digest(core, lane_locks)
    constant_time_hex_eq(actual, expected_digest)
  } catch {
    _ => false
  }
}

///|
fn find_core_tool_index(
  tools : Array[ToolPinEntry],
  name : String,
) -> Int? {
  for i = 0; i < tools.length(); i = i + 1 {
    if tools[i].tool == name {
      return Some(i)
    }
  }
  None
}

///|
fn find_lane_binding_index(
  bindings : Array[LaneLockBinding],
  lane : String,
) -> Int? {
  for i = 0; i < bindings.length(); i = i + 1 {
    if bindings[i].lane == lane {
      return Some(i)
    }
  }
  None
}

///|
fn pin_option_eq(a : String?, b : String?) -> Bool {
  match (a, b) {
    (None, None) => true
    (Some(x), Some(y)) => constant_time_hex_eq(x.trim().to_owned(), y.trim().to_owned())
    _ => false
  }
}

///|
fn override_matches_record(
  req : LaneToolOverrideRequest,
  rec : ScopedOverrideRecord,
) -> Bool {
  req.tool == rec.tool &&
  req.version == rec.version &&
  pin_option_eq(req.pins.x86_64, rec.pins.x86_64) &&
  pin_option_eq(req.pins.aarch64, rec.pins.aarch64)
}

///|
fn best_override_pin_state_code(pins : ArchBinaryPins) -> Int {
  let sx = classify_pin_digest(pins.x86_64).to_code()
  let sa = classify_pin_digest(pins.aarch64).to_code()
  // Reject immediately if either architecture carries malformed syntax.
  if sx == 2 || sa == 2 {
    return 2
  }
  // ConcreteSha256 on at least one architecture -> 3
  if sx == 3 || sa == 3 {
    return 3
  }
  // NeedsRun on at least one architecture -> 1
  if sx == 1 || sa == 1 {
    return 1
  }
  // Both Missing -> 0
  0
}

///|
fn validate_tool_pins_syntax(
  tool : String,
  pins : ArchBinaryPins,
) -> Unit raise LockModelError {
  match classify_pin_digest(pins.x86_64) {
    InvalidFormat(v) =>
      raise InvalidPinFormat(tool~, arch="linux-x86_64", value=v)
    _ => ()
  }
  match classify_pin_digest(pins.aarch64) {
    InvalidFormat(v) =>
      raise InvalidPinFormat(tool~, arch="linux-aarch64", value=v)
    _ => ()
  }
}

///|
/// Return true iff `tool` is a built-in or explicitly declared requirement-identity
/// reader (`drwatt`, `dw`, `mars`, `mars1`, `selune-identity`, or listed in `declared_readers`).
pub fn is_requirement_reader_tool(
  tool : String,
  declared_readers : Array[String],
) -> Bool {
  let name = tool.trim().to_owned()
  if name == "drwatt" ||
    name == "dw" ||
    name == "mars" ||
    name == "mars1" ||
    name == "selune-identity" {
    return true
  }
  for r in declared_readers {
    if r.trim().to_owned() == name && !name.is_empty() {
      return true
    }
  }
  false
}

///|
/// Compute canonical `sha256-ears-utf8-v1:<hex>` statement digest directly from
/// UTF-8 statement bytes under domain `"drwatt:requirement-statement:v1\x00"`.
pub fn compute_ears_statement_digest_for_lock(statement : String) -> String {
  let buf = Buffer(capacity=128)
  buf.write_bytesview(@utf8.encode(ears_digest_domain)[:])
  buf.write_byte(b'\x00')
  buf.write_bytesview(@utf8.encode(statement)[:])
  ears_digest_prefix + sha256_bytes_hex(buf.to_bytes())
}

///|
/// Recompute and validate the canonical SHA-256 digest and vector entries of the
/// published `ears_digest_vectors.json` corpus bytes (`Q03-02`, `Q03-03`).
/// Rejects malformed JSON, missing fields, wrong schema/domain/prefix, count
/// mismatch, any per-vector digest mismatch, or any byte deviation from
/// `published_ears_vectors_sha256`.
pub fn verify_published_ears_vectors_corpus_bytes(
  corpus_bytes : Bytes,
) -> (String, Int) raise LockModelError {
  let raw_sha = sha256_bytes_hex(corpus_bytes)
  let raw_text = @utf8.decode(corpus_bytes) catch {
    _ =>
      raise ReaderConformanceRejected(
        tool="<corpus>",
        detail="published EARS vectors corpus is not valid UTF-8",
      )
  }
  let parsed = @json.parse(raw_text) catch {
    _ =>
      raise ReaderConformanceRejected(
        tool="<corpus>",
        detail="published EARS vectors corpus is not valid JSON",
      )
  }
  let root = match parsed {
    Object(m) => m
    _ =>
      raise ReaderConformanceRejected(
        tool="<corpus>",
        detail="published EARS vectors corpus root must be a JSON object",
      )
  }
  let schema_ok = match root.get("schema") {
    Some(String(s)) => s == "silverfire-ears-identity-vectors/1"
    _ => false
  }
  let domain_ok = match root.get("digest_domain") {
    Some(String(s)) => s == ears_digest_domain
    _ => false
  }
  let prefix_ok = match root.get("digest_prefix") {
    Some(String(s)) => s == ears_digest_prefix
    _ => false
  }
  if !schema_ok || !domain_ok || !prefix_ok {
    raise ReaderConformanceRejected(
      tool="<corpus>",
      detail="published EARS vectors corpus metadata (schema/domain/prefix) mismatch",
    )
  }
  let declared_count = match root.get("vector_count") {
    Some(Number(n, ..)) => n.to_int()
    _ => -1
  }
  let vecs = match root.get("vectors") {
    Some(Array(arr)) => arr
    _ =>
      raise ReaderConformanceRejected(
        tool="<corpus>",
        detail="published EARS vectors corpus missing vectors array",
      )
  }
  if declared_count != vecs.length() ||
    vecs.length() != published_ears_vectors_count {
    raise ReaderConformanceRejected(
      tool="<corpus>",
      detail="published EARS vectors corpus count mismatch (got " +
      vecs.length().to_string() +
      ", declared " +
      declared_count.to_string() +
      ", expected " +
      published_ears_vectors_count.to_string() +
      ")",
    )
  }
  for item in vecs {
    let obj = match item {
      Object(m) => m
      _ =>
        raise ReaderConformanceRejected(
          tool="<corpus>",
          detail="published EARS vector entry is not a JSON object",
        )
    }
    let vname = match obj.get("name") {
      Some(String(s)) if !s.is_empty() => s
      _ =>
        raise ReaderConformanceRejected(
          tool="<corpus>",
          detail="published EARS vector missing non-empty name",
        )
    }
    let uid_ok = match obj.get("uid") {
      Some(String(s)) => !s.is_empty()
      _ => false
    }
    let slug_ok = match obj.get("expected_slug") {
      Some(String(s)) => !s.is_empty()
      _ => false
    }
    let stmt = match obj.get("statement") {
      Some(String(s)) if !s.is_empty() => s
      _ =>
        raise ReaderConformanceRejected(
          tool="<corpus>",
          detail="published EARS vector '" + vname + "' missing statement",
        )
    }
    let exp_dig = match obj.get("expected_digest") {
      Some(String(s)) if !s.is_empty() => s
      _ =>
        raise ReaderConformanceRejected(
          tool="<corpus>",
          detail="published EARS vector '" +
          vname +
          "' missing expected_digest",
        )
    }
    if !uid_ok || !slug_ok {
      raise ReaderConformanceRejected(
        tool="<corpus>",
        detail="published EARS vector '" + vname + "' missing uid or slug",
      )
    }
    let recomputed = compute_ears_statement_digest_for_lock(stmt)
    if !constant_time_hex_eq(recomputed, exp_dig) {
      raise ReaderConformanceRejected(
        tool="<corpus>",
        detail="published EARS vector '" +
        vname +
        "' statement digest mismatch",
      )
    }
  }
  if !constant_time_hex_eq(raw_sha, published_ears_vectors_sha256) {
    raise ReaderConformanceRejected(
      tool="<corpus>",
      detail="recomputed EARS vectors corpus sha256 '" +
      raw_sha +
      "' does not match canonical published corpus '" +
      published_ears_vectors_sha256 +
      "'",
    )
  }
  (raw_sha, vecs.length())
}

///|
/// Load and verify the published `ears_digest_vectors.json` corpus file from disk (`Q03-03`).
pub fn load_published_ears_vectors_corpus_file(
  path : String,
) -> (Bytes, String, Int) raise LockModelError {
  let bytes = @fs.read_file_to_bytes(path) catch {
    @fs.IOError(msg) =>
      raise ReaderConformanceRejected(
        tool="<corpus>",
        detail="failed to read published EARS vectors corpus at '" +
        path +
        "': " +
        msg,
      )
  }
  let (sha, count) = verify_published_ears_vectors_corpus_bytes(bytes)
  (bytes, sha, count)
}

///|
fn verify_single_reader_binary_conformance(
  tool : String,
  arch_label : String,
  pin_state : PinDigestState,
  records : Array[ReaderConformanceRecord],
  expected_corpus_sha : String,
  expected_vector_count : Int,
) -> Unit raise LockModelError {
  let pinned_sha_opt : String? = match pin_state {
    ConcreteSha256(h) => Some(h)
    _ => None
  }
  let mut best_match : ReaderConformanceRecord? = None
  let mut same_name_rec : ReaderConformanceRecord? = None
  match pinned_sha_opt {
    Some(pinned_sha) =>
      for rec in records {
        if rec.reader_name.trim().to_owned() == tool {
          if same_name_rec is None {
            same_name_rec = Some(rec)
          }
          if is_valid_sha256_hex(rec.reader_binary_sha256) &&
            constant_time_hex_eq(rec.reader_binary_sha256, pinned_sha) {
            best_match = Some(rec)
            break
          }
        }
      }
    None => ()
  }
  let chosen = match best_match {
    Some(r) => Some(r)
    None => same_name_rec
  }
  let (
    record_present,
    name_matches,
    bin_matches,
    verdict_code,
    corpus_ok,
    passed_count,
    total_count,
    failures_empty,
  ) = match (pinned_sha_opt, chosen) {
    (Some(pinned_sha), Some(rec)) => {
      let nm = rec.reader_name.trim().to_owned() == tool && !tool.is_empty()
      let bm = is_valid_sha256_hex(rec.reader_binary_sha256) &&
        constant_time_hex_eq(rec.reader_binary_sha256, pinned_sha)
      let mut cok = is_valid_sha256_hex(rec.vectors_sha256) &&
        constant_time_hex_eq(rec.vectors_sha256, expected_corpus_sha) &&
        constant_time_hex_eq(expected_corpus_sha, published_ears_vectors_sha256)
      match rec.corpus_bytes {
        Some(cb) => {
          let ok_cb = try {
            let (recomputed_sha, recomputed_count) = verify_published_ears_vectors_corpus_bytes(
              cb,
            )
            constant_time_hex_eq(recomputed_sha, expected_corpus_sha) &&
            constant_time_hex_eq(rec.vectors_sha256, recomputed_sha) &&
            recomputed_count == expected_vector_count
          } catch {
            _ => false
          }
          if !ok_cb {
            cok = false
          }
        }
        None => ()
      }
      (
        true,
        nm,
        bm,
        rec.verdict.to_code(),
        cok,
        rec.passed_count,
        rec.total_count,
        rec.failures.is_empty(),
      )
    }
    _ => (false, false, false, LockVerdict::Failed.to_code(), false, 0, 0, false)
  }
  let allowed = @proofs.q03_toolchain_reader_pin_gate(
    true,
    pin_state.to_code(),
    record_present,
    name_matches,
    bin_matches,
    verdict_code,
    corpus_ok,
    passed_count,
    total_count,
    expected_vector_count,
    failures_empty,
  )
  if !allowed {
    let reason = match (pinned_sha_opt, chosen) {
      (None, _) =>
        "reader tool '" +
        tool +
        "' (" +
        arch_label +
        ") lacks a concrete binary sha256 pin for conformance verification"
      (Some(_), None) =>
        "missing verified reader conformance record for '" +
        tool +
        "' (" +
        arch_label +
        ") bound to published EARS vectors corpus"
      (Some(_), Some(rec)) =>
        if !bin_matches {
          "reader conformance binary sha256 does not match pinned binary for " +
          arch_label
        } else if !corpus_ok {
          "reader conformance vectors_sha256 does not match recomputed canonical published EARS vectors corpus"
        } else if rec.verdict != Passed && rec.verdict != Proved {
          "reader conformance verdict is '" +
          rec.verdict.as_word() +
          "' (expected passed/proved)"
        } else if !rec.failures.is_empty() {
          "reader conformance record contains " +
          rec.failures.length().to_string() +
          " failures"
        } else {
          "reader conformance vector count mismatch (" +
          rec.passed_count.to_string() +
          "/" +
          rec.total_count.to_string() +
          ", expected " +
          expected_vector_count.to_string() +
          ")"
        }
    }
    raise ReaderConformanceRejected(tool~, detail=reason)
  }
}

///|
fn verify_reader_conformance_for_tool_pins(
  tool : String,
  pins : ArchBinaryPins,
  records : Array[ReaderConformanceRecord],
  expected_corpus_sha : String,
  expected_vector_count : Int,
) -> Unit raise LockModelError {
  let sx = classify_pin_digest(pins.x86_64)
  let sa = classify_pin_digest(pins.aarch64)
  let mut checked_any_concrete = false
  if sx is ConcreteSha256(_) {
    checked_any_concrete = true
    verify_single_reader_binary_conformance(
      tool,
      "linux-x86_64",
      sx,
      records,
      expected_corpus_sha,
      expected_vector_count,
    )
  }
  if sa is ConcreteSha256(_) {
    checked_any_concrete = true
    verify_single_reader_binary_conformance(
      tool,
      "linux-aarch64",
      sa,
      records,
      expected_corpus_sha,
      expected_vector_count,
    )
  }
  if !checked_any_concrete {
    let fallback_state = if sx == NeedsRun || sa == NeedsRun {
      NeedsRun
    } else {
      Missing
    }
    verify_single_reader_binary_conformance(
      tool,
      "any-arch",
      fallback_state,
      records,
      expected_corpus_sha,
      expected_vector_count,
    )
  }
}

///|
/// Q03-03: Update or add a requirement-identity reader pin in a `CoreLockRegistry`
/// ONLY after verifying a passing `ReaderConformanceRecord` bound to the recomputed
/// canonical `ears_digest_vectors.json` corpus digest.
pub fn pin_reader_tool_in_registry(
  core : CoreLockRegistry,
  entry : ToolPinEntry,
  conformance_records : Array[ReaderConformanceRecord],
  published_corpus_bytes? : Bytes,
) -> CoreLockRegistry raise LockModelError {
  if entry.tool.trim().to_owned().is_empty() {
    raise InvalidDigestFraming(msg="reader tool pin cannot have empty name")
  }
  validate_tool_pins_syntax(entry.tool, entry.pins)
  let (corpus_sha, corpus_count) = match published_corpus_bytes {
    Some(cb) => verify_published_ears_vectors_corpus_bytes(cb)
    None => (published_ears_vectors_sha256, published_ears_vectors_count)
  }
  let merged_records : Array[ReaderConformanceRecord] = []
  for r in core.reader_conformance {
    merged_records.push(r)
  }
  for r in conformance_records {
    merged_records.push(r)
  }
  verify_reader_conformance_for_tool_pins(
    entry.tool,
    entry.pins,
    merged_records,
    corpus_sha,
    corpus_count,
  )
  let next_tools : Array[ToolPinEntry] = []
  let mut replaced = false
  for t in core.tools {
    if t.tool == entry.tool {
      next_tools.push(entry)
      replaced = true
    } else {
      next_tools.push(t)
    }
  }
  if !replaced {
    next_tools.push(entry)
  }
  let next_readers : Array[String] = []
  let mut reader_listed = false
  for r in core.declared_readers {
    if r == entry.tool {
      reader_listed = true
    }
    next_readers.push(r)
  }
  if !reader_listed {
    next_readers.push(entry.tool)
  }
  {
    lock_path: core.lock_path,
    lock_sha256: core.lock_sha256,
    supported_arches: core.supported_arches,
    tools: next_tools,
    lane_bindings: core.lane_bindings,
    scoped_overrides: core.scoped_overrides,
    machine_int_prelude_sha256: core.machine_int_prelude_sha256,
    declared_readers: next_readers,
    reader_conformance: merged_records,
  }
}

///|
/// Q05-01 + Q05-02 + Q05-03 + Q03-03: Validate and resolve the core lock registry and
/// all active scoped lane locks into one `ResolvedLock` carrying a canonical
/// sorted length-prefixed `ToolchainDigest`.
///
/// Enforces:
/// - Core lock owns the canonical tool pin registry (`@proofs.q05_core_owns_tool_pin`).
/// - Every requirement-identity reader tool (`drwatt`, `dw`, `mars`, `mars1`,
///   `selune-identity`, or any declared reader) MUST carry a verified passing
///   `ReaderConformanceRecord` bound to the recomputed canonical published
///   `ears_digest_vectors.json` corpus SHA-256 (`@proofs.q03_toolchain_reader_pin_gate`).
/// - Every active lane lock is bound in core by path and exact SHA-256.
/// - Lane locks may reference core-registered tools without overriding them.
/// - Lane lock overrides are permitted ONLY via an exact matching
///   `ScopedOverrideRecord` in the core lock for that specific lane and tool
///   (`@proofs.q05_scoped_override_allowed`), preventing unrecorded overrides
///   and cross-lane leakage.
/// - `target_lane` (if provided) receives ONLY its own verified overrides;
///   shared tools not overridden by `target_lane` resolve from the core registry.
pub fn resolve_core_and_lane_locks(
  core : CoreLockRegistry,
  active_lanes : Array[LaneLockFile],
  target_lane? : String,
  reader_conformance? : Array[ReaderConformanceRecord] = [],
  declared_readers? : Array[String] = [],
  published_corpus_bytes? : Bytes,
) -> ResolvedLock raise LockModelError {
  resolve_core_and_lane_locks_inner(
    core,
    active_lanes,
    target_lane?,
    reader_conformance~,
    declared_readers~,
    published_corpus_bytes?,
    enforce_reader_conformance=true,
  )
}

///|
/// Q05-01 + Q05-02 + Q05-03: Validate the core + active lane lock set and
/// compute the canonical sorted length-prefixed `ToolchainDigest` without
/// producing an executable `ResolvedLock` (used by `lock-digest` and MARS/QA
/// digest consumers so the frozen repository `toolchain.lock` computes the
/// exact same Q05-01 digest as `resolve_core_and_lane_locks`).
pub fn resolve_lock_set_digest(
  core : CoreLockRegistry,
  active_lanes : Array[LaneLockFile],
  target_lane? : String,
) -> LockSetDigestResult raise LockModelError {
  let resolved = resolve_core_and_lane_locks_inner(
    core,
    active_lanes,
    target_lane?,
    reader_conformance=[],
    declared_readers=[],
    enforce_reader_conformance=false,
  )
  {
    toolchain_digest: resolved.toolchain_digest,
    core_lock_path: core.lock_path,
    lock_entries: resolved.lock_entries,
  }
}

///|
fn resolve_core_and_lane_locks_inner(
  core : CoreLockRegistry,
  active_lanes : Array[LaneLockFile],
  target_lane? : String,
  reader_conformance~ : Array[ReaderConformanceRecord],
  declared_readers~ : Array[String],
  published_corpus_bytes? : Bytes,
  enforce_reader_conformance~ : Bool,
) -> ResolvedLock raise LockModelError {
  if core.lock_path.trim().to_owned().is_empty() ||
    !is_valid_sha256_hex(core.lock_sha256) {
    raise InvalidDigestFraming(
      msg="core lock must have non-empty path and valid 64-hex sha256",
    )
  }
  let (expected_corpus_sha, expected_vector_count) = match
    published_corpus_bytes {
    Some(cb) => verify_published_ears_vectors_corpus_bytes(cb)
    None => (published_ears_vectors_sha256, published_ears_vectors_count)
  }
  let all_declared_readers : Array[String] = []
  for r in core.declared_readers {
    all_declared_readers.push(r)
  }
  for r in declared_readers {
    all_declared_readers.push(r)
  }
  let all_conformance_records : Array[ReaderConformanceRecord] = []
  for r in core.reader_conformance {
    all_conformance_records.push(r)
  }
  for r in reader_conformance {
    all_conformance_records.push(r)
  }

  // Verify core tool registry has unique tool names, valid pin formats, and
  // Q03-03 passing reader conformance for every declared requirement reader.
  let seen_tools : Map[String, Bool] = Map([])
  for t in core.tools {
    if t.tool.trim().to_owned().is_empty() {
      raise InvalidDigestFraming(msg="core tool pin cannot have empty name")
    }
    if seen_tools.contains(t.tool) {
      raise DuplicateToolPin(tool=t.tool)
    }
    seen_tools[t.tool] = true
    validate_tool_pins_syntax(t.tool, t.pins)
    if is_requirement_reader_tool(t.tool, all_declared_readers) {
      if enforce_reader_conformance || !all_conformance_records.is_empty() {
        verify_reader_conformance_for_tool_pins(
          t.tool,
          t.pins,
          all_conformance_records,
          expected_corpus_sha,
          expected_vector_count,
        )
      }
    } else if !@proofs.q03_toolchain_reader_pin_gate(
        false,
        0,
        false,
        false,
        false,
        LockVerdict::Failed.to_code(),
        false,
        0,
        0,
        expected_vector_count,
        false,
      ) {
      raise ReaderConformanceRejected(
        tool=t.tool,
        detail="non-reader conformance gate rejected tool",
      )
    }
  }
  // Validate core-recorded scoped overrides reference core-owned tools and
  // also satisfy Q03-03 reader conformance when overriding a requirement reader.
  for rec in core.scoped_overrides {
    let in_core = find_core_tool_index(core.tools, rec.tool) is Some(_)
    if !@proofs.q05_core_owns_tool_pin(in_core, true, true) {
      raise UnregisteredTool(lane=rec.lane, tool=rec.tool)
    }
    validate_tool_pins_syntax(rec.tool, rec.pins)
    if is_requirement_reader_tool(rec.tool, all_declared_readers) {
      if enforce_reader_conformance || !all_conformance_records.is_empty() {
        verify_reader_conformance_for_tool_pins(
          rec.tool,
          rec.pins,
          all_conformance_records,
          expected_corpus_sha,
          expected_vector_count,
        )
      }
    }
  }

  let lane_entries : Array[LockFileEntry] = []
  let verified_overrides_for_target : Map[String, ScopedOverrideRecord] = Map([])
  let mut all_lane_refs_verified = true

  for lane_file in active_lanes {
    // 1. Verify core lock binds this lane lock by path and sha256 (Q05-01).
    let lane_idx = match find_lane_binding_index(core.lane_bindings, lane_file.lane) {
      Some(idx) => idx
      None =>
        raise UnknownLaneLock(lane=lane_file.lane, path=lane_file.path)
    }
    let binding = core.lane_bindings[lane_idx]
    if binding.path != lane_file.path {
      raise UnknownLaneLock(lane=lane_file.lane, path=lane_file.path)
    }
    if !is_valid_sha256_hex(binding.sha256) ||
      !is_valid_sha256_hex(lane_file.sha256) ||
      !constant_time_hex_eq(binding.sha256, lane_file.sha256) {
      all_lane_refs_verified = false
      raise LaneBindingMismatch(
        lane=lane_file.lane,
        path=lane_file.path,
        expected_sha256=binding.sha256,
        actual_sha256=lane_file.sha256,
      )
    }
    lane_entries.push({ path: lane_file.path, sha256: lane_file.sha256 })

    // 2. Verify all referenced shared tools are owned by core lock (Q05-02).
    for ref_tool in lane_file.referenced_tools {
      let in_core = find_core_tool_index(core.tools, ref_tool) is Some(_)
      if !@proofs.q05_core_owns_tool_pin(in_core, false, false) {
        raise UnregisteredTool(lane=lane_file.lane, tool=ref_tool)
      }
    }

    // 3. Verify every lane override against core scoped override records (Q05-02, Q05-03).
    for ov in lane_file.overrides {
      validate_tool_pins_syntax(ov.tool, ov.pins)
      let tool_idx_opt = find_core_tool_index(core.tools, ov.tool)
      let in_core = tool_idx_opt is Some(_)
      let tool_idx = match tool_idx_opt {
        Some(i) => i
        None => -1
      }
      // Search core scoped override records for exact lane + tool match.
      let mut exact_rec : ScopedOverrideRecord? = None
      let mut other_lane_rec : ScopedOverrideRecord? = None
      for rec in core.scoped_overrides {
        if rec.tool == ov.tool {
          if rec.lane == lane_file.lane {
            exact_rec = Some(rec)
          } else if other_lane_rec is None {
            other_lane_rec = Some(rec)
          }
        }
      }
      let has_exact_rec = exact_rec is Some(_)
      if !@proofs.q05_core_owns_tool_pin(in_core, true, has_exact_rec) {
        if !in_core {
          raise UnregisteredTool(lane=lane_file.lane, tool=ov.tool)
        }
        match other_lane_rec {
          Some(other) => {
            let other_lane_idx = match
              find_lane_binding_index(core.lane_bindings, other.lane) {
              Some(i) => i
              None => -2
            }
            if !@proofs.q05_scoped_override_allowed(
                in_core,
                true,
                lane_idx,
                other_lane_idx,
                tool_idx,
                tool_idx,
                override_matches_record(ov, other),
                best_override_pin_state_code(ov.pins),
              ) {
              raise CrossLaneLeakage(
                requested_lane=lane_file.lane,
                recorded_lane=other.lane,
                tool=ov.tool,
              )
            }
            raise UnauthorizedOverride(
              lane=lane_file.lane,
              tool=ov.tool,
              detail="override not recorded in core lock scoped_overrides",
            )
          }
          None =>
            raise UnauthorizedOverride(
              lane=lane_file.lane,
              tool=ov.tool,
              detail="override not recorded in core lock scoped_overrides",
            )
        }
      }
      match exact_rec {
        Some(rec) => {
          let matches_rec = override_matches_record(ov, rec)
          let pin_state_code = best_override_pin_state_code(ov.pins)
          let scoped_ok = @proofs.q05_scoped_override_allowed(
            in_core,
            true,
            lane_idx,
            lane_idx,
            tool_idx,
            tool_idx,
            matches_rec,
            pin_state_code,
          )
          if !scoped_ok {
            raise UnauthorizedOverride(
              lane=lane_file.lane,
              tool=ov.tool,
              detail="lane override pin does not match core-recorded scoped entry",
            )
          }
          match target_lane {
            Some(tl) =>
              if tl == lane_file.lane {
                verified_overrides_for_target[ov.tool] = rec
              }
            None => ()
          }
        }
        None =>
          raise UnauthorizedOverride(
            lane=lane_file.lane,
            tool=ov.tool,
            detail="override not recorded in core lock scoped_overrides",
          )
      }
    }
  }

  // If caller asked to resolve for a specific target_lane, verify that lane was provided.
  match target_lane {
    Some(tl) => {
      let mut found_target = false
      for lf in active_lanes {
        if lf.lane == tl {
          found_target = true
        }
      }
      if !found_target {
        raise UnknownLaneLock(lane=tl, path="<missing active lane lock>")
      }
    }
    None => ()
  }

  // 4. Compute canonical sorted length-prefixed ToolchainDigest (Q05-01).
  let core_entry : LockFileEntry = {
    path: core.lock_path,
    sha256: core.lock_sha256,
  }
  let all_entries : Array[LockFileEntry] = [core_entry]
  for le in lane_entries {
    all_entries.push(le)
  }
  let sorted_entries = sort_lock_entries_utf8(all_entries)
  let (all_nonempty, all_strictly_sorted, all_hashes_valid) = verify_sorted_lock_entries(
    sorted_entries,
  )
  if !@proofs.q05_digest_framing_valid(
      sorted_entries.length(),
      true,
      all_nonempty,
      all_strictly_sorted,
      all_hashes_valid,
      all_lane_refs_verified,
    ) {
    raise InvalidDigestFraming(
      msg="resolved lock entries failed proved digest framing guard",
    )
  }
  let toolchain_digest = compute_toolchain_digest(core_entry, lane_entries)

  // 5. Build effective resolved tool list (core defaults + target_lane overrides ONLY).
  let resolved_tools : Array[ResolvedToolPin] = []
  for t in core.tools {
    match verified_overrides_for_target.get(t.tool) {
      Some(ov_rec) =>
        resolved_tools.push({
          tool: t.tool,
          version: ov_rec.version,
          pins: ov_rec.pins,
          source_lane: Some(ov_rec.lane),
          overridden: true,
        })
      None =>
        resolved_tools.push({
          tool: t.tool,
          version: t.version,
          pins: t.pins,
          source_lane: None,
          overridden: false,
        })
    }
  }

  {
    lane: target_lane,
    toolchain_digest,
    lock_entries: sorted_entries,
    tools: resolved_tools,
    machine_int_prelude_sha256: core.machine_int_prelude_sha256,
  }
}

///|
/// Look up a resolved tool pin by canonical tool name.
pub fn ResolvedLock::find_tool(
  self : ResolvedLock,
  tool : String,
) -> ResolvedToolPin? {
  for t in self.tools {
    if t.tool == tool {
      return Some(t)
    }
  }
  None
}

///|
fn parse_toml_sections_for_lock_model(
  toml_text : String,
) -> Array[(String, Map[String, String])] raise LockModelError {
  let sections : Array[(String, Map[String, String])] = []
  let sec_index : Map[String, Int] = Map([])
  let mut cur_sec = ""
  let normalized = canonicalize_text_lf(toml_text)
  for line_v in normalized.split("\n") {
    let line = line_v.trim().to_owned()
    if line.is_empty() || line.has_prefix("#") {
      continue
    }
    if line.has_prefix("[") && line.has_suffix("]") {
      guard line.strip_prefix("[") is Some(r1) &&
        r1.strip_suffix("]") is Some(sec_v) else {
        raise InvalidDigestFraming(msg="malformed TOML section header: " + line)
      }
      cur_sec = sec_v.trim().to_owned()
      if !sec_index.contains(cur_sec) {
        sec_index[cur_sec] = sections.length()
        sections.push((cur_sec, Map([])))
      }
      continue
    }
    guard line.split_once("=") is Some((k_v, v_v)) else {
      raise InvalidDigestFraming(msg="expected key = value line, got: " + line)
    }
    let key = k_v.trim().to_owned()
    let val = v_v.trim().to_owned()
    if !sec_index.contains(cur_sec) {
      sec_index[cur_sec] = sections.length()
      sections.push((cur_sec, Map([])))
    }
    let idx = sec_index[cur_sec]
    let (_, tbl) = sections[idx]
    tbl[key] = val
  }
  sections
}

///|
fn unquote_lock_str(raw : String) -> String raise LockModelError {
  try unquote_toml_string(raw) catch {
    InvalidLock(msg~) => raise InvalidDigestFraming(msg~)
    _ => raise InvalidDigestFraming(msg="invalid TOML string: " + raw)
  }
}

///|
fn parse_lock_str_array(raw : String) -> Array[String] raise LockModelError {
  try parse_toml_string_array(raw) catch {
    InvalidLock(msg~) => raise InvalidDigestFraming(msg~)
    _ => raise InvalidDigestFraming(msg="invalid TOML string array: " + raw)
  }
}

///|
fn extract_opt_unquoted(
  tbl : Map[String, String],
  key : String,
) -> String? raise LockModelError {
  match tbl.get(key) {
    Some(v) => Some(unquote_lock_str(v))
    None => None
  }
}

fn parse_lock_bool(raw : String) -> Bool {
  let trimmed = raw.trim().to_owned()
  trimmed == "true" || trimmed == "\"true\""
}

///|
fn parse_lock_int_or(raw : String, fallback : Int) -> Int {
  let trimmed = raw.trim().to_owned()
  let inner = if trimmed.has_prefix("\"") && trimmed.has_suffix("\"") {
    match trimmed.strip_prefix("\"") {
      Some(r1) =>
        match r1.strip_suffix("\"") {
          Some(r2) => r2.to_owned()
          None => trimmed
        }
      None => trimmed
    }
  } else {
    trimmed
  }
  match parse_nonneg_int(inner) {
    Some(n) => n
    None => fallback
  }
}

///|
fn merge_prelude_pin_opt(
  existing : String?,
  candidate : String?,
) -> String? raise LockModelError {
  match candidate {
    None => existing
    Some(raw) => {
      let trimmed = raw.trim().to_owned()
      match classify_pin_digest(Some(trimmed)) {
        InvalidFormat(v) =>
          raise InvalidPinFormat(
            tool="prelude_proof_machine_int",
            arch="all",
            value=v,
          )
        _ => ()
      }
      match existing {
        None => Some(trimmed)
        Some(prev) =>
          if constant_time_hex_eq(prev, trimmed) {
            Some(prev)
          } else {
            raise PreludePinMismatch(
              expected_sha256=prev,
              actual_sha256=trimmed,
            )
          }
      }
    }
  }
}

///|
/// Parse a core toolchain lockfile (compatible with root `toolchain.lock` plus
/// `[lane_bindings.<lane>]`, `[scoped_override.<lane>.<tool>]`,
/// `[reader_conformance.<tool>]`, `requirement_readers = [...]`, and
/// `prelude_proof_machine_int_sha256` / `machine_int_prelude_sha256` in
/// `[moonbit]`, `[verification]`, or `[prelude]`).
pub fn parse_core_lock_toml(
  path : String,
  toml_text : String,
) -> CoreLockRegistry raise LockModelError {
  let sections = parse_toml_sections_for_lock_model(toml_text)
  let lock_sha256 = sha256_utf8_hex(toml_text)
  let supported_arches : Array[LockArch] = []
  let tools : Array[ToolPinEntry] = []
  let lane_bindings : Array[LaneLockBinding] = []
  let scoped_overrides : Array[ScopedOverrideRecord] = []
  let declared_readers : Array[String] = []
  let reader_conformance : Array[ReaderConformanceRecord] = []
  let mut prelude_pin : String? = None

  for pair in sections {
    let (sec, tbl) = pair
    if sec == "moonbit" {
      match tbl.get("arches") {
        Some(raw_a) =>
          for a in parse_lock_str_array(raw_a) {
            supported_arches.push(parse_lock_arch(a))
          }
        None =>
          match extract_opt_unquoted(tbl, "arch") {
            Some(a) => supported_arches.push(parse_lock_arch(a))
            None => ()
          }
      }
      prelude_pin = merge_prelude_pin_opt(
        prelude_pin,
        extract_opt_unquoted(tbl, "prelude_proof_machine_int_sha256"),
      )
      prelude_pin = merge_prelude_pin_opt(
        prelude_pin,
        extract_opt_unquoted(tbl, "machine_int_prelude_sha256"),
      )
      match tbl.get("requirement_readers") {
        Some(raw_rr) =>
          for r in parse_lock_str_array(raw_rr) {
            declared_readers.push(r)
          }
        None => ()
      }
      // Support optional moon / moonc binary sha256 pins directly in [moonbit].
      let moon_x86 = extract_opt_unquoted(tbl, "moon_binary_sha256_linux_x86_64")
      let moon_arm = extract_opt_unquoted(
        tbl,
        "moon_binary_sha256_linux_aarch64",
      )
      if moon_x86 is Some(_) || moon_arm is Some(_) {
        let ver = match extract_opt_unquoted(tbl, "moon") {
          Some(v) => v
          None => ""
        }
        tools.push({
          tool: "moon",
          version: ver,
          pins: { x86_64: moon_x86, aarch64: moon_arm },
          artifact_url: None,
        })
      }
      let moonc_x86 = extract_opt_unquoted(
        tbl,
        "moonc_binary_sha256_linux_x86_64",
      )
      let moonc_arm = extract_opt_unquoted(
        tbl,
        "moonc_binary_sha256_linux_aarch64",
      )
      if moonc_x86 is Some(_) || moonc_arm is Some(_) {
        let ver = match extract_opt_unquoted(tbl, "moonc") {
          Some(v) => v
          None => ""
        }
        tools.push({
          tool: "moonc",
          version: ver,
          pins: { x86_64: moonc_x86, aarch64: moonc_arm },
          artifact_url: None,
        })
      }
      continue
    }
    if sec == "prelude" {
      prelude_pin = merge_prelude_pin_opt(
        prelude_pin,
        extract_opt_unquoted(tbl, "machine_int_prelude_sha256"),
      )
      prelude_pin = merge_prelude_pin_opt(
        prelude_pin,
        extract_opt_unquoted(tbl, "prelude_proof_machine_int_sha256"),
      )
      prelude_pin = merge_prelude_pin_opt(
        prelude_pin,
        extract_opt_unquoted(tbl, "sha256"),
      )
      continue
    }
    if sec == "verification" || sec == "identity" {
      prelude_pin = merge_prelude_pin_opt(
        prelude_pin,
        extract_opt_unquoted(tbl, "prelude_proof_machine_int_sha256"),
      )
      prelude_pin = merge_prelude_pin_opt(
        prelude_pin,
        extract_opt_unquoted(tbl, "machine_int_prelude_sha256"),
      )
      match tbl.get("requirement_readers") {
        Some(raw_rr) =>
          for r in parse_lock_str_array(raw_rr) {
            declared_readers.push(r)
          }
        None => ()
      }
      continue
    }
    if sec.has_prefix("reader_conformance.") {
      let key_rest = match sec.strip_prefix("reader_conformance.") {
        Some(r) => r.to_owned()
        None => ""
      }
      let default_reader = match key_rest.split_once(".") {
        Some((lhs, _)) => lhs.to_owned()
        None => key_rest
      }
      let reader_name = match extract_opt_unquoted(tbl, "reader_name") {
        Some(v) => v
        None => default_reader
      }
      let reader_binary_sha256 = match
        extract_opt_unquoted(tbl, "reader_binary_sha256") {
        Some(v) => v
        None => ""
      }
      let vectors_sha256 = match extract_opt_unquoted(tbl, "vectors_sha256") {
        Some(v) => v
        None => ""
      }
      let verdict = match extract_opt_unquoted(tbl, "verdict") {
        Some(v) =>
          match parse_lock_verdict(v) {
            Some(lv) => lv
            None => Failed
          }
        None => Failed
      }
      let passed_count = match tbl.get("passed_count") {
        Some(raw) => parse_lock_int_or(raw, -1)
        None => 0
      }
      let total_count = match tbl.get("total_count") {
        Some(raw) => parse_lock_int_or(raw, -1)
        None => 0
      }
      let failures = match tbl.get("failures") {
        Some(raw) => parse_lock_str_array(raw)
        None => []
      }
      reader_conformance.push({
        reader_name,
        reader_binary_sha256,
        vectors_sha256,
        verdict,
        passed_count,
        total_count,
        failures,
        corpus_bytes: None,
      })
      continue
    }
    if sec.has_prefix("lane_bindings.") {
      let lane_name = match sec.strip_prefix("lane_bindings.") {
        Some(r) => r.to_owned()
        None => ""
      }
      let lpath = match extract_opt_unquoted(tbl, "path") {
        Some(v) => v
        None =>
          raise InvalidDigestFraming(
            msg="lane_bindings." + lane_name + " missing path",
          )
      }
      let lsha = match extract_opt_unquoted(tbl, "sha256") {
        Some(v) => v
        None =>
          raise InvalidDigestFraming(
            msg="lane_bindings." + lane_name + " missing sha256",
          )
      }
      lane_bindings.push({ lane: lane_name, path: lpath, sha256: lsha })
      continue
    }
    if sec.has_prefix("scoped_override.") {
      let rest = match sec.strip_prefix("scoped_override.") {
        Some(r) => r.to_owned()
        None => ""
      }
      guard rest.split_once(".") is Some((lane_v, tool_v)) else {
        raise InvalidDigestFraming(
          msg="scoped_override section must be [scoped_override.<lane>.<tool>]: " +
          sec,
        )
      }
      let lane_name = lane_v.to_owned()
      let tool_name = tool_v.to_owned()
      let ver = match extract_opt_unquoted(tbl, "version") {
        Some(v) => v
        None => ""
      }
      let x86 = extract_opt_unquoted(tbl, "binary_sha256_linux_x86_64")
      let arm = extract_opt_unquoted(tbl, "binary_sha256_linux_aarch64")
      let reason = match extract_opt_unquoted(tbl, "reason") {
        Some(v) => v
        None => ""
      }
      scoped_overrides.push({
        lane: lane_name,
        tool: tool_name,
        version: ver,
        pins: { x86_64: x86, aarch64: arm },
        reason,
      })
      continue
    }
    // Standard per-tool section carrying binary_sha256_linux_* or executable_sha256_linux_*.
    let x86 = match extract_opt_unquoted(tbl, "binary_sha256_linux_x86_64") {
      Some(v) => Some(v)
      None => extract_opt_unquoted(tbl, "executable_sha256_linux_x86_64")
    }
    let arm = match extract_opt_unquoted(tbl, "binary_sha256_linux_aarch64") {
      Some(v) => Some(v)
      None => extract_opt_unquoted(tbl, "executable_sha256_linux_aarch64")
    }
    if x86 is Some(_) || arm is Some(_) {
      match tbl.get("requirement_reader") {
        Some(raw_flag) =>
          if parse_lock_bool(raw_flag) {
            declared_readers.push(sec)
          }
        None => ()
      }
      let ver = match extract_opt_unquoted(tbl, "version") {
        Some(v) => v
        None =>
          match extract_opt_unquoted(tbl, "version_string") {
            Some(v) => v
            None =>
              match extract_opt_unquoted(tbl, "chromium_version") {
                Some(v) => v
                None => ""
              }
          }
      }
      let url = match extract_opt_unquoted(tbl, "source_url") {
        Some(v) => Some(v)
        None => extract_opt_unquoted(tbl, "source_tarball_url")
      }
      tools.push({
        tool: sec,
        version: ver,
        pins: { x86_64: x86, aarch64: arm },
        artifact_url: url,
      })
    } else if sec == "jasmin" {
      // Multi-binary section like root toolchain.lock [jasmin].
      let ver = match extract_opt_unquoted(tbl, "version") {
        Some(v) => v
        None => ""
      }
      let url = extract_opt_unquoted(tbl, "source_tarball_url")
      let sub_tools = [
        ("jasminc", "jasminc_binary_sha256_linux_x86_64", "jasminc_binary_sha256_linux_aarch64"),
        ("jasmin-ct", "jasmin_ct_binary_sha256_linux_x86_64", "jasmin_ct_binary_sha256_linux_aarch64"),
        ("jasmin-checksafety", "jasmin_checksafety_binary_sha256_linux_x86_64", "jasmin_checksafety_binary_sha256_linux_aarch64"),
        ("jasmin2ec", "jasmin2ec_binary_sha256_linux_x86_64", "jasmin2ec_binary_sha256_linux_aarch64"),
      ]
      for st in sub_tools {
        let (tname, kx, ka) = st
        let sx = extract_opt_unquoted(tbl, kx)
        let sa = extract_opt_unquoted(tbl, ka)
        if sx is Some(_) || sa is Some(_) {
          tools.push({
            tool: tname,
            version: ver,
            pins: { x86_64: sx, aarch64: sa },
            artifact_url: url,
          })
        }
      }
    }
  }

  if supported_arches.is_empty() {
    supported_arches.push(LinuxX86_64)
    supported_arches.push(LinuxAarch64)
  }

  {
    lock_path: path,
    lock_sha256,
    supported_arches,
    tools,
    lane_bindings,
    scoped_overrides,
    machine_int_prelude_sha256: prelude_pin,
    declared_readers,
    reader_conformance,
  }
}

///|
/// Parse a scoped lane lock TOML file:
///   [lane]
///   name = "easycrypt"
///   referenced_tools = ["z3", "cvc5"]
///
///   [override.z3]
///   version = "4.13.4"
///   binary_sha256_linux_x86_64 = "..."
///   binary_sha256_linux_aarch64 = "..."
pub fn parse_lane_lock_toml(
  path : String,
  toml_text : String,
) -> LaneLockFile raise LockModelError {
  let sections = parse_toml_sections_for_lock_model(toml_text)
  let sha256 = sha256_utf8_hex(toml_text)
  let mut lane = ""
  let referenced_tools : Array[String] = []
  let overrides : Array[LaneToolOverrideRequest] = []

  for pair in sections {
    let (sec, tbl) = pair
    if sec == "lane" {
      match extract_opt_unquoted(tbl, "name") {
        Some(v) => lane = v
        None => ()
      }
      match tbl.get("referenced_tools") {
        Some(raw) =>
          for t in parse_lock_str_array(raw) {
            referenced_tools.push(t)
          }
        None => ()
      }
      continue
    }
    if sec.has_prefix("override.") {
      let tool_name = match sec.strip_prefix("override.") {
        Some(r) => r.to_owned()
        None => ""
      }
      let ver = match extract_opt_unquoted(tbl, "version") {
        Some(v) => v
        None => ""
      }
      let x86 = extract_opt_unquoted(tbl, "binary_sha256_linux_x86_64")
      let arm = extract_opt_unquoted(tbl, "binary_sha256_linux_aarch64")
      overrides.push({
        tool: tool_name,
        version: ver,
        pins: { x86_64: x86, aarch64: arm },
      })
    }
  }
  if lane.trim().to_owned().is_empty() {
    raise InvalidDigestFraming(msg="lane lock missing [lane].name: " + path)
  }
  { lane, path, sha256, referenced_tools, overrides }
}

///|
/// Format any `LockModelError` as a deterministic human-readable diagnostic.
pub fn format_lock_model_error(e : LockModelError) -> String {
  match e {
    InvalidDigestFraming(msg~) => "invalid digest framing: " + msg
    UnregisteredTool(lane~, tool~) =>
      "unregistered tool '" + tool + "' in lane '" + lane + "'"
    UnauthorizedOverride(lane~, tool~, detail~) =>
      "unauthorized override for '" +
      tool +
      "' in lane '" +
      lane +
      "': " +
      detail
    CrossLaneLeakage(requested_lane~, recorded_lane~, tool~) =>
      "cross-lane leakage for '" +
      tool +
      "': lane '" +
      requested_lane +
      "' cannot use override recorded for '" +
      recorded_lane +
      "'"
    LaneBindingMismatch(lane~, path~, expected_sha256~, actual_sha256~) =>
      "lane binding mismatch for '" +
      lane +
      "' (" +
      path +
      "): expected " +
      expected_sha256 +
      ", actual " +
      actual_sha256
    UnknownLaneLock(lane~, path~) =>
      "unknown lane lock '" + lane + "' at " + path
    DuplicateLockPath(path~) => "duplicate lock path: " + path
    DuplicateToolPin(tool~) => "duplicate tool pin: " + tool
    InvalidPinFormat(tool~, arch~, value~) =>
      "invalid pin format for '" + tool + "' (" + arch + "): " + value
    NeedsRunRejected(tool~, arch~) =>
      "NEEDS-RUN rejected for '" + tool + "' (" + arch + ")"
    BinaryHashMismatch(tool~, arch~, expected_sha256~, actual_sha256~) =>
      "binary hash mismatch for '" +
      tool +
      "' (" +
      arch +
      "): expected " +
      expected_sha256 +
      ", actual " +
      actual_sha256
    BinaryMissing(tool~, path~) => "binary missing for '" + tool + "': " + path
    UnpinnedInstall(context~, tool~, detail~) =>
      "unpinned install in " + context + " for '" + tool + "': " + detail
    PreludePinMismatch(expected_sha256~, actual_sha256~) =>
      "prelude pin mismatch: expected " +
      expected_sha256 +
      ", actual " +
      actual_sha256
    PreludeMissing(path~) => "prelude missing: " + path
    ReaderConformanceRejected(tool~, detail~) =>
      "reader conformance rejected for '" + tool + "': " + detail
    IoFailure(path~, detail~) => "I/O failure at " + path + ": " + detail
  }
}

///|
/// Normalize path separators (`\` -> `/`), collapse redundant `.` and empty
/// segments, and resolve inner `a/..` segments without touching the filesystem.
pub fn normalize_lock_path_string(raw : String) -> String {
  let trimmed = raw.trim().to_owned().replace_all(old="\\", new="/")
  if trimmed.is_empty() {
    return ""
  }
  let is_abs = trimmed.has_prefix("/")
  let stack : Array[String] = []
  for part_v in trimmed.split("/") {
    let seg = part_v.to_owned()
    if seg.is_empty() || seg == "." {
      continue
    }
    if seg == ".." {
      if !stack.is_empty() && stack[stack.length() - 1] != ".." {
        ignore(stack.pop())
      } else if !is_abs {
        stack.push("..")
      }
    } else {
      stack.push(seg)
    }
  }
  if stack.is_empty() {
    return if is_abs { "/" } else { "" }
  }
  let buf = StringBuilder()
  if is_abs {
    buf.write_char('/')
  }
  for i = 0; i < stack.length(); i = i + 1 {
    if i > 0 {
      buf.write_char('/')
    }
    buf.write_string(stack[i])
  }
  buf.to_string()
}

///|
fn split_lock_dir_and_base(norm : String) -> (String, String) {
  if norm.is_empty() || norm == "/" {
    return (norm, "")
  }
  let is_abs = norm.has_prefix("/")
  let segs : Array[String] = []
  for part_v in norm.split("/") {
    let seg = part_v.to_owned()
    if !seg.is_empty() {
      segs.push(seg)
    }
  }
  if segs.is_empty() {
    return (if is_abs { "/" } else { "" }, "")
  }
  let base = segs[segs.length() - 1]
  if segs.length() == 1 {
    return (if is_abs { "/" } else { "" }, base)
  }
  let buf = StringBuilder()
  if is_abs {
    buf.write_char('/')
  }
  for i = 0; i < segs.length() - 1; i = i + 1 {
    if i > 0 {
      buf.write_char('/')
    }
    buf.write_string(segs[i])
  }
  (buf.to_string(), base)
}

///|
fn strip_lock_dir_prefix(norm_path : String, norm_dir : String) -> String? {
  if norm_path.is_empty() {
    return None
  }
  if norm_dir.is_empty() {
    if !norm_path.has_prefix("/") &&
      norm_path != ".." &&
      !norm_path.has_prefix("../") {
      return Some(norm_path)
    }
    return None
  }
  let prefix = if norm_dir == "/" { "/" } else { norm_dir + "/" }
  match norm_path.strip_prefix(prefix) {
    Some(rest_v) => {
      let rest = rest_v.to_owned()
      if !rest.is_empty() && rest != ".." && !rest.has_prefix("../") {
        Some(rest)
      } else {
        None
      }
    }
    None => None
  }
}

///|
/// Q05-01 (SF90-06): Derive canonical repository-relative lock names for the
/// core lock and each active lane lock, completely independent of any absolute
/// scratch directory prefix:
/// - Core lock name is anchored at its parent directory (its canonical basename,
///   e.g. `"toolchain.lock"`).
/// - Each lane lock inside the core lock's parent directory (or `repo_root` if
///   provided) receives its canonical relative path (e.g. `"lanes/<name>.lock"`).
pub fn canonical_core_and_lane_paths(
  core_path : String,
  lane_paths : Array[String],
  repo_root? : String = "",
) -> (String, Array[String]) {
  let norm_core = normalize_lock_path_string(core_path)
  let norm_root = normalize_lock_path_string(repo_root)
  let (core_dir, core_base) = split_lock_dir_and_base(norm_core)
  let canon_core = if !core_base.is_empty() { core_base } else { norm_core }
  let canon_lanes : Array[String] = []
  for lp in lane_paths {
    let norm_lp = normalize_lock_path_string(lp)
    let rel = match strip_lock_dir_prefix(norm_lp, core_dir) {
      Some(r) => r
      None =>
        if !norm_root.is_empty() {
          match strip_lock_dir_prefix(norm_lp, norm_root) {
            Some(r) => r
            None =>
              if !norm_lp.has_prefix("/") &&
                norm_lp != ".." &&
                !norm_lp.has_prefix("../") {
                norm_lp
              } else {
                let (_, b) = split_lock_dir_and_base(norm_lp)
                if !b.is_empty() { b } else { norm_lp }
              }
          }
        } else if !norm_lp.has_prefix("/") &&
          norm_lp != ".." &&
          !norm_lp.has_prefix("../") {
          norm_lp
        } else {
          let (_, b) = split_lock_dir_and_base(norm_lp)
          if !b.is_empty() { b } else { norm_lp }
        }
    }
    canon_lanes.push(rel)
  }
  (canon_core, canon_lanes)
}

///|
/// Read and parse a core lock + active lane locks from disk using canonical
/// repository-relative lock names (SF90-06).
fn load_parsed_lock_set(
  core_path : String,
  lane_paths : Array[String],
  repo_root~ : String,
) -> (CoreLockRegistry, Array[LaneLockFile]) raise LockModelError {
  if core_path.trim().to_owned().is_empty() {
    raise IoFailure(path=core_path, detail="empty core lock path")
  }
  let core_text = @fs.read_file_to_string(core_path) catch {
    @fs.IOError(msg) => raise IoFailure(path=core_path, detail=msg)
  }
  let (canon_core, canon_lanes) = canonical_core_and_lane_paths(
    core_path,
    lane_paths,
    repo_root~,
  )
  let core = parse_core_lock_toml(canon_core, core_text)
  let lanes : Array[LaneLockFile] = []
  for i = 0; i < lane_paths.length(); i = i + 1 {
    let lp = lane_paths[i]
    let ltext = @fs.read_file_to_string(lp) catch {
      @fs.IOError(msg) => raise IoFailure(path=lp, detail=msg)
    }
    lanes.push(parse_lane_lock_toml(canon_lanes[i], ltext))
  }
  (core, lanes)
}

///|
/// Q05-01..Q05-03 + Q03-03 (SF90-06): Shared lock-set loader and full resolver
/// for `doctor`, `exec`, `verify-m0`, and backend invocation gates.
pub fn load_and_resolve_lock_set(
  core_path : String,
  lane_paths : Array[String],
  target_lane? : String,
  repo_root? : String = "",
  reader_conformance? : Array[ReaderConformanceRecord] = [],
  declared_readers? : Array[String] = [],
  published_corpus_bytes? : Bytes,
) -> ResolvedLock raise LockModelError {
  let (core, lanes) = load_parsed_lock_set(core_path, lane_paths, repo_root~)
  resolve_core_and_lane_locks(
    core,
    lanes,
    target_lane?,
    reader_conformance~,
    declared_readers~,
    published_corpus_bytes?,
  )
}

///|
/// Q05-01..Q05-03 (SF90-06): Shared lock-set loader and canonical `ToolchainDigest`
/// verifier for `lock-digest`, `mars1` (`t08`, `t10`, `q11`, `q14`, `q16`), and
/// `coordinator` CLI consumers.
pub fn load_and_compute_lock_set_digest(
  core_path : String,
  lane_paths : Array[String],
  target_lane? : String,
  repo_root? : String = "",
) -> LockSetDigestResult raise LockModelError {
  let (core, lanes) = load_parsed_lock_set(core_path, lane_paths, repo_root~)
  resolve_lock_set_digest(core, lanes, target_lane?)
}
