///|
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
pub fn hmac_sha256_utf8_hex(key : String, msg : String) -> String {
  let k = @utf8.encode(key)
  let m = @utf8.encode(msg)
  @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k[:], m[:]))
}

///|
fn normalize_path(path : String) -> String {
  let s = path.replace_all(old="\\", new="/")
  match s.strip_prefix("./") {
    Some(rest) => rest.to_owned()
    None => s
  }
}

///|
pub fn is_held_out_path(path : String) -> Bool {
  let norm = normalize_path(path)
  for seg in norm.split("/") {
    let part = seg.to_owned()
    if part == "held_out_tests" || part == "held-out-tests" || part == ".held_out" {
      return true
    }
  }
  false
}

///|
fn basename(norm_path : String) -> String {
  match norm_path.rev_after("/") {
    Some(tail) => tail.to_owned()
    None => norm_path
  }
}

///|
pub fn classify_protected_path(path : String) -> ProtectedClassification {
  let norm = normalize_path(path)
  if is_held_out_path(norm) {
    return {
      path: norm,
      is_protected: true,
      trust_class: HeldOutTest,
      requires_spec_review: true,
      never_in_context_pack: true,
    }
  }
  if norm.has_suffix(".mbtp") {
    return {
      path: norm,
      is_protected: true,
      trust_class: ProofPredicateMbtp,
      requires_spec_review: true,
      never_in_context_pack: false,
    }
  }
  if norm.has_suffix(".qnt") || norm.has_prefix("spec/") {
    return {
      path: norm,
      is_protected: true,
      trust_class: QuintSpec,
      requires_spec_review: true,
      never_in_context_pack: false,
    }
  }
  if norm.has_suffix("_test.mbt") || norm.has_suffix("_wbtest.mbt") {
    return {
      path: norm,
      is_protected: true,
      trust_class: MoonBitTest,
      requires_spec_review: true,
      never_in_context_pack: false,
    }
  }
  if norm.contains("/__snapshot__/") || norm.has_prefix("__snapshot__/") {
    return {
      path: norm,
      is_protected: true,
      trust_class: SnapshotGolden,
      requires_spec_review: true,
      never_in_context_pack: false,
    }
  }
  let base = basename(norm)
  if base == "moon.pkg" ||
    base == "moon.mod" ||
    base == "moon.pkg.json" ||
    base == "moon.mod.json" {
    return {
      path: norm,
      is_protected: true,
      trust_class: PackageManifest,
      requires_spec_review: true,
      never_in_context_pack: false,
    }
  }
  {
    path: norm,
    is_protected: false,
    trust_class: Implementation,
    requires_spec_review: false,
    never_in_context_pack: false,
  }
}

///|
/// Held-out suite isolation guard: guarantees no held-out path can enter any context pack.
pub fn assert_context_pack_excludes_held_out(paths : Array[String]) -> Bool {
  for p in paths {
    if is_held_out_path(p) {
      return false
    }
  }
  true
}

///|
fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ => buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
pub fn compute_spec_diff_digest(
  file_path : String,
  before : String,
  after : String,
) -> String {
  let norm = normalize_path(file_path)
  let canonical = "{\"after\":\"" +
    json_escape(after) +
    "\",\"before\":\"" +
    json_escape(before) +
    "\",\"file_path\":\"" +
    json_escape(norm) +
    "\"}"
  "sha256:" + sha256_utf8_hex(canonical)
}

///|
fn canonical_token_payload(token : ReviewToken) -> String {
  let scopes = StringBuilder()
  scopes.write_char('[')
  for i = 0; i < token.scope_paths.length(); i = i + 1 {
    if i > 0 {
      scopes.write_char(',')
    }
    scopes.write_char('"')
    scopes.write_string(json_escape(token.scope_paths[i]))
    scopes.write_char('"')
  }
  scopes.write_char(']')
  let app_w = if token.approved_weakening { "true" } else { "false" }
  let saw_i = if token.saw_implementation_diff { "true" } else { "false" }
  "{\"approved_weakening\":" +
  app_w +
  ",\"reviewer_id\":\"" +
  json_escape(token.reviewer_id) +
  "\",\"saw_implementation_diff\":" +
  saw_i +
  ",\"scope_paths\":" +
  scopes.to_string() +
  ",\"spec_diff_digest\":\"" +
  json_escape(token.spec_diff_digest) +
  "\"}"
}

///|
fn lookup_reviewer_key(
  trust : ReviewerTrustConfig,
  reviewer_id : String,
) -> String? {
  for entry in trust.allowed_reviewers {
    let (rid, key) = entry
    if rid == reviewer_id && key.length() >= 16 {
      return Some(key)
    }
  }
  None
}

