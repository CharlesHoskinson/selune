///|
/// Silverfire v1.0.0 Q03 Spec Generation, Exact Sentence Copy, Priority Paragraphs,
/// 500-Character Cap, Legacy Alias Migration, and Fail-Closed Spec Gate (`Q03-04`..`Q03-15`).
///
/// Directly imports and calls every proved guard in `hoskinson/agentic_identity/proofs`.

///|
/// Generate the exact fixed trailing priority paragraph (`Q03-05`, `Q03-06`):
/// - Mandatory (`MUST`): `"Priority MUST."`
/// - Non-mandatory (`P`): `"Priority <P>. The check of this requirement MUST run."`
///
/// Delegates template selection to proved kernel `@proofs.q03_priority_paragraph_kind`.
pub fn generate_priority_paragraph(
  priority : RequirementPriority,
) -> Result[String, SentenceError] {
  let kind = @proofs.q03_priority_paragraph_kind(priority.code())
  if kind == 0 {
    Ok("Priority MUST.")
  } else if kind == 1 {
    Ok(
      "Priority " +
      priority.label() +
      ". The check of this requirement MUST run.",
    )
  } else {
    Err(
      InvalidPriorityParagraph(
        "<priority>",
        "MUST | SHOULD | MAY | <UPPERCASE>",
        priority.label(),
      ),
    )
  }
}

///|
/// Render the generated requirement body (`statement + "\n\n" + priority_paragraph`),
/// copying `statement` byte-for-byte as the first paragraph (`Q03-04`), emitting
/// the fixed trailing priority paragraph (`Q03-05`, `Q03-06`), and rejecting any
/// new row whose generated text exceeds 500 characters WITHOUT waiver (`Q03-08`).
///
/// Delegates length enforcement to proved kernels `@proofs.q03_generated_total_len_ok`
/// and `@proofs.q03_new_requirement_length_ok`.
pub fn render_requirement_body(
  req_id : String,
  statement : String,
  priority : RequirementPriority,
  waiver_requested? : Bool = false,
) -> Result[String, SentenceError] {
  if statement.is_empty() {
    return Err(EmptyStatement)
  }
  if statement.contains("\n") || statement.contains("\r") {
    return Err(MultilineStatement(req_id))
  }
  let prio_para = match generate_priority_paragraph(priority) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let stmt_chars = unicode_char_count(statement)
  let prio_chars = unicode_char_count(prio_para)
  let body = statement + "\n\n" + prio_para
  let total_chars = unicode_char_count(body)
  let sum_ok = @proofs.q03_generated_total_len_ok(
    stmt_chars,
    prio_chars,
    waiver_requested,
  )
  let cap_ok = @proofs.q03_new_requirement_length_ok(
    total_chars,
    waiver_requested,
  )
  if !(sum_ok && cap_ok) {
    return Err(
      OverlongNewRequirement(
        req_id,
        total_chars,
        MAX_NEW_REQUIREMENT_TEXT_CHARS,
      ),
    )
  }
  Ok(body)
}

