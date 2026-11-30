///|
/// Dreamscape Deterministic Canonical Recall Packer & Token Reserve Accounting (`SRC-025`, `SRC-026`, `SRC-027`).
/// Renders fixed protocol framing + complete sorted Tier 0 authority in a byte-identical
/// canonical prefix strictly before timestamps, epoch metadata, and advisory tiers,
/// gating every framing, mandatory, and optional item through `@proofs.admit_packet_item`.

// ============================================================================
// Private `tier_` Helpers for Recall Packing
// ============================================================================

///|
fn tier_min_int(a : Int, b : Int) -> Int {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn tier_join_csv_sanitized(items : Array[String]) -> String {
  let sb = StringBuilder()
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(sanitize_framing_field(items[i]))
  }
  sb.to_string()
}

///|
/// Overflow-safe sequential reserve subtraction (`Sol Med #5`):
/// computes `max(0, model_input_budget - response_reserve - tool_reserve)` for
/// non-negative 32-bit `Int` values without ever summing `response_reserve + tool_reserve`.
fn tier_checked_available_after_reserves(
  model_input_budget : Int,
  response_reserve : Int,
  tool_reserve : Int,
) -> Int {
  if model_input_budget <= 0 ||
    response_reserve < 0 ||
    tool_reserve < 0 ||
    response_reserve >= model_input_budget {
    0
  } else {
    let after_response = model_input_budget - response_reserve
    if tool_reserve >= after_response {
      0
    } else {
      after_response - tool_reserve
    }
  }
}

///|
/// Escapes fence markers inside multi-line trusted Tier 1 summaries while preserving newlines.
fn tier_escape_summary_fences(raw : String) -> String {
  let mut out = tier_normalize_newlines(raw)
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
fn tier_admit_dual(
  tier_used : Int,
  tier_limit : Int,
  total_used : Int,
  total_limit : Int,
  cost : Int,
) -> (Bool, Int, Int) {
  let (tier_ok, next_tier) = @proofs.admit_packet_item(
    tier_used, tier_limit, cost,
  )
  if !tier_ok {
    return (false, tier_used, total_used)
  }
  let (total_ok, next_total) = @proofs.admit_packet_item(
    total_used, total_limit, cost,
  )
  if !total_ok {
    return (false, tier_used, total_used)
  }
  (true, next_tier, next_total)
}

///|
fn tier_count_with_effective(
  counter : TokenCounter,
  text : String,
) -> Result[Int, DreamscapeError] {
  TokenCountStrategy::count_text(counter, text)
}

// ============================================================================
// Token Counter Trait & Strategy (`SRC-026`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum TokenCountingMode {
  ExactProvider
  ConservativeBound
  Unknown
}

///|
pub fn TokenCountingMode::label(self : TokenCountingMode) -> String {
  match self {
    ExactProvider => "exact_provider"
    ConservativeBound => "conservative_upper_bound"
    Unknown => "unknown"
  }
}

///|
/// Default framing budget sized for the mathematically provable `utf8_bytes + 4`
/// byte-level upper-bound token estimator (`Sol Med #5`), where fixed protocol prefix,
/// suffix metadata, and section markers occupy ~615-750 UTF-8 bytes.
pub const CONSERVATIVE_FRAMING_TOKEN_LIMIT : Int = 1024

///|
/// Mathematically provable conservative upper-bound token estimate: `utf8_bytes + 4` (`SRC-026`, `Sol Med #5`).
/// Because no byte-level BPE tokenizer emits more than 1 token per UTF-8 input byte,
/// `utf8_bytes + 4` is a universal upper bound even for pathological 1-byte-per-token inputs
/// (punctuation, digits, C0 control characters, or high-entropy bytes), plus `+ 4` margin for
/// BOS/EOS/special tokens. Saturates cleanly at `Int::max_value` on overflow.
/// Callers with an exact provider tokenizer may pass `TokenCounter::ProviderExact(fn)` instead.
pub fn conservative_token_upper_bound(text : String) -> Int {
  let bytes = str_to_utf8(text).length()
  if bytes > 2147483643 {
    2147483647
  } else {
    bytes + 4
  }
}

///|
pub(open) trait TokenCountStrategy {
  count_text(Self, String) -> Result[Int, DreamscapeError]
  counting_mode(Self) -> TokenCountingMode
}

///|
pub(all) enum TokenCounter {
  ProviderExact((String) -> Int)
  ConservativeUpperBound
  UnknownCounter
}