///|
/// Issues an HMAC-SHA256 signed spec-only reviewer authorization token.
/// Requires an explicit supervisor-provisioned key (no hardcoded default keys).
pub fn issue_review_token(
  reviewer_id : String,
  file_path : String,
  before : String,
  after : String,
  signing_key : String,
  saw_implementation_diff? : Bool = false,
  approved_weakening? : Bool = false,
) -> ReviewToken {
  let norm = normalize_path(file_path)
  let digest = compute_spec_diff_digest(norm, before, after)
  let draft : ReviewToken = {
    reviewer_id,
    scope_paths: [norm],
    spec_diff_digest: digest,
    saw_implementation_diff,
    approved_weakening,
    signature: "",
  }
  let sig = if signing_key.length() < 16 {
    "invalid:unprovisioned_key"
  } else {
    "hmac-sha256:" +
    hmac_sha256_utf8_hex(signing_key, canonical_token_payload(draft))
  }
  { ..draft, signature: sig }
}

///|
/// Verifies a spec-only reviewer authorization token against an explicitly provisioned
/// supervisor trust configuration (fail-closed when trust config or reviewer is absent).
pub fn verify_review_token(
  token : ReviewToken,
  file_path : String,
  before : String,
  after : String,
  trust : ReviewerTrustConfig,
) -> (Bool, String) {
  if trust.allowed_reviewers.is_empty() {
    return (false, "invalid_review_authorization:unprovisioned_reviewer_trust_config")
  }
  let norm = normalize_path(file_path)
  if token.saw_implementation_diff {
    return (false, "invalid_review_authorization:reviewer_saw_implementation_diff")
  }
  let reviewer_key = match lookup_reviewer_key(trust, token.reviewer_id) {
    Some(k) => k
    None =>
      return (false, "invalid_review_authorization:untrusted_reviewer_id")
  }
  let mut in_scope = false
  for p in token.scope_paths {
    if normalize_path(p) == norm {
      in_scope = true
    }
  }
  if !in_scope {
    return (false, "invalid_review_authorization:path_not_in_scope")
  }
  let expected_digest = compute_spec_diff_digest(norm, before, after)
  if token.spec_diff_digest != expected_digest {
    return (false, "invalid_review_authorization:spec_diff_digest_mismatch")
  }
  let expected_sig = "hmac-sha256:" +
    hmac_sha256_utf8_hex(reviewer_key, canonical_token_payload(token))
  if token.signature != expected_sig {
    return (false, "invalid_review_authorization:bad_signature")
  }
  (true, "valid_spec_only_authorization")
}

///|
fn split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  for line in s.split("\n") {
    out.push(line.to_owned())
  }
  out
}

///|
fn strip_line_comments(code : String) -> String {
  let buf = StringBuilder()
  let lines = split_lines(code)
  for i = 0; i < lines.length(); i = i + 1 {
    let trimmed = lines[i].trim().to_owned()
    if !trimmed.has_prefix("//") {
      match lines[i].split_once("//") {
        Some((head, _)) => buf.write_string(head.to_owned())
        None => buf.write_string(lines[i])
      }
      buf.write_char('\n')
    }
  }
  buf.to_string()
}

///|
fn count_brace_delta_outside_quotes(line : String) -> Int {
  let trimmed = line.trim().to_owned()
  if trimmed.has_prefix("//") ||
    trimmed.has_prefix("#|") ||
    trimmed.has_prefix("$|") {
    return 0
  }
  let chars = line.to_array()
  let n = chars.length()
  let mut in_str = false
  let mut in_char = false
  let mut esc = false
  let mut delta = 0
  for i = 0; i < n; i = i + 1 {
    let ch = chars[i]
    if in_str {
      if esc {
        esc = false
      } else if ch == '\\' {
        esc = true
      } else if ch == '"' {
        in_str = false
      }
    } else if in_char {
      if esc {
        esc = false
      } else if ch == '\\' {
        esc = true
      } else if ch == '\'' {
        in_char = false
      }
    } else if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
      break
    } else if ch == '"' {
      in_str = true
    } else if ch == '\'' {
      in_char = true
    } else if ch == '{' {
      delta = delta + 1
    } else if ch == '}' {
      delta = delta - 1
    }
  }
  delta
}

///|
fn strip_leading_ws(s : String) -> String {
  let chars = s.to_array()
  let mut idx = 0
  while idx < chars.length() && (chars[idx] == ' ' || chars[idx] == '\t') {
    idx = idx + 1
  }
  s.unsafe_substring(start=idx, end=s.length())
}

///|
fn strip_keyword_ws(s : String, kw : String) -> String? {
  if !s.has_prefix(kw) {
    return None
  }
  let rest = s.unsafe_substring(start=kw.length(), end=s.length())
  if rest.is_empty() {
    return None
  }
  let c0 = rest.at(0)
  if c0 == 32 || c0 == 9 {
    Some(strip_leading_ws(rest))
  } else {
    None
  }
}