///|
/// Render a full `spec.md` requirement block including `### Requirement: <ID> <Title>`,
/// byte-exact identity sentence, fixed trailing priority paragraph, optional
/// `Evidence ceiling`, and scenarios (`Q03-04`..`Q03-08`).
pub fn render_requirement_block(
  rec : RequirementRecord,
  scenarios_md : String,
  waiver_requested? : Bool = false,
) -> Result[String, SentenceError] {
  let computed = compute_ears_statement_digest(rec.statement)
  if computed != rec.statement_digest {
    return Err(
      StatementDigestMismatch(
        rec.id,
        rec.statement_digest.to_string(),
        computed.to_string(),
      ),
    )
  }
  let body = match
    render_requirement_body(
      rec.id,
      rec.statement,
      rec.priority,
      waiver_requested~,
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let sb = StringBuilder()
  sb.write_string("### ")
  sb.write_string(compute_requirement_heading(rec.id, rec.title))
  sb.write_string("\n\n")
  sb.write_string(body)
  match rec.runner.evidence_ceiling {
    Some(ceil) => {
      sb.write_string("\n\nEvidence ceiling ")
      sb.write_string(ceil)
      sb.write_string(".")
    }
    None => ()
  }
  if !scenarios_md.is_empty() {
    sb.write_string("\n\n")
    sb.write_string(scenarios_md)
  }
  Ok(sb.to_string())
}

///|
/// Exact byte-for-byte UTF-8 identity sentence copy verifier between manifest
/// `statement` and first paragraph in `spec.md` (`Q03-04`, `Q03-11`).
pub fn verify_exact_sentence_copy(
  req_id : String,
  manifest_statement : String,
  spec_first_paragraph : String,
) -> Result[Unit, SentenceError] {
  let a = @utf8.encode(manifest_statement)
  let b = @utf8.encode(spec_first_paragraph)
  if a == b {
    Ok(())
  } else {
    Err(
      ExactSentenceCopyMismatch(req_id, manifest_statement, spec_first_paragraph),
    )
  }
}

///|
/// Verify the second paragraph immediately below the identity sentence matches
/// the exact fixed priority paragraph for `priority` (`Q03-05`, `Q03-06`).
pub fn verify_priority_paragraph(
  req_id : String,
  priority : RequirementPriority,
  spec_second_paragraph : String?,
) -> Result[Unit, SentenceError] {
  let expected = match generate_priority_paragraph(priority) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  match spec_second_paragraph {
    None => Err(InvalidPriorityParagraph(req_id, expected, "<missing>"))
    Some(observed) =>
      if @utf8.encode(expected) == @utf8.encode(observed) {
        Ok(())
      } else {
        Err(InvalidPriorityParagraph(req_id, expected, observed))
      }
  }
}

///|
fn split_first_and_trailing_paragraphs(rendered_body : String) -> (String, String) {
  let n = rendered_body.length()
  let mut i = 0
  while i + 1 < n {
    if rendered_body[i] == '\n' && rendered_body[i + 1] == '\n' {
      return (
        rendered_body[0:i].to_owned(),
        rendered_body[i + 2:].to_owned(),
      )
    }
    if i + 3 < n &&
      rendered_body[i] == '\r' &&
      rendered_body[i + 1] == '\n' &&
      rendered_body[i + 2] == '\r' &&
      rendered_body[i + 3] == '\n' {
      return (
        rendered_body[0:i].to_owned(),
        rendered_body[i + 4:].to_owned(),
      )
    }
    i = i + 1
  }
  (rendered_body, "")
}

///|
/// Split a rendered requirement body (`statement + "\n\n" + priority_paragraph`)
/// into its first paragraph (identity sentence) and optional trailing paragraphs.
pub fn extract_first_paragraph(rendered_body : String) -> String {
  split_first_and_trailing_paragraphs(rendered_body).0
}

///|
fn encode_priority_paragraph_bytes(priority : RequirementPriority) -> Bytes {
  match generate_priority_paragraph(priority) {
    Ok(p) => @utf8.encode(p)
    Err(_) => @utf8.encode(priority.label())
  }
}

///|
fn encode_runner_check_bytes(check : Array[String]) -> Bytes {
  @utf8.encode(check.join("\u{0000}"))
}

///|
fn encode_evidence_ceiling_bytes(ceiling : String?) -> Bytes {
  match ceiling {
    Some(c) => @utf8.encode(c)
    None => Bytes::make(0, b'\x00')
  }
}

///|
fn digest_from_projected_input(
  projected : FixedArray[Byte],
) -> EarsStatementDigest {
  let hex = @crypto.bytes_to_hex_string(@crypto.sha256(projected))
  { raw: EARS_DIGEST_PREFIX + hex }
}

///|
/// Single shared canonical digest-input projection from a full `RequirementRecord`
/// to the exact UTF-8 byte sequence (`drwatt:requirement-statement:v1\0<utf8(statement)>`)
/// that enters `sha256-ears-utf8-v1` (`Q03-07`, `Q03-10`).
///
/// Delegates directly to the dual-prelude `moon prove`-verified kernel
/// `@proofs.q03_project_digest_input_bytes`, passing the identity sentence together
/// with every excluded field (`priority`, `runner.check`, `runner.timeout`,
/// `runner.evidence_ceiling`).
///
/// Proved scope: projection independence over excluded fields (`priority`, `check`,
/// `timeout`, `evidence_ceiling`) and byte-projection injectivity on `statement`
/// UTF-8 bytes for fixed domain prefix. Does NOT claim a formal proof of SHA-256
/// cryptographic collision resistance.
pub fn project_record_digest_input(
  rec : RequirementRecord,
) -> FixedArray[Byte] {
  @proofs.q03_project_digest_input_bytes(
    @utf8.encode(EARS_DIGEST_DOMAIN),
    @utf8.encode(rec.statement),
    rec.priority.code(),
    encode_priority_paragraph_bytes(rec.priority),
    encode_runner_check_bytes(rec.runner.check),
    rec.runner.timeout,
    encode_evidence_ceiling_bytes(rec.runner.evidence_ceiling),
  )
}

///|
/// Compute `sha256-ears-utf8-v1` from rendered requirement text while strictly
/// excluding the trailing priority paragraph via the shared proved projection
/// `@proofs.q03_project_digest_input_bytes` (`Q03-07`).
pub fn compute_rendered_requirement_digest(
  rendered_body : String,
) -> Result[EarsStatementDigest, SentenceError] {
  let (first_para, trailing_para) = split_first_and_trailing_paragraphs(
    rendered_body,
  )
  if first_para.is_empty() {
    return Err(EmptyStatement)
  }
  let empty = Bytes::make(0, b'\x00')
  let projected = @proofs.q03_project_digest_input_bytes(
    @utf8.encode(EARS_DIGEST_DOMAIN),
    @utf8.encode(first_para),
    1,
    @utf8.encode(trailing_para),
    empty,
    0,
    empty,
  )
  Ok(digest_from_projected_input(projected))
}

///|
/// Compute requirement identity `(uid, sha256-ears-utf8-v1)` from a full
/// `RequirementRecord` by hashing the exact canonical byte output of the shared
/// proved projection `project_record_digest_input` (`Q03-07`, `Q03-10`).
///
/// Proved scope: excluded fields (`priority`, `check`, `timeout`, `evidence_ceiling`)
/// cannot alter the projected byte input passed to SHA-256; does NOT claim a formal
/// proof of SHA-256 collision resistance.
pub fn compute_record_identity(
  rec : RequirementRecord,
) -> (RequirementUid, EarsStatementDigest) {
  let projected = project_record_digest_input(rec)
  (rec.uid, digest_from_projected_input(projected))
}

///|
/// Compare whether two `RequirementRecord`s yield the identical `sha256-ears-utf8-v1`
/// digest through the shared proved projection
/// `@proofs.q03_digest_input_projection_independent` and `@proofs.q03_projected_bytes_equal`
/// (`Q03-07`, `Q03-10`).
///
/// Proved scope: projection independence over excluded fields (`priority`, `check`,
/// `timeout`, `evidence_ceiling`) and projection sensitivity to any byte change in
/// `statement`; does NOT claim a formal proof of SHA-256 collision resistance.
pub fn records_have_same_identity_digest(
  a : RequirementRecord,
  b : RequirementRecord,
) -> Bool {
  let same_projected_input = @proofs.q03_digest_input_projection_independent(
    @utf8.encode(EARS_DIGEST_DOMAIN),
    @utf8.encode(a.statement),
    a.priority.code(),
    encode_priority_paragraph_bytes(a.priority),
    encode_runner_check_bytes(a.runner.check),
    a.runner.timeout,
    encode_evidence_ceiling_bytes(a.runner.evidence_ceiling),
    @utf8.encode(b.statement),
    b.priority.code(),
    encode_priority_paragraph_bytes(b.priority),
    encode_runner_check_bytes(b.runner.check),
    b.runner.timeout,
    encode_evidence_ceiling_bytes(b.runner.evidence_ceiling),
  )
  let proj_a = project_record_digest_input(a)
  let proj_b = project_record_digest_input(b)
  let bytes_eq = @proofs.q03_projected_bytes_equal(proj_a, proj_b)
  let digests_eq = digest_from_projected_input(proj_a) ==
    digest_from_projected_input(proj_b)
  same_projected_input && bytes_eq && digests_eq
}

///|
/// Legacy overlong requirement record prior to splitting (`Q03-09`).
#derive(Debug, Eq)
pub(all) struct LegacyRequirement {
  id : String
  uid : RequirementUid
  statement : String
  statement_digest : EarsStatementDigest
  priority : RequirementPriority
}

///|
/// Immutable alias record mapping a retired overlong legacy `uid` to its
/// compliant replacement `uid`s without mutating the historical digest (`Q03-09`).
#derive(Debug, Eq)
pub(all) struct LegacyAliasRecord {
  legacy_uid : RequirementUid
  legacy_id : String
  legacy_statement_digest : EarsStatementDigest
  replacement_uids : Array[RequirementUid]
  reason : String
}

///|
/// Complete migration plan replacing an overlong legacy requirement (`> 500` chars)
/// with compliant replacement rows and an explicit alias record (`Q03-09`).
#derive(Debug, Eq)
pub(all) struct MigrationSplitPlan {
  legacy : LegacyRequirement
  replacements : Array[RequirementRecord]
  alias_record : LegacyAliasRecord
}

///|
/// Validate a legacy overlong requirement split & alias migration (`Q03-09`).
/// Delegates directly to proved kernel `@proofs.q03_legacy_migration_valid`.
/// Rejects:
/// - legacy rows that did not exceed 500 chars
/// - splits with fewer than 2 replacement rows
/// - any replacement row exceeding 500 chars (including its priority paragraph)
/// - reused legacy UID or duplicate replacement UIDs
/// - missing/incomplete alias mapping from the old UID
/// - silently mutated legacy statement digest
pub fn validate_legacy_migration(
  plan : MigrationSplitPlan,
) -> Result[Unit, SentenceError] {
  let legacy_prio = match generate_priority_paragraph(plan.legacy.priority) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let legacy_total_chars = unicode_char_count(
    plan.legacy.statement + "\n\n" + legacy_prio,
  )
  let actual_legacy_digest = compute_ears_statement_digest(plan.legacy.statement)
  let legacy_digest_preserved = plan.legacy.statement_digest ==
    actual_legacy_digest &&
    plan.alias_record.legacy_statement_digest == actual_legacy_digest

  let mut all_within_cap = true
  let mut all_fresh_distinct = true
  let seen_uids : Map[String, Bool] = Map([])
  seen_uids.set(plan.legacy.uid.to_string(), true)

  for rep in plan.replacements {
    let uid_s = rep.uid.to_string()
    if seen_uids.get(uid_s) is Some(true) {
      all_fresh_distinct = false
    } else {
      seen_uids.set(uid_s, true)
    }
    if compute_ears_statement_digest(rep.statement) != rep.statement_digest {
      return Err(
        StatementDigestMismatch(
          rep.id,
          rep.statement_digest.to_string(),
          compute_ears_statement_digest(rep.statement).to_string(),
        ),
      )
    }
    match render_requirement_body(rep.id, rep.statement, rep.priority) {
      Ok(_) => ()
      Err(_) => all_within_cap = false
    }
  }

  let alias_uid_matches = plan.alias_record.legacy_uid == plan.legacy.uid &&
    plan.alias_record.replacement_uids.length() == plan.replacements.length() &&
    !plan.alias_record.reason.is_empty()
  let mut alias_maps_all = alias_uid_matches
  if alias_maps_all {
    let rep_uid_set : Map[String, Bool] = Map([])
    for rep in plan.replacements {
      rep_uid_set.set(rep.uid.to_string(), true)
    }
    let alias_seen : Map[String, Bool] = Map([])
    for auid in plan.alias_record.replacement_uids {
      let s = auid.to_string()
      if rep_uid_set.get(s) is Some(true) && alias_seen.get(s) is None {
        alias_seen.set(s, true)
      } else {
        alias_maps_all = false
      }
    }
    if alias_seen.length() != plan.replacements.length() {
      alias_maps_all = false
    }
  }

  let valid = @proofs.q03_legacy_migration_valid(
    legacy_total_chars,
    plan.replacements.length(),
    all_within_cap,
    all_fresh_distinct,
    alias_maps_all,
    legacy_digest_preserved,
  )
  if valid {
    Ok(())
  } else {
    Err(
      InvalidLegacyMigration(
        "legacy migration rejected for " +
        plan.legacy.id +
        " (legacy_chars=" +
        legacy_total_chars.to_string() +
        ", replacements=" +
        plan.replacements.length().to_string() +
        ", within_cap=" +
        all_within_cap.to_string() +
        ", fresh_uids=" +
        all_fresh_distinct.to_string() +
        ", alias_ok=" +
        alias_maps_all.to_string() +
        ", legacy_digest_preserved=" +
        legacy_digest_preserved.to_string() +
        ")",
      ),
    )
  }
}

///|
/// Construct and validate a compliant legacy overlong split migration plan (`Q03-09`).
pub fn build_legacy_migration_plan(
  legacy : LegacyRequirement,
  replacements : Array[RequirementRecord],
  reason : String,
) -> Result[MigrationSplitPlan, SentenceError] {
  let rep_uids : Array[RequirementUid] = []
  for r in replacements {
    rep_uids.push(r.uid)
  }
  let alias_record : LegacyAliasRecord = {
    legacy_uid: legacy.uid,
    legacy_id: legacy.id,
    legacy_statement_digest: legacy.statement_digest,
    replacement_uids: rep_uids,
    reason,
  }
  let plan : MigrationSplitPlan = { legacy, replacements, alias_record }
  match validate_legacy_migration(plan) {
    Ok(_) => Ok(plan)
    Err(e) => Err(e)
  }
}

///|
/// Parsed Markdown ATX heading anchor (`Q03-12`).
#derive(Debug, Eq)
pub(all) struct MarkdownAnchor {
  level : Int
  heading : String
  slug : String
  line_no : Int
}

///|
fn split_lines_preserve_content(text : String) -> Array[String] {
  let lines : Array[String] = []
  let mut start = 0
  let n = text.length()
  for i = 0; i < n; i = i + 1 {
    if text[i] == '\n' {
      lines.push(text[start:i].to_owned())
      start = i + 1
    }
  }
  if start <= n {
    lines.push(text[start:n].to_owned())
  }
  lines
}

///|
fn trim_ascii_spaces_tabs(s : String) -> String {
  let mut a = 0
  let mut b = s.length()
  while a < b && (s[a] == ' ' || s[a] == '\t' || s[a] == '\r') {
    a = a + 1
  }
  while b > a && (s[b - 1] == ' ' || s[b - 1] == '\t' || s[b - 1] == '\r') {
    b = b - 1
  }
  s[a:b].to_owned()
}

///|
fn fence_delimiter(line : String) -> (Char, Int)? {
  let trimmed = trim_ascii_spaces_tabs(line)
  if trimmed.length() < 3 {
    return None
  }
  let c0 = trimmed[0].to_int().unsafe_to_char()
  if c0 != '`' && c0 != '~' {
    return None
  }
  let mut count = 0
  while count < trimmed.length() && trimmed[count].to_int().unsafe_to_char() == c0 {
    count = count + 1
  }
  if count >= 3 {
    Some((c0, count))
  } else {
    None
  }
}

///|
/// Extract every ATX heading outside fenced code blocks along with its exact
/// DrWatt slug (`Q03-12`).
pub fn extract_markdown_anchors(md : String) -> Array[MarkdownAnchor] {
  let lines = split_lines_preserve_content(md)
  let out : Array[MarkdownAnchor] = []
  let mut in_fence = false
  let mut fence_ch : Char = '`'
  let mut fence_len = 0
  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let raw = lines[idx]
    match fence_delimiter(raw) {
      Some((ch, len)) =>
        if !in_fence {
          in_fence = true
          fence_ch = ch
          fence_len = len
          continue
        } else if ch == fence_ch && len >= fence_len {
          let trimmed = trim_ascii_spaces_tabs(raw)
          if trimmed.length() == len {
            in_fence = false
            continue
          }
        }
      None => ()
    }
    if in_fence {
      continue
    }
    match strip_atx_heading(raw) {
      Some((level, heading)) =>
        out.push({
          level,
          heading,
          slug: compute_drwatt_slug(heading),
          line_no: idx + 1,
        })
      None => ()
    }
  }
  out
}