///|
pub fn TokenCounter::count(
  self : TokenCounter,
  text : String,
) -> Result[Int, DreamscapeError] {
  match self {
    ProviderExact(f) => {
      let n = f(text)
      if n < 0 {
        Err(
          InvalidInput(
            "provider token counter returned negative count: " + n.to_string(),
          ),
        )
      } else {
        Ok(n)
      }
    }
    ConservativeUpperBound => Ok(conservative_token_upper_bound(text))
    UnknownCounter =>
      Err(
        AdmissionDenied(
          "unknown token counter cannot satisfy enforced token accounting",
        ),
      )
  }
}

///|
pub fn TokenCounter::mode(self : TokenCounter) -> TokenCountingMode {
  match self {
    ProviderExact(_) => TokenCountingMode::ExactProvider
    ConservativeUpperBound => TokenCountingMode::ConservativeBound
    UnknownCounter => TokenCountingMode::Unknown
  }
}

///|
pub impl TokenCountStrategy for TokenCounter with count_text(self, text) {
  self.count(text)
}

///|
pub impl TokenCountStrategy for TokenCounter with counting_mode(self) {
  self.mode()
}

// ============================================================================
// Recall Budget (`SRC-025`, `SRC-026`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct RecallBudget {
  model_input_budget : Int
  response_reserve : Int
  tool_reserve : Int
  total_limit : Int
  framing_limit : Int
  tier0_limit : Int
  tier1_limit : Int
  tier2_limit : Int
  tier3_limit : Int
}

///|
/// Default recall budget: 8,192 total tokens (`DEFAULT_PACKET_TOKEN_LIMIT`) with
/// per-tier caps (4,096 Tier 0, 1,536 Tier 1, 1,024 Tier 2, 1,024 Tier 3, and
/// 1,024 framing so normal packets fit cleanly under the provable `utf8_bytes + 4` bound).
pub fn RecallBudget::default() -> RecallBudget {
  {
    model_input_budget: 128_000,
    response_reserve: 8_192,
    tool_reserve: 4_096,
    total_limit: DEFAULT_PACKET_TOKEN_LIMIT,
    framing_limit: CONSERVATIVE_FRAMING_TOKEN_LIMIT,
    tier0_limit: DEFAULT_TIER0_TOKEN_LIMIT,
    tier1_limit: DEFAULT_TIER1_TOKEN_LIMIT,
    tier2_limit: DEFAULT_TIER2_TOKEN_LIMIT,
    tier3_limit: DEFAULT_TIER3_TOKEN_LIMIT,
  }
}

///|
/// Computes a recall budget for a client model's input allocation after deducting
/// response and tool reserves. Uses the 8,192-token total default when room is available
/// and automatically clamps when `model_input_budget - response_reserve - tool_reserve < 8192`.
pub fn RecallBudget::from_model_reserves(
  model_input_budget : Int,
  response_reserve : Int,
  tool_reserve : Int,
) -> Result[RecallBudget, DreamscapeError] {
  if model_input_budget < 0 || response_reserve < 0 || tool_reserve < 0 {
    return Err(
      InvalidInput(
        "model_input_budget, response_reserve, and tool_reserve must be non-negative",
      ),
    )
  }
  let available = tier_checked_available_after_reserves(
    model_input_budget, response_reserve, tool_reserve,
  )
  let total_limit = tier_min_int(DEFAULT_PACKET_TOKEN_LIMIT, available)
  Ok({
    model_input_budget,
    response_reserve,
    tool_reserve,
    total_limit,
    framing_limit: tier_min_int(CONSERVATIVE_FRAMING_TOKEN_LIMIT, total_limit),
    tier0_limit: tier_min_int(DEFAULT_TIER0_TOKEN_LIMIT, total_limit),
    tier1_limit: tier_min_int(DEFAULT_TIER1_TOKEN_LIMIT, total_limit),
    tier2_limit: tier_min_int(DEFAULT_TIER2_TOKEN_LIMIT, total_limit),
    tier3_limit: tier_min_int(DEFAULT_TIER3_TOKEN_LIMIT, total_limit),
  })
}

