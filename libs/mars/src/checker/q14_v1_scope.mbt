///|
/// Silverfire v1.0.0 Scope Freeze Gate, Disabled-Path Refusal, Core Zero-Crypto
/// Closure Check, Clean-Install Build Gate, Crypto Pack 6-Stage Wireup, and
/// Non-Crypto Example Stages 1-4 + Stage 5 EasyCrypt Spec Gates
/// (`Q14-01`..`Q14-08`, `Q14-10`, `Q14-11`).
///
/// Design invariants (Wave 1-2 audit lessons):
/// - Expected digests (`expected_min_set_sha256`, `expected_envelope_sha256`,
///   `expected_tree_oid`, `expected_toolchain_digest`) are ALWAYS out-of-band
///   parameters and NEVER derived from the submitted file or receipt under check.
/// - Every `ReceiptV2` is ingested strictly through `libs/evidence`
///   `GateVerifier::ingest_receipt_bytes`.
/// - Zero fallback borrowing of evidence across requirement IDs or stale trees.
/// - Every gate decision is governed by the dual-prelude `moon prove` kernel in
///   `hoskinson/agentic_mars/src/checker/proofs` (ZERO ignored `@proofs.*` calls).

///|
pub const V1_CANONICAL_MIN_REQ_SET_COUNT : Int = 121

///|
pub const V1_CANONICAL_MIN_REQ_SET_SHA256 : String = "fbe51f99bec9f18df5ed910da30bd297090e8d738323c8ab89d327fe5d93c894"

///|
/// Canonical 10 shipped Silverfire v1.0.0 core module directories under `libs/`
/// (`Q06-01`, `Q10-07`, `Q14-11`; `spec/SILVERFIRE.mars:3327` records that
/// `libs/silverfire_mt_web` remains outside core in v1.0.0).
pub fn default_v1_shipped_core_dirs() -> Array[String] {
  [
    "libs/mars",
    "libs/evidence",
    "libs/identity",
    "libs/toolchain",
    "libs/formal_bridge",
    "libs/coordinator",
    "libs/cells",
    "libs/silverfire_mt",
    "libs/silverfire_ct",
    "libs/silverfire_cat",
  ]
}

///|
/// Canonical 7 stage checkpoints for the 6-stage crypto pipeline (`Q14-07`).
pub fn v1_crypto_six_stage_ids() -> Array[String] {
  [
    "stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b", "stage-5", "stage-6",
  ]
}

///|
/// Canonical 5 stage checkpoints for the non-crypto example stages 1..4 (`Q14-08`).
pub fn v1_noncrypto_stage1to4_ids() -> Array[String] {
  ["stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b"]
}

///|
fn q14_normalize_sha256(raw : String) -> String {
  @ev.extract_sha256_hex(raw.trim().to_owned()).to_lower()
}

///|
fn q14_ext_string(r : @ev.ReceiptV2, key : String) -> String? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtString(s) => return Some(s)
        @ev.ExtBool(b) => return Some(if b { "true" } else { "false" })
        @ev.ExtInt(n) => return Some(n.to_string())
        @ev.ExtStringArray(xs) => return Some(xs.join(","))
      }
    }
  }
  None
}

///|
fn q14_ext_string_array(r : @ev.ReceiptV2, key : String) -> Array[String]? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtStringArray(xs) => return Some(xs)
        _ => return None
      }
    }
  }
  None
}

///|
/// SF90-05: Parse the canonical evidence self-digest (`receipt_sha256`) to
/// envelope hash (`envelope_sha256`) association from gate receipt extensions.
/// Primary format emitted by `libs/coordinator`:
///   `x-stage.evidence-envelopes = ["<receipt_sha256>=<envelope_sha256>", ...]`
/// Single-receipt shorthand (when `x-stage.evidence-envelopes` is absent):
///   `x-stage.evidence-sha256` + `x-stage.evidence-envelope-sha256`
fn q14_parse_gate_evidence_envelope_map(
  r : @ev.ReceiptV2,
) -> Result[Map[String, String], String] {
  let out : Map[String, String] = Map([])
  let seen_envs : Map[String, String] = Map([])
  match q14_ext_string_array(r, "x-stage.evidence-envelopes") {
    Some(entries) => {
      if entries.is_empty() {
        return Err("empty x-stage.evidence-envelopes extension")
      }
      for entry in entries {
        match entry.split_once("=") {
          None =>
            return Err(
              "malformed x-stage.evidence-envelopes entry '" +
              entry +
              "' (expected <receipt_sha256>=<envelope_sha256>)",
            )
          Some((lhs_v, rhs_v)) => {
            let self_sha = q14_normalize_sha256(lhs_v.to_owned())
            let env_sha = q14_normalize_sha256(rhs_v.to_owned())
            if !@ev.is_raw_sha256_hex(self_sha) || !@ev.is_raw_sha256_hex(env_sha) {
              return Err(
                "invalid sha256 in x-stage.evidence-envelopes entry '" +
                entry +
                "'",
              )
            }
            if self_sha == env_sha {
              return Err(
                "SF90-05 evidence self-digest and envelope digest must be distinct (got identical '" +
                self_sha +
                "')",
              )
            }
            match out.get(self_sha) {
              Some(prev) if prev != env_sha =>
                return Err(
                  "conflicting envelope mappings for evidence receipt_sha256 '" +
                  self_sha +
                  "'",
                )
              _ => ()
            }
            match seen_envs.get(env_sha) {
              Some(prev) if prev != self_sha =>
                return Err(
                  "duplicate envelope digest '" +
                  env_sha +
                  "' mapped to multiple receipt_sha256 values",
                )
              _ => ()
            }
            out[self_sha] = env_sha
            seen_envs[env_sha] = self_sha
          }
        }
      }
      Ok(out)
    }
    None => {
      let self_opt = q14_ext_string(r, "x-stage.evidence-sha256")
      let env_opt = q14_ext_string(r, "x-stage.evidence-envelope-sha256")
      match (self_opt, env_opt) {
        (Some(s_raw), Some(e_raw)) => {
          let self_sha = q14_normalize_sha256(s_raw)
          let env_sha = q14_normalize_sha256(e_raw)
          if !@ev.is_raw_sha256_hex(self_sha) || !@ev.is_raw_sha256_hex(env_sha) {
            return Err(
              "invalid sha256 in x-stage.evidence-sha256 / x-stage.evidence-envelope-sha256",
            )
          }
          if self_sha == env_sha {
            return Err(
              "SF90-05 evidence self-digest and envelope digest must be distinct (got identical '" +
              self_sha +
              "')",
            )
          }
          out[self_sha] = env_sha
          Ok(out)
        }
        _ =>
          Err(
            "SF90-05 gate receipt missing x-stage.evidence-envelopes (mapping receipt_sha256=envelope_sha256)",
          )
      }
    }
  }
}

///|
fn q14_is_generic_dummy_token(raw : String) -> Bool {
  let low = raw.trim().to_owned().to_lower()
  low == "" ||
  low == "test" ||
  low == "dummy" ||
  low == "mock" ||
  low == "smoke" ||
  low == "stub" ||
  low == "fake" ||
  low == "placeholder" ||
  low == "noop" ||
  low == "unknown" ||
  low == "generic" ||
  low == "synthetic"
}

///|
fn q14_basename(raw : String) -> String {
  let s = raw.trim().to_owned()
  if s == "" {
    return ""
  }
  let mut last_sep = -1
  let chars = s.to_array()
  for i in 0..<chars.length() {
    if chars[i] == '/' || chars[i] == '\\' {
      last_sep = i
    }
  }
  if last_sep < 0 {
    return s
  }
  let sb = StringBuilder(capacity=chars.length() - last_sep)
  for i in (last_sep + 1)..<chars.length() {
    sb.write_char(chars[i])
  }
  sb.to_string().trim().to_owned()
}

///|
fn q14_split_ws_tokens(raw : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder(capacity=32)
  for ch in raw {
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      let tok = cur.to_string()
      if tok != "" {
        out.push(tok)
        cur.reset()
      }
    } else {
      cur.write_char(ch)
    }
  }
  let last = cur.to_string()
  if last != "" {
    out.push(last)
  }
  out
}

///|
fn q14_clean_argv(cmd : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for tok in cmd {
    let t = tok.trim().to_owned()
    if t != "" {
      out.push(t)
    }
  }
  out
}

///|
fn q14_is_version_or_help_token(tok : String) -> Bool {
  let low = tok.trim().to_owned().to_lower()
  low == "version" ||
  low == "--version" ||
  low == "-version" ||
  low == "-v" ||
  low == "help" ||
  low == "--help" ||
  low == "-h"
}

///|
fn q14_has_version_or_help_token(tokens : Array[String]) -> Bool {
  tokens.iter().any(q14_is_version_or_help_token)
}

///|
fn q14_command_matches_check_command(
  cmd_tokens : Array[String],
  check_tokens : Array[String],
  tool : String,
) -> Bool {
  if cmd_tokens.length() < 2 || check_tokens.length() < 2 {
    return false
  }
  if q14_has_version_or_help_token(cmd_tokens) ||
    q14_has_version_or_help_token(check_tokens) {
    return false
  }
  let tool_base = q14_basename(tool)
  let cmd0_base = q14_basename(cmd_tokens[0])
  let chk0_base = q14_basename(check_tokens[0])
  if tool_base == "" ||
    q14_is_generic_dummy_token(tool_base) ||
    cmd0_base != tool_base ||
    chk0_base != cmd0_base {
    return false
  }
  if cmd_tokens[1] != check_tokens[1] {
    return false
  }
  if cmd_tokens.length() > check_tokens.length() {
    return false
  }
  for i in 1..<cmd_tokens.length() {
    if cmd_tokens[i] != check_tokens[i] {
      return false
    }
  }
  true
}

///|
fn q14_is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn q14_is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn q14_is_ascii_alnum(ch : Char) -> Bool {
  q14_is_ascii_alpha(ch) || q14_is_ascii_digit(ch)
}

///|
fn q14_extract_token_path_candidate(tok : String) -> String {
  let t = tok.trim().to_owned()
  if t == "" {
    return ""
  }
  if t.has_prefix("-") {
    let chars = t.to_array()
    for i in 0..<chars.length() {
      if chars[i] == '=' {
        let sb = StringBuilder(capacity=chars.length() - i)
        for j in (i + 1)..<chars.length() {
          sb.write_char(chars[j])
        }
        return sb.to_string().trim().to_owned()
      }
    }
    return ""
  }
  t
}

///|
fn q14_has_raw_traversal_or_backslash(raw : String) -> Bool {
  let s = raw.trim().to_owned()
  if s.contains("\\") {
    return true
  }
  for part in s.split("/") {
    if part.to_owned() == ".." {
      return true
    }
  }
  false
}

///|
fn q14_token_has_raw_traversal_or_backslash(tok : String) -> Bool {
  if q14_has_raw_traversal_or_backslash(tok) {
    return true
  }
  let cand = q14_extract_token_path_candidate(tok)
  cand != "" && q14_has_raw_traversal_or_backslash(cand)
}

///|
fn q14_tokens_have_path_traversal(tokens : Array[String]) -> Bool {
  tokens.iter().any(q14_token_has_raw_traversal_or_backslash)
}

///|
fn q14_has_windows_drive_prefix(s : String) -> Bool {
  let chars = s.to_array()
  chars.length() >= 2 && q14_is_ascii_alpha(chars[0]) && chars[1] == ':'
}

///|
fn q14_normalize_rel_path(raw : String) -> String? {
  let s = raw.trim().to_owned()
  if s == "" ||
    s.contains("\\") ||
    s.has_prefix("/") ||
    q14_has_windows_drive_prefix(s) {
    return None
  }
  let segs : Array[String] = []
  for part_v in s.split("/") {
    let part = part_v.to_owned()
    if part == ".." {
      return None
    }
    if part == "" || part == "." {
      continue
    }
    segs.push(part)
  }
  if segs.is_empty() {
    return None
  }
  Some(segs.join("/"))
}

///|
fn q14_extract_req_ids_from_token(tok : String) -> Array[String] {
  let out : Array[String] = []
  let chars = tok.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    let is_q = chars[i] == 'Q' || chars[i] == 'q'
    let left_ok = i == 0 || !q14_is_ascii_alnum(chars[i - 1])
    if is_q && left_ok {
      let mut j = i + 1
      while j < n && q14_is_ascii_digit(chars[j]) {
        j += 1
      }
      if j > i + 1 && j < n && chars[j] == '-' {
        let mut k = j + 1
        while k < n && q14_is_ascii_digit(chars[k]) {
          k += 1
        }
        let right_ok = k == n ||
          (!q14_is_ascii_alnum(chars[k]) && chars[k] != '-')
        if k > j + 1 && right_ok {
          let sb = StringBuilder(capacity=k - i)
          for p in i..<k {
            sb.write_char(chars[p])
          }
          out.push(sb.to_string())
          i = k
          continue
        }
      }
    }
    i += 1
  }
  out
}

///|
fn q14_tokens_have_foreign_req_id(
  tokens : Array[String],
  expected_row_id : String,
) -> String? {
  let exp_upper = expected_row_id.trim().to_owned().to_upper()
  for tok in tokens {
    for id in q14_extract_req_ids_from_token(tok) {
      if id.to_upper() != exp_upper {
        return Some(id)
      }
    }
  }
  None
}

///|
fn q14_tokens_target_row_id(
  tokens : Array[String],
  expected_row_id : String,
) -> Bool {
  let exp = expected_row_id.trim().to_owned()
  if exp == "" {
    return false
  }
  match q14_tokens_have_foreign_req_id(tokens, exp) {
    Some(_) => return false
    None => ()
  }
  for i in 1..<tokens.length() {
    let tok = tokens[i]
    for id in q14_extract_req_ids_from_token(tok) {
      if id == exp {
        return true
      }
    }
    if tok == exp ||
      tok == "requirement:" + exp ||
      tok.has_suffix("=" + exp) ||
      tok.has_suffix("=requirement:" + exp) {
      return true
    }
  }
  false
}

///|
fn q14_expected_moon_package_name(expected_pkg : String) -> String? {
  match expected_pkg {
    "libs/silverfire_mt" => Some("hoskinson/silverfire_mt")
    "libs/silverfire_mt_web" => Some("hoskinson/silverfire_mt_web")
    _ => None
  }
}

///|
fn q14_is_allowed_moon_target(val : String) -> Bool {
  val == "native" ||
  val == "wasm" ||
  val == "wasm-gc" ||
  val == "js" ||
  val == "llvm" ||
  val == "all"
}

///|
fn q14_is_positive_decimal_int(raw : String) -> Bool {
  let chars = raw.to_array()
  if chars.is_empty() || chars.length() > 9 {
    return false
  }
  if chars[0] < '1' || chars[0] > '9' {
    return false
  }
  for i in 1..<chars.length() {
    if !q14_is_ascii_digit(chars[i]) {
      return false
    }
  }
  true
}

///|
fn q14_is_safe_non_input_option_val(
  val : String,
  allow_leading_dash : Bool,
) -> Bool {
  if val == "" ||
    q14_has_raw_traversal_or_backslash(val) ||
    q14_has_windows_drive_prefix(val) {
    return false
  }
  if !allow_leading_dash && val.has_prefix("-") {
    return false
  }
  true
}

///|
fn q14_path_targets_libs_dir(val : String) -> Bool {
  if val == "libs" ||
    val.has_prefix("libs/") ||
    val.contains("/libs/") ||
    val.has_suffix("/libs") {
    return true
  }
  match q14_normalize_rel_path(val) {
    Some(norm) => norm == "libs" || norm.has_prefix("libs/")
    None => false
  }
}

///|
fn q14_split_flag_eq(tok : String) -> (String, String?) {
  let chars = tok.to_array()
  for i in 0..<chars.length() {
    if chars[i] == '=' {
      let k = StringBuilder(capacity=i)
      for a in 0..<i {
        k.write_char(chars[a])
      }
      let v = StringBuilder(capacity=chars.length() - i - 1)
      for b in (i + 1)..<chars.length() {
        v.write_char(chars[b])
      }
      return (k.to_string(), Some(v.to_string()))
    }
  }
  (tok, None)
}

///|
/// Strict allow-list `moon build` CLI parser (`W4-02` fu2):
/// Parses `tokens[2..]` separating zero-arg boolean flags, option-with-operand
/// flags (both `--flag val` and `--flag=val`), and positional operands.
/// Rejects ANY unknown flag, missing operand, path traversal, non-libs
/// positional operand, or command lacking an effective build input targeting
/// `expected_pkg` (never crediting `--target-dir` or other non-input options).
fn q14_parse_moon_build_argv_strict(
  tokens : Array[String],
  expected_pkg : String,
) -> Bool {
  let exp_norm = match q14_normalize_rel_path(expected_pkg) {
    Some(p) if p.has_prefix("libs/") => p
    _ => return false
  }
  if tokens.length() < 3 ||
    q14_basename(tokens[0]) != "moon" ||
    tokens[1] != "build" {
    return false
  }
  let mut saw_frozen = false
  let mut has_valid_build_input = false
  let mut i = 2
  while i < tokens.length() {
    let tok = tokens[i]
    if tok == "" || q14_token_has_raw_traversal_or_backslash(tok) {
      return false
    }
    if tok.has_prefix("-") {
      let (flag, eq_val) = q14_split_flag_eq(tok)
      if flag == "--frozen" ||
        flag == "--deny-warn" ||
        flag == "--release" ||
        flag == "--debug" ||
        flag == "--quiet" ||
        flag == "--verbose" {
        if eq_val is Some(_) {
          return false
        }
        if flag == "--frozen" {
          saw_frozen = true
        }
        i = i + 1
        continue
      }
      let is_known_opt = flag == "--target" ||
        flag == "--target-dir" ||
        flag == "--output-json" ||
        flag == "--warn-list" ||
        flag == "--jobs" ||
        flag == "-j" ||
        flag == "--profile" ||
        flag == "--directory" ||
        flag == "-C" ||
        flag == "--manifest-path" ||
        flag == "--package" ||
        flag == "-p"
      if !is_known_opt {
        return false
      }
      let (opt_val, next_i) = match eq_val {
        Some(v) => (v, i + 1)
        None =>
          if i + 1 < tokens.length() {
            (tokens[i + 1], i + 2)
          } else {
            return false
          }
      }
      if opt_val == "" || q14_has_raw_traversal_or_backslash(opt_val) {
        return false
      }
      if flag == "--target" {
        if !q14_is_allowed_moon_target(opt_val) {
          return false
        }
      } else if flag == "--target-dir" || flag == "--output-json" {
        if !q14_is_safe_non_input_option_val(opt_val, false) ||
          q14_path_targets_libs_dir(opt_val) {
          return false
        }
      } else if flag == "--warn-list" {
        if !q14_is_safe_non_input_option_val(opt_val, true) ||
          opt_val.contains("/") {
          return false
        }
      } else if flag == "--jobs" || flag == "-j" {
        if !q14_is_positive_decimal_int(opt_val) {
          return false
        }
      } else if flag == "--profile" {
        if !q14_is_safe_non_input_option_val(opt_val, false) ||
          opt_val.contains("/") {
          return false
        }
      } else if flag == "--directory" || flag == "-C" {
        match q14_normalize_rel_path(opt_val) {
          Some(norm) if norm == exp_norm => has_valid_build_input = true
          _ => return false
        }
      } else if flag == "--manifest-path" {
        match q14_normalize_rel_path(opt_val) {
          Some(norm) if norm == exp_norm + "/moon.mod" =>
            has_valid_build_input = true
          _ => return false
        }
      } else if flag == "--package" || flag == "-p" {
        match q14_expected_moon_package_name(exp_norm) {
          Some(exp_pkg_name) if opt_val == exp_pkg_name => ()
          _ => return false
        }
      } else {
        return false
      }
      i = next_i
    } else {
      match q14_normalize_rel_path(tok) {
        Some(norm) if norm.has_prefix("libs/") &&
          (norm == exp_norm || norm.has_prefix(exp_norm + "/")) =>
          has_valid_build_input = true
        _ => return false
      }
      i = i + 1
    }
  }
  saw_frozen && has_valid_build_input
}

///|
fn q14_frozen_build_command_valid(
  cmd_tokens : Array[String],
  check_tokens : Array[String],
  tool : String,
  expected_pkg : String,
  reads : Array[@ev.ReadEntry],
  pkg_ext : String?,
  frozen_ext : String?,
) -> Bool {
  if q14_basename(tool) != "moon" {
    return false
  }
  if !q14_command_matches_check_command(cmd_tokens, check_tokens, tool) {
    return false
  }
  if !q14_parse_moon_build_argv_strict(cmd_tokens, expected_pkg) ||
    !q14_parse_moon_build_argv_strict(check_tokens, expected_pkg) {
    return false
  }
  let mod_ok = q14_reads_contain_path(reads, expected_pkg + "/moon.mod")
  let pkg_ext_ok = pkg_ext == Some(expected_pkg)
  let frz_ext_ok = frozen_ext == Some("true")
  pkg_ext_ok && frz_ext_ok && mod_ok
}

///|
fn q14_reads_valid_nonempty(reads : Array[@ev.ReadEntry]) -> Bool {
  if reads.is_empty() {
    return false
  }
  for rd in reads {
    if rd.path.trim().to_owned() == "" {
      return false
    }
    let sha = q14_normalize_sha256(rd.sha256)
    if !@ev.is_raw_sha256_hex(sha) {
      return false
    }
  }
  true
}

