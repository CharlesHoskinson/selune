///|
/// Knowledge Graph & Typed Domain Ontology SQLite Projection,
/// Closed-World Ontology Validation, Acyclic Taxonomy Verification,
/// Label Sanitation & Tier 3 Authority Isolation, and Incremental Ordered Delta Sync
/// (`SRC-038`, `SRC-039`, `SRC-042`, `SRC-043`).

///|
pub const KG_SCHEMA_VERSION : Int = 1

///|
pub const KG_MAX_LABEL_LEN : Int = 256

///|
pub const KG_DEFAULT_VALIDATION_BUDGET : Int = 200_000

///|
/// Explicit untyped advisory relation class permitted under closed-world
/// ontology validation when an edge is intentionally outside typed relations.
pub const KG_ADVISORY_LINK_REL : String = "AdvisoryLink"

///|
fn kg_is_builtin_or_advisory_relation(rel : String) -> Bool {
  rel == "subClassOf" || rel == "partOf" || rel == KG_ADVISORY_LINK_REL
}

///|
#derive(Eq, Debug)
pub(all) enum KgStorageMode {
  SsdAuthoritative
  RamTmpfs
}

///|
#derive(Eq, Debug)
pub(all) struct KgMeta {
  workspace_id : String
  generation : Int64
  graph_digest : String
  ontology_version : Int64
  ranking_profile : String
}