///|
/// Constructs an explicit custom recall budget while enforcing that `total_limit`
/// cannot exceed `model_input_budget - response_reserve - tool_reserve`.
pub fn RecallBudget::custom(
  model_input_budget : Int,
  response_reserve : Int,
  tool_reserve : Int,
  total_limit : Int,
  framing_limit : Int,
  tier0_limit : Int,
  tier1_limit : Int,
  tier2_limit : Int,
  tier3_limit : Int,
) -> Result[RecallBudget, DreamscapeError] {
  if model_input_budget < 0 ||
    response_reserve < 0 ||
    tool_reserve < 0 ||
    total_limit < 0 ||
    framing_limit < 0 ||
    tier0_limit < 0 ||
    tier1_limit < 0 ||
    tier2_limit < 0 ||
    tier3_limit < 0 {
    return Err(InvalidInput("recall budget fields must be non-negative"))
  }
  let available = tier_checked_available_after_reserves(
    model_input_budget, response_reserve, tool_reserve,
  )
  let clamped_total = tier_min_int(total_limit, available)
  Ok({
    model_input_budget,
    response_reserve,
    tool_reserve,
    total_limit: clamped_total,
    framing_limit: tier_min_int(framing_limit, clamped_total),
    tier0_limit: tier_min_int(tier0_limit, clamped_total),
    tier1_limit: tier_min_int(tier1_limit, clamped_total),
    tier2_limit: tier_min_int(tier2_limit, clamped_total),
    tier3_limit: tier_min_int(tier3_limit, clamped_total),
  })
}

// ============================================================================
// Recall Request, Accounting & Packet Types
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct RecallRequest {
  session_id : String
  recall_reason : String
  compaction_epoch : Int64
  generated_at_ms : Int64
  packet_version : Int
  storage_origin : StorageOrigin
  enforced : Bool
  allow_conservative_fallback_on_unknown : Bool
  include_quarantined_evidence : Bool
  protocol_rules : String
  stable_tool_schema_digest : String
}