///|
fn q14_reads_contain_path(reads : Array[@ev.ReadEntry], target : String) -> Bool {
  let norm_target = match q14_normalize_rel_path(target) {
    Some(t) => t
    None => return false
  }
  for rd in reads {
    let p = rd.path.trim().to_owned()
    if q14_has_raw_traversal_or_backslash(p) {
      continue
    }
    let sha = q14_normalize_sha256(rd.sha256)
    if !@ev.is_raw_sha256_hex(sha) {
      continue
    }
    let matches = match q14_normalize_rel_path(p) {
      Some(norm) => norm == norm_target || norm.has_suffix("/" + norm_target)
      None => p.has_prefix("/") && p.has_suffix("/" + norm_target)
    }
    if matches {
      return true
    }
  }
  false
}

///|
fn q14_receipt_marks_path_disabled(r : @ev.ReceiptV2) -> (Bool, Bool, Bool) {
  let mut dis = false
  let mut stub = false
  let mut omitted = false
  match q14_ext_string(r, "x-release.disabled") {
    Some(s) => if s.to_lower() == "true" { dis = true }
    None => ()
  }
  match q14_ext_string(r, "x-release.stubbed") {
    Some(s) => if s.to_lower() == "true" { stub = true }
    None => ()
  }
  match q14_ext_string(r, "x-release.active") {
    Some(s) => if s.to_lower() == "false" { omitted = true }
    None => ()
  }
  match q14_ext_string(r, "x-release.path_state") {
    Some(s) => {
      let low = s.trim().to_owned().to_lower()
      if low == "disabled" {
        dis = true
      } else if low == "stubbed" {
        stub = true
      } else if low == "omitted" || low == "inactive" {
        omitted = true
      } else if low != "" && low != "enabled" && low != "active" {
        dis = true
      }
    }
    None => ()
  }
  match q14_ext_string(r, "x-v1.path-state") {
    Some(s) => {
      let low = s.trim().to_owned().to_lower()
      if low == "disabled" {
        dis = true
      } else if low == "stubbed" {
        stub = true
      } else if low == "omitted" || low == "inactive" {
        omitted = true
      } else if low != "" && low != "enabled" && low != "active" {
        dis = true
      }
    }
    None => ()
  }
  (dis, stub, omitted)
}

///|
fn q14_push_unique(dst : Array[String], item : String) -> Unit {
  if !dst.contains(item) {
    dst.push(item)
  }
}

///|
/// Parse one on-disk minimum requirement set file (`spec/minimum-requirement-set.txt`)
/// and return `(sorted_unique_ids, raw_file_sha256_hex)`.
/// Fails closed on empty file, duplicate IDs, or whitespace-containing tokens.
pub fn parse_v1_min_requirement_set_bytes(
  raw : Bytes,
) -> Result[(Array[String], String), String] {
  if raw.length() == 0 {
    return Err("Q14-01[missing-min-req-file]: minimum requirement set file is empty")
  }
  let file_sha = @ev.sha256_bytes_hex(raw)
  let txt = @utf8.decode_lossy(raw)
  let ids : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for raw_line in txt.split("\n") {
    let line = raw_line.trim().to_owned()
    if line == "" || line.has_prefix("#") {
      continue
    }
    if line.contains(" ") || line.contains("\t") {
      return Err(
        "Q14-01[missing-min-req-file]: malformed requirement identifier '" +
        line +
        "'",
      )
    }
    if seen.contains(line) {
      return Err(
        "Q14-01[missing-min-req-file]: duplicate requirement identifier '" +
        line +
        "'",
      )
    }
    seen[line] = true
    ids.push(line)
  }
  if ids.is_empty() {
    return Err(
      "Q14-01[missing-min-req-file]: minimum requirement set contains zero identifiers",
    )
  }
  Ok((ids, file_sha))
}

///|
/// Result of verifying the on-disk minimum requirement set against a
/// `GateVerifier`-verified run-open `ReceiptV2` AND an out-of-band
/// council-approved SHA-256 digest (`Q14-01`, `Q14-02`).
#derive(Eq, @debug.Debug)
pub(all) struct V1MinReqSetCheckResult {
  ok : Bool
  verdict : EvidenceVerdict
  req_ids : Array[String]
  file_sha256 : String
  run_open_sha256 : String
  run_open_receipt_sha256 : String
  expected_sha256 : String
  reasons : Array[String]
}

///|
/// Verify `Q14-01` and `Q14-02`:
/// - Reads and parses the single on-disk minimum requirement set file (`min_set_bytes`).
/// - Verifies the run-open `ReceiptV2` strictly via `GateVerifier::ingest_receipt_bytes`
///   using out-of-band `expected_run_open_envelope_sha256`.
/// - Confirms `run_open_binding.min_requirements_sha256` matches the file SHA-256.
/// - Compares BOTH the file SHA-256 AND the run-open receipt's `min_requirements_sha256`
///   against the out-of-band council-approved `expected_min_set_sha256`.
/// - Governed by `@proofs.q14_min_set_digest_admissible`.
pub fn verify_v1_min_requirement_set(
  min_set_bytes : Bytes?,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  expected_min_set_sha256 : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
  expected_tree_oid? : String = "",
  expected_toolchain_digest? : String = "",
  committed_git_min_set_bytes? : Bytes? = None,
  require_committed_git_object? : Bool = false,
) -> V1MinReqSetCheckResult {
  let reasons : Array[String] = []
  let mut file_present = false
  let mut file_digest_valid = false
  let mut req_ids : Array[String] = []
  let mut file_sha = ""
  match min_set_bytes {
    None =>
      reasons.push(
        "Q14-01[missing-min-req-file]: minimum requirement set file is missing",
      )
    Some(raw) =>
      match parse_v1_min_requirement_set_bytes(raw) {
        Ok((ids, sha)) => {
          file_present = true
          req_ids = ids
          file_sha = sha
          file_digest_valid = @ev.is_raw_sha256_hex(sha)
          if ids.length() != V1_CANONICAL_MIN_REQ_SET_COUNT {
            reasons.push(
              "Q14-01[min-req-set-count-mismatch]: minimum requirement set contains " +
              ids.length().to_string() +
              " identifiers; frozen v1.0.0 canonical anchor requires exactly " +
              V1_CANONICAL_MIN_REQ_SET_COUNT.to_string(),
            )
          }
        }
        Err(e) => reasons.push(e)
      }
  }

  let mut run_open_verified = false
  let mut run_open_digest_valid = false
  let mut run_open_sha = ""
  let mut run_open_receipt_sha = ""
  let norm_ro_env = q14_normalize_sha256(expected_run_open_envelope_sha256)
  match run_open_receipt_bytes {
    None =>
      reasons.push(
        "Q14-01[run-open-receipt-unverified]: run-open receipt bytes missing",
      )
    Some(ro_raw) =>
      if !@ev.is_raw_sha256_hex(norm_ro_env) {
        reasons.push(
          "Q14-01[run-open-receipt-unverified]: out-of-band expected_run_open_envelope_sha256 is missing or malformed",
        )
      } else {
        match
          gate_verifier.ingest_receipt_bytes(
            ro_raw,
            attachment_store~,
            expected_envelope_sha256=norm_ro_env,
            read_store~,
          ) {
          Err(e) =>
            reasons.push(
              "Q14-01[run-open-receipt-unverified]: GateVerifier rejected run-open receipt: " +
              @debug.to_string(e),
            )
          Ok(vr) => {
            let r = vr.receipt()
            if r.kind() != @ev.RunOpen {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: expected receipt kind 'run-open', got '" +
                r.kind().as_str() +
                "'",
              )
            } else if r.result() != @ev.Passed ||
              r.provenance().exit_code != 0 {
              reasons.push(
                "Q14-04[failed-run-open]: run-open receipt must have result=='passed' and exit_code==0, got result='" +
                r.result().as_str() +
                "' exit_code=" +
                r.provenance().exit_code.to_string(),
              )
            } else if r.dirty_count() != 0 {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: run-open receipt has non-zero dirty_count",
              )
            } else if expected_tree_oid != "" && r.tree() != expected_tree_oid {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: run-open receipt tree '" +
                r.tree() +
                "' does not match expected tree '" +
                expected_tree_oid +
                "'",
              )
            } else if expected_toolchain_digest != "" &&
              r.toolchain_digest() != expected_toolchain_digest {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: run-open receipt toolchain_digest '" +
                r.toolchain_digest() +
                "' does not match expected '" +
                expected_toolchain_digest +
                "'",
              )
            } else {
              run_open_verified = true
              run_open_receipt_sha = r.receipt_sha256()
              match r.run_open_binding() {
                None =>
                  reasons.push(
                    "Q14-01[missing-run-open-min-req-digest]: run-open receipt omits run_open_binding",
                  )
                Some(rob) => {
                  let norm = q14_normalize_sha256(rob.min_requirements_sha256)
                  if !@ev.is_raw_sha256_hex(norm) {
                    reasons.push(
                      "Q14-01[missing-run-open-min-req-digest]: run_open_binding.min_requirements_sha256 is empty or invalid",
                    )
                  } else {
                    run_open_sha = norm
                    run_open_digest_valid = true
                  }
                }
              }
            }
          }
        }
      }
  }

  let file_matches_run_open = file_digest_valid &&
    run_open_digest_valid &&
    file_sha == run_open_sha
  if file_digest_valid && run_open_digest_valid && !file_matches_run_open {
    reasons.push(
      "Q14-01[min-set-run-open-mismatch]: on-disk file sha256 '" +
      file_sha +
      "' differs from run-open receipt min_requirements_sha256 '" +
      run_open_sha +
      "'",
    )
  }

  let norm_expected = q14_normalize_sha256(expected_min_set_sha256)
  let expected_digest_valid = @ev.is_raw_sha256_hex(norm_expected)
  if !expected_digest_valid {
    reasons.push(
      "Q14-02[unapproved-min-set-digest]: out-of-band council-approved --expected-min-set-sha256 is missing or malformed",
    )
  }
  let file_matches_expected = file_digest_valid &&
    expected_digest_valid &&
    file_sha == norm_expected
  let run_open_matches_expected = run_open_digest_valid &&
    expected_digest_valid &&
    run_open_sha == norm_expected
  if expected_digest_valid && file_digest_valid && !file_matches_expected {
    reasons.push(
      "Q14-02[unapproved-min-set-digest]: on-disk minimum requirement set sha256 '" +
      file_sha +
      "' does not match council-approved digest '" +
      norm_expected +
      "'",
    )
  }
  if expected_digest_valid && run_open_digest_valid && !run_open_matches_expected {
    reasons.push(
      "Q14-02[unapproved-min-set-digest]: run-open min_requirements_sha256 '" +
      run_open_sha +
      "' does not match council-approved digest '" +
      norm_expected +
      "'",
    )
  }

  let file_matches_canonical = file_digest_valid &&
    file_sha == V1_CANONICAL_MIN_REQ_SET_SHA256
  let run_open_matches_canonical = run_open_digest_valid &&
    run_open_sha == V1_CANONICAL_MIN_REQ_SET_SHA256
  let expected_matches_canonical = expected_digest_valid &&
    norm_expected == V1_CANONICAL_MIN_REQ_SET_SHA256
  if !expected_matches_canonical {
    reasons.push(
      "Q14-02[unapproved-min-req-set-anchor]: expected minimum requirement set sha256 '" +
      norm_expected +
      "' does not match frozen v1.0.0 canonical anchor '" +
      V1_CANONICAL_MIN_REQ_SET_SHA256 +
      "' (joint substitution forbidden)",
    )
  }
  if file_digest_valid && !file_matches_canonical {
    reasons.push(
      "Q14-02[unapproved-min-req-set-anchor]: on-disk minimum requirement set sha256 '" +
      file_sha +
      "' does not match frozen v1.0.0 canonical anchor '" +
      V1_CANONICAL_MIN_REQ_SET_SHA256 +
      "'",
    )
  }
  if run_open_digest_valid && !run_open_matches_canonical {
    reasons.push(
      "Q14-02[unapproved-min-req-set-anchor]: run-open min_requirements_sha256 '" +
      run_open_sha +
      "' does not match frozen v1.0.0 canonical anchor '" +
      V1_CANONICAL_MIN_REQ_SET_SHA256 +
      "'",
    )
  }

  let mut git_object_matches_file = !require_committed_git_object
  match committed_git_min_set_bytes {
    None =>
      if require_committed_git_object {
        git_object_matches_file = false
        reasons.push(
          "Q14-02[unapproved-min-req-set-anchor]: committed git object HEAD:spec/minimum-requirement-set.txt is missing or unreadable in repo root",
        )
      }
    Some(git_raw) =>
      if git_raw.length() == 0 {
        git_object_matches_file = false
        reasons.push(
          "Q14-02[unapproved-min-req-set-anchor]: committed git object HEAD:spec/minimum-requirement-set.txt is empty",
        )
      } else {
        let git_sha = @ev.sha256_bytes_hex(git_raw)
        if git_sha != V1_CANONICAL_MIN_REQ_SET_SHA256 {
          git_object_matches_file = false
          reasons.push(
            "Q14-02[unapproved-min-req-set-anchor]: committed git object HEAD:spec/minimum-requirement-set.txt sha256 '" +
            git_sha +
            "' does not match frozen v1.0.0 canonical anchor '" +
            V1_CANONICAL_MIN_REQ_SET_SHA256 +
            "'",
          )
        } else if file_digest_valid && git_sha != file_sha {
          git_object_matches_file = false
          reasons.push(
            "Q14-02[unapproved-min-req-set-anchor]: submitted --min-req-set sha256 '" +
            file_sha +
            "' does not match committed git object HEAD:spec/minimum-requirement-set.txt sha256 '" +
            git_sha +
            "'",
          )
        } else {
          git_object_matches_file = file_digest_valid
        }
      }
  }

  let admissible = @proofs.q14_min_set_digest_admissible(
    file_present,
    file_digest_valid,
    req_ids.length(),
    run_open_verified,
    run_open_digest_valid,
    file_matches_run_open,
    expected_digest_valid,
    file_matches_expected,
    run_open_matches_expected,
    file_matches_canonical,
    run_open_matches_canonical,
    expected_matches_canonical,
    git_object_matches_file,
  )
  let ok = admissible && reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    req_ids,
    file_sha256: file_sha,
    run_open_sha256: run_open_sha,
    run_open_receipt_sha256: run_open_receipt_sha,
    expected_sha256: norm_expected,
    reasons,
  }
}

///|
/// Result of checking release plan completeness against the minimum requirement set (`Q14-03`).
#derive(Eq, @debug.Debug)
pub(all) struct V1PlanCompletenessResult {
  ok : Bool
  verdict : EvidenceVerdict
  min_set_count : Int
  plan_count : Int
  missing_ids : Array[String]
  extra_ids : Array[String]
  reasons : Array[String]
}

///|
/// Verify `Q14-03`: reject any release plan omitting even 1 identifier from
/// `min_req_ids` (`Q14-03[plan-missing-req-id]`); accept exact set or superset.
/// Governed by `@proofs.q14_plan_completeness_admissible`.
pub fn check_v1_release_plan_completeness(
  min_req_ids : Array[String],
  plan_req_ids : Array[String],
) -> V1PlanCompletenessResult {
  let reasons : Array[String] = []
  let min_map : Map[String, Bool] = Map([])
  for id in min_req_ids {
    let t = id.trim().to_owned()
    if t != "" {
      if min_map.contains(t) {
        reasons.push(
          "Q14-03[duplicate-plan-req-id]: duplicate minimum requirement ID '" +
          t +
          "'",
        )
      }
      min_map[t] = true
    }
  }
  let plan_map : Map[String, Bool] = Map([])
  for id in plan_req_ids {
    let t = id.trim().to_owned()
    if t != "" {
      if plan_map.contains(t) {
        reasons.push(
          "Q14-03[duplicate-plan-req-id]: release plan contains duplicate requirement ID '" +
          t +
          "'",
        )
      }
      plan_map[t] = true
    }
  }
  let missing_raw : Array[String] = []
  for id in min_req_ids {
    let t = id.trim().to_owned()
    if t != "" && !plan_map.contains(t) {
      q14_push_unique(missing_raw, t)
    }
  }
  let extra_raw : Array[String] = []
  for id in plan_req_ids {
    let t = id.trim().to_owned()
    if t != "" && !min_map.contains(t) {
      q14_push_unique(extra_raw, t)
    }
  }
  let missing_ids = @ev.sort_strings_lex(missing_raw, dedup=true)
  let extra_ids = @ev.sort_strings_lex(extra_raw, dedup=true)
  if min_req_ids.is_empty() {
    reasons.push(
      "Q14-03[plan-missing-req-id]: minimum requirement set is empty",
    )
  } else if min_req_ids.length() != V1_CANONICAL_MIN_REQ_SET_COUNT {
    reasons.push(
      "Q14-01[min-req-set-count-mismatch]: release plan completeness requires canonical " +
      V1_CANONICAL_MIN_REQ_SET_COUNT.to_string() +
      " minimum requirement IDs, got " +
      min_req_ids.length().to_string(),
    )
  }
  if !missing_ids.is_empty() {
    reasons.push(
      "Q14-03[plan-missing-req-id]: release plan omits " +
      missing_ids.length().to_string() +
      " minimum requirement ID(s): " +
      missing_ids.join(", "),
    )
  }
  let ok = @proofs.q14_plan_completeness_admissible(
      min_req_ids.length(),
      missing_ids.length(),
    ) &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    min_set_count: min_req_ids.length(),
    plan_count: plan_map.length(),
    missing_ids,
    extra_ids,
    reasons,
  }
}

///|
/// One submitted check receipt for a minimum requirement ID (`Q14-04`, `Q14-05`).
#derive(Eq, @debug.Debug)
pub(all) struct V1RequirementReceiptSubmission {
  expected_req_id : String
  receipt_bytes : Bytes
  expected_envelope_sha256 : String
  path_id : String
  disabled : Bool
  stubbed : Bool
  omitted_from_active : Bool
}

///|
/// One release verification/build path record for standalone `Q14-05` tallying.
#derive(Eq, @debug.Debug)
pub(all) struct V1ReleasePathRecord {
  path_id : String
  obligations : Array[String]
  disabled : Bool
  stubbed : Bool
  omitted_from_active : Bool
  receipt_bytes : Bytes?
  expected_envelope_sha256 : String
}

///|
/// Result of `Q14-05` release path credit tallying.
#derive(Eq, @debug.Debug)
pub(all) struct V1PathCreditResult {
  ok : Bool
  verdict : EvidenceVerdict
  credited_obligations : Array[String]
  unsatisfied_obligations : Array[String]
  rejected_disabled_paths : Array[String]
  reasons : Array[String]
}

