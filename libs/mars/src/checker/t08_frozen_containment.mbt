///|
/// Silverfire v1.0.0 T08 Frozen Builds, Digest-Bound TrustCatalog Validation,
/// Per-Row-Case Discharge Coverage, and `moon prove` Bool-Lowering Containment
/// (`Q14-12`..`Q14-15`, `Q14-19`..`Q14-22`, `Q14-28`..`Q14-29`).
///
/// Every admission and classification decision delegates directly to the
/// dual-prelude `moon prove` kernel (`hoskinson/agentic_mars/src/checker/proofs`),
/// and every kernel return value directly governs the outcome (WD-SF-007/008).

///|
pub const FROZEN_BUILD_BACKEND_NAME : String = "moon-frozen-build"

///|
pub const MOON_PROVE_BOOL_LOWERING_REASON : String = "moon-prove-bool-lowering"

///|
pub const MOON_PROVE_EMPTY_EXIT_REASON : String = "moon-prove-empty-exit"

///|
/// Convert an `EvidenceVerdict` into its canonical 0..9 kernel code.
pub fn evidence_verdict_to_code(v : EvidenceVerdict) -> Int {
  match v {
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
/// Convert a canonical 0..9 kernel code back into an `EvidenceVerdict`.
pub fn evidence_verdict_from_code(c : Int) -> EvidenceVerdict {
  match c {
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
fn t08_sha256_utf8_hex(s : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(s)))
}

///|
fn t08_is_valid_toolchain_digest(s : String) -> Bool {
  let trimmed = s.trim().to_owned()
  if trimmed == "" || trimmed == Q04_NEEDS_RUN_STATUS {
    return false
  }
  if trimmed.has_prefix("tc:sha256:") {
    let hex_part = trimmed[10:].to_owned()
    dp_is_lower_hex_64(hex_part)
  } else {
    dp_is_lower_hex_64(trimmed)
  }
}

///|
fn t08_is_valid_tree_oid(s : String) -> Bool {
  let trimmed = s.trim().to_owned()
  let n = trimmed.length()
  if n != 40 && n != 64 {
    return false
  }
  let mut all_zero = true
  for i = 0; i < n; i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_low_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_low_hex {
      return false
    }
    if cu != 0x30 {
      all_zero = false
    }
  }
  !all_zero
}

///|
fn t08_len_prefix(sb : StringBuilder, field : String) -> Unit {
  let utf8_len = @utf8.encode(field).length()
  sb.write_string(utf8_len.to_string())
  sb.write_char(':')
  sb.write_string(field)
  sb.write_char('\n')
}

///|
fn t08_json_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
pub const CANONICAL_SILVERFIRE_MT_DIR : String = "libs/silverfire_mt"

///|
pub const CANONICAL_SILVERFIRE_MT_MOD : String = "hoskinson/silverfire_mt"

///|
pub const CANONICAL_SILVERFIRE_MT_WEB_DIR : String = "libs/silverfire_mt_web"

///|
pub const CANONICAL_SILVERFIRE_MT_WEB_MOD : String = "hoskinson/silverfire_mt_web"

///|
fn t08_normalize_rel_dir(raw : String) -> String {
  let mut s = raw.trim().to_owned()
  while s.has_prefix("./") {
    s = s[2:].to_owned()
  }
  while s.length() > 1 && s.has_suffix("/") {
    s = s[:s.length() - 1].to_owned()
  }
  s
}

///|
fn t08_has_conflicting_mt_identity(r : FrozenBuildReceipt) -> Bool {
  let dir = t08_normalize_rel_dir(r.package_dir)
  let pkg = r.package_name.trim().to_owned()
  if pkg == CANONICAL_SILVERFIRE_MT_MOD && dir != CANONICAL_SILVERFIRE_MT_DIR {
    return true
  }
  if dir == CANONICAL_SILVERFIRE_MT_DIR && pkg != CANONICAL_SILVERFIRE_MT_MOD {
    return true
  }
  if pkg == CANONICAL_SILVERFIRE_MT_WEB_MOD &&
     dir != CANONICAL_SILVERFIRE_MT_WEB_DIR {
    return true
  }
  if dir == CANONICAL_SILVERFIRE_MT_WEB_DIR &&
     pkg != CANONICAL_SILVERFIRE_MT_WEB_MOD {
    return true
  }
  false
}

///|
fn t08_receipt_matches_canonical_pair(
  r : FrozenBuildReceipt,
  expected_dir : String,
  expected_mod : String,
) -> Bool {
  let dir = t08_normalize_rel_dir(r.package_dir)
  let pkg = r.package_name.trim().to_owned()
  dir == expected_dir && pkg == expected_mod
}

///|
fn t08_receipt_matches_package(
  r : FrozenBuildReceipt,
  target_pkg : String,
) -> Bool {
  let t = target_pkg.trim().to_owned()
  if t == "" || t08_has_conflicting_mt_identity(r) {
    return false
  }
  let t_dir = t08_normalize_rel_dir(t)
  if t == "silverfire_mt" ||
     t == CANONICAL_SILVERFIRE_MT_MOD ||
     t_dir == CANONICAL_SILVERFIRE_MT_DIR {
    return t08_receipt_matches_canonical_pair(
      r, CANONICAL_SILVERFIRE_MT_DIR, CANONICAL_SILVERFIRE_MT_MOD,
    )
  }
  if t == "silverfire_mt_web" ||
     t == CANONICAL_SILVERFIRE_MT_WEB_MOD ||
     t_dir == CANONICAL_SILVERFIRE_MT_WEB_DIR {
    return t08_receipt_matches_canonical_pair(
      r, CANONICAL_SILVERFIRE_MT_WEB_DIR, CANONICAL_SILVERFIRE_MT_WEB_MOD,
    )
  }
  r.package_name.trim().to_owned() == t ||
  t08_normalize_rel_dir(r.package_dir) == t_dir
}

///|
/// Extract the pinned `moon` binary SHA-256 for `arch` (`linux_x86_64` or
/// `linux_aarch64`) from a `toolchain.lock` TOML document (`W2-10`).
/// Fails closed if the key is absent, empty, `NEEDS-RUN`, or not 64 lower-hex chars.
pub fn parse_pinned_moon_binary_sha256(
  lock_toml : String,
  arch? : String = "linux_x86_64",
) -> Result[String, String] {
  let key_moonbit = "moon_binary_sha256_" + arch
  let key_moon_sec = "binary_sha256_" + arch
  let mut section = ""
  for raw_line in lock_toml.split("\n") {
    let mut line = raw_line.to_owned().trim().to_owned()
    if line.has_suffix("\r") {
      line = line[:line.length() - 1].to_owned().trim().to_owned()
    }
    if line == "" || line.has_prefix("#") {
      continue
    }
    if line.has_prefix("[") && line.has_suffix("]") && line.length() >= 2 {
      section = line[1:line.length() - 1].to_owned().trim().to_owned()
      continue
    }
    let eq = q12_find_substr(line, "=")
    if eq <= 0 {
      continue
    }
    let k = line[:eq].to_owned().trim().to_owned()
    let mut v = line[eq + 1:].to_owned().trim().to_owned()
    if v.has_prefix("\"") {
      let rest = v[1:].to_owned()
      let q2 = q12_find_substr(rest, "\"")
      if q2 >= 0 {
        v = rest[:q2].to_owned().trim().to_owned()
      }
    }
    if (section == "moonbit" && k == key_moonbit) ||
       (section == "moon" && k == key_moon_sec) {
      if v == "" || v == "NEEDS-RUN" || !dp_is_lower_hex_64(v) {
        return Err(
          "W2-10: unpinned or invalid moon binary SHA-256 '" +
          v +
          "' for " +
          arch +
          " in toolchain.lock",
        )
      }
      return Ok(v)
    }
  }
  Err(
    "W2-10: toolchain.lock is missing required pinned [moonbit]." +
    key_moonbit +
    " (unpinned moon executable rejected fail-closed)",
  )
}

///|
/// Extract the pinned `[moonbit].moon` version string from `toolchain.lock`, if present.
pub fn parse_pinned_moon_version(lock_toml : String) -> String {
  let mut section = ""
  for raw_line in lock_toml.split("\n") {
    let mut line = raw_line.to_owned().trim().to_owned()
    if line.has_suffix("\r") {
      line = line[:line.length() - 1].to_owned().trim().to_owned()
    }
    if line == "" || line.has_prefix("#") {
      continue
    }
    if line.has_prefix("[") && line.has_suffix("]") && line.length() >= 2 {
      section = line[1:line.length() - 1].to_owned().trim().to_owned()
      continue
    }
    let eq = q12_find_substr(line, "=")
    if eq <= 0 {
      continue
    }
    let k = line[:eq].to_owned().trim().to_owned()
    let mut v = line[eq + 1:].to_owned().trim().to_owned()
    if v.has_prefix("\"") {
      let rest = v[1:].to_owned()
      let q2 = q12_find_substr(rest, "\"")
      if q2 >= 0 {
        v = rest[:q2].to_owned().trim().to_owned()
      }
    }
    if section == "moonbit" && k == "moon" {
      return v
    }
  }
  ""
}

///|
fn t08_is_silverfire_mt_ident(s : String) -> Bool {
  let t = s.trim().to_owned()
  let d = t08_normalize_rel_dir(t)
  t == "silverfire_mt" ||
  t == CANONICAL_SILVERFIRE_MT_MOD ||
  d == CANONICAL_SILVERFIRE_MT_DIR
}

///|
fn t08_is_silverfire_mt_web_ident(s : String) -> Bool {
  let t = s.trim().to_owned()
  let d = t08_normalize_rel_dir(t)
  t == "silverfire_mt_web" ||
  t == CANONICAL_SILVERFIRE_MT_WEB_MOD ||
  d == CANONICAL_SILVERFIRE_MT_WEB_DIR
}

///|
/// Authoritative expected build target set for each shipped Silverfire package (`W2-10`).
/// Every target in this list MUST be built with `moon build --frozen` for full
/// package credit in frozen-build and freeze-gate verification.
pub fn expected_frozen_build_targets(
  package_name : String,
  package_dir : String,
) -> Array[String] {
  if t08_is_silverfire_mt_ident(package_name) ||
    t08_is_silverfire_mt_ident(package_dir) {
    [".", "cmd/selune_mcw", "cmd/sfmt_bench"]
  } else if t08_is_silverfire_mt_web_ident(package_name) ||
    t08_is_silverfire_mt_web_ident(package_dir) {
    [".", "js_export", "wasm_export"]
  } else if package_name == "hoskinson/silverfire_ct" ||
    package_dir == "libs/silverfire_ct" {
    [".", "cmd", "native_runner"]
  } else if package_name == "hoskinson/silverfire_cat" ||
    package_dir == "libs/silverfire_cat" {
    [".", "js_export"]
  } else {
    ["."]
  }
}

///|
fn t08_normalize_build_target(raw : String) -> String {
  let mut s = raw.trim().to_owned()
  while s.has_prefix("./") {
    s = s[2:].to_owned()
  }
  while s.length() > 1 && s.has_suffix("/") {
    s = s[:s.length() - 1].to_owned()
  }
  if s == "" { "." } else { s }
}

///|
fn t08_argv_is_valid_moon_frozen_build(argv : Array[String]) -> (Bool, Bool) {
  let invokes_moon = argv.length() >= 3 &&
    (argv[0] == "moon" || argv[0].has_suffix("/moon"))
  let is_build_subcmd = invokes_moon && argv[1] == "build"
  let mut has_frozen_arg = false
  for arg in argv {
    if arg == "--frozen" {
      has_frozen_arg = true
    }
  }
  (is_build_subcmd, has_frozen_arg)
}

///|
fn t08_argv_target_backend(argv : Array[String]) -> String {
  let mut i = 2
  while i < argv.length() {
    if argv[i] == "--target" && i + 1 < argv.length() {
      return argv[i + 1].trim().to_owned()
    }
    if argv[i].has_prefix("--target=") {
      return argv[i][9:].to_owned().trim().to_owned()
    }
    i = i + 1
  }
  ""
}

///|
fn t08_extract_targets_from_argv(argv : Array[String]) -> Array[String] {
  let out : Array[String] = []
  let mut i = 2
  while i < argv.length() {
    let a = argv[i]
    if (
      a == "--target" ||
      a == "--target-dir" ||
      a == "-C" ||
      a == "--directory" ||
      a == "--manifest-path" ||
      a == "--output" ||
      a == "-o" ||
      a == "-j" ||
      a == "--jobs" ||
      a == "--profile"
    ) && i + 1 < argv.length() {
      i = i + 2
    } else if a.has_prefix("-") {
      i = i + 1
    } else {
      let norm = t08_normalize_build_target(a)
      if !out.contains(norm) {
        out.push(norm)
      }
      i = i + 1
    }
  }
  out
}

///|
fn t08_extract_targets_from_all_argvs(
  primary : Array[String],
  extras : Array[Array[String]],
) -> Array[String] {
  let out : Array[String] = []
  for t in t08_extract_targets_from_argv(primary) {
    if !out.contains(t) {
      out.push(t)
    }
  }
  for ex in extras {
    for t in t08_extract_targets_from_argv(ex) {
      if !out.contains(t) {
        out.push(t)
      }
    }
  }
  out.sort()
  out
}

///|
/// Verified `--frozen` build Receipt envelope (`silverfire-evidence/2`, `Q14-12`..`Q14-15`).
#derive(Eq, @debug.Debug)
pub(all) struct FrozenBuildReceipt {
  schema : String
  receipt_kind : String
  backend : String
  package_name : String
  package_dir : String
  tree_sha : String
  toolchain_digest : String
  moon_version : String
  moon_binary_sha256 : String
  command_argv : Array[String]
  extra_command_argvs : Array[Array[String]]
  built_targets : Array[String]
  lock_sha256_before : String
  lock_sha256_after : String
  network_fetches : Int
  exit_code : Int
  verdict : EvidenceVerdict
  receipt_sha256 : String
}

///|
/// Compute canonical length-prefixed SHA-256 over every payload field of a
/// `FrozenBuildReceipt` (excluding `receipt_sha256` itself).
pub fn compute_frozen_build_receipt_sha256(r : FrozenBuildReceipt) -> String {
  let sb = StringBuilder(capacity=512)
  t08_len_prefix(sb, "silverfire-frozen-build-receipt-v2")
  t08_len_prefix(sb, r.schema)
  t08_len_prefix(sb, r.receipt_kind)
  t08_len_prefix(sb, r.backend)
  t08_len_prefix(sb, r.package_name)
  t08_len_prefix(sb, r.package_dir)
  t08_len_prefix(sb, r.tree_sha)
  t08_len_prefix(sb, r.toolchain_digest)
  t08_len_prefix(sb, r.moon_version)
  t08_len_prefix(sb, r.moon_binary_sha256)
  t08_len_prefix(sb, r.command_argv.length().to_string())
  for arg in r.command_argv {
    t08_len_prefix(sb, arg)
  }
  t08_len_prefix(sb, r.extra_command_argvs.length().to_string())
  for argv in r.extra_command_argvs {
    t08_len_prefix(sb, argv.length().to_string())
    for arg in argv {
      t08_len_prefix(sb, arg)
    }
  }
  t08_len_prefix(sb, r.built_targets.length().to_string())
  for bt in r.built_targets {
    t08_len_prefix(sb, bt)
  }
  t08_len_prefix(sb, r.lock_sha256_before)
  t08_len_prefix(sb, r.lock_sha256_after)
  t08_len_prefix(sb, r.network_fetches.to_string())
  t08_len_prefix(sb, r.exit_code.to_string())
  t08_len_prefix(sb, r.verdict.to_wire_string())
  t08_sha256_utf8_hex(sb.to_string())
}

///|
/// Construct a `FrozenBuildReceipt` with its canonical `receipt_sha256` populated.
pub fn make_frozen_build_receipt(
  package_name : String,
  package_dir : String,
  tree_sha : String,
  toolchain_digest : String,
  moon_version : String,
  command_argv : Array[String],
  lock_sha256_before : String,
  lock_sha256_after : String,
  network_fetches : Int,
  exit_code : Int,
  verdict : EvidenceVerdict,
  moon_binary_sha256? : String = "",
  built_targets? : Array[String] = [],
  extra_command_argvs? : Array[Array[String]] = [],
) -> FrozenBuildReceipt {
  let resolved_targets = if built_targets.is_empty() {
    t08_extract_targets_from_all_argvs(command_argv, extra_command_argvs)
  } else {
    let norm : Array[String] = []
    for bt in built_targets {
      let n = t08_normalize_build_target(bt)
      if !norm.contains(n) {
        norm.push(n)
      }
    }
    norm.sort()
    norm
  }
  let base : FrozenBuildReceipt = {
    schema: Q04_EVIDENCE_SCHEMA_V2,
    receipt_kind: "evidence",
    backend: FROZEN_BUILD_BACKEND_NAME,
    package_name,
    package_dir,
    tree_sha,
    toolchain_digest,
    moon_version,
    moon_binary_sha256,
    command_argv,
    extra_command_argvs,
    built_targets: resolved_targets,
    lock_sha256_before,
    lock_sha256_after,
    network_fetches,
    exit_code,
    verdict,
    receipt_sha256: "",
  }
  { ..base, receipt_sha256: compute_frozen_build_receipt_sha256(base) }
}

///|
/// Serialize a `FrozenBuildReceipt` to canonical JSON (`silverfire-evidence/2`).
pub fn encode_frozen_build_receipt_json(r : FrozenBuildReceipt) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"schema\":")
  sb.write_string(t08_json_escape(r.schema))
  sb.write_string(",\"receipt_kind\":")
  sb.write_string(t08_json_escape(r.receipt_kind))
  sb.write_string(",\"backend\":")
  sb.write_string(t08_json_escape(r.backend))
  sb.write_string(",\"package_name\":")
  sb.write_string(t08_json_escape(r.package_name))
  sb.write_string(",\"package_dir\":")
  sb.write_string(t08_json_escape(r.package_dir))
  sb.write_string(",\"tree_sha\":")
  sb.write_string(t08_json_escape(r.tree_sha))
  sb.write_string(",\"toolchain_digest\":")
  sb.write_string(t08_json_escape(r.toolchain_digest))
  sb.write_string(",\"moon_version\":")
  sb.write_string(t08_json_escape(r.moon_version))
  sb.write_string(",\"moon_binary_sha256\":")
  sb.write_string(t08_json_escape(r.moon_binary_sha256))
  sb.write_string(",\"command_argv\":[")
  for i = 0; i < r.command_argv.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(r.command_argv[i]))
  }
  sb.write_string("],\"extra_command_argvs\":[")
  for i = 0; i < r.extra_command_argvs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_char('[')
    let argv = r.extra_command_argvs[i]
    for j = 0; j < argv.length(); j = j + 1 {
      if j > 0 {
        sb.write_char(',')
      }
      sb.write_string(t08_json_escape(argv[j]))
    }
    sb.write_char(']')
  }
  sb.write_string("],\"built_targets\":[")
  for i = 0; i < r.built_targets.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(r.built_targets[i]))
  }
  sb.write_string("],\"lock_sha256_before\":")
  sb.write_string(t08_json_escape(r.lock_sha256_before))
  sb.write_string(",\"lock_sha256_after\":")
  sb.write_string(t08_json_escape(r.lock_sha256_after))
  sb.write_string(",\"network_fetches\":")
  sb.write_string(r.network_fetches.to_string())
  sb.write_string(",\"exit_code\":")
  sb.write_string(r.exit_code.to_string())
  sb.write_string(",\"verdict\":")
  sb.write_string(t08_json_escape(r.verdict.to_wire_string()))
  sb.write_string(",\"receipt_sha256\":")
  sb.write_string(t08_json_escape(r.receipt_sha256))
  sb.write_char('}')
  sb.to_string()
}

