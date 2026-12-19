///|
/// Silverfire v1.0.0 Unified Warden Check Registry, Generated Catalogs,
/// Drift Checker, Native Gate-Cited WD-SF Execution over Verified Receipt Bytes,
/// Unbacked Overlay Unknown/L0 Cap, and Tick Receipt Pack/Check/Skip Inventory
/// (`Q09-01`..`Q09-08`).
///
/// Every core registry/overlay safety rule directly invokes proved kernels in
/// `hoskinson/selune_warden/proofs` (`@wproofs`), and every gate-cited `WD-SF`
/// check verifies real decoded `ReceiptV2` bytes through `@ev.GateVerifier`.

///|
pub const CHECK_CATALOG_SCHEMA : String = "selune.warden.check-catalog.v1"

///|
pub const CHECK_CATALOG_MD_PATH : String = "docs/warden/CHECK-CATALOG.md"

///|
pub const CHECK_CATALOG_JSON_PATH : String = "docs/warden/check-catalog.json"

///|
#derive(Eq, Debug)
pub(all) struct CheckDefinitionRecord {
  id : String
  pack : String
  is_core : Bool
  optional : Bool
  severity : Severity
  scope : String
  hold_action : String
  handler_version : String
  has_native_handler : Bool
  fixture : String
  title : String
  description : String
}

///|
#derive(Eq, Debug)
pub(all) struct PackConfig {
  name : String
  enabled : Bool
  disabled_checks : Array[(String, String)]
}

///|
#derive(Eq, Debug)
pub(all) enum RegistryError {
  DuplicateCheckId(String)
  UnknownCheckId(String)
  UnknownPack(String)
  CoreCheckDisableForbidden(pack~ : String, check_id~ : String)
  NonOptionalCheckDisableForbidden(pack~ : String, check_id~ : String)
  CrossPackDisableForbidden(
    pack~ : String,
    owner_pack~ : String,
    check_id~ : String
  )
  EmptySkipReason(pack~ : String, check_id~ : String)
  BypassedCheckPath(check_id~ : String, detail~ : String)
  InvalidCheckDefinition(check_id~ : String, detail~ : String)
}

///|
pub fn RegistryError::to_string(self : RegistryError) -> String {
  @debug.to_string(self)
}

///|
#derive(Eq, Debug)
pub(all) struct ResolvedCheckPlan {
  enabled_packs : Array[String]
  active_checks : Array[CheckDefinitionRecord]
  skipped_checks : Array[SkippedCheckEntry]
}

///|
#derive(Eq, Debug)
pub(all) struct CatalogDriftResult {
  passed : Bool
  md_matches : Bool
  json_matches : Bool
  expected_md_sha256 : String
  actual_md_sha256 : String
  expected_json_sha256 : String
  actual_json_sha256 : String
  differences : Array[String]
}