///|
/// Evaluate `Q14-05`: award ZERO discharge credit to any path flagged
/// `disabled`, `stubbed`, or `omitted_from_active` (either in path config or
/// receipt extensions), while crediting enabled verified paths on the current
/// clean tree normally. Governed by `@proofs.q14_path_credit_admissible`.
pub fn evaluate_v1_release_path_credits(
  paths : Array[V1ReleasePathRecord],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
) -> V1PathCreditResult {
  let reasons : Array[String] = []
  let credited_raw : Array[String] = []
  let unsatisfied_raw : Array[String] = []
  let rejected_disabled_paths : Array[String] = []
  let tree_valid = t08_is_valid_tree_oid(expected_tree_oid)
  let tc_valid = t08_is_valid_toolchain_digest(expected_toolchain_digest)
  if !tree_valid {
    reasons.push(
      "Q14-05[invalid-tree-oid]: out-of-band expected_tree_oid is malformed",
    )
  }
  if live_dirty_count != 0 {
    reasons.push(
      "Q14-05[dirty-tree]: release path credit requires dirty_count == 0, got " +
      live_dirty_count.to_string(),
    )
  }
  if !tc_valid {
    reasons.push(
      "Q14-05[invalid-toolchain-digest]: out-of-band expected_toolchain_digest is malformed",
    )
  }
  if paths.is_empty() {
    reasons.push("Q14-05[empty-paths]: zero release paths supplied")
  }
  let seen_path_ids : Map[String, Bool] = Map([])
  let blocked_obligations : Map[String, Bool] = Map([])
  for p in paths {
    if p.path_id.trim().to_owned() == "" {
      reasons.push("Q14-05[duplicate-path-id]: release path has empty path_id")
    } else if seen_path_ids.contains(p.path_id) {
      reasons.push(
        "Q14-05[duplicate-path-id]: duplicate release path_id '" +
        p.path_id +
        "'",
      )
    } else {
      seen_path_ids[p.path_id] = true
    }
    let mut receipt_verified = false
    let mut verdict_passing = false
    let mut on_current_clean_tree = false
    let mut receipt_row = ""
    let mut ext_dis = false
    let mut ext_stub = false
    let mut ext_omit = false
    match p.receipt_bytes {
      None => ()
      Some(raw) => {
        let env_sha = q14_normalize_sha256(p.expected_envelope_sha256)
        if @ev.is_raw_sha256_hex(env_sha) {
          match
            gate_verifier.ingest_receipt_bytes(
              raw,
              attachment_store~,
              expected_envelope_sha256=env_sha,
              read_store~,
            ) {
            Ok(vr) => {
              let r = vr.receipt()
              receipt_row = r.row()
              let (ed, es, eo) = q14_receipt_marks_path_disabled(r)
              ext_dis = ed
              ext_stub = es
              ext_omit = eo
              let reads_ok = q14_reads_valid_nonempty(r.reads())
              let cmd_tokens = q14_clean_argv(r.provenance().command)
              let tool_ok = !q14_is_generic_dummy_token(r.backend()) &&
                !q14_is_generic_dummy_token(r.method_name()) &&
                !q14_is_generic_dummy_token(r.provenance().tool) &&
                cmd_tokens.length() >= 2 &&
                !q14_has_version_or_help_token(cmd_tokens) &&
                q14_basename(cmd_tokens[0]) == q14_basename(r.provenance().tool) &&
                r.provenance().exit_code == 0
              if !reads_ok || !tool_ok {
                reasons.push(
                  "Q14-04[unbound-obligation-receipt]: path '" +
                  p.path_id +
                  "' receipt lacks non-empty hashed reads or bound non-generic backend/method/tool",
                )
              } else if r.kind() != @ev.RunOpen {
                receipt_verified = true
                verdict_passing = r.result() == @ev.Passed ||
                  r.result() == @ev.Proved
                on_current_clean_tree = tree_valid &&
                  tc_valid &&
                  live_dirty_count == 0 &&
                  r.tree() == expected_tree_oid &&
                  r.dirty_count() == 0 &&
                  r.toolchain_digest() == expected_toolchain_digest
              }
            }
            Err(e) =>
              reasons.push(
                "Q14-05[unverified-path-receipt]: path '" +
                p.path_id +
                "' receipt rejected by GateVerifier: " +
                @debug.to_string(e),
              )
          }
        }
      }
    }
    let eff_dis = p.disabled || ext_dis
    let eff_stub = p.stubbed || ext_stub
    let eff_omit = p.omitted_from_active || ext_omit
    let credited = @proofs.q14_path_credit_admissible(
      eff_dis, eff_stub, eff_omit, receipt_verified, verdict_passing, on_current_clean_tree,
    )
    if credited {
      for ob in p.obligations {
        if receipt_row == ob {
          q14_push_unique(credited_raw, ob)
        } else {
          q14_push_unique(unsatisfied_raw, ob)
          reasons.push(
            "Q14-05[path-receipt-row-mismatch]: path '" +
            p.path_id +
            "' receipt row '" +
            receipt_row +
            "' does not match claimed obligation '" +
            ob +
            "'",
          )
        }
      }
    } else {
      if eff_dis || eff_stub || eff_omit {
        q14_push_unique(rejected_disabled_paths, p.path_id)
        reasons.push(
          "Q14-05[disabled-path-credit-refused]: path '" +
          p.path_id +
          "' is disabled/stubbed/omitted and receives zero discharge credit (Q14-05[disabled-path-no-credit])",
        )
      } else {
        reasons.push(
          "Q14-05[unverified-path-receipt]: path '" +
          p.path_id +
          "' lacks a verified passing receipt on the current clean tree",
        )
      }
      for ob in p.obligations {
        q14_push_unique(unsatisfied_raw, ob)
        if eff_dis || eff_stub || eff_omit {
          blocked_obligations[ob] = true
        }
      }
    }
  }
  let filtered_credited : Array[String] = []
  for ob in credited_raw {
    if !blocked_obligations.contains(ob) {
      filtered_credited.push(ob)
    }
  }
  let credited_obligations = @ev.sort_strings_lex(filtered_credited, dedup=true)
  let unsatisfied_obligations = @ev.sort_strings_lex(unsatisfied_raw, dedup=true)
  let ok = !paths.is_empty() &&
    rejected_disabled_paths.is_empty() &&
    unsatisfied_obligations.is_empty() &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    credited_obligations,
    unsatisfied_obligations,
    rejected_disabled_paths,
    reasons,
  }
}

///|
/// End-to-end v1.0.0 Freeze Gate result (`Q14-01`..`Q14-05`).
#derive(Eq, @debug.Debug)
pub(all) struct V1FreezeGateResult {
  ok : Bool
  verdict : EvidenceVerdict
  min_set_check : V1MinReqSetCheckResult
  plan_check : V1PlanCompletenessResult
  verified_passed_ids : Array[String]
  missing_or_failed_ids : Array[String]
  disabled_path_ids : Array[String]
  reasons : Array[String]
}

///|
/// Full Silverfire v1.0.0 Freeze Gate (`Q14-01`..`Q14-05`):
/// 1. `Q14-01` + `Q14-02`: Verify minimum requirement set file + `GateVerifier`-verified
///    run-open receipt against out-of-band council-approved digest.
/// 2. `Q14-03`: Verify release plan includes every ID in the minimum set.
/// 3. `Q14-04` + `Q14-05`: Verify every ID in the minimum set has an active (non-disabled,
///    non-stubbed, non-omitted) `GateVerifier`-verified `passed`/`proved` `ReceiptV2` on
///    the exact out-of-band `expected_tree_oid` with `dirty_count == 0` and real
///    `expected_toolchain_digest`.
/// Governed by `@proofs.q14_min_set_digest_admissible`,
/// `@proofs.q14_plan_completeness_admissible`, `@proofs.q14_path_credit_admissible`,
/// and `@proofs.q14_receipts_on_tree_admissible`.
///|
/// SF90-07: Resolve the T08 `FrozenBuildReceipt` associated with a `Q14-14` or
/// `Q14-15` freeze-gate `ReceiptV2` — either from its Q01-verified attachment
/// named `"frozen_build_receipt"` (or pinned by `x-build.frozen-receipt-sha256`
/// in `attachment_store`) OR from explicit CLI `--frozen-build-receipt` inputs
/// matching `(expected_dir, expected_mod)`.
fn q14_resolve_t08_frozen_build_receipt(
  r : @ev.ReceiptV2,
  attachment_store : @ev.AttachmentStore,
  cli_receipts : Array[FrozenBuildReceipt],
  expected_dir : String,
  expected_mod : String,
) -> Result[FrozenBuildReceipt, String] {
  let ext_sha = q14_normalize_sha256(
    q14_ext_string(r, "x-build.frozen-receipt-sha256").unwrap_or(""),
  )
  // 1. Prefer Q01-verified attachment on the ReceiptV2 itself
  let mut att_sha_opt : String? = None
  for a in r.attachments() {
    let nm = a.name.trim().to_owned()
    if nm == "frozen_build_receipt" || nm == "frozen-build-receipt" {
      att_sha_opt = Some(q14_normalize_sha256(a.sha256))
      break
    }
  }
  match att_sha_opt {
    Some(att_sha) => {
      let raw = match attachment_store.get_raw(att_sha) {
        Some(b) => b
        None =>
          return Err(
            "missing bytes in AttachmentStore for 'frozen_build_receipt' attachment '" +
            att_sha +
            "'",
          )
      }
      let fbr = match decode_frozen_build_receipt_json(@utf8.decode_lossy(raw)) {
        Ok(v) => v
        Err(e) =>
          return Err(
            "failed to decode 'frozen_build_receipt' attachment JSON: " + e,
          )
      }
      if ext_sha != "" && fbr.receipt_sha256 != ext_sha {
        return Err(
          "x-build.frozen-receipt-sha256 '" +
          ext_sha +
          "' does not match attached T08 receipt_sha256 '" +
          fbr.receipt_sha256 +
          "'",
        )
      }
      return Ok(fbr)
    }
    None => ()
  }
  // 2. Fall back to explicit CLI --frozen-build-receipt matching canonical pair
  let matches : Array[FrozenBuildReceipt] = []
  for fbr in cli_receipts {
    if t08_receipt_matches_canonical_pair(fbr, expected_dir, expected_mod) {
      matches.push(fbr)
    }
  }
  if matches.is_empty() {
    return Err(
      "missing T08 FrozenBuildReceipt for (" +
      expected_dir +
      ", " +
      expected_mod +
      "): attach 'frozen_build_receipt' or pass --frozen-build-receipt <file.json>",
    )
  }
  if matches.length() > 1 {
    return Err(
      "ambiguous duplicate T08 FrozenBuildReceipt entries for (" +
      expected_dir +
      ", " +
      expected_mod +
      ")",
    )
  }
  let fbr = matches[0]
  if ext_sha != "" && fbr.receipt_sha256 != ext_sha {
    return Err(
      "x-build.frozen-receipt-sha256 '" +
      ext_sha +
      "' does not match CLI T08 receipt_sha256 '" +
      fbr.receipt_sha256 +
      "'",
    )
  }
  Ok(fbr)
}

///|
pub fn evaluate_v1_freeze_gate(
  min_set_bytes : Bytes?,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  expected_min_set_sha256 : String,
  plan_req_ids : Array[String],
  receipt_submissions : Array[V1RequirementReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
  committed_git_min_set_bytes? : Bytes? = None,
  require_committed_git_object? : Bool = false,
  disabled_req_paths? : Map[String, String] = Map([]),
  stubbed_req_paths? : Map[String, String] = Map([]),
  omitted_req_paths? : Map[String, String] = Map([]),
  expected_moon_binary_sha256? : String = "",
  moon_binary_pin_error? : String = "",
  frozen_build_receipts? : Array[FrozenBuildReceipt] = [],
) -> V1FreezeGateResult {
  let reasons : Array[String] = []
  let min_set_check = verify_v1_min_requirement_set(
    min_set_bytes,
    run_open_receipt_bytes,
    expected_run_open_envelope_sha256,
    expected_min_set_sha256,
    gate_verifier,
    attachment_store,
    read_store~,
    expected_tree_oid~,
    expected_toolchain_digest~,
    committed_git_min_set_bytes~,
    require_committed_git_object~,
  )
  for r in min_set_check.reasons {
    q14_push_unique(reasons, r)
  }

  let plan_check = check_v1_release_plan_completeness(
    min_set_check.req_ids,
    plan_req_ids,
  )
  for r in plan_check.reasons {
    q14_push_unique(reasons, r)
  }

  let tree_valid = t08_is_valid_tree_oid(expected_tree_oid)
  let tc_valid = t08_is_valid_toolchain_digest(expected_toolchain_digest)
  if !tree_valid {
    reasons.push(
      "Q14-04[missing-passed-receipt]: out-of-band expected_tree_oid is malformed",
    )
  }
  if live_dirty_count != 0 {
    reasons.push(
      "Q14-04[missing-passed-receipt]: live git workspace has dirty_count=" +
      live_dirty_count.to_string() +
      " (freeze requires 0)",
    )
  }
  if !tc_valid {
    reasons.push(
      "Q14-04[missing-passed-receipt]: out-of-band expected_toolchain_digest is malformed",
    )
  }

  let passed_map : Map[String, Bool] = Map([])
  let seen_sub_rows : Map[String, Bool] = Map([])
  let disabled_path_ids : Array[String] = []
  let norm_ro_env = q14_normalize_sha256(expected_run_open_envelope_sha256)
  let ro_self_sha = min_set_check.run_open_receipt_sha256

  // Validate authoritative disabled/stubbed/omitted mappings fail-closed (W4-02 / Q14-05).
  let auth_disabled_maps : Array[(String, Map[String, String])] = [
    ("disabled", disabled_req_paths),
    ("stubbed", stubbed_req_paths),
    ("omitted", omitted_req_paths),
  ]
  for entry in auth_disabled_maps {
    let (kind_lbl, mp) = entry
    for kv in mp {
      let (rid, pid) = kv
      if rid.trim().to_owned() == "" || pid.trim().to_owned() == "" {
        reasons.push(
          "Q14-05[malformed-path-mapping]: authoritative " +
          kind_lbl +
          " mapping has empty path_id or req_id",
        )
      }
    }
  }

  let mut saw_q14_14_err = false
  let mut saw_q14_15_err = false
  let norm_moon_pin = q14_normalize_sha256(expected_moon_binary_sha256)
  let trimmed_pin_err = moon_binary_pin_error.trim().to_owned()
  let moon_pin_valid = dp_is_lower_hex_64(norm_moon_pin) &&
    trimmed_pin_err == ""
  let mut verified_t08_mt : FrozenBuildReceipt? = None
  let mut verified_t08_web : FrozenBuildReceipt? = None

  for sub in receipt_submissions {
    let env_sha = q14_normalize_sha256(sub.expected_envelope_sha256)
    let mut receipt_verified = false
    let mut verdict_passing = false
    let mut on_current_clean_tree = false
    let mut row_id = sub.expected_req_id
    let mut ext_dis = false
    let mut ext_stub = false
    let mut ext_omit = false
    let mut auth_dis = sub.disabled ||
      disabled_req_paths.contains(sub.expected_req_id)
    let mut auth_stub = sub.stubbed ||
      stubbed_req_paths.contains(sub.expected_req_id)
    let mut auth_omit = sub.omitted_from_active ||
      omitted_req_paths.contains(sub.expected_req_id)
    let mut auth_path_label = sub.path_id
    if @ev.is_raw_sha256_hex(env_sha) {
      match
        gate_verifier.ingest_receipt_bytes(
          sub.receipt_bytes,
          attachment_store~,
          expected_envelope_sha256=env_sha,
          read_store~,
        ) {
        Ok(vr) => {
          let r = vr.receipt()
          let (ed, es, eo) = q14_receipt_marks_path_disabled(r)
          ext_dis = ed
          ext_stub = es
          ext_omit = eo
          let row_matches = sub.expected_req_id != "" &&
            r.row() == sub.expected_req_id
          row_id = r.row()
          if disabled_req_paths.contains(row_id) {
            auth_dis = true
            let pid = disabled_req_paths.get(row_id).unwrap_or("")
            if pid != "" {
              auth_path_label = pid
            }
          }
          if stubbed_req_paths.contains(row_id) {
            auth_stub = true
            let pid = stubbed_req_paths.get(row_id).unwrap_or("")
            if pid != "" {
              auth_path_label = pid
            }
          }
          if omitted_req_paths.contains(row_id) {
            auth_omit = true
            let pid = omitted_req_paths.get(row_id).unwrap_or("")
            if pid != "" {
              auth_path_label = pid
            }
          }
          if !row_matches {
            reasons.push(
              "Q14-04[missing-passed-receipt]: receipt row '" +
              r.row() +
              "' does not match claimed requirement '" +
              sub.expected_req_id +
              "' (no cross-row borrowing)",
            )
          } else if r.kind() == @ev.RunOpen {
            reasons.push(
              "Q14-04[unbound-obligation-receipt]: run-open receipt cannot discharge obligation '" +
              row_id +
              "'",
            )
          } else {
            // W4-02: Enforce non-empty hashed reads, non-generic backend/method/tool,
            // run-open linkage, and subject/check metadata binding.
            let mut binding_ok = true
            if !q14_reads_valid_nonempty(r.reads()) {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' has empty or unhashed reads",
              )
            }
            if q14_is_generic_dummy_token(r.backend()) ||
              q14_is_generic_dummy_token(r.method_name()) ||
              q14_is_generic_dummy_token(r.provenance().tool) ||
              r.provenance().command.is_empty() {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' uses generic/dummy backend='" +
                r.backend() +
                "' method='" +
                r.method_name() +
                "' tool='" +
                r.provenance().tool +
                "'",
              )
            }
            let ro_ext = q14_ext_string(r, "x-v1.run-open-envelope")
              .unwrap_or("")
              .trim()
              .to_owned()
            let ro_ext_norm = if ro_ext != "" {
              q14_normalize_sha256(ro_ext)
            } else {
              ""
            }
            let ro_ext_matches = ro_ext_norm != "" && ro_ext_norm == norm_ro_env
            let parent_matches = r
              .parent_digests()
              .iter()
              .any(fn(d) {
                let nd = q14_normalize_sha256(d)
                nd == norm_ro_env || (ro_self_sha != "" && nd == ro_self_sha)
              })
            if ro_self_sha == "" ||
              (ro_ext != "" && !ro_ext_matches) ||
              (!ro_ext_matches && !parent_matches) {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' is not linked to the verified run-open receipt via x-v1.run-open-envelope or parent_digests",
              )
            }
            let check_subj = q14_ext_string(r, "x-v1.check-subject")
              .unwrap_or("")
              .trim()
              .to_owned()
            let expected_subj = "requirement:" + row_id
            let check_cmd = q14_ext_string(r, "x-v1.check-command")
              .unwrap_or("")
              .trim()
              .to_owned()
            let cmd_tokens = q14_clean_argv(r.provenance().command)
            let check_tokens = q14_split_ws_tokens(check_cmd)
            if check_subj != expected_subj {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' has x-v1.check-subject '" +
                check_subj +
                "' (expected '" +
                expected_subj +
                "')",
              )
            }
            let cmd_ok = q14_command_matches_check_command(
              cmd_tokens,
              check_tokens,
              r.provenance().tool,
            )
            if !cmd_ok {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' has invalid, version/help-only, or contradictory provenance.command vs x-v1.check-command ('" +
                cmd_tokens.join(" ") +
                "' vs '" +
                check_cmd +
                "')",
              )
            }
            if q14_tokens_have_path_traversal(cmd_tokens) ||
              q14_tokens_have_path_traversal(check_tokens) {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' contains disallowed path traversal or backslash in command ('" +
                cmd_tokens.join(" ") +
                "' vs '" +
                check_cmd +
                "')",
              )
            }
            let foreign_req = match
              q14_tokens_have_foreign_req_id(cmd_tokens, row_id) {
              Some(other) => Some(other)
              None => q14_tokens_have_foreign_req_id(check_tokens, row_id)
            }
            match foreign_req {
              Some(other) => {
                binding_ok = false
                reasons.push(
                  "Q14-04[unbound-obligation-receipt]: receipt for '" +
                  row_id +
                  "' invokes check command targeting foreign requirement '" +
                  other +
                  "' ('" +
                  cmd_tokens.join(" ") +
                  "')",
                )
              }
              None => ()
            }
            if row_id != "Q14-14" &&
              row_id != "Q14-15" &&
              (
                !q14_tokens_target_row_id(cmd_tokens, row_id) ||
                !q14_tokens_target_row_id(check_tokens, row_id)
              ) {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' command does not explicitly target '" +
                row_id +
                "' ('" +
                cmd_tokens.join(" ") +
                "' vs '" +
                check_cmd +
                "')",
              )
            }
            // W4-02 + SF90-07: Explicit frozen-build verification for Q14-14 and Q14-15
            // via T08's real frozen-build verifier (`evaluate_frozen_build_receipt` +
            // `evaluate_freeze_gate_mt_prereqs`) including active-architecture
            // `moon_binary_sha256` verification against `toolchain.lock`.
            if row_id == "Q14-14" || row_id == "Q14-15" {
              let is_mt = row_id == "Q14-14"
              let exp_dir = if is_mt {
                CANONICAL_SILVERFIRE_MT_DIR
              } else {
                CANONICAL_SILVERFIRE_MT_WEB_DIR
              }
              let exp_mod = if is_mt {
                CANONICAL_SILVERFIRE_MT_MOD
              } else {
                CANONICAL_SILVERFIRE_MT_WEB_MOD
              }
              let missing_code = if is_mt {
                "Q14-14[missing-silverfire-mt-frozen-receipt]"
              } else {
                "Q14-15[missing-silverfire-mt-web-frozen-receipt]"
              }
              let frozen_cmd_ok = q14_frozen_build_command_valid(
                cmd_tokens,
                check_tokens,
                r.provenance().tool,
                exp_dir,
                r.reads(),
                q14_ext_string(r, "x-build.package"),
                q14_ext_string(r, "x-build.frozen"),
              )
              if r.method_name() != "frozen-build" ||
                !frozen_cmd_ok ||
                r.result() != @ev.Passed ||
                r.provenance().exit_code != 0 {
                binding_ok = false
                if is_mt {
                  saw_q14_14_err = true
                } else {
                  saw_q14_15_err = true
                }
                reasons.push(
                  missing_code +
                  ": " +
                  row_id +
                  " requires verified frozen-build receipt for " +
                  exp_dir +
                  " with provenance.command 'moon build --frozen ...', matching x-v1.check-command, x-build.frozen=true, " +
                  exp_dir +
                  "/moon.mod in reads, result=='passed', and exit_code==0",
                )
              }
              if !moon_pin_valid {
                binding_ok = false
                if is_mt {
                  saw_q14_14_err = true
                } else {
                  saw_q14_15_err = true
                }
                reasons.push(
                  row_id +
                  "[missing-moon-binary-pin]: " +
                  (if trimmed_pin_err != "" {
                    trimmed_pin_err
                  } else {
                    "toolchain.lock is missing required active-architecture moon_binary_sha256 pin (T08/SF90-07)"
                  }),
                )
              } else {
                let measured_moon_ext = q14_normalize_sha256(
                  q14_ext_string(r, "x-build.moon-binary-sha256").unwrap_or(""),
                )
                if !dp_is_lower_hex_64(measured_moon_ext) ||
                  measured_moon_ext != norm_moon_pin {
                  binding_ok = false
                  if is_mt {
                    saw_q14_14_err = true
                  } else {
                    saw_q14_15_err = true
                  }
                  reasons.push(
                    row_id +
                    "[moon-binary-sha256-mismatch]: receipt x-build.moon-binary-sha256 '" +
                    measured_moon_ext +
                    "' is missing or disagrees with toolchain.lock pin '" +
                    norm_moon_pin +
                    "'",
                  )
                }
                match
                  q14_resolve_t08_frozen_build_receipt(
                    r,
                    attachment_store,
                    frozen_build_receipts,
                    exp_dir,
                    exp_mod,
                  ) {
                  Err(t08_err) => {
                    binding_ok = false
                    if is_mt {
                      saw_q14_14_err = true
                    } else {
                      saw_q14_15_err = true
                    }
                    reasons.push(
                      row_id +
                      "[missing-t08-frozen-build-receipt]: " +
                      t08_err,
                    )
                  }
                  Ok(fbr) => {
                    let t08_chk = evaluate_frozen_build_receipt(
                      fbr,
                      expected_toolchain_digest,
                      expected_tree_oid,
                      expected_moon_binary_sha256=norm_moon_pin,
                    )
                    if !t08_chk.ok {
                      binding_ok = false
                      if is_mt {
                        saw_q14_14_err = true
                      } else {
                        saw_q14_15_err = true
                      }
                      reasons.push(
                        row_id +
                        "[t08-frozen-build-rejected]: " +
                        t08_chk.reasons.join("; "),
                      )
                    } else if is_mt {
                      verified_t08_mt = Some(fbr)
                    } else {
                      verified_t08_web = Some(fbr)
                    }
                  }
                }
              }
            }
            if binding_ok {
              receipt_verified = true
              verdict_passing = (
                  r.result() == @ev.Passed || r.result() == @ev.Proved
                ) &&
                r.provenance().exit_code == 0
              on_current_clean_tree = tree_valid &&
                tc_valid &&
                live_dirty_count == 0 &&
                r.tree() == expected_tree_oid &&
                r.dirty_count() == 0 &&
                r.toolchain_digest() == expected_toolchain_digest
            }
          }
        }
        Err(e) =>
          reasons.push(
            "Q14-04[missing-passed-receipt]: GateVerifier rejected receipt for '" +
            sub.expected_req_id +
            "': " +
            @debug.to_string(e),
          )
      }
    } else {
      reasons.push(
        "Q14-04[missing-passed-receipt]: missing or malformed out-of-band envelope digest for '" +
        sub.expected_req_id +
        "'",
      )
    }

    let eff_dis = auth_dis || ext_dis
    let eff_stub = auth_stub || ext_stub
    let eff_omit = auth_omit || ext_omit
    let credit = @proofs.q14_path_credit_admissible(
      eff_dis, eff_stub, eff_omit, receipt_verified, verdict_passing, on_current_clean_tree,
    )
    if eff_dis || eff_stub || eff_omit {
      let label = if auth_path_label != "" { auth_path_label } else { row_id }
      q14_push_unique(disabled_path_ids, label)
      reasons.push(
        "Q14-05[disabled-path-credit-refused]: disabled/stubbed/omitted path '" +
        label +
        "' for requirement '" +
        row_id +
        "' awarded zero discharge credit (Q14-05[disabled-path-no-credit])",
      )
    }
    if row_id != "" {
      if seen_sub_rows.contains(row_id) {
        reasons.push(
          "Q14-04[duplicate-req-receipt]: duplicate receipt submission for requirement '" +
          row_id +
          "'",
        )
        passed_map.remove(row_id)
      } else {
        seen_sub_rows[row_id] = true
        if credit {
          passed_map[row_id] = true
        }
      }
    }
  }

  // Ensure any authoritative disabled/stubbed/omitted requirement ID is stripped from credit
  // even if not matched by a submission.
  for entry in auth_disabled_maps {
    let (_, mp) = entry
    for kv in mp {
      let (rid, pid) = kv
      let r_clean = rid.trim().to_owned()
      let p_clean = pid.trim().to_owned()
      if r_clean != "" && p_clean != "" {
        passed_map.remove(r_clean)
        q14_push_unique(disabled_path_ids, p_clean)
        if !seen_sub_rows.contains(r_clean) {
          reasons.push(
            "Q14-05[disabled-path-credit-refused]: authoritative disabled/stubbed/omitted path '" +
            p_clean +
            "' blocks credit for requirement '" +
            r_clean +
            "' (Q14-05[disabled-path-no-credit])",
          )
        }
      }
    }
  }

  // SF90-07: Enforce T08's joint MT + MT-Web prerequisite verifier
  // (`evaluate_freeze_gate_mt_prereqs`) whenever Q14-14 or Q14-15 is in scope.
  // Never credit either build when the active-architecture moon_binary_sha256
  // pin is missing or when T08 rejects distinctness/targets/identity!
  if min_set_check.req_ids.contains("Q14-14") ||
    min_set_check.req_ids.contains("Q14-15") {
    if !moon_pin_valid {
      passed_map.remove("Q14-14")
      passed_map.remove("Q14-15")
      let pin_msg = if trimmed_pin_err != "" {
        trimmed_pin_err
      } else {
        "toolchain.lock is missing required active-architecture moon_binary_sha256 pin (T08/SF90-07)"
      }
      q14_push_unique(reasons, "SF90-07[missing-moon-binary-pin]: " + pin_msg)
    } else {
      let t08_pair : Array[FrozenBuildReceipt] = []
      match verified_t08_mt {
        Some(f) => t08_pair.push(f)
        None => ()
      }
      match verified_t08_web {
        Some(f) => t08_pair.push(f)
        None => ()
      }
      // Also forward any conflicting-identity CLI receipts so T08 rejects them
      for extra in frozen_build_receipts {
        if t08_has_conflicting_mt_identity(extra) {
          t08_pair.push(extra)
        }
      }
      let t08_prereqs = evaluate_freeze_gate_mt_prereqs(
        t08_pair,
        expected_toolchain_digest,
        expected_tree_oid,
        expected_moon_binary_sha256=norm_moon_pin,
      )
      if t08_prereqs.silverfire_mt_verdict != Passed {
        passed_map.remove("Q14-14")
      }
      if t08_prereqs.silverfire_mt_web_verdict != Passed {
        passed_map.remove("Q14-15")
      }
      if !t08_prereqs.ok {
        for pr in t08_prereqs.reasons {
          q14_push_unique(reasons, "SF90-07[t08-prereqs]: " + pr)
        }
      }
    }
  }

  if min_set_check.req_ids.contains("Q14-14") &&
    !passed_map.contains("Q14-14") &&
    !saw_q14_14_err {
    reasons.push(
      "Q14-14[missing-silverfire-mt-frozen-receipt]: missing verified libs/silverfire_mt --frozen build receipt",
    )
  }
  if min_set_check.req_ids.contains("Q14-15") &&
    !passed_map.contains("Q14-15") &&
    !saw_q14_15_err {
    reasons.push(
      "Q14-15[missing-silverfire-mt-web-frozen-receipt]: missing verified libs/silverfire_mt_web --frozen build receipt",
    )
  }

  let verified_raw : Array[String] = []
  let missing_raw : Array[String] = []
  for id in min_set_check.req_ids {
    if passed_map.contains(id) {
      verified_raw.push(id)
    } else {
      missing_raw.push(id)
    }
  }
  let verified_passed_ids = @ev.sort_strings_lex(verified_raw, dedup=true)
  let missing_or_failed_ids = @ev.sort_strings_lex(missing_raw, dedup=true)
  if !missing_or_failed_ids.is_empty() {
    reasons.push(
      "Q14-04[missing-passed-receipt]: " +
      missing_or_failed_ids.length().to_string() +
      " minimum requirement ID(s) lack a verified passed/proved receipt on current clean tree '" +
      expected_tree_oid +
      "': " +
      missing_or_failed_ids.join(", "),
    )
  }

  let receipts_ok = @proofs.q14_receipts_on_tree_admissible(
    min_set_check.req_ids.length(),
    verified_passed_ids.length(),
    missing_or_failed_ids.length(),
    live_dirty_count,
    tree_valid,
    tc_valid,
  )
  let ok = min_set_check.ok &&
    plan_check.ok &&
    receipts_ok &&
    disabled_path_ids.is_empty() &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    min_set_check,
    plan_check,
    verified_passed_ids,
    missing_or_failed_ids,
    disabled_path_ids,
    reasons,
  }
}

