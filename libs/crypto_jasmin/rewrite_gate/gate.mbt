///|
/// Stage 5/6 Jasmin Rewrite Gate, Search Feedback Validator, Checker-Cell Boundary
/// Enforcer, and x86-64 `jasminc 2026.09.1` Pin Checker (`Q12-04`..`Q12-19`).
///
/// Wave 1-3 Audit Invariants:
/// - Out-of-band authority: expected digests, pinned `jasminc` SHA-256, frozen
///   reference SHA-256, reference compile flags, reference `-stack-zero` mode,
///   build environment ID, and expected receipt envelopes come exclusively from
///   `AuthoritativeReferenceConfig` (never from `CandidateSubmission`).
/// - Every observation/equivalence `ReceiptV2` is verified via `hoskinson/agentic_evidence`
///   `GateVerifier::ingest_receipt_bytes`.
/// - Every gate decision is directly governed by dual-prelude `moon prove` kernels
///   in `hoskinson/crypto_jasmin_rewrite_gate/proofs` (ZERO ignored `@proofs.*` calls).

///|
fn normalize_sha256_strict(raw : String) -> String? {
  if @ev.is_raw_sha256_hex(raw) {
    return Some(raw)
  }
  if raw.has_prefix("sha256:") {
    let hex = @ev.extract_sha256_hex(raw)
    if @ev.is_raw_sha256_hex(hex) {
      return Some(hex)
    }
  }
  None
}

///|
fn sha256_ct_eq(a : String, b : String) -> Bool {
  match (normalize_sha256_strict(a), normalize_sha256_strict(b)) {
    (Some(ha), Some(hb)) =>
      @ev.constant_time_eq_bytes(@utf8.encode(ha), @utf8.encode(hb))
    _ => false
  }
}

///|
fn receipt_find_ext_string(r : @ev.ReceiptV2, key : String) -> String? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtString(v) => return Some(v)
        _ => return None
      }
    }
  }
  None
}

///|
fn receipt_find_ext_string_array(
  r : @ev.ReceiptV2,
  key : String,
) -> Array[String]? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtStringArray(arr) => return Some(arr)
        _ => return None
      }
    }
  }
  None
}

///|
fn is_valid_toolchain_pin(raw : String) -> Bool {
  if !raw.has_prefix("tc:sha256:") {
    return false
  }
  let hex = raw[10:].to_owned()
  @ev.is_raw_sha256_hex(hex)
}

///|
fn receipt_reads_contain_sha(
  r : @ev.ReceiptV2,
  expected_sha : String,
) -> Bool {
  let reads = r.reads()
  if reads.length() == 0 {
    return false
  }
  for rd in reads {
    if sha256_ct_eq(rd.sha256, expected_sha) {
      return true
    }
  }
  false
}

///|
fn receipt_parent_digests_contain(
  r : @ev.ReceiptV2,
  expected_parent_sha : String,
) -> Bool {
  for p in r.parent_digests() {
    if sha256_ct_eq(p, expected_parent_sha) {
      return true
    }
  }
  match receipt_find_ext_string_array(r, "x-jasmin.parent_digests") {
    Some(arr) =>
      for p in arr {
        if sha256_ct_eq(p, expected_parent_sha) {
          return true
        }
      }
    None => ()
  }
  false
}

///|
fn receipt_binds_candidate_sha(
  r : @ev.ReceiptV2,
  expected_cand_sha : String,
) -> Bool {
  let ext_ok = match receipt_find_ext_string(r, "x-jasmin.candidate_sha256") {
    Some(v) => sha256_ct_eq(v, expected_cand_sha)
    None => false
  }
  if !ext_ok {
    return false
  }
  // Mandatory non-empty reads: at least one verified ReadEntry MUST carry the expected digest.
  receipt_reads_contain_sha(r, expected_cand_sha)
}

///|
fn receipt_toolchain_matches(
  r : @ev.ReceiptV2,
  expected_tc : String,
) -> Bool {
  if !is_valid_toolchain_pin(expected_tc) {
    return false
  }
  let actual_tc = r.toolchain_digest()
  if !is_valid_toolchain_pin(actual_tc) {
    return false
  }
  @ev.constant_time_eq_bytes(@utf8.encode(actual_tc), @utf8.encode(expected_tc))
}

///|
priv enum IngestFailure {
  MissingExpectedEnvelope(String)
  EnvelopeMismatch(String)
  GateReject(@ev.ReceiptError)
}

///|
fn ingest_with_required_envelope(
  raw : Bytes,
  expected_envelope : String,
  verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store : @ev.ReadStore?,
) -> Result[@ev.VerifiedReceipt, IngestFailure] {
  let env_sha = match normalize_sha256_strict(expected_envelope) {
    Some(h) => h
    None =>
      return Err(
        MissingExpectedEnvelope(
          "missing or invalid out-of-band expected_envelope_sha256",
        ),
      )
  }
  match
    verifier.ingest_receipt_bytes(
      raw,
      attachment_store~,
      expected_envelope_sha256=env_sha,
      read_store~,
    ) {
    Ok(vr) => Ok(vr)
    Err(@ev.EnvelopeDigestMismatch(expected~, actual~)) =>
      Err(
        EnvelopeMismatch(
          "expected=" + expected + ", actual=" + actual,
        ),
      )
    Err(e) => Err(GateReject(e))
  }
}

///|
fn is_jasmin2ec_extract_slot(backend : String, method_name : String) -> Bool {
  backend == "jasmin2ec" && method_name == "jasmin2ec-extract"
}

///|
fn is_easycrypt_equiv_slot(backend : String, method_name : String) -> Bool {
  backend == "easycrypt" && method_name == "easycrypt-equiv-proof"
}

///|
fn is_doit_slot(backend : String, method_name : String) -> Bool {
  backend == "jasmin-ct" && method_name == "jasmin-ct-doit"
}

///|
fn is_sct_slot(backend : String, method_name : String) -> Bool {
  backend == "jasmin-ct" && method_name == "jasmin-ct-sct"
}

///|
fn is_checksafety_slot(backend : String, method_name : String) -> Bool {
  backend == "jasmin-checksafety" && method_name == "jasmin-checksafety"
}

///|
fn is_erasure_slot(backend : String, method_name : String) -> Bool {
  backend == "binary-erasure" && method_name == "binary-erasure-check"
}

///|
fn is_hw_diff_slot(backend : String, method_name : String) -> Bool {
  backend == "hardware-diff-test" && method_name == "hardware-diff-test"
}

///|
fn is_repro_build_slot(backend : String, method_name : String) -> Bool {
  backend == "jasminc" && method_name == "jasminc-repro-build"
}

///|
fn path_basename(raw : String) -> String {
  let s = raw.trim().to_owned()
  let mut last_sep = -1
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == '/' || ch == '\\' {
      last_sep = i
    }
  }
  if last_sep < 0 {
    s
  } else {
    s[last_sep + 1:].to_owned()
  }
}

///|
fn is_version_or_help_token(tok : String) -> Bool {
  let low = ascii_lower(tok.trim().to_owned())
  low == "--version" ||
  low == "-version" ||
  low == "-v" ||
  low == "version" ||
  low == "--help" ||
  low == "-help" ||
  low == "-h" ||
  low == "help" ||
  low == "-?" ||
  low == "--usage" ||
  low == "usage"
}

///|
fn command_base_valid(prov : @ev.ReceiptProvenance) -> Bool {
  if prov.tool.trim().to_owned() == "" {
    return false
  }
  if prov.command.length() < 2 {
    return false
  }
  if path_basename(prov.command[0]) == "" {
    return false
  }
  for tok in prov.command {
    let t = tok.trim().to_owned()
    if t == "" || is_version_or_help_token(t) {
      return false
    }
  }
  true
}

///|
fn command_args_contain_path(cmd : Array[String], path : String) -> Bool {
  if path == "" {
    return false
  }
  for i = 1; i < cmd.length(); i = i + 1 {
    let arg = cmd[i]
    if arg == path || arg.has_suffix("=" + path) {
      return true
    }
  }
  false
}

///|
fn command_args_contain_flag(cmd : Array[String], flag : String) -> Bool {
  for i = 1; i < cmd.length(); i = i + 1 {
    if cmd[i] == flag {
      return true
    }
  }
  false
}

///|
fn command_args_contain_flag_value(
  cmd : Array[String],
  flag : String,
  val : String,
) -> Bool {
  let eq_form = flag + "=" + val
  for i = 1; i < cmd.length(); i = i + 1 {
    if cmd[i] == eq_form {
      return true
    }
    if cmd[i] == flag && i + 1 < cmd.length() && cmd[i + 1] == val {
      return true
    }
  }
  false
}

///|
fn is_value_taking_jasmin_flag(flag : String) -> Bool {
  flag == "-arch" ||
  flag == "--arch" ||
  flag == "-stack-zero" ||
  flag == "--stack-zero" ||
  flag == "-o" ||
  flag == "-I" ||
  flag == "-slice" ||
  flag == "--slice" ||
  flag == "-param" ||
  flag == "--param"
}

///|
fn command_contains_required_flags(
  cmd : Array[String],
  req_flags : Array[String],
) -> Bool {
  if req_flags.length() == 0 {
    return false
  }
  let mut i = 0
  while i < req_flags.length() {
    let f = req_flags[i]
    if is_value_taking_jasmin_flag(f) &&
      i + 1 < req_flags.length() &&
      !req_flags[i + 1].has_prefix("-") {
      if !command_args_contain_flag_value(cmd, f, req_flags[i + 1]) {
        return false
      }
      i = i + 2
    } else {
      if !command_args_contain_flag(cmd, f) {
        return false
      }
      i = i + 1
    }
  }
  true
}

///|
fn command_has_stack_zero(cmd : Array[String], expected_mode : String) -> Bool {
  if expected_mode == "" {
    return false
  }
  let args : Array[String] = []
  for i = 1; i < cmd.length(); i = i + 1 {
    args.push(cmd[i])
  }
  (command_args_contain_flag_value(cmd, "-stack-zero", expected_mode) ||
  command_args_contain_flag_value(cmd, "--stack-zero", expected_mode)) &&
  flags_stack_zero_consistent(args, expected_mode)
}

///|
fn command_has_output_asm(cmd : Array[String]) -> Bool {
  for i = 1; i < cmd.length(); i = i + 1 {
    if cmd[i] == "-o" && i + 1 < cmd.length() {
      let out_p = cmd[i + 1].trim().to_owned()
      if out_p != "" &&
        !out_p.has_prefix("-") &&
        ascii_lower(out_p).has_suffix(".s") {
        return true
      }
    } else if cmd[i].has_prefix("-o=") {
      let out_p = cmd[i][3:].trim().to_owned()
      if out_p != "" &&
        !out_p.has_prefix("-") &&
        ascii_lower(out_p).has_suffix(".s") {
        return true
      }
    }
  }
  false
}

///|
fn line_has_execution_signal(low : String) -> Bool {
  low.contains("proved") ||
  low.contains("passed") ||
  low.contains("checked") ||
  low.contains("verified") ||
  low.contains("discharged") ||
  low.contains("extracted") ||
  low.contains("compiled") ||
  low.contains("emitted") ||
  low.contains("wrote") ||
  low.contains("erasure") ||
  low.contains("constant-time") ||
  low.contains("safety") ||
  low.contains("diff") ||
  low.contains("qed") ||
  low.contains(".ec") ||
  low.contains(".jazz") ||
  low.contains(".s") ||
  low.contains(".o")
}

///|
fn is_version_or_help_only_text(text : String) -> Bool {
  if text.trim().to_owned() == "" {
    return true
  }
  let mut nonempty_lines = 0
  let mut all_vh = true
  for raw_line in text.split("\n") {
    let t = raw_line.trim().to_owned()
    if t == "" {
      continue
    }
    nonempty_lines = nonempty_lines + 1
    let low = ascii_lower(t)
    let has_sig = line_has_execution_signal(low)
    let is_vh = low.has_prefix("usage:") ||
      low.has_prefix("options:") ||
      low.contains("--version") ||
      low.contains("-version") ||
      low.contains("--help") ||
      low.contains("-help") ||
      (low.contains("version") && !has_sig) ||
      ((low.has_prefix("easycrypt ") ||
      low.has_prefix("jasminc ") ||
      low.has_prefix("jasmin-ct ") ||
      low.has_prefix("jasmin2ec ") ||
      low.has_prefix("jasmin-checksafety ") ||
      low.has_prefix("the jasmin compiler")) &&
      !has_sig)
    if !is_vh {
      all_vh = false
    }
  }
  nonempty_lines == 0 || all_vh
}

///|
fn attachment_name_matches_log(name : String, allow_build_log : Bool) -> Bool {
  let low = ascii_lower(path_basename(name))
  low == "execution_log" ||
  low == "execution_log.txt" ||
  low == "execution.log" ||
  (allow_build_log &&
  (low == "build_log" || low == "build_log.txt" || low == "build.log"))
}

///|
fn is_ascii_alpha(ch : UInt16) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn is_ascii_digit(ch : UInt16) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_ascii_alnum(ch : UInt16) -> Bool {
  is_ascii_alpha(ch) || is_ascii_digit(ch)
}

///|
fn is_path_ident_char(ch : UInt16) -> Bool {
  is_ascii_alnum(ch) || ch == '_' || ch == '-' || ch == '.'
}

///|
fn is_marker_token_char(ch : UInt16) -> Bool {
  is_ascii_alnum(ch) || ch == '_' || ch == '-'
}

///|
fn string_match_at(s : String, pos : Int, needle : String) -> Bool {
  let nlen = needle.length()
  if pos < 0 || pos + nlen > s.length() {
    return false
  }
  for k = 0; k < nlen; k = k + 1 {
    if s[pos + k] != needle[k] {
      return false
    }
  }
  true
}

///|
fn normalize_line_spaces(low : String) -> String {
  let n = low.length()
  let sb = StringBuilder(capacity=n)
  let mut in_space = false
  for i = 0; i < n; i = i + 1 {
    let ch = low[i]
    if ch == ' ' || ch == '\t' || ch == '\r' {
      if !in_space {
        sb.write_char(' ')
        in_space = true
      }
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
      in_space = false
    }
  }
  sb.to_string()
}