///|
pub(all) struct WdsfExecutionContext {
  expected_tree : String
  expected_envelope_sha256 : String
  raw_receipt_bytes : Bytes
  issuers : @ev.IssuerRegistry
  trust_catalog : @ev.TrustCatalog
  attachment_store : @ev.AttachmentStore
  read_store : @ev.ReadStore?
  claimed_verdict : @ev.EvidenceStatus?
  claimed_level : @ev.EvidenceLevel?
  require_clean_tree : Bool
  required_goals : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct WdsfCheckOutcome {
  check_id : String
  gate_cited : Bool
  has_native_handler : Bool
  verdict : @ev.EvidenceStatus
  level : @ev.EvidenceLevel
  credited_gate_proof : Bool
  receipt_sha256 : String
  raw_bytes_sha256 : String
  detail : String
}

///|
pub struct WardenCheckRegistry {
  priv definitions : Map[String, CheckDefinitionRecord]
  priv packs : Map[String, Bool]
  priv wdsf_handlers : Map[
    String,
    (@ev.VerifiedReceipt, WdsfExecutionContext) -> (
      @ev.EvidenceStatus,
      @ev.EvidenceLevel,
      String,
    ),
  ]
}

///|
fn q09_lex_compare(a : String, b : String) -> Int {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let n = if ba.length() < bb.length() { ba.length() } else { bb.length() }
  for i = 0; i < n; i = i + 1 {
    let ca = ba[i].to_int()
    let cb = bb[i].to_int()
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if ba.length() < bb.length() {
    -1
  } else if ba.length() > bb.length() {
    1
  } else {
    0
  }
}

///|
fn q09_sort_strings(items : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for s in items {
    out.push(s)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && q09_lex_compare(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn q09_sort_defs(
  items : Array[CheckDefinitionRecord],
) -> Array[CheckDefinitionRecord] {
  let out : Array[CheckDefinitionRecord] = []
  for item in items {
    out.push(item)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && q09_lex_compare(out[j].id, key.id) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn q09_sort_skipped(
  items : Array[SkippedCheckEntry],
) -> Array[SkippedCheckEntry] {
  let out : Array[SkippedCheckEntry] = []
  for item in items {
    out.push(item)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && q09_lex_compare(out[j].id, key.id) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn verdict_from_code(code : Int) -> @ev.EvidenceStatus {
  match code {
    0 => @ev.EvidenceStatus::Proved
    1 => @ev.EvidenceStatus::Passed
    2 => @ev.EvidenceStatus::Failed
    3 => @ev.EvidenceStatus::Disproved
    4 => @ev.EvidenceStatus::Counterexample
    5 => @ev.EvidenceStatus::Timeout
    6 => @ev.EvidenceStatus::Unknown
    7 => @ev.EvidenceStatus::Unsupported
    8 => @ev.EvidenceStatus::Cancelled
    _ => @ev.EvidenceStatus::ToolError
  }
}

///|
fn level_from_code(code : Int) -> @ev.EvidenceLevel {
  match code {
    0 => @ev.EvidenceLevel::L0
    1 => @ev.EvidenceLevel::L1
    2 => @ev.EvidenceLevel::L2
    _ => @ev.EvidenceLevel::L3
  }
}

///|
fn trim_q09(s : String) -> String {
  let b = @utf8.encode(s)
  let mut lo = 0
  let mut hi = b.length()
  while lo < hi &&
        (b[lo] == b' ' || b[lo] == b'\t' || b[lo] == b'\n' || b[lo] == b'\r') {
    lo = lo + 1
  }
  while hi > lo &&
        (
          b[hi - 1] == b' ' ||
          b[hi - 1] == b'\t' ||
          b[hi - 1] == b'\n' ||
          b[hi - 1] == b'\r'
        ) {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(b[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
pub fn WardenCheckRegistry::new() -> WardenCheckRegistry {
  let packs : Map[String, Bool] = Map([])
  packs["core"] = true
  { definitions: Map([]), packs, wdsf_handlers: Map([]) }
}

///|
pub fn WardenCheckRegistry::register_pack(
  self : WardenCheckRegistry,
  pack_name : String,
) -> Result[Unit, RegistryError] {
  let trimmed = trim_q09(pack_name)
  if trimmed == "" {
    return Err(
      InvalidCheckDefinition(check_id="", detail="pack name must be non-empty"),
    )
  }
  self.packs[trimmed] = true
  Ok(())
}

///|
pub fn WardenCheckRegistry::register_check(
  self : WardenCheckRegistry,
  def : CheckDefinitionRecord,
) -> Result[Unit, RegistryError] {
  if trim_q09(def.id) == "" {
    return Err(
      InvalidCheckDefinition(check_id="", detail="check id must be non-empty"),
    )
  }
  if trim_q09(def.pack) == "" {
    return Err(
      InvalidCheckDefinition(
        check_id=def.id,
        detail="pack name must be non-empty",
      ),
    )
  }
  if def.is_core && def.pack != "core" {
    return Err(
      InvalidCheckDefinition(
        check_id=def.id,
        detail="core check must belong to pack 'core'",
      ),
    )
  }
  if def.is_core && def.optional {
    return Err(
      InvalidCheckDefinition(
        check_id=def.id,
        detail="core check cannot be optional (Q09-02)",
      ),
    )
  }
  if trim_q09(def.scope) == "" ||
    trim_q09(def.hold_action) == "" ||
    trim_q09(def.handler_version) == "" ||
    trim_q09(def.fixture) == "" {
    return Err(
      InvalidCheckDefinition(
        check_id=def.id,
        detail="scope, hold_action, handler_version, and fixture must be non-empty (Q09-03)",
      ),
    )
  }
  if self.definitions.contains(def.id) {
    return Err(DuplicateCheckId(def.id))
  }
  self.packs[def.pack] = true
  self.definitions[def.id] = def
  Ok(())
}

///|
pub fn WardenCheckRegistry::register_wdsf_handler(
  self : WardenCheckRegistry,
  check_id : String,
  handler_version : String,
  handler : (@ev.VerifiedReceipt, WdsfExecutionContext) -> (
    @ev.EvidenceStatus,
    @ev.EvidenceLevel,
    String,
  ),
) -> Result[Unit, RegistryError] {
  match self.definitions.get(check_id) {
    None => Err(UnknownCheckId(check_id))
    Some(def) => {
      if trim_q09(handler_version) == "" {
        return Err(
          InvalidCheckDefinition(
            check_id~,
            detail="handler_version must be non-empty",
          ),
        )
      }
      self.definitions[check_id] = {
        ..def,
        handler_version,
        has_native_handler: true,
      }
      self.wdsf_handlers[check_id] = handler
      Ok(())
    }
  }
}

///|
pub fn WardenCheckRegistry::get_check(
  self : WardenCheckRegistry,
  check_id : String,
) -> CheckDefinitionRecord? {
  self.definitions.get(check_id)
}

///|
pub fn WardenCheckRegistry::list_checks(
  self : WardenCheckRegistry,
) -> Array[CheckDefinitionRecord] {
  let raw : Array[CheckDefinitionRecord] = []
  self.definitions.each(fn(_, def) { raw.push(def) })
  q09_sort_defs(raw)
}

///|
pub fn WardenCheckRegistry::list_packs(
  self : WardenCheckRegistry,
) -> Array[String] {
  let raw : Array[String] = []
  self.packs.each(fn(name, _) { raw.push(name) })
  q09_sort_strings(raw)
}

///|
/// Q09-01 negative-control audit: verifies every invoked check id is registered
/// in this unified `WardenCheckRegistry` (rejects checks wired through a
/// hard-coded side filter bypassing the registry).
pub fn WardenCheckRegistry::audit_registered_check_ids(
  self : WardenCheckRegistry,
  invoked_check_ids : Array[String],
) -> Result[Unit, RegistryError] {
  for id in invoked_check_ids {
    if !self.definitions.contains(id) {
      return Err(
        BypassedCheckPath(
          check_id=id,
          detail="check id invoked outside unified WardenCheckRegistry (Q09-01)",
        ),
      )
    }
  }
  Ok(())
}

///|
/// Q09-01, Q09-02, Q09-07, Q09-08: Resolve the active and skipped checks for
/// a Warden tick across `"core"` plus configured named packs.
/// Core checks are always enabled and strictly immune to pack disable requests
/// via proved kernel `@wproofs.q09_pack_can_disable_check`.
pub fn WardenCheckRegistry::resolve_active_checks(
  self : WardenCheckRegistry,
  pack_configs : Array[PackConfig],
) -> Result[ResolvedCheckPlan, RegistryError] {
  let enabled_map : Map[String, Bool] = Map([])
  enabled_map["core"] = true
  let disabled_reason_by_id : Map[String, String] = Map([])

  for cfg in pack_configs {
    if !self.packs.contains(cfg.name) {
      return Err(UnknownPack(cfg.name))
    }
    if cfg.name == "core" && !cfg.enabled {
      return Err(
        CoreCheckDisableForbidden(pack=cfg.name, check_id="pack:core"),
      )
    }
    if cfg.enabled {
      enabled_map[cfg.name] = true
    }
    for pair in cfg.disabled_checks {
      let (check_id, raw_reason) = pair
      let reason = trim_q09(raw_reason)
      let def = match self.definitions.get(check_id) {
        None => return Err(UnknownCheckId(check_id))
        Some(d) => d
      }
      if !@wproofs.q09_skipped_check_valid(
          trim_q09(check_id).length(),
          reason.length(),
        ) {
        return Err(EmptySkipReason(pack=cfg.name, check_id~))
      }
      let pack_owns = def.pack == cfg.name
      if !@wproofs.q09_pack_can_disable_check(
          def.is_core,
          pack_owns,
          def.optional,
        ) {
        if def.is_core {
          return Err(CoreCheckDisableForbidden(pack=cfg.name, check_id~))
        }
        if !pack_owns {
          return Err(
            CrossPackDisableForbidden(
              pack=cfg.name,
              owner_pack=def.pack,
              check_id~,
            ),
          )
        }
        return Err(NonOptionalCheckDisableForbidden(pack=cfg.name, check_id~))
      }
      disabled_reason_by_id[check_id] = reason
    }
  }

  let enabled_packs_raw : Array[String] = []
  enabled_map.each(fn(k, v) { if v { enabled_packs_raw.push(k) } })
  let enabled_packs = q09_sort_strings(enabled_packs_raw)

  let active_raw : Array[CheckDefinitionRecord] = []
  let skipped_raw : Array[SkippedCheckEntry] = []

  for def in self.list_checks() {
    let pack_active = match enabled_map.get(def.pack) {
      Some(true) => true
      _ => false
    }
    if !pack_active {
      let reason = "pack '" + def.pack + "' not enabled on this tick"
      if @wproofs.q09_skipped_check_valid(def.id.length(), reason.length()) {
        skipped_raw.push({ id: def.id, pack: def.pack, reason })
      }
    } else {
      match disabled_reason_by_id.get(def.id) {
        Some(reason) =>
          // Re-verify core immunity before skipping
          if !@wproofs.q09_pack_can_disable_check(
              def.is_core,
              true,
              def.optional,
            ) {
            return Err(
              CoreCheckDisableForbidden(pack=def.pack, check_id=def.id),
            )
          } else {
            skipped_raw.push({ id: def.id, pack: def.pack, reason })
          }
        None => active_raw.push(def)
      }
    }
  }

  Ok({
    enabled_packs,
    active_checks: q09_sort_defs(active_raw),
    skipped_checks: q09_sort_skipped(skipped_raw),
  })
}

///|
fn find_ext_bool(
  exts : Array[@ev.ExtensionSlot],
  key : String,
) -> Bool? {
  for slot in exts {
    if slot.key == key {
      match slot.value {
        @ev.ExtensionValue::ExtBool(b) => return Some(b)
        _ => return None
      }
    }
  }
  None
}

///|
fn find_ext_int(
  exts : Array[@ev.ExtensionSlot],
  key : String,
) -> Int? {
  for slot in exts {
    if slot.key == key {
      match slot.value {
        @ev.ExtensionValue::ExtInt(n) => return Some(n)
        _ => return None
      }
    }
  }
  None
}

///|
fn is_standard_lean_axiom(ax : String) -> Bool {
  ax == "propext" || ax == "Classical.choice" || ax == "Quot.sound"
}

///|
/// Map a ReceiptV2 backend string to its proved-kernel backend class code (`W2-07`):
///   0 = empty / unrecognized
///   1 = moon-prove
///   2 = Lean / MARS-audit / Veil (`lean4`, `lean`, `mars-audit`, `veil`)
///   3 = other recognized non-empty backend
fn classify_wdsf_backend_code(backend : String) -> Int {
  let b = trim_q09(backend)
  if b == "" {
    0
  } else if b == "moon-prove" {
    1
  } else if b == "lean4" || b == "lean" || b == "mars-audit" || b == "veil" {
    2
  } else {
    3
  }
}

///|
/// Expected backend class code for each native `WD-SF-*` check (`W2-07`):
///   - `WD-SF-007` requires `moon-prove` (`1`)
///   - `WD-SF-009` and `WD-SF-012` require a Lean backend (`2`)
///   - `WD-SF-004`, `WD-SF-008`, `WD-SF-015` accept any recognized non-empty backend (`0`)
fn expected_backend_code_for_wdsf(check_id : String) -> Int {
  match check_id {
    "WD-SF-007" => 1
    "WD-SF-009" => 2
    "WD-SF-012" => 2
    _ => 0
  }
}

///|
/// Whether `check_id` requires a non-empty audited declaration/goal set in
/// `per_goal_axioms` (`W2-07`: empty `per_goal_axioms` MUST fail closed on `WD-SF-012`).
fn requires_nonempty_goals_for_wdsf(check_id : String) -> Bool {
  check_id == "WD-SF-012"
}

///|
/// Authoritatively resolve `(is_registered, has_native_handler)` from this
/// `WardenCheckRegistry` (NEVER from caller-supplied booleans).
pub fn WardenCheckRegistry::has_authoritative_native_handler(
  self : WardenCheckRegistry,
  check_id : String,
) -> (Bool, Bool) {
  match self.definitions.get(check_id) {
    None => (false, false)
    Some(def) =>
      if def.pack == "silverfire" {
        (true, def.has_native_handler && self.wdsf_handlers.contains(check_id))
      } else {
        (true, def.has_native_handler)
      }
  }
}

///|
/// Inspect `per_goal_axioms` for completeness, standard-axiom compliance, and
/// exact coverage of the independently supplied `required_goals` declaration set (`W2-07`).
/// Returns `(required_count, matched_required_count, audited_goal_count, all_names_nonempty, all_axioms_standard, first_violation)`.
fn inspect_audited_goals(
  goals : Array[@ev.GoalAxioms],
  required_goals : Array[String],
) -> (Int, Int, Int, Bool, Bool, String) {
  let mut all_names_nonempty = true
  let mut all_axioms_standard = true
  let mut first_violation = ""
  let audited_set : Map[String, Bool] = Map([])
  for ga in goals {
    let gname = trim_q09(ga.goal)
    if gname == "" {
      all_names_nonempty = false
      if first_violation == "" {
        first_violation = "audited goal entry has empty declaration name"
      }
    }
    let mut goal_standard = true
    for ax in ga.axioms {
      if !is_standard_lean_axiom(ax) {
        all_axioms_standard = false
        goal_standard = false
        if first_violation == "" {
          first_violation = "forbidden axiom '" +
            ax +
            "' in goal '" +
            ga.goal +
            "'"
        }
      }
    }
    if gname != "" && goal_standard {
      audited_set[gname] = true
    }
  }
  let unique_req : Array[String] = []
  let seen_req : Map[String, Bool] = Map([])
  for req in required_goals {
    let rname = trim_q09(req)
    if rname == "" {
      all_names_nonempty = false
      if first_violation == "" {
        first_violation = "required goal entry has empty declaration name"
      }
    } else if !seen_req.contains(rname) {
      seen_req[rname] = true
      unique_req.push(rname)
    }
  }
  let mut matched_required = 0
  for rname in unique_req {
    if audited_set.contains(rname) {
      matched_required = matched_required + 1
    } else if first_violation == "" {
      first_violation = "missing-required-goal: declaration '" +
        rname +
        "' absent from audited per_goal_axioms"
    }
  }
  (
    unique_req.length(),
    matched_required,
    goals.length(),
    all_names_nonempty,
    all_axioms_standard,
    first_violation,
  )
}

///|
/// Native handler for `WD-SF-004` (CRITICAL: receipt binds current tree,
/// raw bytes SHA-256, self-digest, attachments, reads, and clean tree).
fn wdsf_004_handler(
  verified : @ev.VerifiedReceipt,
  ctx : WdsfExecutionContext,
) -> (@ev.EvidenceStatus, @ev.EvidenceLevel, String) {
  let rec = verified.receipt()
  if rec.tree() != ctx.expected_tree {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-004 tree mismatch: expected=" +
      ctx.expected_tree +
      " actual=" +
      rec.tree(),
    )
  }
  if ctx.require_clean_tree && rec.dirty_count() != 0 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-004 dirty tree credited: dirty_count=" +
      rec.dirty_count().to_string(),
    )
  }
  if verified.raw_bytes_sha256() != ctx.expected_envelope_sha256 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-004 raw bytes SHA-256 mismatch",
    )
  }
  match rec.verify_self_digest() {
    Err(e) =>
      return (
        @ev.EvidenceStatus::Failed,
        @ev.EvidenceLevel::L0,
        "WD-SF-004 self-digest check failed: " + @debug.to_string(e),
      )
    Ok(_) => ()
  }
  if !rec.result().is_positive() {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-004 underlying receipt verdict is not positive: " +
      rec.result().as_str(),
    )
  }
  (
    @ev.EvidenceStatus::Passed,
    rec.evidence_level(),
    "WD-SF-004 verified receipt bytes, self-digest, tree=" + rec.tree(),
  )
}

///|
/// Native handler for `WD-SF-007` (HIGH: dual-prelude `moon prove` kernel receipt).
fn wdsf_007_handler(
  verified : @ev.VerifiedReceipt,
  ctx : WdsfExecutionContext,
) -> (@ev.EvidenceStatus, @ev.EvidenceLevel, String) {
  let rec = verified.receipt()
  if rec.tree() != ctx.expected_tree {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-007 tree mismatch",
    )
  }
  if rec.backend() != "moon-prove" {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-007 expected backend=moon-prove, got " + rec.backend(),
    )
  }
  let math_ok = match
    find_ext_bool(rec.extensions(), "x-sf.prelude_math_proved") {
    Some(true) => true
    _ => false
  }
  let mach_ok = match
    find_ext_bool(rec.extensions(), "x-sf.prelude_machine_int_proved") {
    Some(true) => true
    _ => false
  }
  let goals_proved = match find_ext_int(rec.extensions(), "x-sf.goals_proved") {
    Some(n) => n
    None => 0
  }
  if !rec.result().is_positive() || !math_ok || !mach_ok || goals_proved <= 0 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-007 requires positive verdict, both math and machine-int preludes proved, and goals_proved > 0",
    )
  }
  let capped_level = if rec.evidence_level().to_rank() >
    @ev.EvidenceLevel::L2.to_rank() {
    @ev.EvidenceLevel::L2
  } else {
    rec.evidence_level()
  }
  (
    @ev.EvidenceStatus::Proved,
    capped_level,
    "WD-SF-007 dual-prelude moon prove verified (" +
    goals_proved.to_string() +
    " goals)",
  )
}

///|
/// Native handler for `WD-SF-008` (HIGH: production imports and calls proved kernel).
fn wdsf_008_handler(
  verified : @ev.VerifiedReceipt,
  ctx : WdsfExecutionContext,
) -> (@ev.EvidenceStatus, @ev.EvidenceLevel, String) {
  let rec = verified.receipt()
  if rec.tree() != ctx.expected_tree {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-008 tree mismatch",
    )
  }
  let call_sites = match
    find_ext_int(rec.extensions(), "x-sf.production_call_sites") {
    Some(n) => n
    None => 0
  }
  if !rec.result().is_positive() ||
    call_sites <= 0 ||
    rec.reads().length() == 0 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-008 requires positive verdict, production_call_sites > 0, and hashed read entries",
    )
  }
  (
    @ev.EvidenceStatus::Passed,
    rec.evidence_level(),
    "WD-SF-008 verified " +
    call_sites.to_string() +
    " production call sites over hashed reads",
  )
}