///|
fn t08_req_json_str(
  m : Map[String, Json],
  key : String,
) -> Result[String, String] {
  match m.get(key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err("frozen build receipt field '" + key + "' must be a string")
    None => Err("frozen build receipt missing required field '" + key + "'")
  }
}

///|
fn t08_req_json_int(
  m : Map[String, Json],
  key : String,
) -> Result[Int, String] {
  match m.get(key) {
    Some(Number(n, ..)) => Ok(n.to_int())
    Some(_) => Err("frozen build receipt field '" + key + "' must be an integer")
    None => Err("frozen build receipt missing required field '" + key + "'")
  }
}

///|
/// Decode and cryptographically verify a `FrozenBuildReceipt` from JSON bytes.
/// Rejects duplicate keys, unknown verdict words, missing fields, and tampered
/// `receipt_sha256` digests fail-closed.
pub fn decode_frozen_build_receipt_json(
  text : String,
) -> Result[FrozenBuildReceipt, String] {
  let parsed = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => return Err("Q14-12: invalid JSON in frozen build receipt")
  }
  guard parsed is Object(m) else {
    return Err("Q14-12: frozen build receipt root must be a JSON object")
  }
  let schema = match t08_req_json_str(m, "schema") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let receipt_kind = match t08_req_json_str(m, "receipt_kind") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let backend = match t08_req_json_str(m, "backend") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let package_name = match t08_req_json_str(m, "package_name") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let package_dir = match t08_req_json_str(m, "package_dir") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let tree_sha = match t08_req_json_str(m, "tree_sha") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let toolchain_digest = match t08_req_json_str(m, "toolchain_digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let moon_version = match t08_req_json_str(m, "moon_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let moon_binary_sha256 = match t08_req_json_str(m, "moon_binary_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let command_argv : Array[String] = []
  match m.get("command_argv") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) => command_argv.push(s)
          _ =>
            return Err(
              "Q14-12: frozen build receipt command_argv entries must be strings",
            )
        }
      }
    _ => return Err("Q14-12: frozen build receipt missing command_argv array")
  }
  let extra_command_argvs : Array[Array[String]] = []
  match m.get("extra_command_argvs") {
    None => ()
    Some(Array(outer)) =>
      for sub in outer {
        match sub {
          Array(inner) => {
            let one : Array[String] = []
            for item in inner {
              match item {
                String(s) => one.push(s)
                _ =>
                  return Err(
                    "Q14-12: frozen build receipt extra_command_argvs entries must be strings",
                  )
              }
            }
            extra_command_argvs.push(one)
          }
          _ =>
            return Err(
              "Q14-12: frozen build receipt extra_command_argvs must be array of string arrays",
            )
        }
      }
    Some(_) =>
      return Err(
        "Q14-12: frozen build receipt extra_command_argvs must be an array",
      )
  }
  let built_targets : Array[String] = []
  match m.get("built_targets") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) => built_targets.push(s)
          _ =>
            return Err(
              "Q14-12: frozen build receipt built_targets entries must be strings",
            )
        }
      }
    _ => return Err("Q14-12: frozen build receipt missing built_targets array")
  }
  let lock_sha256_before = match t08_req_json_str(m, "lock_sha256_before") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lock_sha256_after = match t08_req_json_str(m, "lock_sha256_after") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let network_fetches = match t08_req_json_int(m, "network_fetches") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let exit_code = match t08_req_json_int(m, "exit_code") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let verdict_raw = match t08_req_json_str(m, "verdict") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let verdict = match parse_evidence_verdict(verdict_raw) {
    Some(v) => v
    None =>
      return Err(
        "Q14-12: frozen build receipt verdict '" +
        verdict_raw +
        "' is outside the 10-word evidence vocabulary",
      )
  }
  let receipt_sha256 = match t08_req_json_str(m, "receipt_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rec : FrozenBuildReceipt = {
    schema,
    receipt_kind,
    backend,
    package_name,
    package_dir,
    tree_sha,
    toolchain_digest,
    moon_version,
    moon_binary_sha256,
    command_argv,
    extra_command_argvs,
    built_targets,
    lock_sha256_before,
    lock_sha256_after,
    network_fetches,
    exit_code,
    verdict,
    receipt_sha256,
  }
  let expected_sha = compute_frozen_build_receipt_sha256(rec)
  if !dp_is_lower_hex_64(rec.receipt_sha256) || rec.receipt_sha256 != expected_sha {
    return Err(
      "Q14-12: frozen build receipt SHA-256 mismatch (claimed='" +
      rec.receipt_sha256 +
      "', computed='" +
      expected_sha +
      "')",
    )
  }
  Ok(rec)
}

///|
/// Per-package evaluation result for a `FrozenBuildReceipt` (`Q14-12`..`Q14-15`).
#derive(Eq, @debug.Debug)
pub(all) struct FrozenBuildReceiptCheck {
  package_name : String
  ok : Bool
  verdict : EvidenceVerdict
  reasons : Array[String]
}

///|
/// Independently validate one `FrozenBuildReceipt` against the pinned
/// `expected_toolchain_digest`, `expected_tree_sha`, and pinned `moon` binary
/// SHA-256 (`Q14-12`..`Q14-15`, `W2-10`).
/// Strictly requires `moon build --frozen` (rejects `check` and `test`), pinned
/// `moon` binary SHA-256, and non-conflicting canonical `(package_dir, package_name)`.
pub fn evaluate_frozen_build_receipt(
  r : FrozenBuildReceipt,
  expected_toolchain_digest : String,
  expected_tree_sha : String,
  expected_moon_binary_sha256? : String = "",
) -> FrozenBuildReceiptCheck {
  let reasons : Array[String] = []
  let mut envelope_ok = true
  if r.schema != Q04_EVIDENCE_SCHEMA_V2 {
    envelope_ok = false
    reasons.push(
      "Q14-12: invalid receipt schema '" +
      r.schema +
      "' (expected '" +
      Q04_EVIDENCE_SCHEMA_V2 +
      "')",
    )
  }
  if r.receipt_kind != "evidence" {
    envelope_ok = false
    reasons.push(
      "Q14-12: frozen build receipt must have receipt_kind='evidence' (got '" +
      r.receipt_kind +
      "')",
    )
  }
  if r.backend != FROZEN_BUILD_BACKEND_NAME {
    envelope_ok = false
    reasons.push(
      "Q14-12: unexpected backend '" +
      r.backend +
      "' (expected '" +
      FROZEN_BUILD_BACKEND_NAME +
      "')",
    )
  }
  if dp_is_blank(r.package_name) || dp_is_blank(r.package_dir) {
    envelope_ok = false
    reasons.push("Q14-12: package_name and package_dir must be non-empty")
  }
  let identity_consistent = !t08_has_conflicting_mt_identity(r)
  if !identity_consistent {
    reasons.push(
      "W2-10: conflicting canonical identity in receipt (package_name='" +
      r.package_name +
      "', package_dir='" +
      r.package_dir +
      "')",
    )
  }
  let computed_sha = compute_frozen_build_receipt_sha256(r)
  if !dp_is_lower_hex_64(r.receipt_sha256) || r.receipt_sha256 != computed_sha {
    envelope_ok = false
    reasons.push(
      "Q14-12: receipt_sha256 mismatch for '" +
      r.package_name +
      "' (tampered or unsealed receipt bytes)",
    )
  }
  let moon_binary_pinned = dp_is_lower_hex_64(r.moon_binary_sha256) &&
    (expected_moon_binary_sha256 == "" ||
    (dp_is_lower_hex_64(expected_moon_binary_sha256) &&
    r.moon_binary_sha256 == expected_moon_binary_sha256))
  if !moon_binary_pinned {
    reasons.push(
      "W2-10: package '" +
      r.package_name +
      "' moon executable SHA-256 '" +
      r.moon_binary_sha256 +
      "' is unpinned or does not match toolchain.lock pin '" +
      expected_moon_binary_sha256 +
      "'",
    )
  }
  let (primary_is_build, primary_has_frozen) = t08_argv_is_valid_moon_frozen_build(
    r.command_argv,
  )
  let mut is_build_subcmd = primary_is_build
  let mut has_frozen_arg = primary_has_frozen
  for ex_argv in r.extra_command_argvs {
    let (ex_build, ex_frozen) = t08_argv_is_valid_moon_frozen_build(ex_argv)
    if !ex_build {
      is_build_subcmd = false
    }
    if !ex_frozen {
      has_frozen_arg = false
    }
  }
  if !is_build_subcmd {
    let actual_sub = if r.command_argv.length() >= 2 {
      r.command_argv[1]
    } else {
      "<missing>"
    }
    reasons.push(
      "W2-10: package '" +
      r.package_name +
      "' command_argv must execute actual `moon build --frozen` (got subcommand '" +
      actual_sub +
      "'; `check`/`test` receipts are rejected)",
    )
  }
  if !has_frozen_arg {
    reasons.push(
      "Q14-12: package '" +
      r.package_name +
      "' omitted mandatory --frozen flag in build command",
    )
  }
  // W2-10: Require EVERY expected target for this shipped package to be built with `moon build --frozen`
  // and recorded truthfully in BOTH command_argv(s) and built_targets!
  let extracted_targets = t08_extract_targets_from_all_argvs(
    r.command_argv,
    r.extra_command_argvs,
  )
  let norm_declared : Array[String] = []
  for bt in r.built_targets {
    let n = t08_normalize_build_target(bt)
    if !norm_declared.contains(n) {
      norm_declared.push(n)
    }
  }
  let mut targets_complete = !norm_declared.is_empty() && !extracted_targets.is_empty()
  for bt in norm_declared {
    if !extracted_targets.contains(bt) {
      targets_complete = false
      reasons.push(
        "W2-10[built-target-not-in-command]: package '" +
        r.package_name +
        "' claims built target '" +
        bt +
        "' not present in executed moon build --frozen argv",
      )
    }
  }
  let required_targets = expected_frozen_build_targets(
    r.package_name,
    r.package_dir,
  )
  for req_t in required_targets {
    if !norm_declared.contains(req_t) || !extracted_targets.contains(req_t) {
      targets_complete = false
      reasons.push(
        "W2-10[missing-required-build-target]: package '" +
        r.package_name +
        "' omitted required build target '" +
        req_t +
        "'",
      )
    }
  }
  // For silverfire_mt_web, also verify js_export was built with --target js and wasm_export with --target wasm-gc!
  if t08_is_silverfire_mt_web_ident(r.package_name) ||
    t08_is_silverfire_mt_web_ident(r.package_dir) {
    let all_argvs : Array[Array[String]] = [r.command_argv]
    for ex in r.extra_command_argvs {
      all_argvs.push(ex)
    }
    let mut js_ok = false
    let mut wasm_ok = false
    for av in all_argvs {
      let bk = t08_argv_target_backend(av)
      let ts = t08_extract_targets_from_argv(av)
      if bk == "js" && ts.contains("js_export") {
        js_ok = true
      }
      if bk == "wasm-gc" && ts.contains("wasm_export") {
        wasm_ok = true
      }
    }
    if !js_ok {
      targets_complete = false
      reasons.push(
        "W2-10[missing-required-build-target]: silverfire_mt_web requires --target js build of 'js_export'",
      )
    }
    if !wasm_ok {
      targets_complete = false
      reasons.push(
        "W2-10[missing-required-build-target]: silverfire_mt_web requires --target wasm-gc build of 'wasm_export'",
      )
    }
  }
  if !targets_complete {
    envelope_ok = false
  }
  let lock_digests_valid = dp_is_lower_hex_64(r.lock_sha256_before) &&
    dp_is_lower_hex_64(r.lock_sha256_after)
  let lock_unchanged = lock_digests_valid &&
    r.lock_sha256_before == r.lock_sha256_after
  if !lock_unchanged {
    reasons.push(
      "Q14-12: package '" +
      r.package_name +
      "' mutated lock state or carried invalid lock SHA-256 digests",
    )
  }
  let zero_network = r.network_fetches == 0
  if !zero_network {
    reasons.push(
      "Q14-12: package '" +
      r.package_name +
      "' performed " +
      r.network_fetches.to_string() +
      " network fetch(es) during --frozen build",
    )
  }
  let toolchain_matches = t08_is_valid_toolchain_digest(
      expected_toolchain_digest,
    ) &&
    t08_is_valid_toolchain_digest(r.toolchain_digest) &&
    r.toolchain_digest == expected_toolchain_digest
  if !toolchain_matches {
    reasons.push(
      "Q14-12: package '" +
      r.package_name +
      "' toolchain_digest '" +
      r.toolchain_digest +
      "' does not match pinned '" +
      expected_toolchain_digest +
      "'",
    )
  }
  let tree_matches = t08_is_valid_tree_oid(expected_tree_sha) &&
    t08_is_valid_tree_oid(r.tree_sha) &&
    r.tree_sha == expected_tree_sha
  if !tree_matches {
    reasons.push(
      "Q14-12: package '" +
      r.package_name +
      "' tree_sha '" +
      r.tree_sha +
      "' does not match current tree '" +
      expected_tree_sha +
      "'",
    )
  }
  let exit_ok = r.exit_code == 0
  if !exit_ok {
    reasons.push(
      "Q14-13: package '" +
      r.package_name +
      "' --frozen build exited with non-zero code " +
      r.exit_code.to_string(),
    )
  }
  let verdict_code = evidence_verdict_to_code(r.verdict)
  if r.verdict != Passed {
    reasons.push(
      "Q14-13: package '" +
      r.package_name +
      "' --frozen build reported verdict '" +
      r.verdict.to_wire_string() +
      "' (required 'passed')",
    )
  }
  let base_ok = @proofs.frozen_build_receipt_admissible(
    has_frozen_arg && envelope_ok,
    lock_unchanged,
    zero_network,
    toolchain_matches,
    tree_matches,
    exit_ok,
    verdict_code,
  )
  let ok = @proofs.frozen_build_strict_admissible(
    is_build_subcmd,
    moon_binary_pinned,
    identity_consistent,
    has_frozen_arg && envelope_ok && base_ok,
    lock_unchanged,
    zero_network,
    toolchain_matches,
    tree_matches,
    exit_ok,
    verdict_code,
  )
  {
    package_name: r.package_name,
    ok,
    verdict: if ok { Passed } else { Failed },
    reasons,
  }
}