///|
fn strip_zero_count_phrases(low : String) -> String {
  let norm = normalize_line_spaces(low)
  let n = norm.length()
  let sb = StringBuilder(capacity=n)
  let zero_prefixes : Array[String] = ["0 ", "zero ", "no "]
  let countables : Array[String] = [
    "counterexamples", "counterexample", "violations", "violation", "failures",
    "failure", "warnings", "warning", "sorries", "errors", "admits", "axioms",
    "failed", "error", "admit", "axiom", "sorry",
  ]
  let mut i = 0
  while i < n {
    let prev_ok = i == 0 ||
      (!is_ascii_alnum(norm[i - 1]) &&
      norm[i - 1] != '-' &&
      norm[i - 1] != '_')
    let mut matched_end = -1
    if prev_ok {
      for pref in zero_prefixes {
        if matched_end < 0 && string_match_at(norm, i, pref) {
          let after_pref = i + pref.length()
          for word in countables {
            if matched_end < 0 && string_match_at(norm, after_pref, word) {
              let end_pos = after_pref + word.length()
              let next_ok = end_pos == n ||
                (!is_ascii_alnum(norm[end_pos]) &&
                norm[end_pos] != '_' &&
                norm[end_pos] != '-')
              if next_ok {
                matched_end = end_pos
              }
            }
          }
        }
      }
      if matched_end < 0 {
        for word in countables {
          if matched_end < 0 && string_match_at(norm, i, word) {
            let mut p = i + word.length()
            if p < n && norm[p] == ' ' {
              p = p + 1
            }
            if p < n && (norm[p] == ':' || norm[p] == '=') {
              p = p + 1
              if p < n && norm[p] == ' ' {
                p = p + 1
              }
              if p < n && norm[p] == '0' {
                let end_pos = p + 1
                let next_ok = end_pos == n ||
                  (!is_ascii_alnum(norm[end_pos]) && norm[end_pos] != '.')
                if next_ok {
                  matched_end = end_pos
                }
              }
            }
          }
        }
      }
    }
    if matched_end >= 0 {
      sb.write_char(' ')
      i = matched_end
    } else {
      sb.write_char(Int::unsafe_to_char(norm[i].to_int()))
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn line_has_nonzero_exit_signal(low : String) -> Bool {
  let norm = normalize_line_spaces(low)
  let n = norm.length()
  let keywords : Array[String] = [
    "exited with status", "exited with code", "exited with", "return_code",
    "return-code", "return code", "returncode", "exit_code", "exit-code",
    "exit code", "exited", "exit", "status", "rc",
  ]
  for i = 0; i < n; i = i + 1 {
    let left_ok = i == 0 ||
      (!is_ascii_alnum(norm[i - 1]) &&
      norm[i - 1] != '_' &&
      norm[i - 1] != '-')
    if !left_ok {
      continue
    }
    for kw in keywords {
      if string_match_at(norm, i, kw) {
        let mut p = i + kw.length()
        if p < n && (norm[p] == ' ' || norm[p] == ':' || norm[p] == '=') {
          while p < n && norm[p] == ' ' {
            p = p + 1
          }
          if p < n && (norm[p] == ':' || norm[p] == '=') {
            p = p + 1
          }
          while p < n && norm[p] == ' ' {
            p = p + 1
          }
          if p < n && (norm[p] == '-' || norm[p] == '+') {
            p = p + 1
          }
          if p < n && is_ascii_digit(norm[p]) {
            let mut any_nonzero = false
            while p < n && is_ascii_digit(norm[p]) {
              if norm[p] != '0' {
                any_nonzero = true
              }
              p = p + 1
            }
            let right_ok = p == n || !is_ascii_alnum(norm[p])
            if right_ok && any_nonzero {
              return true
            }
          }
        }
      }
    }
  }
  false
}

///|
fn text_contains_word_phrase(cleaned : String, phrase : String) -> Bool {
  let n = cleaned.length()
  let plen = phrase.length()
  if plen == 0 || plen > n {
    return false
  }
  for i = 0; i + plen <= n; i = i + 1 {
    if string_match_at(cleaned, i, phrase) {
      let left_ok = i == 0 || !is_ascii_alnum(cleaned[i - 1])
      let right_ok = i + plen == n || !is_ascii_alnum(cleaned[i + plen])
      if left_ok && right_ok {
        return true
      }
    }
  }
  false
}

///|
fn is_failure_word_token(tok : String) -> Bool {
  tok == "failed" ||
  tok == "fail" ||
  tok == "failure" ||
  tok == "failures" ||
  tok == "error" ||
  tok == "errors" ||
  tok == "exception" ||
  tok == "exceptions" ||
  tok == "abort" ||
  tok == "aborted" ||
  tok == "admit" ||
  tok == "admitted" ||
  tok == "admits" ||
  tok == "sorry" ||
  tok == "sorries" ||
  tok == "axiom" ||
  tok == "axioms" ||
  tok == "refuted" ||
  tok == "disproved" ||
  tok == "falsified" ||
  tok == "unsound" ||
  tok == "violated" ||
  tok == "violation" ||
  tok == "violations" ||
  tok == "counterexample" ||
  tok == "counterexamples" ||
  tok == "timeout" ||
  tok == "cancelled" ||
  tok == "canceled" ||
  tok == "unsupported" ||
  tok == "unknown" ||
  tok == "unproved" ||
  tok == "unproven" ||
  tok == "unverified" ||
  tok == "rejected" ||
  tok == "panic" ||
  tok == "panicked" ||
  tok == "fatal" ||
  tok == "skipped" ||
  tok == "mismatch" ||
  tok == "mismatched" ||
  tok == "segfault" ||
  tok == "crashed" ||
  tok == "killed"
}

///|
fn line_contains_failure_signal(raw_line : String) -> Bool {
  let t = raw_line.trim().to_owned()
  if t == "" {
    return false
  }
  for i = 0; i < t.length(); i = i + 1 {
    if t[i] == '\u{0}' {
      return true
    }
  }
  let low = ascii_lower(t)
  if line_has_nonzero_exit_signal(low) {
    return true
  }
  let cleaned = strip_zero_count_phrases(low)
  let cn = cleaned.length()
  for i = 0; i + 4 <= cn; i = i + 1 {
    if string_match_at(cleaned, i, "err:") &&
      (i == 0 || !is_ascii_alnum(cleaned[i - 1])) {
      return true
    }
  }
  let phrases : Array[String] = [
    "timed out", "timed-out", "not proved", "not verified", "not passed",
    "not checked", "not discharged", "not erased", "not safe",
    "not constant-time", "not constant time", "not ok", "not clean",
    "not compiled", "not assembled", "not emitted", "not built",
    "not succeeded", "not extracted", "not matched", "not sct", "not doit",
    "not qed", "no check ran", "no build ran", "no proof ran", "no test ran",
    "no diff ran", "no extraction ran", "did not run", "did not pass",
    "did not prove", "did not match", "did not compile", "did not build",
    "did not extract", "did not verify", "did not succeed", "did not check",
    "failed to", "unable to", "could not", "non-zero", "nonzero",
  ]
  for phrase in phrases {
    if text_contains_word_phrase(cleaned, phrase) {
      return true
    }
  }
  let mut i = 0
  while i < cn {
    if is_ascii_alnum(cleaned[i]) {
      let start = i
      i = i + 1
      while i < cn && is_ascii_alnum(cleaned[i]) {
        i = i + 1
      }
      if is_failure_word_token(cleaned[start:i].to_owned()) {
        return true
      }
    } else {
      i = i + 1
    }
  }
  false
}

///|
fn log_contains_failure_signal(log_txt : String) -> Bool {
  for raw_line in log_txt.split("\n") {
    if line_contains_failure_signal(raw_line.to_owned()) {
      return true
    }
  }
  false
}

///|
fn text_contains_path_token(haystack : String, needle : String) -> Bool {
  let n = haystack.length()
  let nlen = needle.length()
  if nlen == 0 || nlen > n {
    return false
  }
  for i = 0; i + nlen <= n; i = i + 1 {
    if string_match_at(haystack, i, needle) {
      let left_ok = i == 0 || !is_path_ident_char(haystack[i - 1])
      let right_ok = i + nlen == n || !is_path_ident_char(haystack[i + nlen])
      if left_ok && right_ok {
        return true
      }
    }
  }
  false
}

///|
fn log_references_path(log_txt : String, verified_path : String) -> Bool {
  let p = verified_path.trim().to_owned()
  if p == "" {
    return false
  }
  if text_contains_path_token(log_txt, p) {
    return true
  }
  let base = path_basename(p)
  base != "" && text_contains_path_token(log_txt, base)
}

///|
fn log_has_positive_marker(
  log_txt : String,
  allowed_markers : Array[String],
) -> Bool {
  let low = ascii_lower(log_txt)
  let n = low.length()
  let mut i = 0
  while i < n {
    if is_marker_token_char(low[i]) {
      let start = i
      i = i + 1
      while i < n && is_marker_token_char(low[i]) {
        i = i + 1
      }
      let tok = low[start:i].to_owned()
      for m in allowed_markers {
        if tok == m {
          return true
        }
      }
    } else {
      i = i + 1
    }
  }
  false
}

///|
priv enum LogAttachmentLookup {
  NoLogAttachment
  InvalidOrFailedLog
  VerifiedLogText(String)
}

///|
fn verify_all_execution_log_attachments(
  r : @ev.ReceiptV2,
  attachment_store : @ev.AttachmentStore,
  allow_build_log : Bool,
) -> LogAttachmentLookup {
  let sb = StringBuilder()
  let mut found = 0
  for att in r.attachments() {
    if attachment_name_matches_log(att.name, allow_build_log) {
      found = found + 1
      match attachment_store.verify_ref(att) {
        Ok(raw_bytes) => {
          let decoded = @utf8.decode(raw_bytes) catch {
            _ => return InvalidOrFailedLog
          }
          if found > 1 {
            sb.write_char('\n')
          }
          sb.write_string(decoded)
        }
        Err(_) => return InvalidOrFailedLog
      }
    }
  }
  if found == 0 {
    return NoLogAttachment
  }
  let combined = sb.to_string()
  if log_contains_failure_signal(combined) ||
    is_version_or_help_only_text(combined) {
    return InvalidOrFailedLog
  }
  VerifiedLogText(combined)
}

///|
fn find_read_path_by_sha(
  r : @ev.ReceiptV2,
  expected_sha : String,
  required_suffix : String,
) -> String {
  if normalize_sha256_strict(expected_sha) is None {
    return ""
  }
  for rd in r.reads() {
    if sha256_ct_eq(rd.sha256, expected_sha) &&
      (required_suffix == "" ||
      ascii_lower(rd.path).has_suffix(required_suffix)) {
      return rd.path
    }
  }
  ""
}

///|
fn command_output_path_with_suffix(
  cmd : Array[String],
  required_suffix : String,
) -> String {
  for i = 1; i < cmd.length(); i = i + 1 {
    if cmd[i] == "-o" && i + 1 < cmd.length() {
      let out_p = cmd[i + 1].trim().to_owned()
      if out_p != "" &&
        !out_p.has_prefix("-") &&
        ascii_lower(out_p).has_suffix(required_suffix) {
        return out_p
      }
    } else if cmd[i].has_prefix("-o=") {
      let out_p = cmd[i][3:].trim().to_owned()
      if out_p != "" &&
        !out_p.has_prefix("-") &&
        ascii_lower(out_p).has_suffix(required_suffix) {
        return out_p
      }
    }
  }
  ""
}

///|
priv enum LogLineClass {
  AllowedHeader
  TerminalSuccess
  UnrecognizedLine
}

///|
priv struct ClosedLogOutcome {
  ok : Bool
  failed : Bool
  unrecognized_or_bad_terminal : Bool
}

///|
priv enum VerifiedLogLines {
  NoMatchingLog
  CorruptLogAttachment
  ParsedLogLines(Array[String])
}

///|
fn has_disallowed_log_control_char(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 0x20 || ch == 0x7f || ch == 0x0085 || ch == 0x2028 || ch == 0x2029 {
      return true
    }
  }
  false
}

///|
fn trim_log_line(raw : String) -> String {
  let mut end = raw.length()
  if end > 0 && raw[end - 1] == '\r' {
    end = end - 1
  }
  let mut start = 0
  while start < end && (raw[start] == ' ' || raw[start] == '\t') {
    start = start + 1
  }
  while end > start && (raw[end - 1] == ' ' || raw[end - 1] == '\t') {
    end = end - 1
  }
  if start >= end {
    ""
  } else {
    raw[start:end].to_owned()
  }
}

///|
fn join_command_spaces(cmd : Array[String]) -> String {
  if cmd.length() == 0 {
    return ""
  }
  let sb = StringBuilder()
  for i = 0; i < cmd.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(' ')
    }
    sb.write_string(cmd[i])
  }
  sb.to_string()
}

///|
fn strip_optional_exit_code_zero(line : String) -> String {
  let suffix = " exit_code=0"
  if line.has_suffix(suffix) {
    line[:line.length() - suffix.length()].to_owned()
  } else {
    line
  }
}

///|
fn is_allowed_log_header(
  line : String,
  prov : @ev.ReceiptProvenance,
  allowed_targets : Array[String],
) -> Bool {
  if has_disallowed_log_control_char(line) {
    return false
  }
  if line == "exit_code: 0" {
    return true
  }
  if prov.tool != "" &&
    !has_disallowed_log_control_char(prov.tool) &&
    line == "tool: " + prov.tool {
    return true
  }
  if prov.command.length() > 0 {
    let joined = join_command_spaces(prov.command)
    if !has_disallowed_log_control_char(joined) && line == "command: " + joined {
      return true
    }
  }
  if line.has_prefix("target: ") {
    let val = line[8:].to_owned()
    if val != "" {
      for target in allowed_targets {
        if target != "" && val == target {
          return true
        }
      }
    }
  }
  false
}

///|
fn collect_verified_log_lines(
  r : @ev.ReceiptV2,
  attachment_store : @ev.AttachmentStore,
  allow_build_log : Bool,
) -> VerifiedLogLines {
  let lines : Array[String] = []
  let mut found = 0
  for att in r.attachments() {
    if attachment_name_matches_log(att.name, allow_build_log) {
      found = found + 1
      match attachment_store.verify_ref(att) {
        Ok(raw_bytes) => {
          let decoded = @utf8.decode(raw_bytes) catch {
            _ => return CorruptLogAttachment
          }
          for raw_line in decoded.split("\n") {
            let trimmed = trim_log_line(raw_line.to_owned())
            if trimmed != "" {
              lines.push(trimmed)
            }
          }
        }
        Err(_) => return CorruptLogAttachment
      }
    }
  }
  if found == 0 {
    NoMatchingLog
  } else {
    ParsedLogLines(lines)
  }
}