///|
/// Native handler for `WD-SF-009` (HIGH: non-vacuous statements, witnesses, drops, and TrustCatalog).
fn wdsf_009_handler(
  verified : @ev.VerifiedReceipt,
  ctx : WdsfExecutionContext,
) -> (@ev.EvidenceStatus, @ev.EvidenceLevel, String) {
  let rec = verified.receipt()
  if rec.tree() != ctx.expected_tree {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-009 tree mismatch",
    )
  }
  if classify_wdsf_backend_code(rec.backend()) != 2 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-009 expected Lean/MARS-audit backend, got " + rec.backend(),
    )
  }
  match ctx.trust_catalog.verify_receipt_trust(rec) {
    Err(e) =>
      return (
        @ev.EvidenceStatus::Failed,
        @ev.EvidenceLevel::L0,
        "WD-SF-009 trust catalog violation: " + @debug.to_string(e),
      )
    Ok(_) => ()
  }
  let witness_ok = match
    find_ext_bool(rec.extensions(), "x-sf.witness_verified") {
    Some(true) => true
    _ => false
  }
  let drops_ok = match find_ext_bool(rec.extensions(), "x-sf.drops_verified") {
    Some(true) => true
    _ => false
  }
  if !rec.result().is_positive() || !witness_ok || !drops_ok {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-009 requires positive verdict with witness_verified=true and drops_verified=true",
    )
  }
  (
    @ev.EvidenceStatus::Passed,
    rec.evidence_level(),
    "WD-SF-009 verified witness, premise drops, and TrustCatalog closure",
  )
}

///|
/// Native handler for `WD-SF-012` (CRITICAL: Lean trust budget — standard axioms only).
/// Enforces expected Lean backend (never `moon-prove`), non-empty audited goal list
/// (even an axiom-free goal MUST carry an explicit entry), clean tree, exact hash,
/// TrustCatalog closure, and `Proved` underlying verdict (no verdict upgrade).
fn wdsf_012_handler(
  verified : @ev.VerifiedReceipt,
  ctx : WdsfExecutionContext,
) -> (@ev.EvidenceStatus, @ev.EvidenceLevel, String) {
  let rec = verified.receipt()
  if rec.tree() != ctx.expected_tree {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-012 tree mismatch",
    )
  }
  if ctx.require_clean_tree && rec.dirty_count() != 0 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-012 dirty tree credited: dirty_count=" +
      rec.dirty_count().to_string(),
    )
  }
  if verified.raw_bytes_sha256() != ctx.expected_envelope_sha256 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-012 raw bytes SHA-256 mismatch",
    )
  }
  if classify_wdsf_backend_code(rec.backend()) != 2 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-012 expected Lean backend (lean4/lean/mars-audit/veil), got '" +
      rec.backend() +
      "'",
    )
  }
  match ctx.trust_catalog.verify_receipt_trust(rec) {
    Err(e) =>
      return (
        @ev.EvidenceStatus::Failed,
        @ev.EvidenceLevel::L0,
        "WD-SF-012 trust catalog rejection: " + @debug.to_string(e),
      )
    Ok(_) => ()
  }
  let (
    req_count,
    matched_req_count,
    goal_count,
    all_names_nonempty,
    all_axioms_standard,
    violation,
  ) = inspect_audited_goals(rec.per_goal_axioms(), ctx.required_goals)
  if req_count == 0 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-012 missing-required-goal: independent required_goals set must be non-empty",
    )
  }
  if goal_count == 0 {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-012 requires non-empty per_goal_axioms audited declaration set (explicit entry required even for axiom-free goals)",
    )
  }
  if !@wproofs.q09_wdsf_backend_and_goals_valid(
      2,
      classify_wdsf_backend_code(rec.backend()),
      true,
      req_count,
      matched_req_count,
      goal_count,
      all_names_nonempty,
      all_axioms_standard,
    ) {
    let msg = if violation != "" {
      "WD-SF-012 " + violation
    } else {
      "WD-SF-012 missing-required-goal: covered " +
      matched_req_count.to_string() +
      "/" +
      req_count.to_string() +
      " required declarations"
    }
    return (@ev.EvidenceStatus::Failed, @ev.EvidenceLevel::L0, msg)
  }
  if rec.result() != @ev.EvidenceStatus::Proved {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-012 underlying receipt verdict must be proved (got " +
      rec.result().as_str() +
      ")",
    )
  }
  (
    @ev.EvidenceStatus::Proved,
    rec.evidence_level(),
    "WD-SF-012 verified Lean standard axiom trust budget covering " +
    matched_req_count.to_string() +
    "/" +
    req_count.to_string() +
    " required goal(s) across " +
    goal_count.to_string() +
    " audited goal(s)",
  )
}

///|
/// Native handler for `WD-SF-015` (CRITICAL: report does not upgrade verdict or evidence tier).
fn wdsf_015_handler(
  verified : @ev.VerifiedReceipt,
  ctx : WdsfExecutionContext,
) -> (@ev.EvidenceStatus, @ev.EvidenceLevel, String) {
  let rec = verified.receipt()
  if rec.tree() != ctx.expected_tree {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-015 tree mismatch",
    )
  }
  let obs_v = rec.result()
  let obs_l = rec.evidence_level()
  let claim_v = match ctx.claimed_verdict {
    Some(v) => v
    None => obs_v
  }
  let claim_l = match ctx.claimed_level {
    Some(l) => l
    None => obs_l
  }
  if !@wproofs.q09_verdict_not_upgraded(
      obs_v.code(),
      claim_v.code(),
      obs_l.to_rank(),
      claim_l.to_rank(),
    ) {
    return (
      @ev.EvidenceStatus::Failed,
      @ev.EvidenceLevel::L0,
      "WD-SF-015 illegal upgrade rejected: observed=(" +
      obs_v.as_str() +
      "," +
      obs_l.as_str() +
      ") claimed=(" +
      claim_v.as_str() +
      "," +
      claim_l.as_str() +
      ")",
    )
  }
  (
    @ev.EvidenceStatus::Passed,
    obs_l,
    "WD-SF-015 verified non-upgradable verdict/tier lattice",
  )
}