///|
/// Aggregate release-gate verdict across all shipped packages (`Q14-12`, `Q14-13`).
#derive(Eq, @debug.Debug)
pub(all) struct FrozenBuildGateResult {
  ok : Bool
  verdict : EvidenceVerdict
  checked_packages : Array[String]
  accepted_packages : Array[String]
  rejected_packages : Array[(String, String)]
  missing_packages : Array[String]
  reasons : Array[String]
}

///|
/// Release gate evaluator for `Q14-12` and `Q14-13` (`W2-10`):
/// Requires every shipped package to carry a distinct, verified `moon build --frozen`
/// Receipt with verdict `passed` on the pinned MoonBit executable, pinned toolchain,
/// and current tree, rejecting conflicting identities or reused receipts fail-closed.
pub fn evaluate_release_frozen_builds(
  shipped_packages : Array[String],
  receipts : Array[FrozenBuildReceipt],
  expected_toolchain_digest : String,
  expected_tree_sha : String,
  expected_moon_binary_sha256? : String = "",
) -> FrozenBuildGateResult {
  let checked_packages : Array[String] = []
  let accepted_packages : Array[String] = []
  let rejected_packages : Array[(String, String)] = []
  let missing_packages : Array[String] = []
  let reasons : Array[String] = []
  let used_receipt_shas : Map[String, String] = Map([])
  if shipped_packages.is_empty() {
    reasons.push("Q14-12: shipped package list is empty")
  }
  for r in receipts {
    if t08_has_conflicting_mt_identity(r) {
      let msg = "W2-10: conflicting canonical identity in receipt (package_name='" +
        r.package_name +
        "', package_dir='" +
        r.package_dir +
        "')"
      rejected_packages.push((r.package_name, msg))
      reasons.push(msg)
    }
  }
  for pkg in shipped_packages {
    checked_packages.push(pkg)
    let matched : Array[FrozenBuildReceipt] = []
    for r in receipts {
      if t08_receipt_matches_package(r, pkg) {
        matched.push(r)
      }
    }
    if matched.is_empty() {
      missing_packages.push(pkg)
      reasons.push(
        "Q14-12: missing --frozen build Receipt for shipped package '" + pkg + "'",
      )
    } else if matched.length() > 1 {
      let msg = "Q14-13: duplicate/ambiguous --frozen build Receipts (" +
        matched.length().to_string() +
        ") for shipped package '" +
        pkg +
        "'"
      rejected_packages.push((pkg, msg))
      reasons.push(msg)
    } else {
      let rec = matched[0]
      match used_receipt_shas.get(rec.receipt_sha256) {
        Some(prev_pkg) => {
          let msg = "W2-10: receipt '" +
            rec.receipt_sha256 +
            "' already credited to '" +
            prev_pkg +
            "' and cannot also satisfy '" +
            pkg +
            "'"
          rejected_packages.push((pkg, msg))
          reasons.push(msg)
        }
        None => {
          used_receipt_shas[rec.receipt_sha256] = pkg
          let chk = evaluate_frozen_build_receipt(
            rec,
            expected_toolchain_digest,
            expected_tree_sha,
            expected_moon_binary_sha256~,
          )
          if chk.ok {
            accepted_packages.push(pkg)
          } else {
            let joined = chk.reasons.join("; ")
            rejected_packages.push((pkg, joined))
            for rsn in chk.reasons {
              reasons.push(rsn)
            }
          }
        }
      }
    }
  }
  let ok = @proofs.release_frozen_builds_admissible(
    shipped_packages.length(),
    accepted_packages.length(),
    rejected_packages.length(),
    missing_packages.length(),
  )
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    checked_packages,
    accepted_packages,
    rejected_packages,
    missing_packages,
    reasons,
  }
}

///|
/// Freeze-gate multicore package prerequisites result (`Q14-14`, `Q14-15`).
#derive(Eq, @debug.Debug)
pub(all) struct FreezeGateMtPrereqsResult {
  ok : Bool
  verdict : EvidenceVerdict
  silverfire_mt_verdict : EvidenceVerdict
  silverfire_mt_web_verdict : EvidenceVerdict
  reasons : Array[String]
}

///|
/// Freeze-gate verifier for `Q14-14` (`silverfire_mt`) and `Q14-15` (`silverfire_mt_web`, `W2-10`):
/// Requires TWO distinct, verified `moon build --frozen` Receipts with canonical
/// bound `(package_dir, package_name)` pairs:
/// - `("libs/silverfire_mt", "hoskinson/silverfire_mt")`
/// - `("libs/silverfire_mt_web", "hoskinson/silverfire_mt_web")`
/// Rejects any conflicting identity or single receipt standing in for two builds.
pub fn evaluate_freeze_gate_mt_prereqs(
  receipts : Array[FrozenBuildReceipt],
  expected_toolchain_digest : String,
  expected_tree_sha : String,
  expected_moon_binary_sha256? : String = "",
) -> FreezeGateMtPrereqsResult {
  let reasons : Array[String] = []
  let mut no_identity_conflict = true
  let mt_matches : Array[FrozenBuildReceipt] = []
  let web_matches : Array[FrozenBuildReceipt] = []
  for r in receipts {
    if t08_has_conflicting_mt_identity(r) {
      no_identity_conflict = false
      reasons.push(
        "W2-10: conflicting MT canonical identity rejected (package_name='" +
        r.package_name +
        "', package_dir='" +
        r.package_dir +
        "')",
      )
      continue
    }
    if t08_receipt_matches_canonical_pair(
      r, CANONICAL_SILVERFIRE_MT_DIR, CANONICAL_SILVERFIRE_MT_MOD,
    ) {
      mt_matches.push(r)
    } else if t08_receipt_matches_canonical_pair(
      r, CANONICAL_SILVERFIRE_MT_WEB_DIR, CANONICAL_SILVERFIRE_MT_WEB_MOD,
    ) {
      web_matches.push(r)
    }
  }
  let mt_has = mt_matches.length() == 1
  let mut mt_ok = false
  if mt_matches.is_empty() {
    reasons.push(
      "Q14-14: freeze gate missing canonical --frozen build Receipt for (libs/silverfire_mt, hoskinson/silverfire_mt)",
    )
  } else if mt_matches.length() > 1 {
    reasons.push(
      "Q14-14: freeze gate found ambiguous duplicate Receipts for silverfire_mt",
    )
  } else {
    let chk = evaluate_frozen_build_receipt(
      mt_matches[0],
      expected_toolchain_digest,
      expected_tree_sha,
      expected_moon_binary_sha256~,
    )
    mt_ok = chk.ok
    if !chk.ok {
      reasons.push(
        "Q14-14: silverfire_mt --frozen build Receipt rejected: " +
        chk.reasons.join("; "),
      )
    }
  }

  let web_has = web_matches.length() == 1
  let mut web_ok = false
  if web_matches.is_empty() {
    reasons.push(
      "Q14-15: freeze gate missing canonical --frozen build Receipt for (libs/silverfire_mt_web, hoskinson/silverfire_mt_web)",
    )
  } else if web_matches.length() > 1 {
    reasons.push(
      "Q14-15: freeze gate found ambiguous duplicate Receipts for silverfire_mt_web",
    )
  } else {
    let chk = evaluate_frozen_build_receipt(
      web_matches[0],
      expected_toolchain_digest,
      expected_tree_sha,
      expected_moon_binary_sha256~,
    )
    web_ok = chk.ok
    if !chk.ok {
      reasons.push(
        "Q14-15: silverfire_mt_web --frozen build Receipt rejected: " +
        chk.reasons.join("; "),
      )
    }
  }

  let distinct_receipts = mt_has &&
    web_has &&
    mt_matches[0].receipt_sha256 != web_matches[0].receipt_sha256
  if mt_has && web_has && !distinct_receipts {
    reasons.push(
      "W2-10: freeze gate requires two distinct Receipts for silverfire_mt and silverfire_mt_web",
    )
  }
  let base_ok = @proofs.freeze_gate_mt_prereqs_admissible(
    mt_has, mt_ok, web_has, web_ok,
  )
  let ok = @proofs.freeze_gate_mt_distinct_admissible(
    mt_has && base_ok,
    mt_ok,
    web_has && base_ok,
    web_ok,
    distinct_receipts,
    no_identity_conflict,
  )
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    silverfire_mt_verdict: if mt_has && mt_ok && no_identity_conflict {
      Passed
    } else {
      Failed
    },
    silverfire_mt_web_verdict: if web_has && web_ok && no_identity_conflict {
      Passed
    } else {
      Failed
    },
    reasons,
  }
}

///|
/// Resolved versioned TrustCatalog import metadata (`Q14-19`).
#derive(Eq, @debug.Debug)
pub(all) struct TrustCatalogImportRecord {
  alias_name : String
  module_name : String
  version : String
  declared_path : String
  pinned_sha256 : String
  actual_sha256 : String
  trust_block_ids : Array[String]
}

///|
/// Validation result for obligation ledger TrustCatalog rules (`Q14-19`, `Q14-20`).
#derive(Eq, @debug.Debug)
pub(all) struct TrustCatalogValidationResult {
  ok : Bool
  verdict : EvidenceVerdict
  resolved_catalogs : Array[TrustCatalogImportRecord]
  inline_trust_blocks : Array[String]
  diagnostics : Array[@syntax.Diagnostic]
  reasons : Array[String]
}

///|
fn t08_lookup_file_digest(
  ctx : CheckContext,
  declared_path : String,
) -> ExternalFileDigest? {
  for fd in ctx.file_digests {
    if fd.path == declared_path ||
      paths_refer_to_same_file(fd.path, declared_path) {
      return Some(fd)
    }
  }
  None
}

///|
fn t08_path_basename(raw : String) -> String {
  let norm = raw.replace(old="\\", new="/")
  let mut last = norm
  for part in norm.split("/") {
    let s = part.to_owned()
    if s != "" {
      last = s
    }
  }
  last
}

///|
/// Detect whether a parsed MARS document is a Silverfire obligation ledger
/// (`Q14-19`, `Q14-20`, `W2-12`).
/// Returns `true` for:
/// - Change-root obligation ledgers (`openspec/changes/<change>/obligations*.mars`)
/// - Silverfire spec ledgers (`spec/SILVERFIRE.mars` or `*silverfire*.mars`)
/// - Modules whose name begins with `Silverfire` (case-insensitive)
/// - Ledgers declaring Silverfire obligation metadata (`x-council.id`,
///   `x-council.erratum`, `x-release.minimum_set`, `x-evidence.ceiling`, or
///   `x-silverfire.*`)
/// Excludes delta documents and standalone TrustCatalog library modules.
pub fn is_silverfire_obligation_ledger(
  doc : @syntax.MarsDocument,
  file_path? : String = "",
) -> Bool {
  if doc.is_delta {
    return false
  }
  let mut resolved_path = file_path.trim().to_owned()
  if resolved_path == "" {
    for d in doc.directives {
      let f = d.span.file.trim().to_owned()
      if f != "" {
        resolved_path = f
        break
      }
    }
  }
  if resolved_path == "" {
    for b in doc.blocks {
      let f = b.span.file.trim().to_owned()
      if f != "" {
        resolved_path = f
        break
      }
    }
  }
  let norm_l = resolved_path.replace(old="\\", new="/").to_lower()
  let base_l = t08_path_basename(norm_l)
  let in_openspec_change = norm_l.contains("/openspec/changes/") ||
    norm_l.has_prefix("openspec/changes/")
  let is_change_root_ledger = in_openspec_change &&
    base_l.has_prefix("obligations") &&
    base_l.has_suffix(".mars")
  let is_silverfire_path = base_l == "silverfire.mars" ||
    (base_l.contains("silverfire") && base_l.has_suffix(".mars"))
  let is_silverfire_module = doc.name.trim().to_lower().has_prefix("silverfire")

  let mut has_obligation_block = false
  let mut has_silverfire_field = false
  for b in doc.blocks {
    if b.kind == "requirement" || b.kind == "statement" {
      has_obligation_block = true
      for f in b.fields {
        if f.key == "x-council.id" ||
          f.key == "x-council.erratum" ||
          f.key == "x-release.minimum_set" ||
          f.key == "x-evidence.ceiling" ||
          f.key.has_prefix("x-silverfire.") {
          has_silverfire_field = true
        }
      }
    }
  }

  // Standalone TrustCatalog modules (only `trust` blocks, no obligations, and not
  // located at a Silverfire or change-root ledger path) are catalog definitions,
  // not obligation ledgers.
  if !has_obligation_block &&
    !is_change_root_ledger &&
    !is_silverfire_path &&
    !is_silverfire_module {
    return false
  }
  is_change_root_ledger ||
  is_silverfire_path ||
  is_silverfire_module ||
  has_silverfire_field
}