///|
/// Parsed requirement block extracted from `spec.md` (`Q03-04`..`Q03-13`).
#derive(Debug, Eq)
pub(all) struct ParsedSpecRequirement {
  id : String
  title : String
  heading : String
  slug : String
  section_header : String
  first_paragraph : String
  second_paragraph : String?
  rendered_body_text : String
  scenario_count : Int
  contains_rfc2119_upper : Bool
}

///|
fn parse_requirement_heading_id_title(heading : String) -> (String, String)? {
  if !heading.has_prefix("Requirement: ") {
    return None
  }
  let rest = heading[13:].to_owned()
  let mut sp = -1
  for i = 0; i < rest.length(); i = i + 1 {
    if rest[i] == ' ' {
      sp = i
      break
    }
  }
  if sp <= 0 || sp + 1 >= rest.length() {
    return None
  }
  Some((rest[0:sp].to_owned(), rest[sp + 1:].to_owned()))
}

///|
fn contains_upper_rfc2119_keyword(text : String) -> Bool {
  text.contains("MUST") || text.contains("SHALL")
}

///|
fn is_valid_delta_section_header(section : String) -> Bool {
  section == "ADDED Requirements" ||
  section == "MODIFIED Requirements" ||
  section == "REMOVED Requirements" ||
  section == "RENAMED Requirements"
}