///|
/// Q09-05 & Q09-06: Execute a `WD-SF-*` check via the unified registry.
/// - If `gate_cited == true`: REQUIRES a registered native handler AND verified
///   decoded `ReceiptV2` bytes through `@ev.GateVerifier::ingest_receipt_bytes`.
///   Unbacked overlay records cited by a gate are strictly REJECTED (`Failed`, `L0`).
/// - If `gate_cited == false` and the check has NO native handler: ALWAYS emits
///   `verdict = Unknown`, `level = L0`, `credited_gate_proof = false` via proved
///   kernels `@wproofs.q09_overlay_effective_verdict` / `q09_overlay_effective_level`.
pub fn WardenCheckRegistry::evaluate_wdsf_check(
  self : WardenCheckRegistry,
  check_id : String,
  gate_cited : Bool,
  ctx : WdsfExecutionContext,
) -> WdsfCheckOutcome {
  let (is_registered, has_handler) = self.has_authoritative_native_handler(
    check_id,
  )
  let handler_opt = self.wdsf_handlers.get(check_id)

  if !has_handler {
    if gate_cited {
      // Q09-05 negative control: gate rejects unbacked overlay check
      if !@wproofs.q09_gate_cited_check_admissible(
          is_registered, false, false, false, false, false, false,
        ) {
        return {
          check_id,
          gate_cited: true,
          has_native_handler: false,
          verdict: @ev.EvidenceStatus::Failed,
          level: @ev.EvidenceLevel::L0,
          credited_gate_proof: false,
          receipt_sha256: "",
          raw_bytes_sha256: @ev.sha256_bytes_hex(ctx.raw_receipt_bytes),
          detail: "release gate rejected unbacked WD-SF overlay check '" +
          check_id +
          "' (no native handler; Q09-05)",
        }
      }
    }
    // Q09-06: unbacked overlay ALWAYS yields unknown / L0 with zero gate credit
    let eff_v = verdict_from_code(
      @wproofs.q09_overlay_effective_verdict(
        false,
        @ev.EvidenceStatus::Unknown.code(),
      ),
    )
    let eff_l = level_from_code(
      @wproofs.q09_overlay_effective_level(
        false,
        @ev.EvidenceLevel::L0.to_rank(),
      ),
    )
    return {
      check_id,
      gate_cited: false,
      has_native_handler: false,
      verdict: eff_v,
      level: eff_l,
      credited_gate_proof: false,
      receipt_sha256: "",
      raw_bytes_sha256: @ev.sha256_bytes_hex(ctx.raw_receipt_bytes),
      detail: "overlay record '" +
      check_id +
      "' has no native handler; capped at unknown/L0 (Q09-06)",
    }
  }

  // Native handler is present: MUST verify decoded ReceiptV2 bytes independently first!
  let verifier = @ev.GateVerifier::new(
    issuers=ctx.issuers,
    trust_catalog=ctx.trust_catalog,
  )
  let verified_res = verifier.ingest_receipt_bytes(
    ctx.raw_receipt_bytes,
    attachment_store=ctx.attachment_store,
    expected_envelope_sha256=ctx.expected_envelope_sha256,
    read_store=ctx.read_store,
  )
  match verified_res {
    Err(err) => {
      let admissible = @wproofs.q09_gate_cited_check_admissible(
        is_registered, true, false, false, false, false, false,
      )
      if !admissible {
        return {
          check_id,
          gate_cited,
          has_native_handler: true,
          verdict: @ev.EvidenceStatus::Failed,
          level: @ev.EvidenceLevel::L0,
          credited_gate_proof: false,
          receipt_sha256: "",
          raw_bytes_sha256: @ev.sha256_bytes_hex(ctx.raw_receipt_bytes),
          detail: "Receipt byte verification failed for " +
          check_id +
          ": " +
          @debug.to_string(err),
        }
      }
      {
        check_id,
        gate_cited,
        has_native_handler: true,
        verdict: @ev.EvidenceStatus::Failed,
        level: @ev.EvidenceLevel::L0,
        credited_gate_proof: false,
        receipt_sha256: "",
        raw_bytes_sha256: @ev.sha256_bytes_hex(ctx.raw_receipt_bytes),
        detail: "Receipt byte verification failed for " + check_id,
      }
    }
    Ok(verified) => {
      let rec = verified.receipt()
      let tree_matches = ctx.expected_tree != "" &&
        rec.tree() == ctx.expected_tree &&
        (!ctx.require_clean_tree || rec.dirty_count() == 0)
      let hash_matches = verified.raw_bytes_sha256() ==
        ctx.expected_envelope_sha256
      let expected_b = expected_backend_code_for_wdsf(check_id)
      let actual_b = classify_wdsf_backend_code(rec.backend())
      let req_goals = requires_nonempty_goals_for_wdsf(check_id)
      let (
        req_count,
        matched_req_count,
        goal_count,
        all_names_nonempty,
        all_axioms_standard,
        goal_violation,
      ) = inspect_audited_goals(rec.per_goal_axioms(), ctx.required_goals)
      let bg_ok = @wproofs.q09_wdsf_backend_and_goals_valid(
        expected_b, actual_b, req_goals, req_count, matched_req_count, goal_count,
        all_names_nonempty, all_axioms_standard,
      )
      let backend_ok = actual_b > 0 &&
        (expected_b == 0 || actual_b == expected_b)
      let goals_ok = (
          !req_goals ||
          (
            req_count > 0 &&
            goal_count >= req_count &&
            matched_req_count == req_count
          )
        ) &&
        all_names_nonempty &&
        all_axioms_standard
      let admissible = @wproofs.q09_gate_cited_check_admissible(
        is_registered,
        has_handler,
        true,
        tree_matches,
        hash_matches,
        backend_ok,
        goals_ok && bg_ok,
      )
      if !admissible {
        let reason = if !tree_matches {
          check_id +
          " tree/cleanliness mismatch: expected_tree=" +
          ctx.expected_tree +
          " actual_tree=" +
          rec.tree() +
          " dirty_count=" +
          rec.dirty_count().to_string()
        } else if !hash_matches {
          check_id + " raw bytes SHA-256 mismatch"
        } else if !backend_ok {
          check_id +
          " backend mismatch: receipt backend '" +
          rec.backend() +
          "' is not valid for " +
          check_id
        } else if req_goals && req_count == 0 {
          check_id +
          " missing-required-goal: independent required_goals set must be non-empty"
        } else if req_goals && goal_count == 0 {
          check_id +
          " empty per_goal_axioms rejected: explicit audited declaration set required"
        } else if goal_violation != "" {
          check_id + " " + goal_violation
        } else {
          check_id + " failed admissibility gate"
        }
        return {
          check_id,
          gate_cited,
          has_native_handler: true,
          verdict: @ev.EvidenceStatus::Failed,
          level: @ev.EvidenceLevel::L0,
          credited_gate_proof: false,
          receipt_sha256: rec.receipt_sha256(),
          raw_bytes_sha256: verified.raw_bytes_sha256(),
          detail: reason,
        }
      }
      match handler_opt {
        None =>
          {
            check_id,
            gate_cited,
            has_native_handler: false,
            verdict: @ev.EvidenceStatus::Failed,
            level: @ev.EvidenceLevel::L0,
            credited_gate_proof: false,
            receipt_sha256: "",
            raw_bytes_sha256: verified.raw_bytes_sha256(),
            detail: "missing handler entry for " + check_id,
          }
        Some(handler) => {
          let (raw_v, raw_l, detail) = handler(verified, ctx)
          let eff_v = verdict_from_code(
            @wproofs.q09_overlay_effective_verdict(true, raw_v.code()),
          )
          let eff_l = level_from_code(
            @wproofs.q09_overlay_effective_level(true, raw_l.to_rank()),
          )
          if !@wproofs.q09_verdict_not_upgraded(
              rec.result().code(),
              eff_v.code(),
              rec.evidence_level().to_rank(),
              eff_l.to_rank(),
            ) {
            return {
              check_id,
              gate_cited,
              has_native_handler: true,
              verdict: @ev.EvidenceStatus::Failed,
              level: @ev.EvidenceLevel::L0,
              credited_gate_proof: false,
              receipt_sha256: rec.receipt_sha256(),
              raw_bytes_sha256: verified.raw_bytes_sha256(),
              detail: check_id +
              " refused verdict/level upgrade over observed receipt",
            }
          }
          let credited = @wproofs.q09_recompute_gate_credit(
            gate_cited,
            admissible,
            eff_v.code(),
          )
          {
            check_id,
            gate_cited,
            has_native_handler: true,
            verdict: eff_v,
            level: eff_l,
            credited_gate_proof: credited,
            receipt_sha256: rec.receipt_sha256(),
            raw_bytes_sha256: verified.raw_bytes_sha256(),
            detail,
          }
        }
      }
    }
  }
}

///|
/// Build an `OverlayTickRecord` for any registered check lacking a native handler
/// (`Q09-06`), enforcing `unknown` + `L0` through proved kernels.
pub fn WardenCheckRegistry::unbacked_overlay_record(
  self : WardenCheckRegistry,
  check_id : String,
) -> Result[OverlayTickRecord, RegistryError] {
  match self.definitions.get(check_id) {
    None => Err(UnknownCheckId(check_id))
    Some(def) => {
      let has_native = def.has_native_handler &&
        self.wdsf_handlers.contains(check_id)
      let eff_v = verdict_from_code(
        @wproofs.q09_overlay_effective_verdict(
          has_native,
          @ev.EvidenceStatus::Unknown.code(),
        ),
      )
      let eff_l = level_from_code(
        @wproofs.q09_overlay_effective_level(
          has_native,
          @ev.EvidenceLevel::L0.to_rank(),
        ),
      )
      Ok({
        id: def.id,
        pack: def.pack,
        has_native_handler: has_native,
        result: eff_v.as_str(),
        level: eff_l.as_str(),
        credited_gate_proof: false,
        receipt_sha256: "",
        detail: if has_native {
          "native handler registered (" +
          def.handler_version +
          "); awaiting bound Receipt bytes"
        } else {
          "overlay record without native handler; emitted unknown/L0 (Q09-06)"
        },
      })
    }
  }
}

///|
/// Q09-06 / W2-07 negative-control validator against an explicit authoritative
/// `WardenCheckRegistry`: resolves handler presence STRICTLY from `reg` (NEVER
/// trusting caller-supplied `rec.has_native_handler`), rejects spoofed handler
/// flags, unregistered checks, inflated unbacked overlays, or gate credit
/// lacking a valid SHA-256 receipt digest or positive verdict.
pub fn validate_overlay_tick_record_with_registry(
  reg : WardenCheckRegistry,
  rec : OverlayTickRecord,
) -> Result[Unit, String] {
  if trim_q09(rec.id) == "" {
    return Err("overlay tick record has empty check id")
  }
  let (is_registered, registry_has_native) = reg.has_authoritative_native_handler(
    rec.id,
  )
  if !is_registered {
    return Err(
      "Q09-06 violation: overlay tick record references unregistered check '" +
      rec.id +
      "'",
    )
  }
  if rec.has_native_handler != registry_has_native {
    return Err(
      "Q09-06 violation: overlay tick record '" +
      rec.id +
      "' claimed has_native_handler=" +
      (if rec.has_native_handler { "true" } else { "false" }) +
      " contradicting authoritative WardenCheckRegistry (registry=" +
      (if registry_has_native { "true" } else { "false" }) +
      ")",
    )
  }
  let v = match @ev.parse_evidence_verdict_v2(rec.result) {
    Ok(v) => v
    Err(_) =>
      return Err(
        "overlay tick record '" +
        rec.id +
        "' has invalid verdict word '" +
        rec.result +
        "'",
      )
  }
  let l = match @ev.EvidenceLevel::parse(rec.level) {
    Ok(l) => l
    Err(_) =>
      return Err(
        "overlay tick record '" +
        rec.id +
        "' has invalid evidence level '" +
        rec.level +
        "'",
      )
  }
  let has_verified_receipt_sha = is_exact_sha256_lower_hex(rec.receipt_sha256)
  if !@wproofs.q09_overlay_record_valid(
      is_registered,
      registry_has_native,
      rec.has_native_handler,
      v.code(),
      l.to_rank(),
      rec.credited_gate_proof,
      has_verified_receipt_sha,
    ) {
    if !registry_has_native {
      return Err(
        "Q09-06 violation: unbacked overlay record '" +
        rec.id +
        "' emitted inflated verdict='" +
        rec.result +
        "' level='" +
        rec.level +
        "' credited_gate_proof=" +
        (if rec.credited_gate_proof { "true" } else { "false" }) +
        " (must be result='unknown', level='L0', credited_gate_proof=false)",
      )
    }
    return Err(
      "Q09-06 violation: overlay record '" +
      rec.id +
      "' illegally set credited_gate_proof=true without verified receipt SHA-256 and positive verdict",
    )
  }
  Ok(())
}

