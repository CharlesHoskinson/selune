// Silverfire v1.0.0 Q10 Domain Pack & x-* Extension Registry formal state machine (Quint 0.35.0).
//
// Scope: models silverfire-domain-pack/1 validation and active pack registry:
// - Q10-02: every pack evidence kind maps to a registered core Backend
// - Q10-03: pack loader rejects any pack adding an L3 evidence kind
// - Q10-04: pack loader rejects any pack raising a core Backend cap
// - Q10-05: pack loader rejects any pack gate with lattice_floor > Backend cap
// - Q10-08/Q10-09/Q10-10/Q10-11: core x-* grammar + pack x-* registration with
//   explicit type and checking_effect; unregistered x-* fields rejected fail-closed.
module domain_packs {
  pure val CORE_BACKENDS = Set("lean", "lean_bv_decide", "moon_prove", "quint", "dudect")
  pure val ALL_ATTEMPT_BACKENDS = Set("lean", "lean_bv_decide", "moon_prove", "quint", "dudect", "unknown_prover")
  pure val LEVELS = Set(0, 1, 2, 3)
  pure val CORE_EXT_FIELDS = Set("x-witness.main", "x-evidence.lane")
  pure val PACK_EXT_CANDIDATES = Set("x-ecdsa.assumption", "x-cag.gate", "x-custom.flag")
  pure val ALL_EXT_FIELDS = CORE_EXT_FIELDS.union(PACK_EXT_CANDIDATES)

  type PackEvKind = {
    name: str,
    backend: str,
    level: int
  }

  type PackGate = {
    gate_id: str,
    backend: str,
    floor: int
  }

  type PackExtReg = {
    name: str,
    has_type: bool,
    has_effect: bool
  }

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

  // Reachability witness flags
  var saw_valid_pack_load: bool
  var saw_rejected_l3: bool
  var saw_rejected_cap_raise: bool
  var saw_rejected_floor_above_cap: bool
  var saw_rejected_unreg_ext: bool
  var saw_accepted_ecdsa_ext: bool