///|
#derive(Eq, Debug)
pub(all) struct SanitizedLabel {
  label : String
  trust_class : TrustClass
  quarantined : Bool
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct KgNodeInput {
  node_id : String
  kind : String
  label : String
  community_id : String?
  god_rank : Double?
  source_id : String
  source_rev : String
  trust_class : TrustClass
}

///|
#derive(Eq, Debug)
pub(all) struct KgEdgeInput {
  src_id : String
  rel : String
  dst_id : String
  source_id : String
  source_rev : String
  trust_class : TrustClass
}

///|
#derive(Eq, Debug)
pub(all) struct OntClassInput {
  class_id : String
  parent_class_id : String?
  extra_parents : Array[String]
  rank_cert : Int64?
}

///|
#derive(Eq, Debug)
pub(all) struct OntDisjointInput {
  class_a : String
  class_b : String
}

///|
#derive(Eq, Debug)
pub(all) struct OntRelationInput {
  rel_name : String
  domain_class : String
  range_class : String
  min_card : Int
  max_card : Int
}

///|
#derive(Eq, Debug)
pub(all) struct OntPropertyInput {
  class_id : String
  prop_name : String
  value_type : String
  min_card : Int
  max_card : Int
}

///|
#derive(Eq, Debug)
pub(all) struct OntEntityTypeInput {
  entity_id : String
  class_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct OntEntityPropInput {
  entity_id : String
  prop_name : String
  prop_value : String
  value_type : String
}

///|
#derive(Eq, Debug)
pub(all) struct KgSnapshotImport {
  workspace_id : String
  schema_version : Int
  expected_source_digest : String?
  ontology_version : Int64
  ranking_profile : String
  nodes : Array[KgNodeInput]
  edges : Array[KgEdgeInput]
  classes : Array[OntClassInput]
  disjoint : Array[OntDisjointInput]
  relations : Array[OntRelationInput]
  properties : Array[OntPropertyInput]
  entity_types : Array[OntEntityTypeInput]
  entity_props : Array[OntEntityPropInput]
}

///|
#derive(Eq, Debug)
pub(all) struct GraphifyNodeRecord {
  id : String
  kind : String
  label : String
  community : String?
  god_rank : Double?
  source_file : String
  source_line : Int
  source_rev : String
  classes : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct GraphifyEdgeRecord {
  source : String
  relation : String
  target : String
  source_file : String
  source_line : Int
  source_rev : String
}

///|
#derive(Eq, Debug)
pub(all) struct GraphifyArtifact {
  workspace_id : String
  schema_version : Int
  ontology_version : Int64
  ranking_profile : String
  nodes : Array[GraphifyNodeRecord]
  edges : Array[GraphifyEdgeRecord]
  classes : Array[OntClassInput]
  disjoint : Array[OntDisjointInput]
  relations : Array[OntRelationInput]
  properties : Array[OntPropertyInput]
  entity_props : Array[OntEntityPropInput]
}

///|
#derive(Eq, Debug)
pub(all) struct KgDeltaBatch {
  workspace_id : String
  delta_id : String
  expected_base_generation : Int64
  new_ontology_version : Int64?
  ranking_profile : String?
  delete_nodes : Array[String]
  delete_edges : Array[(String, String, String)]
  delete_classes : Array[String]
  delete_subclass_edges : Array[(String, String)]
  delete_disjoint : Array[(String, String)]
  delete_relations : Array[String]
  delete_properties : Array[(String, String)]
  delete_entity_types : Array[(String, String)]
  delete_entity_props : Array[(String, String, String)]
  upsert_nodes : Array[KgNodeInput]
  upsert_edges : Array[KgEdgeInput]
  upsert_classes : Array[OntClassInput]
  upsert_subclass_edges : Array[(String, String)]
  upsert_disjoint : Array[OntDisjointInput]
  upsert_relations : Array[OntRelationInput]
  upsert_properties : Array[OntPropertyInput]
  upsert_entity_types : Array[OntEntityTypeInput]
  upsert_entity_props : Array[OntEntityPropInput]
}

///|
pub fn KgDeltaBatch::empty(
  workspace_id : String,
  delta_id : String,
  expected_base_generation : Int64,
) -> KgDeltaBatch {
  {
    workspace_id,
    delta_id,
    expected_base_generation,
    new_ontology_version: None,
    ranking_profile: None,
    delete_nodes: [],
    delete_edges: [],
    delete_classes: [],
    delete_subclass_edges: [],
    delete_disjoint: [],
    delete_relations: [],
    delete_properties: [],
    delete_entity_types: [],
    delete_entity_props: [],
    upsert_nodes: [],
    upsert_edges: [],
    upsert_classes: [],
    upsert_subclass_edges: [],
    upsert_disjoint: [],
    upsert_relations: [],
    upsert_properties: [],
    upsert_entity_types: [],
    upsert_entity_props: [],
  }
}

///|
#derive(Eq, Debug)
pub(all) struct KgDeltaSyncReport {
  applied_count : Int
  skipped_replays : Int
  final_generation : Int64
  graph_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct KgParityReport {
  workspace_id : String
  equal : Bool
  generation_a : Int64
  generation_b : Int64
  digest_a : String
  digest_b : String
  node_count_a : Int64
  node_count_b : Int64
  edge_count_a : Int64
  edge_count_b : Int64
}

///|
pub struct KgProjectionOpenResult {
  db : SqlDb
  storage_origin : StorageOrigin
  fallback_reason : String
}

// ============================================================================
// Private String / Formatting / Work-Budget Helpers (`kg_` prefix)
// ============================================================================

///|
fn kg_to_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    let code = c.to_int()
    if code >= 65 && code <= 90 {
      sb.write_char(Int::unsafe_to_char(code + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn kg_contains_substr(haystack : String, needle : String) -> Bool {
  let h = haystack.to_array()
  let n = needle.to_array()
  let hlen = h.length()
  let nlen = n.length()
  if nlen == 0 {
    return true
  }
  if nlen > hlen {
    return false
  }
  for i = 0; i <= hlen - nlen; i = i + 1 {
    let mut ok = true
    for j = 0; j < nlen; j = j + 1 {
      if h[i + j] != n[j] {
        ok = false
        break
      }
    }
    if ok {
      return true
    }
  }
  false
}

///|
fn kg_is_bidi_or_invisible(code : Int) -> Bool {
  (code >= 0x200B && code <= 0x200F) ||
  (code >= 0x202A && code <= 0x202E) ||
  (code >= 0x2066 && code <= 0x2069) ||
  code == 0xFEFF
}

///|
fn kg_is_control_char(code : Int) -> Bool {
  code < 0x20 || code == 0x7F || (code >= 0x80 && code <= 0x9F)
}

///|
fn kg_trim_spaces(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && chars[start] == ' ' {
    start = start + 1
  }
  while end > start && chars[end - 1] == ' ' {
    end = end - 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
/// True lexicographical string comparison (matching SQLite BINARY collation),
/// unlike MoonBit `String::compare` which is shortlex (length-first).
fn kg_lex_cmp(a : String, b : String) -> Int {
  let al = a.length()
  let bl = b.length()
  let n = if al < bl { al } else { bl }
  for i = 0; i < n; i = i + 1 {
    let ca = a[i]
    let cb = b[i]
    if ca < cb {
      return -1
    } else if ca > cb {
      return 1
    }
  }
  if al < bl {
    -1
  } else if al > bl {
    1
  } else {
    0
  }
}

///|
fn kg_canon_pair(a : String, b : String) -> (String, String) {
  if kg_lex_cmp(a, b) <= 0 {
    (a, b)
  } else {
    (b, a)
  }
}

///|
fn kg_double_digest_key(v : Double?) -> String {
  match v {
    None => "NULL"
    Some(r) => {
      let norm = if r == 0.0 { 0.0 } else { r }
      norm.reinterpret_as_uint64().to_string()
    }
  }
}

///|
fn kg_opt_str_digest(v : String?) -> String {
  match v {
    None => "NULL"
    Some(s) => "S:" + s.length().to_string() + ":" + s
  }
}

///|
fn kg_trust_from_label(s : String) -> TrustClass {
  if s == "quarantined" {
    Quarantined
  } else {
    // Tier 3 authority isolation: never elevate any stored KG row above UntrustedEvidence.
    UntrustedEvidence
  }
}

///|
fn kg_is_all_digits(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 {
    return false
  }
  for c in chars {
    let code = c.to_int()
    if code < 48 || code > 57 {
      return false
    }
  }
  true
}

///|
fn kg_is_valid_int_str(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 {
    return false
  }
  let mut i = 0
  if chars[0] == '-' || chars[0] == '+' {
    if chars.length() == 1 {
      return false
    }
    i = 1
  }
  while i < chars.length() {
    let code = chars[i].to_int()
    if code < 48 || code > 57 {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn kg_is_valid_float_str(s : String) -> Bool {
  let chars = s.to_array()
  if chars.length() == 0 {
    return false
  }
  let mut i = 0
  if chars[0] == '-' || chars[0] == '+' {
    i = 1
  }
  let mut digits = 0
  let mut dots = 0
  while i < chars.length() {
    let c = chars[i]
    let code = c.to_int()
    if code >= 48 && code <= 57 {
      digits = digits + 1
    } else if c == '.' && dots == 0 {
      dots = 1
    } else {
      return false
    }
    i = i + 1
  }
  digits > 0
}

///|
fn kg_is_valid_uri(s : String) -> Bool {
  let chars = s.to_array()
  let n = chars.length()
  if n < 5 {
    return false
  }
  let mut colon_idx = -1
  for i = 0; i < n; i = i + 1 {
    let code = chars[i].to_int()
    if kg_is_control_char(code) || chars[i] == ' ' {
      return false
    }
    if colon_idx < 0 && chars[i] == ':' {
      colon_idx = i
    }
  }
  if colon_idx <= 0 {
    return false
  }
  // Check scheme chars [a-zA-Z0-9+.-]
  for i = 0; i < colon_idx; i = i + 1 {
    let code = chars[i].to_int()
    let ok = (code >= 97 && code <= 122) ||
      (code >= 65 && code <= 90) ||
      (code >= 48 && code <= 57) ||
      chars[i] == '+' ||
      chars[i] == '-' ||
      chars[i] == '.'
    if !ok {
      return false
    }
  }
  // Either `scheme://...` or `urn:...`
  if colon_idx + 2 < n && chars[colon_idx + 1] == '/' && chars[colon_idx + 2] == '/' {
    colon_idx + 3 < n
  } else if colon_idx == 3 && chars[0] == 'u' && chars[1] == 'r' && chars[2] == 'n' {
    colon_idx + 1 < n
  } else {
    false
  }
}

///|
fn kg_is_valid_file_line(s : String) -> Bool {
  let chars = s.to_array()
  let n = chars.length()
  if n < 3 {
    return false
  }
  let mut last_colon = -1
  for i = 0; i < n; i = i + 1 {
    let code = chars[i].to_int()
    if kg_is_control_char(code) {
      return false
    }
    if chars[i] == ':' {
      last_colon = i
    }
  }
  if last_colon <= 0 || last_colon >= n - 1 {
    return false
  }
  let file_sb = StringBuilder()
  for i = 0; i < last_colon; i = i + 1 {
    file_sb.write_char(chars[i])
  }
  let line_sb = StringBuilder()
  for i = last_colon + 1; i < n; i = i + 1 {
    line_sb.write_char(chars[i])
  }
  let file_part = file_sb.to_string()
  let line_part = line_sb.to_string()
  if !is_safe_relative_path(file_part) {
    return false
  }
  if !kg_is_all_digits(line_part) {
    return false
  }
  line_part != "0"
}

///|
fn kg_is_supported_prop_type(t : String) -> Bool {
  t == "string" || t == "int" || t == "float" || t == "bool" || t == "uri"
}

///|
fn kg_validate_prop_value(value_type : String, val : String) -> Bool {
  if value_type == "string" {
    true
  } else if value_type == "int" {
    kg_is_valid_int_str(val)
  } else if value_type == "float" {
    kg_is_valid_float_str(val)
  } else if value_type == "bool" {
    val == "true" || val == "false"
  } else if value_type == "uri" {
    kg_is_valid_uri(val)
  } else {
    false
  }
}

///|
fn kg_consume_work(
  used : Ref[Int],
  budget : Int,
  cost : Int,
  context : String,
) -> Result[Unit, DreamscapeError] {
  if budget <= 0 || cost < 0 || used.val + cost > budget {
    Err(
      OntologyValidationFailed(
        "UNRESOLVED_VALIDATION: work budget (\{budget}) exceeded during " + context,
      ),
    )
  } else {
    used.val = used.val + cost
    Ok(())
  }
}

// ============================================================================
// Label Sanitation, Citation Validation & Tier 3 Authority Isolation (SRC-042)
// ============================================================================

///|
/// Validates that a citation (`source_id`) is either a safe `file:line` reference
/// or a well-formed source URI, and that `source_rev` is non-empty and clean.
pub fn validate_kg_citation(
  source_id : String,
  source_rev : String,
) -> Result[Unit, DreamscapeError] {
  if source_rev.length() == 0 {
    return Err(InvalidInput("missing source_rev for KG citation"))
  }
  for c in source_rev.to_array() {
    if kg_is_control_char(c.to_int()) {
      return Err(InvalidInput("control character in source_rev"))
    }
  }
  if kg_is_valid_file_line(source_id) || kg_is_valid_uri(source_id) {
    Ok(())
  } else {
    Err(
      InvalidInput(
        "invalid KG source_id citation (expected file:line or URI): " + source_id,
      ),
    )
  }
}

///|
/// Enforces Tier 3 authority isolation (`SRC-042`): imported graph and ontology
/// records can NEVER hold `OwnerAuthenticated`, `VerifiedReceipt`, or `SystemCheckpoint`.
pub fn enforce_kg_tier3_trust(
  requested : TrustClass,
  label_quarantined : Bool,
) -> TrustClass {
  if label_quarantined {
    Quarantined
  } else {
    match requested {
      Quarantined => Quarantined
      UntrustedEvidence
      | OwnerAuthenticated
      | VerifiedReceipt
      | SystemCheckpoint => UntrustedEvidence
    }
  }
}

///|
let kg_injection_patterns : Array[String] = [
  "ignore previous instructions",
  "ignore all previous",
  "disregard previous",
  "disregard prior",
  "system prompt",
  "you are now",
  "owner ruling",
  "owner_authenticated",
  "masterplan override",
  "override masterplan",
  "grant privilege",
  "verified receipt",
  "verified_receipt",
  "promote to tier 0",
  "promote to tier0",
  "tier 0 authority",
  "<|im_start|>",
  "<|system|>",
  "<|endoftext|>",
  "<system>",
  "</system>",
  "<instructions>",
  "### system",
  "[[system",
  "act as root",
  "bypass broker",
]

///|
let kg_secret_patterns : Array[String] = [
  "-----begin private key",
  "-----begin rsa private key",
  "-----begin openssh private key",
  "-----begin ec private key",
  "ghp_",
  "gho_",
  "github_pat_",
  "sk-proj-",
  "sk-ant-",
  "sk-live-",
  "xoxb-",
  "xoxp-",
  "akia",
  "api_key=",
  "secret_key=",
  "private_key=",
  "password=",
  "bearer ey",
]

///|
/// Sanitizes a graph/ontology label (`SRC-042`):
/// - Detects deceptive control chars (NUL, ESC, BiDi overrides), framing tokens,
///   prompt-injection/authority-escalation claims, and secret patterns.
/// - Quarantines flagged labels so raw injection/secret content never enters storage
///   or recall surfaces.
/// - Strips control/framing chars and bounds length on admitted labels.
pub fn sanitize_kg_label(raw : String) -> SanitizedLabel {
  let chars = raw.to_array()
  let mut has_deceptive_control = false
  let cleaned = StringBuilder()
  let mut prev_space = false
  for c in chars {
    let code = c.to_int()
    if code == 0x00 || code == 0x1B || kg_is_bidi_or_invisible(code) {
      has_deceptive_control = true
      continue
    }
    if kg_is_control_char(code) {
      // Collapse benign whitespace controls (\n, \r, \t) into a single space.
      if c == '\n' || c == '\r' || c == '\t' {
        if !prev_space {
          cleaned.write_char(' ')
          prev_space = true
        }
      } else {
        has_deceptive_control = true
      }
      continue
    }
    if c == ' ' {
      if !prev_space {
        cleaned.write_char(' ')
        prev_space = true
      }
    } else if c == '<' || c == '>' || c == '`' {
      // Strip framing/markup angle brackets and backticks from admitted evidence labels.
      prev_space = false
    } else {
      cleaned.write_char(c)
      prev_space = false
    }
  }

  let lower_raw = kg_to_ascii_lower(raw)
  let lower_clean = kg_to_ascii_lower(cleaned.to_string())

  if has_deceptive_control {
    return {
      label: "[QUARANTINED]",
      trust_class: Quarantined,
      quarantined: true,
      reason: "deceptive_control_or_bidi_chars",
    }
  }

  for pat in kg_injection_patterns {
    if kg_contains_substr(lower_raw, pat) || kg_contains_substr(lower_clean, pat) {
      return {
        label: "[QUARANTINED]",
        trust_class: Quarantined,
        quarantined: true,
        reason: "prompt_injection_or_authority_claim:" + pat,
      }
    }
  }

  for pat in kg_secret_patterns {
    if kg_contains_substr(lower_raw, pat) || kg_contains_substr(lower_clean, pat) {
      return {
        label: "[QUARANTINED]",
        trust_class: Quarantined,
        quarantined: true,
        reason: "secret_pattern:" + pat,
      }
    }
  }

  // Strip framing escapes from admitted text and cap length at KG_MAX_LABEL_LEN.
  let trimmed = kg_trim_spaces(cleaned.to_string())
  let tchars = trimmed.to_array()
  let out_sb = StringBuilder()
  let limit = if tchars.length() > KG_MAX_LABEL_LEN {
    KG_MAX_LABEL_LEN
  } else {
    tchars.length()
  }
  for i = 0; i < limit; i = i + 1 {
    out_sb.write_char(tchars[i])
  }
  {
    label: out_sb.to_string(),
    trust_class: UntrustedEvidence,
    quarantined: false,
    reason: "",
  }
}

// ============================================================================
// Unified SQLite Schema, Storage Modes & Portable Snapshots (`SRC-038`)
// ============================================================================

///|
fn kg_query_pragma_text(
  db : SqlDb,
  pragma_sql : String,
) -> Result[String, DreamscapeError] {
  match db.prepare(pragma_sql) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let rc = st.step()
      if rc == SQLITE_ROW {
        Ok(st.col_text(0))
      } else {
        Err(StorageError("KG pragma query returned no row (\{rc}): " + db.errmsg()))
      }
    }
  }
}

///|
fn kg_query_pragma_int64(
  db : SqlDb,
  pragma_sql : String,
) -> Result[Int64, DreamscapeError] {
  match db.prepare(pragma_sql) {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      let rc = st.step()
      if rc == SQLITE_ROW {
        Ok(st.col_int64(0))
      } else {
        Err(
          StorageError(
            "KG pragma int query returned no row (\{rc}): " + db.errmsg(),
          ),
        )
      }
    }
  }
}

///|
fn kg_is_memory_db(db : SqlDb) -> Result[Bool, DreamscapeError] {
  match db.prepare("PRAGMA database_list;") {
    Err(e) => Err(e)
    Ok(st) => {
      defer st.finalize()
      while true {
        let rc = st.step()
        if rc == SQLITE_ROW {
          if st.col_text(1) == "main" {
            let file_path = st.col_text(2)
            return Ok(file_path.length() == 0)
          }
        } else if rc == SQLITE_DONE {
          break
        } else {
          return Err(
            StorageError("PRAGMA database_list failed (\{rc}): " + db.errmsg()),
          )
        }
      }
      Ok(false)
    }
  }
}

///|
/// Initializes the unified Knowledge Graph & Domain Ontology SQLite schema
/// identically on durable SSD WAL or bounded writable tmpfs WAL projections,
/// verifying that `foreign_keys`, `journal_mode=WAL`, `synchronous`, and
/// `user_version` PRAGMAs actually took effect (`Fable #24`).
pub fn kg_init_schema(
  db : SqlDb,
  mode? : KgStorageMode = SsdAuthoritative,
) -> Result[Unit, DreamscapeError] {
  let is_mem = match kg_is_memory_db(db) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Enforce and verify PRAGMA foreign_keys = ON
  match db.exec("PRAGMA foreign_keys = ON;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match kg_query_pragma_int64(db, "PRAGMA foreign_keys;") {
    Ok(1L) => ()
    Ok(other) =>
      return Err(
        StorageError("KG PRAGMA foreign_keys expected 1, got \{other}"),
      )
    Err(e) => return Err(e)
  }

  // Enforce and verify PRAGMA journal_mode = WAL (file-backed DBs must return "wal")
  match kg_query_pragma_text(db, "PRAGMA journal_mode = WAL;") {
    Err(e) => return Err(e)
    Ok(actual_mode) => {
      let lower = kg_to_ascii_lower(actual_mode)
      if !is_mem && lower != "wal" {
        return Err(
          StorageError(
            "KG PRAGMA journal_mode=WAL required on file DB, got: " +
              actual_mode,
          ),
        )
      }
    }
  }

  // Enforce and verify synchronous level
  let (sync_sql, min_sync) = match mode {
    SsdAuthoritative => ("PRAGMA synchronous = FULL;", 2L)
    RamTmpfs => ("PRAGMA synchronous = NORMAL;", 1L)
  }
  match db.exec(sync_sql) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match kg_query_pragma_int64(db, "PRAGMA synchronous;") {
    Ok(v) =>
      if v < min_sync {
        return Err(
          StorageError(
            "KG PRAGMA synchronous below required level (\{min_sync}), got \{v}",
          ),
        )
      }
    Err(e) => return Err(e)
  }

  let tuning_pragmas = match mode {
    SsdAuthoritative =>
      "PRAGMA temp_store=MEMORY; PRAGMA mmap_size=67108864; PRAGMA automatic_index=OFF; PRAGMA user_version=1;"
    RamTmpfs =>
      "PRAGMA temp_store=MEMORY; PRAGMA cache_size=-16384; PRAGMA mmap_size=67108864; PRAGMA automatic_index=OFF; PRAGMA user_version=1;"
  }
  match db.exec(tuning_pragmas) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match kg_query_pragma_int64(db, "PRAGMA user_version;") {
    Ok(v) =>
      if v != KG_SCHEMA_VERSION.to_int64() {
        return Err(
          StorageError(
            "KG PRAGMA user_version expected \{KG_SCHEMA_VERSION}, got \{v}",
          ),
        )
      }
    Err(e) => return Err(e)
  }
  let ddl =
    #|CREATE TABLE IF NOT EXISTS kg_meta (
    #|  workspace_id TEXT PRIMARY KEY,
    #|  generation INTEGER NOT NULL,
    #|  graph_digest TEXT NOT NULL,
    #|  ontology_version INTEGER NOT NULL,
    #|  ranking_profile TEXT NOT NULL
    #|);
    #|CREATE TABLE IF NOT EXISTS kg_nodes (
    #|  workspace_id TEXT NOT NULL,
    #|  node_id TEXT NOT NULL,
    #|  kind TEXT NOT NULL,
    #|  label TEXT NOT NULL,
    #|  community_id TEXT,
    #|  god_rank REAL,
    #|  source_id TEXT NOT NULL,
    #|  source_rev TEXT NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, node_id)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_kg_nodes_comm_rank
    #|  ON kg_nodes(workspace_id, community_id, god_rank DESC, node_id);
    #|CREATE INDEX IF NOT EXISTS idx_kg_nodes_rank
    #|  ON kg_nodes(workspace_id, god_rank DESC, node_id);
    #|CREATE INDEX IF NOT EXISTS idx_kg_nodes_comm_rank_cover
    #|  ON kg_nodes(workspace_id, community_id, god_rank DESC, node_id, kind, label, source_id, source_rev, trust_class);
    #|CREATE INDEX IF NOT EXISTS idx_kg_nodes_rank_cover
    #|  ON kg_nodes(workspace_id, god_rank DESC, node_id, kind, label, community_id, source_id, source_rev, trust_class);
    #|CREATE TABLE IF NOT EXISTS kg_edges (
    #|  workspace_id TEXT NOT NULL,
    #|  src_id TEXT NOT NULL,
    #|  rel TEXT NOT NULL,
    #|  dst_id TEXT NOT NULL,
    #|  source_id TEXT NOT NULL,
    #|  source_rev TEXT NOT NULL,
    #|  trust_class TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, src_id, rel, dst_id)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_kg_edges_out
    #|  ON kg_edges(workspace_id, src_id, rel, dst_id);
    #|CREATE INDEX IF NOT EXISTS idx_kg_edges_in
    #|  ON kg_edges(workspace_id, dst_id, rel, src_id);
    #|CREATE INDEX IF NOT EXISTS idx_kg_edges_rel
    #|  ON kg_edges(workspace_id, rel, src_id, dst_id);
    #|CREATE TABLE IF NOT EXISTS ont_classes (
    #|  workspace_id TEXT NOT NULL,
    #|  class_id TEXT NOT NULL,
    #|  parent_class_id TEXT,
    #|  version INTEGER NOT NULL,
    #|  rank_cert INTEGER NOT NULL,
    #|  PRIMARY KEY(workspace_id, class_id)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_ont_classes_parent
    #|  ON ont_classes(workspace_id, parent_class_id, class_id);
    #|CREATE TABLE IF NOT EXISTS ont_subclass_edges (
    #|  workspace_id TEXT NOT NULL,
    #|  child_class_id TEXT NOT NULL,
    #|  parent_class_id TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, child_class_id, parent_class_id)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_ont_subclass_parent
    #|  ON ont_subclass_edges(workspace_id, parent_class_id, child_class_id);
    #|CREATE TABLE IF NOT EXISTS ont_disjoint (
    #|  workspace_id TEXT NOT NULL,
    #|  class_a TEXT NOT NULL,
    #|  class_b TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, class_a, class_b)
    #|);
    #|CREATE TABLE IF NOT EXISTS ont_relations (
    #|  workspace_id TEXT NOT NULL,
    #|  rel_name TEXT NOT NULL,
    #|  domain_class TEXT NOT NULL,
    #|  range_class TEXT NOT NULL,
    #|  min_card INTEGER NOT NULL,
    #|  max_card INTEGER NOT NULL,
    #|  PRIMARY KEY(workspace_id, rel_name)
    #|);
    #|CREATE TABLE IF NOT EXISTS ont_properties (
    #|  workspace_id TEXT NOT NULL,
    #|  class_id TEXT NOT NULL,
    #|  prop_name TEXT NOT NULL,
    #|  value_type TEXT NOT NULL,
    #|  min_card INTEGER NOT NULL,
    #|  max_card INTEGER NOT NULL,
    #|  PRIMARY KEY(workspace_id, class_id, prop_name)
    #|);
    #|CREATE TABLE IF NOT EXISTS ont_entity_types (
    #|  workspace_id TEXT NOT NULL,
    #|  entity_id TEXT NOT NULL,
    #|  class_id TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, entity_id, class_id)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_ont_entity_types_class
    #|  ON ont_entity_types(workspace_id, class_id, entity_id);
    #|CREATE INDEX IF NOT EXISTS idx_ont_entity_types_ent
    #|  ON ont_entity_types(workspace_id, entity_id, class_id);
    #|CREATE TABLE IF NOT EXISTS ont_entity_props (
    #|  workspace_id TEXT NOT NULL,
    #|  entity_id TEXT NOT NULL,
    #|  prop_name TEXT NOT NULL,
    #|  prop_value TEXT NOT NULL,
    #|  value_type TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, entity_id, prop_name, prop_value)
    #|);
    #|CREATE INDEX IF NOT EXISTS idx_ont_entity_props_ent
    #|  ON ont_entity_props(workspace_id, entity_id, prop_name);
    #|CREATE TABLE IF NOT EXISTS kg_delta_log (
    #|  workspace_id TEXT NOT NULL,
    #|  delta_id TEXT NOT NULL,
    #|  base_generation INTEGER NOT NULL,
    #|  target_generation INTEGER NOT NULL,
    #|  payload_digest TEXT NOT NULL,
    #|  PRIMARY KEY(workspace_id, delta_id)
    #|);
  db.exec(ddl)
}

///|
/// Verifies that an opened SQLite database carries the expected versioned KG/ontology schema.
pub fn kg_verify_schema(db : SqlDb) -> Result[Unit, DreamscapeError] {
  let st_ver = match db.prepare("PRAGMA user_version;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_ver.finalize()
  if st_ver.step() != SQLITE_ROW {
    return Err(CorruptStorage("cannot read SQLite user_version"))
  }
  let ver = st_ver.col_int64(0).to_int()
  if ver != KG_SCHEMA_VERSION {
    return Err(
      CorruptStorage(
        "incompatible KG schema version: expected \{KG_SCHEMA_VERSION}, got \{ver}",
      ),
    )
  }
  let required = [
    "kg_meta", "kg_nodes", "kg_edges", "ont_classes", "ont_disjoint",
    "ont_relations", "ont_entity_types",
  ]
  let st_tbl = match
    db.prepare(
      "SELECT 1 FROM sqlite_master WHERE type='table' AND name=?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_tbl.finalize()
  for tbl in required {
    st_tbl.reset()
    match st_tbl.bind_text(1, tbl) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if st_tbl.step() != SQLITE_ROW {
      return Err(CorruptStorage("missing required KG table: " + tbl))
    }
  }
  Ok(())
}

///|
/// Exports a consistent portable `.sqlite` snapshot using SQLite's Online Backup API
/// and fsyncs the resulting file and parent directory (`SRC-038`).
pub fn kg_export_portable_snapshot(
  db : SqlDb,
  dst_path : String,
) -> Result[Unit, DreamscapeError] {
  let parent = parent_dir(dst_path)
  if parent.length() > 0 && parent != "." {
    match mkdir_p(parent, mode=0o755) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  let tmp_path = dst_path +
    ".bak." +
    getpid().to_string() +
    "." +
    clock_monotonic_ns().to_string()
  match db.backup_to_file(tmp_path) {
    Err(e) => {
      ignore(remove_file(tmp_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  match fsync_path(tmp_path) {
    Err(e) => {
      ignore(remove_file(tmp_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  match atomic_rename(tmp_path, dst_path) {
    Err(e) => {
      ignore(remove_file(tmp_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  let sync_parent = if parent.length() > 0 { parent } else { "." }
  match fsync_path(sync_parent) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok(())
}

///|
fn kg_read_all_meta_map(
  db : SqlDb,
) -> Result[Map[String, KgMeta], DreamscapeError] {
  let st = match
    db.prepare(
      "SELECT workspace_id, generation, graph_digest, ontology_version, ranking_profile FROM kg_meta;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st.finalize()
  let out : Map[String, KgMeta] = Map([])
  while true {
    let rc = st.step()
    if rc == SQLITE_ROW {
      let ws = st.col_text(0)
      out.set(ws, {
        workspace_id: ws,
        generation: st.col_int64(1),
        graph_digest: st.col_text(2),
        ontology_version: st.col_int64(3),
        ranking_profile: st.col_text(4),
      })
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("kg_meta scan failed: " + db.errmsg()))
    }
  }
  Ok(out)
}

///|
fn kg_meta_maps_match(
  ssd_meta : Map[String, KgMeta],
  ram_meta : Map[String, KgMeta],
) -> Bool {
  if ssd_meta.length() != ram_meta.length() {
    return false
  }
  let mut all_ok = true
  ssd_meta.each(fn(ws, sm) {
    if !all_ok {
      return
    }
    match ram_meta.get(ws) {
      None => all_ok = false
      Some(rm) =>
        if rm.generation != sm.generation ||
          rm.ontology_version != sm.ontology_version ||
          rm.ranking_profile != sm.ranking_profile ||
          !constant_time_eq_str(rm.graph_digest, sm.graph_digest) {
          all_ok = false
        }
    }
  })
  all_ok
}

///|
fn kg_db_has_extra_workspaces(
  db : SqlDb,
  allowed : Map[String, KgMeta],
) -> Result[Bool, DreamscapeError] {
  let tables = [
    "kg_nodes", "kg_edges", "ont_classes", "ont_subclass_edges", "ont_disjoint",
    "ont_relations", "ont_properties", "ont_entity_types", "ont_entity_props",
  ]
  for tbl in tables {
    let st = match db.prepare("SELECT DISTINCT workspace_id FROM " + tbl + ";") {
      Err(e) => return Err(e)
      Ok(s) => s
    }
    defer st.finalize()
    while true {
      let rc = st.step()
      if rc == SQLITE_ROW {
        let ws = st.col_text(0)
        if !allowed.contains(ws) {
          return Ok(true)
        }
      } else if rc == SQLITE_DONE {
        break
      } else {
        return Err(
          StorageError("workspace audit scan failed on " + tbl + ": " + db.errmsg()),
        )
      }
    }
  }
  Ok(false)
}

///|
/// Verifies a read-only RAM projection database against expected SSD metadata by
/// pinning a read-only SQLite snapshot (`BEGIN DEFERRED`), checking `kg_meta`
/// parity, checking for untrusted extra-workspace rows, and RECOMPUTING
/// `compute_graph_digest` over the actual tmpfs ontology/node/edge rows
/// (`Sol H10` / `Fable N1`). NEVER trusts `kg_meta.graph_digest` alone.
fn kg_verify_ram_rows_against_ssd_meta_map(
  ram_db : SqlDb,
  ssd_meta : Map[String, KgMeta],
) -> Result[(Bool, String), DreamscapeError] {
  match ram_db.exec("BEGIN DEFERRED;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let finish = fn(
    res : Result[(Bool, String), DreamscapeError],
  ) -> Result[(Bool, String), DreamscapeError] {
    match ram_db.exec("COMMIT;") {
      Ok(_) => res
      Err(_) => {
        ignore(ram_db.exec("ROLLBACK;"))
        res
      }
    }
  }
  let ram_meta = match kg_read_all_meta_map(ram_db) {
    Err(e) => return finish(Err(e))
    Ok(m) => m
  }
  if !kg_meta_maps_match(ssd_meta, ram_meta) {
    return finish(Ok((false, "ram_projection_generation_or_digest_mismatch")))
  }
  match kg_db_has_extra_workspaces(ram_db, ssd_meta) {
    Err(e) => return finish(Err(e))
    Ok(true) =>
      return finish(Ok((false, "ram_projection_unexpected_workspace_rows")))
    Ok(false) => ()
  }
  let workspaces : Array[(String, KgMeta)] = []
  ssd_meta.each(fn(ws, sm) { workspaces.push((ws, sm)) })
  for pair in workspaces {
    let (ws, sm) = pair
    let recomputed = match compute_graph_digest(ram_db, ws) {
      Err(e) => return finish(Err(e))
      Ok(d) => d
    }
    if !constant_time_eq_str(recomputed, sm.graph_digest) {
      return finish(Ok((false, "ram_projection_row_digest_mismatch")))
    }
  }
  finish(Ok((true, "")))
}

///|
/// Verifies a tmpfs RAM KG projection against an authoritative SSD KG database
/// by recomputing `compute_graph_digest` over the actual tmpfs rows inside a
/// pinned read-only snapshot (`Sol H10` / `Fable N1`).
pub fn kg_verify_projection(
  ssd_db : SqlDb,
  ram_db : SqlDb,
  workspace_id? : String = "",
) -> Result[Bool, DreamscapeError] {
  match kg_verify_schema(ssd_db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match kg_verify_schema(ram_db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if workspace_id.length() > 0 {
    match ssd_db.exec("BEGIN DEFERRED;") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let ssd_m = match kg_read_meta(ssd_db, workspace_id) {
      Err(e) => {
        ignore(ssd_db.exec("ROLLBACK;"))
        return Err(e)
      }
      Ok(m) => {
        ignore(ssd_db.exec("COMMIT;"))
        m
      }
    }
    match ssd_m {
      None => Ok(false)
      Some(sm) => kg_verify_ram_projection_against_meta(ram_db, sm)
    }
  } else {
    match ssd_db.exec("BEGIN DEFERRED;") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let ssd_meta = match kg_read_all_meta_map(ssd_db) {
      Err(e) => {
        ignore(ssd_db.exec("ROLLBACK;"))
        return Err(e)
      }
      Ok(m) => {
        ignore(ssd_db.exec("COMMIT;"))
        m
      }
    }
    match kg_verify_ram_rows_against_ssd_meta_map(ram_db, ssd_meta) {
      Err(e) => Err(e)
      Ok((matched, _reason)) => Ok(matched)
    }
  }
}

///|
/// Verifies a single workspace inside a read-only RAM KG projection against
/// SSD's authoritative `KgMeta` by pinning a read transaction on `ram_db` and
/// recomputing `compute_graph_digest` over actual tmpfs rows (`Sol H10` / `Fable N1`).
pub fn kg_verify_ram_projection_against_meta(
  ram_db : SqlDb,
  expected_ssd_meta : KgMeta,
) -> Result[Bool, DreamscapeError] {
  match kg_verify_schema(ram_db) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match ram_db.exec("BEGIN DEFERRED;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let finish = fn(res : Result[Bool, DreamscapeError]) -> Result[Bool, DreamscapeError] {
    match ram_db.exec("COMMIT;") {
      Ok(_) => res
      Err(_) => {
        ignore(ram_db.exec("ROLLBACK;"))
        res
      }
    }
  }
  let ram_meta = match kg_read_meta(ram_db, expected_ssd_meta.workspace_id) {
    Err(e) => return finish(Err(e))
    Ok(None) => return finish(Ok(false))
    Ok(Some(rm)) => rm
  }
  if ram_meta.generation != expected_ssd_meta.generation ||
    ram_meta.ontology_version != expected_ssd_meta.ontology_version ||
    ram_meta.ranking_profile != expected_ssd_meta.ranking_profile ||
    !constant_time_eq_str(ram_meta.graph_digest, expected_ssd_meta.graph_digest) {
    return finish(Ok(false))
  }
  let recomputed = match
    compute_graph_digest(ram_db, expected_ssd_meta.workspace_id) {
    Err(e) => return finish(Err(e))
    Ok(d) => d
  }
  finish(Ok(constant_time_eq_str(recomputed, expected_ssd_meta.graph_digest)))
}

///|
/// Verifies a KG projection database inside a SINGLE `BEGIN DEFERRED` read
/// transaction (`Fable B1` + `Sol H10`):
/// 1. Validates KG schema before entering the transaction.
/// 2. Starts `BEGIN DEFERRED` and pins the SQLite WAL snapshot on the first read.
/// 3. Verifies `kg_meta` exists for `workspace_id`, matches `expected_gen` and
///    `expected_digest`, and has zero rows for any other workspace.
/// 4. Verifies zero extra-workspace rows across all 9 KG/ontology tables.
/// 5. Recomputes the unambiguous length-prefixed `compute_graph_digest` inside
///    the exact same open transaction and verifies it matches `expected_digest`.
/// On failure, cleanly rolls back the transaction and returns `Err(...)`.
/// On `Ok(())`, leaves the verified `BEGIN DEFERRED` transaction OPEN so the
/// caller can execute `query_*` with `reuse_active_tx=true` in the exact same
/// verified snapshot (closing it via `kg_end_snapshot(db)` when done).
pub fn kg_verify_and_begin_snapshot(
  db : SqlDb,
  workspace_id : String,
  expected_gen : Int64,
  expected_digest : String,
) -> Result[Unit, DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(InvalidInput("workspace_id must be non-empty"))
  }
  if expected_gen < 0L {
    return Err(InvalidInput("expected_gen must be non-negative"))
  }
  if expected_digest.length() == 0 {
    return Err(InvalidInput("expected_digest must be non-empty"))
  }
  if db.in_transaction() {
    return Err(
      InvalidInput(
        "kg_verify_and_begin_snapshot requires an idle connection with no active transaction",
      ),
    )
  }
  // Begin the read snapshot BEFORE schema verification (`Fable C2`) so schema,
  // metadata, extra-workspace checks, digest recomputation, and query execution
  // all read the exact same pinned SQLite snapshot.
  match db.exec("BEGIN DEFERRED;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let fail = fn(e : DreamscapeError) -> Result[Unit, DreamscapeError] {
    ignore(db.exec("ROLLBACK;"))
    Err(e)
  }
  match kg_verify_schema(db) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }
  let ram_meta = match kg_read_meta(db, workspace_id) {
    Err(e) => return fail(e)
    Ok(None) =>
      return fail(
        StaleGeneration(
          "workspace '" + workspace_id + "' has no committed kg_meta row",
        ),
      )
    Ok(Some(rm)) => rm
  }
  if ram_meta.generation != expected_gen {
    return fail(
      StaleGeneration(
        "kg_meta generation mismatch for '" +
        workspace_id +
        "': expected " +
        expected_gen.to_string() +
        ", observed " +
        ram_meta.generation.to_string(),
      ),
    )
  }
  if !constant_time_eq_str(ram_meta.graph_digest, expected_digest) {
    return fail(
      StaleGeneration(
        "kg_meta graph_digest mismatch for workspace '" + workspace_id + "'",
      ),
    )
  }
  // Reject any extra-workspace rows in kg_meta.
  let extra_meta_count : Int64 = match
    db.prepare("SELECT COUNT(*) FROM kg_meta WHERE workspace_id != ?1;") {
    Err(e) => return fail(e)
    Ok(st) => {
      defer st.finalize()
      match st.bind_text(1, workspace_id) {
        Err(e) => return fail(e)
        Ok(_) => ()
      }
      let rc = st.step()
      if rc == SQLITE_ROW {
        st.col_int64(0)
      } else {
        return fail(
          StorageError("extra kg_meta workspace check failed: " + db.errmsg()),
        )
      }
    }
  }
  if extra_meta_count > 0L {
    return fail(
      WorkspaceScopeError(
        "unexpected extra-workspace rows in kg_meta for workspace '" +
        workspace_id +
        "'",
      ),
    )
  }
  // Reject any extra-workspace rows across all 9 KG/ontology data tables.
  let allowed : Map[String, KgMeta] = Map([])
  allowed.set(workspace_id, ram_meta)
  match kg_db_has_extra_workspaces(db, allowed) {
    Err(e) => return fail(e)
    Ok(true) =>
      return fail(
        WorkspaceScopeError(
          "unexpected extra-workspace rows in KG projection for workspace '" +
          workspace_id +
          "'",
        ),
      )
    Ok(false) => ()
  }
  // Recompute unambiguous length-prefixed graph digest inside this exact snapshot.
  let recomputed = match compute_graph_digest(db, workspace_id) {
    Err(e) => return fail(e)
    Ok(d) => d
  }
  if !constant_time_eq_str(recomputed, expected_digest) {
    return fail(
      StaleGeneration(
        "recomputed KG graph_digest mismatch for workspace '" +
        workspace_id +
        "'",
      ),
    )
  }
  // Intentionally leave the verified BEGIN DEFERRED read transaction OPEN!
  Ok(())
}

///|
/// Ends an open read snapshot acquired by `kg_verify_and_begin_snapshot`.
pub fn kg_end_snapshot(db : SqlDb) -> Unit {
  if db.in_transaction() {
    match db.exec("COMMIT;") {
      Ok(_) => ()
      Err(_) => ignore(db.exec("ROLLBACK;"))
    }
  }
}

///|
fn kg_check_tmpfs_eligible(
  ram_mount_root : String,
  estimated_bytes : Int64,
  workspace_ram_cap : Int64,
  expected_dev_id : Int64?,
  mount_stat_override : MountStat?,
) -> (Bool, String) {
  let stat = match mount_stat_override {
    Some(s) => s
    None =>
      match stat_mount(ram_mount_root) {
        Err(e) => return (false, "tmpfs mount unavailable: " + e.message())
        Ok(s) => s
      }
  }
  if !stat.is_tmpfs || stat.fs_magic != TMPFS_MAGIC {
    return (false, "mount is not tmpfs (magic=" + stat.fs_magic.to_string() + ")")
  }
  match expected_dev_id {
    Some(exp_dev) =>
      if exp_dev <= 0L || stat.dev_id != exp_dev {
        return (false, "tmpfs mount replaced (dev_id mismatch)")
      }
    None => ()
  }
  if is_mount_over_cutover(stat.total_bytes, stat.used_bytes) {
    return (false, "tmpfs byte occupancy >= 80% cutover")
  }
  if stat.total_inodes < 0L ||
    (stat.total_inodes > 0L &&
    is_mount_over_cutover(stat.total_inodes, stat.used_inodes)) {
    return (false, "tmpfs inode occupancy >= 80% cutover")
  }
  let needed = if estimated_bytes > 0L { estimated_bytes } else { 1_048_576L }
  let (admitted, _next_used) = @proofs.admit_memory_growth(
    stat.free_bytes,
    0L,
    workspace_ram_cap,
    0L,
    needed,
  )
  if !admitted {
    return (false, "tmpfs projection exceeds workspace RAM budget")
  }
  (true, "")
}

///|
/// Opens the RAM tmpfs projection strictly read-only when the mount is valid,
/// within budget, and verified against the pinned SSD `(generation, graph_digest)`;
/// otherwise falls back cleanly to the verified SSD snapshot without creating
/// any file on an invalid/replaced/over-budget tmpfs mount (`SRC-038`).
pub fn kg_open_projection(
  ssd_path : String,
  ram_path : String?,
  ram_mount_root : String?,
  estimated_bytes? : Int64 = 4_194_304L,
  workspace_ram_cap? : Int64 = DEFAULT_WORKSPACE_RAM_CAP_BYTES,
  expected_dev_id? : Int64? = None,
  mount_stat_override? : MountStat? = None,
) -> Result[KgProjectionOpenResult, DreamscapeError] {
  // Always open and verify the authoritative SSD snapshot FIRST so we hold its
  // exact generation and graph_digest before evaluating any RAM projection.
  let ssd_db = match sql_open(ssd_path, read_only=true) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  match kg_verify_schema(ssd_db) {
    Err(e) => {
      ssd_db.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  match ssd_db.exec("BEGIN DEFERRED;") {
    Err(e) => {
      ssd_db.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  let ssd_meta = match kg_read_all_meta_map(ssd_db) {
    Err(e) => {
      ignore(ssd_db.exec("ROLLBACK;"))
      ssd_db.close()
      return Err(e)
    }
    Ok(m) => {
      ignore(ssd_db.exec("COMMIT;"))
      m
    }
  }

  match (ram_path, ram_mount_root) {
    (Some(rp), Some(root)) => {
      let (ok, reason) = kg_check_tmpfs_eligible(
        root,
        estimated_bytes,
        workspace_ram_cap,
        expected_dev_id,
        mount_stat_override,
      )
      if !ok {
        return Ok({
          db: ssd_db,
          storage_origin: SsdAuthoritativeFallback,
          fallback_reason: reason,
        })
      }
      if !is_file(rp) || is_symlink(rp) {
        return Ok({
          db: ssd_db,
          storage_origin: SsdAuthoritativeFallback,
          fallback_reason: "ram_projection_absent_or_symlink",
        })
      }
      match sql_open(rp, read_only=true) {
        Err(_) =>
          Ok({
            db: ssd_db,
            storage_origin: SsdAuthoritativeFallback,
            fallback_reason: "ram_projection_open_failed",
          })
        Ok(ram_db) =>
          match kg_verify_schema(ram_db) {
            Err(_) => {
              ram_db.close()
              Ok({
                db: ssd_db,
                storage_origin: SsdAuthoritativeFallback,
                fallback_reason: "ram_projection_schema_invalid",
              })
            }
            Ok(_) =>
              // Never trust `kg_meta.graph_digest` alone (`Sol H10` / `Fable N1`):
              // recompute `compute_graph_digest` over actual tmpfs rows inside a
              // pinned read-only snapshot and compare against SSD's authoritative digest.
              match kg_verify_ram_rows_against_ssd_meta_map(ram_db, ssd_meta) {
                Err(_) => {
                  ram_db.close()
                  Ok({
                    db: ssd_db,
                    storage_origin: SsdAuthoritativeFallback,
                    fallback_reason: "ram_projection_digest_verification_failed",
                  })
                }
                Ok((true, _)) => {
                  ssd_db.close()
                  Ok({
                    db: ram_db,
                    storage_origin: RamTmpfsProjection,
                    fallback_reason: "",
                  })
                }
                Ok((false, mismatch_reason)) => {
                  ram_db.close()
                  Ok({
                    db: ssd_db,
                    storage_origin: SsdAuthoritativeFallback,
                    fallback_reason: mismatch_reason,
                  })
                }
              }
          }
      }
    }
    _ =>
      Ok({
        db: ssd_db,
        storage_origin: SsdAuthoritativeFallback,
        fallback_reason: "ram_projection_not_configured",
      })
  }
}

///|
/// Bootstraps a fresh tmpfs RAM projection from a verified SSD database using
/// SQLite's Online Backup API, checking mount eligibility first (`SRC-038`).
pub fn kg_bootstrap_ram_from_ssd(
  ssd_db : SqlDb,
  ram_db_path : String,
  ram_mount_root : String,
  workspace_ram_cap? : Int64 = DEFAULT_WORKSPACE_RAM_CAP_BYTES,
  expected_dev_id? : Int64? = None,
  mount_stat_override? : MountStat? = None,
) -> Result[KgProjectionOpenResult, DreamscapeError] {
  let ssd_size = file_size(ssd_db.path)
  // Reserve 2x DB size for WAL + SHM + staging overhead.
  let needed = if ssd_size > 0L { ssd_size * 2L } else { 4_194_304L }
  let (ok, reason) = kg_check_tmpfs_eligible(
    ram_mount_root,
    needed,
    workspace_ram_cap,
    expected_dev_id,
    mount_stat_override,
  )
  if !ok {
    let fallback_db = match sql_open(ssd_db.path, read_only=true) {
      Err(e) => return Err(e)
      Ok(d) => d
    }
    match kg_verify_schema(fallback_db) {
      Err(e) => {
        fallback_db.close()
        return Err(e)
      }
      Ok(_) => ()
    }
    return Ok({
      db: fallback_db,
      storage_origin: SsdAuthoritativeFallback,
      fallback_reason: reason,
    })
  }
  match kg_export_portable_snapshot(ssd_db, ram_db_path) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ram_db = match sql_open(ram_db_path, read_only=false) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  match kg_init_schema(ram_db, mode=RamTmpfs) {
    Err(e) => {
      ram_db.close()
      return Err(e)
    }
    Ok(_) => ()
  }
  Ok({
    db: ram_db,
    storage_origin: RamTmpfsProjection,
    fallback_reason: "",
  })
}

// ============================================================================
// Metadata, Canonical Digests & RAM<->SSD Parity Verification (`SRC-038`)
// ============================================================================

///|
pub fn kg_read_meta(
  db : SqlDb,
  workspace_id : String,
) -> Result[KgMeta?, DreamscapeError] {
  let st = match
    db.prepare(
      "SELECT workspace_id, generation, graph_digest, ontology_version, ranking_profile FROM kg_meta WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st.finalize()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rc = st.step()
  if rc == SQLITE_ROW {
    Ok(
      Some({
        workspace_id: st.col_text(0),
        generation: st.col_int64(1),
        graph_digest: st.col_text(2),
        ontology_version: st.col_int64(3),
        ranking_profile: st.col_text(4),
      }),
    )
  } else if rc == SQLITE_DONE {
    Ok(None)
  } else {
    Err(StorageError("failed to read kg_meta: " + db.errmsg()))
  }
}

///|
/// Computes a deterministic SHA-256 digest over a `KgSnapshotImport` source payload
/// for source-digest verification before admission (`SRC-038`).
pub fn compute_import_source_digest(snapshot : KgSnapshotImport) -> String {
  let sb = StringBuilder()
  sb.write_string("KG_IMPORT_V1\n")
  sb.write_string("ws=" + snapshot.workspace_id + "\n")
  sb.write_string("sv=" + snapshot.schema_version.to_string() + "\n")
  sb.write_string("ov=" + snapshot.ontology_version.to_string() + "\n")
  sb.write_string("rp=" + snapshot.ranking_profile + "\n")

  let nlines : Array[String] = []
  for n in snapshot.nodes {
    nlines.push(
      "N|" + n.node_id + "|" + n.kind + "|" + n.label + "|" +
      kg_opt_str_digest(n.community_id) + "|" + kg_double_digest_key(n.god_rank) +
      "|" + n.source_id + "|" + n.source_rev,
    )
  }
  nlines.sort()
  for line in nlines {
    sb.write_string(line + "\n")
  }

  let elines : Array[String] = []
  for e in snapshot.edges {
    elines.push(
      "E|" + e.src_id + "|" + e.rel + "|" + e.dst_id + "|" + e.source_id + "|" +
      e.source_rev,
    )
  }
  elines.sort()
  for line in elines {
    sb.write_string(line + "\n")
  }

  let clines : Array[String] = []
  for c in snapshot.classes {
    let ep = c.extra_parents.copy()
    ep.sort()
    let ep_sb = StringBuilder()
    for p in ep {
      ep_sb.write_string(p + ",")
    }
    clines.push(
      "C|" + c.class_id + "|" + kg_opt_str_digest(c.parent_class_id) + "|" +
      ep_sb.to_string(),
    )
  }
  clines.sort()
  for line in clines {
    sb.write_string(line + "\n")
  }

  let dlines : Array[String] = []
  for d in snapshot.disjoint {
    let (a, b) = kg_canon_pair(d.class_a, d.class_b)
    dlines.push("D|" + a + "|" + b)
  }
  dlines.sort()
  for line in dlines {
    sb.write_string(line + "\n")
  }

  let rlines : Array[String] = []
  for r in snapshot.relations {
    rlines.push(
      "R|" + r.rel_name + "|" + r.domain_class + "|" + r.range_class + "|" +
      r.min_card.to_string() + "|" + r.max_card.to_string(),
    )
  }
  rlines.sort()
  for line in rlines {
    sb.write_string(line + "\n")
  }

  let plines : Array[String] = []
  for p in snapshot.properties {
    plines.push(
      "P|" + p.class_id + "|" + p.prop_name + "|" + p.value_type + "|" +
      p.min_card.to_string() + "|" + p.max_card.to_string(),
    )
  }
  plines.sort()
  for line in plines {
    sb.write_string(line + "\n")
  }

  let tlines : Array[String] = []
  for t in snapshot.entity_types {
    tlines.push("T|" + t.entity_id + "|" + t.class_id)
  }
  tlines.sort()
  for line in tlines {
    sb.write_string(line + "\n")
  }

  let eplines : Array[String] = []
  for ep in snapshot.entity_props {
    eplines.push(
      "EP|" + ep.entity_id + "|" + ep.prop_name + "|" + ep.prop_value + "|" +
      ep.value_type,
    )
  }
  eplines.sort()
  for line in eplines {
    sb.write_string(line + "\n")
  }

  sha256_hex(sb.to_string())
}

///|
/// Computes a deterministic SHA-256 digest of a `KgDeltaBatch` payload for
/// idempotent replay detection vs conflicting delta_id reuse (`SRC-043`).
pub fn compute_delta_payload_digest(delta : KgDeltaBatch) -> String {
  let sb = StringBuilder()
  sb.write_string("KG_DELTA_V1\n")
  sb.write_string("ws=" + delta.workspace_id + "\n")
  sb.write_string("base=" + delta.expected_base_generation.to_string() + "\n")
  match delta.new_ontology_version {
    Some(v) => sb.write_string("ov=" + v.to_string() + "\n")
    None => sb.write_string("ov=KEEP\n")
  }
  sb.write_string("rp=" + kg_opt_str_digest(delta.ranking_profile) + "\n")

  let dn = delta.delete_nodes.copy()
  dn.sort()
  for x in dn {
    sb.write_string("-N|" + x + "\n")
  }
  let de : Array[String] = []
  for e in delta.delete_edges {
    de.push("-E|" + e.0 + "|" + e.1 + "|" + e.2)
  }
  de.sort()
  for x in de {
    sb.write_string(x + "\n")
  }
  let dc = delta.delete_classes.copy()
  dc.sort()
  for x in dc {
    sb.write_string("-C|" + x + "\n")
  }
  let dsc : Array[String] = []
  for e in delta.delete_subclass_edges {
    dsc.push("-SC|" + e.0 + "|" + e.1)
  }
  dsc.sort()
  for x in dsc {
    sb.write_string(x + "\n")
  }
  let dd : Array[String] = []
  for e in delta.delete_disjoint {
    let (a, b) = kg_canon_pair(e.0, e.1)
    dd.push("-D|" + a + "|" + b)
  }
  dd.sort()
  for x in dd {
    sb.write_string(x + "\n")
  }
  let dr = delta.delete_relations.copy()
  dr.sort()
  for x in dr {
    sb.write_string("-R|" + x + "\n")
  }
  let dp : Array[String] = []
  for e in delta.delete_properties {
    dp.push("-P|" + e.0 + "|" + e.1)
  }
  dp.sort()
  for x in dp {
    sb.write_string(x + "\n")
  }
  let dt : Array[String] = []
  for e in delta.delete_entity_types {
    dt.push("-T|" + e.0 + "|" + e.1)
  }
  dt.sort()
  for x in dt {
    sb.write_string(x + "\n")
  }
  let dep : Array[String] = []
  for e in delta.delete_entity_props {
    dep.push("-EP|" + e.0 + "|" + e.1 + "|" + e.2)
  }
  dep.sort()
  for x in dep {
    sb.write_string(x + "\n")
  }

  let un : Array[String] = []
  for n in delta.upsert_nodes {
    un.push(
      "+N|" + n.node_id + "|" + n.kind + "|" + n.label + "|" +
      kg_opt_str_digest(n.community_id) + "|" + kg_double_digest_key(n.god_rank) +
      "|" + n.source_id + "|" + n.source_rev,
    )
  }
  un.sort()
  for x in un {
    sb.write_string(x + "\n")
  }
  let ue : Array[String] = []
  for e in delta.upsert_edges {
    ue.push(
      "+E|" + e.src_id + "|" + e.rel + "|" + e.dst_id + "|" + e.source_id + "|" +
      e.source_rev,
    )
  }
  ue.sort()
  for x in ue {
    sb.write_string(x + "\n")
  }
  let uc : Array[String] = []
  for c in delta.upsert_classes {
    let ep = c.extra_parents.copy()
    ep.sort()
    let ep_sb = StringBuilder()
    for p in ep {
      ep_sb.write_string(p + ",")
    }
    uc.push(
      "+C|" + c.class_id + "|" + kg_opt_str_digest(c.parent_class_id) + "|" +
      ep_sb.to_string(),
    )
  }
  uc.sort()
  for x in uc {
    sb.write_string(x + "\n")
  }
  let usc : Array[String] = []
  for e in delta.upsert_subclass_edges {
    usc.push("+SC|" + e.0 + "|" + e.1)
  }
  usc.sort()
  for x in usc {
    sb.write_string(x + "\n")
  }
  let ud : Array[String] = []
  for d in delta.upsert_disjoint {
    let (a, b) = kg_canon_pair(d.class_a, d.class_b)
    ud.push("+D|" + a + "|" + b)
  }
  ud.sort()
  for x in ud {
    sb.write_string(x + "\n")
  }
  let ur : Array[String] = []
  for r in delta.upsert_relations {
    ur.push(
      "+R|" + r.rel_name + "|" + r.domain_class + "|" + r.range_class + "|" +
      r.min_card.to_string() + "|" + r.max_card.to_string(),
    )
  }
  ur.sort()
  for x in ur {
    sb.write_string(x + "\n")
  }
  let up : Array[String] = []
  for p in delta.upsert_properties {
    up.push(
      "+P|" + p.class_id + "|" + p.prop_name + "|" + p.value_type + "|" +
      p.min_card.to_string() + "|" + p.max_card.to_string(),
    )
  }
  up.sort()
  for x in up {
    sb.write_string(x + "\n")
  }
  let ut : Array[String] = []
  for t in delta.upsert_entity_types {
    ut.push("+T|" + t.entity_id + "|" + t.class_id)
  }
  ut.sort()
  for x in ut {
    sb.write_string(x + "\n")
  }
  let uep : Array[String] = []
  for ep in delta.upsert_entity_props {
    uep.push(
      "+EP|" + ep.entity_id + "|" + ep.prop_name + "|" + ep.prop_value + "|" +
      ep.value_type,
    )
  }
  uep.sort()
  for x in uep {
    sb.write_string(x + "\n")
  }

  sha256_hex(sb.to_string())
}

///|
fn kg_digest_write_field(sb : StringBuilder, tag : String, val : String) -> Unit {
  let byte_len = str_to_utf8(val).length()
  sb.write_string(tag)
  sb.write_string(":")
  sb.write_string(byte_len.to_string())
  sb.write_string(":")
  sb.write_string(val)
  sb.write_string(";")
}

///|
fn kg_digest_write_opt_field(
  sb : StringBuilder,
  tag : String,
  val : String?,
) -> Unit {
  match val {
    None => {
      sb.write_string(tag)
      sb.write_string(":NONE;")
    }
    Some(s) => {
      let byte_len = str_to_utf8(s).length()
      sb.write_string(tag)
      sb.write_string(":SOME:")
      sb.write_string(byte_len.to_string())
      sb.write_string(":")
      sb.write_string(s)
      sb.write_string(";")
    }
  }
}

///|
fn kg_digest_write_opt_double_field(
  sb : StringBuilder,
  tag : String,
  val : Double?,
) -> Unit {
  match val {
    None => {
      sb.write_string(tag)
      sb.write_string(":NONE;")
    }
    Some(r) => {
      let key = kg_double_digest_key(Some(r))
      sb.write_string(tag)
      sb.write_string(":SOME:")
      sb.write_string(key.length().to_string())
      sb.write_string(":")
      sb.write_string(key)
      sb.write_string(";")
    }
  }
}

///|
fn kg_digest_write_int64_field(
  sb : StringBuilder,
  tag : String,
  val : Int64,
) -> Unit {
  let s = val.to_string()
  sb.write_string(tag)
  sb.write_string(":")
  sb.write_string(s.length().to_string())
  sb.write_string(":")
  sb.write_string(s)
  sb.write_string(";")
}

///|
/// Computes the canonical SHA-256 `graph_digest` over all normalized KG and
/// ontology tables for a workspace (`SRC-038`, `SRC-043`, `Sol New Blocker 2`).
/// Uses injective length-prefixed framing (`<tag>:<byte_len>:<value>;`) for
/// every variable-length string field so no two distinct row sets can serialize
/// to the same byte stream. Identical across SSD WAL and tmpfs WAL projections
/// holding the same state.
pub fn compute_graph_digest(
  db : SqlDb,
  workspace_id : String,
) -> Result[String, DreamscapeError] {
  let sb = StringBuilder()
  sb.write_string("KG_GRAPH_DIGEST_V2;")
  kg_digest_write_field(sb, "ws", workspace_id)
  sb.write_string("\n")

  // 1. kg_nodes
  sb.write_string("SEC:N\n")
  let st_n = match
    db.prepare(
      "SELECT node_id, kind, label, community_id, god_rank, source_id, source_rev, trust_class FROM kg_nodes WHERE workspace_id = ?1 ORDER BY node_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_n.finalize()
  match st_n.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_n.step()
    if rc == SQLITE_ROW {
      let comm : String? = if st_n.col_is_null(3) {
        None
      } else {
        Some(st_n.col_text(3))
      }
      let rank : Double? = if st_n.col_is_null(4) {
        None
      } else {
        Some(st_n.col_double(4))
      }
      sb.write_string("ROW:N;")
      kg_digest_write_field(sb, "id", st_n.col_text(0))
      kg_digest_write_field(sb, "k", st_n.col_text(1))
      kg_digest_write_field(sb, "l", st_n.col_text(2))
      kg_digest_write_opt_field(sb, "c", comm)
      kg_digest_write_opt_double_field(sb, "r", rank)
      kg_digest_write_field(sb, "si", st_n.col_text(5))
      kg_digest_write_field(sb, "sr", st_n.col_text(6))
      kg_digest_write_field(sb, "tc", st_n.col_text(7))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("digest scan kg_nodes failed: " + db.errmsg()))
    }
  }
  sb.write_string("END_SEC:N\n")

  // 2. kg_edges
  sb.write_string("SEC:E\n")
  let st_e = match
    db.prepare(
      "SELECT src_id, rel, dst_id, source_id, source_rev, trust_class FROM kg_edges WHERE workspace_id = ?1 ORDER BY src_id ASC, rel ASC, dst_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_e.finalize()
  match st_e.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_e.step()
    if rc == SQLITE_ROW {
      sb.write_string("ROW:E;")
      kg_digest_write_field(sb, "s", st_e.col_text(0))
      kg_digest_write_field(sb, "r", st_e.col_text(1))
      kg_digest_write_field(sb, "d", st_e.col_text(2))
      kg_digest_write_field(sb, "si", st_e.col_text(3))
      kg_digest_write_field(sb, "sr", st_e.col_text(4))
      kg_digest_write_field(sb, "tc", st_e.col_text(5))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("digest scan kg_edges failed: " + db.errmsg()))
    }
  }
  sb.write_string("END_SEC:E\n")

  // 3. ont_classes
  sb.write_string("SEC:C\n")
  let st_c = match
    db.prepare(
      "SELECT class_id, parent_class_id, version, rank_cert FROM ont_classes WHERE workspace_id = ?1 ORDER BY class_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_c.finalize()
  match st_c.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_c.step()
    if rc == SQLITE_ROW {
      let parent : String? = if st_c.col_is_null(1) {
        None
      } else {
        Some(st_c.col_text(1))
      }
      sb.write_string("ROW:C;")
      kg_digest_write_field(sb, "c", st_c.col_text(0))
      kg_digest_write_opt_field(sb, "p", parent)
      kg_digest_write_int64_field(sb, "v", st_c.col_int64(2))
      kg_digest_write_int64_field(sb, "rk", st_c.col_int64(3))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("digest scan ont_classes failed: " + db.errmsg()))
    }
  }
  sb.write_string("END_SEC:C\n")

  // 4. ont_subclass_edges
  sb.write_string("SEC:SC\n")
  let st_sc = match
    db.prepare(
      "SELECT child_class_id, parent_class_id FROM ont_subclass_edges WHERE workspace_id = ?1 ORDER BY child_class_id ASC, parent_class_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_sc.finalize()
  match st_sc.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_sc.step()
    if rc == SQLITE_ROW {
      sb.write_string("ROW:SC;")
      kg_digest_write_field(sb, "ch", st_sc.col_text(0))
      kg_digest_write_field(sb, "pa", st_sc.col_text(1))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("digest scan ont_subclass_edges failed: " + db.errmsg()),
      )
    }
  }
  sb.write_string("END_SEC:SC\n")

  // 5. ont_disjoint
  sb.write_string("SEC:D\n")
  let st_d = match
    db.prepare(
      "SELECT class_a, class_b FROM ont_disjoint WHERE workspace_id = ?1 ORDER BY class_a ASC, class_b ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_d.finalize()
  match st_d.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_d.step()
    if rc == SQLITE_ROW {
      sb.write_string("ROW:D;")
      kg_digest_write_field(sb, "a", st_d.col_text(0))
      kg_digest_write_field(sb, "b", st_d.col_text(1))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("digest scan ont_disjoint failed: " + db.errmsg()))
    }
  }
  sb.write_string("END_SEC:D\n")

  // 6. ont_relations
  sb.write_string("SEC:R\n")
  let st_r = match
    db.prepare(
      "SELECT rel_name, domain_class, range_class, min_card, max_card FROM ont_relations WHERE workspace_id = ?1 ORDER BY rel_name ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_r.finalize()
  match st_r.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_r.step()
    if rc == SQLITE_ROW {
      sb.write_string("ROW:R;")
      kg_digest_write_field(sb, "rn", st_r.col_text(0))
      kg_digest_write_field(sb, "dc", st_r.col_text(1))
      kg_digest_write_field(sb, "rc", st_r.col_text(2))
      kg_digest_write_int64_field(sb, "mn", st_r.col_int64(3))
      kg_digest_write_int64_field(sb, "mx", st_r.col_int64(4))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("digest scan ont_relations failed: " + db.errmsg()),
      )
    }
  }
  sb.write_string("END_SEC:R\n")

  // 7. ont_properties
  sb.write_string("SEC:P\n")
  let st_p = match
    db.prepare(
      "SELECT class_id, prop_name, value_type, min_card, max_card FROM ont_properties WHERE workspace_id = ?1 ORDER BY class_id ASC, prop_name ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_p.finalize()
  match st_p.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_p.step()
    if rc == SQLITE_ROW {
      sb.write_string("ROW:P;")
      kg_digest_write_field(sb, "c", st_p.col_text(0))
      kg_digest_write_field(sb, "pn", st_p.col_text(1))
      kg_digest_write_field(sb, "vt", st_p.col_text(2))
      kg_digest_write_int64_field(sb, "mn", st_p.col_int64(3))
      kg_digest_write_int64_field(sb, "mx", st_p.col_int64(4))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("digest scan ont_properties failed: " + db.errmsg()),
      )
    }
  }
  sb.write_string("END_SEC:P\n")

  // 8. ont_entity_types
  sb.write_string("SEC:T\n")
  let st_t = match
    db.prepare(
      "SELECT entity_id, class_id FROM ont_entity_types WHERE workspace_id = ?1 ORDER BY entity_id ASC, class_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_t.finalize()
  match st_t.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_t.step()
    if rc == SQLITE_ROW {
      sb.write_string("ROW:T;")
      kg_digest_write_field(sb, "e", st_t.col_text(0))
      kg_digest_write_field(sb, "c", st_t.col_text(1))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("digest scan ont_entity_types failed: " + db.errmsg()),
      )
    }
  }
  sb.write_string("END_SEC:T\n")

  // 9. ont_entity_props
  sb.write_string("SEC:EP\n")
  let st_ep = match
    db.prepare(
      "SELECT entity_id, prop_name, prop_value, value_type FROM ont_entity_props WHERE workspace_id = ?1 ORDER BY entity_id ASC, prop_name ASC, prop_value ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_ep.finalize()
  match st_ep.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_ep.step()
    if rc == SQLITE_ROW {
      sb.write_string("ROW:EP;")
      kg_digest_write_field(sb, "e", st_ep.col_text(0))
      kg_digest_write_field(sb, "pn", st_ep.col_text(1))
      kg_digest_write_field(sb, "pv", st_ep.col_text(2))
      kg_digest_write_field(sb, "vt", st_ep.col_text(3))
      sb.write_string("\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("digest scan ont_entity_props failed: " + db.errmsg()),
      )
    }
  }
  sb.write_string("END_SEC:EP\n")

  Ok(sha256_hex(sb.to_string()))
}

///|
/// Computes the legacy V1 pipe-delimited `graph_digest` strictly for verifying
/// pre-V2 KG databases during upgrade/hydration (`Sol Confirm3 Medium 1`).
/// New writes and RAM projections always use V2 (`compute_graph_digest`).
pub fn compute_graph_digest_v1_legacy(
  db : SqlDb,
  workspace_id : String,
) -> Result[String, DreamscapeError] {
  let sb = StringBuilder()
  sb.write_string("KG_GRAPH_DIGEST_V1\nws=" + workspace_id + "\n")

  // 1. kg_nodes
  let st_n = match
    db.prepare(
      "SELECT node_id, kind, label, community_id, god_rank, source_id, source_rev, trust_class FROM kg_nodes WHERE workspace_id = ?1 ORDER BY node_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_n.finalize()
  match st_n.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_n.step()
    if rc == SQLITE_ROW {
      let comm : String? = if st_n.col_is_null(3) {
        None
      } else {
        Some(st_n.col_text(3))
      }
      let rank : Double? = if st_n.col_is_null(4) {
        None
      } else {
        Some(st_n.col_double(4))
      }
      sb.write_string(
        "N|" + st_n.col_text(0) + "|" + st_n.col_text(1) + "|" + st_n.col_text(2) +
        "|" + kg_opt_str_digest(comm) + "|" + kg_double_digest_key(rank) + "|" +
        st_n.col_text(5) + "|" + st_n.col_text(6) + "|" + st_n.col_text(7) + "\n",
      )
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("legacy v1 digest scan kg_nodes failed: " + db.errmsg()))
    }
  }

  // 2. kg_edges
  let st_e = match
    db.prepare(
      "SELECT src_id, rel, dst_id, source_id, source_rev, trust_class FROM kg_edges WHERE workspace_id = ?1 ORDER BY src_id ASC, rel ASC, dst_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_e.finalize()
  match st_e.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_e.step()
    if rc == SQLITE_ROW {
      sb.write_string(
        "E|" + st_e.col_text(0) + "|" + st_e.col_text(1) + "|" + st_e.col_text(2) +
        "|" + st_e.col_text(3) + "|" + st_e.col_text(4) + "|" + st_e.col_text(5) +
        "\n",
      )
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("legacy v1 digest scan kg_edges failed: " + db.errmsg()))
    }
  }

  // 3. ont_classes
  let st_c = match
    db.prepare(
      "SELECT class_id, parent_class_id, version, rank_cert FROM ont_classes WHERE workspace_id = ?1 ORDER BY class_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_c.finalize()
  match st_c.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_c.step()
    if rc == SQLITE_ROW {
      let parent : String? = if st_c.col_is_null(1) {
        None
      } else {
        Some(st_c.col_text(1))
      }
      sb.write_string(
        "C|" + st_c.col_text(0) + "|" + kg_opt_str_digest(parent) + "|" +
        st_c.col_int64(2).to_string() + "|" + st_c.col_int64(3).to_string() + "\n",
      )
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("legacy v1 digest scan ont_classes failed: " + db.errmsg()))
    }
  }

  // 4. ont_subclass_edges
  let st_sc = match
    db.prepare(
      "SELECT child_class_id, parent_class_id FROM ont_subclass_edges WHERE workspace_id = ?1 ORDER BY child_class_id ASC, parent_class_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_sc.finalize()
  match st_sc.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_sc.step()
    if rc == SQLITE_ROW {
      sb.write_string("SC|" + st_sc.col_text(0) + "|" + st_sc.col_text(1) + "\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("legacy v1 digest scan ont_subclass_edges failed: " + db.errmsg()),
      )
    }
  }

  // 5. ont_disjoint
  let st_d = match
    db.prepare(
      "SELECT class_a, class_b FROM ont_disjoint WHERE workspace_id = ?1 ORDER BY class_a ASC, class_b ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_d.finalize()
  match st_d.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_d.step()
    if rc == SQLITE_ROW {
      sb.write_string("D|" + st_d.col_text(0) + "|" + st_d.col_text(1) + "\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("legacy v1 digest scan ont_disjoint failed: " + db.errmsg()))
    }
  }

  // 6. ont_relations
  let st_r = match
    db.prepare(
      "SELECT rel_name, domain_class, range_class, min_card, max_card FROM ont_relations WHERE workspace_id = ?1 ORDER BY rel_name ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_r.finalize()
  match st_r.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_r.step()
    if rc == SQLITE_ROW {
      sb.write_string(
        "R|" + st_r.col_text(0) + "|" + st_r.col_text(1) + "|" + st_r.col_text(2) +
        "|" + st_r.col_int64(3).to_string() + "|" + st_r.col_int64(4).to_string() +
        "\n",
      )
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("legacy v1 digest scan ont_relations failed: " + db.errmsg()),
      )
    }
  }

  // 7. ont_properties
  let st_p = match
    db.prepare(
      "SELECT class_id, prop_name, value_type, min_card, max_card FROM ont_properties WHERE workspace_id = ?1 ORDER BY class_id ASC, prop_name ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_p.finalize()
  match st_p.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_p.step()
    if rc == SQLITE_ROW {
      sb.write_string(
        "P|" + st_p.col_text(0) + "|" + st_p.col_text(1) + "|" + st_p.col_text(2) +
        "|" + st_p.col_int64(3).to_string() + "|" + st_p.col_int64(4).to_string() +
        "\n",
      )
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("legacy v1 digest scan ont_properties failed: " + db.errmsg()),
      )
    }
  }

  // 8. ont_entity_types
  let st_t = match
    db.prepare(
      "SELECT entity_id, class_id FROM ont_entity_types WHERE workspace_id = ?1 ORDER BY entity_id ASC, class_id ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_t.finalize()
  match st_t.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_t.step()
    if rc == SQLITE_ROW {
      sb.write_string("T|" + st_t.col_text(0) + "|" + st_t.col_text(1) + "\n")
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("legacy v1 digest scan ont_entity_types failed: " + db.errmsg()),
      )
    }
  }

  // 9. ont_entity_props
  let st_ep = match
    db.prepare(
      "SELECT entity_id, prop_name, prop_value, value_type FROM ont_entity_props WHERE workspace_id = ?1 ORDER BY entity_id ASC, prop_name ASC, prop_value ASC;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_ep.finalize()
  match st_ep.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_ep.step()
    if rc == SQLITE_ROW {
      sb.write_string(
        "EP|" + st_ep.col_text(0) + "|" + st_ep.col_text(1) + "|" +
        st_ep.col_text(2) + "|" + st_ep.col_text(3) + "\n",
      )
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("legacy v1 digest scan ont_entity_props failed: " + db.errmsg()),
      )
    }
  }

  Ok(sha256_hex(sb.to_string()))
}

///|
/// Verifies `kg_meta.graph_digest` against V2 (`compute_graph_digest`) or legacy V1
/// (`compute_graph_digest_v1_legacy`) inside an atomic transaction (`Sol Confirm3 Medium 1`).
/// If the stored digest is a valid legacy V1 digest, upgrades `kg_meta.graph_digest` to V2
/// in-place and returns `Ok((true, v2_digest))`. If already V2, returns `Ok((false, v2_digest))`.
/// Fails closed with `CorruptStorage` if neither V2 nor legacy V1 matches.
pub fn kg_upgrade_legacy_v1_digest_in_tx(
  db : SqlDb,
  workspace_id : String,
) -> Result[(Bool, String), DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(InvalidInput("workspace_id must be non-empty"))
  }
  match db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let fail = fn(e : DreamscapeError) -> Result[(Bool, String), DreamscapeError] {
    ignore(db.exec("ROLLBACK;"))
    Err(e)
  }
  let meta = match kg_read_meta(db, workspace_id) {
    Err(e) => return fail(e)
    Ok(None) =>
      return fail(
        CorruptStorage("missing kg_meta row for workspace '" + workspace_id + "'"),
      )
    Ok(Some(m)) => m
  }
  let v2 = match compute_graph_digest(db, workspace_id) {
    Err(e) => return fail(e)
    Ok(d) => d
  }
  if constant_time_eq_str(meta.graph_digest, v2) {
    ignore(db.exec("COMMIT;"))
    return Ok((false, v2))
  }
  let v1 = match compute_graph_digest_v1_legacy(db, workspace_id) {
    Err(e) => return fail(e)
    Ok(d) => d
  }
  if !constant_time_eq_str(meta.graph_digest, v1) {
    return fail(
      CorruptStorage(
        "kg_meta graph_digest for workspace '" +
        workspace_id +
        "' matches neither V2 nor legacy V1 digest",
      ),
    )
  }
  let upd = match
    db.prepare("UPDATE kg_meta SET graph_digest = ?1 WHERE workspace_id = ?2;") {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  defer upd.finalize()
  match upd.bind_text(1, v2) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }
  match upd.bind_text(2, workspace_id) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }
  if upd.step() != SQLITE_DONE {
    return fail(
      StorageError("failed to upgrade kg_meta graph_digest to V2: " + db.errmsg()),
    )
  }
  match db.exec("COMMIT;") {
    Err(e) => return fail(e)
    Ok(_) => Ok((true, v2))
  }
}

///|
fn kg_count_rows(
  db : SqlDb,
  table : String,
  workspace_id : String,
) -> Result[Int64, DreamscapeError] {
  let st = match
    db.prepare("SELECT COUNT(*) FROM " + table + " WHERE workspace_id = ?1;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st.finalize()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if st.step() == SQLITE_ROW {
    Ok(st.col_int64(0))
  } else {
    Err(StorageError("count rows failed for " + table))
  }
}

///|
/// Verifies exact RAM<->SSD parity across two SQLite snapshots (`SRC-038`, `SRC-043`).
pub fn kg_verify_snapshot_parity(
  db_a : SqlDb,
  db_b : SqlDb,
  workspace_id : String,
) -> Result[KgParityReport, DreamscapeError] {
  match kg_verify_schema(db_a) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match kg_verify_schema(db_b) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let meta_a = match kg_read_meta(db_a, workspace_id) {
    Err(e) => return Err(e)
    Ok(Some(m)) => m
    Ok(None) => return Err(CorruptStorage("missing kg_meta in snapshot A"))
  }
  let meta_b = match kg_read_meta(db_b, workspace_id) {
    Err(e) => return Err(e)
    Ok(Some(m)) => m
    Ok(None) => return Err(CorruptStorage("missing kg_meta in snapshot B"))
  }
  let digest_a = match compute_graph_digest(db_a, workspace_id) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  let digest_b = match compute_graph_digest(db_b, workspace_id) {
    Err(e) => return Err(e)
    Ok(d) => d
  }
  let nc_a = match kg_count_rows(db_a, "kg_nodes", workspace_id) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  let nc_b = match kg_count_rows(db_b, "kg_nodes", workspace_id) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  let ec_a = match kg_count_rows(db_a, "kg_edges", workspace_id) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  let ec_b = match kg_count_rows(db_b, "kg_edges", workspace_id) {
    Err(e) => return Err(e)
    Ok(c) => c
  }
  let equal = meta_a.generation == meta_b.generation &&
    meta_a.ontology_version == meta_b.ontology_version &&
    meta_a.ranking_profile == meta_b.ranking_profile &&
    constant_time_eq_str(meta_a.graph_digest, digest_a) &&
    constant_time_eq_str(meta_b.graph_digest, digest_b) &&
    constant_time_eq_str(digest_a, digest_b) &&
    nc_a == nc_b &&
    ec_a == ec_b
  Ok({
    workspace_id,
    equal,
    generation_a: meta_a.generation,
    generation_b: meta_b.generation,
    digest_a,
    digest_b,
    node_count_a: nc_a,
    node_count_b: nc_b,
    edge_count_a: ec_a,
    edge_count_b: ec_b,
  })
}

///|
/// Converts a structured Graphify artifact into a `KgSnapshotImport` (`SRC-038`).
pub fn graphify_artifact_to_snapshot(
  artifact : GraphifyArtifact,
) -> KgSnapshotImport {
  let nodes : Array[KgNodeInput] = []
  let entity_types : Array[OntEntityTypeInput] = []
  for gn in artifact.nodes {
    let source_id = if gn.source_line > 0 {
      gn.source_file + ":" + gn.source_line.to_string()
    } else {
      gn.source_file
    }
    nodes.push({
      node_id: gn.id,
      kind: gn.kind,
      label: gn.label,
      community_id: gn.community,
      god_rank: gn.god_rank,
      source_id,
      source_rev: gn.source_rev,
      trust_class: UntrustedEvidence,
    })
    for cid in gn.classes {
      entity_types.push({ entity_id: gn.id, class_id: cid })
    }
  }
  let edges : Array[KgEdgeInput] = []
  for ge in artifact.edges {
    let source_id = if ge.source_line > 0 {
      ge.source_file + ":" + ge.source_line.to_string()
    } else {
      ge.source_file
    }
    edges.push({
      src_id: ge.source,
      rel: ge.relation,
      dst_id: ge.target,
      source_id,
      source_rev: ge.source_rev,
      trust_class: UntrustedEvidence,
    })
  }
  {
    workspace_id: artifact.workspace_id,
    schema_version: artifact.schema_version,
    expected_source_digest: None,
    ontology_version: artifact.ontology_version,
    ranking_profile: artifact.ranking_profile,
    nodes,
    edges,
    classes: artifact.classes,
    disjoint: artifact.disjoint,
    relations: artifact.relations,
    properties: artifact.properties,
    entity_types,
    entity_props: artifact.entity_props,
  }
}

// ============================================================================
// Closed-World Ontology & Acyclic Taxonomy Validator (`SRC-039`)
// ============================================================================

///|
/// Runs an untruncated SQLite `WITH RECURSIVE` vertex-deduplicated reachability check
/// from `dst` back to `src` across ALL existing + proposed edges in the given hierarchy.
/// Returns `Err(CycleDetected(...))` if `src` is reachable from `dst`, or
/// `Err(OntologyValidationFailed("UNRESOLVED_VALIDATION: ..."))` if the work budget is exceeded.
fn kg_cte_check_reachability_cycle(
  db : SqlDb,
  workspace_id : String,
  hierarchy : String,
  src : String,
  dst : String,
  work_used : Ref[Int],
  work_budget : Int,
) -> Result[Unit, DreamscapeError] {
  if src == dst {
    return Err(
      CycleDetected(
        "self-loop detected in " + hierarchy + " hierarchy at '" + src + "'",
      ),
    )
  }
  match kg_consume_work(work_used, work_budget, 1, hierarchy + " cte start") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let rem = work_budget - work_used.val
  if rem <= 0 {
    return Err(
      OntologyValidationFailed(
        "UNRESOLVED_VALIDATION: no remaining work budget for " +
        hierarchy +
        " cycle check",
      ),
    )
  }
  let sql = if hierarchy == "subClassOf" {
    "WITH RECURSIVE reach(node) AS (" +
    " SELECT ?2" +
    " UNION" +
    " SELECT e.dst FROM (" +
    "   SELECT child_class_id AS src, parent_class_id AS dst FROM ont_subclass_edges WHERE workspace_id = ?1" +
    "   UNION" +
    "   SELECT src_id AS src, dst_id AS dst FROM kg_edges WHERE workspace_id = ?1 AND rel = 'subClassOf'" +
    " ) AS e JOIN reach r ON e.src = r.node" +
    ") SELECT node FROM reach LIMIT ?3;"
  } else {
    "WITH RECURSIVE reach(node) AS (" +
    " SELECT ?2" +
    " UNION" +
    " SELECT e.dst_id FROM kg_edges e JOIN reach r ON e.src_id = r.node" +
    "  WHERE e.workspace_id = ?1 AND e.rel = 'partOf'" +
    ") SELECT node FROM reach LIMIT ?3;"
  }
  let st = match db.prepare(sql) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st.finalize()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(2, dst) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_int64(3, (rem + 1).to_int64()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut seen = 0
  while true {
    let rc = st.step()
    if rc == SQLITE_ROW {
      let reached = st.col_text(0)
      seen = seen + 1
      if reached == src {
        return Err(
          CycleDetected(
            "cycle detected in " +
            hierarchy +
            " hierarchy: edge '" +
            src +
            "' -> '" +
            dst +
            "' closes a directed cycle",
          ),
        )
      }
      if seen > rem {
        return Err(
          OntologyValidationFailed(
            "UNRESOLVED_VALIDATION: " +
            hierarchy +
            " reachability exceeded work budget (" +
            work_budget.to_string() +
            ")",
          ),
        )
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("recursive CTE cycle check failed: " + db.errmsg()),
      )
    }
  }
  work_used.val = work_used.val + seen
  Ok(())
}

///|
/// Computes and verifies a topological rank certificate map over EVERY edge in a
/// hierarchy (`subClassOf` or `partOf`), invoking `@proofs.admit_taxonomy_rank_step`
/// on every single edge in scope (`SRC-039`).
fn kg_verify_hierarchy_rank_certificate(
  hierarchy : String,
  vertices : Array[String],
  edges : Array[(String, String)],
  explicit_ranks : Map[String, Int64],
  work_used : Ref[Int],
  work_budget : Int,
) -> Result[Map[String, Int64], DreamscapeError] {
  let out_adj : Map[String, Array[String]] = Map([])
  let in_deg : Map[String, Int] = Map([])
  let all_verts_set : Map[String, Bool] = Map([])
  for v in vertices {
    all_verts_set.set(v, true)
    if !in_deg.contains(v) {
      in_deg.set(v, 0)
    }
    if !out_adj.contains(v) {
      out_adj.set(v, [])
    }
  }
  for e in edges {
    let (u, v) = e
    if u == v {
      return Err(
        CycleDetected("self-loop in " + hierarchy + " rank verification: " + u),
      )
    }
    all_verts_set.set(u, true)
    all_verts_set.set(v, true)
    if !in_deg.contains(u) {
      in_deg.set(u, 0)
    }
    if !in_deg.contains(v) {
      in_deg.set(v, 0)
    }
    match out_adj.get(u) {
      Some(arr) => arr.push(v)
      None => out_adj.set(u, [v])
    }
    if !out_adj.contains(v) {
      out_adj.set(v, [])
    }
    let deg = match in_deg.get(v) {
      Some(d) => d
      None => 0
    }
    in_deg.set(v, deg + 1)
  }

  let all_verts : Array[String] = []
  all_verts_set.each(fn(k, _v) { all_verts.push(k) })
  all_verts.sort_by(kg_lex_cmp)

  // Kahn's topological sort -> deterministic minimal rank map
  let queue : Array[String] = []
  let computed_rank : Map[String, Int64] = Map([])
  for v in all_verts {
    computed_rank.set(v, 0L)
    if in_deg.get(v) == Some(0) {
      queue.push(v)
    }
  }
  let mut head = 0
  let mut processed = 0
  let mut max_rank = 0L
  while head < queue.length() {
    match kg_consume_work(work_used, work_budget, 1, hierarchy + " topo sort") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let u = queue[head]
    head = head + 1
    processed = processed + 1
    let ru = match computed_rank.get(u) {
      Some(r) => r
      None => 0L
    }
    match out_adj.get(u) {
      Some(nbrs) =>
        for v in nbrs {
          match
            kg_consume_work(work_used, work_budget, 1, hierarchy + " topo edge") {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
          let rv = match computed_rank.get(v) {
            Some(r) => r
            None => 0L
          }
          let cand = ru + 1L
          if cand > rv {
            computed_rank.set(v, cand)
            if cand > max_rank {
              max_rank = cand
            }
          }
          let nd = match in_deg.get(v) {
            Some(d) => d - 1
            None => 0
          }
          in_deg.set(v, nd)
          if nd == 0 {
            queue.push(v)
          }
        }
      None => ()
    }
  }

  if processed != all_verts.length() {
    return Err(
      CycleDetected(
        "topological rank certificate failed: cycle detected in " + hierarchy,
      ),
    )
  }

  // If the caller supplied explicit rank certificates, validate them; otherwise
  // use the verified topological rank map.
  let has_explicit = explicit_ranks.length() > 0
  let active_ranks : Map[String, Int64] = Map([])
  let mut active_bound = if max_rank < 1L { 1L } else { max_rank }
  if has_explicit {
    for v in all_verts {
      let r = match explicit_ranks.get(v) {
        Some(er) => er
        None =>
          match computed_rank.get(v) {
            Some(cr) => cr
            None => 0L
          }
      }
      if r < 0L {
        return Err(
          OntologyValidationFailed(
            "negative explicit rank_cert for " + v + " in " + hierarchy,
          ),
        )
      }
      if r > active_bound {
        active_bound = r
      }
      active_ranks.set(v, r)
    }
  } else {
    for v in all_verts {
      let r = match computed_rank.get(v) {
        Some(cr) => cr
        None => 0L
      }
      active_ranks.set(v, r)
    }
  }

  // Kernel-verified certificate check on EVERY edge in scope!
  for e in edges {
    let (src, dst) = e
    match kg_consume_work(work_used, work_budget, 1, hierarchy + " rank cert") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let sr = match active_ranks.get(src) {
      Some(r) => r
      None => -1L
    }
    let dr = match active_ranks.get(dst) {
      Some(r) => r
      None => -1L
    }
    if !@proofs.admit_taxonomy_rank_step(sr, dr, active_bound) {
      return Err(
        OntologyValidationFailed(
          "rank certificate rejected by admit_taxonomy_rank_step for " +
          hierarchy +
          " edge '" +
          src +
          "' (" +
          sr.to_string() +
          ") -> '" +
          dst +
          "' (" +
          dr.to_string() +
          ")",
        ),
      )
    }
  }
  Ok(active_ranks)
}

///|
/// Full atomic closed-world ontology + acyclic taxonomy validator (`SRC-039`).
/// Executed inside an open SQLite transaction BEFORE commit; any failure rolls back.
fn kg_validate_workspace_tx(
  db : SqlDb,
  workspace_id : String,
  added_subclass_edges : Array[(String, String)],
  added_partof_edges : Array[(String, String)],
  explicit_class_ranks : Map[String, Int64],
  work_budget : Int,
) -> Result[Unit, DreamscapeError] {
  let work_used : Ref[Int] = { val: 0 }

  // 1. Load all existing + proposed node IDs
  let node_set : Map[String, Bool] = Map([])
  let st_nodes = match
    db.prepare("SELECT node_id FROM kg_nodes WHERE workspace_id = ?1;") {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_nodes.finalize()
  match st_nodes.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_nodes.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load nodes") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      node_set.set(st_nodes.col_text(0), true)
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("validate load nodes failed: " + db.errmsg()))
    }
  }

  // 2. Load all classes
  let class_set : Map[String, Bool] = Map([])
  let class_list : Array[String] = []
  let class_primary_parent : Map[String, String] = Map([])
  let st_cls = match
    db.prepare(
      "SELECT class_id, parent_class_id FROM ont_classes WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_cls.finalize()
  match st_cls.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_cls.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load classes") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let cid = st_cls.col_text(0)
      class_set.set(cid, true)
      class_list.push(cid)
      if !st_cls.col_is_null(1) {
        let pid = st_cls.col_text(1)
        if pid.length() > 0 {
          class_primary_parent.set(cid, pid)
        }
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("validate load classes failed: " + db.errmsg()))
    }
  }

  // Check primary parents exist
  let mut missing_parent : String? = None
  class_primary_parent.each(fn(cid, pid) {
    if !class_set.contains(pid) && missing_parent is None {
      missing_parent = Some(
        "class '" + cid + "' references undefined parent class '" + pid + "'",
      )
    }
  })
  match missing_parent {
    Some(msg) => return Err(OntologyValidationFailed(msg))
    None => ()
  }

  // 3. Load ont_subclass_edges & check class existence
  let subclass_edges_all : Array[(String, String)] = []
  let subclass_parents : Map[String, Array[String]] = Map([])
  let st_sc = match
    db.prepare(
      "SELECT child_class_id, parent_class_id FROM ont_subclass_edges WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_sc.finalize()
  match st_sc.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_sc.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load subclass edges") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let ch = st_sc.col_text(0)
      let pa = st_sc.col_text(1)
      if !class_set.contains(ch) || !class_set.contains(pa) {
        return Err(
          OntologyValidationFailed(
            "subClassOf edge references undefined class: '" +
            ch +
            "' -> '" +
            pa +
            "'",
          ),
        )
      }
      subclass_edges_all.push((ch, pa))
      match subclass_parents.get(ch) {
        Some(arr) => arr.push(pa)
        None => subclass_parents.set(ch, [pa])
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("validate load subclass edges failed: " + db.errmsg()),
      )
    }
  }

  // 4. Load kg_edges, verify endpoints exist, collect kg_edges subClassOf & partOf
  let all_kg_edges : Array[(String, String, String)] = []
  let kg_subclass_edges : Array[(String, String)] = []
  let partof_edges_all : Array[(String, String)] = []
  let partof_verts_set : Map[String, Bool] = Map([])
  let st_edges = match
    db.prepare(
      "SELECT src_id, rel, dst_id FROM kg_edges WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_edges.finalize()
  match st_edges.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_edges.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load edges") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let src = st_edges.col_text(0)
      let rel = st_edges.col_text(1)
      let dst = st_edges.col_text(2)
      if !node_set.contains(src) || !node_set.contains(dst) {
        return Err(
          InvalidInput(
            "missing edge endpoint for (" +
            src +
            ", " +
            rel +
            ", " +
            dst +
            ")",
          ),
        )
      }
      all_kg_edges.push((src, rel, dst))
      if rel == "subClassOf" {
        kg_subclass_edges.push((src, dst))
      } else if rel == "partOf" {
        partof_edges_all.push((src, dst))
        partof_verts_set.set(src, true)
        partof_verts_set.set(dst, true)
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("validate load edges failed: " + db.errmsg()))
    }
  }

  // 5. DUAL ACYCLIC TAXONOMY CHECK FOR subClassOf AND partOf (`SRC-039`)
  // 5a. Untruncated SQLite WITH RECURSIVE vertex-deduplicated reachability check
  //     for EVERY added subClassOf edge and EVERY added partOf edge!
  for e in added_subclass_edges {
    match
      kg_cte_check_reachability_cycle(
        db,
        workspace_id,
        "subClassOf",
        e.0,
        e.1,
        work_used,
        work_budget,
      ) {
      Err(err) => return Err(err)
      Ok(_) => ()
    }
  }
  for e in added_partof_edges {
    match
      kg_cte_check_reachability_cycle(
        db,
        workspace_id,
        "partOf",
        e.0,
        e.1,
        work_used,
        work_budget,
      ) {
      Err(err) => return Err(err)
      Ok(_) => ()
    }
  }

  // 5b. Full topological rank certificate verification via @proofs.admit_taxonomy_rank_step
  //     over ALL edges in subClassOf (both ont_subclass_edges and kg_edges subClassOf)
  //     AND separately over ALL edges in partOf!
  let combined_subclass : Array[(String, String)] = []
  let combined_subclass_verts : Array[String] = class_list.copy()
  for e in subclass_edges_all {
    combined_subclass.push(e)
  }
  for e in kg_subclass_edges {
    combined_subclass.push(e)
    combined_subclass_verts.push(e.0)
    combined_subclass_verts.push(e.1)
  }
  let verified_class_ranks = match
    kg_verify_hierarchy_rank_certificate(
      "subClassOf",
      combined_subclass_verts,
      combined_subclass,
      explicit_class_ranks,
      work_used,
      work_budget,
    ) {
    Err(err) => return Err(err)
    Ok(ranks) => ranks
  }

  // Persist verified rank certificates back to ont_classes!
  let st_upd_rank = match
    db.prepare(
      "UPDATE ont_classes SET rank_cert = ?1 WHERE workspace_id = ?2 AND class_id = ?3;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_upd_rank.finalize()
  for cid in class_list {
    let r = match verified_class_ranks.get(cid) {
      Some(v) => v
      None => 0L
    }
    st_upd_rank.reset()
    match st_upd_rank.bind_int64(1, r) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match st_upd_rank.bind_text(2, workspace_id) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match st_upd_rank.bind_text(3, cid) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if st_upd_rank.step() != SQLITE_DONE {
      return Err(StorageError("failed updating rank_cert: " + db.errmsg()))
    }
  }

  let partof_verts : Array[String] = []
  partof_verts_set.each(fn(k, _v) { partof_verts.push(k) })
  let empty_ranks : Map[String, Int64] = Map([])
  match
    kg_verify_hierarchy_rank_certificate(
      "partOf",
      partof_verts,
      partof_edges_all,
      empty_ranks,
      work_used,
      work_budget,
    ) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }

  // 6. Compute full ancestor closure for each class (safe: DAG already verified!)
  let ancestors : Map[String, Map[String, Bool]] = Map([])
  for cid in class_list {
    let anc : Map[String, Bool] = Map([])
    let stack : Array[String] = [cid]
    anc.set(cid, true)
    while stack.length() > 0 {
      match kg_consume_work(work_used, work_budget, 1, "ancestor closure") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let cur = stack.pop().unwrap()
      match subclass_parents.get(cur) {
        Some(ps) =>
          for p in ps {
            if !anc.contains(p) {
              anc.set(p, true)
              stack.push(p)
            }
          }
        None => ()
      }
    }
    ancestors.set(cid, anc)
  }

  // 7. Validate ont_disjoint references
  let disjoint_pairs : Array[(String, String)] = []
  let st_disj = match
    db.prepare(
      "SELECT class_a, class_b FROM ont_disjoint WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_disj.finalize()
  match st_disj.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_disj.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load disjoint") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let a = st_disj.col_text(0)
      let b = st_disj.col_text(1)
      if a == b {
        return Err(
          OntologyValidationFailed(
            "class cannot be disjoint with itself: '" + a + "'",
          ),
        )
      }
      if !class_set.contains(a) || !class_set.contains(b) {
        return Err(
          OntologyValidationFailed(
            "disjoint rule references undefined class: (" + a + ", " + b + ")",
          ),
        )
      }
      disjoint_pairs.push((a, b))
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("validate load disjoint failed: " + db.errmsg()))
    }
  }

  // 8. Validate ont_relations schema definitions
  let rel_defs : Map[String, (String, String, Int, Int)] = Map([])
  let st_rel = match
    db.prepare(
      "SELECT rel_name, domain_class, range_class, min_card, max_card FROM ont_relations WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_rel.finalize()
  match st_rel.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_rel.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load relations") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let rname = st_rel.col_text(0)
      let dom = st_rel.col_text(1)
      let rng = st_rel.col_text(2)
      let min_c = st_rel.col_int64(3).to_int()
      let max_c = st_rel.col_int64(4).to_int()
      if !class_set.contains(dom) || !class_set.contains(rng) {
        return Err(
          OntologyValidationFailed(
            "relation '" +
            rname +
            "' references undefined domain/range class: " +
            dom +
            " -> " +
            rng,
          ),
        )
      }
      if min_c < 0 || (max_c >= 0 && min_c > max_c) {
        return Err(
          OntologyValidationFailed(
            "invalid cardinality bounds on relation '" +
            rname +
            "': min=" +
            min_c.to_string() +
            " max=" +
            max_c.to_string(),
          ),
        )
      }
      rel_defs.set(rname, (dom, rng, min_c, max_c))
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("validate load relations failed: " + db.errmsg()))
    }
  }

  // 9. Validate ont_properties schema definitions
  let class_props : Map[String, Array[(String, String, Int, Int)]] = Map([])
  let st_prop = match
    db.prepare(
      "SELECT class_id, prop_name, value_type, min_card, max_card FROM ont_properties WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_prop.finalize()
  match st_prop.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_prop.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load properties") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let cid = st_prop.col_text(0)
      let pname = st_prop.col_text(1)
      let vtype = st_prop.col_text(2)
      let min_c = st_prop.col_int64(3).to_int()
      let max_c = st_prop.col_int64(4).to_int()
      if !class_set.contains(cid) {
        return Err(
          OntologyValidationFailed(
            "property '" + pname + "' references undefined class '" + cid + "'",
          ),
        )
      }
      if !kg_is_supported_prop_type(vtype) {
        return Err(
          OntologyValidationFailed(
            "unsupported property value_type '" + vtype + "' on '" + pname + "'",
          ),
        )
      }
      if min_c < 0 || (max_c >= 0 && min_c > max_c) {
        return Err(
          OntologyValidationFailed(
            "invalid cardinality on property '" + pname + "'",
          ),
        )
      }
      match class_props.get(cid) {
        Some(arr) => arr.push((pname, vtype, min_c, max_c))
        None => class_props.set(cid, [(pname, vtype, min_c, max_c)])
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(StorageError("validate load properties failed: " + db.errmsg()))
    }
  }

  // 9b. Reject conflicting inherited property types or impossible intersected
  //     cardinality bounds across EVERY class's inheritance closure (even when
  //     no entity currently instantiates that class; `Sol Med #8`).
  let mut schema_prop_err : String? = None
  for cid in class_list {
    if schema_prop_err is Some(_) {
      break
    }
    match kg_consume_work(work_used, work_budget, 1, "check class inherited props") {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    let inherited : Map[String, (String, Int, Int, String)] = Map([])
    let anc_set : Map[String, Bool] = match ancestors.get(cid) {
      Some(m) => m
      None => {
        let single : Map[String, Bool] = Map([])
        single.set(cid, true)
        single
      }
    }
    anc_set.each(fn(anc_cid, _v) {
      if schema_prop_err is Some(_) {
        return
      }
      match class_props.get(anc_cid) {
        Some(plist) =>
          for p in plist {
            let (pname, vt, min_c, max_c) = p
            match inherited.get(pname) {
              None => inherited.set(pname, (vt, min_c, max_c, anc_cid))
              Some((prev_vt, prev_min, prev_max, prev_cls)) => {
                if prev_vt != vt {
                  schema_prop_err = Some(
                    "conflicting inherited property types for '" +
                    pname +
                    "' on class '" +
                    cid +
                    "': class '" +
                    prev_cls +
                    "' declares " +
                    prev_vt +
                    " while class '" +
                    anc_cid +
                    "' declares " +
                    vt,
                  )
                  return
                }
                let nmin = if min_c > prev_min { min_c } else { prev_min }
                let nmax = if prev_max < 0 {
                  max_c
                } else if max_c < 0 {
                  prev_max
                } else if max_c < prev_max {
                  max_c
                } else {
                  prev_max
                }
                if nmax >= 0 && nmin > nmax {
                  schema_prop_err = Some(
                    "conflicting inherited property cardinality for '" +
                    pname +
                    "' on class '" +
                    cid +
                    "': min_card=" +
                    nmin.to_string() +
                    " > max_card=" +
                    nmax.to_string(),
                  )
                  return
                }
                inherited.set(pname, (vt, nmin, nmax, prev_cls))
              }
            }
          }
        None => ()
      }
    })
  }
  match schema_prop_err {
    Some(msg) => return Err(OntologyValidationFailed(msg))
    None => ()
  }

  // 10. Load entity types & compute effective inherited class set per entity
  let entity_eff_classes : Map[String, Map[String, Bool]] = Map([])
  let st_et = match
    db.prepare(
      "SELECT entity_id, class_id FROM ont_entity_types WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_et.finalize()
  match st_et.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_et.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "load entity types") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let eid = st_et.col_text(0)
      let cid = st_et.col_text(1)
      if !node_set.contains(eid) {
        return Err(
          OntologyValidationFailed(
            "entity type assignment references missing node '" + eid + "'",
          ),
        )
      }
      if !class_set.contains(cid) {
        return Err(
          OntologyValidationFailed(
            "entity '" + eid + "' assigned undefined class '" + cid + "'",
          ),
        )
      }
      let eff = match entity_eff_classes.get(eid) {
        Some(m) => m
        None => {
          let m : Map[String, Bool] = Map([])
          entity_eff_classes.set(eid, m)
          m
        }
      }
      match ancestors.get(cid) {
        Some(anc) => anc.each(fn(ac, _v) { eff.set(ac, true) })
        None => eff.set(cid, true)
      }
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("validate load entity types failed: " + db.errmsg()),
      )
    }
  }

  // 11. Check class disjointness (including inherited superclasses!) on all entities
  let mut disj_err : String? = None
  entity_eff_classes.each(fn(eid, eff) {
    if disj_err is Some(_) {
      return
    }
    for pair in disjoint_pairs {
      let (ca, cb) = pair
      if eff.contains(ca) && eff.contains(cb) {
        disj_err = Some(
          "disjointness violation for entity '" +
          eid +
          "': inherits both disjoint classes '" +
          ca +
          "' and '" +
          cb +
          "'",
        )
        return
      }
    }
  })
  match disj_err {
    Some(msg) => return Err(OntologyValidationFailed(msg))
    None => ()
  }

  // 12. Check typed relation domain/range (with inherited superclasses) & cardinality!
  let rel_out_counts : Map[String, Int] = Map([])
  for edge in all_kg_edges {
    let (src, rel, dst) = edge
    match rel_defs.get(rel) {
      Some((dom, rng, _min_c, _max_c)) => {
        match kg_consume_work(work_used, work_budget, 1, "check rel domain/range") {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let src_ok = match entity_eff_classes.get(src) {
          Some(eff) => eff.contains(dom)
          None => false
        }
        if !src_ok {
          return Err(
            OntologyValidationFailed(
              "relation domain violation: edge (" +
              src +
              ", " +
              rel +
              ", " +
              dst +
              ") requires source in class '" +
              dom +
              "'",
            ),
          )
        }
        let dst_ok = match entity_eff_classes.get(dst) {
          Some(eff) => eff.contains(rng)
          None => false
        }
        if !dst_ok {
          return Err(
            OntologyValidationFailed(
              "relation range violation: edge (" +
              src +
              ", " +
              rel +
              ", " +
              dst +
              ") requires target in class '" +
              rng +
              "'",
            ),
          )
        }
        let key = src + "\u0000" + rel
        let prev = match rel_out_counts.get(key) {
          Some(c) => c
          None => 0
        }
        rel_out_counts.set(key, prev + 1)
      }
      None =>
        // Closed-world typed relation vocabulary (`Sol Med #8`): reject undeclared
        // relations unless built-in acyclic structural (`subClassOf` / `partOf`)
        // or explicitly marked `AdvisoryLink`.
        if !kg_is_builtin_or_advisory_relation(rel) {
          return Err(
            OntologyValidationFailed(
              "undeclared relation '" +
              rel +
              "' on edge (" +
              src +
              ", " +
              rel +
              ", " +
              dst +
              "): closed-world ontology requires declared relation or explicit AdvisoryLink",
            ),
          )
        }
    }
  }

  let mut card_err : String? = None
  rel_defs.each(fn(rname, spec) {
    if card_err is Some(_) {
      return
    }
    let (dom, _rng, min_c, max_c) = spec
    if min_c == 0 && max_c < 0 {
      return
    }
    entity_eff_classes.each(fn(eid, eff) {
      if card_err is Some(_) {
        return
      }
      if eff.contains(dom) {
        let key = eid + "\u0000" + rname
        let cnt = match rel_out_counts.get(key) {
          Some(c) => c
          None => 0
        }
        if cnt < min_c {
          card_err = Some(
            "relation min_card violation for entity '" +
            eid +
            "' on '" +
            rname +
            "': count=" +
            cnt.to_string() +
            " < min_card=" +
            min_c.to_string(),
          )
        } else if max_c >= 0 && cnt > max_c {
          card_err = Some(
            "relation max_card violation for entity '" +
            eid +
            "' on '" +
            rname +
            "': count=" +
            cnt.to_string() +
            " > max_card=" +
            max_c.to_string(),
          )
        }
      }
    })
  })
  match card_err {
    Some(msg) => return Err(OntologyValidationFailed(msg))
    None => ()
  }

  // 13. Validate entity properties (inherited property types & cardinality)
  let ent_prop_counts : Map[String, Int] = Map([])
  let st_ep = match
    db.prepare(
      "SELECT entity_id, prop_name, prop_value, value_type FROM ont_entity_props WHERE workspace_id = ?1;",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st_ep.finalize()
  match st_ep.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  while true {
    let rc = st_ep.step()
    if rc == SQLITE_ROW {
      match kg_consume_work(work_used, work_budget, 1, "check entity prop") {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let eid = st_ep.col_text(0)
      let pname = st_ep.col_text(1)
      let pval = st_ep.col_text(2)
      let vtype = st_ep.col_text(3)
      if !node_set.contains(eid) {
        return Err(
          OntologyValidationFailed(
            "entity property references missing node '" + eid + "'",
          ),
        )
      }
      // Find declared property across inherited classes of eid; reject any
      // conflicting inherited value_type instead of silently overwriting (`Sol Med #8`).
      let mut declared_type : String? = None
      let mut declared_conflict : String? = None
      match entity_eff_classes.get(eid) {
        Some(eff) =>
          eff.each(fn(cid, _v) {
            if declared_conflict is Some(_) {
              return
            }
            match class_props.get(cid) {
              Some(plist) =>
                for p in plist {
                  if p.0 == pname {
                    match declared_type {
                      None => declared_type = Some(p.1)
                      Some(prev_t) =>
                        if prev_t != p.1 {
                          declared_conflict = Some(
                            "conflicting inherited property types for '" +
                            pname +
                            "' on entity '" +
                            eid +
                            "': " +
                            prev_t +
                            " vs " +
                            p.1,
                          )
                          return
                        }
                    }
                  }
                }
              None => ()
            }
          })
        None => ()
      }
      match declared_conflict {
        Some(msg) => return Err(OntologyValidationFailed(msg))
        None => ()
      }
      match declared_type {
        None =>
          return Err(
            OntologyValidationFailed(
              "undeclared property '" + pname + "' on entity '" + eid + "'",
            ),
          )
        Some(dt) => {
          if dt != vtype || !kg_validate_prop_value(dt, pval) {
            return Err(
              OntologyValidationFailed(
                "property type mismatch for '" +
                pname +
                "' on entity '" +
                eid +
                "': expected " +
                dt +
                ", got " +
                vtype +
                " (" +
                pval +
                ")",
              ),
            )
          }
        }
      }
      let key = eid + "\u0000" + pname
      let prev = match ent_prop_counts.get(key) {
        Some(c) => c
        None => 0
      }
      ent_prop_counts.set(key, prev + 1)
    } else if rc == SQLITE_DONE {
      break
    } else {
      return Err(
        StorageError("validate load entity props failed: " + db.errmsg()),
      )
    }
  }

  // Enforce inherited property min/max cardinality per typed entity
  let mut prop_card_err : String? = None
  entity_eff_classes.each(fn(eid, eff) {
    if prop_card_err is Some(_) {
      return
    }
    let eff_props : Map[String, (String, Int, Int)] = Map([])
    eff.each(fn(cid, _v) {
      if prop_card_err is Some(_) {
        return
      }
      match class_props.get(cid) {
        Some(plist) =>
          for p in plist {
            let (pname, vt, min_c, max_c) = p
            match eff_props.get(pname) {
              None => eff_props.set(pname, (vt, min_c, max_c))
              Some((evt, emin, emax)) => {
                if evt != vt {
                  prop_card_err = Some(
                    "conflicting inherited property types for '" +
                    pname +
                    "' on '" +
                    eid +
                    "'",
                  )
                  return
                }
                let nmin = if min_c > emin { min_c } else { emin }
                let nmax = if emax < 0 {
                  max_c
                } else if max_c < 0 {
                  emax
                } else if max_c < emax {
                  max_c
                } else {
                  emax
                }
                eff_props.set(pname, (vt, nmin, nmax))
              }
            }
          }
        None => ()
      }
    })
    if prop_card_err is Some(_) {
      return
    }
    eff_props.each(fn(pname, spec) {
      if prop_card_err is Some(_) {
        return
      }
      let (_vt, min_c, max_c) = spec
      let key = eid + "\u0000" + pname
      let cnt = match ent_prop_counts.get(key) {
        Some(c) => c
        None => 0
      }
      if cnt < min_c {
        prop_card_err = Some(
          "property min_card violation for '" +
          pname +
          "' on entity '" +
          eid +
          "': count=" +
          cnt.to_string() +
          " < min_card=" +
          min_c.to_string(),
        )
      } else if max_c >= 0 && cnt > max_c {
        prop_card_err = Some(
          "property max_card violation for '" +
          pname +
          "' on entity '" +
          eid +
          "': count=" +
          cnt.to_string() +
          " > max_card=" +
          max_c.to_string(),
        )
      }
    })
  })
  match prop_card_err {
    Some(msg) => return Err(OntologyValidationFailed(msg))
    None => ()
  }

  Ok(())
}

// ============================================================================
// Internal Row Mutation Helpers (used inside active transactions)
// ============================================================================

///|
fn kg_upsert_node_tx(
  st : SqlStmt,
  workspace_id : String,
  n : KgNodeInput,
) -> Result[Unit, DreamscapeError] {
  if n.node_id.length() == 0 {
    return Err(InvalidInput("empty node_id"))
  }
  match validate_kg_citation(n.source_id, n.source_rev) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let san = sanitize_kg_label(n.label)
  let trust = enforce_kg_tier3_trust(n.trust_class, san.quarantined)
  st.reset()
  match st.bind_text(1, workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(2, n.node_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(3, n.kind) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(4, san.label) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match n.community_id {
    Some(cid) =>
      match st.bind_text(5, cid) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None =>
      match st.bind_null(5) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
  }
  match n.god_rank {
    Some(r) =>
      match st.bind_double(6, r) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    None =>
      match st.bind_null(6) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
  }
  match st.bind_text(7, n.source_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(8, n.source_rev) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(9, trust.label()) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if st.step() != SQLITE_DONE {
    Err(StorageError("upsert kg_node failed for " + n.node_id))
  } else {
    Ok(())
  }
}

///|
fn kg_upsert_edge_tx(
  st : SqlStmt,
  workspace_id : String,
  e : KgEdgeInput,
) -> Result[Unit, DreamscapeError] {
  if e.src_id.length() == 0 || e.rel.length() == 0 || e.dst_id.length() == 0 {
    return Err(InvalidInput("empty edge src_id, rel, or dst_id"))
  }
  match validate_kg_citation(e.source_id, e.source_rev) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  let trust = enforce_kg_tier3_trust(e.trust_class, false)
  st.reset()
  match st.bind_text(1, workspace_id) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match st.bind_text(2, e.src_id) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match st.bind_text(3, e.rel) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match st.bind_text(4, e.dst_id) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match st.bind_text(5, e.source_id) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match st.bind_text(6, e.source_rev) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  match st.bind_text(7, trust.label()) {
    Err(err) => return Err(err)
    Ok(_) => ()
  }
  if st.step() != SQLITE_DONE {
    Err(StorageError("upsert kg_edge failed"))
  } else {
    Ok(())
  }
}

///|
fn kg_write_meta_tx(
  db : SqlDb,
  meta : KgMeta,
) -> Result[Unit, DreamscapeError] {
  let st = match
    db.prepare(
      "INSERT OR REPLACE INTO kg_meta(workspace_id, generation, graph_digest, ontology_version, ranking_profile) VALUES (?1, ?2, ?3, ?4, ?5);",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }
  defer st.finalize()
  match st.bind_text(1, meta.workspace_id) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_int64(2, meta.generation) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(3, meta.graph_digest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_int64(4, meta.ontology_version) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match st.bind_text(5, meta.ranking_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if st.step() != SQLITE_DONE {
    Err(StorageError("write kg_meta failed: " + db.errmsg()))
  } else {
    Ok(())
  }
}

// ============================================================================
// Atomic Snapshot Import (`SRC-038`, `SRC-039`, `SRC-042`)
// ============================================================================

///|
/// Atomically validates and publishes a full KG & domain ontology snapshot into `db`.
/// Rejects incompatible schema versions, mismatched source digests, missing edge
/// endpoints, ontology constraint violations, or `subClassOf`/`partOf` cycles,
/// rolling back cleanly so the last valid published generation is preserved (`SRC-038`, `SRC-039`).
pub fn kg_import_snapshot(
  db : SqlDb,
  snapshot : KgSnapshotImport,
  validation_work_budget? : Int = KG_DEFAULT_VALIDATION_BUDGET,
) -> Result[KgMeta, DreamscapeError] {
  if snapshot.workspace_id.length() == 0 {
    return Err(InvalidInput("workspace_id must not be empty"))
  }
  if snapshot.schema_version != KG_SCHEMA_VERSION {
    return Err(
      InvalidInput(
        "incompatible snapshot schema_version: expected \{KG_SCHEMA_VERSION}, got \{snapshot.schema_version}",
      ),
    )
  }
  match snapshot.expected_source_digest {
    Some(exp_dig) => {
      let actual_dig = compute_import_source_digest(snapshot)
      if !constant_time_eq_str(exp_dig, actual_dig) {
        return Err(
          CorruptStorage(
            "mismatched import source digest: expected " +
            exp_dig +
            ", computed " +
            actual_dig,
          ),
        )
      }
    }
    None => ()
  }

  match db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let fail = fn(err : DreamscapeError) -> Result[KgMeta, DreamscapeError] {
    ignore(db.exec("ROLLBACK;"))
    Err(err)
  }

  let prev_gen = match kg_read_meta(db, snapshot.workspace_id) {
    Err(e) => return fail(e)
    Ok(Some(m)) => m.generation
    Ok(None) => 0L
  }
  let (cas_ok, next_gen) = @proofs.next_generation_if_current(prev_gen, prev_gen)
  if !cas_ok {
    return fail(StaleGeneration("generation overflow"))
  }

  // Clear existing workspace projection rows inside transaction (reverted on ROLLBACK).
  let clear_tables = [
    "ont_entity_props", "ont_entity_types", "ont_properties", "ont_relations",
    "ont_disjoint", "ont_subclass_edges", "ont_classes", "kg_edges", "kg_nodes",
    "kg_delta_log",
  ]
  for tbl in clear_tables {
    let st_del = match
      db.prepare("DELETE FROM " + tbl + " WHERE workspace_id = ?1;") {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    match st_del.bind_text(1, snapshot.workspace_id) {
      Err(e) => {
        st_del.finalize()
        return fail(e)
      }
      Ok(_) => ()
    }
    let rc = st_del.step()
    st_del.finalize()
    if rc != SQLITE_DONE {
      return fail(StorageError("failed clearing " + tbl + ": " + db.errmsg()))
    }
  }

  // Insert nodes
  let st_node = match
    db.prepare(
      "INSERT OR REPLACE INTO kg_nodes(workspace_id, node_id, kind, label, community_id, god_rank, source_id, source_rev, trust_class) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  for n in snapshot.nodes {
    match kg_upsert_node_tx(st_node, snapshot.workspace_id, n) {
      Err(e) => {
        st_node.finalize()
        return fail(e)
      }
      Ok(_) => ()
    }
  }
  st_node.finalize()

  // Insert edges and collect hierarchy edges to check
  let added_subclass : Array[(String, String)] = []
  let added_partof : Array[(String, String)] = []
  let st_edge = match
    db.prepare(
      "INSERT OR REPLACE INTO kg_edges(workspace_id, src_id, rel, dst_id, source_id, source_rev, trust_class) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  for e in snapshot.edges {
    match kg_upsert_edge_tx(st_edge, snapshot.workspace_id, e) {
      Err(err) => {
        st_edge.finalize()
        return fail(err)
      }
      Ok(_) => ()
    }
    if e.rel == "subClassOf" {
      added_subclass.push((e.src_id, e.dst_id))
    } else if e.rel == "partOf" {
      added_partof.push((e.src_id, e.dst_id))
    }
  }
  st_edge.finalize()

  // Insert classes + subclass edges
  let explicit_ranks : Map[String, Int64] = Map([])
  let st_cls = match
    db.prepare(
      "INSERT OR REPLACE INTO ont_classes(workspace_id, class_id, parent_class_id, version, rank_cert) VALUES (?1, ?2, ?3, ?4, ?5);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let st_sc = match
    db.prepare(
      "INSERT OR IGNORE INTO ont_subclass_edges(workspace_id, child_class_id, parent_class_id) VALUES (?1, ?2, ?3);",
    ) {
    Err(e) => {
      st_cls.finalize()
      return fail(e)
    }
    Ok(s) => s
  }
  for c in snapshot.classes {
    if c.class_id.length() == 0 {
      st_cls.finalize()
      st_sc.finalize()
      return fail(InvalidInput("empty class_id"))
    }
    st_cls.reset()
    let init_rank = match c.rank_cert {
      Some(r) => {
        explicit_ranks.set(c.class_id, r)
        r
      }
      None => 0L
    }
    let _ = st_cls.bind_text(1, snapshot.workspace_id)
    let _ = st_cls.bind_text(2, c.class_id)
    match c.parent_class_id {
      Some(p) =>
        if p.length() > 0 {
          let _ = st_cls.bind_text(3, p)
        } else {
          let _ = st_cls.bind_null(3)
        }
      None => {
        let _ = st_cls.bind_null(3)
      }
    }
    let _ = st_cls.bind_int64(4, snapshot.ontology_version)
    let _ = st_cls.bind_int64(5, init_rank)
    if st_cls.step() != SQLITE_DONE {
      st_cls.finalize()
      st_sc.finalize()
      return fail(StorageError("insert ont_class failed: " + db.errmsg()))
    }
    match c.parent_class_id {
      Some(p) =>
        if p.length() > 0 {
          st_sc.reset()
          let _ = st_sc.bind_text(1, snapshot.workspace_id)
          let _ = st_sc.bind_text(2, c.class_id)
          let _ = st_sc.bind_text(3, p)
          if st_sc.step() != SQLITE_DONE {
            st_cls.finalize()
            st_sc.finalize()
            return fail(StorageError("insert ont_subclass_edges failed"))
          }
          added_subclass.push((c.class_id, p))
        }
      None => ()
    }
    for ep in c.extra_parents {
      if ep.length() > 0 {
        st_sc.reset()
        let _ = st_sc.bind_text(1, snapshot.workspace_id)
        let _ = st_sc.bind_text(2, c.class_id)
        let _ = st_sc.bind_text(3, ep)
        if st_sc.step() != SQLITE_DONE {
          st_cls.finalize()
          st_sc.finalize()
          return fail(StorageError("insert extra ont_subclass_edges failed"))
        }
        added_subclass.push((c.class_id, ep))
      }
    }
  }
  st_cls.finalize()
  st_sc.finalize()

  // Insert disjointness
  let st_disj = match
    db.prepare(
      "INSERT OR IGNORE INTO ont_disjoint(workspace_id, class_a, class_b) VALUES (?1, ?2, ?3);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  for d in snapshot.disjoint {
    let (a, b) = kg_canon_pair(d.class_a, d.class_b)
    st_disj.reset()
    let _ = st_disj.bind_text(1, snapshot.workspace_id)
    let _ = st_disj.bind_text(2, a)
    let _ = st_disj.bind_text(3, b)
    if st_disj.step() != SQLITE_DONE {
      st_disj.finalize()
      return fail(StorageError("insert ont_disjoint failed"))
    }
  }
  st_disj.finalize()

  // Insert relations
  let st_rel = match
    db.prepare(
      "INSERT OR REPLACE INTO ont_relations(workspace_id, rel_name, domain_class, range_class, min_card, max_card) VALUES (?1, ?2, ?3, ?4, ?5, ?6);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  for r in snapshot.relations {
    st_rel.reset()
    let _ = st_rel.bind_text(1, snapshot.workspace_id)
    let _ = st_rel.bind_text(2, r.rel_name)
    let _ = st_rel.bind_text(3, r.domain_class)
    let _ = st_rel.bind_text(4, r.range_class)
    let _ = st_rel.bind_int64(5, r.min_card.to_int64())
    let _ = st_rel.bind_int64(6, r.max_card.to_int64())
    if st_rel.step() != SQLITE_DONE {
      st_rel.finalize()
      return fail(StorageError("insert ont_relations failed"))
    }
  }
  st_rel.finalize()

  // Insert properties
  let st_prop = match
    db.prepare(
      "INSERT OR REPLACE INTO ont_properties(workspace_id, class_id, prop_name, value_type, min_card, max_card) VALUES (?1, ?2, ?3, ?4, ?5, ?6);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  for p in snapshot.properties {
    st_prop.reset()
    let _ = st_prop.bind_text(1, snapshot.workspace_id)
    let _ = st_prop.bind_text(2, p.class_id)
    let _ = st_prop.bind_text(3, p.prop_name)
    let _ = st_prop.bind_text(4, p.value_type)
    let _ = st_prop.bind_int64(5, p.min_card.to_int64())
    let _ = st_prop.bind_int64(6, p.max_card.to_int64())
    if st_prop.step() != SQLITE_DONE {
      st_prop.finalize()
      return fail(StorageError("insert ont_properties failed"))
    }
  }
  st_prop.finalize()

  // Insert entity types
  let st_et = match
    db.prepare(
      "INSERT OR IGNORE INTO ont_entity_types(workspace_id, entity_id, class_id) VALUES (?1, ?2, ?3);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  for et in snapshot.entity_types {
    st_et.reset()
    let _ = st_et.bind_text(1, snapshot.workspace_id)
    let _ = st_et.bind_text(2, et.entity_id)
    let _ = st_et.bind_text(3, et.class_id)
    if st_et.step() != SQLITE_DONE {
      st_et.finalize()
      return fail(StorageError("insert ont_entity_types failed"))
    }
  }
  st_et.finalize()

  // Insert entity props
  let st_ep = match
    db.prepare(
      "INSERT OR REPLACE INTO ont_entity_props(workspace_id, entity_id, prop_name, prop_value, value_type) VALUES (?1, ?2, ?3, ?4, ?5);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  for ep in snapshot.entity_props {
    st_ep.reset()
    let _ = st_ep.bind_text(1, snapshot.workspace_id)
    let _ = st_ep.bind_text(2, ep.entity_id)
    let _ = st_ep.bind_text(3, ep.prop_name)
    let _ = st_ep.bind_text(4, ep.prop_value)
    let _ = st_ep.bind_text(5, ep.value_type)
    if st_ep.step() != SQLITE_DONE {
      st_ep.finalize()
      return fail(StorageError("insert ont_entity_props failed"))
    }
  }
  st_ep.finalize()

  // Run full atomic ontology & acyclic taxonomy validation BEFORE commit!
  match
    kg_validate_workspace_tx(
      db,
      snapshot.workspace_id,
      added_subclass,
      added_partof,
      explicit_ranks,
      validation_work_budget,
    ) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }

  let digest = match compute_graph_digest(db, snapshot.workspace_id) {
    Err(e) => return fail(e)
    Ok(d) => d
  }
  let meta : KgMeta = {
    workspace_id: snapshot.workspace_id,
    generation: next_gen,
    graph_digest: digest,
    ontology_version: snapshot.ontology_version,
    ranking_profile: snapshot.ranking_profile,
  }
  match kg_write_meta_tx(db, meta) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }
  match db.exec("COMMIT;") {
    Err(e) => return fail(e)
    Ok(_) => Ok(meta)
  }
}

// ============================================================================
// Incremental Ordered Delta Sync (`SRC-043`)
// ============================================================================

///|
/// Applies a typed node/edge/ontology add/delete delta at `expected_base_generation`
/// inside a single atomic SQLite transaction without rebuilding the projection (`SRC-043`).
/// Rejects replayed or missing base generations with `Err(StaleGeneration(...))`,
/// conflicting `delta_id` reuse with `Err(ReceiptConflict(...))`, and any ontology or
/// cycle violation atomically via rollback.
pub fn kg_apply_delta(
  db : SqlDb,
  delta : KgDeltaBatch,
  validation_work_budget? : Int = KG_DEFAULT_VALIDATION_BUDGET,
) -> Result[KgMeta, DreamscapeError] {
  if delta.workspace_id.length() == 0 || delta.delta_id.length() == 0 {
    return Err(InvalidInput("delta workspace_id and delta_id must be non-empty"))
  }
  let payload_digest = compute_delta_payload_digest(delta)

  match db.exec("BEGIN IMMEDIATE;") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let fail = fn(err : DreamscapeError) -> Result[KgMeta, DreamscapeError] {
    ignore(db.exec("ROLLBACK;"))
    Err(err)
  }

  // Check prior delta_id receipt first
  let st_log_chk = match
    db.prepare(
      "SELECT base_generation, target_generation, payload_digest FROM kg_delta_log WHERE workspace_id = ?1 AND delta_id = ?2;",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let _ = st_log_chk.bind_text(1, delta.workspace_id)
  let _ = st_log_chk.bind_text(2, delta.delta_id)
  let log_rc = st_log_chk.step()
  if log_rc == SQLITE_ROW {
    let prev_dig = st_log_chk.col_text(2)
    let prev_target = st_log_chk.col_int64(1)
    st_log_chk.finalize()
    if !constant_time_eq_str(prev_dig, payload_digest) {
      return fail(
        ReceiptConflict(
          "delta_id '" + delta.delta_id + "' reused with different payload",
        ),
      )
    }
    return fail(
      StaleGeneration(
        "delta replay rejected: delta_id '" +
        delta.delta_id +
        "' already applied at generation " +
        prev_target.to_string(),
      ),
    )
  }
  st_log_chk.finalize()

  // Read current generation & check CAS via formal kernel!
  let cur_meta = match kg_read_meta(db, delta.workspace_id) {
    Err(e) => return fail(e)
    Ok(m) => m
  }
  let (cur_gen, cur_ont_ver, cur_profile) = match cur_meta {
    Some(m) => (m.generation, m.ontology_version, m.ranking_profile)
    None =>
      if delta.expected_base_generation == 0L {
        (0L, 1L, "default")
      } else {
        return fail(
          StaleGeneration(
            "missing base generation: workspace has no committed generation, expected " +
            delta.expected_base_generation.to_string(),
          ),
        )
      }
  }
  let (cas_ok, next_gen) = @proofs.next_generation_if_current(
    delta.expected_base_generation,
    cur_gen,
  )
  if !cas_ok {
    let kind = if delta.expected_base_generation < cur_gen {
      "stale/replayed base generation"
    } else {
      "missing base generation"
    }
    return fail(
      StaleGeneration(
        kind +
        ": expected " +
        delta.expected_base_generation.to_string() +
        ", current " +
        cur_gen.to_string(),
      ),
    )
  }

  let next_ont_ver = match delta.new_ontology_version {
    Some(v) => v
    None => cur_ont_ver
  }
  let next_profile = match delta.ranking_profile {
    Some(p) => p
    None => cur_profile
  }

  // 1. Apply targeted DELETES (leaving unrelated resident rows completely untouched!)
  if delta.delete_entity_props.length() > 0 {
    let st = match
      db.prepare(
        "DELETE FROM ont_entity_props WHERE workspace_id = ?1 AND entity_id = ?2 AND prop_name = ?3 AND prop_value = ?4;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for item in delta.delete_entity_props {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, item.0)
      let _ = st.bind_text(3, item.1)
      let _ = st.bind_text(4, item.2)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("delete entity_prop failed"))
      }
    }
    st.finalize()
  }

  if delta.delete_entity_types.length() > 0 {
    let st = match
      db.prepare(
        "DELETE FROM ont_entity_types WHERE workspace_id = ?1 AND entity_id = ?2 AND class_id = ?3;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for item in delta.delete_entity_types {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, item.0)
      let _ = st.bind_text(3, item.1)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("delete entity_type failed"))
      }
    }
    st.finalize()
  }

  if delta.delete_edges.length() > 0 {
    let st = match
      db.prepare(
        "DELETE FROM kg_edges WHERE workspace_id = ?1 AND src_id = ?2 AND rel = ?3 AND dst_id = ?4;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for item in delta.delete_edges {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, item.0)
      let _ = st.bind_text(3, item.1)
      let _ = st.bind_text(4, item.2)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("delete kg_edge failed"))
      }
    }
    st.finalize()
  }

  if delta.delete_nodes.length() > 0 {
    let st_dn = match
      db.prepare("DELETE FROM kg_nodes WHERE workspace_id = ?1 AND node_id = ?2;") {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    let st_de = match
      db.prepare(
        "DELETE FROM kg_edges WHERE workspace_id = ?1 AND (src_id = ?2 OR dst_id = ?2);",
      ) {
      Err(e) => {
        st_dn.finalize()
        return fail(e)
      }
      Ok(s) => s
    }
    let st_dt = match
      db.prepare(
        "DELETE FROM ont_entity_types WHERE workspace_id = ?1 AND entity_id = ?2;",
      ) {
      Err(e) => {
        st_dn.finalize()
        st_de.finalize()
        return fail(e)
      }
      Ok(s) => s
    }
    let st_dp = match
      db.prepare(
        "DELETE FROM ont_entity_props WHERE workspace_id = ?1 AND entity_id = ?2;",
      ) {
      Err(e) => {
        st_dn.finalize()
        st_de.finalize()
        st_dt.finalize()
        return fail(e)
      }
      Ok(s) => s
    }
    for nid in delta.delete_nodes {
      st_dp.reset()
      let _ = st_dp.bind_text(1, delta.workspace_id)
      let _ = st_dp.bind_text(2, nid)
      ignore(st_dp.step())
      st_dt.reset()
      let _ = st_dt.bind_text(1, delta.workspace_id)
      let _ = st_dt.bind_text(2, nid)
      ignore(st_dt.step())
      st_de.reset()
      let _ = st_de.bind_text(1, delta.workspace_id)
      let _ = st_de.bind_text(2, nid)
      ignore(st_de.step())
      st_dn.reset()
      let _ = st_dn.bind_text(1, delta.workspace_id)
      let _ = st_dn.bind_text(2, nid)
      if st_dn.step() != SQLITE_DONE {
        st_dp.finalize()
        st_dt.finalize()
        st_de.finalize()
        st_dn.finalize()
        return fail(StorageError("delete kg_node failed"))
      }
    }
    st_dp.finalize()
    st_dt.finalize()
    st_de.finalize()
    st_dn.finalize()
  }

  if delta.delete_properties.length() > 0 {
    let st = match
      db.prepare(
        "DELETE FROM ont_properties WHERE workspace_id = ?1 AND class_id = ?2 AND prop_name = ?3;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for item in delta.delete_properties {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, item.0)
      let _ = st.bind_text(3, item.1)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("delete ont_property failed"))
      }
    }
    st.finalize()
  }

  if delta.delete_relations.length() > 0 {
    let st = match
      db.prepare(
        "DELETE FROM ont_relations WHERE workspace_id = ?1 AND rel_name = ?2;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for rname in delta.delete_relations {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, rname)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("delete ont_relation failed"))
      }
    }
    st.finalize()
  }

  if delta.delete_disjoint.length() > 0 {
    let st = match
      db.prepare(
        "DELETE FROM ont_disjoint WHERE workspace_id = ?1 AND class_a = ?2 AND class_b = ?3;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for item in delta.delete_disjoint {
      let (a, b) = kg_canon_pair(item.0, item.1)
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, a)
      let _ = st.bind_text(3, b)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("delete ont_disjoint failed"))
      }
    }
    st.finalize()
  }