///|
fn evaluate_closed_log_outcome(
  r : @ev.ReceiptV2,
  attachment_store : @ev.AttachmentStore,
  allow_build_log : Bool,
  allowed_header_targets : Array[String],
  match_terminal : (String) -> Bool,
) -> ClosedLogOutcome {
  match collect_verified_log_lines(r, attachment_store, allow_build_log) {
    NoMatchingLog => {
      let admitted = @proofs.q12_log_outcome_admissible(
        false, 0, 0, false, false, false,
      )
      { ok: admitted, failed: false, unrecognized_or_bad_terminal: false }
    }
    CorruptLogAttachment => {
      let admitted = @proofs.q12_log_outcome_admissible(
        true, 0, 1, false, false, false,
      )
      { ok: admitted, failed: !admitted, unrecognized_or_bad_terminal: true }
    }
    ParsedLogLines(lines) => {
      let prov = r.provenance()
      let mut terminal_success_count = 0
      let mut unrecognized_line_count = 0
      let mut last_terminal_idx = -1
      let mut target_referenced = false
      let mut goal_matched = false
      for idx = 0; idx < lines.length(); idx = idx + 1 {
        let line = lines[idx]
        let cls : LogLineClass = if has_disallowed_log_control_char(line) {
          UnrecognizedLine
        } else if match_terminal(line) {
          TerminalSuccess
        } else if terminal_success_count == 0 &&
          is_allowed_log_header(line, prov, allowed_header_targets) {
          AllowedHeader
        } else {
          UnrecognizedLine
        }
        match cls {
          TerminalSuccess => {
            terminal_success_count = terminal_success_count + 1
            last_terminal_idx = idx
            target_referenced = true
            goal_matched = true
          }
          AllowedHeader => ()
          UnrecognizedLine =>
            unrecognized_line_count = unrecognized_line_count + 1
        }
      }
      let terminal_is_final_line = terminal_success_count == 1 &&
        lines.length() > 0 &&
        last_terminal_idx == lines.length() - 1
      let admitted = @proofs.q12_log_outcome_admissible(
        true, terminal_success_count, unrecognized_line_count, terminal_is_final_line,
        target_referenced, goal_matched,
      )
      let bad_record = unrecognized_line_count > 0 ||
        terminal_success_count != 1 ||
        !terminal_is_final_line
      { ok: admitted, failed: !admitted, unrecognized_or_bad_terminal: bad_record }
    }
  }
}

///|
fn match_easycrypt_terminal_success(
  line : String,
  verified_ec_path : String,
  expected_goal_name : String,
) -> Bool {
  if verified_ec_path == "" || expected_goal_name == "" {
    return false
  }
  let core = strip_optional_exit_code_zero(line)
  core == "easycrypt: checked " +
  verified_ec_path +
  " proved " +
  expected_goal_name
}

///|
fn find_verified_read_path_by_sha(
  r : @ev.ReceiptV2,
  expected_sha : String,
  required_suffix : String,
  read_store : @ev.ReadStore?,
) -> String {
  let rs = match read_store {
    Some(s) => s
    None => return ""
  }
  if normalize_sha256_strict(expected_sha) is None {
    return ""
  }
  for rd in r.reads() {
    if sha256_ct_eq(rd.sha256, expected_sha) &&
      (required_suffix == "" ||
      ascii_lower(rd.path).has_suffix(required_suffix)) {
      match rs.verify_entry(rd) {
        Ok(_) => return rd.path
        Err(_) => ()
      }
    }
  }
  ""
}

///|
fn evaluate_slot_log_outcome(
  r : @ev.ReceiptV2,
  attachment_store : @ev.AttachmentStore,
  allow_build_log : Bool,
  target_paths : Array[String],
  require_target_path : Bool,
  allowed_markers : Array[String],
) -> (Bool, Bool) {
  match
    verify_all_execution_log_attachments(r, attachment_store, allow_build_log) {
    NoLogAttachment =>
      (
        @proofs.q12_log_outcome_admissible(false, 0, 0, false, false, false),
        false,
      )
    InvalidOrFailedLog =>
      (
        @proofs.q12_log_outcome_admissible(true, 0, 1, false, false, false),
        true,
      )
    VerifiedLogText(log_txt) => {
      let has_fail = log_contains_failure_signal(log_txt)
      let target_ok = if !require_target_path {
        true
      } else {
        let mut matched = false
        for p in target_paths {
          if p != "" && log_references_path(log_txt, p) {
            matched = true
          }
        }
        matched
      }
      let pos_ok = log_has_positive_marker(log_txt, allowed_markers)
      let admitted = @proofs.q12_log_outcome_admissible(
        true,
        if pos_ok {
          1
        } else {
          0
        },
        if has_fail {
          1
        } else {
          0
        },
        pos_ok && !has_fail,
        target_ok,
        pos_ok,
      )
      (admitted, !admitted)
    }
  }
}

///|
/// Strip nested EasyCrypt `(* ... *)` comments. Returns `None` on unclosed or
/// unbalanced comment delimiters (fail-closed).
fn strip_easycrypt_comments(src : String) -> String? {
  let n = src.length()
  let sb = StringBuilder(capacity=n)
  let mut i = 0
  let mut depth = 0
  while i < n {
    if i + 1 < n && src[i] == '(' && src[i + 1] == '*' {
      if depth == 0 {
        sb.write_char(' ')
      }
      depth = depth + 1
      i = i + 2
    } else if i + 1 < n && src[i] == '*' && src[i + 1] == ')' {
      if depth == 0 {
        return None
      }
      depth = depth - 1
      i = i + 2
    } else if depth == 0 {
      sb.write_char(Int::unsafe_to_char(src[i].to_int()))
      i = i + 1
    } else {
      i = i + 1
    }
  }
  if depth != 0 {
    return None
  }
  Some(sb.to_string())
}

///|
fn text_contains_ident_exact(text : String, target : String) -> Bool {
  if target == "" {
    return false
  }
  let n = text.length()
  let mut i = 0
  while i < n {
    if is_ident_start(text[i]) {
      let start = i
      i = i + 1
      while i < n && is_ident_char(text[i]) {
        i = i + 1
      }
      let tok = text[start:i].to_owned()
      if tok == target {
        return true
      }
    } else {
      i = i + 1
    }
  }
  false
}

///|
fn easycrypt_source_has_forbidden_unproved_token(
  stripped : String,
  goal_name : String,
) -> Bool {
  let n = stripped.length()
  let mut i = 0
  let mut prev_low = ""
  while i < n {
    if is_ident_start(stripped[i]) {
      let start = i
      i = i + 1
      while i < n && is_ident_char(stripped[i]) {
        i = i + 1
      }
      let tok = stripped[start:i].to_owned()
      let low = ascii_lower(tok)
      if low == "admit" || low == "admitted" || low == "sorry" || low == "abort" {
        return true
      }
      if prev_low == "axiom" && tok == goal_name {
        return true
      }
      prev_low = low
    } else {
      if stripped[i] != ' ' &&
        stripped[i] != '\t' &&
        stripped[i] != '\n' &&
        stripped[i] != '\r' {
        prev_low = ""
      }
      i = i + 1
    }
  }
  false
}

///|
fn find_verified_read_in_command(
  r : @ev.ReceiptV2,
  expected_sha : String,
  required_suffix : String,
  cmd : Array[String],
  read_store : @ev.ReadStore?,
) -> (String, Bytes)? {
  let rs = match read_store {
    Some(s) => s
    None => return None
  }
  if normalize_sha256_strict(expected_sha) is None {
    return None
  }
  for rd in r.reads() {
    if sha256_ct_eq(rd.sha256, expected_sha) &&
      (required_suffix == "" || ascii_lower(rd.path).has_suffix(required_suffix)) &&
      command_args_contain_path(cmd, rd.path) {
      match rs.verify_entry(rd) {
        Ok(raw_bytes) => return Some((rd.path, raw_bytes))
        Err(_) => ()
      }
    }
  }
  None
}

///|
fn resolve_measured_bytes(
  direct_bytes : Bytes?,
  path : String,
  read_store : @ev.ReadStore?,
) -> Bytes? {
  match direct_bytes {
    Some(b) => if b.length() > 0 { return Some(b) }
    None => ()
  }
  if path != "" {
    match read_store {
      Some(rs) =>
        match rs.get_raw(path) {
          Some(b) => if b.length() > 0 { return Some(b) }
          None => ()
        }
      None => ()
    }
  }
  None
}

///|
priv struct VerifiedBuildObs {
  ok : Bool
  env_sha : String
  run_id : String
  started_at : String
  nonce : String
  env_id : String
  flags_ok : Bool
  stack_zero_ok : Bool
  emitted_asm_sha : String
  emitted_bin_sha : String
}

///|
fn empty_build_obs() -> VerifiedBuildObs {
  {
    ok: false,
    env_sha: "",
    run_id: "",
    started_at: "",
    nonce: "",
    env_id: "",
    flags_ok: false,
    stack_zero_ok: false,
    emitted_asm_sha: "",
    emitted_bin_sha: "",
  }
}

///|
fn verify_build_receipt(
  slot_label : String,
  raw_opt : Bytes?,
  expected_envelope : String,
  expected_env_id : String,
  cand_src_sha : String,
  jasminc_bin_measured_ok : Bool,
  cfg : AuthoritativeReferenceConfig,
  tree_valid : Bool,
  tc_pin_valid : Bool,
  verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store : @ev.ReadStore?,
  missing_observations : Array[String],
  diagnostics : Array[String],
) -> VerifiedBuildObs {
  match raw_opt {
    None => {
      missing_observations.push(slot_label)
      empty_build_obs()
    }
    Some(raw) =>
      match
        ingest_with_required_envelope(
          raw,
          expected_envelope,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(failure) => {
          record_ingest_failure(
            diagnostics,
            "Q12-12[non-reproducible-build]",
            slot_label,
            failure,
          )
          empty_build_obs()
        }
        Ok(vr) => {
          let r = vr.receipt()
          let reads_count = r.reads().length()
          if reads_count == 0 {
            diagnostics.push(
              "Q12-04[empty-reads]: " + slot_label + " receipt has empty reads array",
            )
          }
          let tc_ok = receipt_toolchain_matches(r, cfg.expected_toolchain_digest)
          if tc_pin_valid && !tc_ok {
            diagnostics.push(
              "Q12-04[missing-or-mismatched-toolchain]: " +
              slot_label +
              " receipt toolchain_digest mismatch",
            )
          }
          let cand_jazz_rd_ok = receipt_binds_candidate_sha(r, cand_src_sha)
          let jasminc_rd_ok = jasminc_bin_measured_ok &&
            receipt_reads_contain_sha(r, cfg.pinned_jasminc_sha256)
          let rec_env_id = match
            receipt_find_ext_string(r, "x-jasmin.build-env-id") {
            Some(v) => v
            None => ""
          }
          let env_match = cfg.build_env_id != "" &&
            rec_env_id == cfg.build_env_id &&
            expected_env_id == cfg.build_env_id
          let rec_sz = match
            receipt_find_ext_string(r, "x-jasmin.stack-zero-mode") {
            Some(v) => v
            None => ""
          }
          let rec_flags = match
            receipt_find_ext_string_array(r, "x-jasmin.compile-flags") {
            Some(arr) => arr
            None => []
          }
          let sz_ok = cfg.reference_stack_zero_mode != "" &&
            rec_sz == cfg.reference_stack_zero_mode &&
            flags_stack_zero_consistent(rec_flags, cfg.reference_stack_zero_mode)
          let fl_ok = cfg.reference_compile_flags.length() > 0 &&
            flags_equal_verbatim(rec_flags, cfg.reference_compile_flags)
          let asm_sha = match
            receipt_find_ext_string(r, "x-jasmin.emitted-asm-sha256") {
            Some(v) =>
              match normalize_sha256_strict(v) {
                Some(h) => h
                None => ""
              }
            None => ""
          }
          let bin_sha = match
            receipt_find_ext_string(r, "x-jasmin.emitted-binary-sha256") {
            Some(v) =>
              match normalize_sha256_strict(v) {
                Some(h) => h
                None => ""
              }
            None => ""
          }
          let run_id = match
            receipt_find_ext_string(r, "x-jasmin.build-run-id") {
            Some(v) => v
            None => ""
          }
          let nonce = match
            receipt_find_ext_string(r, "x-jasmin.build-nonce") {
            Some(v) => v
            None => ""
          }
          let prov = r.provenance()
          let build_exec_ok = path_basename(prov.tool) == "jasminc" &&
            prov.command.length() >= 2 &&
            path_basename(prov.command[0]) == "jasminc"
          let build_jazz_rd = find_verified_read_in_command(
            r, cand_src_sha, ".jazz", prov.command, read_store,
          )
          let build_jazz_in_cmd = build_jazz_rd is Some(_)
          let build_cmd_ok = command_base_valid(prov) &&
            build_exec_ok &&
            command_contains_required_flags(
              prov.command,
              cfg.reference_compile_flags,
            ) &&
            command_has_stack_zero(prov.command, cfg.reference_stack_zero_mode) &&
            command_has_output_asm(prov.command) &&
            build_jazz_in_cmd
          if !build_cmd_ok {
            diagnostics.push(
              "Q12-04[invalid-observation-command]: " +
              slot_label +
              " provenance.command failed jasminc invocation verification",
            )
            diagnostics.push(
              "Q12-12[invalid-build-command]: " +
              slot_label +
              " requires jasminc command with frozen compile_flags, -stack-zero, -o <.s>, verified candidate .jazz path in reads, and zero version/help tokens",
            )
          }
          let build_jazz_path = match build_jazz_rd {
            Some((p, _)) => p
            None => find_read_path_by_sha(r, cand_src_sha, ".jazz")
          }
          let build_asm_path = command_output_path_with_suffix(
            prov.command,
            ".s",
          )
          let (build_log_ok, build_log_failed) = evaluate_slot_log_outcome(
            r,
            attachment_store,
            true,
            [build_jazz_path, build_asm_path],
            true,
            [
              "compiled", "assembled", "emitted", "built", "succeeded", "passed",
              "ok",
            ],
          )
          if build_log_failed {
            diagnostics.push(
              "Q12-12[failed-build-log]: " +
              slot_label +
              " build_log/execution_log reported failure or lacked verified candidate .jazz/.s build completion attestation",
            )
          }
          if !build_log_ok {
            diagnostics.push(
              "Q12-12[missing-build-attestation]: " +
              slot_label +
              " requires verified build_log or execution_log attachment with zero failure signals, verified .jazz/.s target reference, and positive build marker",
            )
            diagnostics.push(
              "Q12-04[missing-execution-attestation]: " +
              slot_label +
              " missing verified build/execution log attestation",
            )
          }
          let ok = @proofs.q12_build_obs_admissible(
            true,
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            tc_ok,
            reads_count,
            is_repro_build_slot(r.backend(), r.method_name()),
            r.provenance().exit_code,
            cand_jazz_rd_ok,
            jasminc_rd_ok,
            env_match,
            fl_ok,
            sz_ok,
            asm_sha != "",
            bin_sha != "",
            build_cmd_ok,
            build_log_ok,
          )
          if !ok {
            diagnostics.push(
              "Q12-12[non-reproducible-build]: " +
              slot_label +
              " failed verified build observation checks (reads/flags/stack-zero/emitted-digests)",
            )
          }
          {
            ok,
            env_sha: vr.raw_bytes_sha256(),
            run_id,
            started_at: r.provenance().started_at,
            nonce,
            env_id: rec_env_id,
            flags_ok: fl_ok,
            stack_zero_ok: sz_ok,
            emitted_asm_sha: asm_sha,
            emitted_bin_sha: bin_sha,
          }
        }
      }
  }
}

