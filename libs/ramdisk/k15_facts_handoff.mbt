///|
/// K15 Facts, Global Supersession, Append-Only Orchestration History,
/// Deterministic Handoff Query, Parity & Epoch Transfer, Allowlisted Off-Host
/// Recovery, and Versioned Delegation (`SRC-044` through `SRC-050`).

// ============================================================================
// Private Utility Helpers (`k15f_` prefix)
// ============================================================================

///|
fn k15f_ascii_lower(s : String) -> String {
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
fn k15f_trim_space(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end &&
        (chars[start] == ' ' ||
        chars[start] == '\t' ||
        chars[start] == '\n' ||
        chars[start] == '\r') {
    start = start + 1
  }
  while end > start &&
        (chars[end - 1] == ' ' ||
        chars[end - 1] == '\t' ||
        chars[end - 1] == '\n' ||
        chars[end - 1] == '\r') {
    end = end - 1
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn k15f_contains_substr(haystack : String, needle : String) -> Bool {
  let h = haystack.to_array()
  let n = needle.to_array()
  if n.length() == 0 {
    return false
  }
  if n.length() > h.length() {
    return false
  }
  let limit = h.length() - n.length()
  for i = 0; i <= limit; i = i + 1 {
    let mut matched = true
    for j = 0; j < n.length(); j = j + 1 {
      if h[i + j] != n[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn k15f_str_lt(a : String, b : String) -> Bool {
  let ac = a.to_array()
  let bc = b.to_array()
  let min_len = if ac.length() < bc.length() { ac.length() } else { bc.length() }
  for i = 0; i < min_len; i = i + 1 {
    let ai = ac[i].to_int()
    let bi = bc[i].to_int()
    if ai != bi {
      return ai < bi
    }
  }
  ac.length() < bc.length()
}

///|
fn k15f_sort_strings(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for item in items {
    out.push(item)
  }
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && k15f_str_lt(key, out[j]) {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn k15f_sort_int64s(items : Array[Int64]) -> Array[Int64] {
  let out : Array[Int64] = []
  for item in items {
    out.push(item)
  }
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && key < out[j] {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn k15f_str_array_contains(items : Array[String], target : String) -> Bool {
  for item in items {
    if item == target {
      return true
    }
  }
  false
}

///|
fn k15f_estimate_tokens(text : String) -> Int {
  let len = text.length()
  if len <= 0 {
    1
  } else {
    (len + 3) / 4
  }
}

///|
fn k15f_bool_json(b : Bool) -> String {
  if b {
    "true"
  } else {
    "false"
  }
}

///|
fn k15f_is_allowlisted_metadata_key(key : String) -> Bool {
  key == "repo_id" ||
  key == "tree_sha" ||
  key == "ruling_epoch" ||
  key == "bundle_id" ||
  key == "snapshot_id" ||
  key == "manifest_hash" ||
  key == "workspace_root_id" ||
  key == "source_set_id"
}

///|
fn k15f_normalize_key_name(key : String) -> String {
  let trimmed = k15f_trim_space(key)
  let sb = StringBuilder()
  for c in trimmed.to_array() {
    if c == '-' {
      sb.write_char('_')
    } else {
      let code = c.to_int()
      if code >= 65 && code <= 90 {
        sb.write_char(Int::unsafe_to_char(code + 32))
      } else {
        sb.write_char(c)
      }
    }
  }
  sb.to_string()
}

///|
/// Matches WHOLE secret-bearing key names (case-insensitive, `-` normalized to `_`).
/// Never false-flags benign keys like `token_count`, `token_budget`, or `seed_count` (`Fable #23`).
fn k15f_is_secret_key(key : String) -> Bool {
  match k15f_normalize_key_name(key) {
    "secret"
    | "secrets"
    | "client_secret"
    | "api_secret"
    | "shared_secret"
    | "jwt_secret"
    | "token"
    | "api_token"
    | "access_token"
    | "refresh_token"
    | "auth_token"
    | "bearer_token"
    | "session_token"
    | "oauth_token"
    | "github_token"
    | "gitlab_token"
    | "slack_token"
    | "password"
    | "passwd"
    | "passphrase"
    | "db_password"
    | "api_key"
    | "apikey"
    | "private_key"
    | "signing_key"
    | "ssh_key"
    | "secret_key"
    | "encryption_key"
    | "master_key"
    | "credential"
    | "credentials"
    | "bearer"
    | "authorization"
    | "cookie"
    | "set_cookie"
    | "mnemonic"
    | "seed"
    | "seed_phrase"
    | "recovery_seed"
    | "auth_header"
    | "log_body"
    | "id_rsa"
    | "id_ed25519"
    | ".env" => true
    _ => false
  }
}

///|
/// Checks each path segment and filename stem of an artifact path/ID against whole secret key names.
fn k15f_is_secret_artifact_name(path_or_id : String) -> Bool {
  if k15f_is_secret_key(path_or_id) {
    return true
  }
  for part in path_or_id.split("/") {
    let seg = part.to_owned()
    if k15f_is_secret_key(seg) {
      return true
    }
    // Check stem before last '.' (e.g. `api_token.json` -> `api_token`)
    let chars = seg.to_array()
    let mut dot = -1
    for i = chars.length() - 1; i >= 0; i = i - 1 {
      if chars[i] == '.' {
        dot = i
        break
      }
    }
    if dot > 0 {
      let sb = StringBuilder()
      for i = 0; i < dot; i = i + 1 {
        sb.write_char(chars[i])
      }
      if k15f_is_secret_key(sb.to_string()) {
        return true
      }
    }
  }
  false
}

///|
fn k15f_is_base64url_char(c : Char) -> Bool {
  let code = c.to_int()
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 90) ||
  (code >= 97 && code <= 122) ||
  c == '-' ||
  c == '_'
}

///|
/// Detects JWT tokens (`eyJ<header>.eyJ<payload>.<sig>` or unsigned `eyJ<hdr>.eyJ<pay>.`) (`Fable #23`).
fn k15f_contains_jwt(val : String) -> Bool {
  let chars = val.to_array()
  let n = chars.length()
  if n < 15 {
    return false
  }
  for i = 0; i <= n - 15; i = i + 1 {
    if chars[i] == 'e' && chars[i + 1] == 'y' && chars[i + 2] == 'J' {
      // Ensure token start boundary (avoid matching mid-word)
      if i > 0 && k15f_is_base64url_char(chars[i - 1]) {
        continue
      }
      let mut j = i + 3
      while j < n && k15f_is_base64url_char(chars[j]) {
        j = j + 1
      }
      let hdr_len = j - i
      if hdr_len >= 6 && j + 4 < n && chars[j] == '.' {
        let pay_start = j + 1
        if chars[pay_start] == 'e' &&
          chars[pay_start + 1] == 'y' &&
          chars[pay_start + 2] == 'J' {
          let mut k = pay_start + 3
          while k < n && k15f_is_base64url_char(chars[k]) {
            k = k + 1
          }
          let pay_len = k - pay_start
          if pay_len >= 6 && k < n && chars[k] == '.' {
            return true
          }
        }
      }
    }
  }
  false
}

///|
fn k15f_is_ascii_alnum(c : Char) -> Bool {
  let code = c.to_int()
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 90) ||
  (code >= 97 && code <= 122)
}

///|
fn k15f_is_ascii_upper_alnum(c : Char) -> Bool {
  let code = c.to_int()
  (code >= 48 && code <= 57) || (code >= 65 && code <= 90)
}

///|
/// Detects OpenAI/Anthropic/Stripe-style `sk-` API secrets with an ASCII alphanumeric-only
/// left boundary and minimum realistic length: `(^|[^A-Za-z0-9])sk-[A-Za-z0-9_-]{20,}`
/// (`Fable N6`, `Fable B4`).
/// Catches delimiter-prefixed leaks such as `foo-sk-<20+ chars>` and `key_sk-<20+ chars>`,
/// while avoiding false positives on ordinary hyphenated words such as `disk-governor`,
/// `task-12`, `risk-factor`, or `risk-assessment`.
fn k15f_contains_sk_secret(val : String) -> Bool {
  let chars = val.to_array()
  let n = chars.length()
  if n < 23 {
    return false
  }
  for i = 0; i <= n - 23; i = i + 1 {
    if chars[i] == 's' && chars[i + 1] == 'k' && chars[i + 2] == '-' {
      if i > 0 && k15f_is_ascii_alnum(chars[i - 1]) {
        continue
      }
      let mut j = i + 3
      while j < n && k15f_is_base64url_char(chars[j]) {
        j = j + 1
      }
      if j - (i + 3) >= 20 {
        return true
      }
    }
  }
  false
}

///|
/// Detects AWS access key IDs with strict alphanumeric boundaries and exact 20-char shape:
/// `(^|[^A-Za-z0-9])(AKIA|ASIA)[0-9A-Z]{16}([^A-Za-z0-9]|$)` (`Fable N6`).
/// Avoids false positives on substrings such as `ASIA-pacific` or short prefixes.
fn k15f_contains_aws_key_id(val : String) -> Bool {
  let chars = val.to_array()
  let n = chars.length()
  if n < 20 {
    return false
  }
  for i = 0; i <= n - 20; i = i + 1 {
    if chars[i] == 'A' &&
      (chars[i + 1] == 'K' || chars[i + 1] == 'S') &&
      chars[i + 2] == 'I' &&
      chars[i + 3] == 'A' {
      if i > 0 && k15f_is_ascii_alnum(chars[i - 1]) {
        continue
      }
      if i + 20 < n && k15f_is_ascii_alnum(chars[i + 20]) {
        continue
      }
      let mut ok = true
      for j = 4; j < 20; j = j + 1 {
        if !k15f_is_ascii_upper_alnum(chars[i + j]) {
          ok = false
          break
        }
      }
      if ok {
        return true
      }
    }
  }
  false
}

///|
fn k15f_contains_secret_value(val : String) -> Bool {
  let low = k15f_ascii_lower(val)
  k15f_contains_sk_secret(val) ||
  k15f_contains_substr(val, "ghp_") ||
  k15f_contains_substr(val, "gho_") ||
  k15f_contains_substr(val, "ghu_") ||
  k15f_contains_substr(val, "ghs_") ||
  k15f_contains_substr(val, "ghr_") ||
  k15f_contains_substr(val, "github_pat_") ||
  k15f_contains_substr(val, "glpat-") ||
  k15f_contains_substr(val, "xoxp-") ||
  k15f_contains_substr(val, "xoxb-") ||
  k15f_contains_substr(val, "xoxa-") ||
  k15f_contains_substr(val, "xoxr-") ||
  k15f_contains_substr(val, "xoxs-") ||
  k15f_contains_aws_key_id(val) ||
  k15f_contains_substr(val, "BEGIN PRIVATE KEY") ||
  k15f_contains_substr(val, "BEGIN OPENSSH PRIVATE KEY") ||
  k15f_contains_substr(val, "BEGIN RSA PRIVATE KEY") ||
  k15f_contains_substr(val, "BEGIN EC PRIVATE KEY") ||
  k15f_contains_jwt(val) ||
  k15f_contains_substr(low, "bearer ") ||
  k15f_contains_substr(low, "password=") ||
  k15f_contains_substr(low, "api_key=") ||
  k15f_contains_substr(low, "secret=") ||
  k15f_contains_substr(low, "token=")
}

// ============================================================================
// SRC-044: Typed Source-Bound Facts
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum K15FactKind {
  OrderDirective
  RulingPolicy
  ExecutionReceipt
  CommitProvenance
  ProgramCountClaim
  AuditFinding
  BuilderAvailability
  CostMetric
  WorkspaceNote
  OperationalAssertion
}

///|
#derive(Eq, Debug)
pub(all) enum K15FactAuthority {
  OwnerRuling
  VerifiedEvidence
  AdvisoryNote
  UnboundClaim
}

///|
#derive(Eq, Debug)
pub(all) enum K15SourceKind {
  OrderFile
  RulingRecord
  ReceiptRecord
  CommitRecord
  WorkspaceNoteFile
  UnboundExternal
}

///|
#derive(Eq, Debug)
pub(all) struct K15FactSource {
  source_kind : K15SourceKind
  source_id : String
  revision : String
  digest : String
  authenticated : Bool
  evidence_set_id : String
}

///|
#derive(Eq, Debug)
pub(all) enum K15FactStatus {
  Active
  AdvisoryOnly
  DisputedUnresolved
  Superseded(String, Int64)
}

///|
#derive(Eq, Debug)
pub(all) struct K15Fact {
  fact_id : String
  sequence : Int64
  kind : K15FactKind
  authority : K15FactAuthority
  subject_key : String
  claim_value : String
  claim_text : String
  measured : Bool
  source : K15FactSource
  status : K15FactStatus
  superseded_by : String
  historical_only : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct K15FactInput {
  fact_id : String
  kind : K15FactKind
  subject_key : String
  claim_value : String
  claim_text : String
  measured : Bool
  source : K15FactSource
  raw_payload : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15DisputeRecord {
  subject_key : String
  fact_ids : Array[String]
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15AcceptedFactState {
  declared_evidence_set_id : String
  accepted_facts : Array[K15Fact]
  advisory_facts : Array[K15Fact]
  unresolved_disputes : Array[K15DisputeRecord]
  unknown_metrics : Array[String]
  program_counts : Map[String, String]
}

// ============================================================================
// SRC-045: Global Supersession Guard Types
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct K15SupersessionEdge {
  predecessor_id : String
  replacement_id : String
  predecessor_seq : Int64
  replacement_seq : Int64
}

///|
#derive(Eq, Debug)
pub(all) enum K15LintViolation {
  DeadFactCitation(String, String)
  InlineDeadFactId(String, String)
  SuppressedClaimText(String, String, String)
  SupersededSubjectValueClaim(String, String, String, String)
  ParaphrasedSuppressedClaim(String, String, String)
  UncitedSubjectForSupersededFact(String, String, String)
}

///|
#derive(Eq, Debug)
pub(all) struct K15DeadFactLintResult {
  passed : Bool
  violations : Array[K15LintViolation]
}

///|
#derive(Eq, Debug)
pub(all) enum K15ManagedOutputKind {
  ManagedHandoff
  ManagedBrief
  ManagedPrompt
  OperationalInstruction
  NonOperationalProse
}

///|
#derive(Eq, Debug)
pub(all) enum K15ProseIngressOutcome {
  ManagedOutputAccepted
  AdvisoryRetained(K15DeadFactLintResult)
}

///|
#derive(Eq, Debug)
pub(all) struct K15FactStore {
  mut next_seq : Int64
  mut generation : Int64
  facts : Map[String, K15Fact]
  fact_order : Array[String]
  dead_fact_ids : Map[String, String]
  suppressed_claims : Map[String, (String, String)]
  supersession_edges : Array[K15SupersessionEdge]
  predecessor_of : Map[String, String]
}

///|
pub fn K15FactStore::new() -> K15FactStore {
  {
    next_seq: 1L,
    generation: 0L,
    facts: Map([]),
    fact_order: [],
    dead_fact_ids: Map([]),
    suppressed_claims: Map([]),
    supersession_edges: [],
    predecessor_of: Map([]),
  }
}

///|
fn k15f_fact_authority_rank(auth : K15FactAuthority) -> Int {
  match auth {
    OwnerRuling => 3
    VerifiedEvidence => 2
    AdvisoryNote => 1
    UnboundClaim => 0
  }
}

///|
fn k15f_is_authoritative_source_kind(sk : K15SourceKind) -> Bool {
  match sk {
    OrderFile | RulingRecord | ReceiptRecord | CommitRecord => true
    WorkspaceNoteFile | UnboundExternal => false
  }
}

///|
fn k15f_derive_authority(
  kind : K15FactKind,
  source : K15FactSource,
) -> K15FactAuthority {
  match kind {
    WorkspaceNote => K15FactAuthority::AdvisoryNote
    _ =>
      match source.source_kind {
        WorkspaceNoteFile => K15FactAuthority::AdvisoryNote
        UnboundExternal => K15FactAuthority::UnboundClaim
        OrderFile | RulingRecord =>
          if source.authenticated {
            K15FactAuthority::OwnerRuling
          } else {
            K15FactAuthority::UnboundClaim
          }
        ReceiptRecord | CommitRecord =>
          if source.authenticated {
            K15FactAuthority::VerifiedEvidence
          } else {
            K15FactAuthority::UnboundClaim
          }
      }
  }
}

///|
fn k15f_validate_source_binding(
  source : K15FactSource,
  raw_payload : String,
) -> Result[Unit, DreamscapeError] {
  let require_strict = k15f_is_authoritative_source_kind(source.source_kind) ||
    source.source_kind == WorkspaceNoteFile
  if require_strict && source.authenticated {
    if source.source_id.length() == 0 ||
      source.revision.length() == 0 ||
      source.digest.length() == 0 {
      return Err(
        InvalidInput(
          "authenticated source requires non-empty source_id, revision, and digest",
        ),
      )
    }
    if raw_payload.length() > 0 {
      let computed = sha256_hex(raw_payload)
      if !constant_time_eq_str(computed, source.digest) {
        return Err(
          CorruptStorage(
            "source digest mismatch for source_id=" + source.source_id,
          ),
        )
      }
    }
  } else if source.source_kind == WorkspaceNoteFile {
    if source.source_id.length() == 0 ||
      source.revision.length() == 0 ||
      source.digest.length() == 0 {
      return Err(
        InvalidInput(
          "workspace note requires source_id, revision, and digest provenance",
        ),
      )
    }
    if raw_payload.length() > 0 {
      let computed = sha256_hex(raw_payload)
      if !constant_time_eq_str(computed, source.digest) {
        return Err(
          CorruptStorage(
            "workspace note digest mismatch for source_id=" + source.source_id,
          ),
        )
      }
    }
  }
  Ok(())
}

///|
fn k15f_collect_chain_seqs(
  store : K15FactStore,
  predecessor_id : String,
  replacement_seq : Int64,
) -> FixedArray[Int64] {
  let rev_seqs : Array[Int64] = []
  let mut cur = predecessor_id
  let mut steps = 0
  let max_steps = store.fact_order.length() + 2
  while steps < max_steps {
    match store.facts.get(cur) {
      Some(f) => rev_seqs.push(f.sequence)
      None => break
    }
    match store.predecessor_of.get(cur) {
      Some(prev_id) => {
        cur = prev_id
        steps = steps + 1
      }
      None => break
    }
  }
  let total = rev_seqs.length() + 1
  let arr : FixedArray[Int64] = FixedArray::make(total, 0L)
  for i = 0; i < rev_seqs.length(); i = i + 1 {
    arr[i] = rev_seqs[rev_seqs.length() - 1 - i]
  }
  arr[total - 1] = replacement_seq
  arr
}

///|
fn k15f_is_reachable_in_supersession(
  store : K15FactStore,
  start_id : String,
  target_id : String,
) -> Bool {
  let mut cur = start_id
  let mut steps = 0
  let limit = store.fact_order.length() + 2
  while steps < limit {
    if cur == target_id {
      return true
    }
    match store.dead_fact_ids.get(cur) {
      Some(next_id) => {
        cur = next_id
        steps = steps + 1
      }
      None => return false
    }
  }
  false
}

///|
/// SRC-044: Ingest a typed K15 workflow assertion into `K15FactStore`.
/// - Authenticated order/ruling/receipt/commit fixtures bind verified source ID, revision, and digest.
/// - Workspace notes ALWAYS retain `AdvisoryNote` / `AdvisoryOnly` provenance even when repeating rulings.
/// - Unbound or unauthenticated findings remain `UnboundClaim` / `DisputedUnresolved`.
/// - Conflicting non-advisory assertions on the same `subject_key` remain `DisputedUnresolved`
///   unless backed by a single declared verified evidence set or resolved by an authorized ruling.
pub fn ingest_k15_fact(
  store : K15FactStore,
  input : K15FactInput,
) -> Result[K15Fact, DreamscapeError] {
  if input.fact_id.length() == 0 ||
    input.subject_key.length() == 0 ||
    input.claim_value.length() == 0 {
    return Err(
      InvalidInput("fact_id, subject_key, and claim_value must be non-empty"),
    )
  }
  match store.facts.get(input.fact_id) {
    Some(_) =>
      return Err(
        AuthorityConflict("duplicate fact_id already registered: " + input.fact_id),
      )
    None => ()
  }
  match k15f_validate_source_binding(input.source, input.raw_payload) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let authority = k15f_derive_authority(input.kind, input.source)
  let seq = store.next_seq
  if seq < 1L || seq == 9223372036854775807L {
    return Err(CapacityExceeded("fact sequence exhausted"))
  }

  let mut status = match authority {
    AdvisoryNote => K15FactStatus::AdvisoryOnly
    UnboundClaim => K15FactStatus::DisputedUnresolved
    OwnerRuling | VerifiedEvidence => K15FactStatus::Active
  }

  // Detect contradictory non-advisory assertions on the same subject_key
  // (excluding program count claims backed by distinct verified evidence sets,
  // which are disambiguated by declared verified evidence set on query, while
  // contradictory claims within the same set or for general subjects dispute both).
  if status == K15FactStatus::Active {
    let conflicting_ids : Array[String] = []
    for fid in store.fact_order {
      match store.facts.get(fid) {
        Some(existing) =>
          if existing.subject_key == input.subject_key &&
            !existing.historical_only &&
            existing.authority != K15FactAuthority::AdvisoryNote &&
            existing.authority != K15FactAuthority::UnboundClaim &&
            existing.claim_value != input.claim_value {
            let distinct_ev_sets = input.kind == K15FactKind::ProgramCountClaim &&
              existing.kind == K15FactKind::ProgramCountClaim &&
              input.source.evidence_set_id.length() > 0 &&
              existing.source.evidence_set_id.length() > 0 &&
              input.source.evidence_set_id != existing.source.evidence_set_id
            if !distinct_ev_sets {
              conflicting_ids.push(fid)
            }
          }
        None => ()
      }
    }
    if conflicting_ids.length() > 0 {
      status = K15FactStatus::DisputedUnresolved
      for cid in conflicting_ids {
        match store.facts.get(cid) {
          Some(existing) =>
            store.facts[cid] = {
              ..existing,
              status: K15FactStatus::DisputedUnresolved,
            }
          None => ()
        }
      }
    }
  }

  let fact : K15Fact = {
    fact_id: input.fact_id,
    sequence: seq,
    kind: input.kind,
    authority,
    subject_key: input.subject_key,
    claim_value: input.claim_value,
    claim_text: if input.claim_text.length() > 0 {
      input.claim_text
    } else {
      input.claim_value
    },
    measured: input.measured,
    source: input.source,
    status,
    superseded_by: "",
    historical_only: false,
  }

  store.next_seq = seq + 1L
  store.facts[fact.fact_id] = fact
  store.fact_order.push(fact.fact_id)
  Ok(fact)
}

///|
/// SRC-044: Derive the accepted state for a lead query given the declared verified evidence set.
/// - Program counts use ONLY verified measured facts from `declared_evidence_set_id`.
/// - Unsupported or unmeasured metrics (e.g. unmeasured cost claims) remain unknown.
/// - Conflicting assertions and unbound findings remain in `unresolved_disputes`
///   until an authorized resolution is recorded.
/// - Workspace notes stay strictly in `advisory_facts`.
pub fn query_accepted_fact_state(
  store : K15FactStore,
  declared_evidence_set_id : String,
) -> K15AcceptedFactState {
  let accepted_facts : Array[K15Fact] = []
  let advisory_facts : Array[K15Fact] = []
  let unresolved_disputes : Array[K15DisputeRecord] = []
  let unknown_metrics : Array[String] = []
  let program_counts : Map[String, String] = Map([])

  // Group live facts by subject_key for deterministic conflict/dispute reporting
  let disputed_by_subject : Map[String, Array[String]] = Map([])
  let disputed_reason : Map[String, String] = Map([])
  let program_count_candidates : Map[String, Array[K15Fact]] = Map([])

  for fid in store.fact_order {
    match store.facts.get(fid) {
      Some(f) => {
        if f.historical_only {
          continue
        }
        match f.status {
          Superseded(_, _) => continue
          AdvisoryOnly => {
            advisory_facts.push(f)
            continue
          }
          DisputedUnresolved => {
            let ids = match disputed_by_subject.get(f.subject_key) {
              Some(arr) => arr
              None => []
            }
            ids.push(f.fact_id)
            disputed_by_subject[f.subject_key] = ids
            let reason = match f.authority {
              UnboundClaim => "unbound_or_unauthenticated_claim"
              _ => "conflicting_assertions_unresolved"
            }
            disputed_reason[f.subject_key] = reason
            continue
          }
          Active => ()
        }

        // Unmeasured cost/metric claims stay unknown (never accepted as measured truth)
        if f.kind == K15FactKind::CostMetric && !f.measured {
          if !k15f_str_array_contains(unknown_metrics, f.subject_key) {
            unknown_metrics.push(f.subject_key)
          }
          continue
        }
        if !f.measured && f.kind == K15FactKind::ProgramCountClaim {
          if !k15f_str_array_contains(unknown_metrics, f.subject_key) {
            unknown_metrics.push(f.subject_key)
          }
          continue
        }

        // Program counts must match the declared verified evidence set
        if f.kind == K15FactKind::ProgramCountClaim {
          let arr = match program_count_candidates.get(f.subject_key) {
            Some(v) => v
            None => []
          }
          arr.push(f)
          program_count_candidates[f.subject_key] = arr
          continue
        }

        accepted_facts.push(f)
      }
      None => ()
    }
  }

  // Evaluate ProgramCountClaim candidates against declared_evidence_set_id
  let pc_keys : Array[String] = []
  program_count_candidates.each(fn(k, _) { pc_keys.push(k) })
  for subj in k15f_sort_strings(pc_keys) {
    match program_count_candidates.get(subj) {
      Some(cands) => {
        let matching : Array[K15Fact] = []
        for c in cands {
          if declared_evidence_set_id.length() > 0 &&
            c.source.authenticated &&
            c.source.evidence_set_id == declared_evidence_set_id {
            matching.push(c)
          }
        }
        if matching.length() == 1 {
          let chosen = matching[0]
          program_counts[subj] = chosen.claim_value
          accepted_facts.push(chosen)
        } else if matching.length() > 1 {
          // Check whether all matching agree on claim_value
          let first_val = matching[0].claim_value
          let mut all_agree = true
          let ids : Array[String] = []
          for m in matching {
            ids.push(m.fact_id)
            if m.claim_value != first_val {
              all_agree = false
            }
          }
          if all_agree {
            program_counts[subj] = first_val
            accepted_facts.push(matching[matching.length() - 1])
          } else {
            disputed_by_subject[subj] = ids
            disputed_reason[subj] = "conflicting_counts_in_declared_evidence_set"
          }
        } else {
          // No verified candidate in declared_evidence_set_id
          let ids : Array[String] = []
          for c in cands {
            ids.push(c.fact_id)
          }
          disputed_by_subject[subj] = ids
          disputed_reason[subj] = "missing_declared_verified_evidence_set"
        }
      }
      None => ()
    }
  }

  let disp_keys : Array[String] = []
  disputed_by_subject.each(fn(k, _) { disp_keys.push(k) })
  for subj in k15f_sort_strings(disp_keys) {
    let ids = match disputed_by_subject.get(subj) {
      Some(v) => v
      None => []
    }
    let reason = match disputed_reason.get(subj) {
      Some(r) => r
      None => "unresolved_dispute"
    }
    unresolved_disputes.push({ subject_key: subj, fact_ids: ids, reason })
  }

  {
    declared_evidence_set_id,
    accepted_facts,
    advisory_facts,
    unresolved_disputes,
    unknown_metrics: k15f_sort_strings(unknown_metrics),
    program_counts,
  }
}

///|
/// SRC-044: Resolve disputed assertions on `subject_key` using an authorized `OwnerRuling`.
/// Supersedes all prior disputed/conflicting facts on that subject using `@proofs.supersede_chain_step`.
pub fn resolve_disputed_fact(
  store : K15FactStore,
  subject_key : String,
  resolution_input : K15FactInput,
  resolver_authority : K15FactAuthority,
  expected_generation : Int64,
) -> Result[K15Fact, DreamscapeError] {
  if resolver_authority != K15FactAuthority::OwnerRuling {
    return Err(
      AuthorizationDenied("only OwnerRuling authority may resolve disputed facts"),
    )
  }
  if resolution_input.subject_key != subject_key {
    return Err(
      InvalidInput("resolution subject_key must match target disputed subject"),
    )
  }
  if !resolution_input.source.authenticated ||
    !k15f_is_authoritative_source_kind(resolution_input.source.source_kind) {
    return Err(
      AuthorizationDenied("resolution requires an authenticated authoritative source"),
    )
  }
  match k15f_validate_source_binding(resolution_input.source, resolution_input.raw_payload) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match store.facts.get(resolution_input.fact_id) {
    Some(_) =>
      return Err(
        AuthorityConflict("resolution fact_id already exists: " + resolution_input.fact_id),
      )
    None => ()
  }

  let (gen_ok, next_gen) = @proofs.next_generation_if_current(
    expected_generation,
    store.generation,
  )
  if !gen_ok {
    return Err(
      StaleGeneration(
        "stale store generation during dispute resolution: expected=" +
        expected_generation.to_string() +
        ", current=" +
        store.generation.to_string(),
      ),
    )
  }

  let new_seq = store.next_seq
  if new_seq < 1L || new_seq == 9223372036854775807L {
    return Err(CapacityExceeded("fact sequence exhausted"))
  }

  // Collect all live disputed/active facts on subject_key and verify strict sequence step
  let to_supersede : Array[K15Fact] = []
  for fid in store.fact_order {
    match store.facts.get(fid) {
      Some(f) =>
        if f.subject_key == subject_key &&
          !f.historical_only &&
          f.authority != K15FactAuthority::AdvisoryNote {
          if !@proofs.supersede_chain_step(f.sequence, new_seq) {
            return Err(
              CycleDetected("supersede_chain_step rejected resolution sequence"),
            )
          }
          to_supersede.push(f)
        }
      None => ()
    }
  }
  if to_supersede.length() == 0 {
    return Err(
      InvalidInput("no active or disputed facts found for subject_key=" + subject_key),
    )
  }

  for pred in to_supersede {
    store.facts[pred.fact_id] = {
      ..pred,
      status: K15FactStatus::Superseded(resolution_input.fact_id, new_seq),
      superseded_by: resolution_input.fact_id,
      historical_only: true,
    }
    store.dead_fact_ids[pred.fact_id] = resolution_input.fact_id
    let norm_claim = k15f_trim_space(k15f_ascii_lower(pred.claim_text))
    if norm_claim.length() > 0 &&
      norm_claim != k15f_trim_space(k15f_ascii_lower(resolution_input.claim_text)) {
      store.suppressed_claims[norm_claim] = (
        pred.fact_id,
        resolution_input.fact_id,
      )
    }
    store.supersession_edges.push({
      predecessor_id: pred.fact_id,
      replacement_id: resolution_input.fact_id,
      predecessor_seq: pred.sequence,
      replacement_seq: new_seq,
    })
  }

  let resolved : K15Fact = {
    fact_id: resolution_input.fact_id,
    sequence: new_seq,
    kind: resolution_input.kind,
    authority: K15FactAuthority::OwnerRuling,
    subject_key,
    claim_value: resolution_input.claim_value,
    claim_text: if resolution_input.claim_text.length() > 0 {
      resolution_input.claim_text
    } else {
      resolution_input.claim_value
    },
    measured: resolution_input.measured,
    source: resolution_input.source,
    status: K15FactStatus::Active,
    superseded_by: "",
    historical_only: false,
  }
  store.next_seq = new_seq + 1L
  store.generation = next_gen
  store.facts[resolved.fact_id] = resolved
  store.fact_order.push(resolved.fact_id)
  Ok(resolved)
}

// ============================================================================
// SRC-045: Global Supersession Guard & Dead-Fact Linter
// ============================================================================

///|
/// SRC-045: Supersede `predecessor_id` with a new authorized replacement fact.
/// Calls formally proved `@proofs.supersede_chain_step`, `@proofs.supersede_chain_path_strict`,
/// and `@proofs.next_generation_if_current` to guarantee strict monotonicity, zero self-links,
/// zero cycles, and rejection of stale/unauthorized writers.
pub fn supersede_k15_fact(
  store : K15FactStore,
  predecessor_id : String,
  replacement_input : K15FactInput,
  writer_authority : K15FactAuthority,
  expected_generation : Int64,
) -> Result[K15Fact, DreamscapeError] {
  if predecessor_id.length() == 0 || replacement_input.fact_id.length() == 0 {
    return Err(InvalidInput("predecessor_id and replacement fact_id must be non-empty"))
  }
  if predecessor_id == replacement_input.fact_id {
    return Err(
      CycleDetected("self-link supersession rejected for fact_id=" + predecessor_id),
    )
  }

  let pred = match store.facts.get(predecessor_id) {
    Some(f) => f
    None =>
      return Err(
        InvalidInput("unknown predecessor fact_id: " + predecessor_id),
      )
  }
  if pred.historical_only {
    return Err(
      AuthorityConflict("predecessor fact is already dead/superseded: " + predecessor_id),
    )
  }

  // Authority check: advisory/unbound writers can NEVER supersede facts, and writer
  // authority must be at least as high as predecessor authority (and OwnerRuling for rulings/orders).
  if writer_authority == K15FactAuthority::AdvisoryNote ||
    writer_authority == K15FactAuthority::UnboundClaim {
    return Err(
      AuthorizationDenied("advisory or unbound writer cannot supersede authoritative fact"),
    )
  }
  if k15f_fact_authority_rank(writer_authority) <
    k15f_fact_authority_rank(pred.authority) {
    return Err(
      AuthorizationDenied("insufficient writer authority to supersede " + predecessor_id),
    )
  }
  if !replacement_input.source.authenticated ||
    !k15f_is_authoritative_source_kind(replacement_input.source.source_kind) {
    return Err(
      AuthorizationDenied("replacement fact must carry an authenticated authoritative source"),
    )
  }
  match k15f_validate_source_binding(replacement_input.source, replacement_input.raw_payload) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // Stale writer CAS guard
  let (gen_ok, next_gen) = @proofs.next_generation_if_current(
    expected_generation,
    store.generation,
  )
  if !gen_ok {
    return Err(
      StaleGeneration(
        "stale writer rejected on supersession: expected_gen=" +
        expected_generation.to_string() +
        ", current_gen=" +
        store.generation.to_string(),
      ),
    )
  }

  // If replacement_input.fact_id already exists, verify cycle/sequence impossibility
  match store.facts.get(replacement_input.fact_id) {
    Some(existing_repl) => {
      if !@proofs.supersede_chain_step(pred.sequence, existing_repl.sequence) {
        return Err(
          CycleDetected(
            "supersede_chain_step rejected non-increasing sequence (" +
            pred.sequence.to_string() +
            " -> " +
            existing_repl.sequence.to_string() +
            ")",
          ),
        )
      }
      if k15f_is_reachable_in_supersession(store, existing_repl.fact_id, pred.fact_id) {
        return Err(
          CycleDetected("cyclic supersession rejected between " + pred.fact_id + " and " + existing_repl.fact_id),
        )
      }
      return Err(
        AuthorityConflict("replacement fact_id already registered: " + replacement_input.fact_id),
      )
    }
    None => ()
  }

  let repl_seq = store.next_seq
  if repl_seq < 1L || repl_seq == 9223372036854775807L {
    return Err(CapacityExceeded("fact sequence exhausted"))
  }

  // Formal kernel verification: single step AND full ancestor chain acyclicity!
  if !@proofs.supersede_chain_step(pred.sequence, repl_seq) {
    return Err(
      CycleDetected("formal supersede_chain_step guard rejected transition"),
    )
  }
  let chain_seqs = k15f_collect_chain_seqs(store, predecessor_id, repl_seq)
  if !@proofs.supersede_chain_path_strict(chain_seqs) {
    return Err(
      CycleDetected("formal supersede_chain_path_strict guard rejected chain"),
    )
  }

  let repl_authority = k15f_derive_authority(
    replacement_input.kind,
    replacement_input.source,
  )
  if k15f_fact_authority_rank(repl_authority) <
    k15f_fact_authority_rank(pred.authority) {
    return Err(
      AuthorizationDenied("replacement source authority lower than predecessor"),
    )
  }

  let repl_claim_text = if replacement_input.claim_text.length() > 0 {
    replacement_input.claim_text
  } else {
    replacement_input.claim_value
  }
  let replacement : K15Fact = {
    fact_id: replacement_input.fact_id,
    sequence: repl_seq,
    kind: replacement_input.kind,
    authority: repl_authority,
    subject_key: replacement_input.subject_key,
    claim_value: replacement_input.claim_value,
    claim_text: repl_claim_text,
    measured: replacement_input.measured,
    source: replacement_input.source,
    status: K15FactStatus::Active,
    superseded_by: "",
    historical_only: false,
  }

  // Mark predecessor dead globally while preserving it in explicitly historical views
  store.facts[predecessor_id] = {
    ..pred,
    status: K15FactStatus::Superseded(replacement.fact_id, repl_seq),
    superseded_by: replacement.fact_id,
    historical_only: true,
  }
  store.dead_fact_ids[predecessor_id] = replacement.fact_id
  let norm_dead_claim = k15f_trim_space(k15f_ascii_lower(pred.claim_text))
  let norm_repl_claim = k15f_trim_space(k15f_ascii_lower(repl_claim_text))
  if norm_dead_claim.length() > 0 && norm_dead_claim != norm_repl_claim {
    store.suppressed_claims[norm_dead_claim] = (
      predecessor_id,
      replacement.fact_id,
    )
  }
  store.predecessor_of[replacement.fact_id] = predecessor_id
  store.supersession_edges.push({
    predecessor_id,
    replacement_id: replacement.fact_id,
    predecessor_seq: pred.sequence,
    replacement_seq: repl_seq,
  })
  store.next_seq = repl_seq + 1L
  store.generation = next_gen
  store.facts[replacement.fact_id] = replacement
  store.fact_order.push(replacement.fact_id)
  Ok(replacement)
}

///|
/// SRC-045: Propose linking an existing fact `predecessor_id` to an existing
/// `replacement_id`. Rejects self-links, backwards sequence edges, and transitive cycles
/// using `@proofs.supersede_chain_step` and `@proofs.supersede_chain_path_strict`.
pub fn propose_supersede_existing_fact(
  store : K15FactStore,
  predecessor_id : String,
  replacement_id : String,
  writer_authority : K15FactAuthority,
  expected_generation : Int64,
) -> Result[K15SupersessionEdge, DreamscapeError] {
  if predecessor_id.length() == 0 || replacement_id.length() == 0 {
    return Err(InvalidInput("predecessor_id and replacement_id must be non-empty"))
  }
  if predecessor_id == replacement_id {
    return Err(CycleDetected("self-link supersession rejected: " + predecessor_id))
  }
  let pred = match store.facts.get(predecessor_id) {
    Some(f) => f
    None => return Err(InvalidInput("unknown predecessor fact_id: " + predecessor_id))
  }
  let repl = match store.facts.get(replacement_id) {
    Some(f) => f
    None => return Err(InvalidInput("unknown replacement fact_id: " + replacement_id))
  }
  if writer_authority == K15FactAuthority::AdvisoryNote ||
    writer_authority == K15FactAuthority::UnboundClaim ||
    k15f_fact_authority_rank(writer_authority) <
    k15f_fact_authority_rank(pred.authority) {
    return Err(AuthorizationDenied("unauthorized supersession proposal"))
  }
  let (gen_ok, next_gen) = @proofs.next_generation_if_current(
    expected_generation,
    store.generation,
  )
  if !gen_ok {
    return Err(StaleGeneration("stale writer generation on supersession link"))
  }
  if !@proofs.supersede_chain_step(pred.sequence, repl.sequence) {
    return Err(
      CycleDetected(
        "cycle or backward supersession rejected by supersede_chain_step (" +
        pred.sequence.to_string() +
        " -> " +
        repl.sequence.to_string() +
        ")",
      ),
    )
  }
  if k15f_is_reachable_in_supersession(store, replacement_id, predecessor_id) {
    return Err(CycleDetected("cycle detected in supersession graph"))
  }
  let chain_seqs = k15f_collect_chain_seqs(store, predecessor_id, repl.sequence)
  if !@proofs.supersede_chain_path_strict(chain_seqs) {
    return Err(CycleDetected("chain acyclicity guard rejected link"))
  }
  if pred.historical_only {
    return Err(AuthorityConflict("predecessor already superseded: " + predecessor_id))
  }
  if repl.historical_only {
    return Err(AuthorityConflict("cannot supersede onto a dead replacement: " + replacement_id))
  }

  store.facts[predecessor_id] = {
    ..pred,
    status: K15FactStatus::Superseded(replacement_id, repl.sequence),
    superseded_by: replacement_id,
    historical_only: true,
  }
  store.dead_fact_ids[predecessor_id] = replacement_id
  let norm_dead_claim = k15f_trim_space(k15f_ascii_lower(pred.claim_text))
  let norm_repl_claim = k15f_trim_space(k15f_ascii_lower(repl.claim_text))
  if norm_dead_claim.length() > 0 && norm_dead_claim != norm_repl_claim {
    store.suppressed_claims[norm_dead_claim] = (predecessor_id, replacement_id)
  }
  store.predecessor_of[replacement_id] = predecessor_id
  let edge : K15SupersessionEdge = {
    predecessor_id,
    replacement_id,
    predecessor_seq: pred.sequence,
    replacement_seq: repl.sequence,
  }
  store.supersession_edges.push(edge)
  store.generation = next_gen
  Ok(edge)
}

///|
fn k15f_is_ascii_ws(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\u000b' || c == '\u000c'
}

///|
/// Collapses all runs of whitespace to a single ASCII space, trims ends, and lowercases ASCII (`Fable #8`).
fn k15f_normalize_ws_and_lower(s : String) -> String {
  let sb = StringBuilder()
  let mut in_ws = true
  for c in s.to_array() {
    if k15f_is_ascii_ws(c) {
      if !in_ws {
        sb.write_char(' ')
        in_ws = true
      }
    } else {
      let code = c.to_int()
      if code >= 65 && code <= 90 {
        sb.write_char(Int::unsafe_to_char(code + 32))
      } else {
        sb.write_char(c)
      }
      in_ws = false
    }
  }
  let raw = sb.to_string()
  let chars = raw.to_array()
  if chars.length() > 0 && chars[chars.length() - 1] == ' ' {
    let trimmed = StringBuilder()
    for i = 0; i < chars.length() - 1; i = i + 1 {
      trimmed.write_char(chars[i])
    }
    trimmed.to_string()
  } else {
    raw
  }
}

///|
fn k15f_is_id_token_char(c : Char) -> Bool {
  let code = c.to_int()
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 90) ||
  (code >= 97 && code <= 122) ||
  c == '-' ||
  c == '_'
}

///|
/// Case-insensitive fact ID matcher with strict non-alphanumeric/hyphen/underscore boundaries (`Fable #8`).
/// Matches `f-12` against dead `F-12`, and NEVER false-flags live `F-10` for dead `F-1`.
fn k15f_contains_fact_id_token(text : String, fact_id : String) -> Bool {
  let h = k15f_ascii_lower(text).to_array()
  let n = k15f_ascii_lower(fact_id).to_array()
  let hl = h.length()
  let nl = n.length()
  if nl == 0 || nl > hl {
    return false
  }
  let limit = hl - nl
  for i = 0; i <= limit; i = i + 1 {
    if i > 0 && k15f_is_id_token_char(h[i - 1]) {
      continue
    }
    if i + nl < hl && k15f_is_id_token_char(h[i + nl]) {
      continue
    }
    let mut matched = true
    for j = 0; j < nl; j = j + 1 {
      if h[i + j] != n[j] {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
/// Normalizes prose for deterministic lexical matching (`Sol Med #6`):
/// converts non-alphanumeric separators/punctuation into single ASCII spaces, trims ends,
/// and lowercases ASCII so punctuation or hyphenation tweaks cannot bypass dead-claim matching.
fn k15f_normalize_claim_prose(s : String) -> String {
  let sb = StringBuilder()
  let mut in_sep = true
  for c in s.to_array() {
    let code = c.to_int()
    if (code >= 48 && code <= 57) || (code >= 97 && code <= 122) {
      sb.write_char(c)
      in_sep = false
    } else if code >= 65 && code <= 90 {
      sb.write_char(Int::unsafe_to_char(code + 32))
      in_sep = false
    } else if !in_sep {
      sb.write_char(' ')
      in_sep = true
    }
  }
  let raw = sb.to_string()
  let chars = raw.to_array()
  if chars.length() > 0 && chars[chars.length() - 1] == ' ' {
    let trimmed = StringBuilder()
    for i = 0; i < chars.length() - 1; i = i + 1 {
      trimmed.write_char(chars[i])
    }
    trimmed.to_string()
  } else {
    raw
  }
}

///|
/// Splits normalized prose into unique words (`len >= min_len`).
fn k15f_split_norm_words(norm : String, min_len : Int) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let sb = StringBuilder()
  let flush = fn() {
    let w = sb.to_string()
    sb.reset()
    if w.length() >= min_len && !seen.contains(w) {
      seen[w] = true
      out.push(w)
    }
  }
  for c in norm.to_array() {
    if c == ' ' {
      flush()
    } else {
      sb.write_char(c)
    }
  }
  flush()
  out
}

///|
fn k15f_is_lint_stopword(w : String) -> Bool {
  w == "the" ||
  w == "and" ||
  w == "for" ||
  w == "with" ||
  w == "that" ||
  w == "this" ||
  w == "from" ||
  w == "are" ||
  w == "was" ||
  w == "were" ||
  w == "has" ||
  w == "have" ||
  w == "must" ||
  w == "use" ||
  w == "all" ||
  w == "not" ||
  w == "per" ||
  w == "into" ||
  w == "only" ||
  w == "before" ||
  w == "after" ||
  w == "when" ||
  w == "under" ||
  w == "over" ||
  w == "shall" ||
  w == "should" ||
  w == "always" ||
  w == "never" ||
  w == "keep" ||
  w == "still" ||
  w == "remains" ||
  w == "stays"
}

///|
fn k15f_is_subject_namespace_prefix(w : String) -> Bool {
  w == "ruling" ||
  w == "order" ||
  w == "goal" ||
  w == "fact" ||
  w == "metric" ||
  w == "policy" ||
  w == "workstream" ||
  w == "question" ||
  w == "program" ||
  w == "count"
}

///|
/// Checks whether `norm_phrase` appears in `norm_text` on space/start/end boundaries.
fn k15f_contains_norm_phrase(norm_text : String, norm_phrase : String) -> Bool {
  if norm_phrase.length() == 0 || norm_text.length() < norm_phrase.length() {
    return false
  }
  let padded_h = " " + norm_text + " "
  let padded_n = " " + norm_phrase + " "
  k15f_contains_substr(padded_h, padded_n)
}

///|
/// Extracts core subject tokens from `subject_key` (dropping leading namespace tags when
/// remaining descriptive tokens exist).
fn k15f_subject_core_tokens(subject_key : String) -> Array[String] {
  let all_words = k15f_split_norm_words(
    k15f_normalize_claim_prose(subject_key),
    2,
  )
  let filtered : Array[String] = []
  for w in all_words {
    if !k15f_is_subject_namespace_prefix(w) {
      filtered.push(w)
    }
  }
  if filtered.length() > 0 {
    filtered
  } else {
    all_words
  }
}

///|
fn k15f_text_mentions_subject(
  norm_prose : String,
  prose_word_set : Map[String, Bool],
  subject_key : String,
  min_core_tokens : Int,
) -> Bool {
  let norm_subj = k15f_normalize_claim_prose(subject_key)
  if norm_subj.length() >= 4 && k15f_contains_norm_phrase(norm_prose, norm_subj) {
    return true
  }
  let core = k15f_subject_core_tokens(subject_key)
  if core.length() < min_core_tokens {
    return false
  }
  let mut has_descriptive = false
  for w in core {
    if !prose_word_set.contains(w) {
      return false
    }
    if w.length() >= 3 {
      has_descriptive = true
    }
  }
  has_descriptive
}

///|
fn k15f_stem_token(w : String) -> String {
  let cs = w.to_array()
  let n = cs.length()
  if n >= 6 &&
    cs[n - 3] == 'i' &&
    cs[n - 2] == 'n' &&
    cs[n - 1] == 'g' {
    return String::from_array(cs[:n - 3])
  }
  if n >= 5 &&
    cs[n - 3] == 'i' &&
    cs[n - 2] == 'e' &&
    (cs[n - 1] == 'd' || cs[n - 1] == 's') {
    return String::from_array(cs[:n - 3]) + "y"
  }
  if n >= 5 && cs[n - 2] == 'e' && cs[n - 1] == 'd' {
    return String::from_array(cs[:n - 2])
  }
  if n >= 5 && cs[n - 2] == 'e' && cs[n - 1] == 's' {
    return String::from_array(cs[:n - 2])
  }
  if n >= 4 && cs[n - 1] == 's' && cs[n - 2] != 's' && cs[n - 2] != 'u' && cs[n - 2] != 'i' {
    return String::from_array(cs[:n - 1])
  }
  if n >= 5 && cs[n - 1] == 'e' {
    return String::from_array(cs[:n - 1])
  }
  w
}

///|
fn k15f_collect_stemmed_tokens(text : String, min_len : Int) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for w in k15f_split_norm_words(k15f_normalize_claim_prose(text), min_len) {
    if !k15f_is_lint_stopword(w) {
      let s = k15f_stem_token(w)
      if s.length() >= min_len && !seen.contains(s) {
        seen[s] = true
        out.push(s)
      }
    }
  }
  out
}

///|
fn k15f_lint_against_dead_maps(
  text : String,
  cited_fact_ids : Array[String],
  dead_fact_ids : Map[String, String],
  suppressed_claims : Map[String, (String, String)],
  facts? : Map[String, K15Fact]? = None,
) -> K15DeadFactLintResult {
  let violations : Array[K15LintViolation] = []
  let flagged_ids : Map[String, Bool] = Map([])
  let claim_flagged_dead_ids : Map[String, Bool] = Map([])

  // Build case-insensitive dead fact ID lookup (`lower_id -> (canonical_dead_id, repl_id)`).
  let dead_lower_map : Map[String, (String, String)] = Map([])
  let dead_keys : Array[String] = []
  dead_fact_ids.each(fn(k, repl_id) {
    dead_keys.push(k)
    dead_lower_map[k15f_ascii_lower(k)] = (k, repl_id)
  })
  let sorted_dead_keys = k15f_sort_strings(dead_keys)

  // 1. Check explicitly cited fact IDs (case-insensitive)
  for cid in cited_fact_ids {
    match dead_lower_map.get(k15f_ascii_lower(cid)) {
      Some((canon_dead_id, repl_id)) => {
        let already = match flagged_ids.get(canon_dead_id) {
          Some(v) => v
          None => false
        }
        if !already {
          violations.push(
            K15LintViolation::DeadFactCitation(canon_dead_id, repl_id),
          )
          flagged_ids[canon_dead_id] = true
        }
      }
      None => ()
    }
  }

  // 2. Check inline dead fact IDs on strict token boundaries (case-insensitive)
  for dead_id in sorted_dead_keys {
    let already = match flagged_ids.get(dead_id) {
      Some(v) => v
      None => false
    }
    if !already && k15f_contains_fact_id_token(text, dead_id) {
      match dead_fact_ids.get(dead_id) {
        Some(repl_id) => {
          violations.push(K15LintViolation::InlineDeadFactId(dead_id, repl_id))
          flagged_ids[dead_id] = true
        }
        None => ()
      }
    }
  }

  // 3. Check suppressed claim phrases with whitespace, punctuation & case normalization
  let norm_text = k15f_normalize_ws_and_lower(text)
  let norm_prose = k15f_normalize_claim_prose(text)
  let claim_keys : Array[String] = []
  suppressed_claims.each(fn(k, _) { claim_keys.push(k) })
  for phrase in k15f_sort_strings(claim_keys) {
    let norm_phrase = k15f_normalize_ws_and_lower(phrase)
    let norm_prose_phrase = k15f_normalize_claim_prose(phrase)
    let matched = (norm_phrase.length() > 0 &&
      k15f_contains_substr(norm_text, norm_phrase)) ||
      (norm_prose_phrase.length() > 0 &&
      k15f_contains_norm_phrase(norm_prose, norm_prose_phrase))
    if matched {
      match suppressed_claims.get(phrase) {
        Some((dead_id, repl_id)) => {
          violations.push(
            K15LintViolation::SuppressedClaimText(phrase, dead_id, repl_id),
          )
          claim_flagged_dead_ids[dead_id] = true
        }
        None => ()
      }
    }
  }

  // 4-6. Deterministic lexical & citation-subject consistency checks when `facts` is available (`Sol Med #6`).
  match facts {
    None => ()
    Some(fact_map) => {
      let prose_words = k15f_split_norm_words(norm_prose, 2)
      let prose_word_set : Map[String, Bool] = Map([])
      let prose_stem_set : Map[String, Bool] = Map([])
      for w in prose_words {
        prose_word_set[w] = true
        prose_stem_set[w] = true
        prose_stem_set[k15f_stem_token(w)] = true
      }

      // Collect cited active fact IDs and their normalized subject keys for consistency checking.
      let cited_lower_set : Map[String, Bool] = Map([])
      let cited_active_subjects : Map[String, Bool] = Map([])
      let fact_lower_map : Map[String, K15Fact] = Map([])
      fact_map.each(fn(fid, f) { fact_lower_map[k15f_ascii_lower(fid)] = f })
      for cid in cited_fact_ids {
        let lc = k15f_ascii_lower(cid)
        cited_lower_set[lc] = true
        match fact_lower_map.get(lc) {
          Some(f) =>
            if !f.historical_only && f.status == K15FactStatus::Active {
              let ns = k15f_normalize_claim_prose(f.subject_key)
              if ns.length() > 0 {
                cited_active_subjects[ns] = true
              }
            }
          None => ()
        }
      }

      for dead_id in sorted_dead_keys {
        if flagged_ids.contains(dead_id) || claim_flagged_dead_ids.contains(dead_id) {
          continue
        }
        let repl_id = match dead_fact_ids.get(dead_id) {
          Some(r) => r
          None => continue
        }
        let pred = match fact_map.get(dead_id) {
          Some(f) => f
          None => continue
        }
        let repl_opt = fact_map.get(repl_id)
        let norm_dead_val = k15f_normalize_claim_prose(pred.claim_value)
        let norm_repl_val = match repl_opt {
          Some(r) => k15f_normalize_claim_prose(r.claim_value)
          None => ""
        }
        let text_has_repl_val = norm_repl_val.length() >= 2 &&
          k15f_contains_norm_phrase(norm_prose, norm_repl_val)

        // Check 4: Normalized dead subject + stale claim_value co-occurrence (without live replacement value).
        let mentions_subj_for_val = k15f_text_mentions_subject(
          norm_prose,
          prose_word_set,
          pred.subject_key,
          1,
        )
        if mentions_subj_for_val &&
          norm_dead_val.length() >= 2 &&
          norm_dead_val != norm_repl_val &&
          k15f_contains_norm_phrase(norm_prose, norm_dead_val) &&
          !text_has_repl_val {
          violations.push(
            K15LintViolation::SupersededSubjectValueClaim(
              pred.subject_key,
              pred.claim_value,
              dead_id,
              repl_id,
            ),
          )
          claim_flagged_dead_ids[dead_id] = true
          continue
        }

        // Check 5: Paraphrased dead claim via dead-exclusive content-token overlap.
        let dead_content : Array[String] = []
        for w in k15f_split_norm_words(k15f_normalize_claim_prose(pred.claim_text), 3) {
          if !k15f_is_lint_stopword(w) {
            dead_content.push(w)
          }
        }
        let repl_content_set : Map[String, Bool] = Map([])
        let repl_content : Array[String] = []
        match repl_opt {
          Some(r) =>
            for w in k15f_split_norm_words(k15f_normalize_claim_prose(r.claim_text), 3) {
              if !k15f_is_lint_stopword(w) {
                repl_content_set[w] = true
                repl_content.push(w)
              }
            }
          None => ()
        }
        let dead_content_set : Map[String, Bool] = Map([])
        for w in dead_content {
          dead_content_set[w] = true
        }
        let dead_only : Array[String] = []
        for w in dead_content {
          if !repl_content_set.contains(w) {
            dead_only.push(w)
          }
        }
        let mut repl_only_hits = 0
        for w in repl_content {
          if !dead_content_set.contains(w) && prose_word_set.contains(w) {
            repl_only_hits = repl_only_hits + 1
          }
        }
        if dead_content.length() >= 3 &&
          dead_only.length() >= 2 &&
          repl_only_hits == 0 {
          let mut matched_all = 0
          for w in dead_content {
            if prose_word_set.contains(w) {
              matched_all = matched_all + 1
            }
          }
          let mut matched_dead_only = 0
          for w in dead_only {
            if prose_word_set.contains(w) {
              matched_dead_only = matched_dead_only + 1
            }
          }
          if matched_dead_only >= 2 &&
            matched_dead_only * 4 >= dead_only.length() * 3 &&
            matched_all * 10 >= dead_content.length() * 7 {
            violations.push(
              K15LintViolation::ParaphrasedSuppressedClaim(
                pred.claim_text,
                dead_id,
                repl_id,
              ),
            )
            claim_flagged_dead_ids[dead_id] = true
            continue
          }
        }

        // Check 5b (`Sol Med #6`): Normalized + stemmed subject + dead predicate/object
        // token restatement check — catches reordered, split, inflected, or single-token
        // distinguishing restatements of dead/superseded claims even when lexical markers
        // (`dead`/`superseded`/IDs) are omitted!
        let subj_stems = k15f_collect_stemmed_tokens(pred.subject_key, 2)
        let subj_stem_set : Map[String, Bool] = Map([])
        let mut subj_stem_hits = 0
        for s in subj_stems {
          subj_stem_set[s] = true
          if prose_stem_set.contains(s) {
            subj_stem_hits = subj_stem_hits + 1
          }
        }
        let mentions_subj_stemmed = mentions_subj_for_val ||
          (subj_stems.length() == 1 && subj_stem_hits == 1) ||
          (subj_stems.length() >= 2 &&
          subj_stem_hits >= 1 &&
          subj_stem_hits * 2 >= subj_stems.length())
        if mentions_subj_stemmed && !text_has_repl_val {
          let repl_all_stem_set : Map[String, Bool] = Map([])
          let repl_val_stems : Array[String] = []
          match repl_opt {
            Some(r) => {
              for s in k15f_collect_stemmed_tokens(r.claim_value, 2) {
                repl_all_stem_set[s] = true
                repl_val_stems.push(s)
              }
              for s in k15f_collect_stemmed_tokens(r.claim_text, 2) {
                repl_all_stem_set[s] = true
              }
            }
            None => ()
          }
          let dead_claim_stem_set : Map[String, Bool] = Map([])
          for s in k15f_collect_stemmed_tokens(pred.claim_value + " " + pred.claim_text, 2) {
            dead_claim_stem_set[s] = true
          }
          let mut has_repl_exclusive_val = false
          for s in repl_val_stems {
            if !dead_claim_stem_set.contains(s) && prose_stem_set.contains(s) {
              has_repl_exclusive_val = true
              break
            }
          }
          if !has_repl_exclusive_val {
            let dead_val_only : Array[String] = []
            for s in k15f_collect_stemmed_tokens(pred.claim_value, 2) {
              if !repl_all_stem_set.contains(s) && !subj_stem_set.contains(s) {
                dead_val_only.push(s)
              }
            }
            let mut val_only_hits = 0
            for s in dead_val_only {
              if prose_stem_set.contains(s) {
                val_only_hits = val_only_hits + 1
              }
            }
            if dead_val_only.length() >= 1 &&
              val_only_hits >= 1 &&
              val_only_hits * 2 >= dead_val_only.length() {
              violations.push(
                K15LintViolation::SupersededSubjectValueClaim(
                  pred.subject_key,
                  pred.claim_value,
                  dead_id,
                  repl_id,
                ),
              )
              claim_flagged_dead_ids[dead_id] = true
              continue
            }
            let dead_po_only : Array[String] = []
            for s in k15f_collect_stemmed_tokens(pred.claim_text, 2) {
              if !repl_all_stem_set.contains(s) && !subj_stem_set.contains(s) {
                dead_po_only.push(s)
              }
            }
            let mut po_only_hits = 0
            for s in dead_po_only {
              if prose_stem_set.contains(s) {
                po_only_hits = po_only_hits + 1
              }
            }
            if dead_po_only.length() >= 1 &&
              ((dead_po_only.length() <= 2 && po_only_hits >= 1) ||
              (po_only_hits >= 2 && po_only_hits * 2 >= dead_po_only.length())) {
              violations.push(
                K15LintViolation::ParaphrasedSuppressedClaim(
                  pred.claim_text,
                  dead_id,
                  repl_id,
                ),
              )
              claim_flagged_dead_ids[dead_id] = true
              continue
            }
          }
        }

        // Check 6: Citation-subject consistency against unrelated active citations.
        // When explicit citations are provided AND prose invokes a superseded subject
        // (without stating the live replacement value), require that either the live
        // replacement fact or an active fact sharing that subject is cited.
        if cited_fact_ids.length() > 0 && !text_has_repl_val {
          let norm_pred_subj = k15f_normalize_claim_prose(pred.subject_key)
          let mentions_subj_strict = k15f_text_mentions_subject(
            norm_prose,
            prose_word_set,
            pred.subject_key,
            2,
          )
          let cites_repl = cited_lower_set.contains(k15f_ascii_lower(repl_id))
          let cites_subject = norm_pred_subj.length() > 0 &&
            cited_active_subjects.contains(norm_pred_subj)
          if mentions_subj_strict && !cites_repl && !cites_subject {
            violations.push(
              K15LintViolation::UncitedSubjectForSupersededFact(
                pred.subject_key,
                dead_id,
                repl_id,
              ),
            )
            claim_flagged_dead_ids[dead_id] = true
          }
        }
      }
    }
  }

  { passed: violations.length() == 0, violations }
}

///|
/// SRC-045 / Sol Med #6: Deterministic offline dead-fact lint for managed handoffs,
/// briefs, prompts, or prose against dead/superseded facts in `K15FactStore`.
///
/// Explicitly enforces deterministic lexical, ID, normalized subject-value, and
/// citation-consistency checks (NOT open-ended semantic paraphrase detection):
/// 1. Case-insensitive explicit citations of any superseded fact ID (`DeadFactCitation`).
/// 2. Case-insensitive inline dead fact IDs on strict token boundaries (`InlineDeadFactId`).
/// 3. Whitespace-, case-, and punctuation-normalized suppressed claim phrases (`SuppressedClaimText`).
/// 4. Normalized dead `subject_key` + stale `claim_value` co-occurrence when the live
///    replacement value is absent (`SupersededSubjectValueClaim`).
/// 5. Dead-exclusive content-token overlap for reworded/reordered paraphrases of a dead claim
///    when replacement-exclusive tokens are absent (`ParaphrasedSuppressedClaim`).
/// 6. Citation-subject consistency: when explicit citations are attached and prose references a
///    superseded subject without stating the live replacement value, rejects unrelated active
///    citations that do not cover that subject or cite the live replacement (`UncitedSubjectForSupersededFact`).
///
/// Honest scope boundary: this function does NOT perform open-ended semantic paraphrase
/// detection, NLI, or LLM entailment. Free-form restatements that share none of the fact IDs,
/// normalized subject/value terms, suppressed lexical content tokens, or citation markers pass
/// this deterministic gate and require structured claim binding or external semantic review.
pub fn lint_against_dead_facts(
  text : String,
  cited_fact_ids : Array[String],
  store : K15FactStore,
) -> K15DeadFactLintResult {
  k15f_lint_against_dead_maps(
    text,
    cited_fact_ids,
    store.dead_fact_ids,
    store.suppressed_claims,
    facts=Some(store.facts),
  )
}

///|
/// SRC-045 / Sol Med #6: Deterministic offline dead-fact lint against dead facts from BOTH
/// `K15FactStore` AND `FactSupersedeEvent` records replayed from `K15EventLog`.
///
/// Explicitly enforces deterministic lexical, ID, normalized subject-value, and
/// citation-consistency checks (the exact `lint_against_dead_facts` check set over the merged
/// dead-fact map) — NOT open-ended semantic paraphrase detection. Free-form restatements that
/// share none of the dead fact IDs, normalized subject/value terms, lexical tokens, or citation
/// markers are outside deterministic lint scope and require structured claim binding or external
/// semantic review.
pub fn lint_against_dead_facts_with_log(
  text : String,
  cited_fact_ids : Array[String],
  store : K15FactStore,
  log : K15EventLog,
) -> Result[K15DeadFactLintResult, DreamscapeError] {
  let proj = match k15f_replay_prefix(log.events, log.head_seq, log.holder) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  let merged_dead : Map[String, String] = Map([])
  store.dead_fact_ids.each(fn(k, v) { merged_dead[k] = v })
  proj.superseded_facts.each(fn(k, v) { merged_dead[k] = v })
  Ok(
    k15f_lint_against_dead_maps(
      text,
      cited_fact_ids,
      merged_dead,
      store.suppressed_claims,
      facts=Some(store.facts),
    ),
  )
}

///|
/// SRC-045 / Sol Med #6: Enforce deterministic dead-fact and unmanaged-assertion controls before
/// publishing managed handoffs, briefs, prompts, or operational instructions.
/// Non-operational prose remains advisory without blocking ingest.
///
/// Honest scope boundary: delegates dead-fact screening to `lint_against_dead_facts`, which
/// enforces deterministic lexical, ID, normalized subject-value, and citation-consistency checks
/// (NOT open-ended semantic paraphrase detection). Free-form restatements sharing none of those
/// deterministic markers require structured claim binding or external semantic review.
pub fn validate_managed_output(
  kind : K15ManagedOutputKind,
  text : String,
  cited_fact_ids : Array[String],
  store : K15FactStore,
) -> Result[K15ProseIngressOutcome, DreamscapeError] {
  let lint = lint_against_dead_facts(text, cited_fact_ids, store)
  match kind {
    NonOperationalProse => Ok(K15ProseIngressOutcome::AdvisoryRetained(lint))
    ManagedHandoff | ManagedBrief | ManagedPrompt =>
      if !lint.passed {
        Err(
          AuthorityConflict(
            "managed output rejected due to " +
            lint.violations.length().to_string() +
            " dead-fact or suppressed-claim citation(s)",
          ),
        )
      } else {
        Ok(K15ProseIngressOutcome::ManagedOutputAccepted)
      }
    OperationalInstruction => {
      if !lint.passed {
        return Err(
          AuthorityConflict(
            "operational instruction rejected: cites dead fact or suppressed claim",
          ),
        )
      }
      if cited_fact_ids.length() == 0 {
        return Err(
          AuthorizationDenied(
            "unmanaged operational assertion without active fact ID refused before publication",
          ),
        )
      }
      for cid in cited_fact_ids {
        match store.facts.get(cid) {
          None =>
            return Err(
              AuthorizationDenied("operational instruction cites unknown fact_id: " + cid),
            )
          Some(f) =>
            if f.historical_only ||
              f.status != K15FactStatus::Active ||
              f.authority == K15FactAuthority::AdvisoryNote ||
              f.authority == K15FactAuthority::UnboundClaim {
              return Err(
                AuthorizationDenied(
                  "operational instruction cites non-authoritative or inactive fact_id: " +
                  cid,
                ),
              )
            }
        }
      }
      Ok(K15ProseIngressOutcome::ManagedOutputAccepted)
    }
  }
}

///|
/// SRC-045: Return all currently live (non-superseded, non-historical) facts.
pub fn query_live_facts(store : K15FactStore) -> Array[K15Fact] {
  let out : Array[K15Fact] = []
  for fid in store.fact_order {
    match store.facts.get(fid) {
      Some(f) => if !f.historical_only { out.push(f) }
      None => ()
    }
  }
  out
}

///|
/// SRC-045: Return explicitly historical (superseded) facts preserved for audit/history views only.
pub fn query_historical_facts(store : K15FactStore) -> Array[K15Fact] {
  let out : Array[K15Fact] = []
  for fid in store.fact_order {
    match store.facts.get(fid) {
      Some(f) => if f.historical_only { out.push(f) }
      None => ()
    }
  }
  out
}

// ============================================================================
// SRC-046: Append-Only Orchestration Event Log & Deterministic Replay
// ============================================================================

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15OrderPayload {
  order_id : String
  title : String
  source_path : String
  source_digest : String
  ruling_epoch : Int64
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15RulingPayload {
  ruling_id : Int64
  title : String
  summary : String
  source_path : String
  source_digest : String
  supersedes_ruling_id : Int64
  token_prepare_threshold : Int64
  token_stop_threshold : Int64
  token_unit : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15GoalRecord {
  goal_id : String
  title : String
  value : String
  lane : String
  next_step : String
  status : String
  disposition : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15WorkstreamRecord {
  workstream_id : String
  name : String
  owner : String
  status : String
  pause_reason : String
  per_tick_check : String
  next_action : String
  standing_gate : Bool
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15OwnerQuestion {
  question_id : String
  prompt : String
  owner : String
  status : String
  resolution : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15PaneObservation {
  pane_id : String
  pane_alias : String
  model : String
  effort : String
  pending_input : Bool
  pending_summary : String
  observed_at_ms : Int64
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15EpochTransferRecord {
  from_holder : String
  to_holder : String
  prev_epoch : Int64
  next_epoch : Int64
  verified_head : Int64
  snapshot_digest : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum K15EventKind {
  OrderEvent(K15OrderPayload)
  RulingEvent(K15RulingPayload)
  GoalUpsertEvent(K15GoalRecord)
  GoalCloseEvent(String, String)
  WorkstreamUpsertEvent(K15WorkstreamRecord)
  OwnerQuestionUpsertEvent(K15OwnerQuestion)
  OwnerQuestionCloseEvent(String, String)
  PaneObservationEvent(K15PaneObservation)
  HandoffEpochTransferEvent(K15EpochTransferRecord)
  FactSupersedeEvent(String, String, Int64, Int64)
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct K15LogEvent {
  seq : Int64
  op_id : String
  prev_hash : String
  payload_digest : String
  event_hash : String
  timestamp_ms : Int64
  actor : String
  kind : K15EventKind
}

///|
#derive(Eq, Debug)
pub(all) enum K15AppendOutcome {
  Appended(K15LogEvent)
  IdempotentReplay(K15LogEvent)
}

///|
/// Explicit persistence-aware receipt for K15 event-log appends (`Sol High #12`).
/// - In-memory append (`append_event_cas_raw_in_memory` / `append_event_cas_raw` / `append_event_cas`)
///   ALWAYS sets `persisted = false` and `storage_anchor = "in_memory_unpersisted"`.
/// - Durable sink-backed append (`append_event_cas_raw_with_sink` / `append_event_cas_with_sink`)
///   sets `persisted = true` ONLY AFTER the durable storage callback succeeds and returns a
///   non-empty `storage_anchor`; if the sink fails, the in-memory log is NOT mutated.
#derive(Eq, Debug)
pub(all) struct K15AppendReceipt {
  outcome : K15AppendOutcome
  persisted : Bool
  storage_anchor : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15ViewCounts {
  open_goals : Int
  closed_goals : Int
  active_workstreams : Int
  paused_workstreams : Int
  standing_gates : Int
  open_questions : Int
  total_rulings : Int
  total_orders : Int
  total_panes : Int
}

///|
#derive(Eq, Debug)
pub(all) struct K15MaterializedViews {
  head_seq : Int64
  head_hash : String
  holder : String
  holder_epoch : Int64
  newest_ruling_id : Int64
  counts : K15ViewCounts
  superseded_facts : Map[String, String]
  state_canonical : String
  goals_canonical : String
  workstreams_canonical : String
  handoff_canonical : String
  state_digest : String
  goals_digest : String
  workstreams_digest : String
  handoff_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15EventLog {
  mut head_seq : Int64
  mut head_hash : String
  events : Array[K15LogEvent]
  op_index : Map[String, Int]
  mut holder : String
  mut holder_epoch : Int64
  mut materialized_seq : Int64
  mut last_views : K15MaterializedViews?
  mut last_persisted_seq : Int64
  mut last_persisted_anchor : String
}

///|
pub fn K15EventLog::new(initial_holder : String) -> K15EventLog {
  {
    head_seq: 0L,
    head_hash: "genesis",
    events: [],
    op_index: Map([]),
    holder: initial_holder,
    holder_epoch: 0L,
    materialized_seq: 0L,
    last_views: None,
    last_persisted_seq: 0L,
    last_persisted_anchor: "",
  }
}

///|
/// Returns `true` iff the current `head_seq` has been durably persisted through a sink callback (`Sol High #12`).
pub fn K15EventLog::is_head_persisted(self : K15EventLog) -> Bool {
  self.head_seq == 0L ||
  (self.last_persisted_seq == self.head_seq &&
  self.last_persisted_anchor.length() > 0)
}

///|
fn k15f_order_json(o : K15OrderPayload) -> String {
  json_kv_obj([
    ("order_id", json_quote(o.order_id)),
    ("title", json_quote(o.title)),
    ("source_path", json_quote(o.source_path)),
    ("source_digest", json_quote(o.source_digest)),
    ("ruling_epoch", o.ruling_epoch.to_string()),
  ])
}

///|
fn k15f_ruling_json(r : K15RulingPayload) -> String {
  json_kv_obj([
    ("ruling_id", r.ruling_id.to_string()),
    ("title", json_quote(r.title)),
    ("summary", json_quote(r.summary)),
    ("source_path", json_quote(r.source_path)),
    ("source_digest", json_quote(r.source_digest)),
    ("supersedes_ruling_id", r.supersedes_ruling_id.to_string()),
    ("token_prepare_threshold", r.token_prepare_threshold.to_string()),
    ("token_stop_threshold", r.token_stop_threshold.to_string()),
    ("token_unit", json_quote(r.token_unit)),
  ])
}

///|
fn k15f_goal_json(g : K15GoalRecord) -> String {
  json_kv_obj([
    ("goal_id", json_quote(g.goal_id)),
    ("title", json_quote(g.title)),
    ("value", json_quote(g.value)),
    ("lane", json_quote(g.lane)),
    ("next_step", json_quote(g.next_step)),
    ("status", json_quote(g.status)),
    ("disposition", json_quote(g.disposition)),
  ])
}

///|
fn k15f_workstream_json(w : K15WorkstreamRecord) -> String {
  json_kv_obj([
    ("workstream_id", json_quote(w.workstream_id)),
    ("name", json_quote(w.name)),
    ("owner", json_quote(w.owner)),
    ("status", json_quote(w.status)),
    ("pause_reason", json_quote(w.pause_reason)),
    ("per_tick_check", json_quote(w.per_tick_check)),
    ("next_action", json_quote(w.next_action)),
    ("standing_gate", k15f_bool_json(w.standing_gate)),
  ])
}

///|
fn k15f_question_json(q : K15OwnerQuestion) -> String {
  json_kv_obj([
    ("question_id", json_quote(q.question_id)),
    ("prompt", json_quote(q.prompt)),
    ("owner", json_quote(q.owner)),
    ("status", json_quote(q.status)),
    ("resolution", json_quote(q.resolution)),
  ])
}

///|
fn k15f_pane_json(p : K15PaneObservation) -> String {
  json_kv_obj([
    ("pane_id", json_quote(p.pane_id)),
    ("pane_alias", json_quote(p.pane_alias)),
    ("model", json_quote(p.model)),
    ("effort", json_quote(p.effort)),
    ("pending_input", k15f_bool_json(p.pending_input)),
    ("pending_summary", json_quote(p.pending_summary)),
    ("observed_at_ms", p.observed_at_ms.to_string()),
  ])
}

///|
fn k15f_transfer_json(t : K15EpochTransferRecord) -> String {
  json_kv_obj([
    ("from_holder", json_quote(t.from_holder)),
    ("to_holder", json_quote(t.to_holder)),
    ("prev_epoch", t.prev_epoch.to_string()),
    ("next_epoch", t.next_epoch.to_string()),
    ("verified_head", t.verified_head.to_string()),
    ("snapshot_digest", json_quote(t.snapshot_digest)),
  ])
}

///|
fn k15f_event_kind_canonical(kind : K15EventKind) -> String {
  match kind {
    OrderEvent(o) =>
      json_kv_obj([("type", json_quote("order")), ("data", k15f_order_json(o))])
    RulingEvent(r) =>
      json_kv_obj([("type", json_quote("ruling")), ("data", k15f_ruling_json(r))])
    GoalUpsertEvent(g) =>
      json_kv_obj([("type", json_quote("goal_upsert")), ("data", k15f_goal_json(g))])
    GoalCloseEvent(gid, disp) =>
      json_kv_obj([
        ("type", json_quote("goal_close")),
        ("goal_id", json_quote(gid)),
        ("disposition", json_quote(disp)),
      ])
    WorkstreamUpsertEvent(w) =>
      json_kv_obj([
        ("type", json_quote("workstream_upsert")),
        ("data", k15f_workstream_json(w)),
      ])
    OwnerQuestionUpsertEvent(q) =>
      json_kv_obj([
        ("type", json_quote("question_upsert")),
        ("data", k15f_question_json(q)),
      ])
    OwnerQuestionCloseEvent(qid, res) =>
      json_kv_obj([
        ("type", json_quote("question_close")),
        ("question_id", json_quote(qid)),
        ("resolution", json_quote(res)),
      ])
    PaneObservationEvent(p) =>
      json_kv_obj([
        ("type", json_quote("pane_observation")),
        ("data", k15f_pane_json(p)),
      ])
    HandoffEpochTransferEvent(t) =>
      json_kv_obj([
        ("type", json_quote("epoch_transfer")),
        ("data", k15f_transfer_json(t)),
      ])
    FactSupersedeEvent(pred_id, repl_id, pred_seq, repl_seq) =>
      json_kv_obj([
        ("type", json_quote("fact_supersede")),
        ("pred_id", json_quote(pred_id)),
        ("repl_id", json_quote(repl_id)),
        ("pred_seq", pred_seq.to_string()),
        ("repl_seq", repl_seq.to_string()),
      ])
  }
}

///|
fn k15f_compute_event_hash(
  seq : Int64,
  op_id : String,
  prev_hash : String,
  payload_digest : String,
  timestamp_ms : Int64,
  actor : String,
) -> String {
  let canonical = json_kv_obj([
    ("seq", seq.to_string()),
    ("op_id", json_quote(op_id)),
    ("prev_hash", json_quote(prev_hash)),
    ("payload_digest", json_quote(payload_digest)),
    ("timestamp_ms", timestamp_ms.to_string()),
    ("actor", json_quote(actor)),
  ])
  sha256_hex(canonical)
}

///|
fn k15f_json_raw_array(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(items[i])
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn k15f_counts_json(c : K15ViewCounts) -> String {
  json_kv_obj([
    ("open_goals", c.open_goals.to_string()),
    ("closed_goals", c.closed_goals.to_string()),
    ("active_workstreams", c.active_workstreams.to_string()),
    ("paused_workstreams", c.paused_workstreams.to_string()),
    ("standing_gates", c.standing_gates.to_string()),
    ("open_questions", c.open_questions.to_string()),
    ("total_rulings", c.total_rulings.to_string()),
    ("total_orders", c.total_orders.to_string()),
    ("total_panes", c.total_panes.to_string()),
  ])
}

///|
#derive(Eq, Debug)
struct K15ProjectionState {
  head_seq : Int64
  head_hash : String
  holder : String
  holder_epoch : Int64
  newest_ruling_id : Int64
  orders : Map[String, K15OrderPayload]
  rulings : Map[Int64, K15RulingPayload]
  goals : Map[String, K15GoalRecord]
  workstreams : Map[String, K15WorkstreamRecord]
  questions : Map[String, K15OwnerQuestion]
  panes : Map[String, K15PaneObservation]
  superseded_facts : Map[String, String]
}

///|
fn k15f_strip_prefix_ci(s : String, prefix_lower : String) -> String? {
  let low = k15f_ascii_lower(s)
  let sc = low.to_array()
  let pc = prefix_lower.to_array()
  if sc.length() <= pc.length() {
    return None
  }
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[i] != pc[i] {
      return None
    }
  }
  let orig = s.to_array()
  let sb = StringBuilder()
  for i = pc.length(); i < orig.length(); i = i + 1 {
    sb.write_char(orig[i])
  }
  Some(sb.to_string())
}

///|
fn k15f_parse_pos_int64(s : String) -> Int64? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut acc = 0L
  for c in chars {
    let code = c.to_int()
    if code < 48 || code > 57 {
      return None
    }
    let d = (code - 48).to_int64()
    if acc > (9223372036854775807L - d) / 10L {
      return None
    }
    acc = acc * 10L + d
  }
  Some(acc)
}

///|
fn k15f_parse_ruling_id_from_fact_id(fact_id : String) -> Int64? {
  match k15f_parse_pos_int64(fact_id) {
    Some(v) => return Some(v)
    None => ()
  }
  let prefixes : Array[String] = [
    "fact-ruling-", "fact_ruling_", "ruling:", "ruling-", "ruling_", "lr-", "r-",
  ]
  for p in prefixes {
    match k15f_strip_prefix_ci(fact_id, p) {
      Some(rest) =>
        match k15f_parse_pos_int64(rest) {
          Some(v) => return Some(v)
          None => ()
        }
      None => ()
    }
  }
  None
}

///|
fn k15f_is_entity_superseded(
  superseded : Map[String, String],
  entity_id : String,
  kind_prefix : String,
) -> Bool {
  superseded.contains(entity_id) ||
  superseded.contains(kind_prefix + entity_id)
}

///|
fn k15f_is_ruling_superseded(
  superseded : Map[String, String],
  ruling_id : Int64,
) -> Bool {
  let rid_str = ruling_id.to_string()
  let mut found = false
  superseded.each(fn(pred_id, _) {
    if pred_id == rid_str {
      found = true
    } else {
      match k15f_parse_ruling_id_from_fact_id(pred_id) {
        Some(parsed) => if parsed == ruling_id { found = true }
        None => ()
      }
    }
  })
  found
}

///|
fn k15f_recompute_newest_ruling_id(rulings : Map[Int64, K15RulingPayload]) -> Int64 {
  let mut max_rid = 0L
  rulings.each(fn(rid, _) {
    if rid > max_rid {
      max_rid = rid
    }
  })
  max_rid
}

///|
fn k15f_replay_prefix(
  events : Array[K15LogEvent],
  limit : Int64,
  initial_holder : String,
) -> Result[K15ProjectionState, DreamscapeError] {
  if limit < 0L || limit > events.length().to_int64() {
    return Err(
      InvalidInput(
        "replay prefix out of range: limit=" +
        limit.to_string() +
        ", len=" +
        events.length().to_string(),
      ),
    )
  }
  let orders : Map[String, K15OrderPayload] = Map([])
  let rulings : Map[Int64, K15RulingPayload] = Map([])
  let goals : Map[String, K15GoalRecord] = Map([])
  let workstreams : Map[String, K15WorkstreamRecord] = Map([])
  let questions : Map[String, K15OwnerQuestion] = Map([])
  let panes : Map[String, K15PaneObservation] = Map([])
  let superseded_facts : Map[String, String] = Map([])

  let mut prev_hash = "genesis"
  let mut head_seq = 0L
  let mut holder = initial_holder
  let mut holder_epoch = 0L
  let mut newest_ruling_id = 0L

  let n = limit.to_int()
  for i = 0; i < n; i = i + 1 {
    let ev = events[i]
    let expected_seq = (i + 1).to_int64()
    if ev.seq != expected_seq {
      return Err(
        CorruptStorage(
          "event sequence discontinuity at index " + i.to_string(),
        ),
      )
    }
    if !constant_time_eq_str(ev.prev_hash, prev_hash) {
      return Err(
        CorruptStorage(
          "event hash chain broken at seq=" + ev.seq.to_string(),
        ),
      )
    }
    let recomputed_payload = sha256_hex(k15f_event_kind_canonical(ev.kind))
    if !constant_time_eq_str(ev.payload_digest, recomputed_payload) {
      return Err(
        CorruptStorage(
          "event payload digest tampered at seq=" + ev.seq.to_string(),
        ),
      )
    }
    let recomputed_ev_hash = k15f_compute_event_hash(
      ev.seq,
      ev.op_id,
      ev.prev_hash,
      ev.payload_digest,
      ev.timestamp_ms,
      ev.actor,
    )
    if !constant_time_eq_str(ev.event_hash, recomputed_ev_hash) {
      return Err(
        CorruptStorage(
          "event_hash tampered at seq=" + ev.seq.to_string(),
        ),
      )
    }

    match ev.kind {
      OrderEvent(o) =>
        if !k15f_is_entity_superseded(superseded_facts, o.order_id, "order:") {
          orders[o.order_id] = o
        }
      RulingEvent(r) =>
        if !k15f_is_ruling_superseded(superseded_facts, r.ruling_id) {
          rulings[r.ruling_id] = r
          if r.ruling_id > newest_ruling_id {
            newest_ruling_id = r.ruling_id
          }
        }
      GoalUpsertEvent(g) =>
        if !k15f_is_entity_superseded(superseded_facts, g.goal_id, "goal:") {
          goals[g.goal_id] = g
        }
      GoalCloseEvent(gid, disp) =>
        match goals.get(gid) {
          Some(existing) =>
            goals[gid] = { ..existing, status: "closed", disposition: disp }
          None => ()
        }
      WorkstreamUpsertEvent(w) =>
        if !k15f_is_entity_superseded(
            superseded_facts,
            w.workstream_id,
            "workstream:",
          ) {
          workstreams[w.workstream_id] = w
        }
      OwnerQuestionUpsertEvent(q) =>
        if !k15f_is_entity_superseded(
            superseded_facts,
            q.question_id,
            "question:",
          ) {
          questions[q.question_id] = q
        }
      OwnerQuestionCloseEvent(qid, res) =>
        match questions.get(qid) {
          Some(existing) =>
            questions[qid] = { ..existing, status: "resolved", resolution: res }
          None => ()
        }
      PaneObservationEvent(p) => panes[p.pane_id] = p
      HandoffEpochTransferEvent(t) => {
        holder = t.to_holder
        holder_epoch = t.next_epoch
      }
      FactSupersedeEvent(pred_id, repl_id, pred_seq, repl_seq) => {
        if pred_id.length() == 0 ||
          repl_id.length() == 0 ||
          pred_id == repl_id ||
          !@proofs.supersede_chain_step(pred_seq, repl_seq) {
          return Err(
            CorruptStorage(
              "invalid FactSupersedeEvent at seq=" +
              ev.seq.to_string() +
              " (" +
              pred_id +
              " -> " +
              repl_id +
              ")",
            ),
          )
        }
        // Reject superseding with an already-dead replacement or creating a cycle.
        if superseded_facts.contains(repl_id) {
          return Err(
            CycleDetected(
              "FactSupersedeEvent target already superseded or cyclic: " +
              pred_id +
              " -> " +
              repl_id,
            ),
          )
        }
        superseded_facts[pred_id] = repl_id
        // Invalidate any matching live projected entities immediately so superseded
        // facts are dead in both event-replayed views and handoff snapshots (`Sol Med #6`).
        orders.remove(pred_id)
        match k15f_strip_prefix_ci(pred_id, "order:") {
          Some(oid) => orders.remove(oid)
          None => ()
        }
        match k15f_parse_ruling_id_from_fact_id(pred_id) {
          Some(rid) =>
            if rulings.contains(rid) {
              rulings.remove(rid)
              newest_ruling_id = k15f_recompute_newest_ruling_id(rulings)
            }
          None => ()
        }
        let goal_cand = match k15f_strip_prefix_ci(pred_id, "goal:") {
          Some(gid) => gid
          None => pred_id
        }
        match goals.get(goal_cand) {
          Some(existing) =>
            goals[goal_cand] = {
              ..existing,
              status: "superseded",
              disposition: "superseded_by:" + repl_id,
            }
          None => ()
        }
        let ws_cand = match k15f_strip_prefix_ci(pred_id, "workstream:") {
          Some(wid) => wid
          None => pred_id
        }
        match workstreams.get(ws_cand) {
          Some(existing) =>
            workstreams[ws_cand] = {
              ..existing,
              status: "closed",
              pause_reason: "superseded_by:" + repl_id,
            }
          None => ()
        }
        let q_cand = match k15f_strip_prefix_ci(pred_id, "question:") {
          Some(qid) => qid
          None => pred_id
        }
        match questions.get(q_cand) {
          Some(existing) =>
            questions[q_cand] = {
              ..existing,
              status: "superseded",
              resolution: "superseded_by:" + repl_id,
            }
          None => ()
        }
      }
    }

    prev_hash = ev.event_hash
    head_seq = ev.seq
  }

  Ok({
    head_seq,
    head_hash: prev_hash,
    holder,
    holder_epoch,
    newest_ruling_id,
    orders,
    rulings,
    goals,
    workstreams,
    questions,
    panes,
    superseded_facts,
  })
}

///|
fn k15f_build_views_from_proj(proj : K15ProjectionState) -> K15MaterializedViews {
  // Deterministic sorted keys for every collection
  let order_keys : Array[String] = []
  proj.orders.each(fn(k, _) { order_keys.push(k) })
  let sorted_orders = k15f_sort_strings(order_keys)

  let ruling_ids : Array[Int64] = []
  proj.rulings.each(fn(k, _) { ruling_ids.push(k) })
  let sorted_ruling_ids = k15f_sort_int64s(ruling_ids)

  let goal_keys : Array[String] = []
  proj.goals.each(fn(k, _) { goal_keys.push(k) })
  let sorted_goals = k15f_sort_strings(goal_keys)

  let ws_keys : Array[String] = []
  proj.workstreams.each(fn(k, _) { ws_keys.push(k) })
  let sorted_ws = k15f_sort_strings(ws_keys)

  let q_keys : Array[String] = []
  proj.questions.each(fn(k, _) { q_keys.push(k) })
  let sorted_qs = k15f_sort_strings(q_keys)

  let pane_keys : Array[String] = []
  proj.panes.each(fn(k, _) { pane_keys.push(k) })
  let sorted_panes = k15f_sort_strings(pane_keys)

  let mut open_goals = 0
  let mut closed_goals = 0
  let goals_json_arr : Array[String] = []
  let open_goals_json_arr : Array[String] = []
  for gid in sorted_goals {
    match proj.goals.get(gid) {
      Some(g) => {
        let gj = k15f_goal_json(g)
        goals_json_arr.push(gj)
        if g.status == "open" {
          open_goals = open_goals + 1
          open_goals_json_arr.push(gj)
        } else {
          closed_goals = closed_goals + 1
        }
      }
      None => ()
    }
  }

  let mut active_workstreams = 0
  let mut paused_workstreams = 0
  let mut standing_gates = 0
  let ws_json_arr : Array[String] = []
  let live_ws_json_arr : Array[String] = []
  for wid in sorted_ws {
    match proj.workstreams.get(wid) {
      Some(w) => {
        let wj = k15f_workstream_json(w)
        ws_json_arr.push(wj)
        if w.status != "closed" {
          live_ws_json_arr.push(wj)
          if w.status == "active" {
            active_workstreams = active_workstreams + 1
          } else {
            paused_workstreams = paused_workstreams + 1
          }
          if w.standing_gate {
            standing_gates = standing_gates + 1
          }
        }
      }
      None => ()
    }
  }

  let mut open_questions = 0
  let open_q_json_arr : Array[String] = []
  for qid in sorted_qs {
    match proj.questions.get(qid) {
      Some(q) =>
        if q.status == "open" {
          open_questions = open_questions + 1
          open_q_json_arr.push(k15f_question_json(q))
        }
      None => ()
    }
  }

  let ruling_json_arr : Array[String] = []
  for rid in sorted_ruling_ids {
    match proj.rulings.get(rid) {
      Some(r) => ruling_json_arr.push(k15f_ruling_json(r))
      None => ()
    }
  }

  let order_json_arr : Array[String] = []
  for oid in sorted_orders {
    match proj.orders.get(oid) {
      Some(o) => order_json_arr.push(k15f_order_json(o))
      None => ()
    }
  }

  let pane_json_arr : Array[String] = []
  for pid in sorted_panes {
    match proj.panes.get(pid) {
      Some(p) => pane_json_arr.push(k15f_pane_json(p))
      None => ()
    }
  }

  let counts : K15ViewCounts = {
    open_goals,
    closed_goals,
    active_workstreams,
    paused_workstreams,
    standing_gates,
    open_questions,
    total_rulings: sorted_ruling_ids.length(),
    total_orders: sorted_orders.length(),
    total_panes: sorted_panes.length(),
  }
  let counts_str = k15f_counts_json(counts)

  let superseded_keys : Array[String] = []
  proj.superseded_facts.each(fn(k, _) { superseded_keys.push(k) })
  let superseded_json_arr : Array[String] = []
  for pid in k15f_sort_strings(superseded_keys) {
    match proj.superseded_facts.get(pid) {
      Some(rid) =>
        superseded_json_arr.push(
          json_kv_obj([
            ("pred_id", json_quote(pid)),
            ("repl_id", json_quote(rid)),
          ]),
        )
      None => ()
    }
  }

  let state_canonical = json_kv_obj([
    ("view", json_quote("STATE")),
    ("head_seq", proj.head_seq.to_string()),
    ("head_hash", json_quote(proj.head_hash)),
    ("holder", json_quote(proj.holder)),
    ("holder_epoch", proj.holder_epoch.to_string()),
    ("newest_ruling_id", proj.newest_ruling_id.to_string()),
    ("counts", counts_str),
    ("orders", k15f_json_raw_array(order_json_arr)),
    ("rulings", k15f_json_raw_array(ruling_json_arr)),
    ("superseded_facts", k15f_json_raw_array(superseded_json_arr)),
  ])
  let goals_canonical = json_kv_obj([
    ("view", json_quote("goals")),
    ("head_seq", proj.head_seq.to_string()),
    ("counts", counts_str),
    ("goals", k15f_json_raw_array(goals_json_arr)),
  ])
  let workstreams_canonical = json_kv_obj([
    ("view", json_quote("workstreams")),
    ("head_seq", proj.head_seq.to_string()),
    ("counts", counts_str),
    ("workstreams", k15f_json_raw_array(ws_json_arr)),
  ])
  let handoff_canonical = json_kv_obj([
    ("view", json_quote("handoff")),
    ("head_seq", proj.head_seq.to_string()),
    ("head_hash", json_quote(proj.head_hash)),
    ("holder", json_quote(proj.holder)),
    ("holder_epoch", proj.holder_epoch.to_string()),
    ("newest_ruling_id", proj.newest_ruling_id.to_string()),
    ("counts", counts_str),
    ("open_goals", k15f_json_raw_array(open_goals_json_arr)),
    ("workstreams", k15f_json_raw_array(live_ws_json_arr)),
    ("open_questions", k15f_json_raw_array(open_q_json_arr)),
    ("rulings", k15f_json_raw_array(ruling_json_arr)),
    ("panes", k15f_json_raw_array(pane_json_arr)),
    ("superseded_facts", k15f_json_raw_array(superseded_json_arr)),
  ])

  {
    head_seq: proj.head_seq,
    head_hash: proj.head_hash,
    holder: proj.holder,
    holder_epoch: proj.holder_epoch,
    newest_ruling_id: proj.newest_ruling_id,
    counts,
    superseded_facts: proj.superseded_facts,
    state_canonical,
    goals_canonical,
    workstreams_canonical,
    handoff_canonical,
    state_digest: sha256_hex(state_canonical),
    goals_digest: sha256_hex(goals_canonical),
    workstreams_digest: sha256_hex(workstreams_canonical),
    handoff_digest: sha256_hex(handoff_canonical),
  }
}

///|
/// SRC-046 / Sol High #12: Core CAS + idempotency append helper.
/// When `durable_sink` is `None`, appends IN MEMORY ONLY and explicitly returns
/// `K15AppendReceipt { persisted: false, storage_anchor: "in_memory_unpersisted" }`
/// without advancing `log.last_persisted_seq`.
/// When `durable_sink` is `Some(sink)`, first refuses to advance `log.last_persisted_seq`
/// over any unpersisted in-memory prefix (`log.head_seq > log.last_persisted_seq`), failing
/// closed with `StorageError("cannot advance persisted watermark over unpersisted in-memory prefix")`
/// without invoking `sink` or mutating `log`. Otherwise invokes `sink(ev)` BEFORE mutating `log`:
/// if `sink(ev)` fails or returns an empty anchor, returns `Err(...)` leaving `log` untouched;
/// ONLY after `sink(ev)` succeeds does it commit `ev` into `log`, advance `last_persisted_seq`,
/// and return `persisted = true` with the verified `storage_anchor`.
fn k15f_append_event_cas_core(
  log : K15EventLog,
  expected_head : Int64,
  op_id : String,
  actor : String,
  timestamp_ms : Int64,
  kind : K15EventKind,
  durable_sink : ((K15LogEvent) -> Result[String, DreamscapeError])?,
) -> Result[K15AppendReceipt, DreamscapeError] {
  if op_id.length() == 0 || actor.length() == 0 {
    return Err(InvalidInput("op_id and actor must be non-empty"))
  }
  let payload_canonical = k15f_event_kind_canonical(kind)
  let payload_digest = sha256_hex(payload_canonical)

  // Operation-ID idempotency & payload-mismatch detection
  match log.op_index.get(op_id) {
    Some(idx) => {
      let existing = log.events[idx]
      if constant_time_eq_str(existing.payload_digest, payload_digest) {
        let already_persisted = existing.seq <= log.last_persisted_seq &&
          log.last_persisted_anchor.length() > 0
        return Ok({
          outcome: K15AppendOutcome::IdempotentReplay(existing),
          persisted: already_persisted,
          storage_anchor: if already_persisted {
            log.last_persisted_anchor
          } else {
            "in_memory_unpersisted"
          },
        })
      } else {
        return Err(
          ReceiptConflict(
            "reused op_id with changed payload digest: op_id=" + op_id,
          ),
        )
      }
    }
    None => ()
  }

  // Causal CAS check on current log head using formally proved kernel
  let (cas_ok, next_seq) = @proofs.next_generation_if_current(
    expected_head,
    log.head_seq,
  )
  if !cas_ok {
    return Err(
      StaleGeneration(
        "CAS head conflict: expected=" +
        expected_head.to_string() +
        ", current=" +
        log.head_seq.to_string(),
      ),
    )
  }

  // Refuse advancing the durable watermark over any unpersisted in-memory prefix (`Sol High #12`).
  if durable_sink is Some(_) {
    if log.last_persisted_seq < 0L || log.last_persisted_seq > log.head_seq {
      return Err(
        StorageError("invalid persisted watermark on K15EventLog"),
      )
    }
    if log.head_seq > log.last_persisted_seq {
      return Err(
        StorageError(
          "cannot advance persisted watermark over unpersisted in-memory prefix",
        ),
      )
    }
  }

  let event_hash = k15f_compute_event_hash(
    next_seq,
    op_id,
    log.head_hash,
    payload_digest,
    timestamp_ms,
    actor,
  )
  let ev : K15LogEvent = {
    seq: next_seq,
    op_id,
    prev_hash: log.head_hash,
    payload_digest,
    event_hash,
    timestamp_ms,
    actor,
    kind,
  }

  // Persist via durable sink BEFORE mutating in-memory log when backed by storage.
  let (persisted, storage_anchor) = match durable_sink {
    None => (false, "in_memory_unpersisted")
    Some(sink) =>
      match sink(ev) {
        Err(e) => return Err(e)
        Ok(anchor) =>
          if anchor.length() == 0 {
            return Err(
              StorageError(
                "durable K15 append sink returned an empty storage anchor",
              ),
            )
          } else {
            (true, anchor)
          }
      }
  }

  let idx = log.events.length()
  log.events.push(ev)
  log.op_index[op_id] = idx
  log.head_seq = next_seq
  log.head_hash = event_hash
  if persisted {
    log.last_persisted_seq = next_seq
    log.last_persisted_anchor = storage_anchor
  }
  Ok({ outcome: K15AppendOutcome::Appended(ev), persisted, storage_anchor })
}

///|
/// SRC-046 / Sol High #12: IN-MEMORY ONLY append returning an explicit `K15AppendReceipt`
/// with `persisted = false` (`storage_anchor = "in_memory_unpersisted"`).
/// Does NOT durably persist the event; callers needing a durable storage receipt MUST use
/// `append_event_cas_raw_with_sink` or `append_event_cas_with_sink`.
pub fn append_event_cas_raw_in_memory(
  log : K15EventLog,
  expected_head : Int64,
  op_id : String,
  actor : String,
  timestamp_ms : Int64,
  kind : K15EventKind,
) -> Result[K15AppendReceipt, DreamscapeError] {
  k15f_append_event_cas_core(
    log, expected_head, op_id, actor, timestamp_ms, kind, None,
  )
}

///|
/// SRC-046 / Sol High #12: Durable sink-backed CAS + idempotency append.
/// Fails closed with `StorageError("cannot advance persisted watermark over unpersisted in-memory prefix")`
/// if `log.head_seq > log.last_persisted_seq` (never marking an unpersisted prefix as persisted).
/// Invokes `durable_sink(ev)` BEFORE mutating `log` and sets `receipt.persisted = true`
/// ONLY after `durable_sink` succeeds with a non-empty storage anchor.
pub fn append_event_cas_raw_with_sink(
  log : K15EventLog,
  expected_head : Int64,
  op_id : String,
  actor : String,
  timestamp_ms : Int64,
  kind : K15EventKind,
  durable_sink : (K15LogEvent) -> Result[String, DreamscapeError],
) -> Result[K15AppendReceipt, DreamscapeError] {
  k15f_append_event_cas_core(
    log,
    expected_head,
    op_id,
    actor,
    timestamp_ms,
    kind,
    Some(durable_sink),
  )
}

///|
/// SRC-046: IN-MEMORY ONLY append to `log` with operation-ID idempotency, payload-digest
/// conflict detection, and CAS head check (via `@proofs.next_generation_if_current`) WITHOUT
/// regenerating views or durably persisting to storage (`log.last_persisted_seq` is NOT advanced).
/// Callers requiring durable persistence MUST use `append_event_cas_raw_with_sink` (`Sol High #12`).
pub fn append_event_cas_raw(
  log : K15EventLog,
  expected_head : Int64,
  op_id : String,
  actor : String,
  timestamp_ms : Int64,
  kind : K15EventKind,
) -> Result[K15AppendOutcome, DreamscapeError] {
  match
    append_event_cas_raw_in_memory(
      log, expected_head, op_id, actor, timestamp_ms, kind,
    ) {
    Err(e) => Err(e)
    Ok(receipt) => Ok(receipt.outcome)
  }
}

///|
/// SRC-046: Deterministically replay an ordered event prefix from an empty projection,
/// producing canonical bytes & digests for STATE, goals, workstreams, and handoff views.
pub fn replay_k15_views(
  events : Array[K15LogEvent],
  initial_holder : String,
) -> Result[K15MaterializedViews, DreamscapeError] {
  match k15f_replay_prefix(events, events.length().to_int64(), initial_holder) {
    Err(e) => Err(e)
    Ok(proj) => Ok(k15f_build_views_from_proj(proj))
  }
}

///|
/// SRC-046: Regenerate complete views from the last committed head in `log`
/// (recovers cleanly after any interruption between append and materialization).
pub fn materialize_k15_views(
  log : K15EventLog,
  initial_holder : String,
) -> Result[K15MaterializedViews, DreamscapeError] {
  match replay_k15_views(log.events, initial_holder) {
    Err(e) => Err(e)
    Ok(views) => {
      log.materialized_seq = log.head_seq
      log.last_views = Some(views)
      Ok(views)
    }
  }
}

///|
/// SRC-046 / Sol High #12: Durable sink-backed CAS + idempotency append AND view materialization.
/// Fails closed with `StorageError("cannot advance persisted watermark over unpersisted in-memory prefix")`
/// if `log.head_seq > log.last_persisted_seq` (never marking an unpersisted prefix as persisted).
/// Returns `K15AppendReceipt` with `persisted = true` ONLY after `durable_sink` succeeds.
pub fn append_event_cas_with_sink(
  log : K15EventLog,
  expected_head : Int64,
  op_id : String,
  actor : String,
  timestamp_ms : Int64,
  kind : K15EventKind,
  durable_sink : (K15LogEvent) -> Result[String, DreamscapeError],
) -> Result[(K15AppendReceipt, K15MaterializedViews), DreamscapeError] {
  let initial_holder = match log.last_views {
    Some(v) =>
      if log.holder_epoch == 0L {
        v.holder
      } else {
        log.holder
      }
    None => log.holder
  }
  match
    append_event_cas_raw_with_sink(
      log, expected_head, op_id, actor, timestamp_ms, kind, durable_sink,
    ) {
    Err(e) => Err(e)
    Ok(receipt) =>
      match materialize_k15_views(log, initial_holder) {
        Err(e) => Err(e)
        Ok(views) => Ok((receipt, views))
      }
  }
}

///|
/// SRC-046: IN-MEMORY ONLY append with CAS + idempotency AND view materialization.
/// Does NOT durably persist events (`log.is_head_persisted()` becomes `false`); callers
/// requiring durable storage receipts MUST use `append_event_cas_with_sink` (`Sol High #12`).
pub fn append_event_cas(
  log : K15EventLog,
  expected_head : Int64,
  op_id : String,
  actor : String,
  timestamp_ms : Int64,
  kind : K15EventKind,
) -> Result[(K15AppendOutcome, K15MaterializedViews), DreamscapeError] {
  let initial_holder = match log.last_views {
    Some(v) =>
      if log.holder_epoch == 0L {
        v.holder
      } else {
        log.holder
      }
    None => log.holder
  }
  match append_event_cas_raw(log, expected_head, op_id, actor, timestamp_ms, kind) {
    Err(e) => Err(e)
    Ok(outcome) =>
      match materialize_k15_views(log, initial_holder) {
        Err(e) => Err(e)
        Ok(views) => Ok((outcome, views))
      }
  }
}

// ============================================================================
// SRC-047: Deterministic Handoff Query & Stable Paged Recall Manifest
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct K15HandoffRow {
  row_id : String
  section : String
  canonical_json : String
  estimated_tokens : Int
}

///|
#derive(Eq, Debug)
pub(all) struct K15HandoffPage {
  page_index : Int
  total_pages : Int
  used_tokens : Int
  token_budget : Int
  oversized_single_row : Bool
  rows : Array[K15HandoffRow]
  page_digest : String
}

///|
#derive(Eq, Debug, ToJson)
pub(all) struct K15HandoffManifest {
  pinned_head : Int64
  head_hash : String
  holder : String
  holder_epoch : Int64
  ruling_cursor : Int64
  newest_ruling_id : Int64
  total_rows : Int
  total_pages : Int
  page_digests : Array[String]
  snapshot_digest : String
  completeness_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15HandoffSnapshot {
  pinned_head : Int64
  ruling_cursor : Int64
  open_goals : Array[K15GoalRecord]
  workstreams : Array[K15WorkstreamRecord]
  open_questions : Array[K15OwnerQuestion]
  rulings_since_cursor : Array[K15RulingPayload]
  pane_roster : Array[K15PaneObservation]
  superseded_facts : Map[String, String]
  advisory_note_digest : String
  pages : Array[K15HandoffPage]
  manifest : K15HandoffManifest
}

///|
fn k15f_compute_page_digest(page_index : Int, rows : Array[K15HandoffRow]) -> String {
  let row_jsons : Array[String] = []
  for r in rows {
    row_jsons.push(
      json_kv_obj([
        ("row_id", json_quote(r.row_id)),
        ("section", json_quote(r.section)),
        ("canonical_json", r.canonical_json),
      ]),
    )
  }
  sha256_hex(
    json_kv_obj([
      ("page_index", page_index.to_string()),
      ("rows", k15f_json_raw_array(row_jsons)),
    ]),
  )
}

///|
fn k15f_compute_completeness_digest(
  pinned_head : Int64,
  head_hash : String,
  newest_ruling_id : Int64,
  total_rows : Int,
  page_digests : Array[String],
) -> String {
  sha256_hex(
    json_kv_obj([
      ("pinned_head", pinned_head.to_string()),
      ("head_hash", json_quote(head_hash)),
      ("newest_ruling_id", newest_ruling_id.to_string()),
      ("total_rows", total_rows.to_string()),
      ("page_digests", json_str_array(page_digests)),
    ]),
  )
}

///|
/// SRC-047: Deterministically derive the complete operational handoff roster at
/// `pinned_head` from the durable K15 event log.
/// - Standing workstreams (Preview, oracle waiting on ruling, Dr Watt standing gates)
///   are ALWAYS derived from durable state and NEVER dropped when `outgoing_note` omits them.
/// - Includes every open goal's value, lane, and next step; every active/paused workstream's
///   owner, pause reason, per-tick check, and next action; all open owner questions;
///   all rulings after `ruling_cursor`; and the full pane model/effort/pending-input roster.
/// - Produces stable deterministic pages sized against `recall_token_budget` (via `@proofs.admit_packet_item`)
///   preserving every single row with a verifiable completeness manifest.
pub fn build_k15_handoff_snapshot(
  log : K15EventLog,
  pinned_head : Int64,
  ruling_cursor : Int64,
  recall_token_budget : Int,
  outgoing_note : String,
) -> Result[K15HandoffSnapshot, DreamscapeError] {
  if pinned_head < 0L || pinned_head > log.head_seq {
    return Err(
      InvalidInput(
        "pinned_head out of bounds: " +
        pinned_head.to_string() +
        " > head_seq=" +
        log.head_seq.to_string(),
      ),
    )
  }
  if recall_token_budget <= 0 {
    return Err(InvalidInput("recall_token_budget must be positive"))
  }

  let proj = match k15f_replay_prefix(log.events, pinned_head, log.holder) {
    Err(e) => return Err(e)
    Ok(p) => p
  }

  // Open goals (sorted by goal_id)
  let goal_keys : Array[String] = []
  proj.goals.each(fn(k, _) { goal_keys.push(k) })
  let open_goals : Array[K15GoalRecord] = []
  for gid in k15f_sort_strings(goal_keys) {
    match proj.goals.get(gid) {
      Some(g) => if g.status == "open" { open_goals.push(g) }
      None => ()
    }
  }

  // All active, paused, waiting_ruling, and standing-gate workstreams (sorted by workstream_id)
  let ws_keys : Array[String] = []
  proj.workstreams.each(fn(k, _) { ws_keys.push(k) })
  let workstreams : Array[K15WorkstreamRecord] = []
  for wid in k15f_sort_strings(ws_keys) {
    match proj.workstreams.get(wid) {
      Some(w) => if w.status != "closed" { workstreams.push(w) }
      None => ()
    }
  }

  // All open owner questions (sorted by question_id)
  let q_keys : Array[String] = []
  proj.questions.each(fn(k, _) { q_keys.push(k) })
  let open_questions : Array[K15OwnerQuestion] = []
  for qid in k15f_sort_strings(q_keys) {
    match proj.questions.get(qid) {
      Some(q) => if q.status == "open" { open_questions.push(q) }
      None => ()
    }
  }

  // All rulings strictly after ruling_cursor (sorted ascending by ruling_id)
  let ruling_ids : Array[Int64] = []
  proj.rulings.each(fn(k, _) { ruling_ids.push(k) })
  let rulings_since_cursor : Array[K15RulingPayload] = []
  for rid in k15f_sort_int64s(ruling_ids) {
    if rid > ruling_cursor {
      match proj.rulings.get(rid) {
        Some(r) => rulings_since_cursor.push(r)
        None => ()
      }
    }
  }

  // Full pane roster (sorted by pane_id)
  let pane_keys : Array[String] = []
  proj.panes.each(fn(k, _) { pane_keys.push(k) })
  let pane_roster : Array[K15PaneObservation] = []
  for pid in k15f_sort_strings(pane_keys) {
    match proj.panes.get(pid) {
      Some(p) => pane_roster.push(p)
      None => ()
    }
  }

  // Flatten all operational rows deterministically for stable paging
  let all_rows : Array[K15HandoffRow] = []
  for g in open_goals {
    let cj = k15f_goal_json(g)
    all_rows.push({
      row_id: "goal:" + g.goal_id,
      section: "open_goals",
      canonical_json: cj,
      estimated_tokens: k15f_estimate_tokens(cj),
    })
  }
  for w in workstreams {
    let cj = k15f_workstream_json(w)
    all_rows.push({
      row_id: "workstream:" + w.workstream_id,
      section: "workstreams",
      canonical_json: cj,
      estimated_tokens: k15f_estimate_tokens(cj),
    })
  }
  for q in open_questions {
    let cj = k15f_question_json(q)
    all_rows.push({
      row_id: "question:" + q.question_id,
      section: "open_questions",
      canonical_json: cj,
      estimated_tokens: k15f_estimate_tokens(cj),
    })
  }
  for r in rulings_since_cursor {
    let cj = k15f_ruling_json(r)
    all_rows.push({
      row_id: "ruling:" + r.ruling_id.to_string(),
      section: "rulings_since_cursor",
      canonical_json: cj,
      estimated_tokens: k15f_estimate_tokens(cj),
    })
  }
  for p in pane_roster {
    let cj = k15f_pane_json(p)
    all_rows.push({
      row_id: "pane:" + p.pane_id,
      section: "pane_roster",
      canonical_json: cj,
      estimated_tokens: k15f_estimate_tokens(cj),
    })
  }

  // Deterministic greedy packing using formally proved `@proofs.admit_packet_item`
  let raw_pages : Array[(Array[K15HandoffRow], Int, Bool)] = []
  let mut cur_rows : Array[K15HandoffRow] = []
  let mut cur_used = 0
  for row in all_rows {
    let (fits, next_used) = @proofs.admit_packet_item(
      cur_used,
      recall_token_budget,
      row.estimated_tokens,
    )
    if fits {
      cur_rows.push(row)
      cur_used = next_used
    } else {
      if cur_rows.length() > 0 {
        raw_pages.push((cur_rows, cur_used, false))
        cur_rows = []
        cur_used = 0
      }
      let (fits_empty, next_used_empty) = @proofs.admit_packet_item(
        0,
        recall_token_budget,
        row.estimated_tokens,
      )
      if fits_empty {
        cur_rows.push(row)
        cur_used = next_used_empty
      } else {
        // Single row exceeds packet budget: emit on dedicated overflow page so zero rows drop!
        raw_pages.push(([row], row.estimated_tokens, true))
      }
    }
  }
  if cur_rows.length() > 0 || raw_pages.length() == 0 {
    raw_pages.push((cur_rows, cur_used, false))
  }

  let total_pages = raw_pages.length()
  let pages : Array[K15HandoffPage] = []
  let page_digests : Array[String] = []
  for i = 0; i < total_pages; i = i + 1 {
    let (rows_i, used_i, oversized_i) = raw_pages[i]
    let p_dig = k15f_compute_page_digest(i, rows_i)
    page_digests.push(p_dig)
    pages.push({
      page_index: i,
      total_pages,
      used_tokens: used_i,
      token_budget: recall_token_budget,
      oversized_single_row: oversized_i,
      rows: rows_i,
      page_digest: p_dig,
    })
  }

  let completeness_digest = k15f_compute_completeness_digest(
    proj.head_seq,
    proj.head_hash,
    proj.newest_ruling_id,
    all_rows.length(),
    page_digests,
  )
  let snapshot_canonical = json_kv_obj([
    ("pinned_head", proj.head_seq.to_string()),
    ("head_hash", json_quote(proj.head_hash)),
    ("holder", json_quote(proj.holder)),
    ("holder_epoch", proj.holder_epoch.to_string()),
    ("ruling_cursor", ruling_cursor.to_string()),
    ("newest_ruling_id", proj.newest_ruling_id.to_string()),
    ("completeness_digest", json_quote(completeness_digest)),
  ])
  let snapshot_digest = sha256_hex(snapshot_canonical)

  let manifest : K15HandoffManifest = {
    pinned_head: proj.head_seq,
    head_hash: proj.head_hash,
    holder: proj.holder,
    holder_epoch: proj.holder_epoch,
    ruling_cursor,
    newest_ruling_id: proj.newest_ruling_id,
    total_rows: all_rows.length(),
    total_pages,
    page_digests,
    snapshot_digest,
    completeness_digest,
  }

  Ok({
    pinned_head: proj.head_seq,
    ruling_cursor,
    open_goals,
    workstreams,
    open_questions,
    rulings_since_cursor,
    pane_roster,
    superseded_facts: proj.superseded_facts,
    advisory_note_digest: sha256_hex(outgoing_note),
    pages,
    manifest,
  })
}

///|
/// SRC-047: Verify that a paged handoff snapshot's pages match its manifest digests,
/// contain no dropped or duplicated rows, and preserve completeness before token acceptance.
pub fn verify_handoff_pages_manifest(
  snapshot : K15HandoffSnapshot,
) -> Result[Int, DreamscapeError] {
  let m = snapshot.manifest
  if snapshot.pages.length() != m.total_pages ||
    m.page_digests.length() != m.total_pages {
    return Err(
      CorruptStorage("handoff page count mismatch against manifest"),
    )
  }
  let mut counted_rows = 0
  let seen_row_ids : Map[String, Bool] = Map([])
  let recomputed_digests : Array[String] = []

  for i = 0; i < snapshot.pages.length(); i = i + 1 {
    let p = snapshot.pages[i]
    if p.page_index != i || p.total_pages != m.total_pages {
      return Err(CorruptStorage("handoff page index/total_pages mismatch"))
    }
    if !p.oversized_single_row && p.used_tokens > p.token_budget {
      return Err(
        PinnedBudgetOverflow("handoff page exceeds recall token budget"),
      )
    }
    let pd = k15f_compute_page_digest(i, p.rows)
    if !constant_time_eq_str(pd, p.page_digest) ||
      !constant_time_eq_str(pd, m.page_digests[i]) {
      return Err(
        CorruptStorage("handoff page digest mismatch at page=" + i.to_string()),
      )
    }
    recomputed_digests.push(pd)
    for r in p.rows {
      match seen_row_ids.get(r.row_id) {
        Some(_) =>
          return Err(
            CorruptStorage("duplicate handoff row across pages: " + r.row_id),
          )
        None => seen_row_ids[r.row_id] = true
      }
      counted_rows = counted_rows + 1
    }
  }

  let expected_rows = snapshot.open_goals.length() +
    snapshot.workstreams.length() +
    snapshot.open_questions.length() +
    snapshot.rulings_since_cursor.length() +
    snapshot.pane_roster.length()
  if counted_rows != m.total_rows || counted_rows != expected_rows {
    return Err(
      CorruptStorage(
        "handoff row count mismatch: paged=" +
        counted_rows.to_string() +
        ", manifest=" +
        m.total_rows.to_string() +
        ", expected=" +
        expected_rows.to_string(),
      ),
    )
  }

  let recomputed_completeness = k15f_compute_completeness_digest(
    m.pinned_head,
    m.head_hash,
    m.newest_ruling_id,
    counted_rows,
    recomputed_digests,
  )
  if !constant_time_eq_str(recomputed_completeness, m.completeness_digest) {
    return Err(
      CorruptStorage("handoff completeness_digest mismatch"),
    )
  }
  Ok(counted_rows)
}

// ============================================================================
// SRC-048: Handoff Parity, CAS Epoch Transfer, and Ruling-596 Threshold Fence
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct K15TransferRequest {
  outgoing_holder : String
  successor_holder : String
  expected_head : Int64
  expected_holder_epoch : Int64
  outgoing_snapshot : K15HandoffSnapshot
  successor_snapshot : K15HandoffSnapshot
  relay_fingerprint : String
  supported_max_ruling_id : Int64
  transfer_op_id : String
  timestamp_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct K15EpochTransferResult {
  previous_holder : String
  new_holder : String
  previous_epoch : Int64
  new_epoch : Int64
  verified_head : Int64
  transfer_event_seq : Int64
  snapshot_digest : String
}

///|
#derive(Eq, Debug)
pub(all) enum K15ThresholdStage {
  BelowThreshold
  PrepareScheduled
  FencedStopPoint
}

///|
#derive(Eq, Debug)
pub(all) struct K15HandoffThresholdDecision {
  ruling_id : Int64
  policy_unit : String
  prepare_threshold : Int64
  stop_threshold : Int64
  observed_tokens : Int64
  stage : K15ThresholdStage
  prepare_handoff : Bool
  fence_old_holder : Bool
  allow_old_holder_dispatch : Bool
}

///|
/// SRC-048: Compute the authenticated relay fingerprint binding outgoing holder,
/// successor holder, pinned head, snapshot digest, and completeness digest.
pub fn compute_handoff_relay_fingerprint(
  relay_key : String,
  outgoing_holder : String,
  successor_holder : String,
  snapshot : K15HandoffSnapshot,
) -> String {
  let msg = json_kv_obj([
    ("outgoing_holder", json_quote(outgoing_holder)),
    ("successor_holder", json_quote(successor_holder)),
    ("pinned_head", snapshot.manifest.pinned_head.to_string()),
    ("snapshot_digest", json_quote(snapshot.manifest.snapshot_digest)),
    ("completeness_digest", json_quote(snapshot.manifest.completeness_digest)),
  ])
  hmac_sha256_hex(relay_key, msg)
}

///|
/// SRC-048: Verify identical outgoing, successor, and live durable views, relay
/// fingerprint, newest-ruling parser support, and compare-and-swap on both event head
/// and holder epoch before committing lead authority transfer.
/// On ANY mismatch, preserves current holder and epoch unchanged.
pub fn verify_handoff_parity_and_transfer(
  log : K15EventLog,
  req : K15TransferRequest,
  relay_key : String,
) -> Result[K15EpochTransferResult, DreamscapeError] {
  if req.outgoing_holder.length() == 0 ||
    req.successor_holder.length() == 0 ||
    req.outgoing_holder == req.successor_holder {
    return Err(
      InvalidInput("outgoing_holder and successor_holder must be distinct non-empty IDs"),
    )
  }
  if req.outgoing_holder != log.holder {
    return Err(
      StaleGeneration(
        "transfer rejected: outgoing_holder=" +
        req.outgoing_holder +
        " is not current holder=" +
        log.holder,
      ),
    )
  }

  // 1. Validate relay fingerprint (blocks tampered or invalid relay)
  let expected_fp = compute_handoff_relay_fingerprint(
    relay_key,
    req.outgoing_holder,
    req.successor_holder,
    req.outgoing_snapshot,
  )
  if !constant_time_eq_str(req.relay_fingerprint, expected_fp) {
    return Err(
      LeaseTampered(
        "invalid relay fingerprint: transfer blocked, current holder preserved (" +
        log.holder +
        ")",
      ),
    )
  }

  // 2. Check stale head / newly arrived relevant event BEFORE transfer
  if req.expected_head != log.head_seq ||
    req.outgoing_snapshot.manifest.pinned_head != log.head_seq ||
    req.successor_snapshot.manifest.pinned_head != log.head_seq {
    return Err(
      StaleGeneration(
        "stale handoff head: expected=" +
        req.expected_head.to_string() +
        ", outgoing=" +
        req.outgoing_snapshot.manifest.pinned_head.to_string() +
        ", successor=" +
        req.successor_snapshot.manifest.pinned_head.to_string() +
        ", live_head=" +
        log.head_seq.to_string(),
      ),
    )
  }

  // 3. Rebuild authoritative durable snapshot at live head_seq (never trust compacted blur)
  let budget = if req.outgoing_snapshot.pages.length() > 0 {
    req.outgoing_snapshot.pages[0].token_budget
  } else {
    DEFAULT_PACKET_TOKEN_LIMIT
  }
  let durable_snap = match
    build_k15_handoff_snapshot(
      log,
      log.head_seq,
      req.outgoing_snapshot.ruling_cursor,
      budget,
      "",
    ) {
    Err(e) => return Err(e)
    Ok(s) => s
  }

  // 4. Verify parser supports newest ruling and successor did not omit it
  let durable_newest = durable_snap.manifest.newest_ruling_id
  if durable_newest > req.supported_max_ruling_id {
    return Err(
      UnsupportedOperation(
        "unsupported newest ruling " +
        durable_newest.to_string() +
        " exceeds parser support " +
        req.supported_max_ruling_id.to_string(),
      ),
    )
  }
  if req.successor_snapshot.manifest.newest_ruling_id < durable_newest {
    return Err(
      AuthorityConflict(
        "missing newest ruling in successor view: durable=" +
        durable_newest.to_string() +
        ", successor=" +
        req.successor_snapshot.manifest.newest_ruling_id.to_string(),
      ),
    )
  }

  // 5. Verify outgoing & successor page manifests are intact
  match verify_handoff_pages_manifest(req.outgoing_snapshot) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match verify_handoff_pages_manifest(req.successor_snapshot) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // 6. Verify exact parity across outgoing, successor, and durable snapshot/completeness digests
  if !constant_time_eq_str(
      req.outgoing_snapshot.manifest.snapshot_digest,
      durable_snap.manifest.snapshot_digest,
    ) ||
    !constant_time_eq_str(
      req.outgoing_snapshot.manifest.completeness_digest,
      durable_snap.manifest.completeness_digest,
    ) {
    return Err(
      AuthorityConflict(
        "outgoing snapshot digest mismatch against durable state at head=" +
        log.head_seq.to_string(),
      ),
    )
  }
  if !constant_time_eq_str(
      req.successor_snapshot.manifest.snapshot_digest,
      durable_snap.manifest.snapshot_digest,
    ) ||
    !constant_time_eq_str(
      req.successor_snapshot.manifest.completeness_digest,
      durable_snap.manifest.completeness_digest,
    ) {
    return Err(
      AuthorityConflict(
        "successor snapshot parity mismatch against outgoing/durable view (rebuild by query required)",
      ),
    )
  }

  // 7. Verify exact field-level parity for compacted-blur protection
  if req.successor_snapshot.open_goals != durable_snap.open_goals ||
    req.successor_snapshot.workstreams != durable_snap.workstreams ||
    req.successor_snapshot.open_questions != durable_snap.open_questions ||
    req.successor_snapshot.rulings_since_cursor !=
    durable_snap.rulings_since_cursor ||
    req.successor_snapshot.pane_roster != durable_snap.pane_roster {
    return Err(
      AuthorityConflict("successor operational fields diverge from durable query state"),
    )
  }

  // 8. Compare-and-swap on holder epoch via formally proved kernel
  let (epoch_ok, next_epoch) = @proofs.next_generation_if_current(
    req.expected_holder_epoch,
    log.holder_epoch,
  )
  if !epoch_ok {
    return Err(
      StaleGeneration(
        "competing transfer / stale holder epoch: expected=" +
        req.expected_holder_epoch.to_string() +
        ", current=" +
        log.holder_epoch.to_string(),
      ),
    )
  }

  // 9. Commit epoch transfer event with CAS on log.head_seq
  let transfer_rec : K15EpochTransferRecord = {
    from_holder: req.outgoing_holder,
    to_holder: req.successor_holder,
    prev_epoch: log.holder_epoch,
    next_epoch,
    verified_head: log.head_seq,
    snapshot_digest: durable_snap.manifest.snapshot_digest,
  }
  let prev_holder = log.holder
  let prev_epoch = log.holder_epoch
  let verified_head = log.head_seq
  match
    append_event_cas_raw(
      log,
      req.expected_head,
      req.transfer_op_id,
      req.successor_holder,
      req.timestamp_ms,
      K15EventKind::HandoffEpochTransferEvent(transfer_rec),
    ) {
    Err(e) => Err(e)
    Ok(outcome) => {
      let ev_seq = match outcome {
        Appended(ev) => ev.seq
        IdempotentReplay(ev) => ev.seq
      }
      log.holder = req.successor_holder
      log.holder_epoch = next_epoch
      let _ = materialize_k15_views(log, prev_holder)
      Ok({
        previous_holder: prev_holder,
        new_holder: req.successor_holder,
        previous_epoch: prev_epoch,
        new_epoch: next_epoch,
        verified_head,
        transfer_event_seq: ev_seq,
        snapshot_digest: durable_snap.manifest.snapshot_digest,
      })
    }
  }
}

///|
/// SRC-048: Evaluate ruling-596 (or latest active threshold ruling) token preparation
/// and old-holder dispatch fence schedule using trusted counters in the policy's token units.
pub fn evaluate_handoff_threshold_schedule(
  log : K15EventLog,
  trusted_token_count : Int64,
  counter_trusted : Bool,
  counter_unit : String,
) -> Result[K15HandoffThresholdDecision, DreamscapeError] {
  if !counter_trusted {
    return Err(
      AuthorizationDenied("untrusted token counter cannot drive handoff threshold policy"),
    )
  }
  if trusted_token_count < 0L {
    return Err(InvalidInput("trusted_token_count must be non-negative"))
  }

  let proj = match k15f_replay_prefix(log.events, log.head_seq, log.holder) {
    Err(e) => return Err(e)
    Ok(p) => p
  }

  // Locate latest active ruling defining token_prepare_threshold & token_stop_threshold
  let ruling_ids : Array[Int64] = []
  proj.rulings.each(fn(k, _) { ruling_ids.push(k) })
  let sorted = k15f_sort_int64s(ruling_ids)
  let mut selected : K15RulingPayload? = None
  for rid in sorted {
    match proj.rulings.get(rid) {
      Some(r) =>
        if r.token_prepare_threshold > 0L &&
          r.token_stop_threshold >= r.token_prepare_threshold {
          selected = Some(r)
        }
      None => ()
    }
  }

  let pol = match selected {
    Some(r) => r
    None =>
      return Err(
        AuthorityConflict("no active handoff threshold ruling (e.g. ruling 596) in durable policy"),
      )
  }
  if pol.token_unit.length() == 0 || counter_unit != pol.token_unit {
    return Err(
      InvalidInput(
        "counter unit mismatch: policy=" + pol.token_unit + ", counter=" + counter_unit,
      ),
    )
  }

  if trusted_token_count >= pol.token_stop_threshold {
    Ok({
      ruling_id: pol.ruling_id,
      policy_unit: pol.token_unit,
      prepare_threshold: pol.token_prepare_threshold,
      stop_threshold: pol.token_stop_threshold,
      observed_tokens: trusted_token_count,
      stage: K15ThresholdStage::FencedStopPoint,
      prepare_handoff: true,
      fence_old_holder: true,
      allow_old_holder_dispatch: false,
    })
  } else if trusted_token_count >= pol.token_prepare_threshold {
    Ok({
      ruling_id: pol.ruling_id,
      policy_unit: pol.token_unit,
      prepare_threshold: pol.token_prepare_threshold,
      stop_threshold: pol.token_stop_threshold,
      observed_tokens: trusted_token_count,
      stage: K15ThresholdStage::PrepareScheduled,
      prepare_handoff: true,
      fence_old_holder: false,
      allow_old_holder_dispatch: true,
    })
  } else {
    Ok({
      ruling_id: pol.ruling_id,
      policy_unit: pol.token_unit,
      prepare_threshold: pol.token_prepare_threshold,
      stop_threshold: pol.token_stop_threshold,
      observed_tokens: trusted_token_count,
      stage: K15ThresholdStage::BelowThreshold,
      prepare_handoff: false,
      fence_old_holder: false,
      allow_old_holder_dispatch: true,
    })
  }
}

///|
/// SRC-048: Enforce old-holder dispatch fence at the configured stop threshold and holder epoch.
pub fn admit_holder_dispatch(
  log : K15EventLog,
  caller_holder : String,
  caller_epoch : Int64,
  decision : K15HandoffThresholdDecision,
) -> Result[Unit, DreamscapeError] {
  if caller_holder != log.holder || caller_epoch != log.holder_epoch {
    return Err(
      StaleGeneration(
        "stale holder dispatch blocked: caller=(" +
        caller_holder +
        "," +
        caller_epoch.to_string() +
        ") current=(" +
        log.holder +
        "," +
        log.holder_epoch.to_string() +
        ")",
      ),
    )
  }
  if decision.fence_old_holder || !decision.allow_old_holder_dispatch {
    return Err(
      AdmissionDenied(
        "old-holder dispatch fenced at stop threshold (" +
        decision.observed_tokens.to_string() +
        " >= " +
        decision.stop_threshold.to_string() +
        " " +
        decision.policy_unit +
        ")",
      ),
    )
  }
  Ok(())
}

// ============================================================================
// SRC-049: Restart Recovery & Allowlisted Off-Host Bundle Export
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct K15OffhostArtifactRef {
  artifact_id : String
  relative_path : String
  sha256_digest : String
  required : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct K15OffhostBundle {
  bundle_version : String
  workspace_id : String
  initial_holder : String
  event_head : Int64
  head_hash : String
  holder : String
  holder_epoch : Int64
  state_digest : String
  goals_digest : String
  workstreams_digest : String
  handoff_digest : String
  event_ids : Array[(Int64, String, String)]
  artifact_refs : Array[K15OffhostArtifactRef]
  metadata_fields : Array[(String, String)]
  envelope_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15RestoreOutcome {
  verified : Bool
  protected_use_allowed : Bool
  scratch_rebuilt : Bool
  restored_head : Int64
  restored_views : K15MaterializedViews?
  failure_reasons : Array[String]
}

///|
fn k15f_bundle_canonical(
  bundle_version : String,
  workspace_id : String,
  initial_holder : String,
  event_head : Int64,
  head_hash : String,
  holder : String,
  holder_epoch : Int64,
  state_digest : String,
  goals_digest : String,
  workstreams_digest : String,
  handoff_digest : String,
  event_ids : Array[(Int64, String, String)],
  artifact_refs : Array[K15OffhostArtifactRef],
  metadata_fields : Array[(String, String)],
) -> String {
  let ev_arr : Array[String] = []
  for item in event_ids {
    ev_arr.push(
      json_kv_obj([
        ("seq", item.0.to_string()),
        ("op_id", json_quote(item.1)),
        ("event_hash", json_quote(item.2)),
      ]),
    )
  }
  let art_arr : Array[String] = []
  for a in artifact_refs {
    art_arr.push(
      json_kv_obj([
        ("artifact_id", json_quote(a.artifact_id)),
        ("relative_path", json_quote(a.relative_path)),
        ("sha256_digest", json_quote(a.sha256_digest)),
        ("required", k15f_bool_json(a.required)),
      ]),
    )
  }
  let meta_arr : Array[String] = []
  for kv in metadata_fields {
    meta_arr.push(
      json_kv_obj([("k", json_quote(kv.0)), ("v", json_quote(kv.1))]),
    )
  }
  json_kv_obj([
    ("bundle_version", json_quote(bundle_version)),
    ("workspace_id", json_quote(workspace_id)),
    ("initial_holder", json_quote(initial_holder)),
    ("event_head", event_head.to_string()),
    ("head_hash", json_quote(head_hash)),
    ("holder", json_quote(holder)),
    ("holder_epoch", holder_epoch.to_string()),
    ("state_digest", json_quote(state_digest)),
    ("goals_digest", json_quote(goals_digest)),
    ("workstreams_digest", json_quote(workstreams_digest)),
    ("handoff_digest", json_quote(handoff_digest)),
    ("event_ids", k15f_json_raw_array(ev_arr)),
    ("artifact_refs", k15f_json_raw_array(art_arr)),
    ("metadata_fields", k15f_json_raw_array(meta_arr)),
  ])
}

///|
fn k15f_validate_allowlisted_fields(
  workspace_id : String,
  artifact_refs : Array[K15OffhostArtifactRef],
  metadata_fields : Array[(String, String)],
) -> Result[Unit, DreamscapeError] {
  if workspace_id.length() == 0 || k15f_contains_secret_value(workspace_id) {
    return Err(AuthorizationDenied("invalid or secret-bearing workspace_id"))
  }
  for kv in metadata_fields {
    let key = kv.0
    let val = kv.1
    if k15f_is_secret_key(key) {
      return Err(
        AuthorizationDenied(
          "secret-bearing metadata field rejected from off-host export: field=" +
          key,
        ),
      )
    }
    if !k15f_is_allowlisted_metadata_key(key) {
      return Err(
        AuthorizationDenied(
          "non-allowlisted metadata field rejected from off-host export: field=" +
          key,
        ),
      )
    }
    if k15f_contains_secret_value(val) {
      return Err(
        AuthorizationDenied(
          "secret-bearing value rejected from off-host export: field=" + key,
        ),
      )
    }
  }
  for a in artifact_refs {
    if a.artifact_id.length() == 0 ||
      a.sha256_digest.length() == 0 ||
      !is_safe_relative_path(a.relative_path) {
      return Err(
        InvalidInput(
          "invalid artifact reference in off-host bundle: artifact_id=" +
          a.artifact_id,
        ),
      )
    }
    if k15f_is_secret_artifact_name(a.artifact_id) ||
      k15f_is_secret_artifact_name(a.relative_path) ||
      k15f_contains_secret_value(a.artifact_id) ||
      k15f_contains_secret_value(a.relative_path) ||
      k15f_contains_secret_value(a.sha256_digest) {
      return Err(
        AuthorizationDenied(
          "secret-bearing artifact reference rejected from off-host export",
        ),
      )
    }
  }
  Ok(())
}

///|
/// SRC-049: Verify durable SSD history and referenced source artifacts, reject any
/// non-allowlisted or secret-bearing field, and export an off-host bundle containing
/// ONLY paths, hashes, and IDs.
pub fn export_k15_offhost_bundle(
  log : K15EventLog,
  initial_holder : String,
  ssd_root : String,
  workspace_id : String,
  artifact_candidates : Array[K15OffhostArtifactRef],
  extra_metadata : Array[(String, String)],
) -> Result[K15OffhostBundle, DreamscapeError] {
  if ssd_root.length() == 0 {
    return Err(InvalidInput("ssd_root must be non-empty"))
  }
  match k15f_validate_allowlisted_fields(workspace_id, artifact_candidates, extra_metadata) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let views = match replay_k15_views(log.events, initial_holder) {
    Err(e) => return Err(e)
    Ok(v) => v
  }

  // Verify every referenced artifact exists on SSD and matches its SHA-256 digest
  let verified_refs : Array[K15OffhostArtifactRef] = []
  for cand in artifact_candidates {
    let full = path_join(ssd_root, cand.relative_path)
    if !is_file(full) {
      return Err(
        CorruptStorage(
          "missing SSD source artifact during export: " + cand.relative_path,
        ),
      )
    }
    let content = match read_file_text(full) {
      Err(e) => return Err(e)
      Ok(txt) => txt
    }
    let actual_digest = sha256_hex(content)
    if !constant_time_eq_str(actual_digest, cand.sha256_digest) {
      return Err(
        CorruptStorage(
          "SSD source artifact digest mismatch during export: " +
          cand.relative_path,
        ),
      )
    }
    verified_refs.push(cand)
  }

  // Record ONLY event IDs and hashes (zero log bodies or raw payloads!)
  let event_ids : Array[(Int64, String, String)] = []
  for ev in log.events {
    event_ids.push((ev.seq, ev.op_id, ev.event_hash))
  }

  // Sort metadata by key deterministically
  let meta_map : Map[String, String] = Map([])
  let meta_keys : Array[String] = []
  for kv in extra_metadata {
    if !k15f_str_array_contains(meta_keys, kv.0) {
      meta_keys.push(kv.0)
    }
    meta_map[kv.0] = kv.1
  }
  let sorted_meta : Array[(String, String)] = []
  for k in k15f_sort_strings(meta_keys) {
    match meta_map.get(k) {
      Some(v) => sorted_meta.push((k, v))
      None => ()
    }
  }

  let bundle_version = "k15-offhost-v1"
  let canonical = k15f_bundle_canonical(
    bundle_version,
    workspace_id,
    initial_holder,
    views.head_seq,
    views.head_hash,
    views.holder,
    views.holder_epoch,
    views.state_digest,
    views.goals_digest,
    views.workstreams_digest,
    views.handoff_digest,
    event_ids,
    verified_refs,
    sorted_meta,
  )
  let envelope_digest = sha256_hex(canonical)

  Ok({
    bundle_version,
    workspace_id,
    initial_holder,
    event_head: views.head_seq,
    head_hash: views.head_hash,
    holder: views.holder,
    holder_epoch: views.holder_epoch,
    state_digest: views.state_digest,
    goals_digest: views.goals_digest,
    workstreams_digest: views.workstreams_digest,
    handoff_digest: views.handoff_digest,
    event_ids,
    artifact_refs: verified_refs,
    metadata_fields: sorted_meta,
    envelope_digest,
  })
}

///|
/// SRC-049: Verify an off-host recovery bundle, all referenced SSD source artifacts,
/// and durable SSD event history after RAM scratch loss.
/// Blocks protected use whenever ANY artifact is missing/corrupt, the envelope is tampered,
/// a secret-bearing field is present, or replayed views diverge from the bundle digests.
pub fn verify_and_restore_offhost_bundle(
  bundle : K15OffhostBundle,
  ssd_root : String,
  durable_events : Array[K15LogEvent],
  scratch_lost : Bool,
) -> K15RestoreOutcome {
  let failures : Array[String] = []

  // 1. Re-check allowlist & secret-free guarantee
  match
    k15f_validate_allowlisted_fields(
      bundle.workspace_id,
      bundle.artifact_refs,
      bundle.metadata_fields,
    ) {
    Err(e) => failures.push("allowlist_violation:" + e.message())
    Ok(_) => ()
  }

  // 2. Verify envelope digest (catches corrupt or tampered envelope)
  let recomputed_env = sha256_hex(
    k15f_bundle_canonical(
      bundle.bundle_version,
      bundle.workspace_id,
      bundle.initial_holder,
      bundle.event_head,
      bundle.head_hash,
      bundle.holder,
      bundle.holder_epoch,
      bundle.state_digest,
      bundle.goals_digest,
      bundle.workstreams_digest,
      bundle.handoff_digest,
      bundle.event_ids,
      bundle.artifact_refs,
      bundle.metadata_fields,
    ),
  )
  if !constant_time_eq_str(recomputed_env, bundle.envelope_digest) {
    failures.push("corrupt_envelope:envelope_digest_mismatch")
  }

  // 3. Verify every registered SSD source artifact exists and matches its SHA-256 digest
  for ref_item in bundle.artifact_refs {
    if !is_safe_relative_path(ref_item.relative_path) {
      failures.push("unsafe_artifact_path:" + ref_item.artifact_id)
      continue
    }
    let full = path_join(ssd_root, ref_item.relative_path)
    if !is_file(full) {
      failures.push("missing_source_artifact:" + ref_item.relative_path)
      continue
    }
    match read_file_text(full) {
      Err(_) => failures.push("unreadable_source_artifact:" + ref_item.relative_path)
      Ok(txt) => {
        let actual = sha256_hex(txt)
        if !constant_time_eq_str(actual, ref_item.sha256_digest) {
          failures.push("corrupt_source_artifact:" + ref_item.relative_path)
        }
      }
    }
  }

  // 4. Replay durable SSD event history & verify exact event head, hashes, and view digests
  let mut restored_views : K15MaterializedViews? = None
  match replay_k15_views(durable_events, bundle.initial_holder) {
    Err(e) => failures.push("durable_event_replay_failed:" + e.message())
    Ok(views) => {
      if views.head_seq != bundle.event_head {
        failures.push(
          "event_head_mismatch:bundle=" +
          bundle.event_head.to_string() +
          ",replayed=" +
          views.head_seq.to_string(),
        )
      }
      if !constant_time_eq_str(views.head_hash, bundle.head_hash) {
        failures.push("head_hash_mismatch")
      }
      if views.holder != bundle.holder || views.holder_epoch != bundle.holder_epoch {
        failures.push("holder_epoch_mismatch")
      }
      if durable_events.length() != bundle.event_ids.length() {
        failures.push("event_count_mismatch")
      } else {
        for i = 0; i < durable_events.length(); i = i + 1 {
          let ev = durable_events[i]
          let bid = bundle.event_ids[i]
          if ev.seq != bid.0 ||
            ev.op_id != bid.1 ||
            !constant_time_eq_str(ev.event_hash, bid.2) {
            failures.push("event_id_or_hash_mismatch_at_seq:" + ev.seq.to_string())
            break
          }
        }
      }
      if !constant_time_eq_str(views.state_digest, bundle.state_digest) ||
        !constant_time_eq_str(views.goals_digest, bundle.goals_digest) ||
        !constant_time_eq_str(views.workstreams_digest, bundle.workstreams_digest) ||
        !constant_time_eq_str(views.handoff_digest, bundle.handoff_digest) {
        failures.push("canonical_view_digest_mismatch")
      }
      if failures.length() == 0 {
        restored_views = Some(views)
      }
    }
  }

  let ok = failures.length() == 0
  {
    verified: ok,
    protected_use_allowed: ok,
    scratch_rebuilt: ok && scratch_lost,
    restored_head: if ok { bundle.event_head } else { 0L },
    restored_views,
    failure_reasons: failures,
  }
}

///|
/// SRC-049: Gate protected use on a fully verified restore outcome.
pub fn require_verified_restore(
  outcome : K15RestoreOutcome,
) -> Result[K15MaterializedViews, DreamscapeError] {
  if !outcome.verified || !outcome.protected_use_allowed {
    return Err(
      AdmissionDenied(
        "protected use blocked: unverified or incomplete restore (" +
        outcome.failure_reasons.length().to_string() +
        " failure(s))",
      ),
    )
  }
  match outcome.restored_views {
    Some(v) => Ok(v)
    None =>
      Err(AdmissionDenied("protected use blocked: restored views unavailable"))
  }
}

// ============================================================================
// SRC-050: Versioned Brief & Channel Delegation
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum K15DelegationMode {
  ReadOnly
  WriteScoped
}

///|
fn k15f_delegation_mode_label(m : K15DelegationMode) -> String {
  match m {
    ReadOnly => "read_only"
    WriteScoped => "write_scoped"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct K15PinnedInput {
  input_id : String
  path : String
  digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15DelegationBriefSpec {
  dispatch_id : String
  brief_version : Int64
  lane_or_seat : String
  authorized_lanes : Array[String]
  mode : K15DelegationMode
  brief_path : String
  brief_text : String
  cited_fact_ids : Array[String]
  pinned_inputs : Array[K15PinnedInput]
  hard_rules : Array[String]
  declared_output_paths : Array[String]
  declared_done_path : String
  ruling_epoch : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct K15BoundDispatch {
  dispatch_id : String
  brief_version : Int64
  lane_or_seat : String
  mode : K15DelegationMode
  brief_path : String
  brief_digest : String
  pinned_inputs : Array[K15PinnedInput]
  hard_rules : Array[String]
  declared_output_paths : Array[String]
  declared_done_path : String
  dispatch_reference_only : String
  ruling_epoch : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct K15SubmittedArtifact {
  relative_path : String
  claimed_digest : String
  record_count : Int
}

///|
#derive(Eq, Debug)
pub(all) struct K15CompletionSubmission {
  dispatch_id : String
  brief_digest : String
  done_marker_path : String
  done_marker_dispatch_id : String
  done_marker_brief_digest : String
  artifacts : Array[K15SubmittedArtifact]
  verdict : String
}

///|
#derive(Eq, Debug)
pub(all) struct K15VerifiedOutput {
  relative_path : String
  sha256_digest : String
  record_count : Int
}

///|
#derive(Eq, Debug)
pub(all) struct K15CompletionCheckResult {
  completed : Bool
  withheld_reason : String
  requested_dispatch_id : String
  requested_brief_digest : String
  verdict : String
  verified_outputs : Array[K15VerifiedOutput]
  handback_lines : Array[String]
}

///|
/// SRC-050: Bind a delegated dispatch to a linted, versioned brief with pinned inputs,
/// explicit read/write mode, hard rules, and declared output & DONE paths.
/// Emits ONLY a compact linted brief reference (`dispatch_reference_only`) at dispatch.
pub fn bind_delegation_brief(
  spec : K15DelegationBriefSpec,
  fact_store : K15FactStore,
) -> Result[K15BoundDispatch, DreamscapeError] {
  if spec.dispatch_id.length() == 0 ||
    spec.brief_version <= 0L ||
    spec.lane_or_seat.length() == 0 ||
    spec.brief_text.length() == 0 {
    return Err(
      InvalidInput("dispatch_id, positive brief_version, lane_or_seat, and brief_text required"),
    )
  }
  if !k15f_str_array_contains(spec.authorized_lanes, spec.lane_or_seat) {
    return Err(
      AuthorizationDenied(
        "unauthorized delegation target lane/seat: " + spec.lane_or_seat,
      ),
    )
  }
  if !is_safe_relative_path(spec.brief_path) {
    return Err(
      WorkspaceScopeError("unsafe brief_path: " + spec.brief_path),
    )
  }
  if !is_safe_relative_path(spec.declared_done_path) {
    return Err(
      WorkspaceScopeError("unsafe declared_done_path: " + spec.declared_done_path),
    )
  }
  if spec.pinned_inputs.length() == 0 {
    return Err(InvalidInput("delegation brief requires at least one pinned input"))
  }
  for inp in spec.pinned_inputs {
    if inp.input_id.length() == 0 ||
      inp.path.length() == 0 ||
      inp.digest.length() == 0 {
      return Err(
        InvalidInput("pinned input requires non-empty input_id, path, and digest"),
      )
    }
  }
  if spec.hard_rules.length() == 0 {
    return Err(InvalidInput("delegation brief requires explicit hard_rules"))
  }
  if spec.declared_output_paths.length() == 0 {
    return Err(
      InvalidInput("delegation brief requires at least one declared output path"),
    )
  }
  for out_p in spec.declared_output_paths {
    if !is_safe_relative_path(out_p) {
      return Err(
        WorkspaceScopeError("unsafe declared output path: " + out_p),
      )
    }
  }
  if k15f_contains_secret_value(spec.brief_text) {
    return Err(
      AuthorizationDenied("delegation brief rejected: secret-bearing content detected"),
    )
  }

  // Enforce SRC-045 dead-fact & suppressed-claim linting on the brief before dispatch!
  let lint = lint_against_dead_facts(spec.brief_text, spec.cited_fact_ids, fact_store)
  if !lint.passed {
    return Err(
      AuthorityConflict(
        "delegation brief failed dead-fact lint with " +
        lint.violations.length().to_string() +
        " violation(s)",
      ),
    )
  }

  let inputs_json : Array[String] = []
  for inp in spec.pinned_inputs {
    inputs_json.push(
      json_kv_obj([
        ("input_id", json_quote(inp.input_id)),
        ("path", json_quote(inp.path)),
        ("digest", json_quote(inp.digest)),
      ]),
    )
  }
  let canonical_brief = json_kv_obj([
    ("dispatch_id", json_quote(spec.dispatch_id)),
    ("brief_version", spec.brief_version.to_string()),
    ("lane_or_seat", json_quote(spec.lane_or_seat)),
    ("mode", json_quote(k15f_delegation_mode_label(spec.mode))),
    ("brief_path", json_quote(spec.brief_path)),
    ("brief_text_sha256", json_quote(sha256_hex(spec.brief_text))),
    ("pinned_inputs", k15f_json_raw_array(inputs_json)),
    ("hard_rules", json_str_array(spec.hard_rules)),
    ("declared_output_paths", json_str_array(spec.declared_output_paths)),
    ("declared_done_path", json_quote(spec.declared_done_path)),
    ("ruling_epoch", spec.ruling_epoch.to_string()),
  ])
  let brief_digest = sha256_hex(canonical_brief)

  // Compact brief reference ONLY (never sends raw brief body at dispatch!)
  let dispatch_reference_only = "DISPATCH " +
    spec.dispatch_id +
    " v" +
    spec.brief_version.to_string() +
    " mode=" +
    k15f_delegation_mode_label(spec.mode) +
    " brief=" +
    spec.brief_path +
    " digest=" +
    brief_digest +
    " done=" +
    spec.declared_done_path

  Ok({
    dispatch_id: spec.dispatch_id,
    brief_version: spec.brief_version,
    lane_or_seat: spec.lane_or_seat,
    mode: spec.mode,
    brief_path: spec.brief_path,
    brief_digest,
    pinned_inputs: spec.pinned_inputs,
    hard_rules: spec.hard_rules,
    declared_output_paths: spec.declared_output_paths,
    declared_done_path: spec.declared_done_path,
    dispatch_reference_only,
    ruling_epoch: spec.ruling_epoch,
  })
}

///|
fn k15f_withhold_completion(
  dispatch : K15BoundDispatch,
  reason : String,
) -> K15CompletionCheckResult {
  {
    completed: false,
    withheld_reason: reason,
    requested_dispatch_id: dispatch.dispatch_id,
    requested_brief_digest: dispatch.brief_digest,
    verdict: "WITHHELD",
    verified_outputs: [],
    handback_lines: [
      "status=WITHHELD reason=" + reason,
      "requested_dispatch_id=" + dispatch.dispatch_id,
      "requested_brief_digest=" + dispatch.brief_digest,
    ],
  }
}

///|
/// SRC-050: Verify completion against the active bound dispatch:
/// - Rejects reports or DONE markers outside declared paths or bound to an earlier dispatch/digest.
/// - Reads and verifies SHA-256 digests of every declared output file and DONE marker on disk.
/// - Produces a structured hand-back of at most 8 lines recording path, digest, counts, and verdict.
pub fn verify_delegation_completion(
  dispatch : K15BoundDispatch,
  workspace_root : String,
  submission : K15CompletionSubmission,
) -> K15CompletionCheckResult {
  if submission.verdict.length() == 0 {
    return k15f_withhold_completion(dispatch, "empty_verdict")
  }
  if submission.dispatch_id != dispatch.dispatch_id ||
    !constant_time_eq_str(submission.brief_digest, dispatch.brief_digest) {
    return k15f_withhold_completion(
      dispatch,
      "dispatch_or_brief_digest_mismatch",
    )
  }

  // 1. Verify DONE marker path and identity (blocks stale or out-of-scope DONE files)
  if !is_safe_relative_path(submission.done_marker_path) ||
    submission.done_marker_path != dispatch.declared_done_path {
    return k15f_withhold_completion(
      dispatch,
      "done_marker_outside_declared_path",
    )
  }
  if submission.done_marker_dispatch_id != dispatch.dispatch_id ||
    !constant_time_eq_str(
      submission.done_marker_brief_digest,
      dispatch.brief_digest,
    ) {
    return k15f_withhold_completion(
      dispatch,
      "done_marker_bound_to_wrong_dispatch",
    )
  }
  let full_done = path_join(workspace_root, dispatch.declared_done_path)
  if !is_file(full_done) {
    return k15f_withhold_completion(dispatch, "done_marker_missing_on_disk")
  }
  let done_text = match read_file_text(full_done) {
    Err(_) => return k15f_withhold_completion(dispatch, "done_marker_unreadable")
    Ok(t) => t
  }
  if !k15f_contains_substr(done_text, dispatch.dispatch_id) ||
    !k15f_contains_substr(done_text, dispatch.brief_digest) {
    return k15f_withhold_completion(
      dispatch,
      "done_marker_content_missing_current_dispatch_identity",
    )
  }

  // 2. Verify every submitted artifact is within declared_output_paths (rejects out-of-scope outputs)
  let submitted_by_path : Map[String, K15SubmittedArtifact] = Map([])
  for art in submission.artifacts {
    if !is_safe_relative_path(art.relative_path) ||
      !k15f_str_array_contains(dispatch.declared_output_paths, art.relative_path) {
      return k15f_withhold_completion(
        dispatch,
        "output_outside_declared_path:" + art.relative_path,
      )
    }
    if art.record_count < 0 {
      return k15f_withhold_completion(dispatch, "negative_record_count")
    }
    submitted_by_path[art.relative_path] = art
  }

  // 3. Verify every declared output path is present on disk and matches its claimed SHA-256 digest
  let verified_outputs : Array[K15VerifiedOutput] = []
  let mut total_records = 0
  for decl_path in dispatch.declared_output_paths {
    let sub = match submitted_by_path.get(decl_path) {
      Some(s) => s
      None =>
        return k15f_withhold_completion(
          dispatch,
          "missing_declared_output:" + decl_path,
        )
    }
    let full_out = path_join(workspace_root, decl_path)
    if !is_file(full_out) {
      return k15f_withhold_completion(
        dispatch,
        "declared_output_missing_on_disk:" + decl_path,
      )
    }
    let content = match read_file_text(full_out) {
      Err(_) =>
        return k15f_withhold_completion(
          dispatch,
          "declared_output_unreadable:" + decl_path,
        )
      Ok(c) => c
    }
    let actual_digest = sha256_hex(content)
    if !constant_time_eq_str(actual_digest, sub.claimed_digest) {
      return k15f_withhold_completion(
        dispatch,
        "declared_output_digest_mismatch:" + decl_path,
      )
    }
    total_records = total_records + sub.record_count
    verified_outputs.push({
      relative_path: decl_path,
      sha256_digest: actual_digest,
      record_count: sub.record_count,
    })
  }

  // 4. Construct bounded hand-back of AT MOST 8 lines
  let handback : Array[String] = []
  handback.push(
    "dispatch=" +
    dispatch.dispatch_id +
    " v" +
    dispatch.brief_version.to_string() +
    " verdict=" +
    submission.verdict,
  )
  handback.push("brief_digest=" + dispatch.brief_digest)
  handback.push(
    "outputs=" +
    verified_outputs.length().to_string() +
    " total_records=" +
    total_records.to_string() +
    " done=" +
    dispatch.declared_done_path,
  )
  // Up to 4 individual output lines + 1 overflow summary line => strictly <= 8 lines total!
  let max_listed = if verified_outputs.length() <= 5 {
    verified_outputs.length()
  } else {
    4
  }
  for i = 0; i < max_listed; i = i + 1 {
    let vo = verified_outputs[i]
    handback.push(
      "out[" +
      i.to_string() +
      "]=" +
      vo.relative_path +
      " sha256=" +
      vo.sha256_digest +
      " count=" +
      vo.record_count.to_string(),
    )
  }
  if verified_outputs.length() > 5 {
    let remaining = verified_outputs.length() - 4
    handback.push("additional_verified_outputs=" + remaining.to_string())
  }

  {
    completed: true,
    withheld_reason: "",
    requested_dispatch_id: dispatch.dispatch_id,
    requested_brief_digest: dispatch.brief_digest,
    verdict: submission.verdict,
    verified_outputs,
    handback_lines: handback,
  }
}