///|
/// Q09-06 / W2-07 validator using the authoritative default `WardenCheckRegistry`.
pub fn validate_overlay_tick_record(
  rec : OverlayTickRecord,
) -> Result[Unit, String] {
  validate_overlay_tick_record_with_registry(
    WardenCheckRegistry::default_registry(),
    rec,
  )
}

///|
/// Default unified Selune Warden check registry containing all core `WD-*`
/// checks, `"crypto"` pack checks, `"selune-product"` pack checks, and
/// `"silverfire"` (`WD-SF-001`..`WD-SF-016`) checks with native handlers for
/// gate-cited `WD-SF` checks (`004`, `007`, `008`, `009`, `012`, `015`).
pub fn WardenCheckRegistry::default_registry() -> WardenCheckRegistry {
  let reg = WardenCheckRegistry::new()
  let defs : Array[CheckDefinitionRecord] = [
    // --- Core checks (immune to pack disable, Q09-02) ---
    {
      id: "WD-ATTR-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Critical,
      scope: "run",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::attribution_trailer_blocking",
      title: "AI co-author trailer leak",
      description: "Detects automated co-author trailers carrying bot or tool identity across the repository.",
    },
    {
      id: "WD-ATTR-002",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "path",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::attribution_word_boundary",
      title: "Model or vendor attribution token in deliverable",
      description: "Detects standalone word-boundary model or vendor attribution tokens in deliverable files.",
    },
    {
      id: "WD-CAT-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "run",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_04_catalog_drift",
      title: "Committed check catalog drift",
      description: "Fails when committed Markdown or JSON check catalogs diverge from freshly generated registry output.",
    },
    {
      id: "WD-COLLECT-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "host",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::collection_integrity",
      title: "Repository walk truncated or errored",
      description: "Fail-closed guard when filesystem enumeration hits depth, count, or I/O limits.",
    },
    {
      id: "WD-COLLECT-002",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "host",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::collection_integrity",
      title: "File read truncated or failed during tick",
      description: "Fail-closed guard when audited source or receipt files cannot be read completely.",
    },
    {
      id: "WD-COLLECT-003",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "host",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::collection_integrity",
      title: "Host probe failure during tick",
      description: "Fail-closed guard when git or OS telemetry probes fail.",
    },
    {
      id: "WD-COORD-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "run",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_idle_saturation",
      title: "Coordinator idle-cell saturation violation",
      description: "Flags more than 2 idle worker cells while unblocked tasks remain in the queue.",
    },
    {
      id: "WD-COORD-002",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "run",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_solo_drift",
      title: "Coordinator solo-implementor drift",
      description: "Flags direct product edits made by the coordinator outside its orchestration role.",
    },
    {
      id: "WD-COORD-003",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Critical,
      scope: "run",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_tick0_arming",
      title: "Coordinator Tick-0 Warden or gameplan violation",
      description: "Flags missing, malformed, or unarmed Tick-0 coordinator gameplan state.",
    },
    {
      id: "WD-COORD-004",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Critical,
      scope: "cell",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_write_overlap",
      title: "Coordinator disjoint write-ownership violation",
      description: "Flags overlapping cell write grants or writes targeting frozen paths.",
    },
    {
      id: "WD-COORD-005",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "run",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_dag_cycle",
      title: "Coordinator task dependency DAG violation",
      description: "Flags cycles or dangling dependency edges in the coordinator task graph.",
    },
    {
      id: "WD-COORD-006",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "run",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_formal_tools",
      title: "Coordinator unscheduled formal tool",
      description: "Flags installed formal verification tools absent from task schedules.",
    },
    {
      id: "WD-COORD-007",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Critical,
      scope: "run",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_evidence_upgrade",
      title: "Coordinator non-upgradable evidence lattice violation",
      description: "Flags any task claiming an assurance tier or verdict stronger than observed evidence.",
    },
    {
      id: "WD-COORD-008",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "cell",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_hang_heartbeat",
      title: "Coordinator worker hang or heartbeat staleness",
      description: "Flags hung workers (>= 1800s without progress) or stale heartbeats (>= 300s).",
    },
    {
      id: "WD-COORD-DISK",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Critical,
      scope: "host",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_disk_budget",
      title: "Coordinator host disk safety violation",
      description: "Flags coordinator gameplan disk-stop flag or insufficient free disk space.",
    },
    {
      id: "WD-COORD-RAM",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "host",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v033_coord_wbtest.mbt::coord_ram_budget",
      title: "Coordinator host RAM budget violation",
      description: "Flags active cell memory allocations exceeding safe host RAM headroom.",
    },
    {
      id: "WD-DRIFT-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "path",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::proof_mirror_drift",
      title: "Formal proof-mirror semantic or digest drift",
      description: "Detects missing proof-scope declarations or body-token/SHA-256 drift between production and proof kernels.",
    },
    {
      id: "WD-GIT-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Medium,
      scope: "run",
      hold_action: "hold_strict_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::stale_branches",
      title: "Stale local git branches",
      description: "Detects uncleaned non-primary local git branches outside active worktrees.",
    },
    {
      id: "WD-HOST-SCRATCH",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "host",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::host_safety_scratch",
      title: "Host RAM-scratch utilization or probe violation",
      description: "Enforces SELUNE_WARDEN_SCRATCH_DIR utilization < 80% and valid statvfs probe.",
    },
    {
      id: "WD-HOST-SHM",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Medium,
      scope: "host",
      hold_action: "hold_strict_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::host_safety_shm",
      title: "Host /dev/shm usage above ceiling",
      description: "Flags /dev/shm usage exceeding 1024 MiB.",
    },
    {
      id: "WD-HOST-STOP",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Critical,
      scope: "host",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::host_safety_stop",
      title: "Host disk-governor STOP flag active",
      description: "Unconditionally halts dispatch and fails gates when disk-governor STOP flag exists.",
    },
    {
      id: "WD-HOST-TMP",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Medium,
      scope: "host",
      hold_action: "hold_strict_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::host_safety_tmp",
      title: "Host /tmp usage above ceiling",
      description: "Flags /tmp usage exceeding 1024 MiB.",
    },
    {
      id: "WD-HOST-WT",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Medium,
      scope: "host",
      hold_action: "hold_strict_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::host_safety_worktrees",
      title: "Git worktree count above ceiling",
      description: "Flags repository git worktree counts exceeding 20.",
    },
    {
      id: "WD-MARS-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "path",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::mars_code_pin_missing",
      title: "Missing MARS code_pin target",
      description: "Flags MARS code_pin entries pointing to non-existent repository files.",
    },
    {
      id: "WD-MARS-002",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "path",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::mars_code_pin_stale",
      title: "Stale MARS code_pin SHA-256 digest",
      description: "Flags MARS code_pin digests that differ from live file SHA-256 bytes.",
    },
    {
      id: "WD-MARS-003",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "path",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::mars_vacuity_drop",
      title: "MARS stubbed row missing premise drop control",
      description: "Flags stubbed MARS rows having more WHERE premises than drop controls.",
    },
    {
      id: "WD-MBTI-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Medium,
      scope: "path",
      hold_action: "hold_strict_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::mbti_staleness",
      title: "Stale pkg.generated.mbti interface",
      description: "Flags MoonBit packages whose non-test .mbt files are newer than pkg.generated.mbti.",
    },
    {
      id: "WD-RCPT-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::High,
      scope: "run",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::receipt_integrity",
      title: "OpenSpec receipt missing or invalid JSON",
      description: "Flags missing, empty, or structurally invalid JSON receipt files under openspec/changes/*/receipts/.",
    },
    {
      id: "WD-STALE-001",
      pack: "core",
      is_core: true,
      optional: false,
      severity: Severity::Medium,
      scope: "path",
      hold_action: "hold_strict_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::mtime_staleness",
      title: "Derived interface or mirror artifact missing",
      description: "Flags absent expected derived .mbti or proof-mirror files.",
    },
    // --- Crypto domain pack ---
    {
      id: "WD-ABI-001",
      pack: "crypto",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::abi_parity",
      title: "Cross-surface Silverfire ABI parity drift",
      description: "Checks SF_ABI_VERSION and SFMT_MAGIC across C, C++, MoonBit, Rust, TS, and Haskell surfaces.",
    },
    {
      id: "WD-API-001",
      pack: "crypto",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::negative_crypto_api",
      title: "Forbidden negative crypto API exposure",
      description: "Rejects disallowed raw-secret or unsafe signing entrypoints in crypto packages.",
    },
    {
      id: "WD-ARENA-001",
      pack: "crypto",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::secret_workspace_stack_escape",
      title: "Secret workspace stack escape",
      description: "Detects secret signing workspace structs escaping guarded arena allocation.",
    },
    {
      id: "WD-CAG-001",
      pack: "crypto",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::crypto_checklist_json",
      title: "Crypto hard-gate checklist JSON missing",
      description: "Requires docs/crypto-assurance/crypto-hard-gate-checklist.json.",
    },
    {
      id: "WD-CAG-002",
      pack: "crypto",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::crypto_checklist_md",
      title: "Crypto hard-gate checklist Markdown missing",
      description: "Requires docs/crypto-assurance/CRYPTO-AUDIT-CHECKLIST.md.",
    },
    {
      id: "WD-CAG-003",
      pack: "crypto",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::crypto_checklist_completeness",
      title: "Crypto hard-gate checklist incomplete",
      description: "Requires all 36 gates CAG-01 through CAG-36 in the crypto checklist.",
    },
    {
      id: "WD-CAG-004",
      pack: "crypto",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::crypto_unsafe_api",
      title: "Raw crypto array API encapsulation leak",
      description: "Rejects public crypto entrypoints taking raw FixedArray parameters or exposing unchecked indexing.",
    },
    {
      id: "WD-CAG-005",
      pack: "crypto",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::checklist_receipt_presence",
      title: "Crypto checklist referenced receipt missing",
      description: "Ensures every receipt path cited in the crypto checklist exists and parses as valid JSON.",
    },
    {
      id: "WD-CAG-006",
      pack: "crypto",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::rfc6979_ct_hygiene",
      title: "RFC 6979 constant-time hygiene violation",
      description: "Guards constant-time RFC 6979 nonce generation against secret-dependent branches.",
    },
    {
      id: "WD-ERR-001",
      pack: "crypto",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::error_discard_and_shell_loops",
      title: "Crypto error discard or unchecked loop",
      description: "Detects silent error discards on cryptographic or custody validation paths.",
    },
    {
      id: "WD-MANIFEST-001",
      pack: "crypto",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "crypto",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::primitive_manifests",
      title: "Crypto primitive manifest or invariant drift",
      description: "Verifies primitive manifests, pinned production digests, and declared invariant coverage.",
    },
    // --- Selune-product pack ---
    {
      id: "WD-BENCH-001",
      pack: "selune-product",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "product",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::benchmark_metric_lock",
      title: "Benchmark receipt provenance or lock drift",
      description: "Verifies rc-metrics-lock and benchmark receipt Merkle/commit bindings.",
    },
    {
      id: "WD-BOUNDARY-001",
      pack: "selune-product",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "product",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::permanent_boundaries",
      title: "Permanent boundary or native L2 ceiling breach",
      description: "Enforces permanent non-upgradable boundaries and native <= L2 assurance ceiling.",
    },
    {
      id: "WD-DOC-001",
      pack: "selune-product",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "product",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::release_doc_integrity",
      title: "Published manual link or fragment drift",
      description: "Verifies tracked targets, heading slugs, and line-range fragments in docs/silverfire-manual/.",
    },
    {
      id: "WD-KG-001",
      pack: "selune-product",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "product",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::graph_and_ontology_integrity",
      title: "Knowledge graph or ontology integrity violation",
      description: "Checks tracked graphify size bounds and ontology schema consistency.",
    },
    {
      id: "WD-PY-001",
      pack: "selune-product",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "product",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/wbtest.mbt::zero_python_hygiene",
      title: "Non-ignored Python file in repository",
      description: "Enforces zero-Python hygiene outside explicitly exempted paths.",
    },
    {
      id: "WD-QUINT-001",
      pack: "selune-product",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "product",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::quint_controls_receipt",
      title: "Quint controls receipt stale or incomplete",
      description: "Verifies Quint witness/mutant control receipt bindings across changed protocol paths.",
    },
    {
      id: "WD-SCQA-001",
      pack: "selune-product",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "product",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/v032_wbtest.mbt::selunecraft_qa_gate",
      title: "SeluneCraft complete QA gate violation",
      description: "Verifies SeluneCraft QA receipts, script digests, CI wiring, and tree bindings.",
    },
    // --- Silverfire pack (WD-SF-001..WD-SF-016; gate-cited native + overlay-only) ---
    {
      id: "WD-SF-001",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Assurance plan completeness overlay",
      description: "Overlay check verifying requirement tier, owner, due gate, and kernel dependency edges.",
    },
    {
      id: "WD-SF-002",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "EARS identity and OpenSpec binding overlay",
      description: "Overlay check verifying DrWatt EARS identity, byte-identical spec text, anchors, and MARS coverage.",
    },
    {
      id: "WD-SF-003",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Executable positive and negative controls overlay",
      description: "Overlay check verifying shipped-path positive controls and fault-injecting negative controls.",
    },
    {
      id: "WD-SF-004",
      pack: "silverfire",
      is_core: false,
      optional: false,
      severity: Severity::Critical,
      scope: "silverfire",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_004",
      title: "Receipt binds current tree and verified bytes",
      description: "Native gate handler verifying decoded ReceiptV2 raw bytes, self-digest, attachments, reads, clean tree, and tree OID.",
    },
    {
      id: "WD-SF-005",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Reached Quint witnesses and strict mutants overlay",
      description: "Overlay check verifying Quint witness reachability and strict single-fault mutant kills.",
    },
    {
      id: "WD-SF-006",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "One invariant per covers claim overlay",
      description: "Overlay check ensuring each model row covers exactly one requirement invariant.",
    },
    {
      id: "WD-SF-007",
      pack: "silverfire",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_007",
      title: "Kernels proved under both preludes",
      description: "Native gate handler verifying moon-prove ReceiptV2 bytes prove non-zero goals under both default and machine-int preludes.",
    },
    {
      id: "WD-SF-008",
      pack: "silverfire",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_008",
      title: "Production imports and calls proved kernel",
      description: "Native gate handler verifying ReceiptV2 bytes attesting live production call sites for proved kernels.",
    },
    {
      id: "WD-SF-009",
      pack: "silverfire",
      is_core: false,
      optional: false,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "hold_gate",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_009",
      title: "Non-vacuous statements and needed premises",
      description: "Native gate handler verifying ReceiptV2 witness/drop controls and TrustCatalog closure.",
    },
    {
      id: "WD-SF-010",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Native, crypto, and FFI boundary lanes overlay",
      description: "Overlay check tracking native, crypto, and FFI boundary lane assignments.",
    },
    {
      id: "WD-SF-011",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Veil reachable invariant model proofs overlay",
      description: "Overlay check verifying model rows bind to Veil holds% reachable-induction proofs.",
    },
    {
      id: "WD-SF-012",
      pack: "silverfire",
      is_core: false,
      optional: false,
      severity: Severity::Critical,
      scope: "silverfire",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_012",
      title: "Lean trust budget on credited proofs",
      description: "Native gate handler verifying ReceiptV2 per-goal axioms contain only standard Lean axioms (propext, Classical.choice, Quot.sound).",
    },
    {
      id: "WD-SF-013",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::Critical,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Implementation refinement link overlay",
      description: "Overlay check verifying implementation rows carry a real step and refusal refinement link.",
    },
    {
      id: "WD-SF-014",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Isolated proof audit and unchanged upstream pins overlay",
      description: "Overlay check verifying isolated proof registration and unchanged upstream pins.",
    },
    {
      id: "WD-SF-015",
      pack: "silverfire",
      is_core: false,
      optional: false,
      severity: Severity::Critical,
      scope: "silverfire",
      hold_action: "halt_all_dispatch",
      handler_version: "1.0.0",
      has_native_handler: true,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_05_native_wdsf_015",
      title: "Report does not upgrade verdict or evidence tier",
      description: "Native gate handler verifying claimed verdict and level never upgrade observed ReceiptV2 evidence.",
    },
    {
      id: "WD-SF-016",
      pack: "silverfire",
      is_core: false,
      optional: true,
      severity: Severity::High,
      scope: "silverfire",
      hold_action: "unknown_l0_overlay",
      handler_version: "overlay-only",
      has_native_handler: false,
      fixture: "libs/warden/q09_registry_wbtest.mbt::q09_06_unbacked_overlay",
      title: "Production-path bug-hunt overlay",
      description: "Overlay check tracking pre-freeze production-path bug-hunt coverage.",
    },
  ]

  for def in defs {
    let _ = reg.register_check(def)
  }
  let _ = reg.register_wdsf_handler("WD-SF-004", "1.0.0", wdsf_004_handler)
  let _ = reg.register_wdsf_handler("WD-SF-007", "1.0.0", wdsf_007_handler)
  let _ = reg.register_wdsf_handler("WD-SF-008", "1.0.0", wdsf_008_handler)
  let _ = reg.register_wdsf_handler("WD-SF-009", "1.0.0", wdsf_009_handler)
  let _ = reg.register_wdsf_handler("WD-SF-012", "1.0.0", wdsf_012_handler)
  let _ = reg.register_wdsf_handler("WD-SF-015", "1.0.0", wdsf_015_handler)
  reg
}