///|
fn flags_equal_verbatim(a : Array[String], b : Array[String]) -> Bool {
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
fn flags_stack_zero_consistent(
  flags : Array[String],
  expected_mode : String,
) -> Bool {
  let mut i = 0
  while i < flags.length() {
    if flags[i] == "-stack-zero" {
      if i + 1 >= flags.length() || flags[i + 1] != expected_mode {
        return false
      }
      i = i + 2
    } else if flags[i].has_prefix("-stack-zero=") {
      let mode = flags[i][12:].to_owned()
      if mode != expected_mode {
        return false
      }
      i = i + 1
    } else {
      i = i + 1
    }
  }
  true
}

///|
fn record_ingest_failure(
  diagnostics : Array[String],
  slot_prefix : String,
  slot_label : String,
  failure : IngestFailure,
) -> Unit {
  match failure {
    MissingExpectedEnvelope(msg) => {
      diagnostics.push(
        "Q12-04[missing-expected-envelope]: " + slot_label + ": " + msg,
      )
      diagnostics.push(
        slot_prefix + ": " + slot_label + " missing independent expected envelope",
      )
    }
    EnvelopeMismatch(msg) => {
      diagnostics.push(
        "Q12-04[missing-expected-envelope]: " +
        slot_label +
        " envelope digest mismatch: " +
        msg,
      )
      diagnostics.push(
        slot_prefix +
        ": GateVerifier rejected " +
        slot_label +
        " receipt (envelope mismatch): " +
        msg,
      )
    }
    GateReject(e) =>
      diagnostics.push(
        slot_prefix +
        ": GateVerifier rejected " +
        slot_label +
        " receipt: " +
        @debug.to_string(e),
      )
  }
}

///|
/// Evaluate a candidate Jasmin rewrite submission against authoritative out-of-band
/// reference policy (`Q12-04`..`Q12-14`, with `Q12-18` and `Q12-19` preconditions).
pub fn evaluate_rewrite_gate(
  cfg : AuthoritativeReferenceConfig,
  cand : CandidateSubmission,
  verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
) -> RewriteGateResult {
  let diagnostics : Array[String] = []
  let missing_observations : Array[String] = []

  let cand_src_sha = @ev.sha256_utf8_hex(cand.candidate_jazz_source)
  let tree_valid = @ev.is_valid_nonzero_tree_sha(cfg.expected_tree_oid)
  if !tree_valid {
    diagnostics.push(
      "Q12-04[missing-easycrypt-equivalence]: authoritative expected_tree_oid is not a valid non-zero git tree SHA",
    )
  }
  let tc_pin_valid = is_valid_toolchain_pin(cfg.expected_toolchain_digest)
  if !tc_pin_valid {
    diagnostics.push(
      "Q12-04[missing-or-mismatched-toolchain]: expected_toolchain_digest must be a non-empty tc:sha256:<64-hex> pin matching toolchain.lock",
    )
  }

  // Q12-18 precondition: measure actual frozen reference `.jazz` and `.ec` bytes directly
  // (NEVER hardcode `true` for `.ec` match!).
  let actual_ref_jazz_sha = @ev.sha256_utf8_hex(cfg.frozen_reference_jazz_source)
  let ref_jazz_pin_valid = normalize_sha256_strict(
      cfg.frozen_reference_jazz_sha256,
    ) is Some(_)
  let ref_ec_pin_valid = normalize_sha256_strict(cfg.frozen_reference_ec_sha256)
    is Some(_)
  let ref_jazz_match = sha256_ct_eq(
    actual_ref_jazz_sha,
    cfg.frozen_reference_jazz_sha256,
  )
  let ref_ec_bytes = resolve_measured_bytes(
    cfg.frozen_reference_ec_bytes,
    cfg.frozen_reference_ec_path,
    read_store,
  )
  let (ref_ec_present, ref_ec_match) = match ref_ec_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, sha256_ct_eq(actual, cfg.frozen_reference_ec_sha256))
    }
    None => (false, false)
  }
  let ref_digests_ok = @proofs.q12_reference_digests_ok(
    cfg.frozen_reference_jazz_source != "",
    ref_jazz_pin_valid,
    ref_jazz_match,
    ref_ec_present,
    ref_ec_pin_valid,
    ref_ec_match,
  )
  if !ref_digests_ok {
    diagnostics.push(
      "Q12-18[reference-digest-mismatch]: checker-measured frozen reference .jazz/.ec bytes failed pinned SHA-256 verification",
    )
  }

  // Q12-19 precondition: x86-64 + jasminc 2026.09.1 + checker-measured compiler binary bytes
  // (NEVER reuse well-formed hex validity as proof of binary match!).
  let pinned_jasminc_valid = normalize_sha256_strict(cfg.pinned_jasminc_sha256)
    is Some(_)
  let jasminc_bin_bytes = resolve_measured_bytes(
    cfg.pinned_jasminc_binary_bytes,
    cfg.pinned_jasminc_binary_path,
    read_store,
  )
  let (jasminc_bin_present, jasminc_bin_match) = match jasminc_bin_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, sha256_ct_eq(actual, cfg.pinned_jasminc_sha256))
    }
    None => (false, false)
  }
  let lane_pin_ok = @proofs.q12_lane_arch_and_jasminc_ok(
    cfg.target_arch == REQUIRED_REWRITE_TARGET_ARCH,
    cfg.jasminc_version == REQUIRED_JASMINC_VERSION,
    pinned_jasminc_valid,
    jasminc_bin_present,
    jasminc_bin_match,
  )
  if !lane_pin_ok {
    diagnostics.push(
      "Q12-19[unsupported-arch-or-jasminc-pin]: rewrite lane requires target_arch=x86-64, jasminc=2026.09.1, and checker-measured jasminc binary matching pinned 64-hex sha256",
    )
  }

  // Checker-measured pinned `jasmin2ec`, `easycrypt`, and reference binary bytes
  let jasmin2ec_bin_measured_ok = match
    resolve_measured_bytes(
      cfg.pinned_jasmin2ec_binary_bytes,
      cfg.pinned_jasmin2ec_binary_path,
      read_store,
    ) {
    Some(b) => sha256_ct_eq(@ev.sha256_bytes_hex(b), cfg.pinned_jasmin2ec_sha256)
    None => false
  }
  let easycrypt_bin_measured_ok = match
    resolve_measured_bytes(
      cfg.pinned_easycrypt_binary_bytes,
      cfg.pinned_easycrypt_binary_path,
      read_store,
    ) {
    Some(b) => sha256_ct_eq(@ev.sha256_bytes_hex(b), cfg.pinned_easycrypt_sha256)
    None => false
  }
  let measured_ref_binary_sha = match
    resolve_measured_bytes(
      cfg.frozen_reference_binary_bytes,
      cfg.frozen_reference_binary_path,
      read_store,
    ) {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      if sha256_ct_eq(actual, cfg.frozen_reference_binary_sha256) {
        actual
      } else {
        ""
      }
    }
    None => ""
  }

  // Q12-04 Stage 1: Verified `jasmin2ec` extraction receipt reading candidate `.jazz`
  // + pinned `jasmin2ec` binary and recording `x-jasmin.extracted-ec-sha256`.
  let (extract_ok, extracted_ec_sha, extract_env_sha) = match
    cand.jasmin2ec_extract_receipt {
    None => {
      missing_observations.push("jasmin2ec-extract")
      diagnostics.push(
        "Q12-04[missing-jasmin2ec-extraction]: jasmin2ec extraction receipt is missing",
      )
      (false, "", "")
    }
    Some(raw) =>
      match
        ingest_with_required_envelope(
          raw,
          cfg.expected_envelopes.jasmin2ec_extract,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(failure) => {
          record_ingest_failure(
            diagnostics,
            "Q12-04[missing-jasmin2ec-extraction]",
            "jasmin2ec-extract",
            failure,
          )
          (false, "", "")
        }
        Ok(vr) => {
          let r = vr.receipt()
          let reads_count = r.reads().length()
          if reads_count == 0 {
            diagnostics.push(
              "Q12-04[empty-reads]: jasmin2ec-extract receipt has empty reads array",
            )
          }
          let tc_ok = receipt_toolchain_matches(r, cfg.expected_toolchain_digest)
          if tc_pin_valid && !tc_ok {
            diagnostics.push(
              "Q12-04[missing-or-mismatched-toolchain]: jasmin2ec-extract receipt toolchain_digest mismatch",
            )
          }
          let ext_ec_opt = match
            receipt_find_ext_string(r, "x-jasmin.extracted-ec-sha256") {
            Some(v) => normalize_sha256_strict(v)
            None => None
          }
          let (ext_ec_valid, ext_ec_hex) = match ext_ec_opt {
            Some(h) => (true, h)
            None => (false, "")
          }
          let jasmin2ec_pin_ok = jasmin2ec_bin_measured_ok &&
            normalize_sha256_strict(cfg.pinned_jasmin2ec_sha256) is Some(_) &&
            receipt_reads_contain_sha(r, cfg.pinned_jasmin2ec_sha256)
          let prov = r.provenance()
          let tool_base = path_basename(prov.tool)
          let cmd0_base = if prov.command.length() > 0 {
            path_basename(prov.command[0])
          } else {
            ""
          }
          let j2ec_exec_ok = (tool_base == "jasmin2ec" &&
            cmd0_base == "jasmin2ec") ||
            ((tool_base == "jasminc" || tool_base == "jasmin2ec") &&
            cmd0_base == "jasminc" &&
            (command_args_contain_flag(prov.command, "-ec") ||
            command_args_contain_flag(prov.command, "--ec")))
          let j2ec_jazz_rd = find_verified_read_in_command(
            r, cand_src_sha, ".jazz", prov.command, read_store,
          )
          let j2ec_cmd_ok = command_base_valid(prov) &&
            j2ec_exec_ok &&
            j2ec_jazz_rd is Some(_)
          if !j2ec_cmd_ok {
            diagnostics.push(
              "Q12-04[invalid-observation-command]: jasmin2ec-extract receipt requires valid jasmin2ec (or jasminc -ec) command referencing verified candidate .jazz path in reads with zero version/help tokens",
            )
          }
          let j2ec_jazz_path = match j2ec_jazz_rd {
            Some((p, _)) => p
            None => find_read_path_by_sha(r, cand_src_sha, ".jazz")
          }
          let j2ec_ec_path = command_output_path_with_suffix(
            prov.command,
            ".ec",
          )
          let (j2ec_log_ok, j2ec_log_failed) = evaluate_slot_log_outcome(
            r,
            attachment_store,
            false,
            [j2ec_jazz_path, j2ec_ec_path],
            true,
            ["extracted", "wrote", "emitted", "ok", "passed", "succeeded"],
          )
          if j2ec_log_failed {
            diagnostics.push(
              "Q12-04[failed-execution-log]: jasmin2ec-extract execution_log reported failure or lacked verified candidate .jazz/.ec extraction attestation",
            )
          }
          if !j2ec_log_ok {
            diagnostics.push(
              "Q12-04[missing-execution-attestation]: jasmin2ec-extract receipt requires verified execution_log attachment with zero failure signals, candidate .jazz/.ec reference, and positive extraction marker",
            )
          }
          let ok = @proofs.q12_jasmin2ec_extract_admissible(
            true,
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            tc_ok,
            reads_count,
            is_jasmin2ec_extract_slot(r.backend(), r.method_name()),
            r.provenance().exit_code,
            receipt_binds_candidate_sha(r, cand_src_sha),
            jasmin2ec_pin_ok,
            ext_ec_valid,
            j2ec_cmd_ok,
            j2ec_log_ok,
          )
          if !ok {
            diagnostics.push(
              "Q12-04[missing-jasmin2ec-extraction]: jasmin2ec extraction receipt failed exact method, pinned binary read, candidate read, or extracted-ec digest verification",
            )
          }
          (ok, ext_ec_hex, vr.raw_bytes_sha256())
        }
      }
  }

  // Q12-04 Stage 2: Chained EasyCrypt relational equivalence proof ReceiptV2
  // (`Proved`, `L2+`, exact `easycrypt`/`easycrypt-equiv-proof`, `exit_code == 0`,
  // reading reference `.ec` + extracted `.ec` + pinned `easycrypt` binary, exact
  // goal contract match, and `parent_digests` referencing extraction receipt envelope).
  let ec_equiv_ok = match cand.easycrypt_equiv_receipt {
    None => {
      missing_observations.push("easycrypt-equiv-proof")
      if cand.jasmin2ec_extract_receipt is Some(_) {
        diagnostics.push(
          "Q12-04[extraction-without-proof]: jasmin2ec extraction receipt alone without discharged EasyCrypt equivalence proof cannot satisfy L2",
        )
      }
      diagnostics.push(
        "Q12-04[missing-easycrypt-equivalence]: EasyCrypt relational equivalence proof receipt is missing",
      )
      false
    }
    Some(raw) =>
      match
        ingest_with_required_envelope(
          raw,
          cfg.expected_envelopes.easycrypt_equiv,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(failure) => {
          record_ingest_failure(
            diagnostics,
            "Q12-04[missing-easycrypt-equivalence]",
            "easycrypt-equiv-proof",
            failure,
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let reads_count = r.reads().length()
          if reads_count == 0 {
            diagnostics.push(
              "Q12-04[empty-reads]: easycrypt-equiv-proof receipt has empty reads array",
            )
          }
          let tc_ok = receipt_toolchain_matches(r, cfg.expected_toolchain_digest)
          if tc_pin_valid && !tc_ok {
            diagnostics.push(
              "Q12-04[missing-or-mismatched-toolchain]: easycrypt-equiv-proof receipt toolchain_digest mismatch",
            )
          }
          if r.backend() == "jasmin2ec" || r.method_name() == "jasmin2ec-extract" {
            diagnostics.push(
              "Q12-04[extraction-without-proof]: jasmin2ec extraction receipt cannot substitute for discharged EasyCrypt equivalence proof",
            )
          }
          let ref_sub_ok = match r.reference_subject() {
            Some(rs) => sha256_ct_eq(rs.sha256, cfg.frozen_reference_jazz_sha256)
            None => false
          }
          let ref_ec_read_ok = ref_ec_match &&
            receipt_reads_contain_sha(r, cfg.frozen_reference_ec_sha256)
          let extracted_ec_read_ok = extracted_ec_sha != "" &&
            receipt_reads_contain_sha(r, extracted_ec_sha)
          let easycrypt_pin_ok = easycrypt_bin_measured_ok &&
            normalize_sha256_strict(cfg.pinned_easycrypt_sha256) is Some(_) &&
            receipt_reads_contain_sha(r, cfg.pinned_easycrypt_sha256)
          let cand_ext_ok = match
            receipt_find_ext_string(r, "x-jasmin.candidate_sha256") {
            Some(v) => sha256_ct_eq(v, cand_src_sha)
            None => false
          }
          let goal_name_ok = cfg.expected_equiv_goal_name != "" &&
            receipt_find_ext_string(r, "x-jasmin.equiv-goal-name") ==
            Some(cfg.expected_equiv_goal_name)
          let goal_thm_match = match
            receipt_find_ext_string(r, "x-jasmin.equiv-theorem-sha256") {
            Some(v) => sha256_ct_eq(v, cfg.expected_equiv_theorem_sha256)
            None => false
          }
          let goal_thm_ok = normalize_sha256_strict(
              cfg.expected_equiv_theorem_sha256,
            ) is Some(_) &&
            goal_thm_match
          let parent_links_extract = extract_env_sha != "" &&
            receipt_parent_digests_contain(r, extract_env_sha)
          let prov = r.provenance()
          let ec_exec_ok = path_basename(prov.tool) == "easycrypt" &&
            prov.command.length() >= 2 &&
            path_basename(prov.command[0]) == "easycrypt"
          let ec_thm_in_cmd = find_verified_read_in_command(
            r,
            cfg.expected_equiv_theorem_sha256,
            ".ec",
            prov.command,
            read_store,
          )
          let ec_cmd_ok = command_base_valid(prov) &&
            ec_exec_ok &&
            ec_thm_in_cmd is Some(_)
          if !ec_cmd_ok {
            diagnostics.push(
              "Q12-04[invalid-observation-command]: easycrypt-equiv-proof receipt requires valid easycrypt command referencing verified .ec theorem file in reads with zero version/help tokens",
            )
          }
          let ec_thm_content_ok = match ec_thm_in_cmd {
            Some((_, thm_bytes)) => {
              let decoded = @utf8.decode(thm_bytes) catch { _ => "" }
              if decoded == "" {
                false
              } else {
                match strip_easycrypt_comments(decoded) {
                  Some(stripped) =>
                    cfg.expected_equiv_goal_name != "" &&
                    text_contains_ident_exact(
                      stripped,
                      cfg.expected_equiv_goal_name,
                    ) &&
                    !easycrypt_source_has_forbidden_unproved_token(
                      stripped,
                      cfg.expected_equiv_goal_name,
                    )
                  None => false
                }
              }
            }
            None => false
          }
          if ec_cmd_ok && !ec_thm_content_ok {
            diagnostics.push(
              "Q12-04[invalid-equiv-theorem]: easycrypt-equiv-proof .ec theorem file in ReadStore must contain uncommented goal '" +
              cfg.expected_equiv_goal_name +
              "' with zero admit/sorry/abort/axiom",
            )
          }
          let ec_thm_path = match ec_thm_in_cmd {
            Some((p, _)) => p
            None =>
              find_verified_read_path_by_sha(
                r,
                cfg.expected_equiv_theorem_sha256,
                ".ec",
                read_store,
              )
          }
          let ec_log_res = evaluate_closed_log_outcome(
            r,
            attachment_store,
            false,
            if ec_thm_path != "" {
              [ec_thm_path]
            } else {
              []
            },
            fn(line) {
              match_easycrypt_terminal_success(
                line,
                ec_thm_path,
                cfg.expected_equiv_goal_name,
              )
            },
          )
          let ec_log_ok = ec_log_res.ok
          if ec_log_res.failed {
            diagnostics.push(
              "Q12-04[failed-execution-log]: easycrypt-equiv-proof execution_log failed closed allow-list verification for '" +
              cfg.expected_equiv_goal_name +
              "'",
            )
          }
          if ec_log_res.unrecognized_or_bad_terminal {
            diagnostics.push(
              "Q12-04[unrecognized-log-record]: easycrypt-equiv-proof execution_log contained unrecognized lines, missing/duplicate terminal success record, or non-final terminal record",
            )
          }
          if !ec_log_ok {
            diagnostics.push(
              "Q12-04[missing-execution-attestation]: easycrypt-equiv-proof receipt requires verified execution_log matching exact closed allow-list grammar for verified .ec theorem and exact goal '" +
              cfg.expected_equiv_goal_name +
              "'",
            )
          }
          let ok = @proofs.q12_easycrypt_equiv_admissible(
            extract_ok,
            true,
            true,
            r.kind() == @ev.Evidence,
            r.result() == @ev.Proved,
            r.evidence_level().to_rank(),
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            tc_ok,
            reads_count,
            is_easycrypt_equiv_slot(r.backend(), r.method_name()),
            r.provenance().exit_code,
            ref_sub_ok,
            ref_ec_read_ok,
            extracted_ec_read_ok,
            easycrypt_pin_ok,
            cand_ext_ok,
            goal_name_ok && goal_thm_ok && ec_thm_content_ok,
            parent_links_extract,
            ec_cmd_ok,
            ec_log_ok,
          )
          if !ok {
            if extract_ok &&
              (r.result() != @ev.Proved || r.evidence_level().to_rank() < 2) {
              diagnostics.push(
                "Q12-04[extraction-without-proof]: extraction verified but EasyCrypt equivalence proof was not Proved at L2+",
              )
            }
            diagnostics.push(
              "Q12-04[missing-easycrypt-equivalence]: candidate requires chained verified jasmin2ec extraction + L2 Proved EasyCrypt equivalence receipt with non-empty reads, pinned toolchain, exact method/goal contract, exit_code=0, and parent_digests link",
            )
          }
          ok
        }
      }
  }

  // Q12-05: jasmin-ct --doit ReceiptV2
  let doit_ok = match cand.jasmin_ct_doit_receipt {
    None => {
      missing_observations.push("jasmin-ct-doit")
      false
    }
    Some(raw) =>
      match
        ingest_with_required_envelope(
          raw,
          cfg.expected_envelopes.jasmin_ct_doit,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(failure) => {
          record_ingest_failure(
            diagnostics,
            "Q12-05[jasmin-ct-doit-failed]",
            "jasmin-ct-doit",
            failure,
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let reads_count = r.reads().length()
          if reads_count == 0 {
            diagnostics.push(
              "Q12-04[empty-reads]: jasmin-ct-doit receipt has empty reads array",
            )
          }
          let tc_ok = receipt_toolchain_matches(r, cfg.expected_toolchain_digest)
          if tc_pin_valid && !tc_ok {
            diagnostics.push(
              "Q12-04[missing-or-mismatched-toolchain]: jasmin-ct-doit receipt toolchain_digest mismatch",
            )
          }
          let prov = r.provenance()
          let tool_base = path_basename(prov.tool)
          let cmd0_base = if prov.command.length() > 0 {
            path_basename(prov.command[0])
          } else {
            ""
          }
          let doit_exec_ok = (tool_base == "jasmin-ct" &&
            cmd0_base == "jasmin-ct") ||
            ((tool_base == "jasminc" || tool_base == "jasmin-ct") &&
            cmd0_base == "jasminc" &&
            (command_args_contain_flag(prov.command, "-ct") ||
            command_args_contain_flag(prov.command, "--ct")))
          let doit_jazz_rd = find_verified_read_in_command(
            r, cand_src_sha, ".jazz", prov.command, read_store,
          )
          let doit_jazz_in_cmd = doit_jazz_rd is Some(_)
          let doit_cmd_ok = command_base_valid(prov) &&
            doit_exec_ok &&
            doit_jazz_in_cmd
          if !doit_cmd_ok {
            diagnostics.push(
              "Q12-04[invalid-observation-command]: jasmin-ct-doit provenance.command failed jasmin-ct invocation verification",
            )
            diagnostics.push(
              "Q12-07[invalid-ct-command]: jasmin-ct-doit requires jasmin-ct (or jasminc -ct) referencing verified candidate .jazz path in reads with zero version/help tokens",
            )
          }
          let doit_jazz_path = match doit_jazz_rd {
            Some((p, _)) => p
            None => find_read_path_by_sha(r, cand_src_sha, ".jazz")
          }
          let (doit_log_ok, doit_log_failed) = evaluate_slot_log_outcome(
            r,
            attachment_store,
            false,
            [doit_jazz_path],
            true,
            [
              "constant-time", "doit", "passed", "verified", "ok", "clean",
              "safe",
            ],
          )
          if doit_log_failed {
            diagnostics.push(
              "Q12-05[failed-ct-log]: jasmin-ct-doit execution_log reported failure or lacked verified candidate .jazz constant-time attestation",
            )
          }
          if !doit_log_ok {
            diagnostics.push(
              "Q12-04[missing-execution-attestation]: jasmin-ct-doit requires verified execution_log attachment with zero failure signals, verified candidate .jazz reference, and positive CT marker",
            )
          }
          let ok = @proofs.q12_observation_admissible(
            true,
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            1,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            tc_ok,
            reads_count,
            is_doit_slot(r.backend(), r.method_name()),
            r.provenance().exit_code,
            receipt_binds_candidate_sha(r, cand_src_sha),
            doit_cmd_ok,
            doit_log_ok,
          )
          if !ok {
            diagnostics.push(
              "Q12-05[jasmin-ct-doit-failed]: jasmin-ct --doit observation did not pass on live clean tree for candidate digest",
            )
          }
          ok
        }
      }
  }

  // Q12-06: jasmin-ct --sct ReceiptV2
  let sct_ok = match cand.jasmin_ct_sct_receipt {
    None => {
      missing_observations.push("jasmin-ct-sct")
      false
    }
    Some(raw) =>
      match
        ingest_with_required_envelope(
          raw,
          cfg.expected_envelopes.jasmin_ct_sct,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(failure) => {
          record_ingest_failure(
            diagnostics,
            "Q12-06[jasmin-ct-sct-failed]",
            "jasmin-ct-sct",
            failure,
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let reads_count = r.reads().length()
          if reads_count == 0 {
            diagnostics.push(
              "Q12-04[empty-reads]: jasmin-ct-sct receipt has empty reads array",
            )
          }
          let tc_ok = receipt_toolchain_matches(r, cfg.expected_toolchain_digest)
          if tc_pin_valid && !tc_ok {
            diagnostics.push(
              "Q12-04[missing-or-mismatched-toolchain]: jasmin-ct-sct receipt toolchain_digest mismatch",
            )
          }
          let prov = r.provenance()
          let tool_base = path_basename(prov.tool)
          let cmd0_base = if prov.command.length() > 0 {
            path_basename(prov.command[0])
          } else {
            ""
          }
          let sct_exec_ok = ((tool_base == "jasmin-ct" &&
            cmd0_base == "jasmin-ct") ||
            ((tool_base == "jasminc" || tool_base == "jasmin-ct") &&
            cmd0_base == "jasminc" &&
            (command_args_contain_flag(prov.command, "-ct") ||
            command_args_contain_flag(prov.command, "--ct")))) &&
            (command_args_contain_flag(prov.command, "--sct") ||
            command_args_contain_flag(prov.command, "-sct"))
          let sct_jazz_rd = find_verified_read_in_command(
            r, cand_src_sha, ".jazz", prov.command, read_store,
          )
          let sct_jazz_in_cmd = sct_jazz_rd is Some(_)
          let sct_cmd_ok = command_base_valid(prov) &&
            sct_exec_ok &&
            sct_jazz_in_cmd
          if !sct_cmd_ok {
            diagnostics.push(
              "Q12-04[invalid-observation-command]: jasmin-ct-sct provenance.command failed jasmin-ct --sct invocation verification",
            )
            diagnostics.push(
              "Q12-07[invalid-ct-command]: jasmin-ct-sct requires jasmin-ct --sct (or jasminc -ct -sct) referencing verified candidate .jazz path in reads with zero version/help tokens",
            )
          }
          let sct_jazz_path = match sct_jazz_rd {
            Some((p, _)) => p
            None => find_read_path_by_sha(r, cand_src_sha, ".jazz")
          }
          let (sct_log_ok, sct_log_failed) = evaluate_slot_log_outcome(
            r,
            attachment_store,
            false,
            [sct_jazz_path],
            true,
            [
              "speculative", "sct", "constant-time", "passed", "verified", "ok",
              "clean", "safe",
            ],
          )
          if sct_log_failed {
            diagnostics.push(
              "Q12-06[failed-sct-log]: jasmin-ct-sct execution_log reported failure or lacked verified candidate .jazz speculative constant-time attestation",
            )
          }
          if !sct_log_ok {
            diagnostics.push(
              "Q12-04[missing-execution-attestation]: jasmin-ct-sct requires verified execution_log attachment with zero failure signals, verified candidate .jazz reference, and positive SCT marker",
            )
          }
          let ok = @proofs.q12_observation_admissible(
            true,
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            1,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            tc_ok,
            reads_count,
            is_sct_slot(r.backend(), r.method_name()),
            r.provenance().exit_code,
            receipt_binds_candidate_sha(r, cand_src_sha),
            sct_cmd_ok,
            sct_log_ok,
          )
          if !ok {
            diagnostics.push(
              "Q12-06[jasmin-ct-sct-failed]: jasmin-ct --sct observation did not pass on live clean tree for candidate digest",
            )
          }
          ok
        }
      }
  }

  // Q12-07: jasmin-checksafety ReceiptV2
  let safety_ok = match cand.jasmin_checksafety_receipt {
    None => {
      missing_observations.push("jasmin-checksafety")
      false
    }
    Some(raw) =>
      match
        ingest_with_required_envelope(
          raw,
          cfg.expected_envelopes.jasmin_checksafety,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(failure) => {
          record_ingest_failure(
            diagnostics,
            "Q12-07[jasmin-checksafety-failed]",
            "jasmin-checksafety",
            failure,
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let reads_count = r.reads().length()
          if reads_count == 0 {
            diagnostics.push(
              "Q12-04[empty-reads]: jasmin-checksafety receipt has empty reads array",
            )
          }
          let tc_ok = receipt_toolchain_matches(r, cfg.expected_toolchain_digest)
          if tc_pin_valid && !tc_ok {
            diagnostics.push(
              "Q12-04[missing-or-mismatched-toolchain]: jasmin-checksafety receipt toolchain_digest mismatch",
            )
          }
          let prov = r.provenance()
          let tool_base = path_basename(prov.tool)
          let cmd0_base = if prov.command.length() > 0 {
            path_basename(prov.command[0])
          } else {
            ""
          }
          let safe_exec_ok = (tool_base == "jasmin-checksafety" &&
            cmd0_base == "jasmin-checksafety") ||
            ((tool_base == "jasminc" || tool_base == "jasmin-checksafety") &&
            cmd0_base == "jasminc" &&
            (command_args_contain_flag(prov.command, "-checksafety") ||
            command_args_contain_flag(prov.command, "--checksafety")))
          let safe_jazz_rd = find_verified_read_in_command(
            r, cand_src_sha, ".jazz", prov.command, read_store,
          )
          let safe_jazz_in_cmd = safe_jazz_rd is Some(_)
          let safe_cmd_ok = command_base_valid(prov) &&
            safe_exec_ok &&
            safe_jazz_in_cmd
          if !safe_cmd_ok {
            diagnostics.push(
              "Q12-04[invalid-observation-command]: jasmin-checksafety provenance.command failed safety-checker invocation verification",
            )
            diagnostics.push(
              "Q12-07[invalid-safety-command]: jasmin-checksafety requires jasmin-checksafety (or jasminc -checksafety) referencing verified candidate .jazz path in reads with zero version/help tokens",
            )
          }
          let safe_jazz_path = match safe_jazz_rd {
            Some((p, _)) => p
            None => find_read_path_by_sha(r, cand_src_sha, ".jazz")
          }
          let (safe_log_ok, safe_log_failed) = evaluate_slot_log_outcome(
            r,
            attachment_store,
            false,
            [safe_jazz_path],
            true,
            ["safety", "safe", "passed", "verified", "ok", "clean"],
          )
          if safe_log_failed {
            diagnostics.push(
              "Q12-07[failed-safety-log]: jasmin-checksafety execution_log reported failure or lacked verified candidate .jazz safety attestation",
            )
          }
          if !safe_log_ok {
            diagnostics.push(
              "Q12-04[missing-execution-attestation]: jasmin-checksafety requires verified execution_log attachment with zero failure signals, verified candidate .jazz reference, and positive safety marker",
            )
          }
          let ok = @proofs.q12_observation_admissible(
            true,
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            1,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            tc_ok,
            reads_count,
            is_checksafety_slot(r.backend(), r.method_name()),
            r.provenance().exit_code,
            receipt_binds_candidate_sha(r, cand_src_sha),
            safe_cmd_ok,
            safe_log_ok,
          )
          if !ok {
            diagnostics.push(
              "Q12-07[jasmin-checksafety-failed]: jasmin-checksafety observation failed or returned inconclusive verdict",
            )
          }
          ok
        }
      }
  }

  // Q12-12: TWO distinct verified observed build receipts (`build_1`, `build_2`)
  // + mandatory measured candidate assembly `.s` matching emitted `.s` digest.
  let b1 = verify_build_receipt(
    "jasminc-repro-build-1",
    cand.build_receipt_1,
    cfg.expected_envelopes.build_1,
    cand.build_env_id_1,
    cand_src_sha,
    jasminc_bin_match,
    cfg,
    tree_valid,
    tc_pin_valid,
    verifier,
    attachment_store,
    read_store,
    missing_observations,
    diagnostics,
  )
  let b2 = verify_build_receipt(
    "jasminc-repro-build-2",
    cand.build_receipt_2,
    cfg.expected_envelopes.build_2,
    cand.build_env_id_2,
    cand_src_sha,
    jasminc_bin_match,
    cfg,
    tree_valid,
    tc_pin_valid,
    verifier,
    attachment_store,
    read_store,
    missing_observations,
    diagnostics,
  )
  let builds_distinct = b1.ok &&
    b2.ok &&
    b1.env_sha != "" &&
    b2.env_sha != "" &&
    b1.env_sha != b2.env_sha &&
    b1.run_id != "" &&
    b2.run_id != "" &&
    b1.run_id != b2.run_id &&
    (b1.started_at != b2.started_at ||
    (b1.nonce != "" && b2.nonce != "" && b1.nonce != b2.nonce))
  let asm_builds_equal = b1.emitted_asm_sha != "" &&
    b2.emitted_asm_sha != "" &&
    sha256_ct_eq(b1.emitted_asm_sha, b2.emitted_asm_sha)
  let cand_asm_nonempty = cand.candidate_asm_source != "" &&
    extract_asm_mnemonics(cand.candidate_asm_source).length() > 0
  let actual_cand_asm_sha = @ev.sha256_utf8_hex(cand.candidate_asm_source)
  let cand_asm_measured_ok = b1.ok &&
    b2.ok &&
    builds_distinct &&
    asm_builds_equal &&
    cand_asm_nonempty &&
    sha256_ct_eq(actual_cand_asm_sha, b1.emitted_asm_sha)
  if !cand_asm_measured_ok {
    diagnostics.push(
      "Q12-12[missing-or-mismatched-candidate-asm]: mandatory candidate .s assembly must be non-empty and match the emitted .s SHA-256 recorded by both verified builds",
    )
  }
  let bin_builds_equal = b1.emitted_bin_sha != "" &&
    b2.emitted_bin_sha != "" &&
    sha256_ct_eq(b1.emitted_bin_sha, b2.emitted_bin_sha)
  let matches_cand_art = bin_builds_equal &&
    sha256_ct_eq(b1.emitted_bin_sha, cand.build_artifact_sha256_1) &&
    sha256_ct_eq(b2.emitted_bin_sha, cand.build_artifact_sha256_2) &&
    sha256_ct_eq(b1.emitted_bin_sha, cand.candidate_artifact_sha256)
  let verified_emitted_binary_sha = if b1.ok &&
    b2.ok &&
    builds_distinct &&
    bin_builds_equal {
    b1.emitted_bin_sha
  } else {
    ""
  }
  let repro_ok = @proofs.q12_reproducible_build_admissible(
    b1.ok,
    b2.ok,
    builds_distinct,
    cfg.build_env_id != "",
    b1.env_id == cfg.build_env_id && cand.build_env_id_1 == cfg.build_env_id,
    b2.env_id == cfg.build_env_id && cand.build_env_id_2 == cfg.build_env_id,
    asm_builds_equal,
    cand_asm_measured_ok,
    bin_builds_equal,
    matches_cand_art,
  )
  if !repro_ok {
    diagnostics.push(
      "Q12-12[non-reproducible-build]: two distinct verified candidate builds in '" +
      cfg.build_env_id +
      "' did not produce identical emitted .s and binary SHA-256 digests matching candidate artifacts",
    )
  }

  // Q12-08: Preserve every reference SLH operator in candidate `.jazz` source text
  // with mandatory measured candidate `.s` assembly verified against builds 1 & 2.
  let (missing_slh, shortfall_slh) = diff_slh_operators(
    cfg.frozen_reference_jazz_source,
    cand.candidate_jazz_source,
  )
  let slh_ok = @proofs.q12_slh_preserved(
    missing_slh.length(),
    shortfall_slh.length(),
    cand_asm_measured_ok,
  )
  let all_missing_slh : Array[String] = []
  for op in missing_slh {
    all_missing_slh.push(op)
  }
  for op in shortfall_slh {
    all_missing_slh.push(op)
  }
  if missing_slh.length() > 0 || shortfall_slh.length() > 0 {
    diagnostics.push(
      "Q12-08[missing-slh-operator]: candidate dropped reference SLH operator(s): " +
      all_missing_slh.join(", "),
    )
  } else if !cand_asm_measured_ok {
    diagnostics.push(
      "Q12-08[missing-candidate-asm]: SLH verification requires mandatory measured candidate .s assembly from builds 1 & 2",
    )
  }

  // Q12-09 (-stack-zero mode) & Q12-11 (frozen compile flag vector) bound to
  // both verified build receipts AND mandatory measured candidate `.s`.
  let stack_zero_nonempty = cfg.reference_stack_zero_mode != "" &&
    cand.candidate_stack_zero_mode != ""
  let stack_zero_match = cand.candidate_stack_zero_mode ==
    cfg.reference_stack_zero_mode &&
    flags_stack_zero_consistent(
      cand.candidate_compile_flags,
      cfg.reference_stack_zero_mode,
    )
  let flags_nonempty = cfg.reference_compile_flags.length() > 0 &&
    cand.candidate_compile_flags.length() > 0
  let flags_match = flags_equal_verbatim(
    cand.candidate_compile_flags,
    cfg.reference_compile_flags,
  )
  let build_flags_verified = b1.ok &&
    b2.ok &&
    b1.stack_zero_ok &&
    b2.stack_zero_ok &&
    b1.flags_ok &&
    b2.flags_ok
  if !(stack_zero_nonempty && stack_zero_match) ||
    !(b1.stack_zero_ok && b2.stack_zero_ok) {
    diagnostics.push(
      "Q12-09[stack-zero-mismatch]: candidate or observed build -stack-zero mode '" +
      cand.candidate_stack_zero_mode +
      "' differs from frozen reference '" +
      cfg.reference_stack_zero_mode +
      "'",
    )
  }
  if !(flags_nonempty && flags_match) || !(b1.flags_ok && b2.flags_ok) {
    diagnostics.push(
      "Q12-11[compile-flags-mismatch]: candidate or observed build compile flags differ from frozen reference compile flags",
    )
  }
  let flags_stack_ok = @proofs.q12_flags_and_stack_zero_admissible(
    stack_zero_nonempty, stack_zero_match, flags_nonempty, flags_match,
    cand_asm_measured_ok, build_flags_verified,
  )

  // Q12-10: binary erasure ReceiptV2 bound to exact emitted binary artifact from builds 1 & 2
  let erasure_ok = match cand.binary_erasure_receipt {
    None => {
      missing_observations.push("binary-erasure-check")
      false
    }
    Some(raw) =>
      match
        ingest_with_required_envelope(
          raw,
          cfg.expected_envelopes.binary_erasure,
          verifier,
          attachment_store,
          read_store,
        ) {
        Err(failure) => {
          record_ingest_failure(
            diagnostics,
            "Q12-10[binary-erasure-failed]",
            "binary-erasure-check",
            failure,
          )
          false
        }
        Ok(vr) => {
          let r = vr.receipt()
          let reads_count = r.reads().length()
          if reads_count == 0 {
            diagnostics.push(
              "Q12-04[empty-reads]: binary-erasure-check receipt has empty reads array",
            )
          }
          let tc_ok = receipt_toolchain_matches(r, cfg.expected_toolchain_digest)
          if tc_pin_valid && !tc_ok {
            diagnostics.push(
              "Q12-04[missing-or-mismatched-toolchain]: binary-erasure-check receipt toolchain_digest mismatch",
            )
          }
          let emitted_art_bound = verified_emitted_binary_sha != "" &&
            receipt_binds_candidate_sha(r, verified_emitted_binary_sha)
          let prov = r.provenance()
          let erase_bin_rd = find_verified_read_in_command(
            r, verified_emitted_binary_sha, "", prov.command, read_store,
          )
          let erase_bin_in_cmd = erase_bin_rd is Some(_)
          let erase_cmd_ok = command_base_valid(prov) && erase_bin_in_cmd
          if !erase_cmd_ok {
            diagnostics.push(
              "Q12-04[invalid-observation-command]: binary-erasure-check provenance.command failed erasure-checker invocation verification",
            )
            diagnostics.push(
              "Q12-10[invalid-erasure-command]: binary-erasure-check requires non-version command referencing verified emitted candidate binary path in reads",
            )
          }
          let erase_bin_path = match erase_bin_rd {
            Some((p, _)) => p
            None => find_read_path_by_sha(r, verified_emitted_binary_sha, "")
          }
          let (erase_log_ok, erase_log_failed) = evaluate_slot_log_outcome(
            r,
            attachment_store,
            false,
            [erase_bin_path],
            true,
            ["erasure", "verified", "passed", "clean", "ok"],
          )
          if erase_log_failed {
            diagnostics.push(
              "Q12-10[failed-erasure-log]: binary-erasure-check execution_log reported failure or lacked verified candidate binary erasure attestation",
            )
          }
          if !erase_log_ok {
            diagnostics.push(
              "Q12-04[missing-execution-attestation]: binary-erasure-check requires verified execution_log attachment with zero failure signals, verified candidate binary reference, and positive erasure marker",
            )
          }
          let ok = @proofs.q12_observation_admissible(
            true,
            true,
            r.kind() == @ev.Evidence,
            r.result().is_passing(),
            r.evidence_level().to_rank(),
            0,
            tree_valid && r.tree() == cfg.expected_tree_oid,
            r.dirty_count(),
            tc_ok,
            reads_count,
            is_erasure_slot(r.backend(), r.method_name()),
            r.provenance().exit_code,
            emitted_art_bound,
            erase_cmd_ok,
            erase_log_ok,
          )
          if !ok {
            diagnostics.push(
              "Q12-10[binary-erasure-failed]: binary erasure verification failed or receipt reads omitted emitted candidate binary from builds 1 & 2",
            )
          }
          ok
        }
      }
  }

  // Q12-14: new x86-64 instructions require passed hardware differential test ReceiptV2
  // reading BOTH checker-measured reference binary AND emitted candidate binary from builds 1 & 2.
  let new_instructions = compute_new_instructions(
    cfg.frozen_reference_jazz_source,
    cfg.frozen_reference_asm_source,
    cand.candidate_jazz_source,
    cand.candidate_asm_source,
  )
  let new_instr_ok = if !cand_asm_measured_ok {
    diagnostics.push(
      "Q12-14[missing-candidate-asm]: instruction-diff requires mandatory measured candidate .s assembly",
    )
    @proofs.q12_new_instructions_admissible(false, new_instructions.length(), false, false, new_instructions.length())
  } else if new_instructions.length() == 0 {
    @proofs.q12_new_instructions_admissible(true, 0, false, false, 0)
  } else {
    match cand.hw_diff_test_receipt {
      None => {
        missing_observations.push("hardware-diff-test")
        diagnostics.push(
          "Q12-14[missing-hw-diff-test]: candidate introduced new instruction(s) [" +
          new_instructions.join(", ") +
          "] without a hardware differential test receipt",
        )
        @proofs.q12_new_instructions_admissible(
          true,
          new_instructions.length(),
          false,
          false,
          new_instructions.length(),
        )
      }
      Some(raw) =>
        match
          ingest_with_required_envelope(
            raw,
            cfg.expected_envelopes.hw_diff_test,
            verifier,
            attachment_store,
            read_store,
          ) {
          Err(failure) => {
            record_ingest_failure(
              diagnostics,
              "Q12-14[missing-hw-diff-test]",
              "hardware-diff-test",
              failure,
            )
            @proofs.q12_new_instructions_admissible(
              true,
              new_instructions.length(),
              true,
              false,
              new_instructions.length(),
            )
          }
          Ok(vr) => {
            let r = vr.receipt()
            let reads_count = r.reads().length()
            if reads_count == 0 {
              diagnostics.push(
                "Q12-04[empty-reads]: hardware-diff-test receipt has empty reads array",
              )
            }
            let tc_ok = receipt_toolchain_matches(
              r,
              cfg.expected_toolchain_digest,
            )
            if tc_pin_valid && !tc_ok {
              diagnostics.push(
                "Q12-04[missing-or-mismatched-toolchain]: hardware-diff-test receipt toolchain_digest mismatch",
              )
            }
            let both_binaries_bound = measured_ref_binary_sha != "" &&
              verified_emitted_binary_sha != "" &&
              receipt_reads_contain_sha(r, measured_ref_binary_sha) &&
              receipt_binds_candidate_sha(r, verified_emitted_binary_sha)
            let prov = r.provenance()
            let hw_ref_in_cmd = find_verified_read_in_command(
              r, measured_ref_binary_sha, "", prov.command, read_store,
            ) is Some(_)
            let hw_cand_in_cmd = find_verified_read_in_command(
              r, verified_emitted_binary_sha, "", prov.command, read_store,
            ) is Some(_)
            let hw_cmd_ok = command_base_valid(prov) &&
              hw_ref_in_cmd &&
              hw_cand_in_cmd
            if !hw_cmd_ok {
              diagnostics.push(
                "Q12-04[invalid-observation-command]: hardware-diff-test provenance.command failed diff-test invocation verification",
              )
              diagnostics.push(
                "Q12-14[invalid-hw-diff-command]: hardware-diff-test requires non-version command referencing BOTH verified reference binary and emitted candidate binary paths in reads",
              )
            }
            let (hw_log_ok, hw_log_failed) = evaluate_slot_log_outcome(
              r,
              attachment_store,
              false,
              [],
              false,
              ["diff", "matched", "passed", "verified", "ok"],
            )
            if hw_log_failed {
              diagnostics.push(
                "Q12-11[failed-diff-log]: hardware-diff-test execution_log reported failure or lacked positive diff-test completion attestation",
              )
            }
            if !hw_log_ok {
              diagnostics.push(
                "Q12-04[missing-execution-attestation]: hardware-diff-test requires verified execution_log attachment with zero failure signals and positive diff marker",
              )
            }
            let obs_ok = @proofs.q12_observation_admissible(
              true,
              true,
              r.kind() == @ev.Evidence,
              r.result().is_passing(),
              r.evidence_level().to_rank(),
              0,
              tree_valid && r.tree() == cfg.expected_tree_oid,
              r.dirty_count(),
              tc_ok,
              reads_count,
              is_hw_diff_slot(r.backend(), r.method_name()),
              r.provenance().exit_code,
              both_binaries_bound,
              hw_cmd_ok,
              hw_log_ok,
            )
            let covered_set : Map[String, Bool] = Map([])
            match
              receipt_find_ext_string_array(r, "x-jasmin.covered_instructions") {
              Some(arr) =>
                for inst in arr {
                  covered_set[ascii_upper(inst)] = true
                }
              None => ()
            }
            let uncovered : Array[String] = []
            for inst in new_instructions {
              if !covered_set.contains(inst) {
                uncovered.push(inst)
              }
            }
            let ok = @proofs.q12_new_instructions_admissible(
              true,
              new_instructions.length(),
              true,
              obs_ok,
              uncovered.length(),
            )
            if !ok {
              diagnostics.push(
                "Q12-14[missing-hw-diff-test]: hardware diff test failed, omitted measured reference/candidate binaries from reads, or left new instruction(s) uncovered: " +
                uncovered.join(", "),
              )
            }
            ok
          }
        }
    }
  }

  // Q12-13: Missing any required observation -> explicit NEEDS-RUN diagnostic
  if missing_observations.length() > 0 {
    diagnostics.push(
      "Q12-13[missing-observation-needs-run]: missing required observation receipt(s): " +
      missing_observations.join(", "),
    )
  }

  // Total gate decision governed strictly by dual-prelude proved kernel
  let decision_code = @proofs.q12_rewrite_gate_decision(
    missing_observations.length(),
    ec_equiv_ok,
    doit_ok,
    sct_ok,
    safety_ok,
    slh_ok,
    flags_stack_ok,
    erasure_ok,
    repro_ok,
    new_instr_ok,
    ref_digests_ok,
    lane_pin_ok,
  )
  let (accepted, status, verdict, evidence_level) = if decision_code ==
    @proofs.GATE_CODE_ACCEPTED {
    (true, GateAccepted, @ev.Proved, @ev.L2)
  } else if decision_code == @proofs.GATE_CODE_NEEDS_RUN {
    (false, GateNeedsRun, @ev.Unknown, @ev.L0)
  } else {
    (false, GateRejected, @ev.Failed, @ev.L0)
  }
  {
    accepted,
    status,
    verdict,
    evidence_level,
    candidate_source_sha256: cand_src_sha,
    candidate_artifact_sha256: cand.candidate_artifact_sha256,
    missing_observations,
    new_instructions,
    missing_slh_operators: all_missing_slh,
    diagnostics,
  }
}

///|
fn receipt_find_ext_bool(r : @ev.ReceiptV2, key : String) -> Bool? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtBool(v) => return Some(v)
        _ => return None
      }
    }
  }
  None
}