///|
/// One workspace module node for transitive dependency-closure inspection
/// (`Q14-11`, `Q14-08`, `Q14-10`).
#derive(Eq, @debug.Debug)
pub(all) struct V1ModuleGraphNode {
  rel_dir : String
  module_name : String
  moon_mod_content : String
  moon_work_content : String
  moon_pkg_contents : Array[String]
}

///|
/// Result of the `Q14-11` core zero-crypto transitive dependency closure check.
#derive(Eq, @debug.Debug)
pub(all) struct V1CoreClosureResult {
  ok : Bool
  verdict : EvidenceVerdict
  checked_core_modules : Array[String]
  crypto_edges : Array[String]
  cardano_edges : Array[String]
  reasons : Array[String]
}

///|
/// Parse either `moon.mod` DSL or `moon.mod.json` manifest content and return
/// `(module_name, dep_names_and_paths, parse_ok)`.
fn q14_parse_mod_or_json_manifest(
  rel_dir : String,
  content : String,
) -> (String, Array[String], Bool) {
  let trimmed = content.trim().to_owned()
  if trimmed == "" {
    return ("", [], false)
  }
  if trimmed.has_prefix("{") {
    let parsed = @json.parse(trimmed) catch {
      _ => return ("", [], false)
    }
    match parsed {
      Object(obj) => {
        let name = match obj.get("name") {
          Some(String(s)) => s.trim().to_owned()
          _ => ""
        }
        if name == "" {
          return ("", [], false)
        }
        let deps : Array[String] = []
        match obj.get("deps") {
          Some(Object(dep_map)) =>
            for kv in dep_map {
              let (dep_name, dep_val) = kv
              let clean_dep = dep_name.trim().to_owned()
              if clean_dep != "" {
                q14_push_unique(deps, clean_dep)
              }
              match dep_val {
                Object(dv) =>
                  match dv.get("path") {
                    Some(String(rel_p)) => {
                      let resolved = pkg_resolve_rel_dir(
                        rel_dir,
                        rel_p.trim().to_owned(),
                      )
                      if resolved != "" && resolved != rel_dir {
                        q14_push_unique(deps, resolved)
                      }
                    }
                    _ => ()
                  }
                _ => ()
              }
            }
          _ => ()
        }
        (name, deps, true)
      }
      _ => ("", [], false)
    }
  } else {
    let sum = parse_moon_mod_manifest(rel_dir, content)
    let name = sum.name.trim().to_owned()
    if name == "" {
      return ("", [], false)
    }
    (name, sum.imports, true)
  }
}

///|
/// Explicit non-crypto allowlist of compiler-bundled / vendored MoonBit standard
/// packages (`W4-03`). Arbitrary `hoskinson/*` or unknown local path dependencies
/// are NEVER allowlisted and must resolve cleanly in the workspace graph.
fn q14_is_allowed_stdlib_dep(dep : String) -> Bool {
  dep == "moonbitlang/core" ||
  dep.has_prefix("moonbitlang/core/") ||
  dep == "moonbitlang/x" ||
  dep.has_prefix("moonbitlang/x/") ||
  dep == "moonbitlang/async" ||
  dep.has_prefix("moonbitlang/async/")
}

///|
fn q14_extract_node_edges(
  node : V1ModuleGraphNode,
  dir_to_mod : Map[String, String],
) -> Array[String] {
  let edges : Array[String] = []
  let (_, mod_deps, _) = q14_parse_mod_or_json_manifest(
    node.rel_dir,
    node.moon_mod_content,
  )
  for imp in mod_deps {
    if imp != "" {
      match dir_to_mod.get(imp) {
        Some(mname) => q14_push_unique(edges, mname)
        None => q14_push_unique(edges, imp)
      }
    }
  }
  for pkg_txt in node.moon_pkg_contents {
    for imp in parse_moon_pkg_imports(pkg_txt) {
      if imp != "" {
        q14_push_unique(edges, imp)
      }
    }
  }
  for mem in parse_moon_work_members(node.moon_work_content) {
    if mem == "" || mem == "." {
      continue
    }
    let resolved_dir = pkg_resolve_rel_dir(node.rel_dir, mem)
    if resolved_dir != "" && resolved_dir != node.rel_dir {
      match dir_to_mod.get(resolved_dir) {
        Some(mname) => q14_push_unique(edges, mname)
        None => q14_push_unique(edges, resolved_dir)
      }
    }
  }
  edges
}

///|
fn q14_normalize_import_to_module(
  imp : String,
  known_mods : Array[String],
) -> String {
  for m in known_mods {
    if pkg_matches_module_or_subpkg(imp, m) {
      return m
    }
  }
  imp
}

///|
/// Walk the full transitive MoonBit dependency graph (`moon.mod` / `moon.mod.json`
/// + `moon.work` + `moon.pkg` imports) of ALL 10 mandatory core roots plus any
/// additional roots in `core_root_dirs` (`Q14-11`, `W4-03`).
/// - Fails closed (`Q14-11[missing-required-core-root]`) if ANY of the 10
///   mandatory core roots (`default_v1_shipped_core_dirs()`) is omitted.
/// - Fails closed (`Q14-11[unreadable-core-module]`) if ANY core root or reached
///   module is missing or has an empty/invalid manifest.
/// - Fails closed (`Q14-11[unresolved-core-dependency]`) if ANY non-stdlib
///   transitive dependency is missing from the workspace graph or maps
///   ambiguously to multiple directories (NEVER treats missing deps as leaves!).
/// - Rejects any direct or transitive edge to any `crypto*` or `cardano*`
///   package with `Q14-11[core-crypto-edge]`.
/// Governed by `@proofs.q14_core_closure_admissible`.
pub fn check_v1_core_zero_crypto_closure(
  core_root_dirs : Array[String],
  workspace_nodes : Array[V1ModuleGraphNode],
  discovery_errors? : Array[String] = [],
) -> V1CoreClosureResult {
  let reasons : Array[String] = []
  let checked_core_modules : Array[String] = []
  let crypto_edges : Array[String] = []
  let cardano_edges : Array[String] = []
  let mut unresolved_count = 0

  for derr in discovery_errors {
    let clean = derr.trim().to_owned()
    if clean != "" {
      unresolved_count = unresolved_count + 1
      let msg = if clean.has_prefix("Q14-11[incomplete-package-discovery]") {
        clean
      } else {
        "Q14-11[incomplete-package-discovery]: " + clean
      }
      q14_push_unique(reasons, msg)
    }
  }

  // W4-03: Unconditionally verify ALL 10 mandatory shipped core roots are present.
  let required_roots = default_v1_shipped_core_dirs()
  for req_root in required_roots {
    if !core_root_dirs.contains(req_root) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[missing-required-core-root]: required shipped core root '" +
        req_root +
        "' omitted from core closure check",
      )
    }
  }

  let dir_to_mod : Map[String, String] = Map([])
  let mod_to_dirs : Map[String, Array[String]] = Map([])
  let known_mod_set : Map[String, Bool] = Map([])
  let invalid_dirs : Map[String, Bool] = Map([])
  let invalid_mods : Map[String, Bool] = Map([])
  let known_mods : Array[String] = []

  for n in workspace_nodes {
    let (parsed_name, _, manifest_ok) = q14_parse_mod_or_json_manifest(
      n.rel_dir,
      n.moon_mod_content,
    )
    let mname = if parsed_name != "" {
      parsed_name
    } else if n.module_name.trim().to_owned() != "" {
      n.module_name.trim().to_owned()
    } else {
      ""
    }
    if dir_to_mod.contains(n.rel_dir) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[duplicate-module-node]: duplicate workspace module directory '" +
        n.rel_dir +
        "'",
      )
      continue
    }
    if !manifest_ok || mname == "" {
      invalid_dirs[n.rel_dir] = true
      if mname != "" {
        dir_to_mod[n.rel_dir] = mname
        invalid_mods[mname] = true
      }
      continue
    }
    dir_to_mod[n.rel_dir] = mname
    known_mod_set[mname] = true
    q14_push_unique(known_mods, mname)
    let existing = mod_to_dirs.get(mname).unwrap_or([])
    existing.push(n.rel_dir)
    mod_to_dirs[mname] = existing
  }

  let ambiguous_mods : Map[String, Bool] = Map([])
  for kv in mod_to_dirs {
    let (mname, dirs) = kv
    if dirs.length() > 1 {
      ambiguous_mods[mname] = true
    }
  }

  let adj : Map[String, Array[String]] = Map([])
  for n in workspace_nodes {
    if invalid_dirs.contains(n.rel_dir) {
      continue
    }
    let mname = dir_to_mod.get(n.rel_dir).unwrap_or(n.rel_dir)
    if ambiguous_mods.contains(mname) {
      continue
    }
    let raw_edges = q14_extract_node_edges(n, dir_to_mod)
    let mapped : Array[String] = []
    for e in raw_edges {
      let target = q14_normalize_import_to_module(e, known_mods)
      if target != mname && target != "" {
        q14_push_unique(mapped, target)
      }
    }
    adj[mname] = mapped
  }

  let seen_roots : Map[String, Bool] = Map([])
  for root_dir in core_root_dirs {
    if seen_roots.contains(root_dir) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[duplicate-module-node]: duplicate core root directory '" +
        root_dir +
        "'",
      )
      continue
    }
    seen_roots[root_dir] = true
    if invalid_dirs.contains(root_dir) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[unreadable-core-module]: core module directory '" +
        root_dir +
        "' has unreadable or invalid moon.mod/moon.mod.json manifest",
      )
      continue
    }
    match dir_to_mod.get(root_dir) {
      None => {
        unresolved_count = unresolved_count + 1
        reasons.push(
          "Q14-11[unreadable-core-module]: core module directory '" +
          root_dir +
          "' is missing from workspace manifest scan",
        )
      }
      Some(root_mod) => {
        if ambiguous_mods.contains(root_mod) {
          unresolved_count = unresolved_count + 1
          let dirs = mod_to_dirs.get(root_mod).unwrap_or([])
          reasons.push(
            "Q14-11[unresolved-core-dependency]: ambiguous core module name '" +
            root_mod +
            "' maps to multiple directories: " +
            dirs.join(", "),
          )
          continue
        }
        q14_push_unique(checked_core_modules, root_mod)
        let visited : Map[String, Bool] = Map([])
        let queue : Array[(String, String)] = [(root_mod, root_mod)]
        visited[root_mod] = true
        let mut head = 0
        while head < queue.length() {
          let (cur, path) = queue[head]
          head = head + 1
          let deps = adj.get(cur).unwrap_or([])
          for dep in deps {
            let edge_path = path + " -> " + dep
            if pkg_looks_like_crypto_dep(dep) {
              q14_push_unique(crypto_edges, edge_path)
              q14_push_unique(
                reasons,
                "Q14-11[core-crypto-edge]: forbidden crypto edge: " + edge_path,
              )
            }
            if pkg_looks_like_cardano_dep(dep) {
              q14_push_unique(cardano_edges, edge_path)
              q14_push_unique(
                reasons,
                "Q14-11[core-crypto-edge]: forbidden cardano edge: " + edge_path,
              )
            }
            if q14_is_allowed_stdlib_dep(dep) {
              if known_mod_set.contains(dep) && !visited.contains(dep) {
                visited[dep] = true
                queue.push((dep, edge_path))
              }
              continue
            }
            if ambiguous_mods.contains(dep) {
              unresolved_count = unresolved_count + 1
              let dirs = mod_to_dirs.get(dep).unwrap_or([])
              q14_push_unique(
                reasons,
                "Q14-11[unresolved-core-dependency]: ambiguous dependency '" +
                dep +
                "' on path " +
                edge_path +
                " (directories: " +
                dirs.join(", ") +
                ")",
              )
              continue
            }
            if invalid_mods.contains(dep) || invalid_dirs.contains(dep) {
              unresolved_count = unresolved_count + 1
              q14_push_unique(
                reasons,
                "Q14-11[unreadable-core-module]: unreadable or invalid manifest for dependency '" +
                dep +
                "' on path " +
                edge_path,
              )
              continue
            }
            if !known_mod_set.contains(dep) {
              unresolved_count = unresolved_count + 1
              q14_push_unique(
                reasons,
                "Q14-11[unresolved-core-dependency]: unresolved or missing dependency '" +
                dep +
                "' on path " +
                edge_path,
              )
              continue
            }
            if !visited.contains(dep) {
              visited[dep] = true
              queue.push((dep, edge_path))
            }
          }
        }
      }
    }
  }

  let ok = @proofs.q14_core_closure_admissible(
      checked_core_modules.length(),
      crypto_edges.length(),
      cardano_edges.length(),
      unresolved_count,
    ) &&
    checked_core_modules.length() == core_root_dirs.length() &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    checked_core_modules,
    crypto_edges,
    cardano_edges,
    reasons,
  }
}

///|
/// Outcome of executing one cacheless clean-install `moon build --frozen --deny-warn` (`Q14-06`).
#derive(Eq, @debug.Debug)
pub(all) struct V1CleanInstallTargetOutcome {
  target_dir : String
  copied_clean : Bool
  no_local_cache_copied : Bool
  frozen_build_ok : Bool
  network_fetch_count : Int
  detail : String
}

///|
/// Aggregated clean-install build gate result (`Q14-06`).
#derive(Eq, @debug.Debug)
pub(all) struct V1CleanInstallGateResult {
  ok : Bool
  verdict : EvidenceVerdict
  targets_checked : Int
  failed_targets : Array[String]
  reasons : Array[String]
}

///|
/// Evaluate clean-install build outcomes (`Q14-06`), rejecting any target that
/// fails cacheless `moon build --frozen --deny-warn` or relies on local caches
/// with `Q14-06[clean-install-build-failed]`. Governed by `@proofs.q14_clean_install_admissible`.
pub fn evaluate_v1_clean_install_gate(
  outcomes : Array[V1CleanInstallTargetOutcome],
) -> V1CleanInstallGateResult {
  let reasons : Array[String] = []
  let failed_targets : Array[String] = []
  if outcomes.is_empty() {
    reasons.push(
      "Q14-06[clean-install-build-failed]: zero targets supplied for clean-install verification",
    )
  }
  for o in outcomes {
    let admissible = @proofs.q14_clean_install_admissible(
      o.copied_clean,
      o.no_local_cache_copied,
      o.frozen_build_ok,
      o.network_fetch_count,
    )
    if !admissible {
      q14_push_unique(failed_targets, o.target_dir)
      reasons.push(
        "Q14-06[clean-install-build-failed]: target '" +
        o.target_dir +
        "' failed clean-install frozen build: " +
        o.detail,
      )
    }
  }
  let ok = !outcomes.is_empty() && failed_targets.is_empty() && reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    targets_checked: outcomes.length(),
    failed_targets,
    reasons,
  }
}