///|
/// Parse all `### Requirement: <ID> <Title>` blocks in `spec.md`, preserving
/// exact raw bytes of the first paragraph and second (priority) paragraph.
pub fn parse_spec_markdown_requirements(
  md : String,
) -> Array[ParsedSpecRequirement] {
  let lines = split_lines_preserve_content(md)
  let out : Array[ParsedSpecRequirement] = []
  let mut in_fence = false
  let mut fence_ch : Char = '`'
  let mut fence_len = 0
  let mut current_section = ""

  let mut active = false
  let mut cur_id = ""
  let mut cur_title = ""
  let mut cur_heading = ""
  let mut cur_slug = ""
  let mut cur_section = ""
  let mut cur_scenarios = 0
  let mut in_scenarios = false
  let mut cur_paragraphs : Array[String] = []
  let mut cur_para_lines : Array[String] = []

  fn flush_para() -> Unit {
    if !cur_para_lines.is_empty() {
      cur_paragraphs.push(cur_para_lines.join("\n"))
      cur_para_lines = []
    }
  }

  fn flush_req() -> Unit {
    if !active {
      return
    }
    flush_para()
    let first_para = if cur_paragraphs.length() >= 1 {
      cur_paragraphs[0]
    } else {
      ""
    }
    let second_para = if cur_paragraphs.length() >= 2 {
      Some(cur_paragraphs[1])
    } else {
      None
    }
    let body_text = match second_para {
      Some(p2) => first_para + "\n\n" + p2
      None => first_para
    }
    let all_pre_scenario = cur_paragraphs.join("\n\n")
    out.push({
      id: cur_id,
      title: cur_title,
      heading: cur_heading,
      slug: cur_slug,
      section_header: cur_section,
      first_paragraph: first_para,
      second_paragraph: second_para,
      rendered_body_text: body_text,
      scenario_count: cur_scenarios,
      contains_rfc2119_upper: contains_upper_rfc2119_keyword(all_pre_scenario),
    })
    active = false
    cur_paragraphs = []
    cur_para_lines = []
    cur_scenarios = 0
    in_scenarios = false
  }

  for idx = 0; idx < lines.length(); idx = idx + 1 {
    let raw = lines[idx]
    match fence_delimiter(raw) {
      Some((ch, len)) =>
        if !in_fence {
          in_fence = true
          fence_ch = ch
          fence_len = len
          if active && !in_scenarios {
            cur_para_lines.push(raw)
          }
          continue
        } else if ch == fence_ch && len >= fence_len {
          let trimmed = trim_ascii_spaces_tabs(raw)
          if trimmed.length() == len {
            in_fence = false
            if active && !in_scenarios {
              cur_para_lines.push(raw)
            }
            continue
          }
        }
      None => ()
    }
    if in_fence {
      if active && !in_scenarios {
        cur_para_lines.push(raw)
      }
      continue
    }
    match strip_atx_heading(raw) {
      Some((level, heading)) => {
        if level == 2 {
          flush_req()
          current_section = heading
          continue
        } else if level == 3 {
          flush_req()
          match parse_requirement_heading_id_title(heading) {
            Some((rid, title)) => {
              active = true
              cur_id = rid
              cur_title = title
              cur_heading = heading
              cur_slug = compute_drwatt_slug(heading)
              cur_section = current_section
              cur_paragraphs = []
              cur_para_lines = []
              cur_scenarios = 0
              in_scenarios = false
            }
            None => ()
          }
          continue
        } else if level == 4 && active {
          flush_para()
          in_scenarios = true
          if heading.has_prefix("Scenario:") {
            cur_scenarios = cur_scenarios + 1
          }
          continue
        }
      }
      None => ()
    }
    if active && !in_scenarios {
      let trimmed = trim_ascii_spaces_tabs(raw)
      if trimmed.is_empty() {
        flush_para()
      } else {
        cur_para_lines.push(raw)
      }
    }
  }
  flush_req()
  out
}

///|
/// Target classification for validator toolchain lock pins (`Q03-15`).
#derive(Debug, Eq)
pub(all) enum ValidatorBinaryKind {
  CompiledEngineBinary
  WrapperOrLauncherScript
  UnknownTarget
}

///|
/// Toolchain lock entry pinning the validator engine binary by SHA-256 (`Q03-15`).
#derive(Debug, Eq)
pub(all) struct ValidatorPinEntry {
  tool_name : String
  target_path : String
  target_kind : ValidatorBinaryKind
  pinned_sha256 : String
  observed_engine_sha256 : String
  observed_is_script : Bool
}

///|
/// Return true if raw file bytes begin with a known native compiled executable
/// magic header (ELF `\x7fELF`, Mach-O 32/64/Fat, or Windows PE `MZ`).
pub fn is_compiled_binary_magic(bytes : Bytes) -> Bool {
  let n = bytes.length()
  if n >= 4 &&
    bytes[0] == b'\x7f' &&
    bytes[1] == b'E' &&
    bytes[2] == b'L' &&
    bytes[3] == b'F' {
    return true
  }
  if n >= 4 &&
    ((bytes[0] == b'\xfe' && bytes[1] == b'\xed' && bytes[2] == b'\xfa' &&
    (bytes[3] == b'\xce' || bytes[3] == b'\xcf')) ||
    ((bytes[0] == b'\xce' || bytes[0] == b'\xcf') &&
    bytes[1] == b'\xfa' &&
    bytes[2] == b'\xed' &&
    bytes[3] == b'\xfe') ||
    (bytes[0] == b'\xca' &&
    bytes[1] == b'\xfe' &&
    bytes[2] == b'\xba' &&
    bytes[3] == b'\xbe')) {
    return true
  }
  if n >= 2 && bytes[0] == b'M' && bytes[1] == b'Z' {
    return true
  }
  false
}

///|
/// Detect whether target file bytes represent a wrapper or launcher script
/// (e.g., `#!` shebang, shell/python/node wrapper) rather than a compiled engine binary (`Q03-15`).
pub fn detect_launcher_script_bytes(bytes : Bytes) -> Bool {
  let n = bytes.length()
  if n == 0 {
    return true
  }
  if n >= 2 && bytes[0] == b'#' && bytes[1] == b'!' {
    return true
  }
  if is_compiled_binary_magic(bytes) {
    return false
  }
  // Check for ASCII text launcher patterns (e.g. `exec `, `#!/`, `@echo`, `python`)
  let limit = if n < 128 { n } else { 128 }
  let mut all_printable_text = true
  for i = 0; i < limit; i = i + 1 {
    let b = bytes[i].to_int()
    let printable = (b >= 32 && b <= 126) || b == 9 || b == 10 || b == 13
    if !printable {
      all_printable_text = false
      break
    }
  }
  all_printable_text
}

///|
fn path_looks_like_script(path : String) -> Bool {
  let lower = path.to_lower()
  lower.has_suffix(".sh") ||
  lower.has_suffix(".bash") ||
  lower.has_suffix(".py") ||
  lower.has_suffix(".js") ||
  lower.has_suffix(".mjs") ||
  lower.has_suffix(".cjs") ||
  lower.has_suffix(".cmd") ||
  lower.has_suffix(".bat") ||
  lower.has_suffix(".ps1")
}

///|
/// Internal helper verifying the compiled validator engine binary pin directly
/// against actual engine bytes (`Q03-15`), returning the verified SHA-256 digest
/// computed over those exact bytes. Fails closed whenever `target_bytes` is
/// absent or empty, or represents a wrapper/launcher script.
fn verify_validator_binary_pin_digest(
  pin : ValidatorPinEntry,
  target_bytes : Bytes?,
) -> Result[String, SentenceError] {
  let (bytes_present, observed_sha, is_script, is_compiled, metadata_consistent) = match
    target_bytes {
    None => (false, "", false, false, false)
    Some(bytes) =>
      if bytes.length() == 0 {
        (false, "", true, false, false)
      } else {
        let computed = sha256_bytes_hex(bytes)
        let script = pin.observed_is_script ||
          pin.target_kind == WrapperOrLauncherScript ||
          detect_launcher_script_bytes(bytes) ||
          path_looks_like_script(pin.target_path)
        let names_ok = !pin.tool_name.trim().to_owned().is_empty() &&
          !pin.target_path.trim().to_owned().is_empty()
        let compiled = names_ok &&
          pin.target_kind == CompiledEngineBinary &&
          is_compiled_binary_magic(bytes) &&
          !script
        let meta_ok = pin.observed_engine_sha256.is_empty() ||
          pin.observed_engine_sha256 == computed
        (true, computed, script, compiled, meta_ok)
      }
  }
  let pinned_valid = is_valid_sha256_hex(pin.pinned_sha256)
  let observed_valid = is_valid_sha256_hex(observed_sha)
  let digests_eq = pinned_valid &&
    observed_valid &&
    pin.pinned_sha256 == observed_sha &&
    metadata_consistent
  let ok = @proofs.q03_validator_binary_pin_valid(
    bytes_present,
    is_compiled,
    is_script,
    pinned_valid,
    observed_valid,
    digests_eq,
  )
  if ok {
    Ok(observed_sha)
  } else {
    Err(
      ValidatorBinaryPinRejected(
        "validator pin '" +
        pin.tool_name +
        "' (" +
        pin.target_path +
        ") rejected: bytes_present=" +
        bytes_present.to_string() +
        ", compiled=" +
        is_compiled.to_string() +
        ", is_script=" +
        is_script.to_string() +
        ", digests_equal=" +
        digests_eq.to_string(),
      ),
    )
  }
}