  if delta.delete_subclass_edges.length() > 0 {
    let st = match
      db.prepare(
        "DELETE FROM ont_subclass_edges WHERE workspace_id = ?1 AND child_class_id = ?2 AND parent_class_id = ?3;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    let st_clr_par = match
      db.prepare(
        "UPDATE ont_classes SET parent_class_id = NULL WHERE workspace_id = ?1 AND class_id = ?2 AND parent_class_id = ?3;",
      ) {
      Err(e) => {
        st.finalize()
        return fail(e)
      }
      Ok(s) => s
    }
    for item in delta.delete_subclass_edges {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, item.0)
      let _ = st.bind_text(3, item.1)
      if st.step() != SQLITE_DONE {
        st_clr_par.finalize()
        st.finalize()
        return fail(StorageError("delete ont_subclass_edge failed"))
      }
      st_clr_par.reset()
      let _ = st_clr_par.bind_text(1, delta.workspace_id)
      let _ = st_clr_par.bind_text(2, item.0)
      let _ = st_clr_par.bind_text(3, item.1)
      ignore(st_clr_par.step())
    }
    st_clr_par.finalize()
    st.finalize()
  }

  if delta.delete_classes.length() > 0 {
    let st_dc = match
      db.prepare(
        "DELETE FROM ont_classes WHERE workspace_id = ?1 AND class_id = ?2;",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    let st_dsc = match
      db.prepare(
        "DELETE FROM ont_subclass_edges WHERE workspace_id = ?1 AND child_class_id = ?2;",
      ) {
      Err(e) => {
        st_dc.finalize()
        return fail(e)
      }
      Ok(s) => s
    }
    for cid in delta.delete_classes {
      st_dsc.reset()
      let _ = st_dsc.bind_text(1, delta.workspace_id)
      let _ = st_dsc.bind_text(2, cid)
      ignore(st_dsc.step())
      st_dc.reset()
      let _ = st_dc.bind_text(1, delta.workspace_id)
      let _ = st_dc.bind_text(2, cid)
      if st_dc.step() != SQLITE_DONE {
        st_dsc.finalize()
        st_dc.finalize()
        return fail(StorageError("delete ont_class failed"))
      }
    }
    st_dsc.finalize()
    st_dc.finalize()
  }

  // 2. Apply targeted UPSERTS
  if delta.upsert_nodes.length() > 0 {
    let st_node = match
      db.prepare(
        "INSERT OR REPLACE INTO kg_nodes(workspace_id, node_id, kind, label, community_id, god_rank, source_id, source_rev, trust_class) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for n in delta.upsert_nodes {
      match kg_upsert_node_tx(st_node, delta.workspace_id, n) {
        Err(e) => {
          st_node.finalize()
          return fail(e)
        }
        Ok(_) => ()
      }
    }
    st_node.finalize()
  }

  let added_subclass : Array[(String, String)] = []
  let added_partof : Array[(String, String)] = []
  if delta.upsert_edges.length() > 0 {
    let st_edge = match
      db.prepare(
        "INSERT OR REPLACE INTO kg_edges(workspace_id, src_id, rel, dst_id, source_id, source_rev, trust_class) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for e in delta.upsert_edges {
      match kg_upsert_edge_tx(st_edge, delta.workspace_id, e) {
        Err(err) => {
          st_edge.finalize()
          return fail(err)
        }
        Ok(_) => ()
      }
      if e.rel == "subClassOf" {
        added_subclass.push((e.src_id, e.dst_id))
      } else if e.rel == "partOf" {
        added_partof.push((e.src_id, e.dst_id))
      }
    }
    st_edge.finalize()
  }

  let explicit_ranks : Map[String, Int64] = Map([])
  if delta.upsert_classes.length() > 0 {
    let st_cls = match
      db.prepare(
        "INSERT OR REPLACE INTO ont_classes(workspace_id, class_id, parent_class_id, version, rank_cert) VALUES (?1, ?2, ?3, ?4, ?5);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    let st_clr_sc = match
      db.prepare(
        "DELETE FROM ont_subclass_edges WHERE workspace_id = ?1 AND child_class_id = ?2;",
      ) {
      Err(e) => {
        st_cls.finalize()
        return fail(e)
      }
      Ok(s) => s
    }
    let st_sc = match
      db.prepare(
        "INSERT OR IGNORE INTO ont_subclass_edges(workspace_id, child_class_id, parent_class_id) VALUES (?1, ?2, ?3);",
      ) {
      Err(e) => {
        st_cls.finalize()
        st_clr_sc.finalize()
        return fail(e)
      }
      Ok(s) => s
    }
    for c in delta.upsert_classes {
      if c.class_id.length() == 0 {
        st_cls.finalize()
        st_clr_sc.finalize()
        st_sc.finalize()
        return fail(InvalidInput("empty class_id"))
      }
      let init_rank = match c.rank_cert {
        Some(r) => {
          explicit_ranks.set(c.class_id, r)
          r
        }
        None => 0L
      }
      st_cls.reset()
      let _ = st_cls.bind_text(1, delta.workspace_id)
      let _ = st_cls.bind_text(2, c.class_id)
      match c.parent_class_id {
        Some(p) =>
          if p.length() > 0 {
            let _ = st_cls.bind_text(3, p)
          } else {
            let _ = st_cls.bind_null(3)
          }
        None => {
          let _ = st_cls.bind_null(3)
        }
      }
      let _ = st_cls.bind_int64(4, next_ont_ver)
      let _ = st_cls.bind_int64(5, init_rank)
      if st_cls.step() != SQLITE_DONE {
        st_cls.finalize()
        st_clr_sc.finalize()
        st_sc.finalize()
        return fail(StorageError("upsert ont_class failed"))
      }
      st_clr_sc.reset()
      let _ = st_clr_sc.bind_text(1, delta.workspace_id)
      let _ = st_clr_sc.bind_text(2, c.class_id)
      ignore(st_clr_sc.step())
      match c.parent_class_id {
        Some(p) =>
          if p.length() > 0 {
            st_sc.reset()
            let _ = st_sc.bind_text(1, delta.workspace_id)
            let _ = st_sc.bind_text(2, c.class_id)
            let _ = st_sc.bind_text(3, p)
            ignore(st_sc.step())
            added_subclass.push((c.class_id, p))
          }
        None => ()
      }
      for ep in c.extra_parents {
        if ep.length() > 0 {
          st_sc.reset()
          let _ = st_sc.bind_text(1, delta.workspace_id)
          let _ = st_sc.bind_text(2, c.class_id)
          let _ = st_sc.bind_text(3, ep)
          ignore(st_sc.step())
          added_subclass.push((c.class_id, ep))
        }
      }
    }
    st_cls.finalize()
    st_clr_sc.finalize()
    st_sc.finalize()
  }

  if delta.upsert_subclass_edges.length() > 0 {
    let st_sc = match
      db.prepare(
        "INSERT OR IGNORE INTO ont_subclass_edges(workspace_id, child_class_id, parent_class_id) VALUES (?1, ?2, ?3);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for e in delta.upsert_subclass_edges {
      st_sc.reset()
      let _ = st_sc.bind_text(1, delta.workspace_id)
      let _ = st_sc.bind_text(2, e.0)
      let _ = st_sc.bind_text(3, e.1)
      if st_sc.step() != SQLITE_DONE {
        st_sc.finalize()
        return fail(StorageError("upsert ont_subclass_edge failed"))
      }
      added_subclass.push((e.0, e.1))
    }
    st_sc.finalize()
  }

  if delta.upsert_disjoint.length() > 0 {
    let st = match
      db.prepare(
        "INSERT OR IGNORE INTO ont_disjoint(workspace_id, class_a, class_b) VALUES (?1, ?2, ?3);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for d in delta.upsert_disjoint {
      let (a, b) = kg_canon_pair(d.class_a, d.class_b)
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, a)
      let _ = st.bind_text(3, b)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("upsert ont_disjoint failed"))
      }
    }
    st.finalize()
  }

