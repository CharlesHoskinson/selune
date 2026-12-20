///|
/// Silverfire v1.0.0 Domain Pack Loader, Registry, and `x-*` Extension Gate
/// (`Q10-01`..`Q10-11`).
///
/// Every critical boundary check delegates directly to the dual-prelude
/// `moon prove` kernel (`hoskinson/agentic_mars/src/checker/proofs`), and every
/// kernel return value governs the accept/reject decision (WD-SF-007, WD-SF-008).
/// Strictly domain-neutral: ZERO crypto/cardano/product rules are hardcoded here.

///|
pub const DOMAIN_PACK_SCHEMA_V1 : String = "silverfire-domain-pack/1"

///|
/// Strictly resolve a registered core Backend name (`Q10-02`).
/// Returns `None` for any unregistered/unknown Backend name (never falls back to
/// `EmpiricalOther`).
pub fn parse_registered_core_backend(name : String) -> BackendKind? {
  match name {
    "lean" | "lean4" => Some(Lean)
    "veil" | "veil-through-lean" => Some(Veil)
    "lean_bv_decide" => Some(LeanBvDecide)
    "moon_prove" | "moon-prove" => Some(MoonProve)
    "easycrypt" | "jasmin2ec" => Some(EasyCrypt)
    "llvm_ct_smt" | "llvm-ct-smt" => Some(LlvmCtSmt)
    "cbmc" => Some(Cbmc)
    "binsec_rel" | "binsec" => Some(BinsecRel)
    "cryptoline" => Some(Cryptoline)
    "saw" => Some(Saw)
    "quint" => Some(Quint)
    "jasmin-ct" | "jasmin_ct" => Some(JasminCt)
    "jasmin-checksafety" | "jasmin_checksafety" => Some(JasminChecksafety)
    "test" | "unit-test" | "native-test" | "conformance" | "oracle-replay" =>
      Some(UnitTest)
    "differential" | "differential-test" | "sim-parity" =>
      Some(DifferentialTest)
    "fuzz" => Some(Fuzz)
    "dudect" | "ct-receipt" => Some(Dudect)
    "asan" | "c-asan" | "c11-asan-canary" => Some(Asan)
    "benchmark" | "measurement" | "dual-host-scaling" => Some(Benchmark)
    _ => None
  }
}

///|
/// Compute the core Q02 Backend cap for a registered core Backend using the
/// dual-prelude proved kernel (`@proofs.backend_cap_rank`).
/// SMT/BMC backends default to bounded cap `L1` unless `exhaustive` is true (`L2`).
pub fn core_backend_cap_level(
  backend : BackendKind,
  exhaustive? : Bool = false,
) -> EvidenceLevel {
  let fam = backend.family_code()
  let rank = @proofs.backend_cap_rank(
    fam, exhaustive, exhaustive, exhaustive, true, true,
  )
  EvidenceLevel::from_rank(rank)
}

///|
/// Pack-declared custom evidence kind mapped to a registered core Backend (`Q10-02`, `Q10-03`).
#derive(Eq, @debug.Debug)
pub(all) struct PackEvidenceKind {
  name : String
  backend : BackendKind
  backend_name : String
  declared_level : EvidenceLevel
  inherited_cap : EvidenceLevel
  exhaustive : Bool
  compatible_lanes : Array[String]
}

///|
/// Pack-declared Backend cap override (`Q10-04`): may keep or lower core cap, NEVER raise it.
#derive(Eq, @debug.Debug)
pub(all) struct PackBackendCapOverride {
  backend : BackendKind
  backend_name : String
  requested_cap : EvidenceLevel
  core_cap : EvidenceLevel
  effective_cap : EvidenceLevel
  exhaustive : Bool
}

///|
/// Pack-declared gate definition (`Q10-01`, `Q10-05`).
#derive(Eq, @debug.Debug)
pub(all) struct PackGateDef {
  gate_id : String
  description : String
  backend : BackendKind
  backend_name : String
  lattice_floor : EvidenceLevel
  effective_backend_cap : EvidenceLevel
  exhaustive : Bool
  required_evidence_kinds : Array[String]
}

///|
/// Pack-declared TrustAssumption enforcement rule (`Q10-01`, `Q10-06`).
/// Replaces hardcoded A4/A5 detection in the core MARS checker.
#derive(Eq, @debug.Debug)
pub(all) struct PackTrustAssumptionRule {
  rule_id : String
  assumption_tag : String
  ext_field : String
  ext_value : String
  id_prefixes : Array[String]
  id_substrings : Array[String]
  target_lanes : Array[String]
  target_id_substrings : Array[String]
  diagnostic_code : String
  message : String
  hint : String
}

///|
/// Pack-declared Warden check definition (`Q10-01`).
/// Packs may add checks, NEVER disable core checks.
#derive(Eq, @debug.Debug)
pub(all) struct PackWardenCheckDef {
  check_id : String
  category : String
  severity : String
  description : String
  disables_core_check : Bool
}

///|
/// Pack-declared negative control definition (`Q10-01`).
#derive(Eq, @debug.Debug)
pub(all) struct PackNegativeControlDef {
  control_id : String
  target_gate : String
  expected_outcome : String
  description : String
}

///|
/// Pack-declared `x-*` extension field registration (`Q10-09`, `Q10-10`, `Q10-11`).
#derive(Eq, @debug.Debug)
pub(all) struct PackExtFieldDef {
  name : String
  value_type : @syntax.ExtValueType
  value_type_raw : String
  checking_effect : @syntax.ExtCheckingEffect
  checking_effect_raw : String
  allowed_blocks : Array[String]
  description : String
}

///|
/// Validated `silverfire-domain-pack/1` record (`Q10-01`..`Q10-11`).
#derive(Eq, @debug.Debug)
pub(all) struct DomainPackRecord {
  schema : String
  pack_name : String
  version : String
  license : String
  digest_sha256 : String
  gates : Array[PackGateDef]
  evidence_kinds : Array[PackEvidenceKind]
  backend_cap_overrides : Array[PackBackendCapOverride]
  trust_assumption_rules : Array[PackTrustAssumptionRule]
  warden_checks : Array[PackWardenCheckDef]
  negative_controls : Array[PackNegativeControlDef]
  ext_fields : Array[PackExtFieldDef]
}

///|
/// Active registry of loaded, validated `silverfire-domain-pack/1` records.
#derive(Eq, @debug.Debug)
pub(all) struct DomainPackRegistry {
  packs : Array[DomainPackRecord]
  ext_fields : Map[String, PackExtFieldDef]
  evidence_kinds : Map[String, PackEvidenceKind]
  gates : Map[String, PackGateDef]
  backend_effective_caps : Map[String, EvidenceLevel]
  trust_assumption_rules : Array[PackTrustAssumptionRule]
  warden_checks : Array[PackWardenCheckDef]
  negative_controls : Array[PackNegativeControlDef]
}