///|
/// One submitted stage gate receipt (`Q14-07`, `Q14-08`).
#derive(Eq, @debug.Debug)
pub(all) struct V1StageReceiptSubmission {
  stage_id : String
  receipt_bytes : Bytes
  expected_envelope_sha256 : String
}

///|
/// Result of verifying the crypto domain-pack 6-stage wireup and chained gate receipts (`Q14-07`).
#derive(Eq, @debug.Debug)
pub(all) struct V1CryptoPackStagesResult {
  ok : Bool
  verdict : EvidenceVerdict
  pack_name : String
  declared_stages : Array[String]
  verified_stages : Array[String]
  missing_stages : Array[String]
  reasons : Array[String]
}

///|
/// Compute the exact canonical SHA-256 subject digest for a crypto domain pack (`Q14-07`, `W4-04`).
pub fn compute_v1_crypto_pack_subject_digest(pack_json : String) -> String {
  @ev.sha256_bytes_hex(@utf8.encode(pack_json))
}

///|
/// Build canonical deterministic subject manifest bytes for a non-crypto example
/// package (`Q14-08`, `W4-04`), covering `moon.mod`, `moon.work`, sorted `moon.pkg`
/// files, and sorted `(rel_path, bytes)` source entries.
pub fn compute_v1_noncrypto_subject_manifest_bytes(
  node : V1ModuleGraphNode,
  source_files? : Array[(String, Bytes)] = [],
) -> Bytes {
  let sb = StringBuilder(capacity=512)
  sb.write_string("silverfire-noncrypto-subject/1\n")
  sb.write_string("module:")
  sb.write_string(
    if node.module_name != "" { node.module_name } else { node.rel_dir },
  )
  sb.write_string("\nmod:")
  sb.write_string(@ev.sha256_utf8_hex(node.moon_mod_content))
  sb.write_string("\nwork:")
  sb.write_string(@ev.sha256_utf8_hex(node.moon_work_content))
  sb.write_char('\n')
  let pkg_hashes : Array[String] = []
  for p in node.moon_pkg_contents {
    pkg_hashes.push(@ev.sha256_utf8_hex(p))
  }
  for h in @ev.sort_strings_lex(pkg_hashes, dedup=false) {
    sb.write_string("pkg:")
    sb.write_string(h)
    sb.write_char('\n')
  }
  let src_lines : Array[String] = []
  for pair in source_files {
    let (rel_p, raw) = pair
    src_lines.push(rel_p + ":" + @ev.sha256_bytes_hex(raw))
  }
  for line in @ev.sort_strings_lex(src_lines, dedup=false) {
    sb.write_string("src:")
    sb.write_string(line)
    sb.write_char('\n')
  }
  @utf8.encode(sb.to_string())
}

///|
/// Compute the exact canonical SHA-256 subject digest for a non-crypto example
/// package (`Q14-08`, `W4-04`).
pub fn compute_v1_noncrypto_subject_digest(
  node : V1ModuleGraphNode,
  source_files? : Array[(String, Bytes)] = [],
) -> String {
  @ev.sha256_bytes_hex(
    compute_v1_noncrypto_subject_manifest_bytes(node, source_files~),
  )
}

///|
/// Canonical required backend for each non-crypto example stage 1..4b (`Q14-08`, `W4-04`).
pub fn v1_noncrypto_stage_required_backend(stage_id : String) -> String {
  match stage_id {
    "stage-1" => "moon-test"
    "stage-2" => "mars1"
    "stage-3" => "moon_prove"
    "stage-4a" => "moon_prove"
    "stage-4b" => "benchmark"
    _ => ""
  }
}

///|
fn q14_tool_matches_stage_backend(tool : String, backend : String) -> Bool {
  let t = q14_basename(tool).to_lower()
  let b = backend.trim().to_owned().to_lower()
  if t == "" || b == "" || q14_is_generic_dummy_token(t) {
    return false
  }
  match b {
    "differential-test" =>
      t == "differential-test" ||
      t == "moon" ||
      t == "selune_mcw" ||
      t == "sfmt_bench"
    "cbmc" => t == "cbmc"
    "moon_prove" | "moon-prove" =>
      t == "moon" || t == "moon-prove" || t == "moon_prove"
    "moon-test" => t == "moon" || t == "moon-test"
    "mars1" => t == "mars1"
    // W4-04: Extraction alone (jasmin2ec) MUST NEVER satisfy Stage 5 easycrypt!
    "easycrypt" => t == "easycrypt"
    "benchmark" => t == "sfmt_bench" || t == "benchmark" || t == "moon"
    _ => t == b
  }
}

///|
fn q14_extract_stage_tokens_from_str(raw : String) -> Array[String] {
  let out : Array[String] = []
  let low = raw.to_lower()
  let chars = low.to_array()
  let n = chars.length()
  let mut i = 0
  while i + 6 < n {
    let left_ok = i == 0 || !q14_is_ascii_alnum(chars[i - 1])
    if left_ok &&
      chars[i] == 's' &&
      chars[i + 1] == 't' &&
      chars[i + 2] == 'a' &&
      chars[i + 3] == 'g' &&
      chars[i + 4] == 'e' &&
      chars[i + 5] == '-' &&
      q14_is_ascii_digit(chars[i + 6]) {
      let mut j = i + 6
      while j < n && q14_is_ascii_digit(chars[j]) {
        j += 1
      }
      if j < n && q14_is_ascii_alpha(chars[j]) {
        j += 1
      }
      let right_ok = j == n || !q14_is_ascii_alnum(chars[j])
      if right_ok {
        let sb = StringBuilder(capacity=j - i)
        for p in i..<j {
          sb.write_char(chars[p])
        }
        out.push(sb.to_string())
        i = j
        continue
      }
    }
    i += 1
  }
  out
}

///|
fn q14_method_matches_stage_backend(
  method_name : String,
  stage_id : String,
  backend : String,
) -> Bool {
  let m = method_name.trim().to_owned().to_lower()
  let st = stage_id.trim().to_owned().to_lower()
  let b = backend.trim().to_owned().to_lower()
  if m == "" ||
    q14_is_generic_dummy_token(m) ||
    m == "stage-evidence" ||
    m == "stage-gate" ||
    m == "evidence" ||
    m == "check" {
    return false
  }
  for tok in q14_extract_stage_tokens_from_str(m) {
    if tok != st {
      return false
    }
  }
  if b == "" {
    return m == st + "-evidence"
  }
  match b {
    "differential-test" =>
      m == "differential-test" ||
      m == "sim-parity" ||
      m == "oracle-replay" ||
      m == st + "-differential-test"
    "cbmc" =>
      m == "cbmc" ||
      m == "cbmc-verify" ||
      m == "cbmc-bounded-model-check" ||
      m == st + "-cbmc"
    "moon-test" =>
      m == "moon-test" || m == "moon_test" || m == st + "-moon-test"
    "mars1" =>
      m == "mars1" ||
      m == "mars-check" ||
      m == "mars-audit" ||
      m == st + "-mars1"
    "moon_prove" | "moon-prove" =>
      m == "moon-prove" ||
      m == "moon_prove" ||
      m == "dual-prelude-prove" ||
      m == st + "-moon-prove" ||
      m == st + "-moon_prove"
    // W4-04: Extraction alone (jasmin2ec) or another stage's method MUST NEVER satisfy Stage 5 easycrypt!
    "easycrypt" =>
      m == "easycrypt" ||
      m == "easycrypt-equiv" ||
      m == "easycrypt-verify" ||
      m == st + "-easycrypt"
    "benchmark" =>
      m == "benchmark" ||
      m == "abba-benchmark" ||
      m == "dual-host-scaling" ||
      m == st + "-benchmark"
    _ => m == b || m == st + "-" + b
  }
}

///|
fn q14_find_read_by_rel_path(
  reads : Array[@ev.ReadEntry],
  rel_path : String,
) -> @ev.ReadEntry? {
  let norm_target = match q14_normalize_rel_path(rel_path) {
    Some(p) => p
    None => return None
  }
  for rd in reads {
    if q14_has_raw_traversal_or_backslash(rd.path) {
      continue
    }
    let sha = q14_normalize_sha256(rd.sha256)
    if !@ev.is_raw_sha256_hex(sha) {
      continue
    }
    match q14_normalize_rel_path(rd.path) {
      Some(norm_rd) => if norm_rd == norm_target { return Some(rd) }
      None => ()
    }
  }
  None
}

///|
priv struct Q14StageContractBinding {
  contract_path : String
  contract_sha256 : String
  expected_goal : String
}

///|
priv struct Q14ParsedPackStage {
  stage_id : String
  parent_stage : String
  backend : String
  floor : @ev.EvidenceLevel?
  contract_binding : Q14StageContractBinding?
}

///|
fn q14_is_valid_ec_goal_ident(raw : String) -> Bool {
  let t = raw.trim().to_owned()
  if t == "" || t != raw || !q14_ec_is_ident_token(t) {
    return false
  }
  for i = 0; i < t.length(); i = i + 1 {
    if !q14_ec_is_ident_char(t.code_unit_at(i).to_int()) {
      return false
    }
  }
  let low = t.to_lower()
  low != "true" &&
  low != "false" &&
  low != "admit" &&
  low != "sorry" &&
  low != "axiom" &&
  low != "abort" &&
  low != "lemma" &&
  low != "equiv" &&
  low != "proof" &&
  low != "qed"
}

///|
fn q14_ec_statement_is_trivial(stmt_toks : Array[String]) -> Bool {
  let mut lo = 0
  let mut hi = stmt_toks.length()
  while lo < hi && stmt_toks[lo] == "(" && stmt_toks[hi - 1] == ")" {
    let mut depth = 0
    let mut wraps_whole = true
    for p = lo; p < hi; p = p + 1 {
      if stmt_toks[p] == "(" {
        depth = depth + 1
      } else if stmt_toks[p] == ")" {
        depth = depth - 1
        if depth == 0 && p < hi - 1 {
          wraps_whole = false
          break
        }
      }
    }
    if wraps_whole && depth == 0 {
      lo = lo + 1
      hi = hi - 1
    } else {
      break
    }
  }
  if lo >= hi {
    return true
  }
  let mut has_nontrivial_tok = false
  for p = lo; p < hi; p = p + 1 {
    let low = stmt_toks[p].to_lower()
    if low != "(" &&
      low != ")" &&
      low != "=" &&
      low != ";" &&
      low != "," &&
      low != "true" &&
      low != "false" &&
      low != "trivial" &&
      low != "done" {
      has_nontrivial_tok = true
      break
    }
  }
  !has_nontrivial_tok
}

///|
/// Verify comment-stripped EasyCrypt contract source (`W4-04` fu2):
/// 1. Non-empty token stream.
/// 2. Zero uncommented `admit`, `sorry`, `axiom`, or `abort` tokens.
/// 3. Explicit top-level `lemma <expected_goal>` or `equiv <expected_goal>`
///    declaration with non-trivial statement (rejects `: true.`) and completed
///    proof (`by ... .` or `proof. ... qed.`).
fn q14_verify_easycrypt_contract_goal(
  stripped : String,
  expected_goal : String,
) -> Result[Unit, String] {
  let toks = q14_tokenize_easycrypt(stripped)
  if toks.is_empty() {
    return Err("is empty or comment-only")
  }
  for t in toks {
    let low = t.to_lower()
    if low == "admit" || low == "sorry" || low == "axiom" || low == "abort" {
      return Err("contains forbidden uncommented admit/sorry/axiom")
    }
  }
  let n = toks.length()
  let mut brace_depth = 0
  let mut in_proof = false
  let mut at_stmt_start = true
  let mut found_valid_goal = false
  let mut saw_trivial_goal = false
  let mut idx = 0
  while idx < n {
    let t = toks[idx]
    if in_proof {
      if at_stmt_start && t == "qed" && idx + 1 < n && toks[idx + 1] == "." {
        in_proof = false
        at_stmt_start = true
        idx = idx + 2
        continue
      }
      at_stmt_start = t == "."
      idx = idx + 1
      continue
    }
    if brace_depth == 0 &&
      at_stmt_start &&
      t == "proof" &&
      idx + 1 < n &&
      toks[idx + 1] == "." {
      in_proof = true
      at_stmt_start = true
      idx = idx + 2
      continue
    }
    if brace_depth == 0 &&
      at_stmt_start &&
      (t == "lemma" || t == "equiv") &&
      idx + 1 < n &&
      toks[idx + 1] == expected_goal {
      let mut j = idx + 2
      let mut paren_depth = 0
      let mut colon_idx = -1
      while j < n && toks[j] != "." {
        if toks[j] == "(" {
          paren_depth = paren_depth + 1
        } else if toks[j] == ")" && paren_depth > 0 {
          paren_depth = paren_depth - 1
        } else if toks[j] == ":" && paren_depth == 0 {
          colon_idx = j
          break
        }
        j = j + 1
      }
      if colon_idx >= 0 {
        let stmt_toks : Array[String] = []
        let mut k = colon_idx + 1
        let mut k_paren = 0
        let mut saw_inline_by = false
        while k < n && toks[k] != "." {
          if toks[k] == "(" {
            k_paren = k_paren + 1
          } else if toks[k] == ")" && k_paren > 0 {
            k_paren = k_paren - 1
          }
          if !saw_inline_by && k_paren == 0 && toks[k] == "by" {
            saw_inline_by = true
          }
          if !saw_inline_by {
            stmt_toks.push(toks[k])
          }
          k = k + 1
        }
        if k < n && toks[k] == "." {
          if q14_ec_statement_is_trivial(stmt_toks) {
            saw_trivial_goal = true
          } else if saw_inline_by {
            found_valid_goal = true
          } else if k + 2 < n && toks[k + 1] == "proof" && toks[k + 2] == "." {
            let mut q = k + 3
            let mut q_start = true
            let mut has_qed = false
            while q < n {
              if q_start && toks[q] == "qed" && q + 1 < n && toks[q + 1] == "." {
                has_qed = true
                break
              }
              if q_start &&
                (toks[q] == "lemma" ||
                  toks[q] == "equiv" ||
                  toks[q] == "module" ||
                  toks[q] == "abort") {
                break
              }
              q_start = toks[q] == "."
              q = q + 1
            }
            if has_qed {
              found_valid_goal = true
            }
          }
        }
      }
    }
    if t == "{" {
      brace_depth = brace_depth + 1
      at_stmt_start = false
    } else if t == "}" {
      if brace_depth > 0 {
        brace_depth = brace_depth - 1
      }
      at_stmt_start = false
    } else if t == "." && brace_depth == 0 {
      at_stmt_start = true
    } else {
      at_stmt_start = false
    }
    idx = idx + 1
  }
  if found_valid_goal {
    Ok(())
  } else if saw_trivial_goal {
    Err("expected_goal '" + expected_goal + "' has trivial ': true' statement")
  } else {
    Err(
      "missing proved non-trivial top-level lemma/equiv '" +
      expected_goal +
      "'",
    )
  }
}

///|
fn q14_verify_stage_evidence_command_and_inputs(
  ev_r : @ev.ReceiptV2,
  stage_id : String,
  req_backend : String,
  expected_subject_id : String,
  expected_stage_contracts : Map[String, Q14StageContractBinding],
  read_store : @ev.ReadStore?,
  diag_code_id : String,
  reasons : Array[String],
) -> Bool {
  let cmd = q14_clean_argv(ev_r.provenance().command)
  if cmd.length() < 2 {
    return false
  }
  if q14_tokens_have_path_traversal(cmd) {
    reasons.push(
      diag_code_id +
      "[stage-evidence-input-mismatch]: stage '" +
      stage_id +
      "' Evidence command contains disallowed path traversal or backslash ('" +
      cmd.join(" ") +
      "')",
    )
    return false
  }
  let st_low = stage_id.trim().to_owned().to_lower()
  let mut ok = true
  let mut bound_to_verified_read = false
  let mut bound_to_stage_or_subject = false
  let cmd_ec_candidates : Array[String] = []

  for i in 1..<cmd.length() {
    let tok = cmd[i]
    for st_tok in q14_extract_stage_tokens_from_str(tok) {
      if st_tok != st_low {
        ok = false
        reasons.push(
          diag_code_id +
          "[stage-evidence-input-mismatch]: stage '" +
          stage_id +
          "' Evidence command references foreign stage '" +
          st_tok +
          "' in '" +
          tok +
          "'",
        )
      }
    }
    let cand = q14_extract_token_path_candidate(tok)
    if cand == "" {
      continue
    }
    if cand.to_lower().has_suffix(".ec") {
      cmd_ec_candidates.push(cand)
    }
    if cand == stage_id ||
      cand == expected_subject_id ||
      cand == "STAGE-EV-" + stage_id ||
      cand == "STAGE-" + stage_id {
      bound_to_stage_or_subject = true
    }
    let is_path_like = (
        cand.contains(".") || cand.contains("/") || cand.contains("\\")
      ) &&
      cand != expected_subject_id
    if is_path_like {
      match q14_find_read_by_rel_path(ev_r.reads(), cand) {
        None => {
          ok = false
          reasons.push(
            diag_code_id +
            "[stage-evidence-input-mismatch]: stage '" +
            stage_id +
            "' Evidence command operand '" +
            cand +
            "' does not match any ReadStore-verified path in reads",
          )
        }
        Some(rd) => {
          let mut rd_ok = true
          match read_store {
            Some(rs) =>
              match rs.verify_entry(rd) {
                Ok(_) => ()
                Err(_) => {
                  rd_ok = false
                  ok = false
                  reasons.push(
                    diag_code_id +
                    "[stage-evidence-input-mismatch]: stage '" +
                    stage_id +
                    "' ReadStore failed to verify command operand '" +
                    cand +
                    "'",
                  )
                }
              }
            None => ()
          }
          if rd_ok {
            bound_to_verified_read = true
          }
        }
      }
    }
  }

  let is_stage5_ec = st_low == "stage-5" ||
    req_backend.trim().to_owned().to_lower() == "easycrypt"
  if is_stage5_ec {
    let binding = match expected_stage_contracts.get(stage_id) {
      Some(b) => b
      None => {
        reasons.push(
          diag_code_id +
          "[stage-contract-binding-missing]: stage '" +
          stage_id +
          "' (easycrypt) lacks committed domain-pack contract_path/contract_sha256/expected_goal binding",
        )
        return false
      }
    }
    // (a) Command MUST reference EXACTLY binding.contract_path as its .ec target (zero other .ec files!)
    let mut matched_pinned_ec = 0
    for ec_cand in cmd_ec_candidates {
      match q14_normalize_rel_path(ec_cand) {
        Some(norm) if norm == binding.contract_path =>
          matched_pinned_ec = matched_pinned_ec + 1
        _ => {
          ok = false
          reasons.push(
            diag_code_id +
            "[stage-evidence-input-mismatch]: stage '" +
            stage_id +
            "' Evidence command references unauthorized .ec path '" +
            ec_cand +
            "' (committed pack requires '" +
            binding.contract_path +
            "')",
          )
        }
      }
    }
    if matched_pinned_ec == 0 {
      ok = false
      reasons.push(
        diag_code_id +
        "[stage-evidence-input-mismatch]: stage '" +
        stage_id +
        "' Evidence command must reference committed pack contract_path '" +
        binding.contract_path +
        "'",
      )
    }
    // (c) Extension x-stage.equiv-goal MUST match binding.expected_goal
    let ev_goal = q14_ext_string(ev_r, "x-stage.equiv-goal")
      .unwrap_or("")
      .trim()
      .to_owned()
    if ev_goal != binding.expected_goal {
      ok = false
      reasons.push(
        diag_code_id +
        "[stage-evidence-input-mismatch]: stage '" +
        stage_id +
        "' Evidence receipt extension x-stage.equiv-goal '" +
        ev_goal +
        "' does not match committed pack expected_goal '" +
        binding.expected_goal +
        "'",
      )
    }
    // (b) reads MUST contain binding.contract_path with sha256 == binding.contract_sha256 AND ReadStore MUST verify exact bytes
    let mut pinned_rd : @ev.ReadEntry? = None
    let mut pinned_digest_conflict = false
    for rd in ev_r.reads() {
      if q14_has_raw_traversal_or_backslash(rd.path) {
        continue
      }
      match q14_normalize_rel_path(rd.path) {
        Some(norm_rd) if norm_rd == binding.contract_path => {
          let rd_sha = q14_normalize_sha256(rd.sha256)
          if rd_sha == binding.contract_sha256 {
            pinned_rd = Some(rd)
          } else {
            pinned_digest_conflict = true
          }
        }
        _ => ()
      }
    }
    if pinned_digest_conflict {
      ok = false
      reasons.push(
        diag_code_id +
        "[stage-evidence-input-mismatch]: stage '" +
        stage_id +
        "' Evidence reads digest for '" +
        binding.contract_path +
        "' does not match committed pack contract_sha256 '" +
        binding.contract_sha256 +
        "'",
      )
    } else {
      match pinned_rd {
        None => {
          ok = false
          reasons.push(
            diag_code_id +
            "[stage-evidence-input-mismatch]: stage '" +
            stage_id +
            "' Evidence reads missing committed pack contract_path '" +
            binding.contract_path +
            "' with sha256 '" +
            binding.contract_sha256 +
            "'",
          )
        }
        Some(ec_rd) =>
          match read_store {
            None => {
              ok = false
              reasons.push(
                diag_code_id +
                "[stage-evidence-input-mismatch]: stage '" +
                stage_id +
                "' requires ReadStore bytes to verify committed .ec contract '" +
                binding.contract_path +
                "'",
              )
            }
            Some(rs) =>
              match rs.verify_entry(ec_rd) {
                Err(_) => {
                  ok = false
                  reasons.push(
                    diag_code_id +
                    "[stage-evidence-input-mismatch]: stage '" +
                    stage_id +
                    "' ReadStore digest verification failed for committed .ec contract '" +
                    binding.contract_path +
                    "'",
                  )
                }
                Ok(ec_bytes) => {
                  let actual_sha = @ev.sha256_bytes_hex(ec_bytes)
                  if actual_sha != binding.contract_sha256 {
                    ok = false
                    reasons.push(
                      diag_code_id +
                      "[stage-evidence-input-mismatch]: stage '" +
                      stage_id +
                      "' ReadStore bytes sha256 '" +
                      actual_sha +
                      "' != committed pack contract_sha256 '" +
                      binding.contract_sha256 +
                      "'",
                    )
                  } else {
                    // (d) Comment-stripped AST check: zero admit/sorry/axiom + non-trivial top-level lemma/equiv matching expected_goal
                    let ec_src = @utf8.decode_lossy(ec_bytes)
                    match q14_strip_easycrypt_comments(ec_src) {
                      Err(msg) => {
                        ok = false
                        reasons.push(
                          diag_code_id +
                          "[stage-evidence-input-mismatch]: stage '" +
                          stage_id +
                          "' .ec contract '" +
                          binding.contract_path +
                          "' has invalid comments: " +
                          msg,
                        )
                      }
                      Ok(stripped) =>
                        match
                          q14_verify_easycrypt_contract_goal(
                            stripped,
                            binding.expected_goal,
                          ) {
                          Ok(_) => ()
                          Err(msg) => {
                            ok = false
                            reasons.push(
                              diag_code_id +
                              "[stage-evidence-input-mismatch]: stage '" +
                              stage_id +
                              "' .ec contract '" +
                              binding.contract_path +
                              "' " +
                              msg,
                            )
                          }
                        }
                    }
                  }
                }
              }
          }
      }
    }
  } else if !bound_to_verified_read && !bound_to_stage_or_subject {
    ok = false
    reasons.push(
      diag_code_id +
      "[stage-evidence-input-mismatch]: stage '" +
      stage_id +
      "' Evidence command '" +
      cmd.join(" ") +
      "' does not bind a verified read path, stage_id, or subject_id",
    )
  }
  ok
}