///|
/// Verify that the toolchain lock pins the compiled validator engine binary by
/// its exact SHA-256 digest computed over actual engine bytes rather than a
/// wrapper or launcher script (`Q03-15`).
/// Fails closed if `target_bytes` is `None` or empty.
/// Delegates directly to proved kernel `@proofs.q03_validator_binary_pin_valid`.
pub fn verify_validator_binary_pin(
  pin : ValidatorPinEntry,
  target_bytes? : Bytes? = None,
) -> Result[Unit, SentenceError] {
  match verify_validator_binary_pin_digest(pin, target_bytes) {
    Ok(_) => Ok(())
    Err(e) => Err(e)
  }
}

///|
/// Schema identifier for canonical serialized validator Receipts (`Q03-14`, `Q03-15`).
pub const VALIDATOR_RECEIPT_SCHEMA : String = "silverfire-validator-receipt/1"

///|
/// Canonical decoded payload of a validator Receipt (`Q03-14`, `Q03-15`).
/// Authoritative source of validator identity (`validator_name`,
/// `validator_binary_sha256`), execution tree OID (`tree`), vetting status
/// (`vetted`), 10-word EvidenceVerdict (`result`), and Python fallback flag.
#derive(Debug, Eq)
pub(all) struct ValidatorReceiptPayload {
  schema : String
  validator_name : String
  validator_binary_sha256 : String
  tree : String
  vetted : Bool
  result : String
  fallback_python_requested : Bool
}

///|
/// Cryptographically SHA-256-verified and strictly decoded validator Receipt
/// (`Q03-14`, `Q03-15`). Opaque outside this package: constructible ONLY via
/// `verify_validator_receipt_bytes`.
#derive(Debug, Eq)
pub struct VerifiedValidatorReceipt {
  priv payload : ValidatorReceiptPayload
  priv receipt_sha256 : String
}

///|
pub fn VerifiedValidatorReceipt::payload(
  self : VerifiedValidatorReceipt,
) -> ValidatorReceiptPayload {
  self.payload
}

///|
pub fn VerifiedValidatorReceipt::receipt_sha256(
  self : VerifiedValidatorReceipt,
) -> String {
  self.receipt_sha256
}

///|
pub fn VerifiedValidatorReceipt::validator_name(
  self : VerifiedValidatorReceipt,
) -> String {
  self.payload.validator_name
}

///|
pub fn VerifiedValidatorReceipt::validator_binary_sha256(
  self : VerifiedValidatorReceipt,
) -> String {
  self.payload.validator_binary_sha256
}

///|
pub fn VerifiedValidatorReceipt::tree(self : VerifiedValidatorReceipt) -> String {
  self.payload.tree
}

///|
pub fn VerifiedValidatorReceipt::vetted(self : VerifiedValidatorReceipt) -> Bool {
  self.payload.vetted
}

///|
pub fn VerifiedValidatorReceipt::result(
  self : VerifiedValidatorReceipt,
) -> String {
  self.payload.result
}

///|
pub fn VerifiedValidatorReceipt::fallback_python_requested(
  self : VerifiedValidatorReceipt,
) -> Bool {
  self.payload.fallback_python_requested
}

///|
/// Encode a `ValidatorReceiptPayload` into deterministic canonical JSON (`Q03-14`).
pub fn encode_validator_receipt_json(
  payload : ValidatorReceiptPayload,
) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"schema\":")
  write_json_escaped(buf, payload.schema)
  buf.write_string(",\"validator_name\":")
  write_json_escaped(buf, payload.validator_name)
  buf.write_string(",\"validator_binary_sha256\":")
  write_json_escaped(buf, payload.validator_binary_sha256)
  buf.write_string(",\"tree\":")
  write_json_escaped(buf, payload.tree)
  buf.write_string(",\"vetted\":")
  buf.write_string(if payload.vetted { "true" } else { "false" })
  buf.write_string(",\"result\":")
  write_json_escaped(buf, payload.result)
  buf.write_string(",\"fallback_python_requested\":")
  buf.write_string(
    if payload.fallback_python_requested { "true" } else { "false" },
  )
  buf.write_string("}\n")
  buf.to_string()
}

///|
/// Encode a `ValidatorReceiptPayload` into canonical UTF-8 bytes (`Q03-14`).
pub fn encode_validator_receipt_bytes(
  payload : ValidatorReceiptPayload,
) -> Bytes {
  @utf8.encode(encode_validator_receipt_json(payload))
}

///|
/// Compute the canonical SHA-256 hex digest over raw validator Receipt bytes.
pub fn compute_validator_receipt_sha256(receipt_bytes : Bytes) -> String {
  sha256_bytes_hex(receipt_bytes)
}

///|
fn j_receipt_req_str(
  m : Map[String, Json],
  key : String,
) -> Result[String, SentenceError] {
  match m.get(key) {
    Some(String(s)) =>
      if s.trim().to_owned().is_empty() {
        Err(ValidatorReceiptRejected("empty string field '" + key + "'"))
      } else {
        Ok(s)
      }
    _ => Err(ValidatorReceiptRejected("missing string field '" + key + "'"))
  }
}

///|
fn j_receipt_req_bool(
  m : Map[String, Json],
  key : String,
) -> Result[Bool, SentenceError] {
  match m.get(key) {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err(ValidatorReceiptRejected("missing boolean field '" + key + "'"))
  }
}