  // Monotone safety violation latches (never cleared)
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
    saw_valid_pack_load' = false,
    saw_rejected_l3' = false,
    saw_rejected_cap_raise' = false,
    saw_rejected_floor_above_cap' = false,
    saw_rejected_unreg_ext' = false,
    saw_accepted_ecdsa_ext' = false,
    accepted_unmapped_backend' = false,
    accepted_pack_l3' = false,
    accepted_cap_raise' = false,
    accepted_floor_above_cap' = false,
    accepted_unregistered_ext' = false,
  }

  // Attempt to load a silverfire-domain-pack/1 carrying one evidence kind,
  // one backend cap override, one gate, and one x-* extension registration.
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
    val ev_not_l3 = ev_lvl <= 2
    val ev_within_cap = ev_backend_known and (ev_lvl <= candidate_caps.get(ev_b))
    val ev_ok = ev_backend_known and ev_not_l3 and ev_within_cap

    val g_floor_ok = g_floor <= candidate_caps.get(g_b)
    val existing_gates_ok = loaded_gates.forall(g => g.floor <= candidate_caps.get(g.backend))
    val existing_evs_ok = loaded_ev_kinds.forall(e => e.level <= candidate_caps.get(e.backend))
    val ext_ok = ext_has_type and ext_has_effect

    val pack_valid = ov_ok and ev_ok and g_floor_ok and existing_gates_ok and existing_evs_ok and ext_ok

    val ev_rec: PackEvKind = { name: "x-ecdsa.ev", backend: ev_b, level: ev_lvl }
    val gate_rec: PackGate = { gate_id: "CAG-01", backend: g_b, floor: g_floor }
    val ext_rec: PackExtReg = { name: ext_name, has_type: ext_has_type, has_effect: ext_has_effect }

    val next_saw_valid = saw_valid_pack_load or (pack_valid and ext_name == "x-ecdsa.assumption")
    val next_saw_l3 = saw_rejected_l3 or (not(pack_valid) and ev_lvl == 3)
    val next_saw_cap = saw_rejected_cap_raise or (not(pack_valid) and not(ov_ok))
    val next_saw_floor = saw_rejected_floor_above_cap or (not(pack_valid) and not(g_floor_ok))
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
      saw_valid_pack_load' = next_saw_valid,
      saw_rejected_l3' = next_saw_l3,
      saw_rejected_cap_raise' = next_saw_cap,
      saw_rejected_floor_above_cap' = next_saw_floor,
      saw_rejected_unreg_ext' = saw_rejected_unreg_ext,
      saw_accepted_ecdsa_ext' = saw_accepted_ecdsa_ext,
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

  // Q10-08, Q10-09, Q10-10, Q10-11: MARS checker inspects an x-* field in a module.
  action check_mars_ext_field = {
    nondet k = ALL_EXT_FIELDS.oneOf()
    val allowed = isRegisteredExt(loaded_ext_fields, k)
    val next_saw_unreg = saw_rejected_unreg_ext or not(allowed)
    val next_saw_ecdsa = saw_accepted_ecdsa_ext or (allowed and k == "x-ecdsa.assumption")
    val next_acc_unreg = accepted_unregistered_ext or (allowed and not(isRegisteredExt(loaded_ext_fields, k)))
    all {
      effective_caps' = effective_caps,
      loaded_ev_kinds' = loaded_ev_kinds,
      loaded_gates' = loaded_gates,
      loaded_ext_fields' = loaded_ext_fields,
      accepted_mars_exts' = if (allowed) accepted_mars_exts.union(Set(k)) else accepted_mars_exts,
      saw_valid_pack_load' = saw_valid_pack_load,
      saw_rejected_l3' = saw_rejected_l3,
      saw_rejected_cap_raise' = saw_rejected_cap_raise,
      saw_rejected_floor_above_cap' = saw_rejected_floor_above_cap,
      saw_rejected_unreg_ext' = next_saw_unreg,
      saw_accepted_ecdsa_ext' = next_saw_ecdsa,
      accepted_unmapped_backend' = accepted_unmapped_backend,
      accepted_pack_l3' = accepted_pack_l3,
      accepted_cap_raise' = accepted_cap_raise,
      accepted_floor_above_cap' = accepted_floor_above_cap,
      accepted_unregistered_ext' = next_acc_unreg,
    }
  }

  action step = any {
    attempt_load_pack,
    check_mars_ext_field,
  }

  // ---- Named State Invariants (Q10-02..Q10-05, Q10-10) ----

  val inv_q10_02_mapped_backend: bool =
    not(accepted_unmapped_backend) and
    loaded_ev_kinds.forall(ek => CORE_BACKENDS.contains(ek.backend))

  val inv_q10_03_no_pack_l3: bool =
    not(accepted_pack_l3) and
    loaded_ev_kinds.forall(ek => ek.level <= 2)

  val inv_q10_04_no_cap_raise: bool =
    not(accepted_cap_raise) and
    CORE_BACKENDS.forall(b => effective_caps.get(b) <= coreCap(b))

  val inv_q10_05_floor_le_cap: bool =
    not(accepted_floor_above_cap) and
    loaded_gates.forall(g => g.floor <= effective_caps.get(g.backend))

  val inv_q10_10_no_unregistered_ext: bool =
    not(accepted_unregistered_ext) and
    accepted_mars_exts.forall(k => isRegisteredExt(loaded_ext_fields, k))

  val inv_all: bool =
    inv_q10_02_mapped_backend and
    inv_q10_03_no_pack_l3 and
    inv_q10_04_no_cap_raise and
    inv_q10_05_floor_le_cap and
    inv_q10_10_no_unregistered_ext

  // Non-vacuity reachability witness:
  // Valid crypto pack loaded registering x-ecdsa.assumption, L3 injection rejected,
  // cap raise rejected, floor-above-cap rejected, unregistered x-* rejected, and
  // x-ecdsa.assumption accepted after pack load.
  val wit_domain_pack_lifecycle: bool =
    saw_valid_pack_load and
    saw_rejected_l3 and
    saw_rejected_cap_raise and
    saw_rejected_floor_above_cap and
    saw_rejected_unreg_ext and
    saw_accepted_ecdsa_ext

  // Negated witness for `quint run --invariant not_wit_domain_pack_lifecycle` (expected [violation])
  val not_wit_domain_pack_lifecycle: bool = not(wit_domain_pack_lifecycle)
}