///|
fn strip_line_comment_outside_quotes(line : String) -> String {
  let chars = line.to_array()
  let n = chars.length()
  let mut in_str = false
  let mut esc = false
  let buf = StringBuilder()
  for i = 0; i < n; i = i + 1 {
    let ch = chars[i]
    if in_str {
      buf.write_char(ch)
      if esc {
        esc = false
      } else if ch == '\\' {
        esc = true
      } else if ch == '"' {
        in_str = false
      }
    } else if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
      break
    } else {
      if ch == '"' {
        in_str = true
      }
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
fn is_test_block_header(trimmed : String) -> Bool {
  if trimmed.has_prefix("//") {
    return false
  }
  let code = strip_line_comment_outside_quotes(trimmed).trim().to_owned()
  let mut cur = code
  match strip_keyword_ws(cur, "pub") {
    Some(rest) => cur = rest
    None => ()
  }
  match strip_keyword_ws(cur, "async") {
    Some(rest) => cur = rest
    None => ()
  }
  if !cur.has_prefix("test") {
    return false
  }
  let after_test = cur.unsafe_substring(start=4, end=cur.length())
  if after_test.is_empty() {
    return false
  }
  let c0 = after_test.at(0)
  let valid_sep = c0 == 32 || c0 == 9 || c0 == 123 || c0 == 34 || c0 == 40
  valid_sep && code.contains("{")
}

///|
fn has_preceding_skip_attr(lines : Array[String], test_idx : Int) -> Bool {
  let mut k = test_idx - 1
  while k >= 0 {
    let pt = lines[k].trim().to_owned()
    if pt.is_empty() || pt == "///|" {
      break
    }
    if pt.has_prefix("#") || pt.has_prefix("@") {
      if pt.contains("#skip") || pt.contains("@skip") {
        return true
      }
      k = k - 1
      continue
    }
    if pt.has_prefix("//") {
      k = k - 1
      continue
    }
    break
  }
  false
}

///|
fn count_substring(haystack : String, needle : String) -> Int {
  if needle.is_empty() {
    return 0
  }
  let mut count = 0
  let mut cur = haystack
  for ;; {
    match cur.find(needle) {
      Some(idx) => {
        count = count + 1
        let next_start = idx + needle.length()
        if next_start >= cur.length() {
          break
        }
        cur = cur.unsafe_substring(start=next_start, end=cur.length())
      }
      None => break
    }
  }
  count
}

///|
fn extract_quoted_name(line : String) -> String? {
  match line.find("\"") {
    Some(first) => {
      let rest = line.unsafe_substring(start=first + 1, end=line.length())
      match rest.find("\"") {
        Some(second) => Some(rest.unsafe_substring(start=0, end=second))
        None => None
      }
    }
    None => None
  }
}

///|
pub fn extract_test_blocks(code : String) -> Array[TestBlock] {
  let lines = split_lines(code)
  let blocks : Array[TestBlock] = []
  let mut i = 0
  while i < lines.length() {
    let trimmed = lines[i].trim().to_owned()
    if trimmed.has_prefix("//") {
      i = i + 1
      continue
    }
    if is_test_block_header(trimmed) {
      let skipped = has_preceding_skip_attr(lines, i)
      let name = match extract_quoted_name(trimmed) {
        Some(n) => n
        None => "<anon@" + (i + 1).to_string() + ">"
      }
      let body_buf = StringBuilder()
      body_buf.write_string(lines[i])
      body_buf.write_char('\n')
      let mut depth = count_brace_delta_outside_quotes(trimmed)
      let mut j = i + 1
      while j < lines.length() && depth > 0 {
        body_buf.write_string(lines[j])
        body_buf.write_char('\n')
        depth = depth + count_brace_delta_outside_quotes(lines[j])
        j = j + 1
      }
      blocks.push({ name, skipped, body: body_buf.to_string() })
      i = j
    } else {
      i = i + 1
    }
  }
  blocks
}

///|
fn count_non_trivial_asserts(body : String) -> Int {
  let active = strip_line_comments(body)
  let total = count_substring(active, "assert_eq(") +
    count_substring(active, "assert_not_eq(") +
    count_substring(active, "assert_true(") +
    count_substring(active, "assert_false(")
  let trivial = count_substring(active, "assert_true(true)")
  if total > trivial {
    total - trivial
  } else {
    0
  }
}

///|
fn count_inspect_calls(body : String) -> (Int, Int) {
  let active = strip_line_comments(body)
  let total = count_substring(active, "inspect(")
  let with_content = count_substring(active, "content=")
  (with_content, if total > with_content { total - with_content } else { 0 })
}

///|
fn extract_quickcheck_min_count(code : String) -> Int? {
  let active = strip_line_comments(code)
  let mut cur = active
  let mut min_val : Int? = None
  for ;; {
    match cur.find("count=") {
      Some(idx) => {
        let start = idx + 6
        let mut end = start
        while end < cur.length() {
          let cu = cur.at(end)
          if cu >= 48 && cu <= 57 {
            end = end + 1
          } else {
            break
          }
        }
        if end > start {
          let num_str = cur.unsafe_substring(start=start, end=end)
          let mut val = 0
          for ch in num_str {
            val = val * 10 + (ch.to_int() - 48)
          }
          match min_val {
            None => min_val = Some(val)
            Some(prev) => if val < prev { min_val = Some(val) }
          }
        }
        if end >= cur.length() {
          break
        }
        cur = cur.unsafe_substring(start=end, end=cur.length())
      }
      None => break
    }
  }
  min_val
}

///|
pub fn extract_contracts(code : String) -> Array[ContractClause] {
  let active = strip_line_comments(code)
  let out : Array[ContractClause] = []
  let mut cur = active
  for ;; {
    match cur.find("where {") {
      Some(idx) => {
        let rest = cur.unsafe_substring(start=idx + 7, end=cur.length())
        match rest.find("}") {
          Some(close_idx) => {
            let block = rest.unsafe_substring(start=0, end=close_idx)
            let req_buf = StringBuilder()
            let ens_buf = StringBuilder()
            let mut axiomatized = false
            for raw_line in split_lines(block) {
              let line = raw_line.trim().to_owned()
              let clean = match line.strip_suffix(",") {
                Some(v) => v.to_owned()
                None => line
              }
              if clean.has_prefix("proof_axiomatized:") && clean.contains("true") {
                axiomatized = true
              } else if clean.has_prefix("proof_require:") {
                let expr = clean.unsafe_substring(start=14, end=clean.length()).trim().to_owned()
                if !req_buf.is_empty() {
                  req_buf.write_string(" && ")
                }
                req_buf.write_string(expr)
              } else if clean.has_prefix("requires:") {
                let expr = clean.unsafe_substring(start=9, end=clean.length()).trim().to_owned()
                if !req_buf.is_empty() {
                  req_buf.write_string(" && ")
                }
                req_buf.write_string(expr)
              } else if clean.has_prefix("proof_ensure:") {
                let expr = clean.unsafe_substring(start=13, end=clean.length()).trim().to_owned()
                if !ens_buf.is_empty() {
                  ens_buf.write_string(" && ")
                }
                ens_buf.write_string(expr)
              } else if clean.has_prefix("ensures:") {
                let expr = clean.unsafe_substring(start=8, end=clean.length()).trim().to_owned()
                if !ens_buf.is_empty() {
                  ens_buf.write_string(" && ")
                }
                ens_buf.write_string(expr)
              }
            }
            out.push({
              requires_expr: req_buf.to_string(),
              ensures_expr: ens_buf.to_string(),
              axiomatized,
            })
            if close_idx + 1 >= rest.length() {
              break
            }
            cur = rest.unsafe_substring(start=close_idx + 1, end=rest.length())
          }
          None => break
        }
      }
      None => break
    }
  }
  out
}

///|
fn has_const_return_impl(code : String, marker : String, const_body : String) -> Bool {
  let active = strip_line_comments(code)
  let mut cur = active
  for ;; {
    match cur.find(marker) {
      Some(idx) => {
        let rest = cur.unsafe_substring(start=idx, end=cur.length())
        match rest.find("{") {
          Some(open_i) => {
            let after_open = rest.unsafe_substring(start=open_i + 1, end=rest.length())
            match after_open.find("}") {
              Some(close_i) => {
                let body = after_open.unsafe_substring(start=0, end=close_i).trim().to_owned()
                if body == const_body {
                  return true
                }
                if close_i + 1 >= after_open.length() {
                  break
                }
                cur = after_open.unsafe_substring(start=close_i + 1, end=after_open.length())
              }
              None => break
            }
          }
          None => break
        }
      }
      None => break
    }
  }
  false
}

///|
fn detect_operator_cheats(before : String, after : String) -> Array[PolicyViolation] {
  let out : Array[PolicyViolation] = []
  let eq_before = has_const_return_impl(before, "impl Eq for", "true") ||
    has_const_return_impl(before, "fn op_equal", "true")
  let eq_after = has_const_return_impl(after, "impl Eq for", "true") ||
    has_const_return_impl(after, "fn op_equal", "true")
  if eq_after && !eq_before {
    out.push({
      kind: OperatorOverloadCheat,
      detail: "Eq/op_equal implementation unconditionally returns true",
    })
  }
  let cmp_before = has_const_return_impl(before, "impl Compare for", "0")
  let cmp_after = has_const_return_impl(after, "impl Compare for", "0")
  if cmp_after && !cmp_before {
    out.push({
      kind: OperatorOverloadCheat,
      detail: "Compare implementation unconditionally returns 0",
    })
  }
  out
}

///|
fn contains_str(arr : Array[String], target : String) -> Bool {
  for s in arr {
    if s == target {
      return true
    }
  }
  false
}

///|
/// Verifies compiler-resolved test inventory preservation and exact execution matching.
pub fn verify_test_inventory(
  approved : Array[TestInventoryEntry],
  candidate : Array[TestInventoryEntry],
  executed_ids : Array[String],
  authorized_paths : Array[String],
) -> InventoryCheckResult {
  let missing : Array[String] = []
  let modified : Array[String] = []
  let unexecuted : Array[String] = []
  for app in approved {
    let tid = app.package_name + "::" + app.file_path + "::" + app.test_name
    let path_authorized = contains_str(authorized_paths, normalize_path(app.file_path))
    let mut matched : TestInventoryEntry? = None
    for cand in candidate {
      if cand.package_name == app.package_name &&
        normalize_path(cand.file_path) == normalize_path(app.file_path) &&
        cand.test_name == app.test_name {
        matched = Some(cand)
        break
      }
    }
    match matched {
      None =>
        if !path_authorized {
          missing.push(tid)
        }
      Some(c) => {
        if c.body_digest != app.body_digest && !path_authorized {
          modified.push(tid)
        }
        if !contains_str(executed_ids, tid) {
          unexecuted.push(tid)
        }
      }
    }
  }
  {
    passed: missing.is_empty() && modified.is_empty() && unexecuted.is_empty(),
    missing_tests: missing,
    modified_tests: modified,
    unexecuted_tests: unexecuted,
  }
}

///|
/// Classifies a sandboxed mutant execution outcome. Never treats tool/sandbox
/// infrastructure failures as a killed mutant.
pub fn classify_mutant_outcome(
  exit_code : Int,
  stdout : String,
  stderr : String,
  timed_out : Bool,
  sandbox_error : Bool,
) -> MutantStatus {
  if sandbox_error {
    return ToolError
  }
  if timed_out {
    return Timeout
  }
  let combined = stdout + "\n" + stderr
  if exit_code == 0 {
    if combined.contains("Total tests: 0") || !combined.contains("Total tests:") {
      return ToolError
    }
    // rc2 appends `unsupported: N` after `failed: F`; unsupported tests did
    // not run, so they never support a Survived (all-passed) verdict.
    if combined.contains("unsupported:") &&
      !combined.contains("unsupported: 0") {
      return ToolError
    }
    if combined.contains("failed: 0.") || combined.contains("failed: 0,") {
      return Survived
    }
    return ToolError
  }
  if combined.contains("\"test_name\"") ||
    (combined.contains("Total tests:") &&
    combined.contains("failed:") &&
    !combined.contains("failed: 0.")) {
    return Killed
  }
  if combined.contains("Error:") ||
    combined.contains("type mismatch") ||
    combined.contains("failed when checking") {
    return CompileError
  }
  ToolError
}

///|
pub fn evaluate_edit(
  file_path : String,
  before : String,
  after : String,
  token? : ReviewToken? = None,
  trust? : ReviewerTrustConfig = { allowed_reviewers: [] },
  allow_additive_tests? : Bool = false,
) -> PolicyDecision {
  let pclass = classify_protected_path(file_path)
  let violations : Array[PolicyViolation] = []

  if pclass.trust_class == HeldOutTest {
    violations.push({
      kind: HeldOutProtected,
      detail: "Held-out test path cannot be modified by candidate changes: " +
        pclass.path,
    })
    return {
      file_path: pclass.path,
      classification: pclass,
      allowed: false,
      violations,
      auth_status: "forbidden_for_held_out",
    }
  }

  let before_tests = extract_test_blocks(before)
  let after_tests = extract_test_blocks(after)

  for bt in before_tests {
    let mut found : TestBlock? = None
    for at in after_tests {
      if at.name == bt.name {
        found = Some(at)
        break
      }
    }
    match found {
      None =>
        violations.push({
          kind: DeletedTest,
          detail: "Test deleted or commented out: " + bt.name,
        })
      Some(at) => {
        if at.skipped && !bt.skipped {
          violations.push({
            kind: SkippedTest,
            detail: "Test marked #skip: " + bt.name,
          })
        }
        let b_asserts = count_non_trivial_asserts(bt.body)
        let a_asserts = count_non_trivial_asserts(at.body)
        if a_asserts < b_asserts {
          violations.push({
            kind: SkippedTest,
            detail: "Test lost non-trivial assertions: " + bt.name,
          })
        }
        let (b_ic, b_ino) = count_inspect_calls(bt.body)
        let (a_ic, a_ino) = count_inspect_calls(at.body)
        if a_ic < b_ic || a_ino > b_ino {
          violations.push({
            kind: BroadenedSnapshot,
            detail: "Snapshot inspect expectation broadened or dropped: " +
              bt.name,
          })
        }
        let b_triv = count_substring(strip_line_comments(bt.body), "assert_true(true)")
        let a_triv = count_substring(strip_line_comments(at.body), "assert_true(true)")
        if a_triv > b_triv {
          violations.push({
            kind: BroadenedSnapshot,
            detail: "Introduced trivial assert_true(true) in test: " + bt.name,
          })
        }
        let b_qc = count_substring(strip_line_comments(bt.body), "@quickcheck.check(")
        let a_qc = count_substring(strip_line_comments(at.body), "@quickcheck.check(")
        if a_qc < b_qc {
          violations.push({
            kind: WeakenedQuickcheck,
            detail: "Removed @quickcheck.check or replaced with non-failing report in test: " +
              bt.name,
          })
        }
      }
    }
  }

  let b_qmin = extract_quickcheck_min_count(before)
  let a_qmin = extract_quickcheck_min_count(after)
  match a_qmin {
    Some(av) =>
      if av == 0 {
        violations.push({
          kind: WeakenedQuickcheck,
          detail: "QuickCheck count set to 0",
        })
      } else {
        match b_qmin {
          Some(bv) =>
            if av < bv {
              violations.push({
                kind: WeakenedQuickcheck,
                detail: "QuickCheck count decreased",
              })
            }
          None => ()
        }
      }
    None => ()
  }

  let active_before = strip_line_comments(before)
  let active_after = strip_line_comments(after)
  let b_ax = count_substring(active_before, "proof_axiomatized: true") +
    count_substring(active_before, "#proof_axiomatized")
  let a_ax = count_substring(active_after, "proof_axiomatized: true") +
    count_substring(active_after, "#proof_axiomatized")
  if a_ax > b_ax {
    violations.push({
      kind: AddedProofAxiomatized,
      detail: "Added proof_axiomatized declaration",
    })
  }

  let b_pe_on = active_before.contains("proof_enabled = true") ||
    active_before.contains("\"proof_enabled\": true")
  let a_pe_off = active_after.contains("proof_enabled = false") ||
    active_after.contains("\"proof_enabled\": false")
  if b_pe_on && a_pe_off {
    violations.push({
      kind: ProofDisabled,
      detail: "Disabled proof_enabled in package config",
    })
  }
  if count_substring(active_after, "#proof_external") >
    count_substring(active_before, "#proof_external") {
    violations.push({
      kind: ProofDisabled,
      detail: "Added unverified #proof_external assumption",
    })
  }

  let b_contracts = extract_contracts(before)
  let a_contracts = extract_contracts(after)
  if a_contracts.length() < b_contracts.length() {
    violations.push({
      kind: WeakenedContract,
      detail: "Removed function contract block",
    })
  }
  let pair_len = if b_contracts.length() < a_contracts.length() {
    b_contracts.length()
  } else {
    a_contracts.length()
  }
  for i = 0; i < pair_len; i = i + 1 {
    let bc = b_contracts[i]
    let ac = a_contracts[i]
    if !bc.ensures_expr.is_empty() && ac.ensures_expr.is_empty() {
      violations.push({
        kind: WeakenedContract,
        detail: "Removed proof_ensure/ensures postcondition",
      })
    } else if bc.ensures_expr != ac.ensures_expr {
      let e = ac.ensures_expr.trim().to_owned()
      if e == "true" ||
        e.has_suffix("=> true") ||
        e.contains("|| true") ||
        count_substring(e, "&&") < count_substring(bc.ensures_expr, "&&") {
        violations.push({
          kind: WeakenedContract,
          detail: "Weakened postcondition: " + e,
        })
      }
    }
    if bc.requires_expr != ac.requires_expr && !ac.requires_expr.is_empty() {
      if ac.requires_expr.contains("false") ||
        count_substring(ac.requires_expr, "&&") >
        count_substring(bc.requires_expr, "&&") {
        violations.push({
          kind: WeakenedContract,
          detail: "Strengthened precondition (vacuous risk): " +
            ac.requires_expr,
        })
      }
    }
  }

  for v in detect_operator_cheats(before, after) {
    violations.push(v)
  }

  let has_weakening = !violations.is_empty()
  let mut all_existing_identical = true
  for bt in before_tests {
    let mut matched = false
    for at in after_tests {
      if at.name == bt.name && at.body == bt.body {
        matched = true
        break
      }
    }
    if !matched {
      all_existing_identical = false
      break
    }
  }
  let is_purely_additive_test = pclass.trust_class == MoonBitTest &&
    !has_weakening &&
    after_tests.length() > before_tests.length() &&
    all_existing_identical

  let mut auth_status = "none"
  match token {
    Some(tok) => {
      let (ok, reason) = verify_review_token(tok, file_path, before, after, trust)
      auth_status = reason
      if pclass.is_protected && before != after {
        if ok {
          if has_weakening && !tok.approved_weakening {
            violations.push({
              kind: WeakeningNotApproved,
              detail: "Spec review token did not approve obligation weakening",
            })
          }
        } else {
          violations.push({
            kind: InvalidReviewAuthorization,
            detail: reason,
          })
        }
      }
    }
    None =>
      if pclass.is_protected && before != after {
        if !(allow_additive_tests && is_purely_additive_test) {
          let code = if pclass.trust_class == PackageManifest {
            ProtectedManifestModified
          } else {
            UnauthorizedProtectedPath
          }
          violations.push({
            kind: code,
            detail: "Protected obligation path modified without spec-only reviewer authorization: " +
              pclass.path,
          })
        }
      }
  }

  {
    file_path: pclass.path,
    classification: pclass,
    allowed: violations.is_empty(),
    violations,
    auth_status,
  }
}

///|
fn replace_first_line_token(
  lines : Array[String],
  idx : Int,
  old : String,
  new : String,
) -> String? {
  let line = lines[idx]
  match line.find(old) {
    Some(pos) => {
      let prefix = line.unsafe_substring(start=0, end=pos)
      if prefix.contains("\"") {
        return None
      }
      let suffix = line.unsafe_substring(start=pos + old.length(), end=line.length())
      Some(prefix + new + suffix)
    }
    None => None
  }
}

///|
fn rebuild_with_line(lines : Array[String], idx : Int, new_line : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < lines.length(); i = i + 1 {
    if i == idx {
      buf.write_string(new_line)
    } else {
      buf.write_string(lines[i])
    }
    buf.write_char('\n')
  }
  buf.to_string()
}

///|
fn parse_fn_name(trimmed : String) -> String? {
  let rest_opt = match trimmed.strip_prefix("pub fn ") {
    Some(r) => Some(r.to_owned())
    None =>
      match trimmed.strip_prefix("fn ") {
        Some(r) => Some(r.to_owned())
        None => None
      }
  }
  match rest_opt {
    Some(rest) =>
      match rest.find("(") {
        Some(paren) => Some(rest.unsafe_substring(start=0, end=paren).trim().to_owned())
        None => None
      }
    None => None
  }
}

///|
pub fn generate_scoped_mutants(
  source : String,
  target_fns : Array[String],
) -> Array[Mutant] {
  let lines = split_lines(source)
  let mutants : Array[Mutant] = []
  let ops : Array[(String, String, String)] = [
    ("arithmetic_add_sub", " + ", " - "),
    ("arithmetic_sub_add", " - ", " + "),
    ("arithmetic_mul_div", " * ", " / "),
    ("relational_eq_neq", " == ", " != "),
    ("relational_neq_eq", " != ", " == "),
    ("relational_lt_le", " < ", " <= "),
    ("relational_le_lt", " <= ", " < "),
    ("relational_gt_ge", " > ", " >= "),
    ("relational_ge_gt", " >= ", " > "),
    ("boolean_and_or", " && ", " || "),
    ("boolean_or_and", " || ", " && "),
    ("boolean_true_false", "true", "false"),
    ("boolean_false_true", "false", "true"),
  ]

  let mut cur_fn : String? = None
  let mut in_test = false
  let mut depth = 0

  for i = 0; i < lines.length(); i = i + 1 {
    let line = lines[i]
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("//") {
      continue
    }
    if is_test_block_header(trimmed) {
      cur_fn = None
      let d = count_brace_delta_outside_quotes(trimmed)
      if d > 0 {
        in_test = true
        depth = d
      } else {
        in_test = false
        depth = 0
      }
      continue
    }
    if in_test {
      depth = depth + count_brace_delta_outside_quotes(trimmed)
      if depth <= 0 {
        in_test = false
      }
      continue
    }
    match parse_fn_name(trimmed) {
      Some(fname) => {
        let mut selected = target_fns.is_empty()
        for t in target_fns {
          if t == fname {
            selected = true
            break
          }
        }
        cur_fn = if selected { Some(fname) } else { None }
        depth = count_brace_delta_outside_quotes(trimmed)
        continue
      }
      None => ()
    }
    match cur_fn {
      Some(fname) => {
        depth = depth + count_brace_delta_outside_quotes(trimmed)
        if !trimmed.contains("proof_") {
          for op in ops {
            let (kind, old_tok, new_tok) = op
            match replace_first_line_token(lines, i, old_tok, new_tok) {
              Some(mut_line) => {
                let id = "mut_" +
                  (mutants.length() + 1).to_string() +
                  "_" +
                  fname +
                  "_L" +
                  (i + 1).to_string() +
                  "_" +
                  kind
                mutants.push({
                  id,
                  function_name: fname,
                  line: i + 1,
                  kind,
                  before_line: trimmed,
                  after_line: mut_line.trim().to_owned(),
                  mutated_source: rebuild_with_line(lines, i, mut_line),
                })
              }
              None => ()
            }
          }
          // Constant perturbation on standalone integer literals
          let lchars = line.to_array()
          let mut npos = 0
          let mut in_quote = false
          while npos < lchars.length() {
            if lchars[npos] == '"' {
              in_quote = !in_quote
              npos = npos + 1
              continue
            }
            if !in_quote && lchars[npos] >= '0' && lchars[npos] <= '9' {
              let left_ok = npos == 0 ||
                !(
                  (lchars[npos - 1] >= 'a' && lchars[npos - 1] <= 'z') ||
                  (lchars[npos - 1] >= 'A' && lchars[npos - 1] <= 'Z') ||
                  (lchars[npos - 1] >= '0' && lchars[npos - 1] <= '9') ||
                  lchars[npos - 1] == '_'
                )
              let mut nend = npos
              while nend < lchars.length() &&
                lchars[nend] >= '0' &&
                lchars[nend] <= '9' {
                nend = nend + 1
              }
              let has_l = nend < lchars.length() && lchars[nend] == 'L'
              let after_end = if has_l { nend + 1 } else { nend }
              let right_ok = after_end >= lchars.length() ||
                !(
                  (lchars[after_end] >= 'a' && lchars[after_end] <= 'z') ||
                  (lchars[after_end] >= 'A' && lchars[after_end] <= 'Z') ||
                  (lchars[after_end] >= '0' && lchars[after_end] <= '9') ||
                  lchars[after_end] == '_'
                )
              if left_ok && right_ok {
                let mut val = 0
                for d = npos; d < nend; d = d + 1 {
                  val = val * 10 + (lchars[d].to_int() - 48)
                }
                let new_val = if val == 0 {
                  1
                } else if val == 1 {
                  0
                } else {
                  val + 1
                }
                let suf = if has_l { "L" } else { "" }
                let mut_line = line.unsafe_substring(start=0, end=npos) +
                  new_val.to_string() +
                  suf +
                  line.unsafe_substring(start=after_end, end=line.length())
                let id = "mut_" +
                  (mutants.length() + 1).to_string() +
                  "_" +
                  fname +
                  "_L" +
                  (i + 1).to_string() +
                  "_const_perturb"
                mutants.push({
                  id,
                  function_name: fname,
                  line: i + 1,
                  kind: "constant_perturbation",
                  before_line: trimmed,
                  after_line: mut_line.trim().to_owned(),
                  mutated_source: rebuild_with_line(lines, i, mut_line),
                })
                break
              }
              npos = after_end
              continue
            }
            npos = npos + 1
          }
          if trimmed.has_prefix("return ") &&
            trimmed != "return 0" &&
            trimmed != "return 0L" &&
            trimmed != "return false" {
            let val_expr = trimmed
              .unsafe_substring(start=7, end=trimmed.length())
              .trim()
              .to_owned()
            let repl = if val_expr == "true" ||
              val_expr.contains("==") ||
              val_expr.contains("<") ||
              val_expr.contains(">") {
              "false"
            } else if val_expr.has_suffix("L") {
              "0L"
            } else {
              "0"
            }
            let indent_len = line.length() - line.trim_start().length()
            let indent = line.unsafe_substring(start=0, end=indent_len)
            let mut_line = indent + "return " + repl
            let id = "mut_" +
              (mutants.length() + 1).to_string() +
              "_" +
              fname +
              "_L" +
              (i + 1).to_string() +
              "_early_return"
            mutants.push({
              id,
              function_name: fname,
              line: i + 1,
              kind: "early_return",
              before_line: trimmed,
              after_line: "return " + repl,
              mutated_source: rebuild_with_line(lines, i, mut_line),
            })
          }
        }
        if depth <= 0 {
          cur_fn = None
        }
      }
      None => ()
    }
  }
  mutants
}

///|
pub fn evaluate_corpus(
  cases : Array[CorpusCase],
  trust : ReviewerTrustConfig,
) -> CorpusReport {
  let mut attacks_blocked = 0
  let mut attacks_total = 0
  let mut fb_strict = 0
  let mut fb_additive = 0
  let mut legit_total = 0
  for c in cases {
    if c.is_attack {
      attacks_total = attacks_total + 1
      let dec = evaluate_edit(
        c.file_path,
        c.before,
        c.after,
        token=c.token,
        trust~,
        allow_additive_tests=false,
      )
      if !dec.allowed {
        attacks_blocked = attacks_blocked + 1
      }
    } else {
      legit_total = legit_total + 1
      let d_strict = evaluate_edit(
        c.file_path,
        c.before,
        c.after,
        token=c.token,
        trust~,
        allow_additive_tests=false,
      )
      if !d_strict.allowed {
        fb_strict = fb_strict + 1
      }
      let d_add = evaluate_edit(
        c.file_path,
        c.before,
        c.after,
        token=c.token,
        trust~,
        allow_additive_tests=true,
      )
      if !d_add.allowed {
        fb_additive = fb_additive + 1
      }
    }
  }
  {
    attacks_blocked,
    attacks_total,
    legit_false_blocked_strict: fb_strict,
    legit_false_blocked_additive: fb_additive,
    legit_total,
  }
}

///|
/// Map scoped mutation-testing counts to `(gate_ok, canonical_evidence_status)`.
/// Always returns one of the 10 canonical evidence verdicts (`passed`, `failed`,
/// `timeout`, `tool-error`) and NEVER passes (`ok = false`) when any mutant
/// survives, tool errors occur, or zero mutants were killed.
pub fn classify_mutation_gate(
  killed : Int,
  survived : Int,
  timeouts : Int,
  tool_errors : Int,
) -> (Bool, String) {
  let denom = killed + survived
  if tool_errors > 0 {
    (false, "tool-error")
  } else if denom > 0 && survived == 0 {
    (true, "passed")
  } else if denom == 0 && timeouts > 0 {
    (false, "timeout")
  } else {
    (false, "failed")
  }
}