///|
/// Verify raw validator Receipt bytes against `expected_receipt_sha256` BEFORE
/// decoding any payload field, then strictly decode and validate schema,
/// validator name, compiled engine binary SHA-256, Git tree OID, vetting flag,
/// and 10-word EvidenceVerdict (`Q03-14`, `Q03-15`).
pub fn verify_validator_receipt_bytes(
  receipt_bytes : Bytes,
  expected_receipt_sha256 : String,
) -> Result[VerifiedValidatorReceipt, SentenceError] {
  if receipt_bytes.length() == 0 {
    return Err(ValidatorReceiptRejected("validator receipt bytes are empty"))
  }
  if !is_valid_sha256_hex(expected_receipt_sha256) {
    return Err(
      ValidatorReceiptRejected(
        "invalid expected validator receipt sha256 '" +
        expected_receipt_sha256 +
        "'",
      ),
    )
  }
  // Verify cryptographic digest over raw bytes BEFORE interpreting any field.
  let actual_sha = sha256_bytes_hex(receipt_bytes)
  if actual_sha != expected_receipt_sha256 {
    return Err(
      ValidatorReceiptRejected(
        "validator receipt sha256 mismatch: expected='" +
        expected_receipt_sha256 +
        "' actual='" +
        actual_sha +
        "'",
      ),
    )
  }
  let raw_json = @utf8.decode(receipt_bytes) catch {
    _ =>
      return Err(
        ValidatorReceiptRejected("validator receipt bytes are not valid UTF-8"),
      )
  }
  let parsed = @json.parse(raw_json, reject_duplicate_keys=true) catch {
    err =>
      return Err(
        ValidatorReceiptRejected(
          "validator receipt JSON parse error: " + err.to_string(),
        ),
      )
  }
  let root = match parsed {
    Object(m) => m
    _ =>
      return Err(
        ValidatorReceiptRejected("validator receipt root must be a JSON object"),
      )
  }
  // Reject unknown keys to prevent shadowed or unexpected receipt fields.
  let mut bad_key : String? = None
  root.each(fn(k, _v) {
    let allowed_key = k == "schema" ||
      k == "validator_name" ||
      k == "validator_binary_sha256" ||
      k == "tree" ||
      k == "vetted" ||
      k == "result" ||
      k == "fallback_python_requested"
    if !allowed_key && bad_key is None {
      bad_key = Some(k)
    }
  })
  match bad_key {
    Some(k) =>
      return Err(
        ValidatorReceiptRejected("unexpected validator receipt field '" + k + "'"),
      )
    None => ()
  }
  let schema = match j_receipt_req_str(root, "schema") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if schema != VALIDATOR_RECEIPT_SCHEMA {
    return Err(
      ValidatorReceiptRejected(
        "unexpected validator receipt schema '" +
        schema +
        "', expected '" +
        VALIDATOR_RECEIPT_SCHEMA +
        "'",
      ),
    )
  }
  let validator_name = match j_receipt_req_str(root, "validator_name") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let validator_binary_sha256 = match
    j_receipt_req_str(root, "validator_binary_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !is_valid_sha256_hex(validator_binary_sha256) {
    return Err(
      ValidatorReceiptRejected(
        "invalid validator_binary_sha256 in receipt: '" +
        validator_binary_sha256 +
        "'",
      ),
    )
  }
  let tree = match j_receipt_req_str(root, "tree") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !is_valid_git_oid_hex(tree) {
    return Err(
      ValidatorReceiptRejected("invalid tree OID in receipt: '" + tree + "'"),
    )
  }
  let vetted = match j_receipt_req_bool(root, "vetted") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let result = match j_receipt_req_str(root, "result") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Enforce strictly closed 10-word EvidenceVerdict vocabulary on receipt payload.
  if q03_verdict_to_code(result) < 0 {
    return Err(
      ValidatorReceiptRejected(
        "invalid validator receipt result outside 10-word EvidenceVerdict set: '" +
        result +
        "'",
      ),
    )
  }
  let fallback_python_requested = match
    j_receipt_req_bool(root, "fallback_python_requested") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    payload: {
      schema,
      validator_name,
      validator_binary_sha256,
      tree,
      vetted,
      result,
      fallback_python_requested,
    },
    receipt_sha256: actual_sha,
  })
}

///|
/// Status summary of the pinned validator's Receipt (`Q03-14`, `Q03-15`,
/// honoring owner-open `T-OWN-04`).
/// Never trusted on its own: `evaluate_spec_gate` verifies raw receipt bytes
/// via `verify_validator_receipt_bytes`, derives authoritative verdict/vetting/
/// identity/tree from the decoded receipt, binds `tree` to the gate context's
/// independent `SpecGateInput.active_tree_sha`, and rejects any discrepancy.
#derive(Debug, Eq)
pub(all) struct ValidatorReceiptStatus {
  validator_name : String
  validator_binary_sha256 : String
  vetted : Bool
  receipt_present : Bool
  verdict : String
  receipt_tree_sha : String
  active_tree_sha : String
  fallback_python_requested : Bool
}

///|
/// Construct a `ValidatorReceiptStatus` directly from a SHA-256-verified
/// decoded `VerifiedValidatorReceipt`.
pub fn ValidatorReceiptStatus::from_verified_receipt(
  verified : VerifiedValidatorReceipt,
) -> ValidatorReceiptStatus {
  {
    validator_name: verified.validator_name(),
    validator_binary_sha256: verified.validator_binary_sha256(),
    vetted: verified.vetted(),
    receipt_present: true,
    verdict: verified.result(),
    receipt_tree_sha: verified.tree(),
    active_tree_sha: verified.tree(),
    fallback_python_requested: verified.fallback_python_requested(),
  }
}

///|
/// Result of strict OpenSpec validation (`Q03-13`).
#derive(Debug, Eq)
pub(all) struct OpenSpecStrictResult {
  exit_code : Int
  defect_count : Int
  checked_requirement_count : Int
}

///|
/// Input bundle evaluated by the fail-closed Q03 Spec Gate (`Q03-11`..`Q03-15`).
/// `active_tree_sha` is the independent current repository tree OID supplied
/// by the gate context (never taken solely from `ValidatorReceiptStatus`).
/// `validator_receipt_bytes` and `validator_receipt_sha256` carry the raw
/// validator Receipt JSON bytes and expected SHA-256 digest verified before
/// decoding any validator verdict or engine identity.
#derive(Debug, Eq)
pub(all) struct SpecGateInput {
  active_tree_sha : String
  manifest_records : Array[RequirementRecord]
  markdown_files : Map[String, String]
  openspec_strict : OpenSpecStrictResult
  validator_receipt : ValidatorReceiptStatus?
  validator_receipt_bytes : Bytes?
  validator_receipt_sha256 : String?
  validator_pin : ValidatorPinEntry
  validator_binary_bytes : Bytes?
  enforce_priority_paragraphs : Bool
  enforce_500_char_cap : Bool
  enforce_strict_markdown_structure : Bool
}

///|
/// Individual defect raised by `evaluate_spec_gate`.
#derive(Debug, Eq)
pub(all) struct SpecGateFinding {
  code : String
  requirement_id : String
  message : String
}

///|
/// Fail-closed Spec Gate report using strictly the 10-word verdict vocabulary
/// (`"passed"` or `"failed"`).
#derive(Debug, Eq)
pub(all) struct SpecGateReport {
  verdict : String
  passed : Bool
  checked_requirements : Int
  findings : Array[SpecGateFinding]
}

///|
fn split_spec_anchor(specification : String) -> (String, String)? {
  let mut hash_pos = -1
  for i = 0; i < specification.length(); i = i + 1 {
    if specification[i] == '#' {
      hash_pos = i
      break
    }
  }
  if hash_pos <= 0 || hash_pos + 1 >= specification.length() {
    return None
  }
  let path = specification[0:hash_pos].to_owned()
  let frag = specification[hash_pos + 1:].to_owned()
  if !path.has_suffix(".md") || frag.is_empty() {
    return None
  }
  Some((path, frag))
}