///|
/// Governed delegation to the dual-prelude proved kernel
/// `@proofs.trust_catalog_enforcement_required`.
pub fn trust_catalog_enforcement_required(
  is_silverfire_ledger : Bool,
  explicit_strict : Bool,
  legacy_opt_out : Bool,
) -> Bool {
  @proofs.trust_catalog_enforcement_required(
    is_silverfire_ledger, explicit_strict, legacy_opt_out,
  )
}

///|
/// Strict obligation ledger TrustCatalog validator (`Q14-19`, `Q14-20`):
/// - `Q14-19`: Requires the ledger header to declare an `import` of a versioned
///   `TrustCatalog` by BOTH catalog name and 64-hex `sha256` digest matching
///   the resolved imported catalog module bytes.
/// - `Q14-20`: Rejects ANY inline copy of `TrustCatalog` (`trust <ID>:`) rows
///   inside the obligation ledger itself.
/// Governed directly by `@proofs.trust_catalog_ledger_admissible`.
pub fn validate_ledger_trust_catalog(
  doc : @syntax.MarsDocument,
  ctx : CheckContext,
) -> TrustCatalogValidationResult {
  let resolved_catalogs : Array[TrustCatalogImportRecord] = []
  let inline_trust_blocks : Array[String] = []
  let diagnostics : Array[@syntax.Diagnostic] = []
  let reasons : Array[String] = []

  // Q14-20: Reject any inline `trust` block inside an obligation ledger.
  for b in doc.blocks {
    if b.kind == "trust" {
      inline_trust_blocks.push(b.id)
      let msg = "Q14-20: inline TrustCatalog block '" +
        b.id +
        "' is forbidden in obligation ledger '" +
        doc.name +
        "'; import a versioned TrustCatalog by name and sha256 digest instead"
      reasons.push(msg)
      diagnostics.push(
        err_diag(
          "MARS-E092",
          msg,
          b.span,
          b.id,
          "remove inline `trust " +
          b.id +
          ":` block and add `import <CatalogName> from \"<catalog>.mars\" sha256 \"<64-hex>\"`",
        ),
      )
    }
  }

  // Q14-19: Inspect `import` directives and resolve versioned TrustCatalogs by name & digest.
  let mut has_named_digest_import = false
  let mut resolved_versioned_catalog = false
  let mut any_digest_mismatch = false
  let mut matched_valid_digest = false
  for dir in doc.directives {
    if dir.kind != "import" {
      continue
    }
    let name_ok = !dp_is_blank(dir.alias_name)
    let sha_ok = dp_is_lower_hex_64(dir.sha256)
    if !name_ok || !sha_ok {
      let msg = "Q14-19: import directive '" +
        dir.alias_name +
        "' is missing a valid catalog name or 64-hex sha256 digest"
      reasons.push(msg)
      diagnostics.push(
        err_diag(
          "MARS-E091",
          msg,
          dir.span,
          "",
          "declare `import <CatalogName> from \"<path>\" sha256 \"<64-hex>\"`",
        ),
      )
      any_digest_mismatch = true
      continue
    }
    let mut found_im : ImportedModule? = None
    for im in ctx.imported_modules {
      if im.alias_name == dir.alias_name &&
        (im.declared_path == dir.target_path ||
        paths_refer_to_same_file(im.declared_path, dir.target_path)) {
        found_im = Some(im)
        break
      }
    }
    if found_im is None {
      for im in ctx.imported_modules {
        if im.alias_name == dir.alias_name {
          found_im = Some(im)
          break
        }
      }
    }
    match found_im {
      None =>
        match t08_lookup_file_digest(ctx, dir.target_path) {
          Some(fd) =>
            if fd.exists && fd.actual_sha256 != dir.sha256 {
              any_digest_mismatch = true
              let msg = "Q14-19: TrustCatalog '" +
                dir.alias_name +
                "' sha256 digest mismatch (pinned='" +
                dir.sha256 +
                "', actual='" +
                fd.actual_sha256 +
                "')"
              reasons.push(msg)
              diagnostics.push(
                err_diag(
                  "MARS-E091",
                  msg,
                  dir.span,
                  "",
                  "update the pinned sha256 digest after reviewing the TrustCatalog",
                ),
              )
            }
          None => ()
        }
      Some(im) => {
        let trust_ids : Array[String] = []
        for b in im.doc.blocks {
          if b.kind == "trust" {
            trust_ids.push(b.id)
          }
        }
        if trust_ids.is_empty() {
          continue
        }
        has_named_digest_import = true
        let mod_name = if !dp_is_blank(im.module_name) {
          im.module_name
        } else {
          im.doc.name
        }
        let ver = im.doc.version.trim().to_owned()
        if dp_is_blank(mod_name) || ver == "" {
          let msg = "Q14-19: imported TrustCatalog '" +
            dir.alias_name +
            "' must declare both a non-empty catalog name and version"
          reasons.push(msg)
          diagnostics.push(
            err_diag(
              "MARS-E091",
              msg,
              dir.span,
              "",
              "ensure the imported TrustCatalog header declares `module <Name> version <X.Y.Z>`",
            ),
          )
          continue
        }
        let actual_sha = if dp_is_lower_hex_64(im.doc.source_sha256) {
          im.doc.source_sha256
        } else {
          im.sha256
        }
        let mut cur_digest_ok = dp_is_lower_hex_64(im.sha256) &&
          im.sha256 == dir.sha256 &&
          (dp_is_blank(im.doc.source_sha256) || im.doc.source_sha256 == dir.sha256)
        match t08_lookup_file_digest(ctx, dir.target_path) {
          Some(fd) =>
            if !fd.exists || fd.actual_sha256 != dir.sha256 {
              cur_digest_ok = false
            }
          None => ()
        }
        if !cur_digest_ok {
          any_digest_mismatch = true
          let msg = "Q14-19: TrustCatalog '" +
            dir.alias_name +
            "' sha256 digest mismatch (pinned='" +
            dir.sha256 +
            "', resolved='" +
            actual_sha +
            "')"
          reasons.push(msg)
          diagnostics.push(
            err_diag(
              "MARS-E091",
              msg,
              dir.span,
              "",
              "update the pinned sha256 digest after reviewing the TrustCatalog",
            ),
          )
        } else {
          resolved_versioned_catalog = true
          matched_valid_digest = true
          resolved_catalogs.push({
            alias_name: dir.alias_name,
            module_name: mod_name,
            version: ver,
            declared_path: dir.target_path,
            pinned_sha256: dir.sha256,
            actual_sha256: actual_sha,
            trust_block_ids: trust_ids,
          })
        }
      }
    }
  }

  let digest_matches_imported = matched_valid_digest && !any_digest_mismatch
  if !has_named_digest_import || !resolved_versioned_catalog {
    let msg = "Q14-19: obligation ledger '" +
      doc.name +
      "' must import a versioned TrustCatalog by name and sha256 digest"
    reasons.push(msg)
    diagnostics.push(
      err_diag(
        "MARS-E091",
        msg,
        { file: "", line: 1, col: 1 },
        "",
        "add `import <CatalogName> from \"<catalog>.mars\" sha256 \"<64-hex>\"` referencing a versioned TrustCatalog module",
      ),
    )
  }

  let ok = @proofs.trust_catalog_ledger_admissible(
    has_named_digest_import,
    resolved_versioned_catalog,
    digest_matches_imported,
    inline_trust_blocks.length(),
  )
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    resolved_catalogs,
    inline_trust_blocks,
    diagnostics,
    reasons,
  }
}

///|
/// One named discharge case belonging to an obligation row (`Q14-21`).
#derive(Eq, @debug.Debug)
pub(all) struct RowCase {
  row_id : String
  case_name : String
  description : String
}

///|
/// A covering proof claim explicitly naming the row cases it discharges (`Q14-22`).
#derive(Eq, @debug.Debug)
pub(all) struct CoveringProofCredit {
  proof_id : String
  target_row_id : String
  named_cases : Array[String]
  verified : Bool
}

///|
/// Discharge coverage status for one `(row_id, case_name)` (`Q14-21`, `Q14-22`).
#derive(Eq, @debug.Debug)
pub(all) struct RowCaseStatus {
  row_id : String
  case_name : String
  covered : Bool
  covering_proofs : Array[String]
}

///|
/// Per-row discharge coverage summary across all declared cases (`Q14-21`).
#derive(Eq, @debug.Debug)
pub(all) struct RowCaseSummary {
  row_id : String
  total_cases : Int
  covered_cases : Int
  uncovered_cases : Array[String]
  complete : Bool
  cases : Array[RowCaseStatus]
}

///|
/// Full per-row-case coverage report across an obligation ledger (`Q14-21`, `Q14-22`).
#derive(Eq, @debug.Debug)
pub(all) struct CaseCoverageReport {
  ok : Bool
  verdict : EvidenceVerdict
  total_rows : Int
  complete_rows : Int
  incomplete_rows : Array[String]
  total_cases : Int
  covered_cases : Int
  uncovered_cases : Array[(String, String)]
  row_summaries : Array[RowCaseSummary]
  rejected_claims : Array[String]
}

///|
/// Returns true iff a case identifier is blank or a blanket/wildcard token
/// (`*`, `all`, `any`, `...`), which MUST never grant discharge credit (`Q14-22`).
pub fn is_wildcard_or_blank_case_name(name : String) -> Bool {
  let t = name.trim().to_owned()
  if t == "" {
    return true
  }
  let low = t.to_lower()
  low == "*" ||
  low == "all" ||
  low == "any" ||
  low == "..." ||
  t.contains("*")
}

///|
/// Compute per-row-case discharge coverage (`Q14-21`, `Q14-22`):
/// Credits a verified covering proof ONLY for the exact declared row cases
/// that the proof explicitly names. Rejects blanket/wildcard/unnamed credit.
/// Governed directly by `@proofs.case_proof_credit_allowed` and
/// `@proofs.row_case_coverage_complete`.
pub fn compute_case_coverage(
  cases : Array[RowCase],
  proofs : Array[CoveringProofCredit],
) -> CaseCoverageReport {
  let row_order : Array[String] = []
  let cases_by_row : Map[String, Array[RowCase]] = Map([])
  let declared_case_set : Map[String, Bool] = Map([])
  let rejected_claims : Array[String] = []

  for rc in cases {
    let rid = rc.row_id.trim().to_owned()
    let cname = rc.case_name.trim().to_owned()
    if rid == "" || is_wildcard_or_blank_case_name(cname) {
      rejected_claims.push(
        "Q14-21: invalid blank or wildcard declared row case ('" +
        rc.row_id +
        "', '" +
        rc.case_name +
        "')",
      )
      continue
    }
    let key = rid + "\u0000" + cname
    if declared_case_set.contains(key) {
      continue
    }
    declared_case_set[key] = true
    match cases_by_row.get(rid) {
      Some(arr) => arr.push({ row_id: rid, case_name: cname, description: rc.description })
      None => {
        row_order.push(rid)
        cases_by_row[rid] = [{ row_id: rid, case_name: cname, description: rc.description }]
      }
    }
  }

  // Validate proof claims for blanket/wildcard/unknown case names (granting zero credit).
  for p in proofs {
    let pid = p.proof_id.trim().to_owned()
    let rid = p.target_row_id.trim().to_owned()
    if pid == "" {
      rejected_claims.push("Q14-22: covering proof claim missing proof_id")
      continue
    }
    if p.named_cases.is_empty() {
      rejected_claims.push(
        "Q14-22: covering proof '" +
        pid +
        "' on row '" +
        rid +
        "' names zero explicit cases (blanket row credit forbidden)",
      )
      continue
    }
    for nc in p.named_cases {
      let trimmed_nc = nc.trim().to_owned()
      if is_wildcard_or_blank_case_name(trimmed_nc) {
        rejected_claims.push(
          "Q14-22: covering proof '" +
          pid +
          "' on row '" +
          rid +
          "' uses forbidden wildcard/blank case '" +
          nc +
          "'",
        )
      } else {
        let key = rid + "\u0000" + trimmed_nc
        if !declared_case_set.contains(key) {
          rejected_claims.push(
            "Q14-22: covering proof '" +
            pid +
            "' names undeclared case '" +
            trimmed_nc +
            "' on row '" +
            rid +
            "'",
          )
        }
      }
    }
  }

  let row_summaries : Array[RowCaseSummary] = []
  let incomplete_rows : Array[String] = []
  let uncovered_cases : Array[(String, String)] = []
  let mut complete_rows = 0
  let mut total_cases = 0
  let mut covered_cases = 0

  for rid in row_order {
    let rcases = cases_by_row.get(rid).unwrap_or([])
    let statuses : Array[RowCaseStatus] = []
    let row_uncovered : Array[String] = []
    let mut row_covered_count = 0
    for rc in rcases {
      total_cases = total_cases + 1
      let cred_proofs : Array[String] = []
      for p in proofs {
        if p.target_row_id.trim().to_owned() != rid {
          continue
        }
        let pid = p.proof_id.trim().to_owned()
        if pid == "" {
          continue
        }
        let mut explicitly_names = false
        let mut any_wild = false
        for nc in p.named_cases {
          let tnc = nc.trim().to_owned()
          if is_wildcard_or_blank_case_name(tnc) {
            any_wild = true
          } else if tnc == rc.case_name {
            explicitly_names = true
          }
        }
        let allowed = @proofs.case_proof_credit_allowed(
          true,
          p.verified,
          explicitly_names,
          any_wild || is_wildcard_or_blank_case_name(rc.case_name),
        )
        if allowed && !cred_proofs.contains(pid) {
          cred_proofs.push(pid)
        }
      }
      let is_cov = !cred_proofs.is_empty()
      if is_cov {
        row_covered_count = row_covered_count + 1
        covered_cases = covered_cases + 1
      } else {
        row_uncovered.push(rc.case_name)
        uncovered_cases.push((rid, rc.case_name))
      }
      statuses.push({
        row_id: rid,
        case_name: rc.case_name,
        covered: is_cov,
        covering_proofs: cred_proofs,
      })
    }
    let row_complete = @proofs.row_case_coverage_complete(
      rcases.length(),
      row_covered_count,
      0,
    )
    if row_complete {
      complete_rows = complete_rows + 1
    } else {
      incomplete_rows.push(rid)
    }
    row_summaries.push({
      row_id: rid,
      total_cases: rcases.length(),
      covered_cases: row_covered_count,
      uncovered_cases: row_uncovered,
      complete: row_complete,
      cases: statuses,
    })
  }

  let ok = !row_summaries.is_empty() &&
    incomplete_rows.is_empty() &&
    rejected_claims.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    total_rows: row_summaries.length(),
    complete_rows,
    incomplete_rows,
    total_cases,
    covered_cases,
    uncovered_cases,
    row_summaries,
    rejected_claims,
  }
}