///|
fn hex_nibble(ch : UInt16) -> Int {
  if ch >= '0' && ch <= '9' {
    ch.to_int() - '0'.to_int()
  } else if ch >= 'a' && ch <= 'f' {
    ch.to_int() - 'a'.to_int() + 10
  } else if ch >= 'A' && ch <= 'F' {
    ch.to_int() - 'A'.to_int() + 10
  } else {
    -1
  }
}

///|
/// Parse strictly non-empty even-length hexadecimal bytes (`^[0-9a-fA-F]+$`).
pub fn parse_strict_hex_bytes(raw : String) -> Bytes? {
  let n = raw.length()
  if n == 0 || n % 2 != 0 {
    return None
  }
  let out = FixedArray::make(n / 2, b'\x00')
  for i = 0; i < n / 2; i = i + 1 {
    let hi = hex_nibble(raw[2 * i])
    let lo = hex_nibble(raw[2 * i + 1])
    if hi < 0 || lo < 0 {
      return None
    }
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Some(@ev.fixed_to_bytes(out))
}

///|
fn normalize_hex_lower(raw : String) -> String? {
  match parse_strict_hex_bytes(raw) {
    Some(_) => Some(ascii_lower(raw))
    None => None
  }
}

///|
/// Pure deterministic Adler-16 reference evaluator for `noncrypto_bounded_checksum`
/// (`Q12-15` deterministic reference replay).
/// Input byte encoding: `[s1_in, s2_in, b0, ...]` (`len >= 3`, `0 <= s1_in, s2_in < 251`).
/// Output encoding: 4-char lowercase big-endian hex of `(s2 << 8) | s1`.
pub fn adler16_ref_hex(input_bytes : Bytes) -> String? {
  if input_bytes.length() < 3 {
    return None
  }
  let mut s1 = input_bytes[0].to_int()
  let mut s2 = input_bytes[1].to_int()
  if s1 < 0 || s1 >= 251 || s2 < 0 || s2 >= 251 {
    return None
  }
  for i = 2; i < input_bytes.length(); i = i + 1 {
    let b = input_bytes[i].to_int()
    let raw1 = s1 + b
    let n1 = if raw1 >= 502 {
      raw1 - 502
    } else if raw1 >= 251 {
      raw1 - 251
    } else {
      raw1
    }
    let raw2 = s2 + n1
    let n2 = if raw2 >= 502 {
      raw2 - 502
    } else if raw2 >= 251 {
      raw2 - 251
    } else {
      raw2
    }
    s1 = n1
    s2 = n2
  }
  let out = FixedArray::make(2, b'\x00')
  out[0] = s2.to_byte()
  out[1] = s1.to_byte()
  Some(@ev.fixed_bytes_to_hex(out))
}

///|
fn is_diff_replay_slot(backend : String, method_name : String) -> Bool {
  (backend == "hardware-diff-test" && method_name == "hardware-diff-test") ||
  (backend == "differential-test" && method_name == "differential-test-replay")
}

///|
fn verify_bound_counterexample_replay(
  payload : SearchFeedbackPayload,
  input_bytes : Bytes,
  input_norm : String,
  ref_out_norm : String,
  cand_out_norm : String,
  replay_ctx : FeedbackReplayContext?,
) -> Bool {
  let ctx = match replay_ctx {
    Some(c) => c
    None => return false
  }
  if payload.replay_receipt_json == "" {
    return false
  }
  let expected_env = match
    normalize_sha256_strict(ctx.expected_replay_envelope_sha256) {
    Some(h) => h
    None => return false
  }
  if payload.expected_replay_envelope_sha256 != "" &&
    !sha256_ct_eq(payload.expected_replay_envelope_sha256, expected_env) {
    return false
  }
  let cand_art_valid = normalize_sha256_strict(payload.cand_artifact_sha256)
    is Some(_)
  if !cand_art_valid {
    return false
  }
  let is_noncrypto_det = payload.target_kernel == "noncrypto_bounded_checksum"
  if is_noncrypto_det {
    match adler16_ref_hex(input_bytes) {
      Some(computed_ref) =>
        if computed_ref != ref_out_norm || computed_ref == cand_out_norm {
          return false
        }
      None => return false
    }
  } else if !(normalize_sha256_strict(payload.ref_artifact_sha256) is Some(_)) {
    return false
  }
  let raw_receipt = @utf8.encode(payload.replay_receipt_json)
  let vr = match
    ingest_with_required_envelope(
      raw_receipt,
      expected_env,
      ctx.verifier,
      ctx.attachment_store,
      Some(ctx.read_store),
    ) {
    Ok(v) => v
    Err(_) => return false
  }
  let r = vr.receipt()
  let result_ok = r.result() == @ev.Counterexample || r.result() == @ev.Passed
  let tree_ok = @ev.is_valid_nonzero_tree_sha(ctx.expected_tree_oid) &&
    r.tree() == ctx.expected_tree_oid &&
    r.dirty_count() == 0
  let tc_ok = receipt_toolchain_matches(r, ctx.expected_toolchain_digest)
  let slot_ok = is_diff_replay_slot(r.backend(), r.method_name())
  let exit_ok = r.provenance().exit_code == 0 &&
    command_base_valid(r.provenance())
  let reads_ok = r.reads().length() > 0 &&
    receipt_reads_contain_sha(r, payload.cand_artifact_sha256) &&
    (if is_noncrypto_det {
      if payload.ref_artifact_sha256 != "" {
        normalize_sha256_strict(payload.ref_artifact_sha256) is Some(_) &&
        receipt_reads_contain_sha(r, payload.ref_artifact_sha256)
      } else {
        true
      }
    } else {
      receipt_reads_contain_sha(r, payload.ref_artifact_sha256)
    })
  let ext_in_ok = match receipt_find_ext_string(r, "x-diff.input-hex") {
    Some(s) =>
      match normalize_hex_lower(s) {
        Some(h) => h == input_norm
        None => false
      }
    None => false
  }
  let ext_ref_ok = match receipt_find_ext_string(r, "x-diff.ref-output-hex") {
    Some(s) =>
      match normalize_hex_lower(s) {
        Some(h) => h == ref_out_norm
        None => false
      }
    None => false
  }
  let ext_cand_ok = match receipt_find_ext_string(r, "x-diff.cand-output-hex") {
    Some(s) =>
      match normalize_hex_lower(s) {
        Some(h) => h == cand_out_norm
        None => false
      }
    None => false
  }
  let ext_div_ok = receipt_find_ext_bool(r, "x-diff.diverged") == Some(true)
  r.kind() == @ev.Evidence &&
  result_ok &&
  tree_ok &&
  tc_ok &&
  slot_ok &&
  exit_ok &&
  reads_ok &&
  ext_in_ok &&
  ext_ref_ok &&
  ext_cand_ok &&
  ext_div_ok
}

///|
/// Q12-15 & Q12-16: Search service feedback classifier.
/// Only reproduced, strictly hex-parseable, independently replay-bound diverging
/// inputs from differential testing are classified as `FeedbackCounterexample`.
/// Failed EasyCrypt proof goals, abstract solver failures, unparseable inputs,
/// and unbound/irreproducible traces are ALWAYS classified as `FeedbackDiagnostic`.
pub fn classify_search_feedback(
  origin~ : FeedbackOrigin,
  reproduced~ : Bool,
  input_hex~ : String,
  ref_output_hex~ : String,
  cand_output_hex~ : String,
  ref_artifact_sha256? : String = "",
  cand_artifact_sha256? : String = "",
  replay_receipt_json? : String = "",
  expected_replay_envelope_sha256? : String = "",
  target_kernel? : String = "",
  detail~ : String,
  replay_ctx? : FeedbackReplayContext? = None,
) -> SearchFeedbackPayload {
  let draft : SearchFeedbackPayload = {
    origin,
    kind: FeedbackCounterexample,
    reproduced,
    input_hex,
    ref_output_hex,
    cand_output_hex,
    ref_artifact_sha256,
    cand_artifact_sha256,
    replay_receipt_json,
    expected_replay_envelope_sha256,
    target_kernel,
    detail,
  }
  let check = validate_feedback_payload(draft, replay_ctx~)
  let kind = if check.valid { FeedbackCounterexample } else { FeedbackDiagnostic }
  { ..draft, kind }
}

///|
/// Q12-15 & Q12-16: Search feedback schema and bound replay validator.
/// Rejects:
/// - Any failed EasyCrypt proof goal tagged as `FeedbackCounterexample` (`Q12-16[proof-goal-misclassified]`).
/// - Any `FeedbackCounterexample` with unparseable `input_hex` (`Q12-15[unparseable-counterexample-input]`).
/// - Any `FeedbackCounterexample` with unparseable or equal hex outputs (`Q12-15[unparseable-or-nondiverging-output]`).
/// - Any `FeedbackCounterexample` lacking independent verified replay binding (`Q12-15[missing-replay-binding]`).
/// - Any unreproduced or non-differential-test counterexample (`Q12-15[unreproduced-counterexample]`).
pub fn validate_feedback_payload(
  payload : SearchFeedbackPayload,
  replay_ctx? : FeedbackReplayContext? = None,
) -> FeedbackValidationResult {
  let diagnostics : Array[String] = []
  let is_proof_goal = payload.origin == EasyCryptProofGoal
  let is_diff_test = payload.origin == DifferentialTest
  let tagged_ce = payload.kind == FeedbackCounterexample

  if is_proof_goal && tagged_ce {
    diagnostics.push(
      "Q12-16[proof-goal-misclassified]: failed EasyCrypt proof goal must be classified as diagnostic, never counterexample",
    )
    let ok = @proofs.q12_feedback_admissible(
      true, false, true, false, false, false, false, false,
    )
    return {
      valid: ok,
      verdict: if ok { @ev.Passed } else { @ev.Failed },
      diagnostics,
    }
  }
  if !tagged_ce {
    let ok = @proofs.q12_feedback_admissible(
      is_proof_goal, is_diff_test, false, payload.reproduced, false, false, false,
      false,
    )
    return { valid: ok, verdict: if ok { @ev.Passed } else { @ev.Failed }, diagnostics }
  }

  let input_bytes_opt = parse_strict_hex_bytes(payload.input_hex)
  let input_hex_valid = input_bytes_opt is Some(_)
  if !input_hex_valid {
    diagnostics.push(
      "Q12-15[unparseable-counterexample-input]: counterexample input_hex must be non-empty even-length hex matching ^[0-9a-fA-F]+$",
    )
  }
  let ref_norm_opt = normalize_hex_lower(payload.ref_output_hex)
  let cand_norm_opt = normalize_hex_lower(payload.cand_output_hex)
  let outputs_hex_valid = (ref_norm_opt is Some(_)) && (cand_norm_opt is Some(_))
  let outputs_diverge = match (ref_norm_opt, cand_norm_opt) {
    (Some(ro), Some(co)) => ro != co
    _ => false
  }
  if !outputs_hex_valid || !outputs_diverge {
    diagnostics.push(
      "Q12-15[unparseable-or-nondiverging-output]: counterexample ref_output_hex and cand_output_hex must be strictly parseable diverging hex strings",
    )
  }
  if !is_diff_test || !payload.reproduced {
    diagnostics.push(
      "Q12-15[unreproduced-counterexample]: counterexample requires differential-test origin with reproduced=true",
    )
  }
  let replay_bound = match (input_bytes_opt, ref_norm_opt, cand_norm_opt) {
    (Some(ib), Some(ro), Some(co)) =>
      verify_bound_counterexample_replay(
        payload,
        ib,
        ascii_lower(payload.input_hex),
        ro,
        co,
        replay_ctx,
      )
    _ => false
  }
  if !replay_bound {
    diagnostics.push(
      "Q12-15[missing-replay-binding]: counterexample requires GateVerifier-verified replay receipt with matching reads, expected envelope, and x-diff fields",
    )
  }
  let valid = @proofs.q12_feedback_admissible(
    is_proof_goal,
    is_diff_test,
    tagged_ce,
    payload.reproduced,
    input_hex_valid,
    outputs_hex_valid,
    outputs_diverge,
    replay_bound,
  )
  { valid, verdict: if valid { @ev.Passed } else { @ev.Failed }, diagnostics }
}

///|
fn json_str_or_fallback(
  obj : Map[String, Json],
  primary : String,
  fallback : String,
) -> String {
  match obj.get(primary) {
    Some(String(s)) => s
    _ =>
      match obj.get(fallback) {
        Some(String(s)) => s
        _ => ""
      }
  }
}

///|
/// Q12-15 & Q12-16: Validate search feedback JSON payload string.
pub fn validate_feedback_json(
  json_text : String,
  replay_ctx? : FeedbackReplayContext? = None,
) -> FeedbackValidationResult {
  let parsed = @json.parse(json_text) catch {
    _ =>
      return {
        valid: false,
        verdict: @ev.Failed,
        diagnostics: ["Q12-15[unreproduced-counterexample]: invalid feedback JSON"],
      }
  }
  match parsed {
    Object(obj) => {
      let origin_s = match obj.get("origin") {
        Some(String(s)) => s
        _ => ""
      }
      let kind_s = match obj.get("kind") {
        Some(String(s)) => s
        _ => ""
      }
      let reproduced = match obj.get("reproduced") {
        Some(True) => true
        Some(False) => false
        _ => false
      }
      let input_hex = json_str_or_fallback(obj, "input_hex", "concrete_input")
      let ref_output_hex = json_str_or_fallback(
        obj, "ref_output_hex", "reference_output",
      )
      let cand_output_hex = json_str_or_fallback(
        obj, "cand_output_hex", "candidate_output",
      )
      let ref_artifact_sha256 = match obj.get("ref_artifact_sha256") {
        Some(String(s)) => s
        _ => ""
      }
      let cand_artifact_sha256 = match obj.get("cand_artifact_sha256") {
        Some(String(s)) => s
        _ => ""
      }
      let replay_receipt_json = match obj.get("replay_receipt_json") {
        Some(String(s)) => s
        _ => ""
      }
      let expected_replay_envelope_sha256 = match
        obj.get("expected_replay_envelope_sha256") {
        Some(String(s)) => s
        _ => ""
      }
      let target_kernel = match obj.get("target_kernel") {
        Some(String(s)) => s
        _ => ""
      }
      let detail = match obj.get("detail") {
        Some(String(s)) => s
        _ => ""
      }
      match (FeedbackOrigin::parse(origin_s), FeedbackKind::parse(kind_s)) {
        (Some(origin), Some(kind)) =>
          validate_feedback_payload(
            {
              origin,
              kind,
              reproduced,
              input_hex,
              ref_output_hex,
              cand_output_hex,
              ref_artifact_sha256,
              cand_artifact_sha256,
              replay_receipt_json,
              expected_replay_envelope_sha256,
              target_kernel,
              detail,
            },
            replay_ctx~,
          )
        _ =>
          {
            valid: false,
            verdict: @ev.Failed,
            diagnostics: [
              "Q12-15[unreproduced-counterexample]: unknown feedback origin or kind",
            ],
          }
      }
    }
    _ =>
      {
        valid: false,
        verdict: @ev.Failed,
        diagnostics: [
          "Q12-15[unreproduced-counterexample]: feedback JSON must be an object",
        ],
      }
  }
}

///|
/// Q12-15 & Q12-16: Validate search feedback JSON against disk-measured artifacts
/// and out-of-band replay receipt authority. When `expected_envelope_sha256` is
/// empty, runs fail-closed without replay authority (diagnostics still pass;
/// counterexamples are rejected unless independently replay-bound).
pub fn validate_feedback_json_with_artifacts_on_disk(
  json_text : String,
  expected_envelope_sha256 : String,
  expected_tree_oid : String,
  expected_toolchain_digest : String,
  issuer_id : String,
  ref_artifact_disk_path : String,
  ref_read_key : String,
  cand_artifact_disk_path : String,
  cand_read_key : String,
) -> FeedbackValidationResult {
  if expected_envelope_sha256 == "" {
    return validate_feedback_json(json_text)
  }
  let issuers = @ev.IssuerRegistry::new()
  if issuer_id != "" {
    issuers.register_backend_lane(issuer_id)
  }
  let catalog = @ev.TrustCatalog::new(
    catalog_name="jasmin-feedback-replay-v1",
    catalog_sha256=@ev.sha256_utf8_hex("jasmin-feedback-replay-v1"),
  )
  let verifier = @ev.GateVerifier::new(issuers~, trust_catalog=catalog)
  let attachment_store = @ev.AttachmentStore::new()
  let read_store = @ev.ReadStore::new()
  if ref_artifact_disk_path != "" {
    match
      (try {
        Some(@fs.read_file_to_bytes(ref_artifact_disk_path))
      } catch {
        _ => None
      }) {
      Some(b) => {
        let key = if ref_read_key != "" {
          ref_read_key
        } else {
          ref_artifact_disk_path
        }
        let _ = read_store.store_bytes(path=key, b)
      }
      None => ()
    }
  }
  if cand_artifact_disk_path != "" {
    match
      (try {
        Some(@fs.read_file_to_bytes(cand_artifact_disk_path))
      } catch {
        _ => None
      }) {
      Some(b) => {
        let key = if cand_read_key != "" {
          cand_read_key
        } else {
          cand_artifact_disk_path
        }
        let _ = read_store.store_bytes(path=key, b)
      }
      None => ()
    }
  }
  let ctx : FeedbackReplayContext = {
    verifier,
    attachment_store,
    read_store,
    expected_tree_oid,
    expected_toolchain_digest,
    expected_replay_envelope_sha256: expected_envelope_sha256,
  }
  validate_feedback_json(json_text, replay_ctx=Some(ctx))
}

///|
/// Q12-17: Real OS read-only checker-cell directory verification.
/// Confirms non-symlink directory, zero write mode bits (`mode & 0o222 == 0`) on
/// directory and contained files, and live write probe denied (`EACCES`/`EROFS`).
pub fn verify_checker_cell_readonly(dir_path : String) -> CheckerCellCheckResult {
  let probe = os_probe_checker_cell_ro(dir_path)
  let diagnostics : Array[String] = []
  let ok = probe.supported &&
    @proofs.q12_checker_cell_ro_ok(
      probe.is_dir,
      probe.is_symlink,
      probe.dir_write_bits,
      probe.file_write_bits,
      probe.write_probe_denied,
    )
  if !ok {
    diagnostics.push(
      "Q12-17[checker-cell-writable]: checker cell '" +
      dir_path +
      "' is not read-only (is_dir=" +
      probe.is_dir.to_string() +
      ", symlink=" +
      probe.is_symlink.to_string() +
      ", dir_wbits=" +
      probe.dir_write_bits.to_string() +
      ", file_wbits=" +
      probe.file_write_bits.to_string() +
      ", write_denied=" +
      probe.write_probe_denied.to_string() +
      ", errno=" +
      probe.probe_errno.to_string() +
      ")",
    )
  }
  {
    ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    dir_path,
    dir_write_bits: probe.dir_write_bits,
    file_write_bits: probe.file_write_bits,
    write_probe_denied: probe.write_probe_denied,
    probe_errno: probe.probe_errno,
    diagnostics,
  }
}

///|
/// Q12-18: Verify frozen reference `.jazz` and `.ec` bytes against out-of-band pinned digests.
pub fn verify_frozen_reference_bytes(
  jazz_bytes : Bytes?,
  expected_jazz_sha256 : String,
  ec_bytes : Bytes?,
  expected_ec_sha256 : String,
) -> ReferenceDigestCheckResult {
  let diagnostics : Array[String] = []
  let jazz_pin_valid = normalize_sha256_strict(expected_jazz_sha256) is Some(_)
  let ec_pin_valid = normalize_sha256_strict(expected_ec_sha256) is Some(_)
  let (jazz_present, actual_jazz_sha256, jazz_match) = match jazz_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, actual, sha256_ct_eq(actual, expected_jazz_sha256))
    }
    None => (false, "", false)
  }
  let (ec_present, actual_ec_sha256, ec_match) = match ec_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, actual, sha256_ct_eq(actual, expected_ec_sha256))
    }
    None => (false, "", false)
  }
  let ok = @proofs.q12_reference_digests_ok(
    jazz_present, jazz_pin_valid, jazz_match, ec_present, ec_pin_valid, ec_match,
  )
  if !ok {
    diagnostics.push(
      "Q12-18[reference-digest-mismatch]: frozen reference .jazz or .ec digest failed verification against out-of-band pinned SHA-256",
    )
  }
  {
    ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    actual_jazz_sha256,
    actual_ec_sha256,
    diagnostics,
  }
}

