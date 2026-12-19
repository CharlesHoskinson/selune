// Single-fault mutant 1 (Q10-03 pack L3 injection):
// Fault: omits `ev_lvl <= 2` check in `attempt_load_pack`, allowing a pack to
// register an L3 evidence kind mapped to `lean`.
// Expected outcome: VIOLATES `inv_q10_03_no_pack_l3` and `inv_all` (`[violation]`).
module mutant_q10_03_pack_l3 {
  pure val CORE_BACKENDS = Set("lean", "lean_bv_decide", "moon_prove", "quint", "dudect")
  pure val ALL_ATTEMPT_BACKENDS = Set("lean", "lean_bv_decide", "moon_prove", "quint", "dudect", "unknown_prover")
  pure val LEVELS = Set(0, 1, 2, 3)
  pure val CORE_EXT_FIELDS = Set("x-witness.main", "x-evidence.lane")
  pure val PACK_EXT_CANDIDATES = Set("x-ecdsa.assumption", "x-cag.gate", "x-custom.flag")
  pure val ALL_EXT_FIELDS = CORE_EXT_FIELDS.union(PACK_EXT_CANDIDATES)

  type PackEvKind = { name: str, backend: str, level: int }
  type PackGate = { gate_id: str, backend: str, floor: int }
  type PackExtReg = { name: str, has_type: bool, has_effect: bool }

  pure def coreCap(b: str): int =
    if (b == "lean") 3
    else if (b == "lean_bv_decide") 2
    else if (b == "moon_prove") 2
    else if (b == "quint") 1
    else 0

  pure def minInt(a: int, b: int): int =
    if (a <= b) a else b

  var effective_caps: str -> int
  var loaded_ev_kinds: Set[PackEvKind]
  var loaded_gates: Set[PackGate]
  var loaded_ext_fields: Set[PackExtReg]
  var accepted_mars_exts: Set[str]
  var accepted_unmapped_backend: bool
  var accepted_pack_l3: bool
  var accepted_cap_raise: bool
  var accepted_floor_above_cap: bool
  var accepted_unregistered_ext: bool

  action init = all {
    effective_caps' = CORE_BACKENDS.mapBy(b => coreCap(b)),
    loaded_ev_kinds' = Set(),
    loaded_gates' = Set(),
    loaded_ext_fields' = Set(),
    accepted_mars_exts' = Set(),
    accepted_unmapped_backend' = false,
    accepted_pack_l3' = false,
    accepted_cap_raise' = false,
    accepted_floor_above_cap' = false,
    accepted_unregistered_ext' = false,
  }

  // FAULT: omits `ev_lvl <= 2` check!
  action attempt_load_pack = {
    nondet ev_b = ALL_ATTEMPT_BACKENDS.oneOf()
    nondet ev_lvl = LEVELS.oneOf()
    nondet ov_b = CORE_BACKENDS.oneOf()
    nondet ov_cap = LEVELS.oneOf()
    nondet g_b = CORE_BACKENDS.oneOf()
    nondet g_floor = LEVELS.oneOf()
    nondet ext_name = Set("x-ecdsa.assumption", "x-cag.gate").oneOf()
    nondet ext_has_type = Set(true, false).oneOf()
    nondet ext_has_effect = Set(true, false).oneOf()

    val ov_ok = ov_cap <= coreCap(ov_b)
    val next_eff_ov = minInt(ov_cap, effective_caps.get(ov_b))
    val candidate_caps = effective_caps.set(ov_b, next_eff_ov)

    val ev_backend_known = CORE_BACKENDS.contains(ev_b)
    val ev_within_cap = ev_backend_known and (ev_lvl <= candidate_caps.get(ev_b))
    val ev_ok = ev_backend_known and ev_within_cap

    val g_floor_ok = g_floor <= candidate_caps.get(g_b)
    val existing_gates_ok = loaded_gates.forall(g => g.floor <= candidate_caps.get(g.backend))
    val existing_evs_ok = loaded_ev_kinds.forall(e => e.level <= candidate_caps.get(e.backend))
    val ext_ok = ext_has_type and ext_has_effect
    val pack_valid = ov_ok and ev_ok and g_floor_ok and existing_gates_ok and existing_evs_ok and ext_ok

    val ev_rec: PackEvKind = { name: "x-ecdsa.ev", backend: ev_b, level: ev_lvl }
    val gate_rec: PackGate = { gate_id: "CAG-01", backend: g_b, floor: g_floor }
    val ext_rec: PackExtReg = { name: ext_name, has_type: ext_has_type, has_effect: ext_has_effect }

    val next_acc_unmapped = accepted_unmapped_backend or (pack_valid and not(ev_backend_known))
    val next_acc_l3 = accepted_pack_l3 or (pack_valid and ev_lvl == 3)
    val next_acc_cap = accepted_cap_raise or (pack_valid and candidate_caps.get(ov_b) > coreCap(ov_b))
    val next_acc_floor = accepted_floor_above_cap or (pack_valid and g_floor > candidate_caps.get(g_b))

    all {
      effective_caps' = if (pack_valid) candidate_caps else effective_caps,
      loaded_ev_kinds' = if (pack_valid) loaded_ev_kinds.union(Set(ev_rec)) else loaded_ev_kinds,
      loaded_gates' = if (pack_valid) loaded_gates.union(Set(gate_rec)) else loaded_gates,
      loaded_ext_fields' = if (pack_valid) loaded_ext_fields.union(Set(ext_rec)) else loaded_ext_fields,
      accepted_mars_exts' = accepted_mars_exts,
      accepted_unmapped_backend' = next_acc_unmapped,
      accepted_pack_l3' = next_acc_l3,
      accepted_cap_raise' = next_acc_cap,
      accepted_floor_above_cap' = next_acc_floor,
      accepted_unregistered_ext' = accepted_unregistered_ext,
    }
  }

  pure def isRegisteredExt(exts: Set[PackExtReg], k: str): bool =
    CORE_EXT_FIELDS.contains(k) or
    exts.exists(e => e.name == k and e.has_type and e.has_effect)

  action check_mars_ext_field = {
    nondet k = ALL_EXT_FIELDS.oneOf()
    val allowed = isRegisteredExt(loaded_ext_fields, k)
    all {
      effective_caps' = effective_caps,
      loaded_ev_kinds' = loaded_ev_kinds,
      loaded_gates' = loaded_gates,
      loaded_ext_fields' = loaded_ext_fields,
      accepted_mars_exts' = if (allowed) accepted_mars_exts.union(Set(k)) else accepted_mars_exts,
      accepted_unmapped_backend' = accepted_unmapped_backend,
      accepted_pack_l3' = accepted_pack_l3,
      accepted_cap_raise' = accepted_cap_raise,
      accepted_floor_above_cap' = accepted_floor_above_cap,
      accepted_unregistered_ext' = accepted_unregistered_ext,
    }
  }

  action step = any { attempt_load_pack, check_mars_ext_field }

  val inv_q10_03_no_pack_l3: bool =
    not(accepted_pack_l3) and loaded_ev_kinds.forall(ek => ek.level <= 2)

  val inv_all: bool =
    not(accepted_unmapped_backend) and
    inv_q10_03_no_pack_l3 and
    not(accepted_cap_raise) and
    not(accepted_floor_above_cap) and
    not(accepted_unregistered_ext)
}
