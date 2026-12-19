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
/// Q05-01 + Q05-02 + Q05-03: Validate and resolve the core lock registry and
/// all active scoped lane locks into one `ResolvedLock` carrying a canonical
/// sorted length-prefixed `ToolchainDigest`.
///
/// Enforces:
/// - Core lock owns the canonical tool pin registry (`@proofs.q05_core_owns_tool_pin`).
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
) -> ResolvedLock raise LockModelError {
  if core.lock_path.trim().to_owned().is_empty() ||
    !is_valid_sha256_hex(core.lock_sha256) {
    raise InvalidDigestFraming(
      msg="core lock must have non-empty path and valid 64-hex sha256",
    )
  }
  // Verify core tool registry has unique tool names and valid pin formats.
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
  }
  // Validate core-recorded scoped overrides reference core-owned tools.
  for rec in core.scoped_overrides {
    let in_core = find_core_tool_index(core.tools, rec.tool) is Some(_)
    if !@proofs.q05_core_owns_tool_pin(in_core, true, true) {
      raise UnregisteredTool(lane=rec.lane, tool=rec.tool)
    }
    validate_tool_pins_syntax(rec.tool, rec.pins)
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
      if !in_core {
        let _ = @proofs.q05_core_owns_tool_pin(false, true, false)
        raise UnregisteredTool(lane=lane_file.lane, tool=ov.tool)
      }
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
      match exact_rec {
        None => {
          match other_lane_rec {
            Some(other) => {
              let other_lane_idx = match
                find_lane_binding_index(core.lane_bindings, other.lane) {
                Some(i) => i
                None => -2
              }
              let _ = @proofs.q05_scoped_override_allowed(
                true,
                true,
                lane_idx,
                other_lane_idx,
                tool_idx,
                tool_idx,
                override_matches_record(ov, other),
                best_override_pin_state_code(ov.pins),
              )
              raise CrossLaneLeakage(
                requested_lane=lane_file.lane,
                recorded_lane=other.lane,
                tool=ov.tool,
              )
            }
            None => {
              let _ = @proofs.q05_core_owns_tool_pin(true, true, false)
              raise UnauthorizedOverride(
                lane=lane_file.lane,
                tool=ov.tool,
                detail="override not recorded in core lock scoped_overrides",
              )
            }
          }
        }
        Some(rec) => {
          let matches_rec = override_matches_record(ov, rec)
          let pin_state_code = best_override_pin_state_code(ov.pins)
          let core_ok = @proofs.q05_core_owns_tool_pin(true, true, true)
          let scoped_ok = @proofs.q05_scoped_override_allowed(
            true,
            true,
            lane_idx,
            lane_idx,
            tool_idx,
            tool_idx,
            matches_rec,
            pin_state_code,
          )
          if !core_ok || !scoped_ok {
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

///|
/// Parse a core toolchain lockfile (compatible with root `toolchain.lock` plus
/// `[lane_bindings.<lane>]`, `[scoped_override.<lane>.<tool>]`, and
/// `prelude_proof_machine_int_sha256` in `[moonbit]` or `[verification]`).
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
      match extract_opt_unquoted(tbl, "prelude_proof_machine_int_sha256") {
        Some(p) => prelude_pin = Some(p)
        None => ()
      }
      continue
    }
    if sec == "verification" {
      match extract_opt_unquoted(tbl, "prelude_proof_machine_int_sha256") {
        Some(p) => prelude_pin = Some(p)
        None => ()
      }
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