///|
/// Per-case coverage credit audit (`Q14-22` negative control):
/// Independently recomputes authorized named-case credit from `(cases, proofs)`
/// and rejects any `claimed_report` that assigns coverage credit to an unnamed
/// or unverified case or marks an incomplete row complete.
pub fn audit_case_coverage_credit(
  cases : Array[RowCase],
  proofs : Array[CoveringProofCredit],
  claimed_report : CaseCoverageReport,
) -> Result[Unit, String] {
  let authoritative = compute_case_coverage(cases, proofs)
  let auth_case_covered : Map[String, Bool] = Map([])
  let auth_row_summary : Map[String, RowCaseSummary] = Map([])
  for rs in authoritative.row_summaries {
    auth_row_summary[rs.row_id] = rs
    for cs in rs.cases {
      auth_case_covered[rs.row_id + "\u0000" + cs.case_name] = cs.covered
    }
  }
  let violations : Array[String] = []
  for rs in claimed_report.row_summaries {
    let mut row_unauth = 0
    for cs in rs.cases {
      let key = rs.row_id + "\u0000" + cs.case_name
      let allowed = auth_case_covered.get(key).unwrap_or(false)
      if cs.covered && !allowed {
        row_unauth = row_unauth + 1
        violations.push(
          "Q14-22: unauthorized credit for unnamed/unverified case '" +
          rs.row_id +
          "::" +
          cs.case_name +
          "'",
        )
      }
    }
    match auth_row_summary.get(rs.row_id) {
      Some(auth_rs) => {
        let can_be_complete = @proofs.row_case_coverage_complete(
          auth_rs.total_cases,
          auth_rs.covered_cases,
          row_unauth,
        )
        if rs.complete && !can_be_complete {
          violations.push(
            "Q14-22: row '" +
            rs.row_id +
            "' claimed complete (" +
            rs.covered_cases.to_string() +
            "/" +
            rs.total_cases.to_string() +
            ") with uncovered or unauthorized cases",
          )
        }
        if rs.covered_cases > auth_rs.covered_cases {
          violations.push(
            "Q14-22: row '" +
            rs.row_id +
            "' inflated covered_cases (" +
            rs.covered_cases.to_string() +
            " > authoritative " +
            auth_rs.covered_cases.to_string() +
            ")",
          )
        }
      }
      None =>
        if rs.covered_cases > 0 || rs.complete {
          violations.push(
            "Q14-22: claimed coverage on undeclared row '" + rs.row_id + "'",
          )
        }
    }
  }
  if claimed_report.ok && !authoritative.ok {
    violations.push(
      "Q14-22: claimed overall ok=true while authoritative per-case coverage is incomplete",
    )
  }
  if !violations.is_empty() {
    Err(violations.join("; "))
  } else {
    Ok(())
  }
}

///|
fn t08_parse_case_proof_spec(raw : String) -> (String, Array[String]) {
  let s = raw.trim().to_owned()
  let mut colon = -1
  for i = 0; i < s.length(); i = i + 1 {
    if s.code_unit_at(i).to_int() == 0x3A {
      colon = i
      break
    }
  }
  if colon < 0 {
    return (s, [])
  }
  let pid = s[0:colon].trim().to_owned()
  let rest = s[colon + 1:].trim().to_owned()
  if rest == "" {
    return (pid, [])
  }
  let names : Array[String] = []
  for part in rest.split(",") {
    names.push(part.trim().to_owned())
  }
  (pid, names)
}

///|
/// Sealed verified evidence record binding per-case discharge strictly to the
/// exact tuple `(row_id, proof_target, explicit_named_cases, tree_sha, source_digest)`
/// AND a cryptographically verified `ReceiptV2` proof run (`Q14-21`, `Q14-22`, `W2-11`).
/// Eliminates audit-only wildcard fallbacks, stale-tree reuse, source drift, and
/// raw unverified self-attested JSON records.
#derive(Eq, @debug.Debug)
pub(all) struct VerifiedCaseProofEvidence {
  schema : String
  row_id : String
  proof_target : String
  named_cases : Array[String]
  verdict : EvidenceVerdict
  tree_sha : String
  source_digest : String
  proof_run_receipt_sha256 : String
  proof_run_envelope_sha256 : String
  proof_run_receipt_json : String
  evidence_sha256 : String
}

///|
/// Independently obtained prover-run attestation (`W2-11`).
/// Supplied strictly out-of-band by the gate or checker's own live prover execution
/// (NEVER copied from the submitted `VerifiedCaseProofEvidence` JSON record).
#derive(Eq, @debug.Debug)
pub(all) struct IndependentCaseProverRun {
  expected_envelope_sha256 : String
  row_id : String
  proof_target : String
  proof_source_path : String
  proof_source_sha256 : String
  verified_cases : Array[String]
  prover_exit_code : Int
  axioms_clean : Bool
}

///|
fn t08_is_synthetic_case_toolchain_digest(tc : String) -> Bool {
  let trimmed = tc.trim().to_owned()
  let legacy_hex = t08_sha256_utf8_hex("silverfire-mars-case-audit-toolchain-v1")
  trimmed == legacy_hex || trimmed == "tc:sha256:" + legacy_hex
}

///|
fn t08_parse_ascii_uint(s : String, start : Int, len : Int) -> Int? {
  if start < 0 || len <= 0 || start + len > s.length() {
    return None
  }
  let mut acc = 0
  for i = 0; i < len; i = i + 1 {
    let cu = s.code_unit_at(start + i).to_int()
    if cu < 0x30 || cu > 0x39 {
      return None
    }
    acc = acc * 10 + (cu - 0x30)
  }
  Some(acc)
}

///|
/// Require a valid non-epoch ISO-8601 UTC timestamp (`YYYY-MM-DDTHH:MM:SS[.fff]Z`,
/// year in `[2024, 2100]`), rejecting synthetic `1970-01-01T00:00:00Z` fixtures (`W2-11`).
fn t08_is_valid_non_epoch_utc_timestamp(raw : String) -> Bool {
  let ts = raw.trim().to_owned()
  let n = ts.length()
  if n < 20 || ts.code_unit_at(n - 1).to_int() != 0x5A {
    return false
  }
  if ts.code_unit_at(4).to_int() != 0x2D ||
    ts.code_unit_at(7).to_int() != 0x2D ||
    ts.code_unit_at(10).to_int() != 0x54 ||
    ts.code_unit_at(13).to_int() != 0x3A ||
    ts.code_unit_at(16).to_int() != 0x3A {
    return false
  }
  if n > 20 {
    if ts.code_unit_at(19).to_int() != 0x2E || n == 21 {
      return false
    }
    for i = 20; i < n - 1; i = i + 1 {
      let cu = ts.code_unit_at(i).to_int()
      if cu < 0x30 || cu > 0x39 {
        return false
      }
    }
  }
  let year = match t08_parse_ascii_uint(ts, 0, 4) {
    Some(v) => v
    None => return false
  }
  let month = match t08_parse_ascii_uint(ts, 5, 2) {
    Some(v) => v
    None => return false
  }
  let day = match t08_parse_ascii_uint(ts, 8, 2) {
    Some(v) => v
    None => return false
  }
  let hour = match t08_parse_ascii_uint(ts, 11, 2) {
    Some(v) => v
    None => return false
  }
  let minute = match t08_parse_ascii_uint(ts, 14, 2) {
    Some(v) => v
    None => return false
  }
  let second = match t08_parse_ascii_uint(ts, 17, 2) {
    Some(v) => v
    None => return false
  }
  year >= 2024 &&
  year <= 2100 &&
  month >= 1 &&
  month <= 12 &&
  day >= 1 &&
  day <= 31 &&
  hour >= 0 &&
  hour <= 23 &&
  minute >= 0 &&
  minute <= 59 &&
  second >= 0 &&
  second <= 59
}

///|
fn t08_utc_prefix_leq(a : String, b : String) -> Bool {
  let pa = a.trim().to_owned()
  let pb = b.trim().to_owned()
  if pa.length() < 19 || pb.length() < 19 {
    return false
  }
  for i = 0; i < 19; i = i + 1 {
    let ca = pa.code_unit_at(i).to_int()
    let cb = pb.code_unit_at(i).to_int()
    if ca < cb {
      return true
    }
    if ca > cb {
      return false
    }
  }
  true
}

///|
fn t08_is_proof_source_path(path : String) -> Bool {
  let p = path.trim().to_owned().to_lower()
  if p == "" || p.has_suffix(".mars") {
    return false
  }
  p.has_suffix(".lean") ||
  p.has_suffix(".mbt") ||
  p.has_suffix(".mbtp") ||
  p.has_suffix(".qnt") ||
  p.has_suffix(".ec") ||
  p.has_suffix(".jazz") ||
  p.has_suffix(".why") ||
  p.has_suffix(".mlw")
}

///|
fn t08_is_ident_start_cu(cu : Int) -> Bool {
  (cu >= 0x41 && cu <= 0x5A) ||
  (cu >= 0x61 && cu <= 0x7A) ||
  cu == 0x5F ||
  cu >= 0x80
}

///|
fn t08_is_lean_ident_cont_cu(cu : Int) -> Bool {
  t08_is_ident_start_cu(cu) ||
  (cu >= 0x30 && cu <= 0x39) ||
  cu == 0x27 ||
  cu == 0x3F ||
  cu == 0x21
}

///|
fn t08_is_mbt_ident_cont_cu(cu : Int) -> Bool {
  t08_is_ident_start_cu(cu) || (cu >= 0x30 && cu <= 0x39)
}

///|
fn t08_is_space_cu(cu : Int) -> Bool {
  cu == 0x20 || cu == 0x09 || cu == 0x0D
}

///|
fn t08_trim_left_spaces(s : String) -> String {
  let mut i = 0
  let n = s.length()
  while i < n && t08_is_space_cu(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  if i == 0 {
    s
  } else {
    s[i:].to_owned()
  }
}

///|
fn t08_path_module_stem(path : String) -> String {
  let trimmed = path.trim().to_owned()
  let mut last_sep = -1
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu == 0x2F || cu == 0x5C {
      last_sep = i
    }
  }
  let base = if last_sep >= 0 && last_sep + 1 < trimmed.length() {
    trimmed[last_sep + 1:].to_owned()
  } else {
    trimmed
  }
  let mut last_dot = -1
  for i = 0; i < base.length(); i = i + 1 {
    if base.code_unit_at(i).to_int() == 0x2E {
      last_dot = i
    }
  }
  if last_dot > 0 {
    base[:last_dot].to_owned()
  } else {
    base
  }
}

///|
/// Strip line comments, (nested) block comments, and string literals while
/// preserving newline boundaries so declarations cannot be forged inside
/// comments or strings (`W2-11`).
fn t08_strip_comments_and_strings(
  txt : String,
  is_lean~ : Bool,
  is_mbt~ : Bool,
) -> String {
  let n = txt.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  let mut run_start = 0
  let mut line_non_ws = false
  while i < n {
    let c0 = txt.code_unit_at(i).to_int()
    let c1 = if i + 1 < n { txt.code_unit_at(i + 1).to_int() } else { -1 }
    if c0 == 0x0A {
      line_non_ws = false
      i = i + 1
      continue
    }
    // Lean nested block comment /- ... -/
    if is_lean && c0 == 0x2F && c1 == 0x2D {
      if i > run_start {
        sb.write_string(txt[run_start:i].to_owned())
      }
      sb.write_char(' ')
      let mut depth = 1
      i = i + 2
      while i < n && depth > 0 {
        let a = txt.code_unit_at(i).to_int()
        let b = if i + 1 < n { txt.code_unit_at(i + 1).to_int() } else { -1 }
        if a == 0x2F && b == 0x2D {
          depth = depth + 1
          i = i + 2
        } else if a == 0x2D && b == 0x2F {
          depth = depth - 1
          i = i + 2
        } else if a == 0x0A {
          sb.write_char('\n')
          line_non_ws = false
          i = i + 1
        } else {
          i = i + 1
        }
      }
      sb.write_char(' ')
      run_start = i
      continue
    }
    // Line comments: `--` for Lean / non-mbt, `//` for mbt / non-lean
    if (is_lean && c0 == 0x2D && c1 == 0x2D) ||
      (!is_lean && c0 == 0x2F && c1 == 0x2F) ||
      (!is_lean && !is_mbt && c0 == 0x2D && c1 == 0x2D) {
      if i > run_start {
        sb.write_string(txt[run_start:i].to_owned())
      }
      sb.write_char(' ')
      i = i + 2
      while i < n && txt.code_unit_at(i).to_int() != 0x0A {
        i = i + 1
      }
      run_start = i
      continue
    }
    // MoonBit raw multiline string line `#|...`
    if is_mbt && !line_non_ws && c0 == 0x23 && c1 == 0x7C {
      if i > run_start {
        sb.write_string(txt[run_start:i].to_owned())
      }
      sb.write_char(' ')
      i = i + 2
      while i < n && txt.code_unit_at(i).to_int() != 0x0A {
        i = i + 1
      }
      run_start = i
      continue
    }
    // C-style block comment /* ... */ for non-Lean sources
    if !is_lean && c0 == 0x2F && c1 == 0x2A {
      if i > run_start {
        sb.write_string(txt[run_start:i].to_owned())
      }
      sb.write_char(' ')
      i = i + 2
      while i < n {
        let a = txt.code_unit_at(i).to_int()
        let b = if i + 1 < n { txt.code_unit_at(i + 1).to_int() } else { -1 }
        if a == 0x2A && b == 0x2F {
          i = i + 2
          break
        } else if a == 0x0A {
          sb.write_char('\n')
          line_non_ws = false
          i = i + 1
        } else {
          i = i + 1
        }
      }
      sb.write_char(' ')
      run_start = i
      continue
    }
    // ML-style nested block comment (* ... *) for .ec/.why/.mlw
    if !is_lean && !is_mbt && c0 == 0x28 && c1 == 0x2A {
      if i > run_start {
        sb.write_string(txt[run_start:i].to_owned())
      }
      sb.write_char(' ')
      let mut depth = 1
      i = i + 2
      while i < n && depth > 0 {
        let a = txt.code_unit_at(i).to_int()
        let b = if i + 1 < n { txt.code_unit_at(i + 1).to_int() } else { -1 }
        if a == 0x28 && b == 0x2A {
          depth = depth + 1
          i = i + 2
        } else if a == 0x2A && b == 0x29 {
          depth = depth - 1
          i = i + 2
        } else if a == 0x0A {
          sb.write_char('\n')
          line_non_ws = false
          i = i + 1
        } else {
          i = i + 1
        }
      }
      sb.write_char(' ')
      run_start = i
      continue
    }
    // Double-quoted string literal "..."
    if c0 == 0x22 {
      if i > run_start {
        sb.write_string(txt[run_start:i].to_owned())
      }
      sb.write_char(' ')
      i = i + 1
      while i < n {
        let a = txt.code_unit_at(i).to_int()
        if a == 0x5C && i + 1 < n {
          if txt.code_unit_at(i + 1).to_int() == 0x0A {
            sb.write_char('\n')
            line_non_ws = false
          }
          i = i + 2
        } else if a == 0x22 {
          i = i + 1
          break
        } else if a == 0x0A {
          sb.write_char('\n')
          line_non_ws = false
          i = i + 1
        } else {
          i = i + 1
        }
      }
      sb.write_char(' ')
      run_start = i
      continue
    }
    if !t08_is_space_cu(c0) {
      line_non_ws = true
    }
    i = i + 1
  }
  if run_start < n {
    sb.write_string(txt[run_start:n].to_owned())
  }
  sb.to_string()
}