///|
/// Build default Q09-07/Q09-08 tick inventory for a given CLI scope (`all`, `crypto`, `project`),
/// always populating non-empty skip reasons and unbacked overlay `unknown`/`L0` records.
pub fn default_tick_inventory_for_scope(scope : String) -> TickCheckInventory {
  let reg = WardenCheckRegistry::default_registry()
  let packs : Array[PackConfig] = match scope {
    "crypto" =>
      [
        { name: "core", enabled: true, disabled_checks: [] },
        { name: "crypto", enabled: true, disabled_checks: [] },
        { name: "selune-product", enabled: false, disabled_checks: [] },
        { name: "silverfire", enabled: false, disabled_checks: [] },
      ]
    "project" =>
      [
        { name: "core", enabled: true, disabled_checks: [] },
        { name: "crypto", enabled: false, disabled_checks: [] },
        { name: "selune-product", enabled: false, disabled_checks: [] },
        { name: "silverfire", enabled: false, disabled_checks: [] },
      ]
    _ =>
      [
        { name: "core", enabled: true, disabled_checks: [] },
        { name: "crypto", enabled: true, disabled_checks: [] },
        { name: "selune-product", enabled: true, disabled_checks: [] },
        { name: "silverfire", enabled: true, disabled_checks: [] },
      ]
  }
  match reg.resolve_active_checks(packs) {
    Err(_) => TickCheckInventory::empty()
    Ok(plan) => {
      let executed : Array[String] = []
      let skipped : Array[SkippedCheckEntry] = []
      for sk in plan.skipped_checks {
        skipped.push(sk)
      }
      let overlays : Array[OverlayTickRecord] = []
      for def in plan.active_checks {
        if def.pack == "silverfire" && !def.has_native_handler {
          match reg.unbacked_overlay_record(def.id) {
            Ok(ov) => overlays.push(ov)
            Err(_) => ()
          }
          skipped.push({
            id: def.id,
            pack: def.pack,
            reason: "unbacked overlay check (no native handler; emitted unknown/L0)",
          })
        } else if def.pack == "silverfire" && def.has_native_handler {
          skipped.push({
            id: def.id,
            pack: def.pack,
            reason: "gate-cited WD-SF native handler requires bound Receipt bytes via verify-wdsf",
          })
        } else if def.has_native_handler {
          executed.push(def.id)
        } else {
          skipped.push({
            id: def.id,
            pack: def.pack,
            reason: "check has no native handler on this tick",
          })
        }
      }
      {
        enabled_packs: plan.enabled_packs,
        executed_checks: q09_sort_strings(executed),
        skipped_checks: q09_sort_skipped(skipped),
        overlay_records: overlays,
      }
    }
  }
}

///|
/// Explicit handler-call-site execution recorder (`W2-08`, `Q09-07`, `Q09-08`).
/// Check execution is recorded ONLY when a check handler actually executes
/// (`record_executed`) or is explicitly skipped with a concrete non-empty reason
/// (`record_skipped` / `record_overlay_skipped`). Never infers execution from
/// `ResolvedCheckPlan.active_checks`.
pub struct TickExecutionRecorder {
  priv registry : WardenCheckRegistry
  priv enabled_packs : Array[String]
  priv active_by_id : Map[String, CheckDefinitionRecord]
  priv executed_map : Map[String, Bool]
  priv skipped_map : Map[String, SkippedCheckEntry]
  priv overlay_records : Array[OverlayTickRecord]
}

///|
pub fn TickExecutionRecorder::new(
  registry : WardenCheckRegistry,
  plan : ResolvedCheckPlan,
) -> TickExecutionRecorder {
  let active_by_id : Map[String, CheckDefinitionRecord] = Map([])
  for def in plan.active_checks {
    active_by_id[def.id] = def
  }
  let skipped_map : Map[String, SkippedCheckEntry] = Map([])
  for sk in plan.skipped_checks {
    skipped_map[sk.id] = sk
  }
  {
    registry,
    enabled_packs: plan.enabled_packs,
    active_by_id,
    executed_map: Map([]),
    skipped_map,
    overlay_records: [],
  }
}