///|
pub fn RecallRequest::new(
  session_id : String,
  recall_reason : String,
  compaction_epoch : Int64,
  generated_at_ms : Int64,
  packet_version? : Int = 1,
  storage_origin? : StorageOrigin = StorageOrigin::RamTmpfsProjection,
  enforced? : Bool = true,
  allow_conservative_fallback_on_unknown? : Bool = false,
  include_quarantined_evidence? : Bool = true,
  protocol_rules? : String = "tier0_mandatory;tier3_untrusted",
  stable_tool_schema_digest? : String = "",
) -> RecallRequest {
  {
    session_id,
    recall_reason,
    compaction_epoch,
    generated_at_ms,
    packet_version,
    storage_origin,
    enforced,
    allow_conservative_fallback_on_unknown,
    include_quarantined_evidence,
    protocol_rules,
    stable_tool_schema_digest,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct TokenAccounting {
  model_input_budget : Int
  response_reserve : Int
  tool_reserve : Int
  packet_budget_limit : Int
  framing_tokens : Int
  tier0_tokens : Int
  tier1_tokens : Int
  tier2_tokens : Int
  tier3_tokens : Int
  total_packet_tokens : Int
  remaining_packet_tokens : Int
  total_with_reserves : Int
}

///|
#derive(Eq, Debug)
pub(all) struct RecallPacket {
  workspace_id : String
  authority_generation : Int64
  packet_version : Int
  canonical_prefix : String
  dynamic_suffix : String
  rendered_packet : String
  pin_digest : String
  prefix_digest : String
  packet_digest : String
  accounting : TokenAccounting
  counting_mode : TokenCountingMode
  used_conservative_fallback : Bool
  freshness_grant_eligible : Bool
  included_tier0_ids : Array[String]
  included_tier1_ids : Array[String]
  omitted_tier1_ids : Array[String]
  included_tier2_op_ids : Array[String]
  omitted_tier2_op_ids : Array[String]
  historical_checkpoint_op_ids : Array[String]
  included_tier3_ids : Array[String]
  omitted_tier3_ids : Array[String]
  quarantined_tier3_ids : Array[String]
  untrusted_evidence_section : String
  storage_origin : StorageOrigin
}

// ============================================================================
// Deterministic Item Renderers
// ============================================================================

///|
pub fn render_tier1_item_block(rec : Tier1Record) -> String {
  let sb = StringBuilder()
  sb.write_string("<<<SELUNE:TIER1_ITEM>>>\n")
  sb.write_string("id=")
  sb.write_string(sanitize_framing_field(rec.record_id))
  sb.write_string("\nkind=")
  sb.write_string(rec.kind.label())
  sb.write_string("\ntopic=")
  sb.write_string(sanitize_framing_field(rec.topic))
  sb.write_string("\ntrust=")
  sb.write_string(rec.provenance.trust_class.label())
  sb.write_string("\nsource=")
  sb.write_string(sanitize_framing_field(rec.provenance.source_role))
  sb.write_char(':')
  sb.write_string(sanitize_framing_field(rec.provenance.source_id))
  match rec.kind {
    Decision(rationale) => {
      sb.write_string("\nrationale=")
      sb.write_string(sanitize_framing_field(rationale))
    }
    Blocker(Open) => sb.write_string("\nstatus=open")
    Blocker(Resolved(note)) => {
      sb.write_string("\nstatus=resolved:")
      sb.write_string(sanitize_framing_field(note))
    }
    Receipt(Verified(digest)) => {
      sb.write_string("\nverified_digest=")
      sb.write_string(sanitize_framing_field(digest))
    }
    Receipt(UnverifiedClaim(reason)) => {
      sb.write_string("\nclaim_status=unverified:")
      sb.write_string(sanitize_framing_field(reason))
    }
  }
  let safe_summary = match rec.provenance.trust_class {
    UntrustedEvidence | Quarantined => sanitize_evidence_text(rec.summary)
    _ => tier_escape_summary_fences(rec.summary)
  }
  sb.write_string("\nsummary=")
  sb.write_string(safe_summary)
  sb.write_string("\n<<<SELUNE:END_TIER1_ITEM>>>\n")
  sb.to_string()
}

///|
pub fn render_tier2_item_block(rc : RestoredCheckpoint) -> String {
  let cp = rc.latest_checkpoint
  let sb = StringBuilder()
  sb.write_string("<<<SELUNE:TIER2_CHECKPOINT>>>\n")
  sb.write_string("op_id=")
  sb.write_string(sanitize_framing_field(rc.cycle.op_id))
  sb.write_string("\nphase=")
  sb.write_string(cp.phase.label())
  sb.write_string("\npost_state=")
  sb.write_string(rc.cycle.post_state.label())
  sb.write_string("\nfreshness=")
  sb.write_string(sanitize_framing_field(rc.freshness_label))
  sb.write_string("\nauthority_gen=")
  sb.write_string(cp.authority_generation.to_string())
  sb.write_string("\nscope=")
  sb.write_string(sanitize_framing_field(cp.scope))
  sb.write_string("\nopen_goals=")
  sb.write_string(tier_join_csv_sanitized(cp.open_goals))
  sb.write_string("\nresume_cursor=")
  sb.write_string(sanitize_framing_field(cp.resume_cursor))
  sb.write_string("\nsummary=")
  sb.write_string(sanitize_evidence_text(cp.summary))
  sb.write_string("\n<<<SELUNE:END_TIER2_CHECKPOINT>>>\n")
  sb.to_string()
}

///|
pub fn render_tier3_item_block(chunk : Tier3Chunk) -> String {
  let sb = StringBuilder()
  sb.write_string("<<<SELUNE:TIER3_EVIDENCE>>>\n")
  sb.write_string("chunk_id=")
  sb.write_string(sanitize_framing_field(chunk.chunk_id))
  sb.write_string("\nkind=")
  sb.write_string(chunk.kind.label())
  sb.write_string("\ntrust=")
  sb.write_string(chunk.provenance.trust_class.label())
  sb.write_string("\nsource=")
  sb.write_string(sanitize_framing_field(chunk.source_id))
  sb.write_string("\nrevision=")
  sb.write_string(sanitize_framing_field(chunk.source_revision))
  if chunk.quarantined {
    sb.write_string("\nquarantine_reasons=")
    sb.write_string(tier_join_csv_sanitized(chunk.quarantine_reasons))
  }
  sb.write_string("\nbody=")
  sb.write_string(sanitize_evidence_text(chunk.sanitized_body))
  sb.write_string("\n<<<SELUNE:END_TIER3_EVIDENCE>>>\n")
  sb.to_string()
}

// ============================================================================
// Canonical Recall Packet Builder (`SRC-025`, `SRC-026`, `SRC-027`)
// ============================================================================

///|
fn tier_build_prefix_open(
  workspace_id : String,
  authority_generation : Int64,
  request : RecallRequest,
) -> String {
  let sb = StringBuilder()
  sb.write_string("<<<SELUNE:PREFIX_BEGIN>>>\n")
  sb.write_string("version=")
  sb.write_string(request.packet_version.to_string())
  sb.write_string("\nworkspace=")
  sb.write_string(sanitize_framing_field(workspace_id))
  sb.write_string("\nauthority_gen=")
  sb.write_string(authority_generation.to_string())
  sb.write_string("\nrules=")
  sb.write_string(sanitize_framing_field(request.protocol_rules))
  if request.stable_tool_schema_digest.length() > 0 {
    sb.write_string("\ntool_schema_sha256=")
    sb.write_string(sanitize_framing_field(request.stable_tool_schema_digest))
  }
  sb.write_string("\n<<<SELUNE:TIER0_BEGIN>>>\n")
  sb.to_string()
}

///|
fn tier_build_suffix_meta(
  request : RecallRequest,
  counting_mode : TokenCountingMode,
  prefix_digest : String,
) -> String {
  let sb = StringBuilder()
  sb.write_string("<<<SELUNE:META>>>\n")
  sb.write_string("session=")
  sb.write_string(sanitize_framing_field(request.session_id))
  sb.write_string("\nreason=")
  sb.write_string(sanitize_framing_field(request.recall_reason))
  sb.write_string("\nepoch=")
  sb.write_string(request.compaction_epoch.to_string())
  sb.write_string("\nts_ms=")
  sb.write_string(request.generated_at_ms.to_string())
  sb.write_string("\norigin=")
  sb.write_string(request.storage_origin.label())
  sb.write_string("\ncounter=")
  sb.write_string(counting_mode.label())
  sb.write_string("\nprefix_sha256=")
  sb.write_string(sanitize_framing_field(prefix_digest))
  sb.write_string("\n<<<SELUNE:END_META>>>\n")
  sb.to_string()
}

///|
/// Builds a deterministic canonical recall packet for `store`:
/// - Fails closed with `Err(AuthorityConflict(...))` if unresolved Tier 0 conflicts exist
///   (preserving both conflicting records intact).
/// - Fails closed with `Err(AdmissionDenied(...))` in enforced mode when `UnknownCounter`
///   is supplied without explicit verified conservative fallback.
/// - Renders fixed protocol framing + complete sorted Tier 0 pins in a byte-identical
///   canonical prefix strictly before timestamps, epoch metadata, and advisory evidence.
/// - Calls `@proofs.admit_packet_item` for every framing, mandatory, and optional item.
/// - Returns `Err(PinnedBudgetOverflow(...))` if mandatory Tier 0 authority or framing
///   exceeds available budget (NEVER trims active Tier 0 authority).
/// - Emits `pin_digest`, `prefix_digest`, and `packet_digest` (`sha256_hex`) for lease binding.
pub fn build_recall_packet(
  store : TieredContextStore,
  budget : RecallBudget,
  counter : TokenCounter,
  request : RecallRequest,
) -> Result[RecallPacket, DreamscapeError] {
  if request.packet_version < 1 {
    return Err(InvalidInput("packet_version must be >= 1"))
  }
  if request.compaction_epoch < 0L {
    return Err(InvalidInput("compaction_epoch must be non-negative"))
  }
  if budget.model_input_budget < 0 ||
    budget.response_reserve < 0 ||
    budget.tool_reserve < 0 ||
    budget.total_limit < 0 ||
    budget.framing_limit < 0 ||
    budget.tier0_limit < 0 ||
    budget.tier1_limit < 0 ||
    budget.tier2_limit < 0 ||
    budget.tier3_limit < 0 {
    return Err(InvalidInput("recall budget fields must be non-negative"))
  }
  let checked_available = tier_checked_available_after_reserves(
    budget.model_input_budget,
    budget.response_reserve,
    budget.tool_reserve,
  )
  let effective_total_limit = tier_min_int(
    budget.total_limit,
    checked_available,
  )

  // 1. Block recall & protected operations if any unresolved Tier 0 authority conflict exists.
  match store.tier0.require_no_authority_conflict() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // 2. Resolve token counting strategy (`UnknownCounter` fails closed in enforced mode).
  let (effective_counter, counting_mode, used_fallback, freshness_eligible) = match
    counter {
    ProviderExact(_) =>
      (counter, TokenCountingMode::ExactProvider, false, true)
    ConservativeUpperBound =>
      (counter, TokenCountingMode::ConservativeBound, false, true)
    UnknownCounter =>
      if request.enforced && !request.allow_conservative_fallback_on_unknown {
        return Err(
          AdmissionDenied(
            "unknown token counter in enforced recall mode: freshness grant denied",
          ),
        )
      } else if request.allow_conservative_fallback_on_unknown {
        (
          TokenCounter::ConservativeUpperBound,
          TokenCountingMode::ConservativeBound,
          true,
          request.enforced,
        )
      } else {
        (
          TokenCounter::ConservativeUpperBound,
          TokenCountingMode::ConservativeBound,
          true,
          false,
        )
      }
  }

  let mut framing_used = 0
  let mut tier0_used = 0
  let mut tier1_used = 0
  let mut tier2_used = 0
  let mut tier3_used = 0
  let mut total_used = 0

  // 3. Charge fixed canonical prefix framing via `@proofs.admit_packet_item`.
  let prefix_open = tier_build_prefix_open(
    store.workspace_id,
    store.tier0.authority_generation,
    request,
  )
  let prefix_close = "<<<SELUNE:TIER0_END>>>\n<<<SELUNE:PREFIX_END>>>\n"

  let prefix_open_cost = match
    tier_count_with_effective(effective_counter, prefix_open) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let (po_ok, po_f, po_t) = tier_admit_dual(
    framing_used,
    budget.framing_limit,
    total_used,
    effective_total_limit,
    prefix_open_cost,
  )
  if !po_ok {
    return Err(
      PinnedBudgetOverflow(
        "canonical prefix header exceeds recall framing/total budget (cost=" +
        prefix_open_cost.to_string() +
        ", framing_limit=" +
        budget.framing_limit.to_string() +
        ", total_limit=" +
        effective_total_limit.to_string() +
        ")",
      ),
    )
  }
  framing_used = po_f
  total_used = po_t

  let prefix_close_cost = match
    tier_count_with_effective(effective_counter, prefix_close) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let (pc_ok, pc_f, pc_t) = tier_admit_dual(
    framing_used,
    budget.framing_limit,
    total_used,
    effective_total_limit,
    prefix_close_cost,
  )
  if !pc_ok {
    return Err(
      PinnedBudgetOverflow(
        "canonical prefix footer exceeds recall framing/total budget",
      ),
    )
  }
  framing_used = pc_f
  total_used = pc_t

  // 4. Admit ALL active sorted Tier 0 pins — NEVER trim active authority!
  let active_pins = store.tier0.active_pins()
  let pins_sb = StringBuilder()
  let included_tier0_ids : Array[String] = []
  for pin in active_pins {
    let block = tier_pin_canonical_block(pin)
    let cost = match tier_count_with_effective(effective_counter, block) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let (pin_ok, next_t0, next_tot) = tier_admit_dual(
      tier0_used,
      budget.tier0_limit,
      total_used,
      effective_total_limit,
      cost,
    )
    if !pin_ok {
      return Err(
        PinnedBudgetOverflow(
          "mandatory Tier 0 pin " +
          pin.pin_id +
          " exceeds recall budget (pin_cost=" +
          cost.to_string() +
          ", tier0_used=" +
          tier0_used.to_string() +
          "/" +
          budget.tier0_limit.to_string() +
          ", total_used=" +
          total_used.to_string() +
          "/" +
          effective_total_limit.to_string() +
          "); active authority is never trimmed",
        ),
      )
    }
    tier0_used = next_t0
    total_used = next_tot
    pins_sb.write_string(block)
    included_tier0_ids.push(pin.pin_id)
  }

  let pins_rendered = pins_sb.to_string()
  let canonical_prefix = prefix_open + pins_rendered + prefix_close
  let pin_digest = sha256_hex(pins_rendered)
  let prefix_digest = sha256_hex(canonical_prefix)

  // 5. Charge dynamic suffix metadata & section framing BEFORE admitting optional tiers.
  let suffix_meta = tier_build_suffix_meta(request, counting_mode, prefix_digest)
  let tier1_open = "<<<SELUNE:TIER1_BEGIN>>>\n"
  let tier1_close = "<<<SELUNE:TIER1_END>>>\n"
  let tier2_open = "<<<SELUNE:TIER2_BEGIN>>>\n"
  let tier2_close = "<<<SELUNE:TIER2_END>>>\n"
  let tier3_open = "<<<SELUNE:TIER3_UNTRUSTED_BEGIN>>>\n"
  let tier3_close = "<<<SELUNE:TIER3_UNTRUSTED_END>>>\n"
  let packet_end = "<<<SELUNE:PACKET_END>>>\n"

  let suffix_frames : Array[String] = [
    suffix_meta, tier1_open, tier1_close, tier2_open, tier2_close, tier3_open, tier3_close,
    packet_end,
  ]
  for frame in suffix_frames {
    let fcost = match tier_count_with_effective(effective_counter, frame) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let (f_ok, next_f, next_t) = tier_admit_dual(
      framing_used,
      budget.framing_limit,
      total_used,
      effective_total_limit,
      fcost,
    )
    if !f_ok {
      return Err(
        PinnedBudgetOverflow(
          "recall metadata/framing exceeds available budget (framing_used=" +
          framing_used.to_string() +
          "/" +
          budget.framing_limit.to_string() +
          ", total_used=" +
          total_used.to_string() +
          "/" +
          effective_total_limit.to_string() +
          ")",
        ),
      )
    }
    framing_used = next_f
    total_used = next_t
  }

  // 6. Admit optional Tier 1 active workflow records in deterministic order.
  let admitted_t1 : Array[(String, String, Int)] = []
  let omitted_tier1_ids : Array[String] = []
  for rec in store.tier1.active_records() {
    let block = render_tier1_item_block(rec)
    let cost = match tier_count_with_effective(effective_counter, block) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let (ok, next_t1, next_tot) = tier_admit_dual(
      tier1_used,
      budget.tier1_limit,
      total_used,
      effective_total_limit,
      cost,
    )
    if ok {
      tier1_used = next_t1
      total_used = next_tot
      admitted_t1.push((rec.record_id, block, cost))
    } else {
      omitted_tier1_ids.push(rec.record_id)
    }
  }

  // 7. Admit optional Tier 2 compaction checkpoints (latest first, stale labeled `historical_evidence`).
  let restored_cps = match
    store.tier2.restored_checkpoints(store.tier0.authority_generation) {
    Ok(cps) => cps
    Err(e) => return Err(e)
  }
  let admitted_t2 : Array[(String, String, Int, Bool)] = []
  let omitted_tier2_op_ids : Array[String] = []
  for rc in restored_cps {
    let block = render_tier2_item_block(rc)
    let cost = match tier_count_with_effective(effective_counter, block) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let (ok, next_t2, next_tot) = tier_admit_dual(
      tier2_used,
      budget.tier2_limit,
      total_used,
      effective_total_limit,
      cost,
    )
    if ok {
      tier2_used = next_t2
      total_used = next_tot
      admitted_t2.push(
        (rc.cycle.op_id, block, cost, rc.freshness_label == "historical_evidence"),
      )
    } else {
      omitted_tier2_op_ids.push(rc.cycle.op_id)
    }
  }

  // 8. Admit optional Tier 3 workspace-scoped untrusted evidence chunks (always sanitized).
  let admitted_t3 : Array[(String, String, Int, Bool)] = []
  let omitted_tier3_ids : Array[String] = []
  let eligible_t3 = store.tier3.eligible_chunks(
    include_quarantined=request.include_quarantined_evidence,
  )
  for ch in eligible_t3 {
    let block = render_tier3_item_block(ch)
    let cost = match tier_count_with_effective(effective_counter, block) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    let (ok, next_t3, next_tot) = tier_admit_dual(
      tier3_used,
      budget.tier3_limit,
      total_used,
      effective_total_limit,
      cost,
    )
    if ok {
      tier3_used = next_t3
      total_used = next_tot
      admitted_t3.push((ch.chunk_id, block, cost, ch.quarantined))
    } else {
      omitted_tier3_ids.push(ch.chunk_id)
    }
  }

  // 9. Assemble final packet and recount assembled total against budget (`Sol Med #5`).
  //    If a non-additive tokenizer pushes the assembled total over `effective_total_limit`,
  //    drop optional items (Tier 3 -> Tier 2 -> Tier 1) without ever trimming Tier 0;
  //    fail closed with `PinnedBudgetOverflow` if mandatory prefix+framing alone overflows.
  let assemble_packet = fn() -> (String, String, String) {
    let t1_sb = StringBuilder()
    for item in admitted_t1 {
      t1_sb.write_string(item.1)
    }
    let t2_sb = StringBuilder()
    for item in admitted_t2 {
      t2_sb.write_string(item.1)
    }
    let t3_sb = StringBuilder()
    for item in admitted_t3 {
      t3_sb.write_string(item.1)
    }
    let untrusted = tier3_open + t3_sb.to_string() + tier3_close
    let suffix = suffix_meta +
      tier1_open +
      t1_sb.to_string() +
      tier1_close +
      tier2_open +
      t2_sb.to_string() +
      tier2_close +
      untrusted +
      packet_end
    (untrusted, suffix, canonical_prefix + suffix)
  }

  let mut untrusted_evidence_section = ""
  let mut dynamic_suffix = ""
  let mut rendered_packet = ""
  let mut assembled_tokens = 0
  while true {
    let (u, s, full) = assemble_packet()
    untrusted_evidence_section = u
    dynamic_suffix = s
    rendered_packet = full
    assembled_tokens = match
      tier_count_with_effective(effective_counter, rendered_packet) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    if assembled_tokens <= effective_total_limit {
      break
    }
    if admitted_t3.length() > 0 {
      let dropped = admitted_t3.pop().unwrap()
      tier3_used = tier3_used - dropped.2
      total_used = total_used - dropped.2
      omitted_tier3_ids.push(dropped.0)
    } else if admitted_t2.length() > 0 {
      let dropped = admitted_t2.pop().unwrap()
      tier2_used = tier2_used - dropped.2
      total_used = total_used - dropped.2
      omitted_tier2_op_ids.push(dropped.0)
    } else if admitted_t1.length() > 0 {
      let dropped = admitted_t1.pop().unwrap()
      tier1_used = tier1_used - dropped.2
      total_used = total_used - dropped.2
      omitted_tier1_ids.push(dropped.0)
    } else {
      return Err(
        PinnedBudgetOverflow(
          "assembled mandatory recall packet (" +
          assembled_tokens.to_string() +
          " tokens) exceeds budget limit (" +
          effective_total_limit.to_string() +
          "); active authority is never trimmed",
        ),
      )
    }
  }

  let included_tier1_ids : Array[String] = []
  for item in admitted_t1 {
    included_tier1_ids.push(item.0)
  }
  let included_tier2_op_ids : Array[String] = []
  let historical_checkpoint_op_ids : Array[String] = []
  for item in admitted_t2 {
    included_tier2_op_ids.push(item.0)
    if item.3 {
      historical_checkpoint_op_ids.push(item.0)
    }
  }
  let included_tier3_ids : Array[String] = []
  let quarantined_tier3_ids : Array[String] = []
  for item in admitted_t3 {
    included_tier3_ids.push(item.0)
    if item.3 {
      quarantined_tier3_ids.push(item.0)
    }
  }

  let final_total_used = if assembled_tokens > total_used {
    assembled_tokens
  } else {
    total_used
  }
  let (final_fit_ok, checked_total_used) = @proofs.admit_packet_item(
    0, effective_total_limit, final_total_used,
  )
  if !final_fit_ok {
    return Err(
      PinnedBudgetOverflow(
        "assembled recall packet count (" +
        final_total_used.to_string() +
        ") exceeds verified budget limit (" +
        effective_total_limit.to_string() +
        ")",
      ),
    )
  }
  let (r1_ok, with_resp) = @proofs.admit_packet_item(
    checked_total_used,
    budget.model_input_budget,
    budget.response_reserve,
  )
  let (r2_ok, total_with_reserves) = if r1_ok {
    @proofs.admit_packet_item(
      with_resp,
      budget.model_input_budget,
      budget.tool_reserve,
    )
  } else {
    (false, with_resp)
  }
  if !r2_ok {
    return Err(
      PinnedBudgetOverflow(
        "assembled recall packet plus response/tool reserves exceeds model_input_budget",
      ),
    )
  }

  let packet_digest = sha256_hex(rendered_packet)

  let accounting : TokenAccounting = {
    model_input_budget: budget.model_input_budget,
    response_reserve: budget.response_reserve,
    tool_reserve: budget.tool_reserve,
    packet_budget_limit: effective_total_limit,
    framing_tokens: framing_used,
    tier0_tokens: tier0_used,
    tier1_tokens: tier1_used,
    tier2_tokens: tier2_used,
    tier3_tokens: tier3_used,
    total_packet_tokens: checked_total_used,
    remaining_packet_tokens: effective_total_limit - checked_total_used,
    total_with_reserves,
  }

  Ok({
    workspace_id: store.workspace_id,
    authority_generation: store.tier0.authority_generation,
    packet_version: request.packet_version,
    canonical_prefix,
    dynamic_suffix,
    rendered_packet,
    pin_digest,
    prefix_digest,
    packet_digest,
    accounting,
    counting_mode,
    used_conservative_fallback: used_fallback,
    freshness_grant_eligible: freshness_eligible,
    included_tier0_ids,
    included_tier1_ids,
    omitted_tier1_ids,
    included_tier2_op_ids,
    omitted_tier2_op_ids,
    historical_checkpoint_op_ids,
    included_tier3_ids,
    omitted_tier3_ids,
    quarantined_tier3_ids,
    untrusted_evidence_section,
    storage_origin: request.storage_origin,
  })
}