///|
/// Q12-18: Read frozen reference `.jazz` and `.ec` files from disk and verify
/// live SHA-256 digests against out-of-band pinned digests.
pub fn verify_frozen_reference_digests_on_disk(
  jazz_path : String,
  expected_jazz_sha256 : String,
  ec_path : String,
  expected_ec_sha256 : String,
) -> ReferenceDigestCheckResult {
  let jazz_bytes : Bytes? = try {
    Some(@fs.read_file_to_bytes(jazz_path))
  } catch {
    _ => None
  }
  let ec_bytes : Bytes? = try {
    Some(@fs.read_file_to_bytes(ec_path))
  } catch {
    _ => None
  }
  verify_frozen_reference_bytes(
    jazz_bytes, expected_jazz_sha256, ec_bytes, expected_ec_sha256,
  )
}

///|
/// Q12-19: Verify rewrite lane architecture (`x86-64`), `jasminc` version (`2026.09.1`),
/// and actual `jasminc` binary bytes SHA-256 against out-of-band pinned digest.
pub fn verify_rewrite_lane_config(
  target_arch : String,
  jasminc_version : String,
  jasminc_binary_bytes : Bytes?,
  pinned_jasminc_sha256 : String,
) -> LanePinCheckResult {
  let diagnostics : Array[String] = []
  let is_x86_64 = target_arch == REQUIRED_REWRITE_TARGET_ARCH
  let is_ver = jasminc_version == REQUIRED_JASMINC_VERSION
  let pin_valid = normalize_sha256_strict(pinned_jasminc_sha256) is Some(_)
  let (bin_present, actual_sha, sha_match) = match jasminc_binary_bytes {
    Some(b) => {
      let actual = @ev.sha256_bytes_hex(b)
      (true, actual, sha256_ct_eq(actual, pinned_jasminc_sha256))
    }
    None => (false, "", false)
  }
  let ok = @proofs.q12_lane_arch_and_jasminc_ok(
    is_x86_64, is_ver, pin_valid, bin_present, sha_match,
  )
  if !ok {
    diagnostics.push(
      "Q12-19[unsupported-arch-or-jasminc-pin]: target_arch='" +
      target_arch +
      "', jasminc_version='" +
      jasminc_version +
      "', actual_sha='" +
      actual_sha +
      "' violates x86-64 + jasminc 2026.09.1 binary SHA-256 pin",
    )
  }
  {
    ok,
    verdict: if ok { @ev.Passed } else { @ev.Failed },
    target_arch,
    jasminc_version,
    actual_jasminc_sha256: actual_sha,
    diagnostics,
  }
}

///|
/// Q12-19: Read `jasminc` executable from disk and validate architecture, version,
/// and live SHA-256 against out-of-band pinned digest.
pub fn verify_rewrite_lane_config_on_disk(
  target_arch : String,
  jasminc_version : String,
  jasminc_bin_path : String,
  pinned_jasminc_sha256 : String,
) -> LanePinCheckResult {
  let bin_bytes : Bytes? = try {
    Some(@fs.read_file_to_bytes(jasminc_bin_path))
  } catch {
    _ => None
  }
  verify_rewrite_lane_config(
    target_arch, jasminc_version, bin_bytes, pinned_jasminc_sha256,
  )
}