///|
fn t08_read_word_token(line : String) -> (String, String) {
  let s = t08_trim_left_spaces(line)
  let n = s.length()
  if n == 0 || !t08_is_ident_start_cu(s.code_unit_at(0).to_int()) {
    return ("", s)
  }
  let mut i = 1
  while i < n && t08_is_mbt_ident_cont_cu(s.code_unit_at(i).to_int()) {
    i = i + 1
  }
  if i < n && !t08_is_space_cu(s.code_unit_at(i).to_int()) {
    let next_cu = s.code_unit_at(i).to_int()
    if next_cu != 0x28 && next_cu != 0x5B && next_cu != 0x7B && next_cu != 0x3A {
      return ("", s)
    }
  }
  (s[:i].to_owned(), t08_trim_left_spaces(s[i:].to_owned()))
}

///|
fn t08_read_lean_qual_ident(line : String) -> (String, String) {
  let s = t08_trim_left_spaces(line)
  let n = s.length()
  if n == 0 || !t08_is_ident_start_cu(s.code_unit_at(0).to_int()) {
    return ("", s)
  }
  let mut i = 1
  while i < n {
    let cu = s.code_unit_at(i).to_int()
    if t08_is_lean_ident_cont_cu(cu) {
      i = i + 1
    } else if cu == 0x2E &&
      i + 1 < n &&
      t08_is_ident_start_cu(s.code_unit_at(i + 1).to_int()) {
      i = i + 2
    } else {
      break
    }
  }
  if i < n {
    let boundary = s.code_unit_at(i).to_int()
    let valid_boundary = t08_is_space_cu(boundary) ||
      boundary == 0x3A ||
      boundary == 0x28 ||
      boundary == 0x7B ||
      boundary == 0x5B ||
      boundary == 0x2E
    if !valid_boundary {
      return ("", s)
    }
  }
  (s[:i].to_owned(), t08_trim_left_spaces(s[i:].to_owned()))
}

///|
fn t08_skip_lean_decl_modifiers(line : String) -> (String, Bool) {
  let mut cur = t08_trim_left_spaces(line)
  let mut disallowed = false
  while cur.length() > 0 {
    if cur.has_prefix("@[") {
      let mut depth = 1
      let mut j = 2
      while j < cur.length() && depth > 0 {
        let cu = cur.code_unit_at(j).to_int()
        if cu == 0x5B {
          depth = depth + 1
        } else if cu == 0x5D {
          depth = depth - 1
        }
        j = j + 1
      }
      if depth != 0 {
        break
      }
      cur = t08_trim_left_spaces(cur[j:].to_owned())
      continue
    }
    let (kw, rest) = t08_read_word_token(cur)
    if kw == "private" || kw == "local" || kw == "unsafe" {
      disallowed = true
      cur = rest
      continue
    }
    if kw == "protected" || kw == "noncomputable" || kw == "partial" || kw == "scoped" {
      cur = rest
      continue
    }
    break
  }
  (cur, disallowed)
}

///|
fn t08_join_active_lean_namespaces(scopes : Array[(Bool, String)]) -> String {
  let sb = StringBuilder(capacity=64)
  let mut first = true
  for item in scopes {
    if item.0 && item.1 != "" {
      if !first {
        sb.write_char('.')
      }
      sb.write_string(item.1)
      first = false
    }
  }
  sb.to_string()
}

///|
fn t08_is_valid_qualified_target(target : String) -> Bool {
  let n = target.length()
  if n == 0 {
    return false
  }
  let mut seg_start = true
  let mut i = 0
  while i < n {
    let cu = target.code_unit_at(i).to_int()
    if cu == 0x2E {
      if seg_start || i + 1 == n {
        return false
      }
      seg_start = true
      i = i + 1
    } else if cu == 0x3A {
      if seg_start || i + 2 >= n || target.code_unit_at(i + 1).to_int() != 0x3A {
        return false
      }
      seg_start = true
      i = i + 2
    } else if seg_start {
      if !t08_is_ident_start_cu(cu) {
        return false
      }
      seg_start = false
      i = i + 1
    } else if t08_is_lean_ident_cont_cu(cu) {
      i = i + 1
    } else {
      return false
    }
  }
  !seg_start
}

///|
/// Strict exact qualified declaration verification on trusted proof source bytes
/// (`W2-11`): strips comments and string literals, tracks exact Lean
/// `namespace`/`section`/`end` blocks (including nested namespaces), rejects
/// `axiom`/`private`/`local`/`unsafe` declarations, and requires EXACT equality
/// with `proof_target` (ZERO substring matching and ZERO bare last-component
/// fallback!).
fn t08_proof_source_declares_exact_qualified_target(
  src_bytes : Bytes,
  proof_source_path : String,
  proof_target : String,
) -> Bool {
  let target = proof_target.trim().to_owned()
  if !t08_is_valid_qualified_target(target) {
    return false
  }
  let lower_path = proof_source_path.trim().to_owned().to_lower()
  let is_lean = lower_path.has_suffix(".lean")
  let is_mbt = lower_path.has_suffix(".mbt") || lower_path.has_suffix(".mbtp")
  let mod_stem = t08_path_module_stem(proof_source_path)
  let raw_txt = @utf8.decode_lossy(src_bytes)
  let stripped = t08_strip_comments_and_strings(raw_txt, is_lean~, is_mbt~)
  let declared_targets : Array[String] = []
  let declared_axioms : Array[String] = []
  if is_lean {
    let scopes : Array[(Bool, String)] = []
    for raw_line in stripped.split("\n") {
      let line = t08_trim_left_spaces(raw_line.to_owned())
      if line == "" {
        continue
      }
      let (body, disallowed_mod) = t08_skip_lean_decl_modifiers(line)
      if body == "" {
        continue
      }
      let (kw, rest) = t08_read_word_token(body)
      if kw == "namespace" {
        let (ns_ident, _) = t08_read_lean_qual_ident(rest)
        if ns_ident != "" {
          for seg in ns_ident.split(".") {
            let s = seg.to_owned()
            if s != "" {
              scopes.push((true, s))
            }
          }
        }
      } else if kw == "section" {
        let (sec_ident, _) = t08_read_lean_qual_ident(rest)
        scopes.push((false, sec_ident))
      } else if kw == "end" {
        let (end_ident, _) = t08_read_lean_qual_ident(rest)
        if end_ident == "" {
          if !scopes.is_empty() {
            ignore(scopes.pop())
          }
        } else {
          let segs : Array[String] = []
          for seg in end_ident.split(".") {
            let s = seg.to_owned()
            if s != "" {
              segs.push(s)
            }
          }
          let mut k = segs.length() - 1
          while k >= 0 {
            if !scopes.is_empty() && scopes[scopes.length() - 1].1 == segs[k] {
              ignore(scopes.pop())
            }
            k = k - 1
          }
        }
      } else if kw == "axiom" {
        let (ax_id, _) = t08_read_lean_qual_ident(rest)
        if ax_id != "" {
          let ns_pref = t08_join_active_lean_namespaces(scopes)
          let full_ax = if ax_id.has_prefix("_root_.") {
            ax_id[7:].to_owned()
          } else if ns_pref != "" {
            ns_pref + "." + ax_id
          } else {
            ax_id
          }
          declared_axioms.push(full_ax)
        }
      } else if kw == "theorem" || kw == "lemma" || kw == "def" || kw == "abbrev" {
        if disallowed_mod {
          continue
        }
        let (decl_id, _) = t08_read_lean_qual_ident(rest)
        if decl_id != "" {
          let ns_pref = t08_join_active_lean_namespaces(scopes)
          let full_name = if decl_id.has_prefix("_root_.") {
            decl_id[7:].to_owned()
          } else if ns_pref != "" {
            ns_pref + "." + decl_id
          } else {
            decl_id
          }
          if !declared_targets.contains(full_name) {
            declared_targets.push(full_name)
          }
        }
      }
    }
    if declared_axioms.contains(target) {
      return false
    }
    return declared_targets.contains(target)
  }
  if is_mbt {
    for raw_line in stripped.split("\n") {
      let mut cur = t08_trim_left_spaces(raw_line.to_owned())
      if cur == "" {
        continue
      }
      if cur.has_prefix("priv ") || cur.has_prefix("priv\t") {
        continue
      }
      if cur.has_prefix("pub(") {
        let mut close_idx = -1
        for j = 4; j < cur.length(); j = j + 1 {
          if cur.code_unit_at(j).to_int() == 0x29 {
            close_idx = j
            break
          }
        }
        if close_idx > 0 {
          cur = t08_trim_left_spaces(cur[close_idx + 1:].to_owned())
        }
      } else {
        let (w0, r0) = t08_read_word_token(cur)
        if w0 == "pub" {
          cur = r0
        }
      }
      let (kw, rest) = t08_read_word_token(cur)
      if kw == "fn" {
        let s = t08_trim_left_spaces(rest)
        let mut end_i = 0
        while end_i < s.length() {
          let cu = s.code_unit_at(end_i).to_int()
          if t08_is_mbt_ident_cont_cu(cu) || cu == 0x3A {
            end_i = end_i + 1
          } else {
            break
          }
        }
        if end_i > 0 {
          let valid_b = end_i == s.length() ||
            t08_is_space_cu(s.code_unit_at(end_i).to_int()) ||
            s.code_unit_at(end_i).to_int() == 0x28 ||
            s.code_unit_at(end_i).to_int() == 0x5B
          if valid_b {
            let fn_name = s[:end_i].to_owned()
            if !declared_targets.contains(fn_name) {
              declared_targets.push(fn_name)
            }
            if mod_stem != "" && !fn_name.contains(".") {
              let mod_q = mod_stem + "." + fn_name
              if !declared_targets.contains(mod_q) {
                declared_targets.push(mod_q)
              }
            }
          }
        }
      }
    }
    return declared_targets.contains(target)
  }
  // Other proof source languages (.qnt, .ec, .jazz, .why, .mlw): exact declaration keyword match only
  for raw_line in stripped.split("\n") {
    let mut cur = t08_trim_left_spaces(raw_line.to_owned())
    if cur == "" {
      continue
    }
    let (w0, r0) = t08_read_word_token(cur)
    if w0 == "pure" || w0 == "export" || w0 == "inline" {
      cur = r0
    }
    let (kw, rest) = t08_read_word_token(cur)
    if kw == "theorem" ||
      kw == "lemma" ||
      kw == "def" ||
      kw == "val" ||
      kw == "action" ||
      kw == "pred" ||
      kw == "fn" {
      let (decl_id, _) = t08_read_lean_qual_ident(rest)
      if decl_id != "" {
        if !declared_targets.contains(decl_id) {
          declared_targets.push(decl_id)
        }
        if mod_stem != "" && !decl_id.contains(".") {
          let mod_q = mod_stem + "." + decl_id
          if !declared_targets.contains(mod_q) {
            declared_targets.push(mod_q)
          }
        }
      }
    }
  }
  declared_targets.contains(target)
}

///|
/// Compute canonical SHA-256 seal over a `VerifiedCaseProofEvidence` record.
pub fn compute_verified_case_evidence_sha256(
  ev : VerifiedCaseProofEvidence,
) -> String {
  let sb = StringBuilder(capacity=512)
  t08_len_prefix(sb, "silverfire-verified-case-evidence-v2")
  t08_len_prefix(sb, ev.schema)
  t08_len_prefix(sb, ev.row_id)
  t08_len_prefix(sb, ev.proof_target)
  t08_len_prefix(sb, ev.named_cases.length().to_string())
  for c in ev.named_cases {
    t08_len_prefix(sb, c)
  }
  t08_len_prefix(sb, ev.verdict.to_wire_string())
  t08_len_prefix(sb, ev.tree_sha)
  t08_len_prefix(sb, ev.source_digest)
  t08_len_prefix(sb, ev.proof_run_receipt_sha256)
  t08_len_prefix(sb, ev.proof_run_envelope_sha256)
  t08_len_prefix(sb, ev.proof_run_receipt_json)
  t08_sha256_utf8_hex(sb.to_string())
}

///|
/// Serialize a `VerifiedCaseProofEvidence` record to canonical JSON.
pub fn encode_verified_case_evidence_json(
  ev : VerifiedCaseProofEvidence,
) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"schema\":")
  sb.write_string(t08_json_escape(ev.schema))
  sb.write_string(",\"row_id\":")
  sb.write_string(t08_json_escape(ev.row_id))
  sb.write_string(",\"proof_target\":")
  sb.write_string(t08_json_escape(ev.proof_target))
  sb.write_string(",\"named_cases\":[")
  for i = 0; i < ev.named_cases.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(ev.named_cases[i]))
  }
  sb.write_string("],\"verdict\":")
  sb.write_string(t08_json_escape(ev.verdict.to_wire_string()))
  sb.write_string(",\"tree_sha\":")
  sb.write_string(t08_json_escape(ev.tree_sha))
  sb.write_string(",\"source_digest\":")
  sb.write_string(t08_json_escape(ev.source_digest))
  sb.write_string(",\"proof_run_receipt_sha256\":")
  sb.write_string(t08_json_escape(ev.proof_run_receipt_sha256))
  sb.write_string(",\"proof_run_envelope_sha256\":")
  sb.write_string(t08_json_escape(ev.proof_run_envelope_sha256))
  sb.write_string(",\"proof_run_receipt_json\":")
  sb.write_string(t08_json_escape(ev.proof_run_receipt_json))
  sb.write_string(",\"evidence_sha256\":")
  sb.write_string(t08_json_escape(ev.evidence_sha256))
  sb.write_char('}')
  sb.to_string()
}

///|
fn t08_select_independent_prover_run(
  ev : VerifiedCaseProofEvidence,
  independent_prover_runs : Array[IndependentCaseProverRun],
) -> IndependentCaseProverRun? {
  let cands : Array[IndependentCaseProverRun] = []
  for r in independent_prover_runs {
    if r.row_id == ev.row_id && r.proof_target == ev.proof_target {
      cands.push(r)
    }
  }
  if cands.is_empty() {
    return None
  }
  for r in cands {
    if dp_is_lower_hex_64(r.expected_envelope_sha256) &&
      r.expected_envelope_sha256 == ev.proof_run_envelope_sha256 &&
      r.prover_exit_code == 0 &&
      r.axioms_clean {
      return Some(r)
    }
  }
  for r in cands {
    if dp_is_lower_hex_64(r.expected_envelope_sha256) &&
      r.expected_envelope_sha256 == ev.proof_run_envelope_sha256 {
      return Some(r)
    }
  }
  for r in cands {
    if dp_is_lower_hex_64(r.expected_envelope_sha256) {
      return Some(r)
    }
  }
  Some(cands[0])
}