///|
/// Evaluate the complete fail-closed Q03 Spec Gate across:
/// - `Q03-11` / `Q03-04`: byte-exact first paragraph sync & digest integrity
/// - `Q03-12`: exact DrWatt anchor resolution across target Markdown files
/// - `Q03-05` / `Q03-06`: exact trailing priority paragraph
/// - `Q03-08`: strict 500-character cap without waiver
/// - `Q03-13`: strict OpenSpec validation exit status & Markdown structure
/// - `Q03-14`: fail-closed pinned validator Receipt check (no Python fallback, honoring `T-OWN-04`)
/// - `Q03-15`: compiled validator engine binary SHA-256 pin verification
///
/// Final verdict is gated through proved kernel `@proofs.q03_spec_gate_passes`.
pub fn evaluate_spec_gate(input : SpecGateInput) -> SpecGateReport {
  let findings : Array[SpecGateFinding] = []
  let mut drift_count = 0
  let mut anchor_fail_count = 0
  let mut priority_fail_count = 0
  let mut overlong_count = 0
  let mut structure_defect_count = 0

  // Pre-parse every supplied Markdown file once
  let anchors_by_file : Map[String, Map[String, Int]] = Map([])
  let reqs_by_file_and_slug : Map[String, Map[String, ParsedSpecRequirement]] = Map([])
  input.markdown_files.each(fn(path, md) {
    let counts : Map[String, Int] = Map([])
    for a in extract_markdown_anchors(md) {
      let prev = match counts.get(a.slug) {
        Some(n) => n
        None => 0
      }
      counts.set(a.slug, prev + 1)
    }
    anchors_by_file.set(path, counts)

    let by_slug : Map[String, ParsedSpecRequirement] = Map([])
    for r in parse_spec_markdown_requirements(md) {
      by_slug.set(r.slug, r)
    }
    reqs_by_file_and_slug.set(path, by_slug)
  })

  if input.manifest_records.is_empty() {
    findings.push({
      code: "Q03-13-EMPTY-MANIFEST",
      requirement_id: "<manifest>",
      message: "manifest contains zero requirements",
    })
  }

  let seen_ids : Map[String, Bool] = Map([])
  let seen_uids : Map[String, Bool] = Map([])

  for rec in input.manifest_records {
    if seen_ids.get(rec.id) is Some(true) {
      drift_count = drift_count + 1
      findings.push({
        code: "Q03-11-DUPLICATE-ID",
        requirement_id: rec.id,
        message: "duplicate requirement id '" + rec.id + "' in manifest",
      })
    } else {
      seen_ids.set(rec.id, true)
    }
    let uid_key = rec.uid.to_string()
    if seen_uids.get(uid_key) is Some(true) {
      drift_count = drift_count + 1
      findings.push({
        code: "Q03-11-DUPLICATE-UID",
        requirement_id: rec.id,
        message: "duplicate requirement uid '" + uid_key + "' in manifest",
      })
    } else {
      seen_uids.set(uid_key, true)
    }

    // Verify manifest statement digest consistency
    let computed_digest = compute_ears_statement_digest(rec.statement)
    if computed_digest != rec.statement_digest {
      drift_count = drift_count + 1
      findings.push({
        code: "Q03-11-DIGEST-DRIFT",
        requirement_id: rec.id,
        message: "manifest statement_digest mismatch: stored=" +
        rec.statement_digest.to_string() +
        " computed=" +
        computed_digest.to_string(),
      })
    }

    // Q03-12: Resolve specification anchor `<path>.md#<fragment>`
    match split_spec_anchor(rec.specification) {
      None => {
        anchor_fail_count = anchor_fail_count + 1
        findings.push({
          code: "Q03-12-UNRESOLVED-ANCHOR",
          requirement_id: rec.id,
          message: "malformed specification anchor: " + rec.specification,
        })
      }
      Some((path, frag)) =>
        match anchors_by_file.get(path) {
          None => {
            anchor_fail_count = anchor_fail_count + 1
            findings.push({
              code: "Q03-12-UNRESOLVED-ANCHOR",
              requirement_id: rec.id,
              message: "target Markdown file not found: " + path,
            })
          }
          Some(counts) => {
            let hit_count = match counts.get(frag) {
              Some(n) => n
              None => 0
            }
            if hit_count == 0 {
              anchor_fail_count = anchor_fail_count + 1
              findings.push({
                code: "Q03-12-UNRESOLVED-ANCHOR",
                requirement_id: rec.id,
                message: "anchor '#" +
                frag +
                "' does not resolve in '" +
                path +
                "'",
              })
            } else if hit_count > 1 {
              anchor_fail_count = anchor_fail_count + 1
              findings.push({
                code: "Q03-12-AMBIGUOUS-ANCHOR",
                requirement_id: rec.id,
                message: "anchor '#" +
                frag +
                "' resolves to " +
                hit_count.to_string() +
                " headings in '" +
                path +
                "'",
              })
            } else {
              // Anchor uniquely resolved; inspect requirement block in spec.md
              let parsed_opt = match reqs_by_file_and_slug.get(path) {
                Some(m) => m.get(frag)
                None => None
              }
              match parsed_opt {
                None => {
                  drift_count = drift_count + 1
                  findings.push({
                    code: "Q03-11-STATEMENT-DRIFT",
                    requirement_id: rec.id,
                    message: "resolved heading '#" +
                    frag +
                    "' is not a '### Requirement: <ID> <Title>' block",
                  })
                }
                Some(parsed) => {
                  // Q03-04 / Q03-11: Byte-exact first paragraph check
                  match
                    verify_exact_sentence_copy(
                      rec.id,
                      rec.statement,
                      parsed.first_paragraph,
                    ) {
                    Ok(_) => ()
                    Err(e) => {
                      drift_count = drift_count + 1
                      findings.push({
                        code: "Q03-11-STATEMENT-DRIFT",
                        requirement_id: rec.id,
                        message: e.to_string(),
                      })
                    }
                  }
                  // Q03-05 / Q03-06: Priority paragraph check
                  if input.enforce_priority_paragraphs {
                    match
                      verify_priority_paragraph(
                        rec.id,
                        rec.priority,
                        parsed.second_paragraph,
                      ) {
                      Ok(_) => ()
                      Err(e) => {
                        priority_fail_count = priority_fail_count + 1
                        findings.push({
                          code: "Q03-05-06-PRIORITY-PARAGRAPH",
                          requirement_id: rec.id,
                          message: e.to_string(),
                        })
                      }
                    }
                  }
                  // Q03-08: 500-char cap check (no waiver)
                  if input.enforce_500_char_cap {
                    let chars = unicode_char_count(parsed.rendered_body_text)
                    if !@proofs.q03_new_requirement_length_ok(chars, false) {
                      overlong_count = overlong_count + 1
                      findings.push({
                        code: "Q03-08-OVERLONG-REQUIREMENT",
                        requirement_id: rec.id,
                        message: "rendered requirement text length " +
                        chars.to_string() +
                        " exceeds 500-char cap",
                      })
                    }
                  }
                  // Q03-13: Strict OpenSpec Markdown structure checks
                  if input.enforce_strict_markdown_structure {
                    if !is_valid_delta_section_header(parsed.section_header) {
                      structure_defect_count = structure_defect_count + 1
                      findings.push({
                        code: "Q03-13-OPENSPEC-STRUCTURE",
                        requirement_id: rec.id,
                        message: "requirement outside valid delta section (found '" +
                        parsed.section_header +
                        "')",
                      })
                    }
                    if parsed.scenario_count <= 0 {
                      structure_defect_count = structure_defect_count + 1
                      findings.push({
                        code: "Q03-13-OPENSPEC-STRUCTURE",
                        requirement_id: rec.id,
                        message: "requirement has zero '#### Scenario:' blocks",
                      })
                    }
                    if !parsed.contains_rfc2119_upper {
                      structure_defect_count = structure_defect_count + 1
                      findings.push({
                        code: "Q03-13-OPENSPEC-STRUCTURE",
                        requirement_id: rec.id,
                        message: "requirement lacks uppercase RFC 2119 keyword (MUST/SHALL)",
                      })
                    }
                  }
                }
              }
            }
          }
        }
    }
  }

  // Q03-13: Strict OpenSpec validator exit status
  let total_openspec_defects = input.openspec_strict.defect_count +
    structure_defect_count
  if input.openspec_strict.exit_code != 0 ||
    input.openspec_strict.defect_count != 0 ||
    input.openspec_strict.checked_requirement_count <= 0 {
    findings.push({
      code: "Q03-13-STRICT-OPENSPEC",
      requirement_id: "<openspec>",
      message: "strict OpenSpec failed (exit_code=" +
      input.openspec_strict.exit_code.to_string() +
      ", defects=" +
      input.openspec_strict.defect_count.to_string() +
      ", checked=" +
      input.openspec_strict.checked_requirement_count.to_string() +
      ")",
    })
  }

  // Q03-15: Validator engine binary SHA-256 pin verified over actual engine bytes
  let binary_bytes_present = match input.validator_binary_bytes {
    Some(b) => b.length() > 0
    None => false
  }
  let (pin_ok, verified_engine_sha_opt) = match
    verify_validator_binary_pin_digest(
      input.validator_pin,
      input.validator_binary_bytes,
    ) {
    Ok(verified_sha) => (true, Some(verified_sha))
    Err(e) => {
      findings.push({
        code: "Q03-15-VALIDATOR-BINARY-PIN",
        requirement_id: "<toolchain.lock>",
        message: e.to_string(),
      })
      (false, None)
    }
  }

  // Q03-14 + Q03-15: Independent gate-context active tree + SHA-256-verified
  // decoded validator Receipt bound to EXACT pinned engine name, EXACT verified
  // compiled engine binary SHA-256, and EXACT gate-context `active_tree_sha`
  // (fail-closed, honoring owner-open T-OWN-04).
  let gate_tree_valid = is_valid_git_oid_hex(input.active_tree_sha)
  if !gate_tree_valid {
    findings.push({
      code: "Q03-14-VALIDATOR-FAIL-CLOSED",
      requirement_id: "<validator>",
      message: "gate context active_tree_sha '" +
      input.active_tree_sha +
      "' is missing or not a valid Git OID",
    })
  }

  let (
    val_receipt_bytes_verified,
    val_status_matches_receipt,
    val_vetted,
    val_present,
    val_verdict_code,
    val_tree_current,
    val_py_fallback,
    val_name_matches,
    val_digest_matches,
  ) = match
    (
      input.validator_receipt,
      input.validator_receipt_bytes,
      input.validator_receipt_sha256,
    ) {
    (None, _, _) | (_, None, _) | (_, _, None) => {
      findings.push({
        code: "Q03-14-VALIDATOR-FAIL-CLOSED",
        requirement_id: "<validator>",
        message: "missing verified pinned validator Receipt bytes or digest (fail-closed; T-OWN-04 open)",
      })
      (false, false, false, false, -1, false, false, false, false)
    }
    (Some(vr_status), Some(raw_receipt_bytes), Some(expected_receipt_sha)) =>
      match verify_validator_receipt_bytes(raw_receipt_bytes, expected_receipt_sha) {
        Err(e) => {
          findings.push({
            code: "Q03-14-VALIDATOR-FAIL-CLOSED",
            requirement_id: "<validator>",
            message: "validator Receipt verification failed: " + e.to_string(),
          })
          (false, false, false, false, -1, false, false, false, false)
        }
        Ok(verified) => {
          // Authoritative verdict, vetting, identity, and tree come STRICTLY
          // from the SHA-256-verified decoded receipt bytes.
          let decoded_name = verified.validator_name()
          let decoded_bin_sha = verified.validator_binary_sha256()
          let decoded_tree = verified.tree()
          let decoded_vetted = verified.vetted()
          let decoded_result = verified.result()
          let decoded_py_fallback = verified.fallback_python_requested()
          let vc = q03_verdict_to_code(decoded_result)
          let py_fallback = decoded_py_fallback ||
            vr_status.fallback_python_requested
          let tree_ok = gate_tree_valid &&
            is_valid_git_oid_hex(decoded_tree) &&
            decoded_tree == input.active_tree_sha
          let name_ok = !input.validator_pin.tool_name.trim().to_owned().is_empty() &&
            decoded_name == input.validator_pin.tool_name
          let digest_ok = match verified_engine_sha_opt {
            Some(verified_sha) =>
              is_valid_sha256_hex(decoded_bin_sha) &&
              decoded_bin_sha == verified_sha &&
              decoded_bin_sha == input.validator_pin.pinned_sha256
            None => false
          }
          let status_ok = vr_status.receipt_present &&
            vr_status.validator_name == decoded_name &&
            vr_status.validator_binary_sha256 == decoded_bin_sha &&
            vr_status.vetted == decoded_vetted &&
            vr_status.verdict == decoded_result &&
            vr_status.receipt_tree_sha == decoded_tree &&
            vr_status.active_tree_sha == input.active_tree_sha &&
            vr_status.fallback_python_requested == decoded_py_fallback
          if !decoded_vetted ||
            !vr_status.receipt_present ||
            !(vc == 0 || vc == 1) ||
            !tree_ok ||
            py_fallback {
            findings.push({
              code: "Q03-14-VALIDATOR-FAIL-CLOSED",
              requirement_id: "<validator>",
              message: "pinned validator '" +
              decoded_name +
              "' failed closed (vetted=" +
              decoded_vetted.to_string() +
              ", receipt_present=" +
              vr_status.receipt_present.to_string() +
              ", result=" +
              decoded_result +
              ", receipt_tree=" +
              decoded_tree +
              ", gate_active_tree=" +
              input.active_tree_sha +
              ", tree_current=" +
              tree_ok.to_string() +
              ", python_fallback=" +
              py_fallback.to_string() +
              ")",
            })
          }
          if !status_ok {
            findings.push({
              code: "Q03-14-VALIDATOR-RECEIPT-MISMATCH",
              requirement_id: "<validator>",
              message: "caller ValidatorReceiptStatus contradicts verified decoded receipt or gate active tree (status_name='" +
              vr_status.validator_name +
              "', receipt_name='" +
              decoded_name +
              "', status_verdict='" +
              vr_status.verdict +
              "', receipt_result='" +
              decoded_result +
              "', status_tree='" +
              vr_status.receipt_tree_sha +
              "', status_active_tree='" +
              vr_status.active_tree_sha +
              "', receipt_tree='" +
              decoded_tree +
              "', gate_active_tree='" +
              input.active_tree_sha +
              "')",
            })
          }
          if !name_ok || !digest_ok {
            findings.push({
              code: "Q03-14-VALIDATOR-IDENTITY-MISMATCH",
              requirement_id: "<validator>",
              message: "verified validator Receipt identity does not match pinned engine (receipt_name='" +
              decoded_name +
              "', pinned_name='" +
              input.validator_pin.tool_name +
              "', receipt_binary_sha256='" +
              decoded_bin_sha +
              "', pinned_sha256='" +
              input.validator_pin.pinned_sha256 +
              "', name_matches=" +
              name_ok.to_string() +
              ", digest_matches=" +
              digest_ok.to_string() +
              ")",
            })
          }
          (
            true,
            status_ok,
            decoded_vetted,
            vr_status.receipt_present,
            vc,
            tree_ok,
            py_fallback,
            name_ok,
            digest_ok,
          )
        }
      }
  }

  let val_identity_bound = @proofs.q03_validator_receipt_bound_to_pin(
    val_receipt_bytes_verified,
    val_status_matches_receipt,
    val_vetted,
    val_present,
    val_verdict_code,
    val_tree_current,
    val_py_fallback,
    binary_bytes_present,
    pin_ok,
    val_name_matches,
    val_digest_matches,
  )

  let gate_ok = @proofs.q03_spec_gate_passes(
    !input.manifest_records.is_empty(),
    drift_count,
    anchor_fail_count,
    priority_fail_count,
    overlong_count,
    input.openspec_strict.exit_code,
    total_openspec_defects,
    input.openspec_strict.checked_requirement_count,
    val_vetted,
    val_present,
    val_verdict_code,
    val_tree_current,
    val_py_fallback,
    pin_ok,
    val_identity_bound,
  ) &&
  findings.is_empty()

  {
    verdict: if gate_ok { "passed" } else { "failed" },
    passed: gate_ok,
    checked_requirements: input.manifest_records.length(),
    findings,
  }
}