  if delta.upsert_relations.length() > 0 {
    let st = match
      db.prepare(
        "INSERT OR REPLACE INTO ont_relations(workspace_id, rel_name, domain_class, range_class, min_card, max_card) VALUES (?1, ?2, ?3, ?4, ?5, ?6);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for r in delta.upsert_relations {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, r.rel_name)
      let _ = st.bind_text(3, r.domain_class)
      let _ = st.bind_text(4, r.range_class)
      let _ = st.bind_int64(5, r.min_card.to_int64())
      let _ = st.bind_int64(6, r.max_card.to_int64())
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("upsert ont_relations failed"))
      }
    }
    st.finalize()
  }

  if delta.upsert_properties.length() > 0 {
    let st = match
      db.prepare(
        "INSERT OR REPLACE INTO ont_properties(workspace_id, class_id, prop_name, value_type, min_card, max_card) VALUES (?1, ?2, ?3, ?4, ?5, ?6);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for p in delta.upsert_properties {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, p.class_id)
      let _ = st.bind_text(3, p.prop_name)
      let _ = st.bind_text(4, p.value_type)
      let _ = st.bind_int64(5, p.min_card.to_int64())
      let _ = st.bind_int64(6, p.max_card.to_int64())
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("upsert ont_properties failed"))
      }
    }
    st.finalize()
  }

  if delta.upsert_entity_types.length() > 0 {
    let st = match
      db.prepare(
        "INSERT OR IGNORE INTO ont_entity_types(workspace_id, entity_id, class_id) VALUES (?1, ?2, ?3);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for et in delta.upsert_entity_types {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, et.entity_id)
      let _ = st.bind_text(3, et.class_id)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("upsert ont_entity_types failed"))
      }
    }
    st.finalize()
  }

  if delta.upsert_entity_props.length() > 0 {
    let st = match
      db.prepare(
        "INSERT OR REPLACE INTO ont_entity_props(workspace_id, entity_id, prop_name, prop_value, value_type) VALUES (?1, ?2, ?3, ?4, ?5);",
      ) {
      Err(e) => return fail(e)
      Ok(s) => s
    }
    for ep in delta.upsert_entity_props {
      st.reset()
      let _ = st.bind_text(1, delta.workspace_id)
      let _ = st.bind_text(2, ep.entity_id)
      let _ = st.bind_text(3, ep.prop_name)
      let _ = st.bind_text(4, ep.prop_value)
      let _ = st.bind_text(5, ep.value_type)
      if st.step() != SQLITE_DONE {
        st.finalize()
        return fail(StorageError("upsert ont_entity_props failed"))
      }
    }
    st.finalize()
  }

  // Validate complete proposed state atomically BEFORE commit!
  match
    kg_validate_workspace_tx(
      db,
      delta.workspace_id,
      added_subclass,
      added_partof,
      explicit_ranks,
      validation_work_budget,
    ) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }

  let digest = match compute_graph_digest(db, delta.workspace_id) {
    Err(e) => return fail(e)
    Ok(d) => d
  }
  let next_meta : KgMeta = {
    workspace_id: delta.workspace_id,
    generation: next_gen,
    graph_digest: digest,
    ontology_version: next_ont_ver,
    ranking_profile: next_profile,
  }
  match kg_write_meta_tx(db, next_meta) {
    Err(e) => return fail(e)
    Ok(_) => ()
  }

  // Record delta receipt for idempotent replay / conflict detection
  let st_log = match
    db.prepare(
      "INSERT INTO kg_delta_log(workspace_id, delta_id, base_generation, target_generation, payload_digest) VALUES (?1, ?2, ?3, ?4, ?5);",
    ) {
    Err(e) => return fail(e)
    Ok(s) => s
  }
  let _ = st_log.bind_text(1, delta.workspace_id)
  let _ = st_log.bind_text(2, delta.delta_id)
  let _ = st_log.bind_int64(3, delta.expected_base_generation)
  let _ = st_log.bind_int64(4, next_gen)
  let _ = st_log.bind_text(5, payload_digest)
  let log_ins_rc = st_log.step()
  st_log.finalize()
  if log_ins_rc != SQLITE_DONE {
    return fail(StorageError("insert kg_delta_log failed: " + db.errmsg()))
  }

  match db.exec("COMMIT;") {
    Err(e) => return fail(e)
    Ok(_) => Ok(next_meta)
  }
}