///|
/// Verify that a `VerifiedCaseProofEvidence` carries a genuine, independently
/// gate-verified `libs/evidence` `ReceiptV2` proof run through
/// `GateVerifier::ingest_receipt_bytes` (`IssuerRegistry`, out-of-band outer
/// envelope SHA-256 from `IndependentCaseProverRun`, canonical self-digest,
/// `AttachmentStore`, `ReadStore`, `TrustCatalog`), bound to real
/// `toolchain.lock`, live git `HEAD^{tree}`, non-epoch prover provenance,
/// real proof-source `reads[]` bytes on disk, exact qualified declaration
/// `(row_id, proof_target)`, and independently verified non-wildcard cases
/// (`W2-11`).
fn t08_verify_case_proof_run(
  ev : VerifiedCaseProofEvidence,
  expected_tree_sha : String,
  expected_source_digest : String,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  read_store : @ev.ReadStore,
  attachment_store : @ev.AttachmentStore,
  independent_prover_runs : Array[IndependentCaseProverRun],
) -> Result[(Array[String], Array[String]), String] {
  if ev.schema != Q04_EVIDENCE_SCHEMA_V2 {
    return Err("W2-11: invalid evidence schema '" + ev.schema + "'")
  }
  if ev.verdict != Proved {
    return Err(
      "W2-11: case evidence requires verdict 'proved' (got '" +
      ev.verdict.to_wire_string() +
      "')",
    )
  }
  if dp_is_blank(ev.row_id) || dp_is_blank(ev.proof_target) || ev.named_cases.is_empty() {
    return Err("W2-11: case evidence missing row_id, proof_target, or named_cases")
  }
  if !dp_is_lower_hex_64(ev.evidence_sha256) ||
    ev.evidence_sha256 != compute_verified_case_evidence_sha256(ev) {
    return Err("W2-11: case evidence self-digest mismatch")
  }
  if !t08_is_valid_tree_oid(expected_tree_sha) ||
    !t08_is_valid_tree_oid(ev.tree_sha) ||
    ev.tree_sha != expected_tree_sha {
    return Err(
      "W2-11[tree-oid-mismatch]: case evidence tree '" +
      ev.tree_sha +
      "' != current tree '" +
      expected_tree_sha +
      "'",
    )
  }
  if !dp_is_lower_hex_64(expected_source_digest) ||
    !dp_is_lower_hex_64(ev.source_digest) ||
    ev.source_digest != expected_source_digest {
    return Err(
      "W2-11[source-digest-mismatch]: case evidence source_digest '" +
      ev.source_digest +
      "' != current source_digest '" +
      expected_source_digest +
      "'",
    )
  }
  if !t08_is_valid_toolchain_digest(expected_toolchain_digest) ||
    t08_is_synthetic_case_toolchain_digest(expected_toolchain_digest) {
    return Err(
      "W2-11[toolchain-digest-mismatch]: missing or synthetic expected toolchain.lock digest '" +
      expected_toolchain_digest +
      "'",
    )
  }
  if dp_is_blank(ev.proof_run_receipt_json) ||
    !dp_is_lower_hex_64(ev.proof_run_receipt_sha256) ||
    !dp_is_lower_hex_64(ev.proof_run_envelope_sha256) {
    return Err(
      "W2-11[unverified-proof-run]: missing verified ReceiptV2 proof run or envelope digest binding",
    )
  }
  // W2-11 fu2: Require an independently obtained prover-run attestation matching
  // (row_id, exact qualified proof_target) with an out-of-band expected envelope
  // SHA-256. NEVER pass `ev.proof_run_envelope_sha256` into GateVerifier!
  let run = match
    t08_select_independent_prover_run(ev, independent_prover_runs) {
    Some(r) => r
    None =>
      return Err(
        "W2-11[missing-independent-prover-run]: no independent prover run matches row '" +
        ev.row_id +
        "' and exact qualified target '" +
        ev.proof_target +
        "'",
      )
  }
  if !dp_is_lower_hex_64(run.expected_envelope_sha256) {
    return Err(
      "W2-11[missing-independent-prover-run]: independent prover run missing valid expected_envelope_sha256",
    )
  }
  // Independent libs/evidence GateVerifier ingestion:
  // Enforces IssuerRegistry, out-of-band outer raw-bytes envelope SHA-256 from `run`,
  // canonical self-digest, AttachmentStore, ReadStore (real on-disk bytes for every
  // reads[] entry), dual-prelude pre-payload barrier, strict payload decode, and TrustCatalog!
  let raw_receipt_bytes = @utf8.encode(ev.proof_run_receipt_json)
  let verified_rec = match
    gate_verifier.ingest_receipt_bytes(
      raw_receipt_bytes,
      attachment_store~,
      expected_envelope_sha256=run.expected_envelope_sha256,
      read_store=Some(read_store),
    ) {
    Ok(vr) => vr
    Err(e) => {
      let (tag, detail) = match e {
        @ev.UnauthorizedIssuer(issuer_id~, role~, kind~) =>
          (
            "unauthorized-issuer",
            "unauthorized issuer '" + issuer_id + "' (role=" + role + ", kind=" + kind + ")",
          )
        @ev.EnvelopeDigestMismatch(expected~, actual~) =>
          (
            "envelope-digest-mismatch",
            "envelope SHA-256 mismatch (expected=" + expected + ", actual=" + actual + ")",
          )
        @ev.ReadUnavailable(p) =>
          ("read-store-mismatch", "read unavailable in ReadStore: '" + p + "'")
        @ev.ReadDigestMismatch(path~, expected~, actual~) =>
          (
            "read-store-mismatch",
            "read digest mismatch for '" + path + "' (expected=" + expected + ", actual=" + actual + ")",
          )
        @ev.UndeclaredAxiom(goal~, axiom~) =>
          (
            "trust-catalog-rejected",
            "undeclared axiom '" + axiom + "' on goal '" + goal + "'",
          )
        @ev.UndeclaredAssumption(goal~, assumption~) =>
          (
            "trust-catalog-rejected",
            "undeclared assumption '" + assumption + "' on goal '" + goal + "'",
          )
        @ev.ReceiptSelfDigestMismatch(expected~, actual~) =>
          (
            "unverified-proof-run",
            "receipt self-digest mismatch (expected=" + expected + ", actual=" + actual + ")",
          )
        @ev.AttachmentMissing(a) =>
          ("unverified-proof-run", "attachment missing: " + a)
        @ev.AttachmentDigestMismatch(name~, expected~, actual~) =>
          (
            "unverified-proof-run",
            "attachment digest mismatch for '" + name + "' (expected=" + expected + ", actual=" + actual + ")",
          )
        _ => ("unverified-proof-run", "libs/evidence GateVerifier rejection")
      }
      return Err(
        "W2-11[" +
        tag +
        "]: libs/evidence GateVerifier rejected proof run receipt: " +
        detail,
      )
    }
  }
  if ev.proof_run_envelope_sha256 != run.expected_envelope_sha256 {
    return Err(
      "W2-11[envelope-digest-mismatch]: evidence proof_run_envelope_sha256 '" +
      ev.proof_run_envelope_sha256 +
      "' != independent expected_envelope_sha256 '" +
      run.expected_envelope_sha256 +
      "'",
    )
  }
  let ev_rec = verified_rec.receipt()
  if ev_rec.receipt_sha256() != ev.proof_run_receipt_sha256 {
    return Err(
      "W2-11[unverified-proof-run]: proof_run_receipt_sha256 does not match verified ReceiptV2 seal",
    )
  }
  if ev_rec.kind() != @ev.ReceiptKind::Evidence ||
    ev_rec.issuer().role != @ev.IssuerRole::BackendLane ||
    dp_is_blank(ev_rec.issuer().id) {
    return Err(
      "W2-11[unverified-proof-run]: proof run receipt must be kind='evidence' from backend-lane issuer",
    )
  }
  if ev_rec.result() != @ev.EvidenceStatus::Proved {
    return Err(
      "W2-11[unverified-proof-run]: proof run ReceiptV2 result must be 'proved'",
    )
  }
  if ev_rec.evidence_level() != @ev.EvidenceLevel::L2 &&
    ev_rec.evidence_level() != @ev.EvidenceLevel::L3 {
    return Err(
      "W2-11[unverified-proof-run]: proof run ReceiptV2 level must be L2 or L3",
    )
  }
  if ev_rec.dirty_count() != 0 {
    return Err(
      "W2-11[unverified-proof-run]: dirty proof run ReceiptV2 rejected",
    )
  }
  if ev_rec.tree() != expected_tree_sha {
    return Err(
      "W2-11[tree-oid-mismatch]: embedded ReceiptV2 tree '" +
      ev_rec.tree() +
      "' != current tree '" +
      expected_tree_sha +
      "'",
    )
  }
  if ev_rec.row() != ev.row_id {
    return Err(
      "W2-11[unverified-proof-run]: embedded ReceiptV2 row '" +
      ev_rec.row() +
      "' != evidence row '" +
      ev.row_id +
      "'",
    )
  }
  if t08_is_synthetic_case_toolchain_digest(ev_rec.toolchain_digest()) ||
    ev_rec.toolchain_digest() != expected_toolchain_digest {
    return Err(
      "W2-11[toolchain-digest-mismatch]: ReceiptV2 toolchain_digest '" +
      ev_rec.toolchain_digest() +
      "' != expected toolchain.lock digest '" +
      expected_toolchain_digest +
      "'",
    )
  }
  let prov = ev_rec.provenance()
  if prov.exit_code != 0 {
    return Err(
      "W2-11[synthetic-provenance]: proof run ReceiptV2 exit_code must be 0 (got " +
      prov.exit_code.to_string() +
      ")",
    )
  }
  if !t08_is_valid_non_epoch_utc_timestamp(prov.started_at) ||
    !t08_is_valid_non_epoch_utc_timestamp(prov.finished_at) ||
    !t08_utc_prefix_leq(prov.started_at, prov.finished_at) {
    return Err(
      "W2-11[synthetic-provenance]: proof run ReceiptV2 timestamps ('" +
      prov.started_at +
      "' .. '" +
      prov.finished_at +
      "') must be real non-epoch UTC timestamps",
    )
  }
  if dp_is_blank(prov.tool) || prov.command.length() < 2 {
    return Err(
      "W2-11[synthetic-provenance]: proof run ReceiptV2 missing real prover command provenance",
    )
  }
  let mut rec_target = ""
  let mut rec_src_dig = ""
  let mut rec_proof_src_path = ""
  let mut rec_proof_src_dig = ""
  let rec_cases : Array[String] = []
  for slot in ev_rec.extensions() {
    if slot.key == "x-case-proof-target" {
      match slot.value {
        @ev.ExtString(s) => rec_target = s
        _ => ()
      }
    } else if slot.key == "x-case-source-digest" {
      match slot.value {
        @ev.ExtString(s) => rec_src_dig = s
        _ => ()
      }
    } else if slot.key == "x-case-proof-source" {
      match slot.value {
        @ev.ExtString(s) => rec_proof_src_path = s.trim().to_owned()
        _ => ()
      }
    } else if slot.key == "x-case-proof-source-digest" {
      match slot.value {
        @ev.ExtString(s) => rec_proof_src_dig = s.trim().to_owned()
        _ => ()
      }
    } else if slot.key == "x-case-verified-cases" {
      match slot.value {
        @ev.ExtStringArray(arr) =>
          for c in arr {
            rec_cases.push(c.trim().to_owned())
          }
        _ => ()
      }
    }
  }
  if rec_target != ev.proof_target {
    return Err(
      "W2-11[unverified-proof-run]: ReceiptV2 x-case-proof-target '" +
      rec_target +
      "' != evidence proof_target '" +
      ev.proof_target +
      "'",
    )
  }
  if rec_src_dig != expected_source_digest {
    return Err(
      "W2-11[source-digest-mismatch]: ReceiptV2 x-case-source-digest '" +
      rec_src_dig +
      "' != current source_digest '" +
      expected_source_digest +
      "'",
    )
  }
  if !t08_is_proof_source_path(rec_proof_src_path) ||
    !dp_is_lower_hex_64(rec_proof_src_dig) ||
    rec_proof_src_dig == expected_source_digest {
    return Err(
      "W2-11[missing-proof-source-read]: ReceiptV2 must bind a real proof source artifact via x-case-proof-source and x-case-proof-source-digest",
    )
  }
  let mut read_ledger_ok = false
  let mut read_proof_src_ok = false
  for rd in ev_rec.reads() {
    if rd.sha256 == expected_source_digest {
      read_ledger_ok = true
    }
    if rd.path == rec_proof_src_path && rd.sha256 == rec_proof_src_dig {
      read_proof_src_ok = true
    }
  }
  if !read_ledger_ok {
    return Err(
      "W2-11[source-digest-mismatch]: embedded ReceiptV2 reads[] does not bind current source_digest '" +
      expected_source_digest +
      "'",
    )
  }
  if !read_proof_src_ok {
    return Err(
      "W2-11[missing-proof-source-read]: embedded ReceiptV2 reads[] does not bind proof source '" +
      rec_proof_src_path +
      "' with digest '" +
      rec_proof_src_dig +
      "'",
    )
  }
  match read_store.get_raw(rec_proof_src_path) {
    Some(proof_bytes) =>
      if !t08_proof_source_declares_exact_qualified_target(
          proof_bytes,
          rec_proof_src_path,
          ev.proof_target,
        ) {
        return Err(
          "W2-11[proof-target-not-in-source]: proof source '" +
          rec_proof_src_path +
          "' does not declare exact qualified target '" +
          ev.proof_target +
          "'",
        )
      }
    None =>
      return Err(
        "W2-11[read-store-mismatch]: proof source '" +
        rec_proof_src_path +
        "' unavailable in ReadStore",
      )
  }
  if run.prover_exit_code != 0 {
    return Err(
      "W2-11[missing-independent-prover-run]: independent prover run failed with exit code " +
      run.prover_exit_code.to_string() +
      " for row '" +
      ev.row_id +
      "' target '" +
      ev.proof_target +
      "'",
    )
  }
  if !run.axioms_clean {
    return Err(
      "W2-11[missing-independent-prover-run]: independent prover run failed TrustCatalog axiom check (trust-catalog-rejected) for row '" +
      ev.row_id +
      "' target '" +
      ev.proof_target +
      "'",
    )
  }
  if rec_proof_src_path != run.proof_source_path ||
    rec_proof_src_dig != run.proof_source_sha256 {
    return Err(
      "W2-11[missing-independent-prover-run]: independent prover run proof source ('" +
      run.proof_source_path +
      "' @ '" +
      run.proof_source_sha256 +
      "') != receipt proof source ('" +
      rec_proof_src_path +
      "' @ '" +
      rec_proof_src_dig +
      "')",
    )
  }
  let verified_cases : Array[String] = []
  let rejected_case_claims : Array[String] = []
  for cn in ev.named_cases {
    let trimmed = cn.trim().to_owned()
    if t08_is_wildcard_case_token(trimmed) {
      return Err(
        "W2-11: wildcard case token '" +
        trimmed +
        "' forbidden in verified case evidence",
      )
    }
    if !rec_cases.contains(trimmed) {
      rejected_case_claims.push(
        "W2-11[unverified-case]: case '" +
        trimmed +
        "' is not present in verified ReceiptV2 x-case-verified-cases",
      )
      continue
    }
    if !run.verified_cases.contains(trimmed) {
      rejected_case_claims.push(
        "W2-11[unverified-case-claim]: case '" +
        trimmed +
        "' claimed for row '" +
        ev.row_id +
        "' target '" +
        ev.proof_target +
        "' was not verified by independent prover run",
      )
      continue
    }
    if !verified_cases.contains(trimmed) {
      verified_cases.push(trimmed)
    }
  }
  Ok((verified_cases, rejected_case_claims))
}