///|
pub fn TickExecutionRecorder::is_active(
  self : TickExecutionRecorder,
  check_id : String,
) -> Bool {
  self.active_by_id.contains(check_id)
}

///|
/// Record that the native check handler for `check_id` actually executed on this tick.
pub fn TickExecutionRecorder::record_executed(
  self : TickExecutionRecorder,
  check_id : String,
) -> Unit {
  if self.active_by_id.contains(check_id) && !self.skipped_map.contains(check_id) {
    self.executed_map[check_id] = true
  }
}

///|
/// Canonical skip reason emitted when an active conditional check inspected zero
/// applicable target files/inputs (`W2-08`).
pub const NO_APPLICABLE_INPUTS_REASON : String = "no-applicable-inputs"

///|
/// Record that active check `check_id` was explicitly skipped with a concrete non-empty reason.
pub fn TickExecutionRecorder::record_skipped(
  self : TickExecutionRecorder,
  check_id : String,
  reason : String,
) -> Unit {
  match self.active_by_id.get(check_id) {
    None => ()
    Some(def) =>
      if !self.executed_map.contains(check_id) {
        self.skipped_map[check_id] = {
          id: def.id,
          pack: def.pack,
          reason: trim_q09(reason),
        }
      }
  }
}

///|
/// Record a conditional check as executed ONLY when it actually inspected
/// `inspected_count >= 1` applicable targets; otherwise record it in
/// `skipped_checks` with explicit reason `"no-applicable-inputs"` (`W2-08`),
/// preserving the complete disjoint partition invariant.
pub fn TickExecutionRecorder::record_conditional(
  self : TickExecutionRecorder,
  check_id : String,
  inspected_count : Int,
) -> Unit {
  if !self.is_active(check_id) {
    return
  }
  if inspected_count > 0 {
    self.record_executed(check_id)
  } else {
    self.record_skipped(check_id, NO_APPLICABLE_INPUTS_REASON)
  }
}

///|
/// Record an unbacked overlay record (`unknown`/`L0`) alongside its explicit skip reason.
pub fn TickExecutionRecorder::record_overlay_skipped(
  self : TickExecutionRecorder,
  ov : OverlayTickRecord,
  reason : String,
) -> Unit {
  self.overlay_records.push(ov)
  self.record_skipped(ov.id, reason)
}

///|
/// Finalize the tick inventory and enforce a complete, disjoint partition against
/// `self.registry` (fails closed if any active check was neither executed nor skipped).
pub fn TickExecutionRecorder::finalize(
  self : TickExecutionRecorder,
) -> Result[TickCheckInventory, String] {
  let exec_raw : Array[String] = []
  self.executed_map.each(fn(id, ok) { if ok { exec_raw.push(id) } })
  let skip_raw : Array[SkippedCheckEntry] = []
  self.skipped_map.each(fn(_, sk) { skip_raw.push(sk) })
  let inv : TickCheckInventory = {
    enabled_packs: self.enabled_packs,
    executed_checks: q09_sort_strings(exec_raw),
    skipped_checks: q09_sort_skipped(skip_raw),
    overlay_records: self.overlay_records,
  }
  match validate_tick_inventory_partition(self.registry, inv) {
    Ok(_) => Ok(inv)
    Err(msg) => Err(msg)
  }
}

///|
/// W2-08 / Q09-07 / Q09-08: Validate that `(executed_checks, skipped_checks)`
/// forms a **disjoint, complete partition** of the authoritative registry checks:
///   - `enabled_packs` contains `"core"` and only valid registered packs (no duplicates);
///   - zero duplicate IDs in `executed_checks` or `skipped_checks`;
///   - zero overlap between `executed_checks` and `skipped_checks`;
///   - zero unknown/ghost check IDs;
///   - every executed check belongs to an enabled pack and has an authoritative native handler;
///   - every skipped check has a non-empty reason (`q09_skipped_check_valid`);
///   - every registered check in every enabled pack is in EITHER `executed_checks` OR `skipped_checks`;
///   - every registered check in every disabled pack is in `skipped_checks` (never `executed_checks`);
///   - every `overlay_records` entry passes `validate_overlay_tick_record_with_registry`.
pub fn validate_tick_inventory_partition(
  reg : WardenCheckRegistry,
  inv : TickCheckInventory,
) -> Result[Unit, String] {
  let enabled_set : Map[String, Bool] = Map([])
  for p in inv.enabled_packs {
    let pn = trim_q09(p)
    if pn == "" {
      return Err("Q09-07 violation: enabled_packs contains empty pack name")
    }
    if !reg.packs.contains(pn) {
      return Err(
        "Q09-07 violation: enabled_packs contains unknown pack '" + pn + "'",
      )
    }
    if enabled_set.contains(pn) {
      return Err(
        "Q09-07 violation: duplicate pack '" + pn + "' in enabled_packs",
      )
    }
    enabled_set[pn] = true
  }
  if !(enabled_set.get("core") is Some(true)) {
    return Err("Q09-02 violation: core pack MUST be enabled in enabled_packs")
  }

  let exec_set : Map[String, Bool] = Map([])
  for raw_id in inv.executed_checks {
    let id = trim_q09(raw_id)
    if id == "" {
      return Err("Q09-07 violation: executed_checks contains empty check id")
    }
    if exec_set.contains(id) {
      return Err(
        "Q09-07 violation: duplicate check id '" + id + "' in executed_checks",
      )
    }
    let def = match reg.definitions.get(id) {
      None =>
        return Err(
          "Q09-07 violation: unexpected ghost check id '" +
          id +
          "' in executed_checks",
        )
      Some(d) => d
    }
    if !(enabled_set.get(def.pack) is Some(true)) {
      return Err(
        "Q09-07 violation: check '" +
        id +
        "' from disabled pack '" +
        def.pack +
        "' cannot appear in executed_checks",
      )
    }
    let (_, has_native) = reg.has_authoritative_native_handler(id)
    if !has_native {
      return Err(
        "Q09-06 violation: unbacked overlay check '" +
        id +
        "' cannot appear in executed_checks",
      )
    }
    exec_set[id] = true
  }

  let skip_set : Map[String, Bool] = Map([])
  for sk in inv.skipped_checks {
    let id = trim_q09(sk.id)
    let reason = trim_q09(sk.reason)
    if !@wproofs.q09_skipped_check_valid(id.length(), reason.length()) {
      return Err(
        "Q09-08 violation: skipped check entry missing non-empty id or reason (id='" +
        id +
        "')",
      )
    }
    let def = match reg.definitions.get(id) {
      None =>
        return Err(
          "Q09-07 violation: unexpected ghost check id '" +
          id +
          "' in skipped_checks",
        )
      Some(d) => d
    }
    if trim_q09(sk.pack) != "" && trim_q09(sk.pack) != def.pack {
      return Err(
        "Q09-07 violation: skipped check '" +
        id +
        "' declared pack '" +
        sk.pack +
        "' contradicting registry pack '" +
        def.pack +
        "'",
      )
    }
    if skip_set.contains(id) {
      return Err(
        "Q09-07 violation: duplicate check id '" + id + "' in skipped_checks",
      )
    }
    if exec_set.contains(id) {
      return Err(
        "Q09-07 violation: check '" +
        id +
        "' appears in BOTH executed_checks and skipped_checks (partition not disjoint)",
      )
    }
    skip_set[id] = true
  }

  // Completeness: every registered check in the authoritative registry must be accounted for
  for def in reg.list_checks() {
    let in_exec = exec_set.contains(def.id)
    let in_skip = skip_set.contains(def.id)
    let pack_enabled = enabled_set.get(def.pack) is Some(true)
    if pack_enabled {
      if !in_exec && !in_skip {
        return Err(
          "Q09-07 violation: active check '" +
          def.id +
          "' (pack='" +
          def.pack +
          "') missing from tick inventory (neither executed nor skipped)",
        )
      }
    } else if !in_skip {
      return Err(
        "Q09-07 violation: disabled-pack check '" +
        def.id +
        "' (pack='" +
        def.pack +
        "') missing from skipped_checks",
      )
    }
  }

  for ov in inv.overlay_records {
    match validate_overlay_tick_record_with_registry(reg, ov) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }

  Ok(())
}

///|
/// Q09-03: Deterministically generate the Markdown check catalog directly from
/// registered check definitions in `WardenCheckRegistry`.
pub fn render_check_catalog_markdown(
  registry : WardenCheckRegistry,
) -> String {
  let defs = registry.list_checks()
  let packs = registry.list_packs()
  let sb = StringBuilder()
  sb.write_string("# Selune Warden Check Catalog (Generated)\n\n")
  sb.write_string(
    "> Generated directly from `WardenCheckRegistry` (`" +
    CHECK_CATALOG_SCHEMA +
    "`). Do not edit by hand; regenerate with `./bin/selune warden catalog --write` and verify with `./bin/selune warden catalog --check`.\n\n",
  )
  sb.write_string("- **Schema:** `")
  sb.write_string(CHECK_CATALOG_SCHEMA)
  sb.write_string("`\n")
  sb.write_string("- **Registered packs:** ")
  for i = 0; i < packs.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string("`")
    sb.write_string(packs[i])
    sb.write_string("`")
  }
  sb.write_string("\n")
  sb.write_string("- **Total registered checks:** `")
  sb.write_string(defs.length().to_string())
  sb.write_string("`\n\n")
  sb.write_string(
    "| ID | Pack | Core | Optional | Severity | Scope | Hold Action | Handler Version | Native | Fixture |\n",
  )
  sb.write_string(
    "| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |\n",
  )
  for def in defs {
    sb.write_string("| `")
    sb.write_string(def.id)
    sb.write_string("` | `")
    sb.write_string(def.pack)
    sb.write_string("` | ")
    sb.write_string(if def.is_core { "yes" } else { "no" })
    sb.write_string(" | ")
    sb.write_string(if def.optional { "yes" } else { "no" })
    sb.write_string(" | `")
    sb.write_string(def.severity.to_string())
    sb.write_string("` | `")
    sb.write_string(def.scope)
    sb.write_string("` | `")
    sb.write_string(def.hold_action)
    sb.write_string("` | `")
    sb.write_string(def.handler_version)
    sb.write_string("` | ")
    sb.write_string(if def.has_native_handler { "yes" } else { "no" })
    sb.write_string(" | `")
    sb.write_string(def.fixture)
    sb.write_string("` |\n")
  }
  sb.write_string("\n## Descriptions\n\n")
  for def in defs {
    sb.write_string("- **`")
    sb.write_string(def.id)
    sb.write_string("`** (")
    sb.write_string(def.title)
    sb.write_string("): ")
    sb.write_string(def.description)
    sb.write_string("\n")
  }
  sb.to_string()
}