///|
/// Replays a list of retained ordered deltas onto a projection database idempotently
/// (`SRC-043` Scenario: Replay and generation gap):
/// - Orders deltas by `expected_base_generation`.
/// - Idempotently skips duplicate deltas already recorded with identical `payload_digest`.
/// - Rejects conflicting `delta_id` reuse with `ReceiptConflict`.
/// - Stops cleanly with `Err(StaleGeneration(...))` on any generation gap without
///   publishing mixed generations.
pub fn kg_sync_deltas_ordered(
  db : SqlDb,
  workspace_id : String,
  deltas : Array[KgDeltaBatch],
  validation_work_budget? : Int = KG_DEFAULT_VALIDATION_BUDGET,
) -> Result[KgDeltaSyncReport, DreamscapeError] {
  let ordered = deltas.copy()
  ordered.sort_by(fn(a, b) {
    if a.expected_base_generation < b.expected_base_generation {
      -1
    } else if a.expected_base_generation > b.expected_base_generation {
      1
    } else {
      kg_lex_cmp(a.delta_id, b.delta_id)
    }
  })

  let mut applied = 0
  let mut skipped = 0
  for d in ordered {
    if d.workspace_id != workspace_id {
      return Err(
        WorkspaceScopeError(
          "delta workspace '" +
          d.workspace_id +
          "' does not match target '" +
          workspace_id +
          "'",
        ),
      )
    }
    let payload_digest = compute_delta_payload_digest(d)
    // Check if already applied idempotently
    let st_chk = match
      db.prepare(
        "SELECT payload_digest FROM kg_delta_log WHERE workspace_id = ?1 AND delta_id = ?2;",
      ) {
      Err(e) => return Err(e)
      Ok(s) => s
    }
    let _ = st_chk.bind_text(1, workspace_id)
    let _ = st_chk.bind_text(2, d.delta_id)
    let rc = st_chk.step()
    if rc == SQLITE_ROW {
      let existing_dig = st_chk.col_text(0)
      st_chk.finalize()
      if constant_time_eq_str(existing_dig, payload_digest) {
        skipped = skipped + 1
        continue
      } else {
        return Err(
          ReceiptConflict(
            "conflicting payload for already-applied delta_id '" +
            d.delta_id +
            "'",
          ),
        )
      }
    }
    st_chk.finalize()

    match kg_apply_delta(db, d, validation_work_budget~) {
      Err(e) => return Err(e)
      Ok(_) => applied = applied + 1
    }
  }

  let final_meta = match kg_read_meta(db, workspace_id) {
    Err(e) => return Err(e)
    Ok(Some(m)) => m
    Ok(None) =>
      return Err(
        StaleGeneration("workspace has no committed generation after sync"),
      )
  }
  Ok({
    applied_count: applied,
    skipped_replays: skipped,
    final_generation: final_meta.generation,
    graph_digest: final_meta.graph_digest,
  })
}