///|
/// Decode and verify the outer seal of a `VerifiedCaseProofEvidence` JSON record
/// (`W2-11`). Full ReceiptV2 issuer/envelope/read-store/trust-catalog verification
/// runs exclusively through `libs/evidence` `GateVerifier::ingest_receipt_bytes`
/// inside `extract_document_case_coverage`.
pub fn decode_verified_case_evidence_json(
  raw : String,
) -> Result[VerifiedCaseProofEvidence, String] {
  let parsed = @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err("W2-11: invalid JSON in verified case evidence")
  }
  guard parsed is Object(m) else {
    return Err("W2-11: verified case evidence root must be a JSON object")
  }
  let schema = match t08_req_json_str(m, "schema") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if schema != Q04_EVIDENCE_SCHEMA_V2 {
    return Err(
      "W2-11: verified case evidence schema must be '" +
      Q04_EVIDENCE_SCHEMA_V2 +
      "' (got '" +
      schema +
      "')",
    )
  }
  let row_id = match t08_req_json_str(m, "row_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let proof_target = match t08_req_json_str(m, "proof_target") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let named_cases : Array[String] = []
  match m.get("named_cases") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) => named_cases.push(s)
          _ =>
            return Err("W2-11: verified case evidence named_cases must be strings")
        }
      }
    _ => return Err("W2-11: verified case evidence missing named_cases array")
  }
  let verdict_raw = match t08_req_json_str(m, "verdict") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let verdict = match parse_evidence_verdict(verdict_raw) {
    Some(v) => v
    None =>
      return Err(
        "W2-11: verified case evidence verdict '" +
        verdict_raw +
        "' is outside the 10-word vocabulary",
      )
  }
  let tree_sha = match t08_req_json_str(m, "tree_sha") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let source_digest = match t08_req_json_str(m, "source_digest") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let proof_run_receipt_sha256 = match
    t08_req_json_str(m, "proof_run_receipt_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let proof_run_envelope_sha256 = match
    t08_req_json_str(m, "proof_run_envelope_sha256") {
    Ok(v) => v
    Err(_) =>
      return Err(
        "W2-11[envelope-digest-missing]: missing required field 'proof_run_envelope_sha256'",
      )
  }
  let proof_run_receipt_json = match
    t08_req_json_str(m, "proof_run_receipt_json") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let evidence_sha256 = match t08_req_json_str(m, "evidence_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ev : VerifiedCaseProofEvidence = {
    schema,
    row_id,
    proof_target,
    named_cases,
    verdict,
    tree_sha,
    source_digest,
    proof_run_receipt_sha256,
    proof_run_envelope_sha256,
    proof_run_receipt_json,
    evidence_sha256,
  }
  let computed = compute_verified_case_evidence_sha256(ev)
  if !dp_is_lower_hex_64(ev.evidence_sha256) || ev.evidence_sha256 != computed {
    return Err(
      "W2-11: verified case evidence SHA-256 mismatch (claimed='" +
      ev.evidence_sha256 +
      "', computed='" +
      computed +
      "')",
    )
  }
  if dp_is_blank(ev.proof_run_receipt_json) ||
    !dp_is_lower_hex_64(ev.proof_run_receipt_sha256) ||
    !dp_is_lower_hex_64(ev.proof_run_envelope_sha256) {
    return Err(
      "W2-11[unverified-proof-run]: missing ReceiptV2 payload or digest bindings",
    )
  }
  Ok(ev)
}

///|
fn t08_is_wildcard_case_token(raw : String) -> Bool {
  let c = raw.trim().to_owned()
  c == "" || c == "*" || c == "all" || c == "ALL" || c == "..."
}

///|
/// Extract `RowCase` and `CoveringProofCredit` records from a checked MARS
/// document (`x-case.name` and `x-case.proof`) and compute per-row-case coverage
/// (`Q14-21`, `Q14-22`, `W2-11`).
///
/// Strictly enforces on BOTH audit and external-evidence paths (ZERO audit-only
/// wildcard case fallback!):
/// - exact verified case set (`verified_cases` must explicitly contain EVERY claimed case);
/// - exact current git tree OID equality (`ev.tree_sha == expected_tree_sha`);
/// - exact source digest equality (`ev.source_digest == expected_source_digest`);
/// - cryptographically verified `ReceiptV2` proof-run binding.
pub fn extract_document_case_coverage(
  res : CheckResult,
  verified_evidence? : Array[VerifiedCaseProofEvidence] = [],
  expected_tree_sha? : String = "",
  expected_source_digest? : String = "",
  expected_toolchain_digest? : String = "",
  gate_verifier? : @ev.GateVerifier? = None,
  read_store? : @ev.ReadStore? = None,
  attachment_store? : @ev.AttachmentStore? = None,
  independent_prover_runs? : Array[IndependentCaseProverRun] = [],
) -> CaseCoverageReport {
  let extra_rejections : Array[String] = []
  let has_valid_current_tree = t08_is_valid_tree_oid(expected_tree_sha)
  let has_valid_source_dig = dp_is_lower_hex_64(expected_source_digest)
  let has_valid_tc_dig = t08_is_valid_toolchain_digest(expected_toolchain_digest) &&
    !t08_is_synthetic_case_toolchain_digest(expected_toolchain_digest)
  if !has_valid_current_tree {
    extra_rejections.push(
      "W2-11[tree-oid-mismatch]: missing or invalid current git tree OID '" +
      expected_tree_sha +
      "'",
    )
  }
  if !has_valid_source_dig {
    extra_rejections.push(
      "W2-11[source-digest-mismatch]: missing or invalid current source digest '" +
      expected_source_digest +
      "'",
    )
  }
  if !has_valid_tc_dig {
    extra_rejections.push(
      "W2-11[toolchain-digest-mismatch]: missing or synthetic expected toolchain.lock digest '" +
      expected_toolchain_digest +
      "'",
    )
  }
  let att_store = match attachment_store {
    Some(s) => s
    None => @ev.AttachmentStore::new()
  }
  // Sealed VerifiedCaseProofEvidence records bind the EXACT triple `(row_id, proof_target, case_name)`
  // ONLY when verified through independent `libs/evidence` `GateVerifier::ingest_receipt_bytes`
  // (`IssuerRegistry`, `TrustCatalog`, envelope SHA-256, `ReadStore`, `AttachmentStore`),
  // real `toolchain.lock` digest, live git tree OID, non-epoch prover provenance, and real proof source!
  // NO audit-only wildcard case fallback is permitted!
  let verified_triple_set : Map[String, Bool] = Map([])
  match (gate_verifier, read_store) {
    (Some(gv), Some(rs)) =>
      if has_valid_current_tree && has_valid_source_dig && has_valid_tc_dig {
        for ev in verified_evidence {
          match
            t08_verify_case_proof_run(
              ev,
              expected_tree_sha,
              expected_source_digest,
              expected_toolchain_digest,
              gv,
              rs,
              att_store,
              independent_prover_runs,
            ) {
            Ok((valid_cases, rejected_case_claims)) => {
              let pair_key = ev.row_id + "\u0000" + ev.proof_target
              for cn in valid_cases {
                verified_triple_set[pair_key + "\u0000" + cn] = true
              }
              for rej in rejected_case_claims {
                extra_rejections.push(rej)
              }
            }
            Err(reason) => extra_rejections.push(reason)
          }
        }
      }
    (None, _) =>
      extra_rejections.push(
        "W2-11[missing-gate-verifier]: independent libs/evidence GateVerifier (IssuerRegistry + TrustCatalog) is required",
      )
    (_, None) =>
      extra_rejections.push(
        "W2-11[missing-read-store]: trusted libs/evidence ReadStore for ledger and proof sources is required",
      )
  }

  let cases : Array[RowCase] = []
  let proofs : Array[CoveringProofCredit] = []
  for rb in res.resolved_blocks {
    let rid = rb.qualified_id
    for f in rb.block.fields {
      if f.key == "x-case.name" && !f.raw_args.is_empty() {
        let cname = strip_delims(f.raw_args[0])
        cases.push({ row_id: rid, case_name: cname, description: "" })
      } else if f.key == "x-case.proof" && !f.raw_args.is_empty() {
        let spec = strip_delims(f.raw_args[0])
        let (pid, named) = t08_parse_case_proof_spec(spec)
        let pair_key = rid + "\u0000" + pid
        let verified_cases : Array[String] = []
        let unverified_cases : Array[String] = []
        for cn in named {
          let trimmed = cn.trim().to_owned()
          let not_wild = !t08_is_wildcard_case_token(trimmed)
          let case_authorized = not_wild &&
            verified_triple_set.contains(pair_key + "\u0000" + trimmed)
          let admitted = @proofs.case_proof_binding_admissible(
            true,
            !dp_is_blank(pid),
            case_authorized,
            case_authorized,
            not_wild,
          )
          if admitted {
            verified_cases.push(trimmed)
          } else {
            unverified_cases.push(cn)
          }
        }
        if !verified_cases.is_empty() {
          proofs.push({
            proof_id: pid,
            target_row_id: rid,
            named_cases: verified_cases,
            verified: true,
          })
        }
        if !unverified_cases.is_empty() || named.is_empty() {
          proofs.push({
            proof_id: pid,
            target_row_id: rid,
            named_cases: unverified_cases,
            verified: false,
          })
        }
      }
    }
  }
  let base_rep = compute_case_coverage(cases, proofs)
  if extra_rejections.is_empty() {
    base_rep
  } else {
    let merged_rej : Array[String] = []
    for r in base_rep.rejected_claims {
      merged_rej.push(r)
    }
    for r in extra_rejections {
      merged_rej.push(r)
    }
    { ..base_rep, ok: false, verdict: Failed, rejected_claims: merged_rej }
  }
}

///|
/// Encode a `CaseCoverageReport` to canonical JSON (`Q14-21`, `Q14-22`).
pub fn encode_case_coverage_report_json(rep : CaseCoverageReport) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"ok\":")
  sb.write_string(if rep.ok { "true" } else { "false" })
  sb.write_string(",\"verdict\":")
  sb.write_string(t08_json_escape(rep.verdict.to_wire_string()))
  sb.write_string(",\"total_rows\":")
  sb.write_string(rep.total_rows.to_string())
  sb.write_string(",\"complete_rows\":")
  sb.write_string(rep.complete_rows.to_string())
  sb.write_string(",\"total_cases\":")
  sb.write_string(rep.total_cases.to_string())
  sb.write_string(",\"covered_cases\":")
  sb.write_string(rep.covered_cases.to_string())
  sb.write_string(",\"incomplete_rows\":[")
  for i = 0; i < rep.incomplete_rows.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(rep.incomplete_rows[i]))
  }
  sb.write_string("],\"uncovered_cases\":[")
  for i = 0; i < rep.uncovered_cases.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let pair = rep.uncovered_cases[i]
    sb.write_string("{\"row_id\":")
    sb.write_string(t08_json_escape(pair.0))
    sb.write_string(",\"case_name\":")
    sb.write_string(t08_json_escape(pair.1))
    sb.write_char('}')
  }
  sb.write_string("],\"rejected_claims\":[")
  for i = 0; i < rep.rejected_claims.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t08_json_escape(rep.rejected_claims[i]))
  }
  sb.write_string("],\"rows\":[")
  for ri = 0; ri < rep.row_summaries.length(); ri = ri + 1 {
    if ri > 0 {
      sb.write_char(',')
    }
    let rs = rep.row_summaries[ri]
    sb.write_string("{\"row_id\":")
    sb.write_string(t08_json_escape(rs.row_id))
    sb.write_string(",\"total_cases\":")
    sb.write_string(rs.total_cases.to_string())
    sb.write_string(",\"covered_cases\":")
    sb.write_string(rs.covered_cases.to_string())
    sb.write_string(",\"complete\":")
    sb.write_string(if rs.complete { "true" } else { "false" })
    sb.write_string(",\"cases\":[")
    for ci = 0; ci < rs.cases.length(); ci = ci + 1 {
      if ci > 0 {
        sb.write_char(',')
      }
      let cs = rs.cases[ci]
      sb.write_string("{\"case_name\":")
      sb.write_string(t08_json_escape(cs.case_name))
      sb.write_string(",\"covered\":")
      sb.write_string(if cs.covered { "true" } else { "false" })
      sb.write_string(",\"covering_proofs\":[")
      for pi = 0; pi < cs.covering_proofs.length(); pi = pi + 1 {
        if pi > 0 {
          sb.write_char(',')
        }
        sb.write_string(t08_json_escape(cs.covering_proofs[pi]))
      }
      sb.write_string("]}")
    }
    sb.write_string("]}")
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Detect the pinned `moon prove` / Why3 1.7.2 Bool-lowering type error
/// (`Q14-28`, `Q14-29`):
/// e.g. `This expression has type bool, but is expected to have type int`
/// or `This term has type bool, but is expected to have type int` (default &
/// machine-int preludes).
pub fn is_moon_prove_bool_lowering_error(text : String) -> Bool {
  let low = text.to_lower()
  low.contains("has type bool, but is expected to have type int") ||
  (low.contains("has type bool") && low.contains("expected to have type int"))
}

///|
/// Classify a `moon prove` runner output when handling Bool-lowering type errors
/// or empty prover exits without goals (`Q14-28`).
/// Governed directly by `@proofs.classify_bool_lowering_verdict_code`.
pub fn classify_moon_prove_bool_lowering_outcome(
  goal_id : String,
  diagnostic_text : String,
  empty_exit_without_goals : Bool,
  fallback_verdict : EvidenceVerdict,
) -> MoonProveGoalOutcome {
  let is_bool_err = is_moon_prove_bool_lowering_error(diagnostic_text)
  let fallback_code = evidence_verdict_to_code(fallback_verdict)
  let code = @proofs.classify_bool_lowering_verdict_code(
    is_bool_err, empty_exit_without_goals, fallback_code,
  )
  let verdict = evidence_verdict_from_code(code)
  let reason_code = if is_bool_err {
    MOON_PROVE_BOOL_LOWERING_REASON
  } else if empty_exit_without_goals {
    MOON_PROVE_EMPTY_EXIT_REASON
  } else {
    ""
  }
  {
    goal_id,
    verdict,
    reason_code,
    witness_input: None,
    witness_replay_confirmed: false,
  }
}

///|
/// Containment fixture evaluation verdict for `Q14-28` & `Q14-29`.
#derive(Eq, @debug.Debug)
pub(all) struct BoolLoweringContainmentResult {
  ok : Bool
  verdict : EvidenceVerdict
  defect_detected : Bool
  goal_executed : Bool
  reported_verdict : EvidenceVerdict
  reason_code : String
  message : String
}

///|
/// Evaluate a `moon prove` Bool-lowering containment fixture run (`Q14-28`, `Q14-29`):
/// Passes ONLY when the fixture actually triggered the Bool-lowering defect,
/// executed the goal (no silent skip), and observed exact verdict `tool-error`
/// (NEVER `proved`, `passed`, or `unknown`).
/// Governed directly by `@proofs.bool_lowering_containment_admissible`.
pub fn evaluate_bool_lowering_containment_fixture(
  raw_output : String,
  goal_executed : Bool,
  reported_verdict : EvidenceVerdict,
  reported_reason_code : String,
) -> BoolLoweringContainmentResult {
  let defect_detected = is_moon_prove_bool_lowering_error(raw_output)
  let admissible = @proofs.bool_lowering_containment_admissible(
    defect_detected,
    goal_executed,
    evidence_verdict_to_code(reported_verdict),
  )
  let ok = defect_detected &&
    admissible &&
    reported_reason_code == MOON_PROVE_BOOL_LOWERING_REASON
  let message = if ok {
    "Q14-29: Bool-lowering containment fixture triggered defect and observed exact verdict 'tool-error'"
  } else if !defect_detected {
    "Q14-29 violation: containment fixture did not trigger pinned Bool-lowering type error"
  } else if !goal_executed {
    "Q14-29 violation: runner silently skipped Bool-lowering containment goal"
  } else if reported_verdict != ToolError {
    "Q14-28 violation: runner reported illegal verdict '" +
    reported_verdict.to_wire_string() +
    "' on Bool-lowering defect (expected 'tool-error')"
  } else {
    "Q14-28 violation: missing reason_code '" +
    MOON_PROVE_BOOL_LOWERING_REASON +
    "' (got '" +
    reported_reason_code +
    "')"
  }
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    defect_detected,
    goal_executed,
    reported_verdict,
    reason_code: reported_reason_code,
    message,
  }
}