///|
/// Q09-03: Deterministically generate the machine-readable JSON check catalog
/// directly from registered check definitions in `WardenCheckRegistry`.
pub fn render_check_catalog_json(registry : WardenCheckRegistry) -> String {
  let defs = registry.list_checks()
  let packs = registry.list_packs()
  let sb = StringBuilder()
  sb.write_string("{\n")
  sb.write_string("  \"schema\": ")
  write_json_escaped(sb, CHECK_CATALOG_SCHEMA)
  sb.write_string(",\n  \"packs\": [")
  for i = 0; i < packs.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    write_json_escaped(sb, packs[i])
  }
  sb.write_string("],\n  \"check_count\": ")
  sb.write_string(defs.length().to_string())
  sb.write_string(",\n  \"checks\": [\n")
  for i = 0; i < defs.length(); i = i + 1 {
    let def = defs[i]
    sb.write_string("    {\n")
    sb.write_string("      \"id\": ")
    write_json_escaped(sb, def.id)
    sb.write_string(",\n      \"pack\": ")
    write_json_escaped(sb, def.pack)
    sb.write_string(",\n      \"is_core\": ")
    sb.write_string(if def.is_core { "true" } else { "false" })
    sb.write_string(",\n      \"optional\": ")
    sb.write_string(if def.optional { "true" } else { "false" })
    sb.write_string(",\n      \"severity\": ")
    write_json_escaped(sb, def.severity.to_string())
    sb.write_string(",\n      \"scope\": ")
    write_json_escaped(sb, def.scope)
    sb.write_string(",\n      \"hold_action\": ")
    write_json_escaped(sb, def.hold_action)
    sb.write_string(",\n      \"handler_version\": ")
    write_json_escaped(sb, def.handler_version)
    sb.write_string(",\n      \"has_native_handler\": ")
    sb.write_string(if def.has_native_handler { "true" } else { "false" })
    sb.write_string(",\n      \"fixture\": ")
    write_json_escaped(sb, def.fixture)
    sb.write_string(",\n      \"title\": ")
    write_json_escaped(sb, def.title)
    sb.write_string(",\n      \"description\": ")
    write_json_escaped(sb, def.description)
    sb.write_string("\n    }")
    if i + 1 < defs.length() {
      sb.write_char(',')
    }
    sb.write_char('\n')
  }
  sb.write_string("  ]\n}\n")
  sb.to_string()
}

///|
/// Q09-04: Byte-for-byte catalog drift check comparing committed Markdown and
/// JSON catalogs against freshly generated registry output.
pub fn check_catalog_drift(
  registry : WardenCheckRegistry,
  committed_md : String,
  committed_json : String,
) -> CatalogDriftResult {
  let gen_md = render_check_catalog_markdown(registry)
  let gen_json = render_check_catalog_json(registry)
  let expected_md_sha256 = sha256_utf8_hex(gen_md)
  let actual_md_sha256 = sha256_utf8_hex(committed_md)
  let expected_json_sha256 = sha256_utf8_hex(gen_json)
  let actual_json_sha256 = sha256_utf8_hex(committed_json)
  let md_matches = committed_md == gen_md &&
    actual_md_sha256 == expected_md_sha256
  let json_matches = committed_json == gen_json &&
    actual_json_sha256 == expected_json_sha256
  let diffs : Array[String] = []
  if !md_matches {
    diffs.push(
      CHECK_CATALOG_MD_PATH +
      " drifted: expected_sha256=" +
      expected_md_sha256 +
      " actual_sha256=" +
      actual_md_sha256,
    )
  }
  if !json_matches {
    diffs.push(
      CHECK_CATALOG_JSON_PATH +
      " drifted: expected_sha256=" +
      expected_json_sha256 +
      " actual_sha256=" +
      actual_json_sha256,
    )
  }
  {
    passed: md_matches && json_matches,
    md_matches,
    json_matches,
    expected_md_sha256,
    actual_md_sha256,
    expected_json_sha256,
    actual_json_sha256,
    differences: diffs,
  }
}

///|
/// Q09-04 Warden finding adapter emitting `HIGH` `WD-CAT-001` whenever either
/// committed catalog is absent or drifts from generated output.
pub fn check_catalog_drift_findings(
  registry : WardenCheckRegistry,
  md_exists : Bool,
  committed_md : String,
  json_exists : Bool,
  committed_json : String,
) -> Array[Finding] {
  let out : Array[Finding] = []
  if !md_exists {
    out.push({
      id: "WD-CAT-001",
      category: "catalog-drift",
      severity: Severity::High,
      title: "Generated Markdown check catalog missing",
      evidence: CHECK_CATALOG_MD_PATH + " does not exist",
      remediation: "Run `./bin/selune warden catalog --write` to generate " +
      CHECK_CATALOG_MD_PATH +
      " and " +
      CHECK_CATALOG_JSON_PATH +
      ".",
    })
  }
  if !json_exists {
    out.push({
      id: "WD-CAT-001",
      category: "catalog-drift",
      severity: Severity::High,
      title: "Generated JSON check catalog missing",
      evidence: CHECK_CATALOG_JSON_PATH + " does not exist",
      remediation: "Run `./bin/selune warden catalog --write` to generate " +
      CHECK_CATALOG_MD_PATH +
      " and " +
      CHECK_CATALOG_JSON_PATH +
      ".",
    })
  }
  if md_exists && json_exists {
    let drift = check_catalog_drift(registry, committed_md, committed_json)
    for d in drift.differences {
      out.push({
        id: "WD-CAT-001",
        category: "catalog-drift",
        severity: Severity::High,
        title: "Committed Warden check catalog differs from generated catalog",
        evidence: d,
        remediation: "Regenerate committed catalogs with `./bin/selune warden catalog --write` and re-run `./bin/selune warden catalog --check`.",
      })
    }
  }
  out
}

///|
/// Q09-06, Q09-07, Q09-08: Parse and strictly validate a tick Receipt JSON's
/// `enabled_packs`, `executed_checks`, `skipped_checks` (requiring a non-empty
/// reason per skipped check via `@wproofs.q09_skipped_check_valid`), and
/// `overlay_records` (enforcing `unknown`/`L0` on unbacked overlays via
/// `validate_overlay_tick_record`).
pub fn validate_tick_receipt_inventory_json(
  raw_json : String,
) -> Result[TickCheckInventory, String] {
  let parsed = @json.parse(raw_json) catch {
    err => return Err("invalid tick Receipt JSON: " + err.to_string())
  }
  let obj = match parsed {
    Object(m) => m
    _ => return Err("tick Receipt JSON root must be an object")
  }

  let enabled_packs : Array[String] = []
  match obj.get("enabled_packs") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) =>
            if trim_q09(s) == "" {
              return Err("tick Receipt enabled_packs contains empty pack name")
            } else {
              enabled_packs.push(s)
            }
          _ => return Err("tick Receipt enabled_packs entries must be strings")
        }
      }
    _ => return Err("Q09-07 violation: tick Receipt missing enabled_packs array")
  }
  if enabled_packs.length() == 0 {
    return Err("Q09-07 violation: tick Receipt enabled_packs must not be empty")
  }

  let executed_checks : Array[String] = []
  match obj.get("executed_checks") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) =>
            if trim_q09(s) == "" {
              return Err("tick Receipt executed_checks contains empty check id")
            } else {
              executed_checks.push(s)
            }
          _ =>
            return Err("tick Receipt executed_checks entries must be strings")
        }
      }
    _ =>
      return Err("Q09-07 violation: tick Receipt missing executed_checks array")
  }

  let skipped_checks : Array[SkippedCheckEntry] = []
  match obj.get("skipped_checks") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(m) => {
            let id = match m.get("id") {
              Some(String(s)) => trim_q09(s)
              _ => ""
            }
            let pack = match m.get("pack") {
              Some(String(s)) => trim_q09(s)
              _ => ""
            }
            let reason = match m.get("reason") {
              Some(String(s)) => trim_q09(s)
              _ => ""
            }
            if !@wproofs.q09_skipped_check_valid(id.length(), reason.length()) {
              return Err(
                "Q09-08 violation: skipped check entry missing non-empty id or reason (id='" +
                id +
                "')",
              )
            }
            skipped_checks.push({ id, pack, reason })
          }
          _ =>
            return Err("tick Receipt skipped_checks entries must be objects")
        }
      }
    _ =>
      return Err("Q09-07 violation: tick Receipt missing skipped_checks array")
  }

  let overlay_records : Array[OverlayTickRecord] = []
  match obj.get("overlay_records") {
    None => ()
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(m) => {
            let id = match m.get("id") {
              Some(String(s)) => trim_q09(s)
              _ => ""
            }
            let pack = match m.get("pack") {
              Some(String(s)) => trim_q09(s)
              _ => ""
            }
            let has_native_handler = match m.get("has_native_handler") {
              Some(True) => true
              Some(False) => false
              _ =>
                return Err(
                  "overlay_records entry '" +
                  id +
                  "' missing boolean has_native_handler",
                )
            }
            let result = match m.get("result") {
              Some(String(s)) => trim_q09(s)
              _ => ""
            }
            let level = match m.get("level") {
              Some(String(s)) => trim_q09(s)
              _ => ""
            }
            let credited_gate_proof = match m.get("credited_gate_proof") {
              Some(True) => true
              Some(False) => false
              _ => false
            }
            let receipt_sha256 = match m.get("receipt_sha256") {
              Some(String(s)) => s
              _ => ""
            }
            let detail = match m.get("detail") {
              Some(String(s)) => s
              _ => ""
            }
            let ov : OverlayTickRecord = {
              id,
              pack,
              has_native_handler,
              result,
              level,
              credited_gate_proof,
              receipt_sha256,
              detail,
            }
            match validate_overlay_tick_record(ov) {
              Ok(_) => overlay_records.push(ov)
              Err(e) => return Err(e)
            }
          }
          _ =>
            return Err("tick Receipt overlay_records entries must be objects")
        }
      }
    _ => return Err("tick Receipt overlay_records must be an array")
  }

  let inv : TickCheckInventory = {
    enabled_packs,
    executed_checks,
    skipped_checks,
    overlay_records,
  }
  match
    validate_tick_inventory_partition(
      WardenCheckRegistry::default_registry(),
      inv,
    ) {
    Ok(_) => Ok(inv)
    Err(e) => Err(e)
  }
}
