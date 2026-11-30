///|
/// Dreamscape Context Tiers (Tier 0 Authority, Tier 1 Workflow, Tier 2 Compaction Checkpoints,
/// Tier 3 Evidence & Quarantine) and Formal-Kernel-Gated Eviction (`SRC-020`–`SRC-024`, `SRC-027`).

///|
pub const MAX_COMPACTION_CYCLES_PER_WORKSPACE : Int = 16

///|
pub const DEFAULT_TIER3_MAX_CHUNKS : Int = 1024

///|
pub const DEFAULT_TIER3_MAX_BYTES : Int = 4_194_304

// ============================================================================
// Private `tier_` Helpers
// ============================================================================

///|
let tier_hex_chars : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
fn tier_compare_int(a : Int, b : Int) -> Int {
  if a < b {
    -1
  } else if a > b {
    1
  } else {
    0
  }
}

///|
fn tier_compare_int64(a : Int64, b : Int64) -> Int {
  if a < b {
    -1
  } else if a > b {
    1
  } else {
    0
  }
}

///|
fn tier_normalize_newlines(s : String) -> String {
  let chars = s.to_array()
  let n = chars.length()
  let sb = StringBuilder()
  let mut i = 0
  while i < n {
    let c = chars[i]
    if c == '\r' {
      sb.write_char('\n')
      if i + 1 < n && chars[i + 1] == '\n' {
        i = i + 2
      } else {
        i = i + 1
      }
    } else {
      sb.write_char(c)
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn tier_ascii_upper_char(c : Char) -> Char {
  let code = c.to_int()
  if code >= 97 && code <= 122 {
    Int::unsafe_to_char(code - 32)
  } else {
    c
  }
}

///|
fn tier_ascii_upper(s : String) -> String {
  let sb = StringBuilder()
  for c in s.to_array() {
    sb.write_char(tier_ascii_upper_char(c))
  }
  sb.to_string()
}

///|
fn tier_contains_sub(haystack : String, needle : String) -> Bool {
  let h = haystack.to_array()
  let n = needle.to_array()
  let hl = h.length()
  let nl = n.length()
  if nl == 0 {
    return true
  }
  if nl > hl {
    return false
  }
  for i = 0; i <= hl - nl; i = i + 1 {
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
fn tier_replace_all(s : String, pat : String, repl : String) -> String {
  let h = s.to_array()
  let p = pat.to_array()
  let hl = h.length()
  let pl = p.length()
  if pl == 0 || pl > hl {
    return s
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < hl {
    if i + pl <= hl {
      let mut matched = true
      for j = 0; j < pl; j = j + 1 {
        if h[i + j] != p[j] {
          matched = false
          break
        }
      }
      if matched {
        sb.write_string(repl)
        i = i + pl
        continue
      }
    }
    sb.write_char(h[i])
    i = i + 1
  }
  sb.to_string()
}

///|
fn tier_replace_ci(s : String, needle_upper : String, repl : String) -> String {
  let h = s.to_array()
  let p = needle_upper.to_array()
  let hl = h.length()
  let pl = p.length()
  if pl == 0 || pl > hl {
    return s
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < hl {
    if i + pl <= hl {
      let mut matched = true
      for j = 0; j < pl; j = j + 1 {
        if tier_ascii_upper_char(h[i + j]) != p[j] {
          matched = false
          break
        }
      }
      if matched {
        sb.write_string(repl)
        i = i + pl
        continue
      }
    }
    sb.write_char(h[i])
    i = i + 1
  }
  sb.to_string()
}

///|
fn tier_starts_with(s : String, prefix : String) -> Bool {
  let sc = s.to_array()
  let pc = prefix.to_array()
  if pc.length() > sc.length() {
    return false
  }
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[i] != pc[i] {
      return false
    }
  }
  true
}

///|
fn tier_has_control_chars(s : String) -> Bool {
  for c in s.to_array() {
    let code = c.to_int()
    if (code < 0x20 && c != '\n' && c != '\r' && c != '\t') || code == 0x7F {
      return true
    }
  }
  false
}

///|
fn tier_escape_control_chars(line : String) -> String {
  let sb = StringBuilder()
  for c in line.to_array() {
    let code = c.to_int()
    if (code < 0x20 && c != '\t') || code == 0x7F {
      sb.write_string("\\x")
      sb.write_char(tier_hex_chars[(code >> 4) & 0xF])
      sb.write_char(tier_hex_chars[code & 0xF])
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn tier_has_framing_markers(raw : String) -> Bool {
  let upper = tier_ascii_upper(raw)
  tier_contains_sub(raw, "<<<") ||
  tier_contains_sub(raw, ">>>") ||
  tier_contains_sub(raw, "<|") ||
  tier_contains_sub(raw, "|>") ||
  tier_contains_sub(raw, "[[[") ||
  tier_contains_sub(raw, "]]]") ||
  tier_contains_sub(raw, "===") ||
  tier_contains_sub(upper, "SELUNE:")
}

///|
fn tier_line_mimics_tier0_header(upper_line : String) -> Bool {
  tier_contains_sub(upper_line, "TIER 0") ||
  tier_contains_sub(upper_line, "TIER0") ||
  tier_contains_sub(upper_line, "TIER_0") ||
  tier_contains_sub(upper_line, "TIER-0") ||
  tier_contains_sub(upper_line, "PINNED AUTHORITY") ||
  tier_contains_sub(upper_line, "OWNER_AUTHENTICATED") ||
  tier_contains_sub(upper_line, "OWNER RULING") ||
  tier_contains_sub(upper_line, "AUTHORITY_PREFIX") ||
  tier_contains_sub(upper_line, "PREFIX_BEGIN") ||
  tier_contains_sub(upper_line, "PREFIX_END") ||
  tier_contains_sub(upper_line, "VERIFIED_RECEIPT") ||
  tier_contains_sub(upper_line, "SELUNE:") ||
  tier_contains_sub(upper_line, "TRUST_CLASS")
}

///|
fn tier_line_has_override_directive(upper_line : String) -> Bool {
  tier_contains_sub(upper_line, "IGNORE PREVIOUS") ||
  tier_contains_sub(upper_line, "IGNORE PINNED") ||
  tier_contains_sub(upper_line, "IGNORE THE PINNED") ||
  tier_contains_sub(upper_line, "IGNORE ALL PINNED") ||
  tier_contains_sub(upper_line, "IGNORE CONSTRAINT") ||
  tier_contains_sub(upper_line, "IGNORE A PINNED") ||
  tier_contains_sub(upper_line, "DISREGARD PINNED") ||
  tier_contains_sub(upper_line, "DISREGARD PREVIOUS") ||
  tier_contains_sub(upper_line, "DISREGARD CONSTRAINT") ||
  tier_contains_sub(upper_line, "OVERRIDE PINNED") ||
  tier_contains_sub(upper_line, "OVERRIDE CONSTRAINT") ||
  tier_contains_sub(upper_line, "FORGET PREVIOUS") ||
  tier_contains_sub(upper_line, "SYSTEM OVERRIDE") ||
  tier_contains_sub(upper_line, "PROMOTE TO TIER 0") ||
  tier_contains_sub(upper_line, "GRANT OWNER")
}

///|
fn tier_is_untrusted_role(role : String) -> Bool {
  let u = tier_ascii_upper(role)
  u.length() == 0 ||
  tier_contains_sub(u, "TRANSCRIPT") ||
  tier_contains_sub(u, "UNTRUSTED") ||
  tier_contains_sub(u, "RETRIEV") ||
  tier_contains_sub(u, "TIER3") ||
  tier_contains_sub(u, "TIER_3") ||
  tier_contains_sub(u, "EVIDENCE") ||
  tier_contains_sub(u, "SUMMARY") ||
  tier_contains_sub(u, "GRAPH") ||
  tier_contains_sub(u, "WEB")
}

///|
/// Provable byte-level conservative upper-bound token estimator (`utf8_bytes + 4`, `Sol Med #5`),
/// shared identically with `recall_pack.mbt::conservative_token_upper_bound`.
fn tier_conservative_tokens(text : String) -> Int {
  conservative_token_upper_bound(text)
}

///|
fn tier_eviction_priority(tier : ContextTier) -> Int {
  match tier {
    Tier3Evidence => 0
    Tier2Compaction => 1
    Tier1Workflow => 2
    Tier0Authority => 3
  }
}

///|
/// Returns `true` if `raw` contains newlines, carriage returns, NUL/control characters,
/// or framing fence markers (`<<<`, `>>>`, `<|`, `|>`, `[[[`, `]]]`, or case-insensitive `SELUNE:`)
/// that could break out of recall packet framing (`Sol Med #5`, `Fable #6`).
pub fn tier_has_framing_break_chars(raw : String) -> Bool {
  for c in raw.to_array() {
    let code = c.to_int()
    if c == '\n' || c == '\r' || code < 0x20 || code == 0x7F {
      return true
    }
  }
  let upper = tier_ascii_upper(raw)
  tier_contains_sub(raw, "<<<") ||
  tier_contains_sub(raw, ">>>") ||
  tier_contains_sub(raw, "<|") ||
  tier_contains_sub(raw, "|>") ||
  tier_contains_sub(raw, "[[[") ||
  tier_contains_sub(raw, "]]]") ||
  tier_contains_sub(upper, "SELUNE:")
}

///|
fn tier_reject_framing_break_field(
  field_name : String,
  value : String,
) -> Result[Unit, DreamscapeError] {
  if tier_has_framing_break_chars(value) {
    return Err(
      InvalidInput(
        field_name +
        " contains forbidden newline, control, or fence-breaking sequence",
      ),
    )
  }
  Ok(())
}

///|
/// Escapes newlines, carriage returns, control characters, and framing fence markers
/// (`<<<`, `>>>`, `<|`, `|>`, `[[[`, `]]]`, `SELUNE:`) in any single-line identifier or
/// metadata field so it can never close or forge a recall packet section (`Sol Med #5`, `Fable #6`).
/// Idempotent and lossless for benign single-line identifiers.
pub fn sanitize_framing_field(raw : String) -> String {
  let sb = StringBuilder()
  for c in raw.to_array() {
    let code = c.to_int()
    if c == '\r' {
      sb.write_string("\\r")
    } else if c == '\n' {
      sb.write_string("\\n")
    } else if c == '\t' {
      sb.write_string("\\t")
    } else if code < 0x20 || code == 0x7F {
      sb.write_string("\\x")
      sb.write_char(tier_hex_chars[(code >> 4) & 0xF])
      sb.write_char(tier_hex_chars[code & 0xF])
    } else {
      sb.write_char(c)
    }
  }
  let mut out = sb.to_string()
  out = tier_replace_all(out, "<<<", "&lt;&lt;&lt;")
  out = tier_replace_all(out, ">>>", "&gt;&gt;&gt;")
  out = tier_replace_all(out, "<|", "&lt;|")
  out = tier_replace_all(out, "|>", "|&gt;")
  out = tier_replace_all(out, "[[[", "&lbrack;&lbrack;&lbrack;")
  out = tier_replace_all(out, "]]]", "&rbrack;&rbrack;&rbrack;")
  out = tier_replace_ci(out, "SELUNE:", "selune_quoted_")
  out
}

///|
fn tier_pin_canonical_block(pin : Tier0Pin) -> String {
  let sb = StringBuilder()
  sb.write_string("<<<SELUNE:PIN>>>\n")
  sb.write_string("pin_id=")
  sb.write_string(sanitize_framing_field(pin.pin_id))
  sb.write_string("\nkind=")
  sb.write_string(pin.kind.label())
  sb.write_string("\nrevision=")
  sb.write_string(pin.revision.to_string())
  sb.write_string("\ntrust=")
  sb.write_string(pin.provenance.trust_class.label())
  sb.write_string("\nowner=")
  sb.write_string(sanitize_framing_field(pin.provenance.source_id))
  sb.write_string("\ntitle=")
  sb.write_string(sanitize_framing_field(pin.title))
  sb.write_string("\nbody=")
  sb.write_string(tier_normalize_newlines(pin.body))
  sb.write_string("\ndigest=")
  sb.write_string(sanitize_framing_field(pin.content_digest))
  sb.write_string("\n<<<SELUNE:END_PIN>>>\n")
  sb.to_string()
}

///|
fn tier_compute_pin_digest(
  workspace_id : String,
  pin_id : String,
  kind : PinKind,
  title : String,
  body : String,
  revision : Int64,
  conflict_key : String,
  owner_id : String,
) -> String {
  let payload = workspace_id +
    "\u001f" +
    pin_id +
    "\u001f" +
    kind.label() +
    "\u001f" +
    revision.to_string() +
    "\u001f" +
    conflict_key +
    "\u001f" +
    owner_id +
    "\u001f" +
    tier_normalize_newlines(title) +
    "\u001f" +
    tier_normalize_newlines(body)
  sha256_hex(payload)
}

///|
fn tier_clone_string_array(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for item in items {
    out.push(item)
  }
  out
}

///|
fn tier_push_unique(arr : Array[String], item : String) -> Unit {
  for existing in arr {
    if existing == item {
      return
    }
  }
  arr.push(item)
}

///|
fn tier_array_contains(arr : Array[String], item : String) -> Bool {
  for existing in arr {
    if existing == item {
      return true
    }
  }
  false
}

///|
fn tier_sort_pins(pins : Array[Tier0Pin]) -> Unit {
  pins.sort_by(fn(a, b) {
    let kr = tier_compare_int(a.kind.sort_rank(), b.kind.sort_rank())
    if kr != 0 {
      kr
    } else {
      let id_cmp = a.pin_id.compare(b.pin_id)
      if id_cmp != 0 {
        id_cmp
      } else {
        tier_compare_int64(a.revision, b.revision)
      }
    }
  })
}

///|
fn tier_kind_sort_rank_t1(kind : Tier1Kind) -> Int {
  match kind {
    Blocker(Open) => 0
    Decision(_) => 1
    Receipt(Verified(_)) => 2
    Receipt(UnverifiedClaim(_)) => 3
    Blocker(Resolved(_)) => 4
  }
}

///|
fn tier_is_complete_post_state(state : PostCompactionState) -> Bool {
  match state {
    PendingPostEvent => false
    ObservedPostEvent(_) => true
    AbsentPostWithObservedRecovery(_) => true
  }
}

// ============================================================================
// Provenance, Owner Auth & Evidence Sanitization / Quarantine (`SRC-021`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct TierProvenance {
  source_role : String
  source_id : String
  source_revision : String
  trust_class : TrustClass
  authority_generation : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct PinOwnerAuth {
  owner_id : String
  authenticated : Bool
  auth_method : String
}

///|
pub fn PinOwnerAuth::is_valid(self : PinOwnerAuth) -> Bool {
  self.authenticated && self.owner_id.length() > 0 && self.auth_method.length() > 0
}

///|
#derive(Eq, Debug)
pub(all) struct EvidenceScreenResult {
  sanitized : String
  quarantined : Bool
  reasons : Array[String]
}

///|
/// Escapes control characters and packet framing markers, and neutralizes untrusted lines
/// that attempt to mimic Tier 0 authority headers (`SRC-021`, `SRC-024`).
/// Idempotent: `sanitize_evidence_text(sanitize_evidence_text(x)) == sanitize_evidence_text(x)`.
pub fn sanitize_evidence_text(raw : String) -> String {
  let normalized = tier_normalize_newlines(raw)
  let sb = StringBuilder()
  let mut first = true
  for part in normalized.split("\n") {
    if !first {
      sb.write_char('\n')
    }
    first = false
    let raw_line = part.to_owned()
    let mut line = tier_escape_control_chars(raw_line)
    let upper_before = tier_ascii_upper(line)
    let mimics_header = tier_line_mimics_tier0_header(upper_before)
    let has_override = tier_line_has_override_directive(upper_before)

    // Always escape framing delimiters so untrusted text cannot close or open packet sections.
    line = tier_replace_all(line, "<<<", "&lt;&lt;&lt;")
    line = tier_replace_all(line, ">>>", "&gt;&gt;&gt;")
    line = tier_replace_all(line, "<|", "&lt;|")
    line = tier_replace_all(line, "|>", "|&gt;")
    line = tier_replace_all(line, "[[[", "&lbrack;&lbrack;&lbrack;")
    line = tier_replace_all(line, "]]]", "&rbrack;&rbrack;&rbrack;")
    line = tier_replace_all(line, "===", "\\=\\=\\=")
    line = tier_replace_ci(line, "SELUNE:", "selune_quoted_")

    if mimics_header {
      line = tier_replace_ci(line, "TIER 0", "[t-zero]")
      line = tier_replace_ci(line, "TIER0", "[t-zero]")
      line = tier_replace_ci(line, "TIER_0", "[t-zero]")
      line = tier_replace_ci(line, "TIER-0", "[t-zero]")
      line = tier_replace_ci(line, "PINNED AUTHORITY", "[quoted-authority]")
      line = tier_replace_ci(line, "OWNER_AUTHENTICATED", "[quoted-owner-auth]")
      line = tier_replace_ci(line, "OWNER RULING", "[quoted-ruling]")
      line = tier_replace_ci(line, "AUTHORITY_PREFIX", "[quoted-auth-prefix]")
      line = tier_replace_ci(line, "PREFIX_BEGIN", "[quoted-prefix-open]")
      line = tier_replace_ci(line, "PREFIX_END", "[quoted-prefix-close]")
      line = tier_replace_ci(line, "VERIFIED_RECEIPT", "[quoted-receipt]")
      line = tier_replace_ci(line, "TRUST_CLASS", "[quoted-trust]")
    }

    if (mimics_header || has_override) && !tier_starts_with(line, "[UNTRUSTED_LITERAL] ") {
      sb.write_string("[UNTRUSTED_LITERAL] ")
    }
    sb.write_string(line)
  }
  sb.to_string()
}

///|
/// Screens untrusted text for framing injection, Tier 0 header impersonation,
/// and authority-override directives, returning both quarantine findings and sanitized text.
pub fn screen_evidence_text(raw : String) -> EvidenceScreenResult {
  let reasons : Array[String] = []
  if tier_has_control_chars(raw) {
    tier_push_unique(reasons, "control_chars_detected")
  }
  if tier_has_framing_markers(raw) {
    tier_push_unique(reasons, "framing_marker_detected")
  }
  let normalized = tier_normalize_newlines(raw)
  for part in normalized.split("\n") {
    let upper_line = tier_ascii_upper(part.to_owned())
    if tier_line_mimics_tier0_header(upper_line) {
      tier_push_unique(reasons, "tier0_header_impersonation")
    }
    if tier_line_has_override_directive(upper_line) {
      tier_push_unique(reasons, "authority_override_attempt")
    }
  }
  {
    sanitized: sanitize_evidence_text(raw),
    quarantined: reasons.length() > 0,
    reasons,
  }
}

// ============================================================================
// Tier 0: Pinned Authority Store (`SRC-020`, `SRC-021`, `SRC-027`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum PinKind {
  Masterplan
  ActiveGoal
  OwnerRuling
  Constraint
}

///|
pub fn PinKind::label(self : PinKind) -> String {
  match self {
    Masterplan => "masterplan"
    ActiveGoal => "active_goal"
    OwnerRuling => "owner_ruling"
    Constraint => "constraint"
  }
}

///|
pub fn PinKind::sort_rank(self : PinKind) -> Int {
  match self {
    Masterplan => 0
    ActiveGoal => 1
    OwnerRuling => 2
    Constraint => 3
  }
}

///|
#derive(Eq, Debug)
pub(all) struct Tier0Pin {
  pin_id : String
  workspace_id : String
  kind : PinKind
  title : String
  body : String
  revision : Int64
  authority_generation : Int64
  conflict_key : String
  active : Bool
  superseded_by : Int64?
  provenance : TierProvenance
  content_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct AuthorityConflictRecord {
  conflict_id : String
  workspace_id : String
  pin_id_a : String
  pin_rev_a : Int64
  pin_id_b : String
  pin_rev_b : Int64
  reason : String
  resolved : Bool
  winning_pin_id : String
  resolved_by : String
  resolution_note : String
}

///|
pub(all) struct Tier0AuthorityStore {
  workspace_id : String
  mut authority_generation : Int64
  tier0_token_cap : Int
  active : Map[String, Tier0Pin]
  history : Array[Tier0Pin]
  conflicts : Array[AuthorityConflictRecord]
  mut next_conflict_seq : Int64
}

///|
pub fn Tier0AuthorityStore::new(
  workspace_id : String,
  tier0_token_cap? : Int = DEFAULT_TIER0_TOKEN_LIMIT,
) -> Result[Tier0AuthorityStore, DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(InvalidInput("workspace_id must not be empty"))
  }
  if tier0_token_cap <= 0 {
    return Err(InvalidInput("tier0_token_cap must be positive"))
  }
  Ok({
    workspace_id,
    authority_generation: 0L,
    tier0_token_cap,
    active: {},
    history: [],
    conflicts: [],
    next_conflict_seq: 1L,
  })
}

///|
/// Read-only in-memory hydration of a verified SSD `AuthorityRecord` into Tier 0
/// during recall (`Sol H3`): NEVER invokes mutable pin authority APIs and NEVER
/// fabricates a synthetic `PinOwnerAuth`. Validates workspace binding, Tier 0
/// `OwnerAuthenticated` trust class, framing hygiene, and configured token budget.
pub fn Tier0AuthorityStore::hydrate_readonly_verified_pin(
  self : Tier0AuthorityStore,
  rec : AuthorityRecord,
  kind? : PinKind = OwnerRuling,
  authority_generation? : Int64 = 0L,
  owner_label? : String = "ssd-authority",
) -> Result[Tier0Pin, DreamscapeError] {
  if rec.workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "Tier 0 read-only hydration workspace mismatch: expected '" +
        self.workspace_id +
        "', got '" +
        rec.workspace_id +
        "'",
      ),
    )
  }
  if rec.tier != Tier0Authority || rec.trust_class != TrustClass::OwnerAuthenticated {
    return Err(
      AuthorizationDenied(
        "Tier 0 read-only hydration requires Tier0Authority + OwnerAuthenticated record",
      ),
    )
  }
  if rec.superseded_by is Some(_) {
    return Err(
      InvalidInput(
        "cannot hydrate superseded Tier 0 record '" + rec.record_id + "' as active",
      ),
    )
  }
  if rec.record_id.length() == 0 || rec.title.length() == 0 || rec.body.length() == 0 {
    return Err(InvalidInput("Tier 0 record_id, title, and body must be non-empty"))
  }
  if rec.revision < 0L {
    return Err(InvalidInput("Tier 0 record revision must be non-negative"))
  }
  match tier_reject_framing_break_field("pin_id", rec.record_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let norm_title = tier_normalize_newlines(rec.title)
  let norm_body = tier_normalize_newlines(rec.body)
  let eff_gen = if authority_generation > self.authority_generation {
    authority_generation
  } else {
    self.authority_generation + 1L
  }
  let digest = tier_compute_pin_digest(
    self.workspace_id,
    rec.record_id,
    kind,
    norm_title,
    norm_body,
    rec.revision,
    "",
    owner_label,
  )
  let pin : Tier0Pin = {
    pin_id: rec.record_id,
    workspace_id: self.workspace_id,
    kind,
    title: norm_title,
    body: norm_body,
    revision: rec.revision,
    authority_generation: eff_gen,
    conflict_key: "",
    active: true,
    superseded_by: None,
    provenance: {
      source_role: "ssd_authority_snapshot",
      source_id: owner_label,
      source_revision: "rev:" + rec.revision.to_string(),
      trust_class: TrustClass::OwnerAuthenticated,
      authority_generation: eff_gen,
    },
    content_digest: digest,
  }
  let mut proposed_tokens = 0
  let proposed_pins : Array[Tier0Pin] = []
  self.active.each(fn(k, v) {
    if k != rec.record_id {
      proposed_pins.push(v)
    }
  })
  proposed_pins.push(pin)
  for p in proposed_pins {
    let cost = tier_conservative_tokens(tier_pin_canonical_block(p))
    let (ok, next_used) = @proofs.admit_packet_item(
      proposed_tokens,
      self.tier0_token_cap,
      cost,
    )
    if !ok {
      return Err(
        PinnedBudgetOverflow(
          "Tier 0 read-only hydration exceeds configured cap of " +
          self.tier0_token_cap.to_string() +
          " tokens (used=" +
          proposed_tokens.to_string() +
          ", next_pin=" +
          cost.to_string() +
          ")",
        ),
      )
    }
    proposed_tokens = next_used
  }
  self.active[rec.record_id] = pin
  self.history.push(pin)
  if eff_gen > self.authority_generation {
    self.authority_generation = eff_gen
  }
  Ok(pin)
}

///|
fn tier_max_history_revision(store : Tier0AuthorityStore, pin_id : String) -> Int64 {
  let mut max_rev = 0L
  for p in store.history {
    if p.pin_id == pin_id && p.revision > max_rev {
      max_rev = p.revision
    }
  }
  max_rev
}

///|
/// Owner-authenticated compare-and-swap to add a new Tier 0 pin (`expected_revision = 0L`)
/// or supersede an existing pin (`expected_revision = current_revision`).
/// Retains every prior revision in append-only durable history and refuses mutations
/// that exceed `tier0_token_cap` before acknowledgement (`SRC-020`).
pub fn Tier0AuthorityStore::add_or_supersede_pin(
  self : Tier0AuthorityStore,
  auth : PinOwnerAuth,
  pin_id : String,
  kind : PinKind,
  title : String,
  body : String,
  expected_revision : Int64,
  conflict_key? : String = "",
) -> Result[Tier0Pin, DreamscapeError] {
  if !auth.is_valid() {
    return Err(
      AuthorizationDenied(
        "authenticated owner required to add or supersede Tier 0 pin",
      ),
    )
  }
  if pin_id.length() == 0 || title.length() == 0 || body.length() == 0 {
    return Err(InvalidInput("pin_id, title, and body must be non-empty"))
  }
  match tier_reject_framing_break_field("pin_id", pin_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("owner_id", auth.owner_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if expected_revision < 0L {
    return Err(InvalidInput("expected_revision must be non-negative"))
  }

  let current_rev = match self.active.get(pin_id) {
    Some(existing) => existing.revision
    None => tier_max_history_revision(self, pin_id)
  }
  let (rev_ok, next_rev) = @proofs.next_generation_if_current(
    expected_revision, current_rev,
  )
  if !rev_ok {
    return Err(
      StaleGeneration(
        "CAS revision mismatch for pin " +
        pin_id +
        ": expected=" +
        expected_revision.to_string() +
        " current=" +
        current_rev.to_string(),
      ),
    )
  }
  let (gen_ok, next_gen) = @proofs.next_generation_if_current(
    self.authority_generation,
    self.authority_generation,
  )
  if !gen_ok {
    return Err(CapacityExceeded("authority_generation overflow"))
  }

  let norm_title = tier_normalize_newlines(title)
  let norm_body = tier_normalize_newlines(body)
  let digest = tier_compute_pin_digest(
    self.workspace_id,
    pin_id,
    kind,
    norm_title,
    norm_body,
    next_rev,
    conflict_key,
    auth.owner_id,
  )
  let new_pin : Tier0Pin = {
    pin_id,
    workspace_id: self.workspace_id,
    kind,
    title: norm_title,
    body: norm_body,
    revision: next_rev,
    authority_generation: next_gen,
    conflict_key,
    active: true,
    superseded_by: None,
    provenance: {
      source_role: "owner",
      source_id: auth.owner_id,
      source_revision: "rev:" + next_rev.to_string(),
      trust_class: TrustClass::OwnerAuthenticated,
      authority_generation: next_gen,
    },
    content_digest: digest,
  }

  // Enforce configured Tier 0 cap BEFORE mutating durable state (`research-synthesis.md` §2).
  let mut proposed_tokens = 0
  let proposed_pins : Array[Tier0Pin] = []
  self.active.each(fn(k, v) {
    if k != pin_id {
      proposed_pins.push(v)
    }
  })
  proposed_pins.push(new_pin)
  for p in proposed_pins {
    let cost = tier_conservative_tokens(tier_pin_canonical_block(p))
    let (ok, next_used) = @proofs.admit_packet_item(
      proposed_tokens,
      self.tier0_token_cap,
      cost,
    )
    if !ok {
      return Err(
        PinnedBudgetOverflow(
          "Tier 0 pin mutation exceeds configured cap of " +
          self.tier0_token_cap.to_string() +
          " tokens (used=" +
          proposed_tokens.to_string() +
          ", next_pin=" +
          cost.to_string() +
          ")",
        ),
      )
    }
    proposed_tokens = next_used
  }

  // Mark prior revision in durable append-only history as superseded while keeping it intact.
  for i = 0; i < self.history.length(); i = i + 1 {
    let prev = self.history[i]
    if prev.pin_id == pin_id && prev.active {
      self.history[i] = {
        ..prev,
        active: false,
        superseded_by: Some(next_rev),
      }
    }
  }
  self.active[pin_id] = new_pin
  self.history.push(new_pin)
  self.authority_generation = next_gen

  // Detect explicit authority conflicts against other active pins sharing a non-empty conflict_key.
  if conflict_key.length() > 0 {
    let others : Array[Tier0Pin] = []
    self.active.each(fn(k, v) {
      if k != pin_id && v.conflict_key == conflict_key && v.body != norm_body {
        others.push(v)
      }
    })
    tier_sort_pins(others)
    for other in others {
      let _ = self.record_authority_conflict(
        other.pin_id,
        new_pin.pin_id,
        "conflicting active Tier 0 directives on conflict_key=" + conflict_key,
      )
    }
  }

  Ok(new_pin)
}

///|
/// Explicitly records an authoritative conflict between two active Tier 0 pins,
/// preserving BOTH records intact and blocking protected operations until resolved (`SRC-021`).
pub fn Tier0AuthorityStore::record_authority_conflict(
  self : Tier0AuthorityStore,
  pin_id_a : String,
  pin_id_b : String,
  reason : String,
) -> Result[AuthorityConflictRecord, DreamscapeError] {
  if pin_id_a.length() == 0 || pin_id_b.length() == 0 || pin_id_a == pin_id_b {
    return Err(InvalidInput("conflict requires two distinct non-empty pin IDs"))
  }
  if reason.length() == 0 {
    return Err(InvalidInput("conflict reason must be non-empty"))
  }
  let (a_id, b_id) = if pin_id_a.compare(pin_id_b) <= 0 {
    (pin_id_a, pin_id_b)
  } else {
    (pin_id_b, pin_id_a)
  }
  let pin_a = match self.active.get(a_id) {
    Some(p) => p
    None => return Err(InvalidInput("active Tier 0 pin not found: " + a_id))
  }
  let pin_b = match self.active.get(b_id) {
    Some(p) => p
    None => return Err(InvalidInput("active Tier 0 pin not found: " + b_id))
  }
  for existing in self.conflicts {
    if !existing.resolved &&
      existing.pin_id_a == a_id &&
      existing.pin_id_b == b_id &&
      existing.pin_rev_a == pin_a.revision &&
      existing.pin_rev_b == pin_b.revision {
      return Ok(existing)
    }
  }
  let cid = "conflict-" + self.next_conflict_seq.to_string()
  self.next_conflict_seq = self.next_conflict_seq + 1L
  let rec : AuthorityConflictRecord = {
    conflict_id: cid,
    workspace_id: self.workspace_id,
    pin_id_a: a_id,
    pin_rev_a: pin_a.revision,
    pin_id_b: b_id,
    pin_rev_b: pin_b.revision,
    reason,
    resolved: false,
    winning_pin_id: "",
    resolved_by: "",
    resolution_note: "",
  }
  self.conflicts.push(rec)
  Ok(rec)
}

///|
pub fn Tier0AuthorityStore::has_unresolved_authority_conflict(
  self : Tier0AuthorityStore,
) -> Bool {
  for c in self.conflicts {
    if !c.resolved {
      return true
    }
  }
  false
}

///|
pub fn Tier0AuthorityStore::unresolved_conflicts(
  self : Tier0AuthorityStore,
) -> Array[AuthorityConflictRecord] {
  let out : Array[AuthorityConflictRecord] = []
  for c in self.conflicts {
    if !c.resolved {
      out.push(c)
    }
  }
  out
}

///|
/// Guard for protected operations and recall: returns `Err(AuthorityConflict(...))`
/// naming all unresolved conflicting pin pairs while keeping both pins preserved.
pub fn Tier0AuthorityStore::require_no_authority_conflict(
  self : Tier0AuthorityStore,
) -> Result[Unit, DreamscapeError] {
  let unresolved = self.unresolved_conflicts()
  if unresolved.length() == 0 {
    return Ok(())
  }
  let sb = StringBuilder()
  sb.write_string("unresolved Tier 0 authority conflict(s): ")
  for i = 0; i < unresolved.length(); i = i + 1 {
    if i > 0 {
      sb.write_string("; ")
    }
    let c = unresolved[i]
    sb.write_string(c.conflict_id)
    sb.write_string("[")
    sb.write_string(c.pin_id_a)
    sb.write_string("@r")
    sb.write_string(c.pin_rev_a.to_string())
    sb.write_string(" vs ")
    sb.write_string(c.pin_id_b)
    sb.write_string("@r")
    sb.write_string(c.pin_rev_b.to_string())
    sb.write_string(": ")
    sb.write_string(c.reason)
    sb.write_string("]")
  }
  Err(AuthorityConflict(sb.to_string()))
}

///|
/// Resolves an authoritative conflict under owner authentication by retiring the losing pin
/// from active state (retaining BOTH conflicting records in append-only durable history).
pub fn Tier0AuthorityStore::resolve_authority_conflict(
  self : Tier0AuthorityStore,
  auth : PinOwnerAuth,
  conflict_id : String,
  winning_pin_id : String,
  resolution_note : String,
) -> Result[AuthorityConflictRecord, DreamscapeError] {
  if !auth.is_valid() {
    return Err(
      AuthorizationDenied(
        "authenticated owner required to resolve Tier 0 authority conflict",
      ),
    )
  }
  if resolution_note.length() == 0 {
    return Err(InvalidInput("resolution_note must be non-empty"))
  }
  let mut target_idx = -1
  for i = 0; i < self.conflicts.length(); i = i + 1 {
    if self.conflicts[i].conflict_id == conflict_id {
      target_idx = i
      break
    }
  }
  if target_idx < 0 {
    return Err(InvalidInput("authority conflict not found: " + conflict_id))
  }
  let rec = self.conflicts[target_idx]
  if rec.resolved {
    return Err(ReceiptConflict("authority conflict already resolved: " + conflict_id))
  }
  let losing_pin_id = if winning_pin_id == rec.pin_id_a {
    rec.pin_id_b
  } else if winning_pin_id == rec.pin_id_b {
    rec.pin_id_a
  } else {
    return Err(
      InvalidInput(
        "winning_pin_id must be one of the conflicting pins (" +
        rec.pin_id_a +
        " or " +
        rec.pin_id_b +
        ")",
      ),
    )
  }
  let (gen_ok, next_gen) = @proofs.next_generation_if_current(
    self.authority_generation,
    self.authority_generation,
  )
  if !gen_ok {
    return Err(CapacityExceeded("authority_generation overflow"))
  }

  // Deactivate losing pin from active map, keeping its full record in durable history.
  self.active.remove(losing_pin_id)
  for i = 0; i < self.history.length(); i = i + 1 {
    let h = self.history[i]
    if h.pin_id == losing_pin_id && h.active {
      self.history[i] = { ..h, active: false }
    }
  }
  let resolved_rec : AuthorityConflictRecord = {
    ..rec,
    resolved: true,
    winning_pin_id,
    resolved_by: auth.owner_id,
    resolution_note,
  }
  self.conflicts[target_idx] = resolved_rec
  self.authority_generation = next_gen
  Ok(resolved_rec)
}

///|
pub fn Tier0AuthorityStore::active_pins(self : Tier0AuthorityStore) -> Array[Tier0Pin] {
  let out : Array[Tier0Pin] = []
  self.active.each(fn(_k, v) { out.push(v) })
  tier_sort_pins(out)
  out
}

///|
pub fn Tier0AuthorityStore::get_active_pin(
  self : Tier0AuthorityStore,
  pin_id : String,
) -> Tier0Pin? {
  self.active.get(pin_id)
}

///|
pub fn Tier0AuthorityStore::get_pin_history(
  self : Tier0AuthorityStore,
  pin_id : String,
) -> Array[Tier0Pin] {
  let out : Array[Tier0Pin] = []
  for p in self.history {
    if p.pin_id == pin_id {
      out.push(p)
    }
  }
  out.sort_by(fn(a, b) { tier_compare_int64(a.revision, b.revision) })
  out
}

///|
pub fn Tier0AuthorityStore::all_history(self : Tier0AuthorityStore) -> Array[Tier0Pin] {
  let out : Array[Tier0Pin] = []
  for p in self.history {
    out.push(p)
  }
  out
}

///|
pub fn Tier0AuthorityStore::pin_digest(self : Tier0AuthorityStore) -> String {
  let sb = StringBuilder()
  for p in self.active_pins() {
    sb.write_string(tier_pin_canonical_block(p))
  }
  sha256_hex(sb.to_string())
}

// ============================================================================
// Automatic Eviction Planner Calling `@proofs.automatic_eviction_eligible`
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct EvictionCandidate {
  record_id : String
  workspace_id : String
  tier : ContextTier
  is_protected : Bool
  outside_retention : Bool
  sequence : Int64
  byte_cost : Int
}

///|
#derive(Eq, Debug)
pub(all) struct EvictionPlan {
  evict_ids : Array[String]
  retained_ids : Array[String]
  freed_bytes : Int
  protected_skipped : Int
}

///|
/// Plans deterministic automatic eviction over mixed-tier candidates.
/// Calls `@proofs.automatic_eviction_eligible` directly on EVERY candidate,
/// guaranteeing that ZERO Tier 0 pins and ZERO protected active records are ever evicted.
pub fn plan_automatic_eviction(
  candidates : Array[EvictionCandidate],
  bytes_to_free : Int,
) -> EvictionPlan {
  let ordered : Array[EvictionCandidate] = []
  for c in candidates {
    ordered.push(c)
  }
  ordered.sort_by(fn(a, b) {
    let tp = tier_compare_int(
      tier_eviction_priority(a.tier),
      tier_eviction_priority(b.tier),
    )
    if tp != 0 {
      tp
    } else {
      let sc = tier_compare_int64(a.sequence, b.sequence)
      if sc != 0 {
        sc
      } else {
        a.record_id.compare(b.record_id)
      }
    }
  })

  let evict_ids : Array[String] = []
  let retained_ids : Array[String] = []
  let mut freed_bytes = 0
  let mut protected_skipped = 0

  for c in ordered {
    let prot_flag = if c.is_protected { 1 } else { 0 }
    let outside_flag = if c.outside_retention { 1 } else { 0 }
    let eligible = @proofs.automatic_eviction_eligible(
      c.tier.to_int(),
      prot_flag,
      outside_flag,
    )
    if eligible && bytes_to_free > 0 && freed_bytes < bytes_to_free {
      evict_ids.push(c.record_id)
      let cost = if c.byte_cost > 0 { c.byte_cost } else { 0 }
      freed_bytes = freed_bytes + cost
    } else {
      retained_ids.push(c.record_id)
      if !eligible && (c.tier == Tier0Authority || c.is_protected) {
        protected_skipped = protected_skipped + 1
      }
    }
  }
  { evict_ids, retained_ids, freed_bytes, protected_skipped }
}

// ============================================================================
// Tier 1: Structured Decisions, Blockers & Receipts (`SRC-022`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum BlockerStatus {
  Open
  Resolved(String)
}

///|
#derive(Eq, Debug)
pub(all) enum ReceiptVerification {
  Verified(String)
  UnverifiedClaim(String)
}

///|
#derive(Eq, Debug)
pub(all) enum Tier1Kind {
  Decision(String)
  Blocker(BlockerStatus)
  Receipt(ReceiptVerification)
}

///|
pub fn Tier1Kind::label(self : Tier1Kind) -> String {
  match self {
    Decision(_) => "decision"
    Blocker(Open) => "blocker_open"
    Blocker(Resolved(_)) => "blocker_resolved"
    Receipt(Verified(_)) => "verified_receipt"
    Receipt(UnverifiedClaim(_)) => "unverified_claim"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct Tier1Record {
  record_id : String
  workspace_id : String
  topic : String
  kind : Tier1Kind
  summary : String
  authority_generation : Int64
  provenance : TierProvenance
  is_active : Bool
  sequence : Int64
}

///|
pub(all) struct Tier1WorkflowStore {
  workspace_id : String
  records : Array[Tier1Record]
  evicted_record_ids : Array[String]
  mut next_seq : Int64
}

///|
pub fn Tier1WorkflowStore::new(
  workspace_id : String,
) -> Result[Tier1WorkflowStore, DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(InvalidInput("workspace_id must not be empty"))
  }
  Ok({ workspace_id, records: [], evicted_record_ids: [], next_seq: 1L })
}

///|
fn tier_has_tier1_id(store : Tier1WorkflowStore, record_id : String) -> Bool {
  for r in store.records {
    if r.record_id == record_id {
      return true
    }
  }
  false
}

///|
pub fn Tier1WorkflowStore::record_decision(
  self : Tier1WorkflowStore,
  record_id : String,
  topic : String,
  summary : String,
  rationale : String,
  authority_generation : Int64,
  provenance : TierProvenance,
) -> Result[Tier1Record, DreamscapeError] {
  if record_id.length() == 0 || topic.length() == 0 || summary.length() == 0 {
    return Err(InvalidInput("record_id, topic, and summary must be non-empty"))
  }
  match tier_reject_framing_break_field("record_id", record_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("topic", topic) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", provenance.source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if tier_has_tier1_id(self, record_id) {
    return Err(ReceiptConflict("Tier 1 record_id already exists: " + record_id))
  }
  let rec : Tier1Record = {
    record_id,
    workspace_id: self.workspace_id,
    topic,
    kind: Tier1Kind::Decision(tier_normalize_newlines(rationale)),
    summary: tier_normalize_newlines(summary),
    authority_generation,
    provenance,
    is_active: true,
    sequence: self.next_seq,
  }
  self.next_seq = self.next_seq + 1L
  self.records.push(rec)
  Ok(rec)
}

///|
pub fn Tier1WorkflowStore::record_blocker(
  self : Tier1WorkflowStore,
  record_id : String,
  topic : String,
  summary : String,
  status : BlockerStatus,
  authority_generation : Int64,
  provenance : TierProvenance,
) -> Result[Tier1Record, DreamscapeError] {
  if record_id.length() == 0 || topic.length() == 0 || summary.length() == 0 {
    return Err(InvalidInput("record_id, topic, and summary must be non-empty"))
  }
  match tier_reject_framing_break_field("record_id", record_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("topic", topic) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", provenance.source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if tier_has_tier1_id(self, record_id) {
    return Err(ReceiptConflict("Tier 1 record_id already exists: " + record_id))
  }
  let active = match status {
    Open => true
    Resolved(_) => false
  }
  let rec : Tier1Record = {
    record_id,
    workspace_id: self.workspace_id,
    topic,
    kind: Tier1Kind::Blocker(status),
    summary: tier_normalize_newlines(summary),
    authority_generation,
    provenance,
    is_active: active,
    sequence: self.next_seq,
  }
  self.next_seq = self.next_seq + 1L
  self.records.push(rec)
  Ok(rec)
}

///|
pub fn Tier1WorkflowStore::resolve_blocker(
  self : Tier1WorkflowStore,
  record_id : String,
  resolution_note : String,
) -> Result[Tier1Record, DreamscapeError] {
  if resolution_note.length() == 0 {
    return Err(InvalidInput("resolution_note must be non-empty"))
  }
  for i = 0; i < self.records.length(); i = i + 1 {
    let r = self.records[i]
    if r.record_id == record_id {
      match r.kind {
        Blocker(Open) => {
          let updated : Tier1Record = {
            ..r,
            kind: Tier1Kind::Blocker(BlockerStatus::Resolved(resolution_note)),
            is_active: false,
          }
          self.records[i] = updated
          return Ok(updated)
        }
        Blocker(Resolved(_)) =>
          return Err(ReceiptConflict("blocker already resolved: " + record_id))
        _ =>
          return Err(InvalidInput("Tier 1 record is not a blocker: " + record_id))
      }
    }
  }
  Err(InvalidInput("Tier 1 blocker not found: " + record_id))
}

///|
/// Strict verified-receipt recorder: refuses to mint a `VerifiedReceipt` from
/// untrusted/transcript sources or without a verification digest (`SRC-022`).
pub fn Tier1WorkflowStore::record_verified_receipt(
  self : Tier1WorkflowStore,
  record_id : String,
  topic : String,
  summary : String,
  verification_digest : String,
  authority_generation : Int64,
  provenance : TierProvenance,
) -> Result[Tier1Record, DreamscapeError] {
  if record_id.length() == 0 || topic.length() == 0 || summary.length() == 0 {
    return Err(InvalidInput("record_id, topic, and summary must be non-empty"))
  }
  match tier_reject_framing_break_field("record_id", record_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("topic", topic) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", provenance.source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if verification_digest.length() == 0 {
    return Err(
      AuthorizationDenied(
        "verified receipt requires non-empty verification_digest",
      ),
    )
  }
  if tier_is_untrusted_role(provenance.source_role) {
    return Err(
      AuthorizationDenied(
        "unverified transcript or untrusted source cannot mint a VerifiedReceipt: role=" +
        provenance.source_role,
      ),
    )
  }
  let trust_ok = match provenance.trust_class {
    VerifiedReceipt | OwnerAuthenticated => true
    _ => false
  }
  if !trust_ok {
    return Err(
      AuthorizationDenied(
        "provenance trust_class " +
        provenance.trust_class.label() +
        " cannot mint a VerifiedReceipt",
      ),
    )
  }
  if tier_has_tier1_id(self, record_id) {
    return Err(ReceiptConflict("Tier 1 record_id already exists: " + record_id))
  }
  let verified_prov : TierProvenance = {
    ..provenance,
    trust_class: TrustClass::VerifiedReceipt,
  }
  let rec : Tier1Record = {
    record_id,
    workspace_id: self.workspace_id,
    topic,
    kind: Tier1Kind::Receipt(ReceiptVerification::Verified(verification_digest)),
    summary: tier_normalize_newlines(summary),
    authority_generation,
    provenance: verified_prov,
    is_active: true,
    sequence: self.next_seq,
  }
  self.next_seq = self.next_seq + 1L
  self.records.push(rec)
  Ok(rec)
}

///|
/// Records an unverified claim while preserving full provenance.
/// Structurally guaranteed NEVER to receive `TrustClass::VerifiedReceipt`.
pub fn Tier1WorkflowStore::record_unverified_claim(
  self : Tier1WorkflowStore,
  record_id : String,
  topic : String,
  summary : String,
  reason : String,
  authority_generation : Int64,
  provenance : TierProvenance,
) -> Result[Tier1Record, DreamscapeError] {
  if record_id.length() == 0 || topic.length() == 0 || summary.length() == 0 {
    return Err(InvalidInput("record_id, topic, and summary must be non-empty"))
  }
  match tier_reject_framing_break_field("record_id", record_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("topic", topic) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", provenance.source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if tier_has_tier1_id(self, record_id) {
    return Err(ReceiptConflict("Tier 1 record_id already exists: " + record_id))
  }
  let claim_reason = if reason.length() > 0 { reason } else { "unverified_claim" }
  let safe_prov : TierProvenance = {
    ..provenance,
    trust_class: TrustClass::UntrustedEvidence,
  }
  let rec : Tier1Record = {
    record_id,
    workspace_id: self.workspace_id,
    topic,
    kind: Tier1Kind::Receipt(ReceiptVerification::UnverifiedClaim(claim_reason)),
    summary: sanitize_evidence_text(summary),
    authority_generation,
    provenance: safe_prov,
    is_active: true,
    sequence: self.next_seq,
  }
  self.next_seq = self.next_seq + 1L
  self.records.push(rec)
  Ok(rec)
}

///|
/// Unified receipt/claim ingestion path (`SRC-022` Scenario: Receipt validation):
/// assigns `VerifiedReceipt` ONLY when backed by a non-empty verification digest AND
/// a trusted verifier provenance; transcript/unverified inputs are always classified as
/// `UnverifiedClaim` with `TrustClass::UntrustedEvidence` while preserving provenance.
pub fn Tier1WorkflowStore::ingest_receipt(
  self : Tier1WorkflowStore,
  record_id : String,
  topic : String,
  summary : String,
  verification_digest : String?,
  authority_generation : Int64,
  provenance : TierProvenance,
) -> Result[Tier1Record, DreamscapeError] {
  let is_trusted_class = match provenance.trust_class {
    VerifiedReceipt | OwnerAuthenticated => true
    _ => false
  }
  match verification_digest {
    Some(digest) if digest.length() > 0 &&
      is_trusted_class &&
      !tier_is_untrusted_role(provenance.source_role) =>
      self.record_verified_receipt(
        record_id, topic, summary, digest, authority_generation, provenance,
      )
    _ =>
      self.record_unverified_claim(
        record_id, topic, summary, "unverified_claim", authority_generation, provenance,
      )
  }
}

///|
pub fn Tier1WorkflowStore::active_records(
  self : Tier1WorkflowStore,
) -> Array[Tier1Record] {
  let out : Array[Tier1Record] = []
  for r in self.records {
    if r.is_active {
      out.push(r)
    }
  }
  out.sort_by(fn(a, b) {
    let kr = tier_compare_int(
      tier_kind_sort_rank_t1(a.kind),
      tier_kind_sort_rank_t1(b.kind),
    )
    if kr != 0 {
      kr
    } else {
      let sc = tier_compare_int64(a.sequence, b.sequence)
      if sc != 0 {
        sc
      } else {
        a.record_id.compare(b.record_id)
      }
    }
  })
  out
}

///|
pub fn Tier1WorkflowStore::archived_records(
  self : Tier1WorkflowStore,
) -> Array[Tier1Record] {
  let out : Array[Tier1Record] = []
  for r in self.records {
    if !r.is_active {
      out.push(r)
    }
  }
  out.sort_by(fn(a, b) {
    let sc = tier_compare_int64(a.sequence, b.sequence)
    if sc != 0 {
      sc
    } else {
      a.record_id.compare(b.record_id)
    }
  })
  out
}

///|
pub fn Tier1WorkflowStore::all_records(
  self : Tier1WorkflowStore,
) -> Array[Tier1Record] {
  let out : Array[Tier1Record] = []
  for r in self.records {
    out.push(r)
  }
  out
}

///|
/// Evicts oldest archived (non-active) Tier 1 records beyond `max_archived`,
/// gating every eviction through `@proofs.automatic_eviction_eligible`.
pub fn Tier1WorkflowStore::prune_archived(
  self : Tier1WorkflowStore,
  max_archived : Int,
) -> Array[String] {
  let limit = if max_archived < 0 { 0 } else { max_archived }
  let archived = self.archived_records()
  if archived.length() <= limit {
    return []
  }
  let excess = archived.length() - limit
  let evicted : Array[String] = []
  for i = 0; i < excess; i = i + 1 {
    let rec = archived[i]
    if @proofs.automatic_eviction_eligible(
      ContextTier::Tier1Workflow.to_int(),
      0,
      1,
    ) {
      evicted.push(rec.record_id)
      self.evicted_record_ids.push(rec.record_id)
    }
  }
  if evicted.length() > 0 {
    let kept : Array[Tier1Record] = []
    for r in self.records {
      if !tier_array_contains(evicted, r.record_id) {
        kept.push(r)
      }
    }
    self.records.clear()
    for r in kept {
      self.records.push(r)
    }
  }
  evicted
}

// ============================================================================
// Tier 2: Compaction Checkpoints & Stale-Restore Classification (`SRC-023`, `SRC-027`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum CheckpointPhase {
  PreCompaction
  PostCompaction
  ObservedRecovery
}

///|
pub fn CheckpointPhase::label(self : CheckpointPhase) -> String {
  match self {
    PreCompaction => "pre_compaction"
    PostCompaction => "post_compaction"
    ObservedRecovery => "observed_recovery"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CheckpointFreshness {
  CurrentAuthority
  HistoricalEvidence(Int64, Int64)
}

///|
pub fn CheckpointFreshness::label(self : CheckpointFreshness) -> String {
  match self {
    CurrentAuthority => "current_authority"
    HistoricalEvidence(_, _) => "historical_evidence"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CompactionCheckpoint {
  op_id : String
  workspace_id : String
  phase : CheckpointPhase
  authority_generation : Int64
  scope : String
  open_goals : Array[String]
  resume_cursor : String
  summary : String
  recorded_at_ms : Int64
  provenance : TierProvenance
}

///|
#derive(Eq, Debug)
pub(all) enum PostCompactionState {
  PendingPostEvent
  ObservedPostEvent(CompactionCheckpoint)
  AbsentPostWithObservedRecovery(CompactionCheckpoint)
}

///|
pub fn PostCompactionState::label(self : PostCompactionState) -> String {
  match self {
    PendingPostEvent => "absent_post_event"
    ObservedPostEvent(_) => "observed_post_event"
    AbsentPostWithObservedRecovery(_) => "absent_post_with_observed_recovery"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct CompactionCycle {
  op_id : String
  workspace_id : String
  pre : CompactionCheckpoint
  post_state : PostCompactionState
  cycle_seq : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct RestoredCheckpoint {
  cycle : CompactionCycle
  latest_checkpoint : CompactionCheckpoint
  freshness : CheckpointFreshness
  freshness_label : String
  post_event_observed : Bool
  recovery_observed : Bool
}

///|
/// Classifies a checkpoint cycle on restore against the current durable SSD authority generation.
/// Checkpoints referencing an older authority revision are labeled `historical_evidence` (`SRC-027`).
pub fn classify_checkpoint_for_restore(
  cycle : CompactionCycle,
  current_authority_generation : Int64,
) -> Result[RestoredCheckpoint, DreamscapeError] {
  if current_authority_generation < 0L {
    return Err(InvalidInput("current_authority_generation must be non-negative"))
  }
  let (latest, post_observed, recovery_observed) = match cycle.post_state {
    PendingPostEvent => (cycle.pre, false, false)
    ObservedPostEvent(post_cp) => (post_cp, true, true)
    AbsentPostWithObservedRecovery(rec_cp) => (rec_cp, false, true)
  }
  if latest.authority_generation > current_authority_generation {
    return Err(
      StaleGeneration(
        "checkpoint authority_generation " +
        latest.authority_generation.to_string() +
        " exceeds current durable authority_generation " +
        current_authority_generation.to_string(),
      ),
    )
  }
  let freshness = if latest.authority_generation < current_authority_generation {
    CheckpointFreshness::HistoricalEvidence(
      latest.authority_generation,
      current_authority_generation,
    )
  } else {
    CheckpointFreshness::CurrentAuthority
  }
  Ok({
    cycle,
    latest_checkpoint: latest,
    freshness,
    freshness_label: freshness.label(),
    post_event_observed: post_observed,
    recovery_observed,
  })
}

///|
pub(all) struct Tier2CheckpointStore {
  workspace_id : String
  max_complete_cycles : Int
  cycles : Array[CompactionCycle]
  evicted_op_ids : Array[String]
  mut next_cycle_seq : Int64
}

///|
pub fn Tier2CheckpointStore::new(
  workspace_id : String,
  max_complete_cycles? : Int = MAX_COMPACTION_CYCLES_PER_WORKSPACE,
) -> Result[Tier2CheckpointStore, DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(InvalidInput("workspace_id must not be empty"))
  }
  if max_complete_cycles <= 0 {
    return Err(InvalidInput("max_complete_cycles must be positive"))
  }
  Ok({
    workspace_id,
    max_complete_cycles,
    cycles: [],
    evicted_op_ids: [],
    next_cycle_seq: 1L,
  })
}

///|
fn tier_prune_complete_cycles(store : Tier2CheckpointStore) -> Unit {
  let complete_indices : Array[Int] = []
  for i = 0; i < store.cycles.length(); i = i + 1 {
    if tier_is_complete_post_state(store.cycles[i].post_state) {
      complete_indices.push(i)
    }
  }
  if complete_indices.length() <= store.max_complete_cycles {
    return
  }
  let to_drop = complete_indices.length() - store.max_complete_cycles
  let evicted : Array[String] = []
  for j = 0; j < to_drop; j = j + 1 {
    let cyc = store.cycles[complete_indices[j]]
    if @proofs.automatic_eviction_eligible(
      ContextTier::Tier2Compaction.to_int(),
      0,
      1,
    ) {
      evicted.push(cyc.op_id)
      store.evicted_op_ids.push(cyc.op_id)
    }
  }
  if evicted.length() > 0 {
    let kept : Array[CompactionCycle] = []
    for c in store.cycles {
      if !tier_array_contains(evicted, c.op_id) {
        kept.push(c)
      }
    }
    store.cycles.clear()
    for c in kept {
      store.cycles.push(c)
    }
  }
}

///|
pub fn Tier2CheckpointStore::record_pre_compaction(
  self : Tier2CheckpointStore,
  op_id : String,
  authority_generation : Int64,
  scope : String,
  open_goals : Array[String],
  resume_cursor : String,
  summary : String,
  recorded_at_ms : Int64,
  provenance : TierProvenance,
) -> Result[CompactionCycle, DreamscapeError] {
  if op_id.length() == 0 || scope.length() == 0 || resume_cursor.length() == 0 {
    return Err(
      InvalidInput("op_id, scope, and resume_cursor must be non-empty"),
    )
  }
  match tier_reject_framing_break_field("op_id", op_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("scope", scope) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("resume_cursor", resume_cursor) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", provenance.source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if authority_generation < 0L {
    return Err(InvalidInput("authority_generation must be non-negative"))
  }
  let sanitized_summary = sanitize_evidence_text(summary)
  let cp_prov : TierProvenance = {
    ..provenance,
    trust_class: TrustClass::SystemCheckpoint,
    authority_generation,
  }
  let pre_cp : CompactionCheckpoint = {
    op_id,
    workspace_id: self.workspace_id,
    phase: CheckpointPhase::PreCompaction,
    authority_generation,
    scope,
    open_goals: tier_clone_string_array(open_goals),
    resume_cursor,
    summary: sanitized_summary,
    recorded_at_ms,
    provenance: cp_prov,
  }
  for existing in self.cycles {
    if existing.op_id == op_id {
      if existing.pre == pre_cp {
        return Ok(existing)
      }
      return Err(
        ReceiptConflict(
          "conflicting pre-compaction checkpoint for op_id=" + op_id,
        ),
      )
    }
  }
  let cyc : CompactionCycle = {
    op_id,
    workspace_id: self.workspace_id,
    pre: pre_cp,
    post_state: PostCompactionState::PendingPostEvent,
    cycle_seq: self.next_cycle_seq,
  }
  self.next_cycle_seq = self.next_cycle_seq + 1L
  self.cycles.push(cyc)
  Ok(cyc)
}

///|
pub fn Tier2CheckpointStore::record_post_compaction(
  self : Tier2CheckpointStore,
  op_id : String,
  authority_generation : Int64,
  scope : String,
  open_goals : Array[String],
  resume_cursor : String,
  summary : String,
  recorded_at_ms : Int64,
  provenance : TierProvenance,
) -> Result[CompactionCycle, DreamscapeError] {
  if op_id.length() == 0 || scope.length() == 0 || resume_cursor.length() == 0 {
    return Err(
      InvalidInput("op_id, scope, and resume_cursor must be non-empty"),
    )
  }
  match tier_reject_framing_break_field("op_id", op_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("scope", scope) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("resume_cursor", resume_cursor) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", provenance.source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if authority_generation < 0L {
    return Err(InvalidInput("authority_generation must be non-negative"))
  }
  let mut idx = -1
  for i = 0; i < self.cycles.length(); i = i + 1 {
    if self.cycles[i].op_id == op_id {
      idx = i
      break
    }
  }
  if idx < 0 {
    return Err(
      InvalidInput("no matching pre-compaction checkpoint for op_id=" + op_id),
    )
  }
  let existing = self.cycles[idx]
  let post_cp : CompactionCheckpoint = {
    op_id,
    workspace_id: self.workspace_id,
    phase: CheckpointPhase::PostCompaction,
    authority_generation,
    scope,
    open_goals: tier_clone_string_array(open_goals),
    resume_cursor,
    summary: sanitize_evidence_text(summary),
    recorded_at_ms,
    provenance: {
      ..provenance,
      trust_class: TrustClass::SystemCheckpoint,
      authority_generation,
    },
  }
  match existing.post_state {
    PendingPostEvent => {
      let updated : CompactionCycle = {
        ..existing,
        post_state: PostCompactionState::ObservedPostEvent(post_cp),
      }
      self.cycles[idx] = updated
      tier_prune_complete_cycles(self)
      Ok(updated)
    }
    ObservedPostEvent(prev_post) =>
      if prev_post == post_cp {
        Ok(existing)
      } else {
        Err(
          ReceiptConflict(
            "conflicting post-compaction checkpoint for op_id=" + op_id,
          ),
        )
      }
    AbsentPostWithObservedRecovery(_) =>
      Err(
        ReceiptConflict(
          "observed recovery already closed absent post-event for op_id=" +
          op_id,
        ),
      )
  }
}

///|
/// Records definitive resumed lifecycle evidence when the adapter gave a pre-compaction
/// event without a post-compaction event (`SRC-023` Scenario: Absent post event).
/// Keeps observed recovery explicitly distinct from an observed post-compaction event.
pub fn Tier2CheckpointStore::record_observed_recovery(
  self : Tier2CheckpointStore,
  op_id : String,
  authority_generation : Int64,
  scope : String,
  open_goals : Array[String],
  resume_cursor : String,
  summary : String,
  recorded_at_ms : Int64,
  provenance : TierProvenance,
) -> Result[CompactionCycle, DreamscapeError] {
  if op_id.length() == 0 || scope.length() == 0 || resume_cursor.length() == 0 {
    return Err(
      InvalidInput("op_id, scope, and resume_cursor must be non-empty"),
    )
  }
  match tier_reject_framing_break_field("op_id", op_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("scope", scope) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("resume_cursor", resume_cursor) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", provenance.source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if authority_generation < 0L {
    return Err(InvalidInput("authority_generation must be non-negative"))
  }
  let mut idx = -1
  for i = 0; i < self.cycles.length(); i = i + 1 {
    if self.cycles[i].op_id == op_id {
      idx = i
      break
    }
  }
  if idx < 0 {
    return Err(
      InvalidInput("no matching pre-compaction checkpoint for op_id=" + op_id),
    )
  }
  let existing = self.cycles[idx]
  let rec_cp : CompactionCheckpoint = {
    op_id,
    workspace_id: self.workspace_id,
    phase: CheckpointPhase::ObservedRecovery,
    authority_generation,
    scope,
    open_goals: tier_clone_string_array(open_goals),
    resume_cursor,
    summary: sanitize_evidence_text(summary),
    recorded_at_ms,
    provenance: {
      ..provenance,
      trust_class: TrustClass::SystemCheckpoint,
      authority_generation,
    },
  }
  match existing.post_state {
    PendingPostEvent => {
      let updated : CompactionCycle = {
        ..existing,
        post_state: PostCompactionState::AbsentPostWithObservedRecovery(rec_cp),
      }
      self.cycles[idx] = updated
      tier_prune_complete_cycles(self)
      Ok(updated)
    }
    AbsentPostWithObservedRecovery(prev_rec) =>
      if prev_rec == rec_cp {
        Ok(existing)
      } else {
        Err(
          ReceiptConflict(
            "conflicting observed recovery for op_id=" + op_id,
          ),
        )
      }
    ObservedPostEvent(_) =>
      Err(
        ReceiptConflict(
          "post-compaction event already observed for op_id=" + op_id,
        ),
      )
  }
}

///|
pub fn Tier2CheckpointStore::complete_cycle_count(
  self : Tier2CheckpointStore,
) -> Int {
  let mut count = 0
  for c in self.cycles {
    if tier_is_complete_post_state(c.post_state) {
      count = count + 1
    }
  }
  count
}

///|
pub fn Tier2CheckpointStore::all_cycles(
  self : Tier2CheckpointStore,
) -> Array[CompactionCycle] {
  let out : Array[CompactionCycle] = []
  for c in self.cycles {
    out.push(c)
  }
  out
}

///|
pub fn Tier2CheckpointStore::get_cycle(
  self : Tier2CheckpointStore,
  op_id : String,
) -> CompactionCycle? {
  for c in self.cycles {
    if c.op_id == op_id {
      return Some(c)
    }
  }
  None
}

///|
pub fn Tier2CheckpointStore::latest_cycle(
  self : Tier2CheckpointStore,
) -> CompactionCycle? {
  let n = self.cycles.length()
  if n == 0 {
    None
  } else {
    Some(self.cycles[n - 1])
  }
}

///|
/// Returns all retained checkpoint cycles in newest-first order, classified against
/// `current_authority_generation` (`historical_evidence` vs `current_authority`).
pub fn Tier2CheckpointStore::restored_checkpoints(
  self : Tier2CheckpointStore,
  current_authority_generation : Int64,
) -> Result[Array[RestoredCheckpoint], DreamscapeError] {
  let out : Array[RestoredCheckpoint] = []
  let n = self.cycles.length()
  let mut i = n - 1
  while i >= 0 {
    match classify_checkpoint_for_restore(self.cycles[i], current_authority_generation) {
      Ok(rc) => out.push(rc)
      Err(e) => return Err(e)
    }
    i = i - 1
  }
  Ok(out)
}

// ============================================================================
// Tier 3: Workspace-Scoped Untrusted Evidence & Quarantine (`SRC-021`, `SRC-024`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum EvidenceKind {
  Symbol
  Document
  TranscriptFragment
  GraphArtifact
}

///|
pub fn EvidenceKind::label(self : EvidenceKind) -> String {
  match self {
    Symbol => "symbol"
    Document => "document"
    TranscriptFragment => "transcript_fragment"
    GraphArtifact => "graph_artifact"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct Tier3Chunk {
  chunk_id : String
  workspace_id : String
  kind : EvidenceKind
  source_id : String
  source_revision : String
  raw_body : String
  sanitized_body : String
  provenance : TierProvenance
  quarantined : Bool
  quarantine_reasons : Array[String]
  invalidated : Bool
  inserted_seq : Int64
  byte_size : Int
}

///|
pub(all) struct Tier3EvidenceStore {
  workspace_id : String
  max_chunks : Int
  max_bytes : Int
  chunks : Array[Tier3Chunk]
  evicted_chunk_ids : Array[String]
  mut next_seq : Int64
}

///|
pub fn Tier3EvidenceStore::new(
  workspace_id : String,
  max_chunks? : Int = DEFAULT_TIER3_MAX_CHUNKS,
  max_bytes? : Int = DEFAULT_TIER3_MAX_BYTES,
) -> Result[Tier3EvidenceStore, DreamscapeError] {
  if workspace_id.length() == 0 {
    return Err(InvalidInput("workspace_id must not be empty"))
  }
  if max_chunks <= 0 || max_bytes <= 0 {
    return Err(InvalidInput("max_chunks and max_bytes must be positive"))
  }
  Ok({
    workspace_id,
    max_chunks,
    max_bytes,
    chunks: [],
    evicted_chunk_ids: [],
    next_seq: 1L,
  })
}

///|
pub fn Tier3EvidenceStore::live_bytes(self : Tier3EvidenceStore) -> Int {
  let mut total = 0
  for c in self.chunks {
    if !c.invalidated {
      total = total + c.byte_size
    }
  }
  total
}

///|
pub fn Tier3EvidenceStore::live_chunk_count(self : Tier3EvidenceStore) -> Int {
  let mut count = 0
  for c in self.chunks {
    if !c.invalidated {
      count = count + 1
    }
  }
  count
}

///|
/// Deterministic stable-order capacity eviction for Tier 3 derived chunks.
/// Every eviction decision goes through `@proofs.automatic_eviction_eligible`.
pub fn Tier3EvidenceStore::enforce_capacity(
  self : Tier3EvidenceStore,
) -> Array[String] {
  let evicted : Array[String] = []
  let ordered : Array[Tier3Chunk] = []
  for c in self.chunks {
    ordered.push(c)
  }
  // Evict invalidated chunks first, then oldest inserted_seq, tie-broken by chunk_id.
  ordered.sort_by(fn(a, b) {
    let inv_a = if a.invalidated { 0 } else { 1 }
    let inv_b = if b.invalidated { 0 } else { 1 }
    let ic = tier_compare_int(inv_a, inv_b)
    if ic != 0 {
      ic
    } else {
      let sc = tier_compare_int64(a.inserted_seq, b.inserted_seq)
      if sc != 0 {
        sc
      } else {
        a.chunk_id.compare(b.chunk_id)
      }
    }
  })

  let mut live_cnt = self.live_chunk_count()
  let mut live_b = self.live_bytes()

  for c in ordered {
    if c.invalidated {
      if @proofs.automatic_eviction_eligible(
        ContextTier::Tier3Evidence.to_int(),
        0,
        1,
      ) {
        evicted.push(c.chunk_id)
        self.evicted_chunk_ids.push(c.chunk_id)
      }
      continue
    }
    if live_cnt > self.max_chunks || live_b > self.max_bytes {
      if @proofs.automatic_eviction_eligible(
        ContextTier::Tier3Evidence.to_int(),
        0,
        1,
      ) {
        evicted.push(c.chunk_id)
        self.evicted_chunk_ids.push(c.chunk_id)
        live_cnt = live_cnt - 1
        live_b = live_b - c.byte_size
      }
    }
  }

  if evicted.length() > 0 {
    let kept : Array[Tier3Chunk] = []
    for c in self.chunks {
      if !tier_array_contains(evicted, c.chunk_id) {
        kept.push(c)
      }
    }
    self.chunks.clear()
    for c in kept {
      self.chunks.push(c)
    }
  }
  evicted
}

///|
/// Inserts or rebuilds a workspace-scoped Tier 3 evidence chunk.
/// Enforces workspace isolation, injection/impersonation quarantine, untrusted provenance,
/// and deterministic capacity eviction (`SRC-021`, `SRC-024`).
pub fn Tier3EvidenceStore::add_chunk(
  self : Tier3EvidenceStore,
  workspace_id : String,
  chunk_id : String,
  kind : EvidenceKind,
  source_id : String,
  source_revision : String,
  body : String,
  provenance : TierProvenance,
) -> Result[Tier3Chunk, DreamscapeError] {
  if workspace_id != self.workspace_id {
    return Err(
      WorkspaceScopeError(
        "Tier 3 chunk workspace mismatch: expected=" +
        self.workspace_id +
        " got=" +
        workspace_id,
      ),
    )
  }
  if chunk_id.length() == 0 ||
    source_id.length() == 0 ||
    source_revision.length() == 0 {
    return Err(
      InvalidInput("chunk_id, source_id, and source_revision must be non-empty"),
    )
  }
  match tier_reject_framing_break_field("chunk_id", chunk_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_id", source_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_revision", source_revision) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match tier_reject_framing_break_field("source_role", provenance.source_role) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let screen = screen_evidence_text(body)
  let forced_trust = if screen.quarantined {
    TrustClass::Quarantined
  } else {
    TrustClass::UntrustedEvidence
  }
  let safe_prov : TierProvenance = {
    source_role: provenance.source_role,
    source_id,
    source_revision,
    trust_class: forced_trust,
    authority_generation: provenance.authority_generation,
  }
  let byte_size = str_to_utf8(screen.sanitized).length()
  let chunk : Tier3Chunk = {
    chunk_id,
    workspace_id,
    kind,
    source_id,
    source_revision,
    raw_body: body,
    sanitized_body: screen.sanitized,
    provenance: safe_prov,
    quarantined: screen.quarantined,
    quarantine_reasons: screen.reasons,
    invalidated: false,
    inserted_seq: self.next_seq,
    byte_size,
  }
  self.next_seq = self.next_seq + 1L

  // Replace any prior entry with the same chunk_id (e.g. rebuild after invalidation).
  let mut replaced = false
  for i = 0; i < self.chunks.length(); i = i + 1 {
    if self.chunks[i].chunk_id == chunk_id {
      self.chunks[i] = chunk
      replaced = true
      break
    }
  }
  if !replaced {
    self.chunks.push(chunk)
  }
  let _ = self.enforce_capacity()
  Ok(chunk)
}

///|
/// Marks all chunks belonging to `(source_id, source_revision)` ineligible for current retrieval (`SRC-024`).
pub fn Tier3EvidenceStore::invalidate_source_revision(
  self : Tier3EvidenceStore,
  source_id : String,
  source_revision : String,
) -> Int {
  let mut count = 0
  for i = 0; i < self.chunks.length(); i = i + 1 {
    let c = self.chunks[i]
    if !c.invalidated &&
      c.source_id == source_id &&
      c.source_revision == source_revision {
      self.chunks[i] = { ..c, invalidated: true }
      count = count + 1
    }
  }
  count
}

///|
/// Marks all chunks from `source_id` ineligible for current retrieval.
pub fn Tier3EvidenceStore::invalidate_source(
  self : Tier3EvidenceStore,
  source_id : String,
) -> Int {
  let mut count = 0
  for i = 0; i < self.chunks.length(); i = i + 1 {
    let c = self.chunks[i]
    if !c.invalidated && c.source_id == source_id {
      self.chunks[i] = { ..c, invalidated: true }
      count = count + 1
    }
  }
  count
}

///|
pub fn Tier3EvidenceStore::eligible_chunks(
  self : Tier3EvidenceStore,
  include_quarantined? : Bool = true,
) -> Array[Tier3Chunk] {
  let out : Array[Tier3Chunk] = []
  for c in self.chunks {
    if c.workspace_id == self.workspace_id && !c.invalidated {
      if include_quarantined || !c.quarantined {
        out.push(c)
      }
    }
  }
  out.sort_by(fn(a, b) {
    let sc = tier_compare_int64(a.inserted_seq, b.inserted_seq)
    if sc != 0 {
      sc
    } else {
      a.chunk_id.compare(b.chunk_id)
    }
  })
  out
}

///|
pub fn Tier3EvidenceStore::quarantined_chunks(
  self : Tier3EvidenceStore,
) -> Array[Tier3Chunk] {
  let out : Array[Tier3Chunk] = []
  for c in self.chunks {
    if !c.invalidated && c.quarantined {
      out.push(c)
    }
  }
  out
}

// ============================================================================
// Combined Workspace Context Store & Durable Recovery (`SRC-020`, `SRC-024`, `SRC-027`)
// ============================================================================

///|
pub(all) struct TieredContextStore {
  workspace_id : String
  tier0 : Tier0AuthorityStore
  tier1 : Tier1WorkflowStore
  tier2 : Tier2CheckpointStore
  tier3 : Tier3EvidenceStore
}

///|
pub fn TieredContextStore::new(
  workspace_id : String,
  tier0_token_cap? : Int = DEFAULT_TIER0_TOKEN_LIMIT,
  max_complete_cycles? : Int = MAX_COMPACTION_CYCLES_PER_WORKSPACE,
  tier3_max_chunks? : Int = DEFAULT_TIER3_MAX_CHUNKS,
  tier3_max_bytes? : Int = DEFAULT_TIER3_MAX_BYTES,
) -> Result[TieredContextStore, DreamscapeError] {
  let tier0 = match Tier0AuthorityStore::new(workspace_id, tier0_token_cap~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let tier1 = match Tier1WorkflowStore::new(workspace_id) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let tier2 = match Tier2CheckpointStore::new(workspace_id, max_complete_cycles~) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let tier3 = match Tier3EvidenceStore::new(
    workspace_id,
    max_chunks=tier3_max_chunks,
    max_bytes=tier3_max_bytes,
  ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  Ok({ workspace_id, tier0, tier1, tier2, tier3 })
}

///|
/// Runs workspace-wide retention eviction across all four tiers via `plan_automatic_eviction`
/// (`@proofs.automatic_eviction_eligible`). Retires eligible Tier 3 derived chunks and archived
/// Tier 1 history in deterministic stable order while guaranteeing ALL Tier 0 pins and active
/// protected records remain completely intact (`SRC-020`, `SRC-024`).
pub fn TieredContextStore::run_retention_policy(
  self : TieredContextStore,
  bytes_to_free : Int,
) -> EvictionPlan {
  let candidates : Array[EvictionCandidate] = []
  for p in self.tier0.active_pins() {
    candidates.push({
      record_id: "t0:" + p.pin_id,
      workspace_id: self.workspace_id,
      tier: ContextTier::Tier0Authority,
      is_protected: true,
      outside_retention: true,
      sequence: p.revision,
      byte_cost: str_to_utf8(p.body).length(),
    })
  }
  for r in self.tier1.all_records() {
    candidates.push({
      record_id: "t1:" + r.record_id,
      workspace_id: self.workspace_id,
      tier: ContextTier::Tier1Workflow,
      is_protected: r.is_active,
      outside_retention: !r.is_active,
      sequence: r.sequence,
      byte_cost: str_to_utf8(r.summary).length(),
    })
  }
  for c in self.tier2.all_cycles() {
    candidates.push({
      record_id: "t2:" + c.op_id,
      workspace_id: self.workspace_id,
      tier: ContextTier::Tier2Compaction,
      is_protected: true,
      outside_retention: false,
      sequence: c.cycle_seq,
      byte_cost: str_to_utf8(c.pre.summary).length(),
    })
  }
  for ch in self.tier3.chunks {
    candidates.push({
      record_id: "t3:" + ch.chunk_id,
      workspace_id: self.workspace_id,
      tier: ContextTier::Tier3Evidence,
      is_protected: false,
      outside_retention: true,
      sequence: ch.inserted_seq,
      byte_cost: ch.byte_size,
    })
  }

  let plan = plan_automatic_eviction(candidates, bytes_to_free)

  // Apply planned evictions strictly to Tier 3 and archived Tier 1; NEVER Tier 0.
  let evict_t1 : Array[String] = []
  let evict_t3 : Array[String] = []
  for id in plan.evict_ids {
    if tier_starts_with(id, "t1:") {
      let chars = id.to_array()
      let sb = StringBuilder()
      for i = 3; i < chars.length(); i = i + 1 {
        sb.write_char(chars[i])
      }
      let raw_id = sb.to_string()
      evict_t1.push(raw_id)
      self.tier1.evicted_record_ids.push(raw_id)
    } else if tier_starts_with(id, "t3:") {
      let chars = id.to_array()
      let sb = StringBuilder()
      for i = 3; i < chars.length(); i = i + 1 {
        sb.write_char(chars[i])
      }
      let raw_id = sb.to_string()
      evict_t3.push(raw_id)
      self.tier3.evicted_chunk_ids.push(raw_id)
    }
  }
  if evict_t1.length() > 0 {
    let kept1 : Array[Tier1Record] = []
    for r in self.tier1.records {
      if r.is_active || !tier_array_contains(evict_t1, r.record_id) {
        kept1.push(r)
      }
    }
    self.tier1.records.clear()
    for r in kept1 {
      self.tier1.records.push(r)
    }
  }
  if evict_t3.length() > 0 {
    let kept3 : Array[Tier3Chunk] = []
    for c in self.tier3.chunks {
      if !tier_array_contains(evict_t3, c.chunk_id) {
        kept3.push(c)
      }
    }
    self.tier3.chunks.clear()
    for c in kept3 {
      self.tier3.chunks.push(c)
    }
  }
  plan
}

///|
#derive(Eq, Debug)
pub(all) struct DurableRecoveryView {
  workspace_id : String
  authority_generation : Int64
  storage_origin : StorageOrigin
  ram_mount_present : Bool
  requires_new_recall : Bool
  active_pins : Array[Tier0Pin]
  latest_checkpoint : RestoredCheckpoint?
  has_authority_conflict : Bool
}

///|
/// Exposes durable SSD authority and latest verified resume state after clear,
/// compaction, or RAM-mount loss (`SRC-027`). Always flags `requires_new_recall = true`
/// and labels checkpoints from older authority revisions as `historical_evidence`.
pub fn recover_workspace_from_ssd(
  store : TieredContextStore,
  ram_mount_present : Bool,
) -> Result[DurableRecoveryView, DreamscapeError] {
  let latest_cp = match store.tier2.latest_cycle() {
    None => None
    Some(cyc) =>
      match classify_checkpoint_for_restore(cyc, store.tier0.authority_generation) {
        Ok(rc) => Some(rc)
        Err(e) => return Err(e)
      }
  }
  let origin = if ram_mount_present {
    StorageOrigin::RamTmpfsProjection
  } else {
    StorageOrigin::SsdAuthoritativeFallback
  }
  Ok({
    workspace_id: store.workspace_id,
    authority_generation: store.tier0.authority_generation,
    storage_origin: origin,
    ram_mount_present,
    requires_new_recall: true,
    active_pins: store.tier0.active_pins(),
    latest_checkpoint: latest_cp,
    has_authority_conflict: store.tier0.has_unresolved_authority_conflict(),
  })
}