///|
fn q14_stage_command_valid(cmd : Array[String], tool : String) -> Bool {
  let tokens = q14_clean_argv(cmd)
  if tokens.length() < 2 {
    return false
  }
  if q14_has_version_or_help_token(tokens) {
    return false
  }
  let t_base = q14_basename(tool).to_lower()
  let c0_base = q14_basename(tokens[0]).to_lower()
  t_base != "" && !q14_is_generic_dummy_token(t_base) && c0_base == t_base
}

///|
fn q14_checker_level_to_ev_level(lvl : EvidenceLevel) -> @ev.EvidenceLevel {
  match lvl {
    L0 => @ev.L0
    L1 => @ev.L1
    L2 => @ev.L2
    L3 => @ev.L3
  }
}

///|
fn q14_max_ev_level(
  a : @ev.EvidenceLevel,
  b : @ev.EvidenceLevel,
) -> @ev.EvidenceLevel {
  if a.to_rank() >= b.to_rank() {
    a
  } else {
    b
  }
}

///|
fn q14_builtin_crypto_stage_floor(stage_id : String) -> @ev.EvidenceLevel {
  match stage_id {
    "stage-1" => @ev.L1
    "stage-2" => @ev.L1
    "stage-3" => @ev.L2
    "stage-4a" => @ev.L2
    "stage-4b" => @ev.L1
    "stage-5" => @ev.L2
    "stage-6" => @ev.L1
    _ => @ev.L1
  }
}

///|
fn q14_builtin_noncrypto_stage_floor(stage_id : String) -> @ev.EvidenceLevel {
  match stage_id {
    "stage-1" => @ev.L1
    "stage-2" => @ev.L1
    "stage-3" => @ev.L2
    "stage-4a" => @ev.L2
    "stage-4b" => @ev.L1
    _ => @ev.L1
  }
}

///|
fn q14_meets_stage_floor(
  level : @ev.EvidenceLevel,
  result : @ev.EvidenceStatus,
  floor : @ev.EvidenceLevel,
) -> Bool {
  let level_ok = level.to_rank() >= floor.to_rank()
  let status_ok = if floor.to_rank() >= @ev.L2.to_rank() {
    result == @ev.Proved
  } else {
    result == @ev.Passed || result == @ev.Proved
  }
  level_ok && status_ok
}

///|
fn q14_parse_pack_pipeline_stages(
  pack_json : String,
) -> Result[(Array[Q14ParsedPackStage], Array[String]), String] {
  let j = @json.parse(pack_json, reject_duplicate_keys=true) catch {
    e => return Err("Q14-07[incomplete-stage-chain]: invalid JSON: " + e.to_string())
  }
  let root = match j {
    Object(m) => m
    _ =>
      return Err(
        "Q14-07[incomplete-stage-chain]: domain pack root must be JSON object",
      )
  }
  let gate_floors : Map[String, @ev.EvidenceLevel] = Map([])
  match root.get("gates") {
    Some(Array(gates_arr)) =>
      for g_item in gates_arr {
        match g_item {
          Object(gobj) =>
            match gobj.get("gate_id") {
              Some(String(gid)) =>
                match gobj.get("lattice_floor") {
                  Some(String(fstr)) =>
                    match parse_evidence_level(fstr.trim().to_owned()) {
                      Some(fl) =>
                        gate_floors[gid.trim().to_owned()] = q14_checker_level_to_ev_level(
                          fl,
                        )
                      None => ()
                    }
                  _ => ()
                }
              _ => ()
            }
          _ => ()
        }
      }
    _ => ()
  }
  let arr = match root.get("pipeline_stages") {
    Some(Array(xs)) => xs
    _ =>
      return Err(
        "Q14-07[incomplete-stage-chain]: domain pack omits 'pipeline_stages' 6-stage wireup",
      )
  }
  let out : Array[Q14ParsedPackStage] = []
  let binding_errors : Array[String] = []
  let seen_stage_ids : Map[String, Bool] = Map([])
  for item in arr {
    let obj = match item {
      Object(m) => m
      _ =>
        return Err(
          "Q14-07[incomplete-stage-chain]: pipeline_stages entry must be object",
        )
    }
    let stage_id = match obj.get("stage_id") {
      Some(String(s)) => s.trim().to_owned()
      _ =>
        return Err(
          "Q14-07[incomplete-stage-chain]: pipeline_stages entry missing stage_id",
        )
    }
    if stage_id == "" || seen_stage_ids.contains(stage_id) {
      return Err(
        "Q14-07[duplicate-stage-id]: empty or duplicate pipeline_stages stage_id '" +
        stage_id +
        "'",
      )
    }
    seen_stage_ids[stage_id] = true
    let parent_stage = match obj.get("parent_stage") {
      Some(String(s)) => s.trim().to_owned()
      _ => ""
    }
    let gate_id = match obj.get("gate_id") {
      Some(String(s)) => s.trim().to_owned()
      _ => ""
    }
    let mut stage_backend = ""
    let mut parsed_floor : @ev.EvidenceLevel? = None
    match obj.get("backend") {
      Some(String(bname)) => {
        stage_backend = bname.trim().to_owned()
        match parse_registered_core_backend(stage_backend) {
          None =>
            return Err(
              "Q14-07[incomplete-stage-chain]: stage '" +
              stage_id +
              "' references unregistered core backend '" +
              bname +
              "'",
            )
          Some(bk) =>
            match obj.get("lattice_floor") {
              Some(String(fstr)) =>
                match parse_evidence_level(fstr.trim().to_owned()) {
                  None =>
                    return Err(
                      "Q14-07[incomplete-stage-chain]: stage '" +
                      stage_id +
                      "' has invalid lattice_floor '" +
                      fstr +
                      "'",
                    )
                  Some(fl) => {
                    let cap = core_backend_cap_level(bk, exhaustive=true)
                    if fl == L3 || fl.to_rank() > cap.to_rank() {
                      return Err(
                        "Q14-07[incomplete-stage-chain]: stage '" +
                        stage_id +
                        "' lattice_floor '" +
                        fstr +
                        "' exceeds backend cap or claims forbidden L3",
                      )
                    }
                    parsed_floor = Some(q14_checker_level_to_ev_level(fl))
                  }
                }
              _ => ()
            }
        }
      }
      _ => ()
    }
    if gate_id != "" {
      match gate_floors.get(gate_id) {
        Some(gf) =>
          parsed_floor = match parsed_floor {
            Some(pf) => Some(q14_max_ev_level(pf, gf))
            None => Some(gf)
          }
        None => ()
      }
    }
    let is_stage5_ec = stage_id.to_lower() == "stage-5" ||
      stage_backend.to_lower() == "easycrypt"
    let mut contract_binding : Q14StageContractBinding? = None
    if is_stage5_ec {
      let c_path : String? = match obj.get("contract_path") {
        Some(String(raw_p)) =>
          if q14_has_raw_traversal_or_backslash(raw_p) {
            None
          } else {
            match q14_normalize_rel_path(raw_p) {
              Some(norm) if norm.to_lower().has_suffix(".ec") => Some(norm)
              _ => None
            }
          }
        _ => None
      }
      let c_sha : String? = match obj.get("contract_sha256") {
        Some(String(raw_s)) => {
          let norm_s = raw_s.trim().to_owned().to_lower()
          if @ev.is_raw_sha256_hex(norm_s) {
            Some(norm_s)
          } else {
            None
          }
        }
        _ => None
      }
      let c_goal : String? = match obj.get("expected_goal") {
        Some(String(raw_g)) => {
          let g = raw_g.trim().to_owned()
          if q14_is_valid_ec_goal_ident(g) {
            Some(g)
          } else {
            None
          }
        }
        _ => None
      }
      match (c_path, c_sha, c_goal) {
        (Some(contract_path), Some(contract_sha256), Some(expected_goal)) =>
          contract_binding = Some({
            contract_path,
            contract_sha256,
            expected_goal,
          })
        _ =>
          binding_errors.push(
            "Q14-07[stage-contract-binding-missing]: stage '" +
            stage_id +
            "' in domain pack must declare valid contract_path (.ec), contract_sha256 (64-hex), and expected_goal (identifier)",
          )
      }
    }
    let req = match obj.get("required") {
      Some(False) => false
      _ => true
    }
    if req {
      out.push({
        stage_id,
        parent_stage,
        backend: stage_backend,
        floor: parsed_floor,
        contract_binding,
      })
    }
  }
  Ok((out, binding_errors))
}