///|
pub fn DomainPackRegistry::empty() -> DomainPackRegistry {
  {
    packs: [],
    ext_fields: Map([]),
    evidence_kinds: Map([]),
    gates: Map([]),
    backend_effective_caps: Map([]),
    trust_assumption_rules: [],
    warden_checks: [],
    negative_controls: [],
  }
}

///|
fn dp_is_blank(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu != 0x20 && cu != 0x09 && cu != 0x0A && cu != 0x0D {
      return false
    }
  }
  true
}

///|
fn dp_is_lower_hex_64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_hex {
      return false
    }
  }
  true
}

///|
fn dp_req_string(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[String, String] {
  match obj.get(key) {
    Some(String(s)) =>
      if dp_is_blank(s) {
        Err(ctx + ": field '" + key + "' must be a non-empty string")
      } else {
        Ok(s)
      }
    Some(_) => Err(ctx + ": field '" + key + "' must be a JSON string")
    None => Err(ctx + ": missing required field '" + key + "'")
  }
}

///|
fn dp_opt_string(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[String, String] {
  match obj.get(key) {
    None | Some(Null) => Ok("")
    Some(String(s)) => Ok(s)
    Some(_) => Err(ctx + ": field '" + key + "' must be a JSON string")
  }
}

///|
fn dp_opt_bool(
  obj : Map[String, Json],
  key : String,
  default_val : Bool,
  ctx : String,
) -> Result[Bool, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(default_val)
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    Some(_) => Err(ctx + ": field '" + key + "' must be a JSON boolean")
  }
}

///|
fn dp_opt_string_array(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[Array[String], String] {
  match obj.get(key) {
    None | Some(Null) => Ok([])
    Some(Array(items)) => {
      let out : Array[String] = []
      for i = 0; i < items.length(); i = i + 1 {
        match items[i] {
          String(s) if !dp_is_blank(s) => out.push(s)
          _ =>
            return Err(
              ctx +
              ": field '" +
              key +
              "[" +
              i.to_string() +
              "]' must be a non-empty string",
            )
        }
      }
      Ok(out)
    }
    Some(_) => Err(ctx + ": field '" + key + "' must be a JSON array")
  }
}

///|
fn dp_opt_object_array(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[Array[Map[String, Json]], String] {
  match obj.get(key) {
    None | Some(Null) => Ok([])
    Some(Array(items)) => {
      let out : Array[Map[String, Json]] = []
      for i = 0; i < items.length(); i = i + 1 {
        match items[i] {
          Object(m) => out.push(m)
          _ =>
            return Err(
              ctx +
              ": field '" +
              key +
              "[" +
              i.to_string() +
              "]' must be a JSON object",
            )
        }
      }
      Ok(out)
    }
    Some(_) => Err(ctx + ": field '" + key + "' must be a JSON array")
  }
}

///|
fn dp_valid_severity(s : String) -> Bool {
  s == "CRITICAL" || s == "HIGH" || s == "MEDIUM" || s == "LOW" || s == "INFO"
}

///|
fn dp_effective_cap_for_backend(
  overrides : Map[String, EvidenceLevel],
  backend : BackendKind,
  exhaustive : Bool,
) -> EvidenceLevel {
  let core_cap = core_backend_cap_level(backend, exhaustive~)
  let key = backend.canonical_name()
  match overrides.get(key) {
    Some(ov) => {
      let eff_rank = @proofs.pack_effective_backend_cap(
        ov.to_rank(),
        core_cap.to_rank(),
      )
      EvidenceLevel::from_rank(eff_rank)
    }
    None => core_cap
  }
}

///|
/// Parse and strictly validate a `silverfire-domain-pack/1` JSON document
/// (`Q10-01`..`Q10-05`, `Q10-09`, `Q10-11`).
///
/// Enforces:
/// - `Q10-01`: exact `schema == "silverfire-domain-pack/1"`, non-empty metadata,
///   rejects malformed array entries without silently skipping any item.
/// - `Q10-02`: every pack evidence kind maps to a registered core `BackendKind`.
/// - `Q10-03`: rejects any pack evidence kind at level `L3` via `@proofs.pack_evidence_kind_admissible`.
/// - `Q10-04`: rejects any Backend cap raise via `@proofs.pack_backend_cap_override_allowed`.
/// - `Q10-05`: rejects any gate `lattice_floor` above its Backend cap via `@proofs.pack_gate_floor_admissible`.
/// - `Q10-09`: every pack `x-*` field declares valid `type` and `checking_effect`,
///   checked via `@proofs.ext_field_admissible`, and every `x-*` referenced by a
///   `TrustAssumption` rule is registered in the pack or core grammar.
pub fn parse_and_validate_domain_pack_json(
  raw_json : String,
) -> Result[DomainPackRecord, String] {
  let parsed = @json.parse(raw_json, reject_duplicate_keys=true) catch {
    e => return Err("Q10-01: invalid domain pack JSON: " + e.to_string())
  }
  let root = match parsed {
    Object(m) => m
    _ => return Err("Q10-01: domain pack root must be a JSON object")
  }

  let schema = match dp_req_string(root, "schema", "Q10-01") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if schema != DOMAIN_PACK_SCHEMA_V1 {
    return Err(
      "Q10-01: unsupported domain pack schema '" +
      schema +
      "' (expected '" +
      DOMAIN_PACK_SCHEMA_V1 +
      "')",
    )
  }
  let pack_name = match dp_req_string(root, "pack_name", "Q10-01") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let version = match dp_req_string(root, "version", "Q10-01") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let license = match dp_req_string(root, "license", "Q10-01") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let digest_sha256 = match dp_opt_string(root, "digest_sha256", "Q10-01") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if digest_sha256 != "" && !dp_is_lower_hex_64(digest_sha256) {
    return Err(
      "Q10-01: digest_sha256 must be 64 lowercase hexadecimal characters",
    )
  }

  // 1. Parse and validate `backend_cap_overrides` (Q10-04)
  let raw_overrides = match
    dp_opt_object_array(root, "backend_cap_overrides", "Q10-04") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let backend_cap_overrides : Array[PackBackendCapOverride] = []
  let override_map : Map[String, EvidenceLevel] = Map([])
  for i = 0; i < raw_overrides.length(); i = i + 1 {
    let ov = raw_overrides[i]
    let ctx = "Q10-04 backend_cap_overrides[" + i.to_string() + "]"
    let bname = match dp_req_string(ov, "backend", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let cap_str = match dp_req_string(ov, "cap", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let exh = match dp_opt_bool(ov, "exhaustive", false, ctx) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let req_cap = match parse_evidence_level(cap_str) {
      Some(lvl) => lvl
      None =>
        return Err(
          ctx + ": invalid cap level '" + cap_str + "' (expected L0..L3)",
        )
    }
    let (backend_known, backend_kind, core_cap) = match
      parse_registered_core_backend(bname) {
      Some(bk) => (true, bk, core_backend_cap_level(bk, exhaustive=exh))
      None => (false, UnitTest, L0)
    }
    let allowed = @proofs.pack_backend_cap_override_allowed(
      req_cap.to_rank(),
      core_cap.to_rank(),
      backend_known,
    )
    if !allowed {
      if !backend_known {
        return Err(
          "Q10-02: unregistered core Backend '" + bname + "' in " + ctx,
        )
      }
      return Err(
        "Q10-04: domain pack '" +
        pack_name +
        "' attempted to raise Backend '" +
        backend_kind.canonical_name() +
        "' cap from " +
        core_cap.to_wire_string() +
        " to " +
        req_cap.to_wire_string(),
      )
    }
    let eff_rank = @proofs.pack_effective_backend_cap(
      req_cap.to_rank(),
      core_cap.to_rank(),
    )
    let eff_cap = EvidenceLevel::from_rank(eff_rank)
    let canon = backend_kind.canonical_name()
    if override_map.contains(canon) {
      return Err(
        "Q10-04: duplicate backend_cap_overrides entry for Backend '" +
        canon +
        "'",
      )
    }
    override_map[canon] = eff_cap
    backend_cap_overrides.push({
      backend: backend_kind,
      backend_name: canon,
      requested_cap: req_cap,
      core_cap,
      effective_cap: eff_cap,
      exhaustive: exh,
    })
  }

  // 2. Parse and validate `evidence_kinds` (Q10-02, Q10-03, Q10-04)
  let raw_ev_kinds = match
    dp_opt_object_array(root, "evidence_kinds", "Q10-02") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let evidence_kinds : Array[PackEvidenceKind] = []
  let seen_ev_kinds : Map[String, Bool] = Map([])
  for i = 0; i < raw_ev_kinds.length(); i = i + 1 {
    let ek = raw_ev_kinds[i]
    let ctx = "Q10-02 evidence_kinds[" + i.to_string() + "]"
    let name = match dp_req_string(ek, "name", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if seen_ev_kinds.contains(name) {
      return Err("Q10-01: duplicate evidence_kinds entry '" + name + "'")
    }
    let bname = match dp_req_string(ek, "backend", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let lvl_str = match dp_req_string(ek, "level", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let exh = match dp_opt_bool(ek, "exhaustive", false, ctx) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let lanes = match dp_opt_string_array(ek, "compatible_lanes", ctx) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let decl_level = match parse_evidence_level(lvl_str) {
      Some(lvl) => lvl
      None =>
        return Err(
          ctx + ": invalid evidence level '" + lvl_str + "' (expected L0..L2)",
        )
    }
    let (backend_known, backend_kind, eff_cap) = match
      parse_registered_core_backend(bname) {
      Some(bk) =>
        (true, bk, dp_effective_cap_for_backend(override_map, bk, exh))
      None => (false, UnitTest, L0)
    }
    let admissible = @proofs.pack_evidence_kind_admissible(
      decl_level.to_rank(),
      backend_known,
      eff_cap.to_rank(),
    )
    if !admissible {
      if !backend_known {
        return Err(
          "Q10-02: evidence kind '" +
          name +
          "' maps to unregistered core Backend '" +
          bname +
          "'",
        )
      }
      if decl_level == L3 {
        return Err(
          "Q10-03: domain pack '" +
          pack_name +
          "' attempted to add forbidden L3 evidence kind '" +
          name +
          "'",
        )
      }
      return Err(
        "Q10-04: evidence kind '" +
        name +
        "' level " +
        decl_level.to_wire_string() +
        " exceeds Backend '" +
        backend_kind.canonical_name() +
        "' cap " +
        eff_cap.to_wire_string(),
      )
    }
    seen_ev_kinds[name] = true
    evidence_kinds.push({
      name,
      backend: backend_kind,
      backend_name: backend_kind.canonical_name(),
      declared_level: decl_level,
      inherited_cap: eff_cap,
      exhaustive: exh,
      compatible_lanes: lanes,
    })
  }

  // 3. Parse and validate `gates` (Q10-01, Q10-05)
  let raw_gates = match dp_opt_object_array(root, "gates", "Q10-01") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let gates : Array[PackGateDef] = []
  let seen_gates : Map[String, Bool] = Map([])
  for i = 0; i < raw_gates.length(); i = i + 1 {
    let g = raw_gates[i]
    let ctx = "Q10-05 gates[" + i.to_string() + "]"
    let gate_id = match dp_req_string(g, "gate_id", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if seen_gates.contains(gate_id) {
      return Err("Q10-01: duplicate gate_id '" + gate_id + "'")
    }
    let description = match dp_opt_string(g, "description", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let bname = match dp_req_string(g, "backend", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let floor_str = match dp_req_string(g, "lattice_floor", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let exh = match dp_opt_bool(g, "exhaustive", false, ctx) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    let req_ev_kinds = match
      dp_opt_string_array(g, "required_evidence_kinds", ctx) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let floor_lvl = match parse_evidence_level(floor_str) {
      Some(lvl) => lvl
      None =>
        return Err(
          ctx +
          ": invalid lattice_floor '" +
          floor_str +
          "' (expected L0..L3)",
        )
    }
    let (backend_known, backend_kind, eff_cap) = match
      parse_registered_core_backend(bname) {
      Some(bk) =>
        (true, bk, dp_effective_cap_for_backend(override_map, bk, exh))
      None => (false, UnitTest, L0)
    }
    let floor_ok = @proofs.pack_gate_floor_admissible(
      floor_lvl.to_rank(),
      eff_cap.to_rank(),
      backend_known,
    )
    if !floor_ok {
      if !backend_known {
        return Err(
          "Q10-02: gate '" +
          gate_id +
          "' references unregistered core Backend '" +
          bname +
          "'",
        )
      }
      return Err(
        "Q10-05: gate '" +
        gate_id +
        "' lattice_floor " +
        floor_lvl.to_wire_string() +
        " exceeds Backend '" +
        backend_kind.canonical_name() +
        "' cap " +
        eff_cap.to_wire_string(),
      )
    }
    seen_gates[gate_id] = true
    gates.push({
      gate_id,
      description,
      backend: backend_kind,
      backend_name: backend_kind.canonical_name(),
      lattice_floor: floor_lvl,
      effective_backend_cap: eff_cap,
      exhaustive: exh,
      required_evidence_kinds: req_ev_kinds,
    })
  }

  // 4. Parse and validate `ext_fields` (Q10-09, Q10-10, Q10-11)
  let raw_exts = match dp_opt_object_array(root, "ext_fields", "Q10-09") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let ext_fields : Array[PackExtFieldDef] = []
  let seen_exts : Map[String, Bool] = Map([])
  for i = 0; i < raw_exts.length(); i = i + 1 {
    let ef = raw_exts[i]
    let ctx = "Q10-09 ext_fields[" + i.to_string() + "]"
    let name = match dp_req_string(ef, "name", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if !@syntax.is_valid_namespaced_ext_key(name) {
      return Err(
        "Q10-09: invalid extension field name '" +
        name +
        "' (expected x-<namespace>.<field>)",
      )
    }
    if seen_exts.contains(name) {
      return Err("Q10-09: duplicate ext_fields registration for '" + name + "'")
    }
    if @syntax.is_core_ext_field(name) {
      return Err(
        "Q10-09: domain pack '" +
        pack_name +
        "' cannot re-register core MARS grammar field '" +
        name +
        "'",
      )
    }
    let type_raw = match dp_opt_string(ef, "type", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let effect_raw = match dp_opt_string(ef, "checking_effect", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let parsed_ty = @syntax.parse_ext_value_type(type_raw)
    let parsed_eff = @syntax.parse_ext_checking_effect(effect_raw)
    let has_type_and_effect = parsed_ty is Some(_) && parsed_eff is Some(_)
    if !@proofs.ext_field_admissible(false, true, has_type_and_effect) {
      return Err(
        "Q10-09: incomplete or invalid extension field registration for '" +
        name +
        "' (type='" +
        type_raw +
        "', checking_effect='" +
        effect_raw +
        "')",
      )
    }
    let allowed_blocks = match dp_opt_string_array(ef, "allowed_blocks", ctx) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let description = match dp_opt_string(ef, "description", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    seen_exts[name] = true
    ext_fields.push({
      name,
      value_type: parsed_ty.unwrap(),
      value_type_raw: type_raw,
      checking_effect: parsed_eff.unwrap(),
      checking_effect_raw: effect_raw,
      allowed_blocks,
      description,
    })
  }

  // 5. Parse and validate `trust_assumption_rules` (Q10-01, Q10-06, Q10-09)
  let raw_rules = match
    dp_opt_object_array(root, "trust_assumption_rules", "Q10-01") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let trust_assumption_rules : Array[PackTrustAssumptionRule] = []
  let seen_rules : Map[String, Bool] = Map([])
  for i = 0; i < raw_rules.length(); i = i + 1 {
    let r = raw_rules[i]
    let ctx = "Q10-01 trust_assumption_rules[" + i.to_string() + "]"
    let rule_id = match dp_req_string(r, "rule_id", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if seen_rules.contains(rule_id) {
      return Err("Q10-01: duplicate trust_assumption_rules rule_id '" + rule_id + "'")
    }
    let assumption_tag = match dp_req_string(r, "assumption_tag", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let ext_field = match dp_opt_string(r, "ext_field", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let ext_value = match dp_opt_string(r, "ext_value", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    // Q10-09: Any x-* field referenced by a pack rule MUST be registered!
    if ext_field != "" {
      let in_core = @syntax.is_core_ext_field(ext_field)
      let in_pack = seen_exts.contains(ext_field)
      if !@proofs.ext_field_admissible(in_core, in_pack, in_pack) {
        return Err(
          "Q10-09: trust_assumption_rule '" +
          rule_id +
          "' references unregistered x-* field '" +
          ext_field +
          "'",
        )
      }
    }
    let id_prefixes = match dp_opt_string_array(r, "id_prefixes", ctx) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let id_substrings = match dp_opt_string_array(r, "id_substrings", ctx) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let target_lanes = match dp_opt_string_array(r, "target_lanes", ctx) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let target_id_substrings = match
      dp_opt_string_array(r, "target_id_substrings", ctx) {
      Ok(a) => a
      Err(e) => return Err(e)
    }
    let diagnostic_code_raw = match dp_opt_string(r, "diagnostic_code", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let diagnostic_code = if diagnostic_code_raw == "" {
      "MARS-E065"
    } else {
      diagnostic_code_raw
    }
    let message = match dp_req_string(r, "message", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let hint = match dp_opt_string(r, "hint", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    seen_rules[rule_id] = true
    trust_assumption_rules.push({
      rule_id,
      assumption_tag,
      ext_field,
      ext_value,
      id_prefixes,
      id_substrings,
      target_lanes,
      target_id_substrings,
      diagnostic_code,
      message,
      hint,
    })
  }

  // 6. Parse and validate `warden_checks` (Q10-01)
  let raw_checks = match dp_opt_object_array(root, "warden_checks", "Q10-01") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let warden_checks : Array[PackWardenCheckDef] = []
  let seen_checks : Map[String, Bool] = Map([])
  for i = 0; i < raw_checks.length(); i = i + 1 {
    let wc = raw_checks[i]
    let ctx = "Q10-01 warden_checks[" + i.to_string() + "]"
    let check_id = match dp_req_string(wc, "check_id", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if seen_checks.contains(check_id) {
      return Err("Q10-01: duplicate warden_checks check_id '" + check_id + "'")
    }
    let category = match dp_req_string(wc, "category", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let severity = match dp_req_string(wc, "severity", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if !dp_valid_severity(severity) {
      return Err(
        ctx +
        ": invalid severity '" +
        severity +
        "' (expected CRITICAL|HIGH|MEDIUM|LOW|INFO)",
      )
    }
    let description = match dp_opt_string(wc, "description", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let disables_core_check = match
      dp_opt_bool(wc, "disables_core_check", false, ctx) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    if disables_core_check {
      return Err(
        "Q10-01: domain pack '" +
        pack_name +
        "' check '" +
        check_id +
        "' attempted to disable a core Warden check",
      )
    }
    seen_checks[check_id] = true
    warden_checks.push({
      check_id,
      category,
      severity,
      description,
      disables_core_check,
    })
  }

  // 7. Parse and validate `negative_controls` (Q10-01)
  let raw_ncs = match dp_opt_object_array(root, "negative_controls", "Q10-01") {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let negative_controls : Array[PackNegativeControlDef] = []
  let seen_ncs : Map[String, Bool] = Map([])
  for i = 0; i < raw_ncs.length(); i = i + 1 {
    let nc = raw_ncs[i]
    let ctx = "Q10-01 negative_controls[" + i.to_string() + "]"
    let control_id = match dp_req_string(nc, "control_id", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if seen_ncs.contains(control_id) {
      return Err(
        "Q10-01: duplicate negative_controls control_id '" + control_id + "'",
      )
    }
    let target_gate = match dp_req_string(nc, "target_gate", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let expected_outcome = match dp_req_string(nc, "expected_outcome", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    match parse_evidence_verdict(expected_outcome) {
      Some(_) => ()
      None =>
        return Err(
          ctx +
          ": expected_outcome '" +
          expected_outcome +
          "' is not in the 10-word evidence vocabulary",
        )
    }
    let description = match dp_opt_string(nc, "description", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    seen_ncs[control_id] = true
    negative_controls.push({
      control_id,
      target_gate,
      expected_outcome,
      description,
    })
  }

  // 8. Unified Q12-20 (`W4-07`): enforce AArch64 <= L1 cap and zero AArch64 rewrite lanes across ALL sections
  match dp_validate_q12_20_aarch64_policy(root, pack_name) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  Ok({
    schema,
    pack_name,
    version,
    license,
    digest_sha256,
    gates,
    evidence_kinds,
    backend_cap_overrides,
    trust_assumption_rules,
    warden_checks,
    negative_controls,
    ext_fields,
  })
}

///|
fn dp_str_mentions_aarch64(s : String) -> Bool {
  let low = s.trim().to_owned().to_lower()
  low.contains("aarch64") ||
  low.contains("arm64") ||
  low.contains("armv8a") ||
  low.contains("armv8")
}

///|
fn dp_str_mentions_rewrite(s : String) -> Bool {
  s.trim().to_owned().to_lower().contains("rewrite")
}

///|
fn dp_json_str(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn dp_json_str_array(obj : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match obj.get(key) {
    Some(Array(xs)) =>
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn dp_entry_is_aarch64(obj : Map[String, Json]) -> Bool {
  let fields = [
    "arch", "target_arch", "target", "architecture", "name", "gate_id",
    "stage_id", "lane_id", "id", "kind", "lane_type", "description", "backend",
  ]
  for f in fields {
    if dp_str_mentions_aarch64(dp_json_str(obj, f)) {
      return true
    }
  }
  for arr_key in ["compatible_lanes", "architectures", "targets", "arches"] {
    for item in dp_json_str_array(obj, arr_key) {
      if dp_str_mentions_aarch64(item) {
        return true
      }
    }
  }
  false
}

///|
fn dp_json_opt_bool(
  obj : Map[String, Json],
  key : String,
) -> Result[Bool?, String] {
  match obj.get(key) {
    None => Ok(None)
    Some(True) => Ok(Some(true))
    Some(False) => Ok(Some(false))
    Some(_) => Err("non-boolean flag '" + key + "'")
  }
}

///|
fn dp_entry_has_rewrite_lane_truthy(obj : Map[String, Json]) -> Bool {
  match obj.get("rewrite_lane") {
    Some(True) => true
    Some(Object(_)) => true
    Some(String(s)) => {
      let low = s.trim().to_owned().to_lower()
      low != "" && low != "none" && low != "false"
    }
    _ => false
  }
}

///|
fn dp_entry_has_rewrite_lane_falsy(obj : Map[String, Json]) -> Bool {
  match obj.get("rewrite_lane") {
    Some(False) => true
    Some(String(s)) => {
      let low = s.trim().to_owned().to_lower()
      low == "none" || low == "false"
    }
    _ => false
  }
}

///|
fn dp_entry_names_rewrite_lane(obj : Map[String, Json]) -> Bool {
  let rw_fields = [
    "lane_id", "id", "kind", "lane_type", "backend", "lane_kind", "name",
    "gate_id", "stage_id",
  ]
  for f in rw_fields {
    if dp_str_mentions_rewrite(dp_json_str(obj, f)) {
      return true
    }
  }
  for lane in dp_json_str_array(obj, "compatible_lanes") {
    if dp_str_mentions_rewrite(lane) {
      return true
    }
  }
  false
}

///|
fn dp_entry_check_rewrite_flags(
  section : String,
  obj : Map[String, Json],
) -> Result[(Bool, Bool), String] {
  // Returns (contradictory, defines_rewrite_lane)
  let enabled_val = match dp_json_opt_bool(obj, "enabled") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rw_lane_en = match dp_json_opt_bool(obj, "rewrite_lane_enabled") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rw_en = match dp_json_opt_bool(obj, "rewrite_enabled") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rw_lane_true = dp_entry_has_rewrite_lane_truthy(obj)
  let rw_lane_false = dp_entry_has_rewrite_lane_falsy(obj)
  let any_rw_true = rw_lane_en == Some(true) ||
    rw_en == Some(true) ||
    rw_lane_true
  let any_rw_false = rw_lane_en == Some(false) ||
    rw_en == Some(false) ||
    rw_lane_false
  let contradictory = (enabled_val == Some(false) && any_rw_true) ||
    (section == "rewrite_lanes" && enabled_val == Some(true) && any_rw_false) ||
    (rw_lane_en == Some(true) && rw_en == Some(false)) ||
    (rw_lane_en == Some(false) && rw_en == Some(true))
  let names_rw = dp_entry_names_rewrite_lane(obj)
  let defines_rw = contradictory ||
    any_rw_true ||
    names_rw ||
    (section == "rewrite_lanes" && enabled_val != Some(false))
  Ok((contradictory, defines_rw))
}

///|
fn dp_entry_max_level_rank(obj : Map[String, Json]) -> Result[Int, String] {
  let level_fields = [
    "level", "lattice_floor", "max_level", "evidence_ceiling",
    "assurance_level", "max_assurance_level", "ceiling", "level_cap", "cap",
    "min_level",
  ]
  let mut found = false
  let mut max_rank = 0
  for f in level_fields {
    match obj.get(f) {
      Some(String(s)) =>
        match parse_evidence_level(s.trim().to_owned()) {
          Some(lvl) => {
            let r = lvl.to_rank()
            if !found || r > max_rank {
              max_rank = r
            }
            found = true
          }
          None =>
            return Err("invalid assurance level '" + s + "' in field '" + f + "'")
        }
      Some(_) => return Err("non-string assurance level in field '" + f + "'")
      None => ()
    }
  }
  Ok(if found { max_rank } else { 0 })
}

///|
fn dp_entry_label(section : String, idx : Int, obj : Map[String, Json]) -> String {
  let id_fields = ["lane_id", "gate_id", "name", "stage_id", "id", "arch"]
  for f in id_fields {
    let v = dp_json_str(obj, f)
    if v != "" {
      return section + "[" + v + "]"
    }
  }
  section + "[" + idx.to_string() + "]"
}

///|
/// Unified Q12-20 (`W4-07`) AArch64 assurance ceiling (`<= L1`) and rewrite-lane
/// prohibition across ALL pack sections (`evidence_kinds`, `gates`,
/// `pipeline_stages`, `jasmin_lanes`, `rewrite_lanes`, `targets`, `lanes`,
/// `backends`, `stages`, `architectures`).
fn dp_validate_q12_20_aarch64_policy(
  root : Map[String, Json],
  pack_name : String,
) -> Result[Int, String] {
  let sections = [
    "evidence_kinds", "gates", "pipeline_stages", "jasmin_lanes",
    "rewrite_lanes", "targets", "lanes", "backends", "stages", "architectures",
  ]
  let mut aarch64_checked = 0
  for section in sections {
    match root.get(section) {
      None => ()
      Some(Array(items)) =>
        for i = 0; i < items.length(); i = i + 1 {
          match items[i] {
            Object(obj) => {
              let is_arm64 = dp_entry_is_aarch64(obj)
              let lbl = dp_entry_label(section, i, obj)
              let (contradictory, defines_rw) = match
                dp_entry_check_rewrite_flags(section, obj) {
                Ok(v) => v
                Err(fe) =>
                  return Err(
                    (if is_arm64 {
                      "Q12-20[aarch64-rewrite-lane-forbidden]: domain pack '"
                    } else {
                      "Q12-20[contradictory-lane-flags]: domain pack '"
                    }) +
                    pack_name +
                    "' entry " +
                    lbl +
                    ": " +
                    fe,
                  )
              }
              if !is_arm64 {
                if contradictory {
                  return Err(
                    "Q12-20[contradictory-lane-flags]: domain pack '" +
                    pack_name +
                    "' entry " +
                    lbl +
                    " declares contradictory enabled/rewrite lane flags",
                  )
                }
                continue
              }
              aarch64_checked = aarch64_checked + 1
              match dp_entry_max_level_rank(obj) {
                Err(le) =>
                  return Err(
                    "Q12-20[aarch64-level-cap-exceeded]: domain pack '" +
                    pack_name +
                    "' entry " +
                    lbl +
                    ": " +
                    le,
                  )
                Ok(rank) =>
                  if rank > 1 {
                    return Err(
                      "Q12-20[aarch64-level-cap-exceeded]: domain pack '" +
                      pack_name +
                      "' entry " +
                      lbl +
                      " declares assurance level > L1 for AArch64 (level_rank=" +
                      rank.to_string() +
                      ", max allowed is L1)",
                    )
                  }
              }
              if defines_rw {
                return Err(
                  "Q12-20[aarch64-rewrite-lane-forbidden]: domain pack '" +
                  pack_name +
                  "' entry " +
                  lbl +
                  " defines, enables, or declares contradictory flags for a forbidden AArch64 rewrite lane",
                )
              }
            }
            _ =>
              return Err(
                "Q12-20[aarch64-level-cap-exceeded]: non-object entry in section '" +
                section +
                "' of domain pack '" +
                pack_name +
                "'",
              )
          }
        }
      Some(_) =>
        return Err(
          "Q12-20[aarch64-level-cap-exceeded]: section '" +
          section +
          "' in domain pack '" +
          pack_name +
          "' must be a JSON array",
        )
    }
  }
  Ok(aarch64_checked)
}

///|
/// Re-validate a programmatic `DomainPackRecord` (defends against manually
/// constructed structs bypassing JSON parsing). Every boundary check is governed
/// by `@proofs.*` kernels.
pub fn validate_domain_pack_record(
  pack : DomainPackRecord,
) -> Result[Unit, String] {
  if pack.schema != DOMAIN_PACK_SCHEMA_V1 {
    return Err("Q10-01: invalid domain pack schema '" + pack.schema + "'")
  }
  if dp_is_blank(pack.pack_name) ||
    dp_is_blank(pack.version) ||
    dp_is_blank(pack.license) {
    return Err(
      "Q10-01: domain pack pack_name, version, and license must be non-empty",
    )
  }
  if pack.digest_sha256 != "" && !dp_is_lower_hex_64(pack.digest_sha256) {
    return Err("Q10-01: digest_sha256 must be 64 lowercase hex characters")
  }
  let override_map : Map[String, EvidenceLevel] = Map([])
  for ov in pack.backend_cap_overrides {
    let backend_known = parse_registered_core_backend(ov.backend_name) is Some(_)
    let core_cap = core_backend_cap_level(ov.backend, exhaustive=ov.exhaustive)
    if !@proofs.pack_backend_cap_override_allowed(
        ov.requested_cap.to_rank(),
        core_cap.to_rank(),
        backend_known,
      ) {
      return Err(
        "Q10-04: domain pack '" +
        pack.pack_name +
        "' cap override rejected for '" +
        ov.backend_name +
        "'",
      )
    }
    let eff = EvidenceLevel::from_rank(
      @proofs.pack_effective_backend_cap(
        ov.requested_cap.to_rank(),
        core_cap.to_rank(),
      ),
    )
    if ov.effective_cap.to_rank() > eff.to_rank() {
      return Err(
        "Q10-04: forged effective_cap above core cap for '" +
        ov.backend_name +
        "'",
      )
    }
    override_map[ov.backend.canonical_name()] = eff
  }
  for ek in pack.evidence_kinds {
    let backend_known = parse_registered_core_backend(ek.backend_name) is Some(_)
    let eff_cap = dp_effective_cap_for_backend(
      override_map,
      ek.backend,
      ek.exhaustive,
    )
    if !@proofs.pack_evidence_kind_admissible(
        ek.declared_level.to_rank(),
        backend_known,
        eff_cap.to_rank(),
      ) {
      if !backend_known {
        return Err(
          "Q10-02: evidence kind '" +
          ek.name +
          "' maps to unregistered Backend '" +
          ek.backend_name +
          "'",
        )
      }
      if ek.declared_level == L3 {
        return Err(
          "Q10-03: domain pack '" +
          pack.pack_name +
          "' attempted to add L3 evidence kind '" +
          ek.name +
          "'",
        )
      }
      return Err(
        "Q10-04: evidence kind '" +
        ek.name +
        "' exceeds Backend cap for '" +
        ek.backend_name +
        "'",
      )
    }
    let ek_arm64 = dp_str_mentions_aarch64(ek.name) ||
      dp_str_mentions_aarch64(ek.backend_name) ||
      ek.compatible_lanes.iter().any(dp_str_mentions_aarch64)
    if ek_arm64 {
      if ek.declared_level.to_rank() > 1 {
        return Err(
          "Q12-20[aarch64-level-cap-exceeded]: evidence kind '" +
          ek.name +
          "' exceeds AArch64 L1 cap",
        )
      }
      if dp_str_mentions_rewrite(ek.name) ||
        dp_str_mentions_rewrite(ek.backend_name) ||
        ek.compatible_lanes.iter().any(dp_str_mentions_rewrite) {
        return Err(
          "Q12-20[aarch64-rewrite-lane-forbidden]: evidence kind '" +
          ek.name +
          "' enables forbidden AArch64 rewrite lane",
        )
      }
    }
  }
  for g in pack.gates {
    let backend_known = parse_registered_core_backend(g.backend_name) is Some(_)
    let eff_cap = dp_effective_cap_for_backend(
      override_map,
      g.backend,
      g.exhaustive,
    )
    if !@proofs.pack_gate_floor_admissible(
        g.lattice_floor.to_rank(),
        eff_cap.to_rank(),
        backend_known,
      ) {
      return Err(
        "Q10-05: gate '" +
        g.gate_id +
        "' lattice_floor " +
        g.lattice_floor.to_wire_string() +
        " exceeds Backend '" +
        g.backend_name +
        "' cap " +
        eff_cap.to_wire_string(),
      )
    }
  }
  let ext_names : Map[String, Bool] = Map([])
  for ef in pack.ext_fields {
    if !@syntax.is_valid_namespaced_ext_key(ef.name) {
      return Err("Q10-09: invalid extension field name '" + ef.name + "'")
    }
    if @syntax.is_core_ext_field(ef.name) {
      return Err(
        "Q10-09: pack cannot re-register core field '" + ef.name + "'",
      )
    }
    let has_te = @syntax.parse_ext_value_type(ef.value_type_raw) is Some(_) &&
      @syntax.parse_ext_checking_effect(ef.checking_effect_raw) is Some(_)
    if !@proofs.ext_field_admissible(false, true, has_te) {
      return Err(
        "Q10-09: extension field '" +
        ef.name +
        "' missing valid type or checking_effect",
      )
    }
    ext_names[ef.name] = true
  }
  for r in pack.trust_assumption_rules {
    if r.ext_field != "" {
      let in_core = @syntax.is_core_ext_field(r.ext_field)
      let in_pack = ext_names.contains(r.ext_field)
      if !@proofs.ext_field_admissible(in_core, in_pack, in_pack) {
        return Err(
          "Q10-09: trust assumption rule '" +
          r.rule_id +
          "' uses unregistered x-* field '" +
          r.ext_field +
          "'",
        )
      }
    }
  }
  for wc in pack.warden_checks {
    if wc.disables_core_check {
      return Err(
        "Q10-01: pack check '" + wc.check_id + "' cannot disable core checks",
      )
    }
  }
  Ok(())
}

///|
/// Atomically register a validated `DomainPackRecord` into `DomainPackRegistry` (`Q10-01`).
/// On any validation or conflict error, returns `Err` without mutating the caller's registry.
pub fn DomainPackRegistry::load_pack(
  self : DomainPackRegistry,
  pack : DomainPackRecord,
) -> Result[DomainPackRegistry, String] {
  match validate_domain_pack_record(pack) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  for existing in self.packs {
    if existing.pack_name == pack.pack_name {
      return Err(
        "Q10-01: domain pack '" + pack.pack_name + "' is already loaded",
      )
    }
  }
  for ef in pack.ext_fields {
    if self.ext_fields.contains(ef.name) {
      return Err(
        "Q10-09: extension field '" +
        ef.name +
        "' is already registered by another loaded pack",
      )
    }
  }
  for ek in pack.evidence_kinds {
    if self.evidence_kinds.contains(ek.name) {
      return Err(
        "Q10-02: evidence kind '" +
        ek.name +
        "' is already registered by another loaded pack",
      )
    }
  }
  for g in pack.gates {
    if self.gates.contains(g.gate_id) {
      return Err(
        "Q10-01: gate '" +
        g.gate_id +
        "' is already registered by another loaded pack",
      )
    }
  }

  // Compute combined candidate backend effective caps across existing + incoming pack
  // and verify EVERY existing and incoming gate/evidence_kind remains <= effective cap
  // (prevents multi-pack cap lowering from invalidating an already-loaded gate floor).
  let next_caps : Map[String, EvidenceLevel] = Map([])
  self.backend_effective_caps.each(fn(k, v) { next_caps[k] = v })
  for ov in pack.backend_cap_overrides {
    let key = ov.backend.canonical_name()
    let prev = next_caps.get(key).unwrap_or(ov.core_cap)
    let eff_rank = @proofs.pack_effective_backend_cap(
      ov.effective_cap.to_rank(),
      prev.to_rank(),
    )
    next_caps[key] = EvidenceLevel::from_rank(eff_rank)
  }
  for _, g in self.gates {
    let eff = dp_effective_cap_for_backend(next_caps, g.backend, g.exhaustive)
    if !@proofs.pack_gate_floor_admissible(
        g.lattice_floor.to_rank(),
        eff.to_rank(),
        true,
      ) {
      return Err(
        "Q10-05: loading pack '" +
        pack.pack_name +
        "' would lower Backend '" +
        g.backend_name +
        "' cap to " +
        eff.to_wire_string() +
        " below already-loaded gate '" +
        g.gate_id +
        "' floor " +
        g.lattice_floor.to_wire_string(),
      )
    }
  }
  for g in pack.gates {
    let eff = dp_effective_cap_for_backend(next_caps, g.backend, g.exhaustive)
    if !@proofs.pack_gate_floor_admissible(
        g.lattice_floor.to_rank(),
        eff.to_rank(),
        true,
      ) {
      return Err(
        "Q10-05: gate '" +
        g.gate_id +
        "' lattice_floor " +
        g.lattice_floor.to_wire_string() +
        " exceeds active registry cap " +
        eff.to_wire_string() +
        " for Backend '" +
        g.backend_name +
        "'",
      )
    }
  }
  for _, ek in self.evidence_kinds {
    let eff = dp_effective_cap_for_backend(next_caps, ek.backend, ek.exhaustive)
    if !@proofs.pack_evidence_kind_admissible(
        ek.declared_level.to_rank(),
        true,
        eff.to_rank(),
      ) {
      return Err(
        "Q10-04: loading pack '" +
        pack.pack_name +
        "' would lower Backend '" +
        ek.backend_name +
        "' cap below already-loaded evidence kind '" +
        ek.name +
        "'",
      )
    }
  }
  for ek in pack.evidence_kinds {
    let eff = dp_effective_cap_for_backend(next_caps, ek.backend, ek.exhaustive)
    if !@proofs.pack_evidence_kind_admissible(
        ek.declared_level.to_rank(),
        true,
        eff.to_rank(),
      ) {
      return Err(
        "Q10-04: evidence kind '" +
        ek.name +
        "' level exceeds active registry cap for Backend '" +
        ek.backend_name +
        "'",
      )
    }
  }

  let next_packs = self.packs.copy()
  next_packs.push(pack)
  let next_exts : Map[String, PackExtFieldDef] = Map([])
  self.ext_fields.each(fn(k, v) { next_exts[k] = v })
  for ef in pack.ext_fields {
    next_exts[ef.name] = ef
  }
  let next_ev_kinds : Map[String, PackEvidenceKind] = Map([])
  self.evidence_kinds.each(fn(k, v) { next_ev_kinds[k] = v })
  for ek in pack.evidence_kinds {
    next_ev_kinds[ek.name] = ek
  }
  let next_gates : Map[String, PackGateDef] = Map([])
  self.gates.each(fn(k, v) { next_gates[k] = v })
  for g in pack.gates {
    next_gates[g.gate_id] = g
  }
  let next_rules = self.trust_assumption_rules.copy()
  for r in pack.trust_assumption_rules {
    next_rules.push(r)
  }
  let next_checks = self.warden_checks.copy()
  for wc in pack.warden_checks {
    next_checks.push(wc)
  }
  let next_ncs = self.negative_controls.copy()
  for nc in pack.negative_controls {
    next_ncs.push(nc)
  }

  Ok({
    packs: next_packs,
    ext_fields: next_exts,
    evidence_kinds: next_ev_kinds,
    gates: next_gates,
    backend_effective_caps: next_caps,
    trust_assumption_rules: next_rules,
    warden_checks: next_checks,
    negative_controls: next_ncs,
  })
}

///|
/// Parse and atomically load a `silverfire-domain-pack/1` JSON string into the registry.
pub fn DomainPackRegistry::load_pack_json(
  self : DomainPackRegistry,
  raw_json : String,
) -> Result[DomainPackRegistry, String] {
  match parse_and_validate_domain_pack_json(raw_json) {
    Ok(pack) => self.load_pack(pack)
    Err(e) => Err(e)
  }
}

///|
/// Resolve effective cap for a core Backend after all loaded domain-pack overrides (`Q10-04`).
pub fn DomainPackRegistry::effective_backend_cap(
  self : DomainPackRegistry,
  backend : BackendKind,
  exhaustive? : Bool = false,
) -> EvidenceLevel {
  dp_effective_cap_for_backend(self.backend_effective_caps, backend, exhaustive)
}

///|
/// Lookup a pack-registered evidence kind (`Q10-02`).
pub fn DomainPackRegistry::lookup_evidence_kind(
  self : DomainPackRegistry,
  ev_kind : String,
) -> PackEvidenceKind? {
  self.evidence_kinds.get(ev_kind)
}

///|
/// Lookup a pack-registered `x-*` extension field (`Q10-09`, `Q10-11`).
pub fn DomainPackRegistry::lookup_ext_field(
  self : DomainPackRegistry,
  key : String,
) -> PackExtFieldDef? {
  self.ext_fields.get(key)
}

///|
/// Result of validating one `x-*` extension field occurrence in a MARS block
/// (`Q10-08`, `Q10-09`, `Q10-10`).
#derive(Eq, @debug.Debug)
pub(all) enum ExtFieldCheckOutcome {
  AcceptedCore(@syntax.ExtValueType, @syntax.ExtCheckingEffect)
  AcceptedPack(@syntax.ExtValueType, @syntax.ExtCheckingEffect)
  RejectedUnregistered(String)
  RejectedInvalidValue(String)
}

///|
/// Validate an `x-*` extension field occurrence against the core MARS grammar
/// and loaded domain packs, governed directly by `@proofs.ext_field_admissible`.
pub fn DomainPackRegistry::check_ext_field(
  self : DomainPackRegistry,
  key : String,
  raw_value : String,
  block_kind : String,
) -> ExtFieldCheckOutcome {
  let core_opt = @syntax.lookup_core_ext_field(key)
  let pack_opt = self.ext_fields.get(key)
  let in_core = core_opt is Some(_)
  let (in_pack, pack_te) = match pack_opt {
    Some(pf) =>
      (
        true,
        @syntax.parse_ext_value_type(pf.value_type_raw) is Some(_) &&
        @syntax.parse_ext_checking_effect(pf.checking_effect_raw) is Some(_),
      )
    None => (false, false)
  }
  if !@proofs.ext_field_admissible(in_core, in_pack, pack_te) {
    return RejectedUnregistered(
      "Q10-10: unregistered extension field '" +
      key +
      "' is neither defined in the core MARS grammar nor registered by a loaded silverfire-domain-pack/1",
    )
  }
  match core_opt {
    Some(cf) => {
      if !cf.allowed_blocks.is_empty() && !cf.allowed_blocks.contains(block_kind) {
        return RejectedInvalidValue(
          "Q10-08: core extension field '" +
          key +
          "' is not allowed in '" +
          block_kind +
          "' blocks",
        )
      }
      match @syntax.validate_ext_value_type(cf.value_type, raw_value) {
        Ok(_) => AcceptedCore(cf.value_type, cf.checking_effect)
        Err(msg) =>
          RejectedInvalidValue(
            "Q10-08: invalid value for core extension field '" +
            key +
            "': " +
            msg,
          )
      }
    }
    None =>
      match pack_opt {
        Some(pf) => {
          if !pf.allowed_blocks.is_empty() &&
            !pf.allowed_blocks.contains(block_kind) {
            return RejectedInvalidValue(
              "Q10-09: pack extension field '" +
              key +
              "' is not allowed in '" +
              block_kind +
              "' blocks",
            )
          }
          match @syntax.validate_ext_value_type(pf.value_type, raw_value) {
            Ok(_) => AcceptedPack(pf.value_type, pf.checking_effect)
            Err(msg) =>
              RejectedInvalidValue(
                "Q10-09: invalid value for pack extension field '" +
                key +
                "': " +
                msg,
              )
          }
        }
        None =>
          RejectedUnregistered(
            "Q10-10: unregistered extension field '" + key + "'",
          )
      }
  }
}

///|
/// List of all core `x-*` extension fields directly interpreted by the core MARS
/// checker & CLI, used by the `Q10-08` grammar completeness check.
pub fn checker_handled_core_ext_fields() -> Array[String] {
  [
    "x-witness.main",
    "x-code-pin.file",
    "x-code-pin.sha256",
    "x-code-pin.symbol",
    "x-code-pin.receipt-input-sha256",
    "x-moonprove.target",
    "x-moonprove.status",
    "x-moonprove.prelude",
    "x-moonprove.receipt",
    "x-consumer.receipt",
    "x-consumer.receipt-sha256",
    "x-consumer.base-receipt",
    "x-consumer.base-receipt-sha256",
    "x-evidence.lane",
    "x-lane",
    "x-evidence.upgradable",
    "x-evidence.ceiling",
    "x-evidence.gap-waiver",
    "x-gap-waiver",
    "x-input.file",
    "x-input.path",
    "x-input.sha256",
    "x-receipt.file",
    "x-receipt.path",
    "x-receipt.sha256",
    "x-receipt.default-receipt",
    "x-receipt.default-receipt-sha256",
    "x-council.id",
    "x-council.erratum",
    "x-owner.ruling",
    "x-release.minimum_set",
    "x-case.name",
    "x-case.proof",
    "x-ffi.contract",
    "x-ffi.symbol",
  ]
}