///|
fn q14_verify_stage_receipt_chain(
  required_stages : Array[String],
  diag_code_id : String,
  diag_prefix : String,
  expected_subject_id : String,
  expected_subject_sha256 : String,
  expected_stage_backends : Map[String, String],
  expected_stage_floors : Map[String, @ev.EvidenceLevel],
  expected_stage_contracts : Map[String, Q14StageContractBinding],
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  stage_receipts : Array[V1StageReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store : @ev.ReadStore?,
) -> (Array[String], Array[String], Bool, Array[String]) {
  let reasons : Array[String] = []
  let verified_stages : Array[String] = []
  let chain_receipts : Array[@ev.ReceiptV2] = []
  let stage_to_receipt : Map[String, @ev.ReceiptV2] = Map([])
  let stage_to_vr : Map[String, @ev.VerifiedReceipt] = Map([])
  let stage_to_env : Map[String, String] = Map([])

  let tree_valid = t08_is_valid_tree_oid(expected_tree_oid)
  let tc_valid = t08_is_valid_toolchain_digest(expected_toolchain_digest)
  if !tree_valid || live_dirty_count != 0 || !tc_valid {
    reasons.push(
      diag_prefix +
      ": stage receipt verification requires valid tree, dirty_count == 0, and valid toolchain digest",
    )
  }

  let norm_subject_sha = q14_normalize_sha256(expected_subject_sha256)
  if expected_subject_id.trim().to_owned() == "" ||
    !@ev.is_raw_sha256_hex(norm_subject_sha) {
    reasons.push(
      diag_code_id +
      "[cross-subject-stage-replay]: expected subject ID or SHA-256 is missing/malformed",
    )
  }

  let norm_ro_env = q14_normalize_sha256(expected_run_open_envelope_sha256)
  let mut run_open_digest = ""
  let mut run_open_vr : @ev.VerifiedReceipt? = None
  match run_open_receipt_bytes {
    None =>
      reasons.push(diag_prefix + ": run-open root receipt is missing")
    Some(ro_raw) =>
      if !@ev.is_raw_sha256_hex(norm_ro_env) {
        reasons.push(
          diag_prefix +
          ": out-of-band expected_run_open_envelope_sha256 is missing or invalid",
        )
      } else {
        match
          gate_verifier.ingest_receipt_bytes(
            ro_raw,
            attachment_store~,
            expected_envelope_sha256=norm_ro_env,
            read_store~,
          ) {
          Err(e) =>
            reasons.push(
              diag_prefix +
              ": GateVerifier rejected run-open receipt: " +
              @debug.to_string(e),
            )
          Ok(vr) => {
            let r = vr.receipt()
            if r.kind() != @ev.RunOpen {
              reasons.push(
                diag_prefix +
                ": run-open receipt kind must be 'run-open'",
              )
            } else if r.result() != @ev.Passed ||
              r.provenance().exit_code != 0 {
              reasons.push(
                "Q14-04[failed-run-open]: stage run-open receipt must have result=='passed' and exit_code==0, got result='" +
                r.result().as_str() +
                "' exit_code=" +
                r.provenance().exit_code.to_string(),
              )
            } else if r.tree() != expected_tree_oid ||
              r.dirty_count() != 0 ||
              r.toolchain_digest() != expected_toolchain_digest {
              reasons.push(
                diag_prefix +
                ": run-open receipt tree/dirty/toolchain binding failed",
              )
            } else {
              run_open_digest = r.receipt_sha256()
              run_open_vr = Some(vr)
              chain_receipts.push(r)
            }
          }
        }
      }
  }

  let seen_evidence_digests : Map[String, String] = Map([])
  let seen_receipt_digests : Map[String, String] = Map([])

  for sub in stage_receipts {
    let env_sha = q14_normalize_sha256(sub.expected_envelope_sha256)
    if !@ev.is_raw_sha256_hex(env_sha) {
      reasons.push(
        diag_prefix +
        ": missing out-of-band envelope digest for stage '" +
        sub.stage_id +
        "'",
      )
      continue
    }
    match
      gate_verifier.ingest_receipt_bytes(
        sub.receipt_bytes,
        attachment_store~,
        expected_envelope_sha256=env_sha,
        read_store~,
      ) {
      Err(e) =>
        match e {
          @ev.ReadUnavailable(_) | @ev.ReadDigestMismatch(..) =>
            reasons.push(
              diag_code_id +
              "[cross-subject-stage-replay]: GateVerifier rejected stage '" +
              sub.stage_id +
              "' read binding (" +
              diag_prefix +
              "): " +
              @debug.to_string(e),
            )
          _ =>
            reasons.push(
              diag_prefix +
              ": GateVerifier rejected stage '" +
              sub.stage_id +
              "' receipt: " +
              @debug.to_string(e),
            )
        }
      Ok(vr) => {
        let r = vr.receipt()
        let ext_stage = q14_ext_string(r, "x-pipeline.stage").unwrap_or("")
        let stage_matches = ext_stage == sub.stage_id && ext_stage != ""
        let passed = (
            r.result() == @ev.Passed || r.result() == @ev.Proved
          ) &&
          r.provenance().exit_code == 0
        let bound = r.kind() == @ev.Gate &&
          r.tree() == expected_tree_oid &&
          r.dirty_count() == 0 &&
          r.toolchain_digest() == expected_toolchain_digest
        if !stage_matches {
          reasons.push(
            diag_prefix +
            ": receipt x-pipeline.stage '" +
            ext_stage +
            "' does not match stage '" +
            sub.stage_id +
            "'",
          )
          continue
        }
        if !passed || !bound {
          reasons.push(
            diag_prefix +
            ": stage '" +
            sub.stage_id +
            "' gate receipt is not a passing Gate (exit_code==0) on the current clean tree",
          )
          continue
        }
        if stage_to_receipt.contains(sub.stage_id) {
          reasons.push(
            diag_prefix +
            ": duplicate stage gate receipt submitted for '" +
            sub.stage_id +
            "'",
          )
          continue
        }

        // W4-04: Enforce exact subject ID, subject SHA-256, run-open envelope,
        // distinct stage evidence digest, non-empty subject-bound reads, and
        // stage-required backend/tool.
        let mut stage_binding_ok = true
        let subj_id = q14_ext_string(r, "x-stage.subject-id")
          .unwrap_or("")
          .trim()
          .to_owned()
        let subj_sha = q14_normalize_sha256(
          q14_ext_string(r, "x-stage.subject-sha256").unwrap_or(""),
        )
        if subj_id != expected_subject_id ||
          !@ev.is_raw_sha256_hex(subj_sha) ||
          subj_sha != norm_subject_sha {
          stage_binding_ok = false
          reasons.push(
            diag_code_id +
            "[cross-subject-stage-replay]: stage '" +
            sub.stage_id +
            "' subject ('" +
            subj_id +
            "', sha='" +
            subj_sha +
            "') does not match requested subject ('" +
            expected_subject_id +
            "', sha='" +
            norm_subject_sha +
            "')",
          )
        }

        let stage_ro_env = q14_normalize_sha256(
          q14_ext_string(r, "x-stage.run-open-envelope").unwrap_or(""),
        )
        if !@ev.is_raw_sha256_hex(stage_ro_env) || stage_ro_env != norm_ro_env {
          stage_binding_ok = false
          reasons.push(
            diag_code_id +
            "[cross-subject-stage-replay]: stage '" +
            sub.stage_id +
            "' x-stage.run-open-envelope '" +
            stage_ro_env +
            "' does not match verified run-open envelope '" +
            norm_ro_env +
            "'",
          )
        }

        let stage_ev_ext_opt = q14_ext_string(r, "x-stage.evidence-sha256")
        let r_self_sha = r.receipt_sha256()
        match seen_receipt_digests.get(r_self_sha) {
          Some(prev_st) => {
            stage_binding_ok = false
            reasons.push(
              diag_code_id +
              "[cross-subject-stage-replay]: stage '" +
              sub.stage_id +
              "' reuses receipt_sha256 already used by '" +
              prev_st +
              "'",
            )
          }
          None => seen_receipt_digests[r_self_sha] = sub.stage_id
        }
        let bound_ev_digests : Array[String] = []
        let mut ev_env_map : Map[String, String] = Map([])
        let mut selected_ev_self_sha = ""
        match r.gate_binding() {
          None => {
            stage_binding_ok = false
            reasons.push(
              diag_code_id +
              "[cross-subject-stage-replay]: stage '" +
              sub.stage_id +
              "' missing gate_binding",
            )
          }
          Some(gb) => {
            if gb.evidence_digests.is_empty() {
              stage_binding_ok = false
              reasons.push(
                diag_code_id +
                "[cross-subject-stage-replay]: stage '" +
                sub.stage_id +
                "' gate_binding.evidence_digests is empty",
              )
            } else {
              let uniq_gb : Map[String, Bool] = Map([])
              for gd in gb.evidence_digests {
                let ngd = q14_normalize_sha256(gd)
                if !@ev.is_raw_sha256_hex(ngd) {
                  stage_binding_ok = false
                  reasons.push(
                    diag_code_id +
                    "[cross-subject-stage-replay]: stage '" +
                    sub.stage_id +
                    "' gate_binding.evidence_digests has invalid digest '" +
                    gd +
                    "'",
                  )
                } else {
                  if !uniq_gb.contains(ngd) {
                    uniq_gb[ngd] = true
                    bound_ev_digests.push(ngd)
                  }
                  match seen_evidence_digests.get(ngd) {
                    Some(prev_st) =>
                      if prev_st != sub.stage_id {
                        stage_binding_ok = false
                        reasons.push(
                          diag_code_id +
                          "[cross-subject-stage-replay]: stage '" +
                          sub.stage_id +
                          "' gate_binding.evidence_digests reuses digest '" +
                          ngd +
                          "' from '" +
                          prev_st +
                          "'",
                        )
                      }
                    None => seen_evidence_digests[ngd] = sub.stage_id
                  }
                }
              }
              match stage_ev_ext_opt {
                Some(raw_sel) => {
                  let sel = q14_normalize_sha256(raw_sel)
                  if !@ev.is_raw_sha256_hex(sel) || !uniq_gb.contains(sel) {
                    stage_binding_ok = false
                    reasons.push(
                      diag_code_id +
                      "[cross-subject-stage-replay]: stage '" +
                      sub.stage_id +
                      "' x-stage.evidence-sha256 is invalid or not bound in gate_binding.evidence_digests",
                    )
                  } else {
                    selected_ev_self_sha = sel
                  }
                }
                None =>
                  if !bound_ev_digests.is_empty() {
                    selected_ev_self_sha = bound_ev_digests[0]
                  }
              }
              match q14_parse_gate_evidence_envelope_map(r) {
                Err(m_err) => {
                  stage_binding_ok = false
                  reasons.push(
                    diag_code_id +
                    "[evidence-envelope-association]: stage '" +
                    sub.stage_id +
                    "' " +
                    m_err,
                  )
                }
                Ok(m) => {
                  ev_env_map = m
                  if ev_env_map.length() != bound_ev_digests.length() {
                    stage_binding_ok = false
                    reasons.push(
                      diag_code_id +
                      "[evidence-envelope-association]: stage '" +
                      sub.stage_id +
                      "' x-stage.evidence-envelopes count (" +
                      ev_env_map.length().to_string() +
                      ") does not match bound gate_binding.evidence_digests count (" +
                      bound_ev_digests.length().to_string() +
                      ")",
                    )
                  }
                  for ngd in bound_ev_digests {
                    match ev_env_map.get(ngd) {
                      None => {
                        stage_binding_ok = false
                        reasons.push(
                          diag_code_id +
                          "[evidence-envelope-association]: stage '" +
                          sub.stage_id +
                          "' bound evidence receipt_sha256 '" +
                          ngd +
                          "' has no envelope association in x-stage.evidence-envelopes",
                        )
                      }
                      Some(env_h) =>
                        match seen_evidence_digests.get(env_h) {
                          Some(prev_st) if prev_st != sub.stage_id => {
                            stage_binding_ok = false
                            reasons.push(
                              diag_code_id +
                              "[cross-subject-stage-replay]: stage '" +
                              sub.stage_id +
                              "' reuses evidence envelope '" +
                              env_h +
                              "' from '" +
                              prev_st +
                              "'",
                            )
                          }
                          _ => seen_evidence_digests[env_h] = sub.stage_id
                        }
                    }
                  }
                }
              }
            }
          }
        }

        // Non-empty reads including exact subject artifact digest
        let mut has_subject_read = false
        for rd in r.reads() {
          if q14_normalize_sha256(rd.sha256) == norm_subject_sha {
            has_subject_read = true
          }
        }
        if !q14_reads_valid_nonempty(r.reads()) || !has_subject_read {
          stage_binding_ok = false
          reasons.push(
            diag_code_id +
            "[unbound-stage-reads]: stage '" +
            sub.stage_id +
            "' receipt must carry non-empty hashed reads including subject digest '" +
            norm_subject_sha +
            "'",
          )
        }

        // Required stage assurance floor, backend/tool, and non-version command on Gate
        let stage_floor = expected_stage_floors
          .get(sub.stage_id)
          .unwrap_or(@ev.L1)
        if !q14_meets_stage_floor(r.evidence_level(), r.result(), stage_floor) {
          stage_binding_ok = false
          reasons.push(
            diag_code_id +
            "[stage-level-floor-not-met]: stage '" +
            sub.stage_id +
            "' gate receipt has level='" +
            r.evidence_level().as_str() +
            "' result='" +
            r.result().as_str() +
            "' (requires >= '" +
            stage_floor.as_str() +
            "'" +
            (if stage_floor.to_rank() >= @ev.L2.to_rank() {
              " and result=='proved'"
            } else {
              ""
            }) +
            ")",
          )
        }

        // SF90-05: Canonical Gate receipt carries backend=="master-coordinator" and
        // valid coordinator provenance; the stage worker backend/tool is verified on
        // the bound Evidence receipt(s) below!
        let gate_tool_base = q14_basename(r.provenance().tool).to_lower()
        if r.backend() != "master-coordinator" ||
          (gate_tool_base != "coordinator" &&
          gate_tool_base != "master-coordinator") {
          stage_binding_ok = false
          reasons.push(
            diag_code_id +
            "[stage-tool-backend-mismatch]: stage '" +
            sub.stage_id +
            "' gate receipt requires backend 'master-coordinator' with coordinator tool, got backend='" +
            r.backend() +
            "' tool='" +
            r.provenance().tool +
            "'",
          )
        }
        if !q14_stage_command_valid(r.provenance().command, r.provenance().tool) {
          stage_binding_ok = false
          reasons.push(
            diag_code_id +
            "[stage-tool-backend-mismatch]: stage '" +
            sub.stage_id +
            "' gate receipt has empty, version/help-only, or tool-mismatched provenance.command",
          )
        }

        let req_backend = expected_stage_backends
          .get(sub.stage_id)
          .unwrap_or("")
          .trim()
          .to_owned()

        // SF90-02 + SF90-05 / W4-04 r3: Resolve EVERY bound Evidence receipt in
        // `gate_binding.evidence_digests` via its pinned envelope SHA-256,
        // verify BOTH envelope hash AND self-digest association, ingest EVERY
        // contributor through Q01 `GateVerifier`, verify worker backend/tool/
        // command on the selected stage Evidence receipt, AND invoke Q01's real
        // gate aggregator (`@ev.check_gate_claims_against_evidence`) to recompute
        // `(agg_result, agg_level)` across ALL contributors so NO passing receipt
        // can hide an inconclusive/failed/nonzero-exit/lower-level sibling!
        let verified_ev_receipts : Array[@ev.VerifiedReceipt] = []
        let mut selected_ev_verified = false
        for bound_self_sha in bound_ev_digests {
          let is_selected = bound_self_sha == selected_ev_self_sha
          match ev_env_map.get(bound_self_sha) {
            None => {
              stage_binding_ok = false
            }
            Some(stage_ev_env_sha) =>
              match attachment_store.get_raw(stage_ev_env_sha) {
                None => {
                  stage_binding_ok = false
                  reasons.push(
                    diag_code_id +
                    "[missing-stage-evidence-bytes]: stage '" +
                    sub.stage_id +
                    "' evidence envelope '" +
                    stage_ev_env_sha +
                    "' (for receipt_sha256 '" +
                    bound_self_sha +
                    "') has no canonical Evidence receipt bytes in AttachmentStore",
                  )
                }
                Some(ev_raw) =>
                  match
                    gate_verifier.ingest_receipt_bytes(
                      ev_raw,
                      attachment_store~,
                      expected_envelope_sha256=stage_ev_env_sha,
                      read_store~,
                    ) {
                    Err(ev_err) => {
                      stage_binding_ok = false
                      reasons.push(
                        diag_code_id +
                        "[unverified-stage-evidence]: GateVerifier rejected stage '" +
                        sub.stage_id +
                        "' Evidence receipt envelope '" +
                        stage_ev_env_sha +
                        "': " +
                        @debug.to_string(ev_err),
                      )
                    }
                    Ok(ev_vr) => {
                      let ev_r = ev_vr.receipt()
                      if ev_r.receipt_sha256() != bound_self_sha ||
                        ev_vr.raw_bytes_sha256() != stage_ev_env_sha {
                        stage_binding_ok = false
                        reasons.push(
                          diag_code_id +
                          "[evidence-digest-envelope-mismatch]: stage '" +
                          sub.stage_id +
                          "' Evidence envelope '" +
                          stage_ev_env_sha +
                          "' verified receipt_sha256='" +
                          ev_r.receipt_sha256() +
                          "' does not match bound self-digest '" +
                          bound_self_sha +
                          "'",
                        )
                      }
                      if ev_r.kind() != @ev.Evidence {
                        stage_binding_ok = false
                        reasons.push(
                          diag_code_id +
                          "[unverified-stage-evidence]: stage '" +
                          sub.stage_id +
                          "' bound receipt '" +
                          bound_self_sha +
                          "' must have kind=='evidence', got '" +
                          ev_r.kind().as_str() +
                          "'",
                        )
                      }
                      if ev_r.issuer().role != @ev.BackendLane {
                        stage_binding_ok = false
                        reasons.push(
                          diag_code_id +
                          "[unverified-stage-evidence]: stage '" +
                          sub.stage_id +
                          "' Evidence receipt '" +
                          bound_self_sha +
                          "' must be issued by a trusted BackendLane issuer",
                        )
                      }
                      if ev_r.tree() != expected_tree_oid ||
                        ev_r.dirty_count() != 0 ||
                        ev_r.toolchain_digest() != expected_toolchain_digest ||
                        ev_r.provenance().exit_code != 0 {
                        stage_binding_ok = false
                        reasons.push(
                          diag_code_id +
                          "[unverified-stage-evidence]: stage '" +
                          sub.stage_id +
                          "' Evidence receipt '" +
                          bound_self_sha +
                          "' failed tree/dirty/toolchain/exit_code==0 binding",
                        )
                      }
                      if !ev_r.result().is_passing() {
                        stage_binding_ok = false
                        reasons.push(
                          diag_code_id +
                          "[inconclusive-stage-evidence]: stage '" +
                          sub.stage_id +
                          "' bound Evidence receipt '" +
                          bound_self_sha +
                          "' has non-passing result='" +
                          ev_r.result().as_str() +
                          "'",
                        )
                      }
                      verified_ev_receipts.push(ev_vr)

                      if is_selected {
                        selected_ev_verified = true
                        let expected_ev_row = "STAGE-EV-" + sub.stage_id
                        if ev_r.row() != expected_ev_row {
                          stage_binding_ok = false
                          reasons.push(
                            diag_code_id +
                            "[stage-evidence-row-mismatch]: stage '" +
                            sub.stage_id +
                            "' Evidence receipt has row '" +
                            ev_r.row() +
                            "' (expected '" +
                            expected_ev_row +
                            "')",
                          )
                        }
                        if !q14_method_matches_stage_backend(
                            ev_r.method_name(),
                            sub.stage_id,
                            req_backend,
                          ) {
                          stage_binding_ok = false
                          reasons.push(
                            diag_code_id +
                            "[stage-tool-backend-mismatch]: stage '" +
                            sub.stage_id +
                            "' Evidence receipt has unauthorized method '" +
                            ev_r.method_name() +
                            "' for backend '" +
                            req_backend +
                            "'",
                          )
                        }
                        if !q14_meets_stage_floor(
                            ev_r.evidence_level(),
                            ev_r.result(),
                            stage_floor,
                          ) {
                          stage_binding_ok = false
                          reasons.push(
                            diag_code_id +
                            "[stage-level-floor-not-met]: stage '" +
                            sub.stage_id +
                            "' Evidence receipt has level='" +
                            ev_r.evidence_level().as_str() +
                            "' result='" +
                            ev_r.result().as_str() +
                            "' (requires >= '" +
                            stage_floor.as_str() +
                            "'" +
                            (if stage_floor.to_rank() >= @ev.L2.to_rank() {
                              " and result=='proved'"
                            } else {
                              ""
                            }) +
                            ")",
                          )
                        }
                        if req_backend != "" {
                          if ev_r.backend() != req_backend ||
                            !q14_tool_matches_stage_backend(
                              ev_r.provenance().tool,
                              req_backend,
                            ) {
                            stage_binding_ok = false
                            reasons.push(
                              diag_code_id +
                              "[stage-tool-backend-mismatch]: stage '" +
                              sub.stage_id +
                              "' Evidence receipt requires backend '" +
                              req_backend +
                              "' with matching tool, got backend='" +
                              ev_r.backend() +
                              "' tool='" +
                              ev_r.provenance().tool +
                              "'",
                            )
                          }
                        }
                        if !q14_stage_command_valid(
                            ev_r.provenance().command,
                            ev_r.provenance().tool,
                          ) {
                          stage_binding_ok = false
                          reasons.push(
                            diag_code_id +
                            "[stage-tool-backend-mismatch]: stage '" +
                            sub.stage_id +
                            "' Evidence receipt has empty, version/help-only, or tool-mismatched provenance.command",
                          )
                        } else if !q14_verify_stage_evidence_command_and_inputs(
                            ev_r,
                            sub.stage_id,
                            req_backend,
                            expected_subject_id,
                            expected_stage_contracts,
                            read_store,
                            diag_code_id,
                            reasons,
                          ) {
                          stage_binding_ok = false
                        }
                        let mut ev_has_subj_read = false
                        for rd in ev_r.reads() {
                          if q14_normalize_sha256(rd.sha256) == norm_subject_sha {
                            ev_has_subj_read = true
                          }
                        }
                        if !q14_reads_valid_nonempty(ev_r.reads()) ||
                          !ev_has_subj_read {
                          stage_binding_ok = false
                          reasons.push(
                            diag_code_id +
                            "[unverified-stage-evidence]: stage '" +
                            sub.stage_id +
                            "' Evidence receipt lacks ReadStore-verified non-empty reads containing subject digest '" +
                            norm_subject_sha +
                            "'",
                          )
                        }
                        let ev_stage_ext = q14_ext_string(
                            ev_r,
                            "x-pipeline.stage",
                          )
                          .unwrap_or("")
                          .trim()
                          .to_owned()
                        let ev_subj_id = q14_ext_string(
                            ev_r,
                            "x-stage.subject-id",
                          )
                          .unwrap_or("")
                          .trim()
                          .to_owned()
                        let ev_subj_sha = q14_normalize_sha256(
                          q14_ext_string(ev_r, "x-stage.subject-sha256").unwrap_or(
                            "",
                          ),
                        )
                        let ev_ro_env = q14_normalize_sha256(
                          q14_ext_string(ev_r, "x-stage.run-open-envelope").unwrap_or(
                            "",
                          ),
                        )
                        if ev_stage_ext != sub.stage_id ||
                          ev_subj_id != expected_subject_id ||
                          ev_subj_sha != norm_subject_sha ||
                          ev_ro_env != norm_ro_env {
                          stage_binding_ok = false
                          reasons.push(
                            diag_code_id +
                            "[unverified-stage-evidence]: stage '" +
                            sub.stage_id +
                            "' Evidence receipt extensions (stage/subject/run-open) do not match Gate receipt binding",
                          )
                        }
                      }
                    }
                  }
              }
          }
        }
        if bound_ev_digests.is_empty() ||
          !selected_ev_verified ||
          verified_ev_receipts.length() != bound_ev_digests.length() {
          stage_binding_ok = false
          reasons.push(
            diag_code_id +
            "[incomplete-stage-evidence-resolution]: stage '" +
            sub.stage_id +
            "' resolved " +
            verified_ev_receipts.length().to_string() +
            " of " +
            bound_ev_digests.length().to_string() +
            " bound evidence receipts",
          )
        } else {
          match @ev.check_gate_claims_against_evidence(r, verified_ev_receipts) {
            Err(agg_err) => {
              stage_binding_ok = false
              reasons.push(
                diag_code_id +
                "[gate-evidence-aggregation-failed]: stage '" +
                sub.stage_id +
                "' rejected by Q01 gate aggregator: " +
                @debug.to_string(agg_err),
              )
            }
            Ok((agg_result, agg_level)) =>
              if !q14_meets_stage_floor(agg_level, agg_result, stage_floor) {
                stage_binding_ok = false
                reasons.push(
                  diag_code_id +
                  "[stage-level-floor-not-met]: stage '" +
                  sub.stage_id +
                  "' Q01 aggregated evidence has level='" +
                  agg_level.as_str() +
                  "' result='" +
                  agg_result.as_str() +
                  "' (requires >= '" +
                  stage_floor.as_str() +
                  "')",
                )
              }
          }
        }

        if stage_binding_ok {
          stage_to_receipt[sub.stage_id] = r
          stage_to_vr[sub.stage_id] = vr
          stage_to_env[sub.stage_id] = env_sha
          chain_receipts.push(r)
        }
      }
    }
  }

  // Verify linear parent-digest chain AND coordinator Q13 transition rules
  // (SF90-01 / Q13-41: run-id consistency, advancing flag, stop-trigger
  // precedence, and unsatisfied-rows constraints) prefix-by-prefix BEFORE
  // crediting any downstream stage.
  let missing_stages : Array[String] = []
  let verified_prefix : Array[@ev.VerifiedReceipt] = []
  let mut expected_parent = run_open_digest
  let mut expected_parent_env = norm_ro_env
  let mut linear_ok = false
  match run_open_vr {
    Some(ro_vr) =>
      match
        @coord.verify_verified_pipeline_gate_chain(
          [ro_vr],
          gate_verifier~,
          expected_tree_oid=Some(expected_tree_oid),
          expected_toolchain_digest=Some(expected_toolchain_digest),
        ) {
        Ok(_) => {
          verified_prefix.push(ro_vr)
          linear_ok = true
        }
        Err(msg) => {
          linear_ok = false
          reasons.push(
            diag_code_id +
            "[pipeline-transition-rejected]: run-open rejected by coordinator Q13 chain verifier: " +
            msg,
          )
        }
      }
    None => linear_ok = false
  }
  let mut chain_broken = !linear_ok
  for st in required_stages {
    match stage_to_vr.get(st) {
      None => {
        missing_stages.push(st)
        linear_ok = false
        chain_broken = true
        reasons.push(
          diag_prefix + ": missing verified gate receipt for '" + st + "'",
        )
      }
      Some(st_vr) => {
        let r = st_vr.receipt()
        if chain_broken {
          missing_stages.push(st)
          linear_ok = false
          reasons.push(
            diag_code_id +
            "[pipeline-transition-blocked]: stage '" +
            st +
            "' not credited because an earlier stage in the pipeline chain failed Q13 transition verification",
          )
        } else {
          let p_env_ext = q14_ext_string(r, "x-stage.parent-envelope")
            .unwrap_or("")
            .trim()
            .to_owned()
          let p_env_ok = p_env_ext == "" ||
            q14_normalize_sha256(p_env_ext) == expected_parent_env
          if expected_parent == "" ||
            !r.parent_digests().contains(expected_parent) ||
            !p_env_ok {
            linear_ok = false
            chain_broken = true
            missing_stages.push(st)
            reasons.push(
              diag_prefix +
              ": stage '" +
              st +
              "' parent link does not chain from predecessor '" +
              expected_parent +
              "'",
            )
          } else {
            let candidate_prefix : Array[@ev.VerifiedReceipt] = []
            for p in verified_prefix {
              candidate_prefix.push(p)
            }
            candidate_prefix.push(st_vr)
            match
              @coord.verify_verified_pipeline_gate_chain(
                candidate_prefix,
                gate_verifier~,
                expected_tree_oid=Some(expected_tree_oid),
                expected_toolchain_digest=Some(expected_toolchain_digest),
              ) {
              Ok(_) => {
                verified_prefix.push(st_vr)
                verified_stages.push(st)
                expected_parent = r.receipt_sha256()
                expected_parent_env = stage_to_env.get(st).unwrap_or("")
              }
              Err(msg) => {
                linear_ok = false
                chain_broken = true
                missing_stages.push(st)
                reasons.push(
                  diag_code_id +
                  "[pipeline-transition-rejected]: stage '" +
                  st +
                  "' rejected by coordinator Q13 transition verifier: " +
                  msg,
                )
              }
            }
          }
        }
      }
    }
  }

  let mut graph_ok = false
  if !chain_receipts.is_empty() && run_open_digest != "" {
    match @ev.verify_gate_chain(chain_receipts) {
      Ok(_) => graph_ok = true
      Err(e) =>
        reasons.push(
          diag_prefix +
          ": libs/evidence verify_gate_chain failed: " +
          @debug.to_string(e),
        )
    }
  }
  ignore(stage_to_receipt)
  (verified_stages, missing_stages, linear_ok && graph_ok, reasons)
}

///|
fn q14_ct_eq_str(a : String, b : String) -> Bool {
  @ev.constant_time_eq_bytes(@utf8.encode(a), @utf8.encode(b))
}

///|
/// Verify `Q14-07`: crypto domain pack declares all 6 pipeline stages (`stage-1`,
/// `stage-2`, `stage-3`, `stage-4a`, `stage-4b`, `stage-5`, `stage-6`) AND all 7
/// checkpoints carry verified subject-bound chained `Gate` `ReceiptV2`s rooted
/// at `run-open` with distinct evidence digests, non-empty subject-bound reads,
/// and stage-matching backend/tool (`W4-04`).
/// When `require_committed_git_pack` is set or `committed_git_pack_bytes` is
/// supplied, binds the supplied pack digest to the verified Git tree blob
/// `libs/silverfire_mt/crypto-domain-pack.json` BEFORE parsing pipeline stages
/// or deriving Stage 5 expectations.
/// Rejects omitted stages (such as `stage-4b` or `stage-6`) with
/// `Q14-07[incomplete-stage-chain]`, and cross-subject/reused replay with
/// `Q14-07[cross-subject-stage-replay]`.
/// Governed by `@proofs.q14_crypto_pack_six_stages_admissible`.
pub fn check_v1_crypto_pack_six_stages(
  pack_json : String,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  stage_receipts : Array[V1StageReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
  committed_git_pack_bytes? : Bytes? = None,
  require_committed_git_pack? : Bool = false,
  supplied_pack_bytes? : Bytes? = None,
) -> V1CryptoPackStagesResult {
  let reasons : Array[String] = []
  if require_committed_git_pack || (committed_git_pack_bytes is Some(_)) {
    match committed_git_pack_bytes {
      None => {
        reasons.push(
          "Q14-07[pack-git-tree-missing]: libs/silverfire_mt/crypto-domain-pack.json missing or unreadable from verified Git tree",
        )
        return {
          ok: false,
          verdict: Failed,
          pack_name: "",
          declared_stages: [],
          verified_stages: [],
          missing_stages: v1_crypto_six_stage_ids(),
          reasons,
        }
      }
      Some(git_bytes) =>
        if git_bytes.length() == 0 {
          reasons.push(
            "Q14-07[pack-git-tree-missing]: libs/silverfire_mt/crypto-domain-pack.json missing or unreadable from verified Git tree",
          )
          return {
            ok: false,
            verdict: Failed,
            pack_name: "",
            declared_stages: [],
            verified_stages: [],
            missing_stages: v1_crypto_six_stage_ids(),
            reasons,
          }
        } else {
          let git_sha = @ev.sha256_bytes_hex(git_bytes)
          let supplied_sha = match supplied_pack_bytes {
            Some(sb) => @ev.sha256_bytes_hex(sb)
            None => @ev.sha256_utf8_hex(pack_json)
          }
          let pack_json_sha = @ev.sha256_utf8_hex(pack_json)
          if !q14_ct_eq_str(supplied_sha, git_sha) ||
            !q14_ct_eq_str(pack_json_sha, git_sha) {
            reasons.push(
              "Q14-07[pack-git-tree-mismatch]: supplied --pack sha256 '" +
              supplied_sha +
              "' does not match verified Git tree blob libs/silverfire_mt/crypto-domain-pack.json sha256 '" +
              git_sha +
              "'",
            )
            return {
              ok: false,
              verdict: Failed,
              pack_name: "",
              declared_stages: [],
              verified_stages: [],
              missing_stages: v1_crypto_six_stage_ids(),
              reasons,
            }
          }
        }
    }
  }
  let mut pack_name = ""
  let mut pack_valid = false
  match parse_and_validate_domain_pack_json(pack_json) {
    Ok(rec) => {
      pack_name = rec.pack_name
      pack_valid = true
    }
    Err(e) =>
      reasons.push("Q14-07[incomplete-stage-chain]: invalid domain pack: " + e)
  }

  let declared_stages : Array[String] = []
  let declared_parents : Map[String, String] = Map([])
  let declared_backends : Map[String, String] = Map([])
  let declared_floors : Map[String, @ev.EvidenceLevel] = Map([])
  let declared_contracts : Map[String, Q14StageContractBinding] = Map([])
  for sid in v1_crypto_six_stage_ids() {
    declared_floors[sid] = q14_builtin_crypto_stage_floor(sid)
  }
  match q14_parse_pack_pipeline_stages(pack_json) {
    Ok((entries, binding_errors)) => {
      for st_entry in entries {
        let sid = st_entry.stage_id
        q14_push_unique(declared_stages, sid)
        declared_parents[sid] = st_entry.parent_stage
        if st_entry.backend != "" {
          declared_backends[sid] = st_entry.backend
        }
        let base_floor = q14_builtin_crypto_stage_floor(sid)
        declared_floors[sid] = match st_entry.floor {
          Some(fl) => q14_max_ev_level(base_floor, fl)
          None => base_floor
        }
        match st_entry.contract_binding {
          Some(cb) => declared_contracts[sid] = cb
          None => ()
        }
      }
      for be in binding_errors {
        q14_push_unique(reasons, be)
      }
    }
    Err(e) => reasons.push(e)
  }

  let expected_parent_map : Array[(String, String)] = [
    ("stage-1", "run-open"),
    ("stage-2", "stage-1"),
    ("stage-3", "stage-2"),
    ("stage-4a", "stage-3"),
    ("stage-4b", "stage-4a"),
    ("stage-5", "stage-4b"),
    ("stage-6", "stage-5"),
  ]
  for pair in expected_parent_map {
    let (sid, exp_p) = pair
    if !declared_stages.contains(sid) {
      reasons.push(
        "Q14-07[incomplete-stage-chain]: crypto pack omits pipeline stage '" +
        sid +
        "'",
      )
    } else if declared_parents.get(sid).unwrap_or("") != exp_p {
      reasons.push(
        "Q14-07[incomplete-stage-chain]: crypto pack stage '" +
        sid +
        "' parent_stage must be '" +
        exp_p +
        "'",
      )
    }
  }

  let pack_subject_sha = compute_v1_crypto_pack_subject_digest(pack_json)
  let (verified_stages, missing_stages, chain_ok, chain_reasons) = q14_verify_stage_receipt_chain(
    v1_crypto_six_stage_ids(),
    "Q14-07",
    "Q14-07[incomplete-stage-chain]",
    pack_name,
    pack_subject_sha,
    declared_backends,
    declared_floors,
    declared_contracts,
    run_open_receipt_bytes,
    expected_run_open_envelope_sha256,
    stage_receipts,
    expected_tree_oid,
    live_dirty_count,
    expected_toolchain_digest,
    gate_verifier,
    attachment_store,
    read_store,
  )
  for r in chain_reasons {
    q14_push_unique(reasons, r)
  }

  let ok = @proofs.q14_crypto_pack_six_stages_admissible(
      pack_valid,
      declared_stages.contains("stage-1"),
      declared_stages.contains("stage-2"),
      declared_stages.contains("stage-3"),
      declared_stages.contains("stage-4a"),
      declared_stages.contains("stage-4b"),
      declared_stages.contains("stage-5"),
      declared_stages.contains("stage-6"),
      verified_stages.contains("stage-1"),
      verified_stages.contains("stage-2"),
      verified_stages.contains("stage-3"),
      verified_stages.contains("stage-4a"),
      verified_stages.contains("stage-4b"),
      verified_stages.contains("stage-5"),
      verified_stages.contains("stage-6"),
      chain_ok,
    ) &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    pack_name,
    declared_stages,
    verified_stages,
    missing_stages,
    reasons,
  }
}

///|
fn q14_scan_noncrypto_forbidden_imports(
  node : V1ModuleGraphNode,
) -> Array[String] {
  let bad : Array[String] = []
  let mod_sum = parse_moon_mod_manifest(node.rel_dir, node.moon_mod_content)
  for imp in mod_sum.imports {
    let low = imp.to_lower()
    if low.contains("crypto") || low.contains("cardano") {
      q14_push_unique(bad, imp)
    }
  }
  for pkg_txt in node.moon_pkg_contents {
    for imp in parse_moon_pkg_imports(pkg_txt) {
      let low = imp.to_lower()
      if low.contains("crypto") || low.contains("cardano") {
        q14_push_unique(bad, imp)
      }
    }
  }
  for mem in parse_moon_work_members(node.moon_work_content) {
    let low = mem.to_lower()
    if low.contains("crypto") || low.contains("cardano") {
      q14_push_unique(bad, mem)
    }
  }
  bad
}

///|
/// Result of verifying the non-crypto example stages 1..4 and zero-crypto rule (`Q14-08`).
#derive(Eq, @debug.Debug)
pub(all) struct V1NonCryptoStages1To4Result {
  ok : Bool
  verdict : EvidenceVerdict
  package_dir : String
  forbidden_imports : Array[String]
  verified_stages : Array[String]
  missing_stages : Array[String]
  reasons : Array[String]
}

///|
/// Verify `Q14-08`: non-crypto example target has ZERO crypto/cardano imports
/// (`Q14-08[noncrypto-imports-crypto]`) and valid subject-bound chained gate
/// receipts across `stage-1`, `stage-2`, `stage-3`, `stage-4a`, `stage-4b`
/// with distinct stage evidence digests, non-empty subject-bound reads, and
/// matching stage backends (`W4-04`).
/// Governed by `@proofs.q14_noncrypto_stages1to4_admissible`.
pub fn check_v1_noncrypto_stages_1_to_4(
  example_node : V1ModuleGraphNode,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  stage_receipts : Array[V1StageReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
  source_files? : Array[(String, Bytes)] = [],
) -> V1NonCryptoStages1To4Result {
  let reasons : Array[String] = []
  let forbidden_imports = q14_scan_noncrypto_forbidden_imports(example_node)
  for bad in forbidden_imports {
    reasons.push(
      "Q14-08[noncrypto-imports-crypto]: non-crypto example '" +
      example_node.rel_dir +
      "' imports forbidden package '" +
      bad +
      "'",
    )
  }

  let subject_id = if example_node.module_name.trim().to_owned() != "" {
    example_node.module_name.trim().to_owned()
  } else {
    example_node.rel_dir.trim().to_owned()
  }
  let subject_sha = compute_v1_noncrypto_subject_digest(
    example_node,
    source_files~,
  )
  let stage_backends : Map[String, String] = Map([])
  let stage_floors : Map[String, @ev.EvidenceLevel] = Map([])
  for sid in v1_noncrypto_stage1to4_ids() {
    stage_backends[sid] = v1_noncrypto_stage_required_backend(sid)
    stage_floors[sid] = q14_builtin_noncrypto_stage_floor(sid)
  }

  let (verified_stages, missing_stages, chain_ok, chain_reasons) = q14_verify_stage_receipt_chain(
    v1_noncrypto_stage1to4_ids(),
    "Q14-08",
    "Q14-08[incomplete-noncrypto-stages]",
    subject_id,
    subject_sha,
    stage_backends,
    stage_floors,
    Map([]),
    run_open_receipt_bytes,
    expected_run_open_envelope_sha256,
    stage_receipts,
    expected_tree_oid,
    live_dirty_count,
    expected_toolchain_digest,
    gate_verifier,
    attachment_store,
    read_store,
  )
  for r in chain_reasons {
    q14_push_unique(reasons, r)
  }

  let zero_crypto = forbidden_imports.is_empty()
  let ok = @proofs.q14_noncrypto_stages1to4_admissible(
      zero_crypto,
      verified_stages.contains("stage-1"),
      verified_stages.contains("stage-2"),
      verified_stages.contains("stage-3"),
      verified_stages.contains("stage-4a"),
      verified_stages.contains("stage-4b"),
      chain_ok,
    ) &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    package_dir: example_node.rel_dir,
    forbidden_imports,
    verified_stages,
    missing_stages,
    reasons,
  }
}

///|
/// Result of inspecting the non-crypto Stage 5 kernel package for an EasyCrypt
/// functional specification (`Q14-10`).
#derive(Eq, @debug.Debug)
pub(all) struct V1Stage5EasyCryptSpecResult {
  ok : Bool
  verdict : EvidenceVerdict
  package_dir : String
  kernel_name : String
  ec_spec_path : String
  stage5_gate_allowed : Bool
  reasons : Array[String]
}

///|
/// Strip ALL EasyCrypt block comments `(* ... *)` including nested comments
/// `(* (* ... *) *)` before AST/token parsing (`Q14-10`, `W4-04`).
/// Fails closed on unterminated `(*` or stray `*)`.
fn q14_strip_easycrypt_comments(src : String) -> Result[String, String] {
  let sb = StringBuilder(capacity=src.length())
  let n = src.length()
  let mut i = 0
  let mut depth = 0
  let mut in_str = false
  let mut esc = false
  while i < n {
    let c = src.code_unit_at(i).to_int()
    if depth == 0 && in_str {
      sb.write_char(Int::unsafe_to_char(c))
      if esc {
        esc = false
      } else if c == 0x5C {
        esc = true
      } else if c == 0x22 {
        in_str = false
      }
      i = i + 1
    } else if depth == 0 && c == 0x22 {
      in_str = true
      sb.write_char('"')
      i = i + 1
    } else if c == 0x28 && i + 1 < n && src.code_unit_at(i + 1).to_int() == 0x2A {
      depth = depth + 1
      i = i + 2
    } else if c == 0x2A && i + 1 < n && src.code_unit_at(i + 1).to_int() == 0x29 {
      if depth == 0 {
        return Err("stray EasyCrypt comment terminator '*)'")
      }
      depth = depth - 1
      if depth == 0 {
        sb.write_char(' ')
      }
      i = i + 2
    } else {
      if depth == 0 {
        sb.write_char(Int::unsafe_to_char(c))
      }
      i = i + 1
    }
  }
  if depth > 0 {
    return Err("unterminated EasyCrypt block comment '(*'")
  }
  Ok(sb.to_string())
}

///|
fn q14_ec_is_ident_char(cu : Int) -> Bool {
  (cu >= 0x41 && cu <= 0x5A) ||
  (cu >= 0x61 && cu <= 0x7A) ||
  (cu >= 0x30 && cu <= 0x39) ||
  cu == 0x5F ||
  cu == 0x27
}

///|
fn q14_ec_is_ident_start(cu : Int) -> Bool {
  (cu >= 0x41 && cu <= 0x5A) ||
  (cu >= 0x61 && cu <= 0x7A) ||
  cu == 0x5F
}

///|
fn q14_ec_is_ident_token(tok : String) -> Bool {
  tok.length() > 0 && q14_ec_is_ident_start(tok.code_unit_at(0).to_int())
}

///|
fn q14_tokenize_easycrypt(stripped : String) -> Array[String] {
  let toks : Array[String] = []
  let n = stripped.length()
  let mut i = 0
  while i < n {
    let cu = stripped.code_unit_at(i).to_int()
    if cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D {
      i = i + 1
    } else if q14_ec_is_ident_char(cu) {
      let start = i
      while i < n && q14_ec_is_ident_char(stripped.code_unit_at(i).to_int()) {
        i = i + 1
      }
      toks.push(stripped[start:i].to_owned())
    } else if cu == 0x2E {
      // Only treat `.` followed by whitespace or EOF as a statement terminator;
      // `.` inside qualified names (`M.proc`) or tuple projections (`.`) is a separator.
      if i + 1 == n || stripped.code_unit_at(i + 1).to_int() <= 0x20 {
        toks.push(".")
      }
      i = i + 1
    } else if cu == 0x7B ||
      cu == 0x7D ||
      cu == 0x28 ||
      cu == 0x29 ||
      cu == 0x3A ||
      cu == 0x3D ||
      cu == 0x3B ||
      cu == 0x2C {
      toks.push(stripped[i:i + 1].to_owned())
      i = i + 1
    } else {
      i = i + 1
    }
  }
  toks
}

///|
/// Parse structured EasyCrypt declarations over comment-stripped tokens (`Q14-10`, `W4-04`).
/// Returns `(has_require_import, has_module_proc, has_lemma_or_equiv_ref, has_admit_or_sorry)`.
fn q14_parse_easycrypt_contract_ast(
  toks : Array[String],
  kernel_name : String,
) -> (Bool, Bool, Bool, Bool) {
  let k = kernel_name.trim().to_owned()
  let k_proc = k + "_proc"
  let n = toks.length()
  let mut has_require_import = false
  let mut has_module_proc = false
  let mut has_lemma_or_equiv = false
  let mut has_admit_or_sorry = false

  for idx = 0; idx < n; idx = idx + 1 {
    let t = toks[idx]
    let low = t.to_lower()
    if low == "admit" || low == "sorry" {
      has_admit_or_sorry = true
    }

    // 1. `require import <Mod>+ .`
    if t == "require" && idx + 2 < n && toks[idx + 1] == "import" {
      let mut j = idx + 2
      let mut mod_count = 0
      while j < n && toks[j] != "." {
        if q14_ec_is_ident_token(toks[j]) {
          mod_count = mod_count + 1
        }
        j = j + 1
      }
      if j < n && toks[j] == "." && mod_count > 0 {
        has_require_import = true
      }
    }

    // 2. `module <Name> [: <ModType>] = { ... proc <kernel_name>(...) ... }`
    if t == "module" && idx + 3 < n && toks[idx + 1] != "type" &&
      q14_ec_is_ident_token(toks[idx + 1]) {
      let mut j = idx + 2
      // Skip optional `: <ModType>` or functor params `(<Args>)` before `=`
      while j < n && toks[j] != "=" && toks[j] != "." && toks[j] != "{" {
        j = j + 1
      }
      if j + 1 < n && toks[j] == "=" && toks[j + 1] == "{" {
        let mut brace_depth = 1
        let mut p = j + 2
        while p < n && brace_depth > 0 {
          if toks[p] == "{" {
            brace_depth = brace_depth + 1
          } else if toks[p] == "}" {
            brace_depth = brace_depth - 1
          } else if toks[p] == "proc" && p + 2 < n {
            let pname = toks[p + 1]
            if (pname == k || pname == k_proc) && toks[p + 2] == "(" {
              has_module_proc = true
            }
          }
          p = p + 1
        }
      }
    }

    // 3. `lemma` / `equiv` statement referencing `<kernel_name>`
    if (t == "lemma" || t == "equiv") && idx + 2 < n &&
      q14_ec_is_ident_token(toks[idx + 1]) {
      let mut j = idx + 2
      let mut refs_kernel = false
      while j < n && toks[j] != "." {
        if toks[j] == k || toks[j] == k_proc {
          refs_kernel = true
        }
        j = j + 1
      }
      if j < n && toks[j] == "." && refs_kernel {
        has_lemma_or_equiv = true
      }
    }
  }
  (has_require_import, has_module_proc, has_lemma_or_equiv, has_admit_or_sorry)
}

///|
/// Verify `Q14-10` (`W4-04`): inspect the non-crypto Stage 5 kernel package for
/// a structured, uncommented EasyCrypt functional specification (`.ec`) bound to
/// `kernel_name`:
/// - Strips ALL EasyCrypt block comments `(* ... *)` (including nested comments)
///   BEFORE parsing.
/// - Requires uncommented `require import ...`, an uncommented
///   `module <Name> = { proc <kernel_name>(...) ... }`, and an uncommented
///   `lemma`/`equiv` referencing `<kernel_name>`.
/// - Rejects comment-only or empty contracts with
///   `Q14-10[comment-only-or-empty-ec-contract]` and `admit`/`sorry` with
///   `Q14-10[ec-contract-admit-or-sorry]`.
/// - Keeps live `easycrypt` execution honestly `NEEDS-RUN` and `Q14-09` held.
/// Governed directly by `@proofs.non_crypto_stage5_easycrypt_spec_ok`.
pub fn check_v1_noncrypto_stage5_easycrypt_spec(
  package_dir : String,
  kernel_name : String,
  kernel_source_present : Bool,
  ec_spec_path : String,
  ec_spec_content : String?,
  example_node : V1ModuleGraphNode,
) -> V1Stage5EasyCryptSpecResult {
  let reasons : Array[String] = []
  let forbidden = q14_scan_noncrypto_forbidden_imports(example_node)
  let zero_crypto = forbidden.is_empty()
  for bad in forbidden {
    reasons.push(
      "Q14-10[noncrypto-imports-crypto]: Stage 5 non-crypto package imports forbidden package '" +
      bad +
      "'",
    )
  }
  if !kernel_source_present {
    reasons.push(
      "Q14-10[missing-easycrypt-spec]: Stage 5 kernel source for '" +
      kernel_name +
      "' is missing",
    )
  }
  let mut ec_present = false
  let mut ec_nonempty = false
  let mut binds_kernel = false
  let mut has_contract = false
  match ec_spec_content {
    None =>
      reasons.push(
        "Q14-10[missing-easycrypt-spec]: missing EasyCrypt functional specification '" +
        ec_spec_path +
        "' — Stage 5 gate receipt blocked",
      )
    Some(src) => {
      ec_present = ec_spec_path.has_suffix(".ec")
      if !ec_present {
        reasons.push(
          "Q14-10[missing-easycrypt-spec]: specification path '" +
          ec_spec_path +
          "' is not an EasyCrypt .ec file",
        )
      }
      match q14_strip_easycrypt_comments(src) {
        Err(ce) =>
          reasons.push(
            "Q14-10[comment-only-or-empty-ec-contract]: malformed EasyCrypt comments in '" +
            ec_spec_path +
            "': " +
            ce,
          )
        Ok(stripped) => {
          let toks = q14_tokenize_easycrypt(stripped)
          ec_nonempty = !toks.is_empty()
          if !ec_nonempty {
            reasons.push(
              "Q14-10[comment-only-or-empty-ec-contract]: EasyCrypt spec '" +
              ec_spec_path +
              "' is empty or comment-only after stripping (* ... *) comments (Q14-10[missing-easycrypt-spec])",
            )
          } else {
            let (has_req, has_mod_proc, has_lem, has_admit) = q14_parse_easycrypt_contract_ast(
              toks, kernel_name,
            )
            if has_admit {
              reasons.push(
                "Q14-10[ec-contract-admit-or-sorry]: EasyCrypt spec '" +
                ec_spec_path +
                "' contains forbidden uncommented admit/sorry",
              )
            }
            if !has_req {
              reasons.push(
                "Q14-10[comment-only-or-empty-ec-contract]: EasyCrypt spec '" +
                ec_spec_path +
                "' lacks uncommented 'require import ... .'",
              )
            }
            if !has_mod_proc {
              reasons.push(
                "Q14-10[comment-only-or-empty-ec-contract]: EasyCrypt spec '" +
                ec_spec_path +
                "' lacks uncommented 'module <Name> = { proc " +
                kernel_name +
                "(...) ... }'",
              )
            }
            if !has_lem {
              reasons.push(
                "Q14-10[comment-only-or-empty-ec-contract]: EasyCrypt spec '" +
                ec_spec_path +
                "' lacks uncommented lemma/equiv referencing '" +
                kernel_name +
                "'",
              )
            }
            binds_kernel = kernel_name.trim().to_owned() != "" &&
              has_mod_proc &&
              has_lem
            has_contract = has_req && has_mod_proc && has_lem && !has_admit
          }
        }
      }
    }
  }

  let stage5_gate_allowed = @proofs.non_crypto_stage5_easycrypt_spec_ok(
    kernel_source_present, ec_present, ec_nonempty, binds_kernel, has_contract, zero_crypto,
  )
  let ok = stage5_gate_allowed && reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    package_dir,
    kernel_name,
    ec_spec_path,
    stage5_gate_allowed,
    reasons,
  }
}
