///|
/// Formally verified pure-integer Silverfire Q09 Warden registry, overlay,
/// backend-binding, audited-goal, and gate-credit kernels (`libs/warden/proofs/kernel.mbt`).
///
/// Discharged via `moon prove --deny-warn` under BOTH:
///   1. Default mathematical-Int prelude, AND
///   2. 32-bit signed machine-Int prelude (`prelude_proof_machine_int`).
///
/// Zero external imports, zero `proof_axiomatized` assumptions.
/// Directly imported and called by production code in `libs/warden`.

///|
/// Q09-02: Core checks are strictly immune to pack disable requests.
/// A pack may disable a check iff it is NOT a core check, belongs to that pack,
/// and is explicitly marked optional.
pub fn q09_pack_can_disable_check(
  is_core : Bool,
  pack_owns_check : Bool,
  is_optional : Bool,
) -> Bool where {
  proof_ensure: res =>
    !(is_core && res) && (res == (!is_core && pack_owns_check && is_optional)),
} {
  if is_core {
    false
  } else {
    pack_owns_check && is_optional
  }
}

///|
/// Q09-06: Effective verdict code for an overlay check record, governed strictly
/// by the registry-resolved `registry_has_native` flag.
/// Whenever `registry_has_native == false`, the effective verdict is strictly `6`
/// (`unknown`), never `proved` (`0`) or `passed` (`1`).
pub fn q09_overlay_effective_verdict(
  registry_has_native : Bool,
  raw_verdict : Int,
) -> Int where {
  proof_require: valid_verdict_code(raw_verdict),
  proof_ensure: res =>
    valid_verdict_code(res) &&
    (if !registry_has_native { res == 6 } else { res == raw_verdict }) &&
    !(!registry_has_native && is_positive_verdict(res)),
} {
  if registry_has_native {
    raw_verdict
  } else {
    6
  }
}

///|
/// Q09-06: Effective evidence level code (`0=L0, 1=L1, 2=L2, 3=L3`) for an overlay
/// check record, governed strictly by `registry_has_native`.
/// Whenever `registry_has_native == false`, the effective level is strictly `0` (`L0`).
pub fn q09_overlay_effective_level(
  registry_has_native : Bool,
  raw_level : Int,
) -> Int where {
  proof_require: valid_level_code(raw_level),
  proof_ensure: res =>
    valid_level_code(res) &&
    (if !registry_has_native { res == 0 } else { res == raw_level }) &&
    !(!registry_has_native && res > 0),
} {
  if registry_has_native {
    raw_level
  } else {
    0
  }
}

///|
/// Q09-06 / W2-07 validator: resolves handler presence strictly from the registry
/// (`is_registered`, `registry_has_native`) and NEVER trusts `claimed_has_native`.
/// Rejects:
///   - unregistered check IDs (`!is_registered`);
///   - spoofed handler claims (`claimed_has_native != registry_has_native`);
///   - unbacked overlays (`!registry_has_native`) emitting any verdict != `unknown` (6),
///     any level > `L0` (0), or `credited_gate_proof == true`;
///   - any `credited_gate_proof == true` lacking a verified receipt SHA-256 or a
///     positive verdict (`0` or `1`).
pub fn q09_overlay_record_valid(
  is_registered : Bool,
  registry_has_native : Bool,
  claimed_has_native : Bool,
  emitted_verdict : Int,
  emitted_level : Int,
  credited_gate_proof : Bool,
  has_verified_receipt_sha : Bool,
) -> Bool where {
  proof_require: valid_verdict_code(emitted_verdict) &&
  valid_level_code(emitted_level),
  proof_ensure: res =>
    !(!is_registered && res) &&
    !(!(claimed_has_native == registry_has_native) && res) &&
    !(
      !registry_has_native &&
      res &&
      (emitted_verdict != 6 || emitted_level != 0 || credited_gate_proof)
    ) &&
    !(
      credited_gate_proof &&
      res &&
      (!registry_has_native || !has_verified_receipt_sha || !is_positive_verdict(emitted_verdict))
    ),
} {
  if !is_registered {
    false
  } else if (claimed_has_native && !registry_has_native) ||
    (!claimed_has_native && registry_has_native) {
    false
  } else if !registry_has_native {
    emitted_verdict == 6 && emitted_level == 0 && !credited_gate_proof
  } else if credited_gate_proof {
    has_verified_receipt_sha && (emitted_verdict == 0 || emitted_verdict == 1)
  } else {
    true
  }
}

///|
/// Q09-05 / W2-07: Verifies expected backend class and exact independent required
/// declaration/goal set coverage.
/// Rejects:
///   - wrong backends (e.g. `moon-prove` for Lean check `WD-SF-012`),
///   - empty independent `required_goal_count` when `require_goals == true`,
///   - missing required declarations (`matched_required_count < required_goal_count`),
///   - empty `per_goal_axioms`, blank goal names, or non-standard axioms.
pub fn q09_wdsf_backend_and_goals_valid(
  expected_backend : Int,
  actual_backend : Int,
  require_goals : Bool,
  required_goal_count : Int,
  matched_required_count : Int,
  audited_goal_count : Int,
  all_goal_names_nonempty : Bool,
  all_axioms_standard : Bool,
) -> Bool where {
  proof_require: valid_backend_code(expected_backend) &&
  valid_backend_code(actual_backend) &&
  required_goal_count >= 0 &&
  matched_required_count >= 0 &&
  matched_required_count <= required_goal_count &&
  audited_goal_count >= 0,
  proof_ensure: res =>
    res == (
      backend_matches(expected_backend, actual_backend) &&
      audited_goals_complete(
        require_goals,
        required_goal_count,
        matched_required_count,
        audited_goal_count,
        all_goal_names_nonempty,
        all_axioms_standard,
      )
    ) &&
    !(actual_backend == 0 && res) &&
    !(expected_backend != 0 && actual_backend != expected_backend && res) &&
    !(require_goals && required_goal_count == 0 && res) &&
    !(require_goals && matched_required_count < required_goal_count && res) &&
    !(require_goals && audited_goal_count == 0 && res) &&
    !(!all_goal_names_nonempty && res) &&
    !(!all_axioms_standard && res),
} {
  let b_ok = actual_backend > 0 &&
    (expected_backend == 0 || actual_backend == expected_backend)
  let g_ok = (
      !require_goals ||
      (
        required_goal_count > 0 &&
        audited_goal_count >= required_goal_count &&
        matched_required_count == required_goal_count
      )
    ) &&
    all_goal_names_nonempty &&
    all_axioms_standard
  b_ok && g_ok
}

///|
/// Q09-05 / W2-07: A release gate citing a WD-SF check is admissible ONLY when
/// ALL seven checks hold:
///   1. registered in WardenCheckRegistry,
///   2. backed by a registry-resolved native handler,
///   3. decoded ReceiptV2 raw bytes verified,
///   4. tree OID & cleanliness verified,
///   5. exact raw byte SHA-256 verified,
///   6. expected backend class matched,
///   7. audited declaration/goal set complete and within standard axiom budget.
pub fn q09_gate_cited_check_admissible(
  is_registered : Bool,
  registry_has_native : Bool,
  receipt_bytes_verified : Bool,
  tree_matches : Bool,
  hash_matches : Bool,
  backend_ok : Bool,
  audited_goals_ok : Bool,
) -> Bool where {
  proof_ensure: res =>
    res == (
      is_registered &&
      registry_has_native &&
      receipt_bytes_verified &&
      tree_matches &&
      hash_matches &&
      backend_ok &&
      audited_goals_ok
    ) &&
    !(!is_registered && res) &&
    !(!registry_has_native && res) &&
    !(!receipt_bytes_verified && res) &&
    !(!tree_matches && res) &&
    !(!hash_matches && res) &&
    !(!backend_ok && res) &&
    !(!audited_goals_ok && res),
} {
  is_registered &&
  registry_has_native &&
  receipt_bytes_verified &&
  tree_matches &&
  hash_matches &&
  backend_ok &&
  audited_goals_ok
}

///|
/// Q09-05 / W2-07: Recompute `credited_gate_proof` strictly from admissibility
/// and the verified positive effective verdict.
pub fn q09_recompute_gate_credit(
  gate_cited : Bool,
  admissible : Bool,
  effective_verdict : Int,
) -> Bool where {
  proof_require: valid_verdict_code(effective_verdict),
  proof_ensure: res =>
    res == (gate_cited && admissible && is_positive_verdict(effective_verdict)) &&
    !(!gate_cited && res) &&
    !(!admissible && res) &&
    !(!is_positive_verdict(effective_verdict) && res),
} {
  gate_cited && admissible && (effective_verdict == 0 || effective_verdict == 1)
}

///|
/// Q09-08: Every skipped check entry in a tick Receipt MUST carry a non-empty
/// check identifier and a non-empty skip reason.
pub fn q09_skipped_check_valid(id_len : Int, reason_len : Int) -> Bool where {
  proof_require: id_len >= 0 && reason_len >= 0,
  proof_ensure: res =>
    res == (id_len > 0 && reason_len > 0) &&
    !(id_len == 0 && res) &&
    !(reason_len == 0 && res),
} {
  id_len > 0 && reason_len > 0
}

///|
/// WD-SF-015: Non-upgradable evidence lattice guard.
/// Rejects any claim that upgrades `level` (`claimed_level > observed_level`),
/// promotes any non-positive verdict (`observed_verdict >= 2`) to `proved` (`0`)
/// or `passed` (`1`), or upgrades `passed` (`1`) to `proved` (`0`).
pub fn q09_verdict_not_upgraded(
  observed_verdict : Int,
  claimed_verdict : Int,
  observed_level : Int,
  claimed_level : Int,
) -> Bool where {
  proof_require: valid_verdict_code(observed_verdict) &&
  valid_verdict_code(claimed_verdict) &&
  valid_level_code(observed_level) &&
  valid_level_code(claimed_level),
  proof_ensure: res =>
    !(res && claimed_level > observed_level) &&
    !(res && observed_verdict >= 2 && claimed_verdict <= 1) &&
    !(res && observed_verdict == 1 && claimed_verdict == 0),
} {
  if claimed_level > observed_level {
    false
  } else if observed_verdict >= 2 && claimed_verdict <= 1 {
    false
  } else if observed_verdict == 1 && claimed_verdict == 0 {
    false
  } else {
    true
  }
}

///|
test "q09 proved kernels witness and negative controls" {
  // Q09-02
  assert_false(q09_pack_can_disable_check(true, true, true))
  assert_false(q09_pack_can_disable_check(true, false, true))
  assert_true(q09_pack_can_disable_check(false, true, true))
  assert_false(q09_pack_can_disable_check(false, false, true))
  assert_false(q09_pack_can_disable_check(false, true, false))

  // Q09-06 & W2-07 registry-backed overlay validation
  assert_eq(q09_overlay_effective_verdict(false, 1), 6)
  assert_eq(q09_overlay_effective_verdict(false, 0), 6)
  assert_eq(q09_overlay_effective_verdict(true, 1), 1)
  assert_eq(q09_overlay_effective_level(false, 3), 0)
  assert_eq(q09_overlay_effective_level(true, 2), 2)
  // Valid unbacked overlay (registry=false, claimed=false, unknown/L0, not credited)
  assert_true(q09_overlay_record_valid(true, false, false, 6, 0, false, false))
  // Astra probe: spoofed claimed_has_native=true when registry_has_native=false -> REJECT
  assert_false(q09_overlay_record_valid(true, false, true, 1, 2, true, true))
  assert_false(q09_overlay_record_valid(true, false, true, 6, 0, false, false))
  // Unbacked inflated verdict or level -> REJECT
  assert_false(q09_overlay_record_valid(true, false, false, 1, 0, false, false))
  assert_false(q09_overlay_record_valid(true, false, false, 6, 1, false, false))
  // Unregistered check -> REJECT
  assert_false(q09_overlay_record_valid(false, true, true, 1, 2, true, true))
  // Native check with credit requires verified receipt sha and positive verdict
  assert_true(q09_overlay_record_valid(true, true, true, 0, 3, true, true))
  assert_false(q09_overlay_record_valid(true, true, true, 0, 3, true, false))
  assert_false(q09_overlay_record_valid(true, true, true, 2, 0, true, true))

  // Q09-05 & W2-07 backend + exact independent required goal set coverage
  // Astra probe: WD-SF-012 (expected lean=2) on moon-prove(1) with 0 goals -> REJECT
  assert_false(q09_wdsf_backend_and_goals_valid(2, 1, true, 2, 0, 0, true, true))
  // WD-SF-012 on lean(2) with empty required_goals (0) -> REJECT fail-closed
  assert_false(q09_wdsf_backend_and_goals_valid(2, 2, true, 0, 0, 1, true, true))
  // WD-SF-012 on lean(2) with 0 audited goals -> REJECT
  assert_false(q09_wdsf_backend_and_goals_valid(2, 2, true, 2, 0, 0, true, true))
  // WD-SF-012 on lean(2) with required=[A,B], audited=[A] (matched 1 < 2) -> REJECT
  assert_false(q09_wdsf_backend_and_goals_valid(2, 2, true, 2, 1, 1, true, true))
  // WD-SF-012 on lean(2) with required=[A,B], audited=[Z] (matched 0 < 2, audited=1) -> REJECT
  assert_false(q09_wdsf_backend_and_goals_valid(2, 2, true, 2, 0, 1, true, true))
  // WD-SF-012 on lean(2) with required=[A,B], audited=[A,B] (matched 2 == 2) -> ACCEPT
  assert_true(q09_wdsf_backend_and_goals_valid(2, 2, true, 2, 2, 2, true, true))
  // WD-SF-012 on lean(2) with forbidden axiom -> REJECT
  assert_false(q09_wdsf_backend_and_goals_valid(2, 2, true, 2, 2, 2, true, false))
  // WD-SF-007 (expected moon-prove=1) on lean(2) -> REJECT
  assert_false(q09_wdsf_backend_and_goals_valid(1, 2, false, 0, 0, 0, true, true))
  // WD-SF-007 on moon-prove(1) -> ACCEPT
  assert_true(q09_wdsf_backend_and_goals_valid(1, 1, false, 0, 0, 0, true, true))

  // Gate admissibility & credit recomputation
  assert_true(q09_gate_cited_check_admissible(true, true, true, true, true, true, true))
  assert_false(q09_gate_cited_check_admissible(true, false, true, true, true, true, true))
  assert_false(q09_gate_cited_check_admissible(true, true, true, true, true, false, true))
  assert_false(q09_gate_cited_check_admissible(true, true, true, true, true, true, false))
  assert_true(q09_recompute_gate_credit(true, true, 0))
  assert_false(q09_recompute_gate_credit(true, false, 0))
  assert_false(q09_recompute_gate_credit(true, true, 2))
  assert_false(q09_recompute_gate_credit(false, true, 0))

  // Q09-08
  assert_true(q09_skipped_check_valid(9, 20))
  assert_false(q09_skipped_check_valid(9, 0))
  assert_false(q09_skipped_check_valid(0, 20))

  // WD-SF-015
  assert_true(q09_verdict_not_upgraded(0, 0, 3, 3))
  assert_true(q09_verdict_not_upgraded(0, 1, 2, 1))
  assert_false(q09_verdict_not_upgraded(1, 0, 2, 2))
  assert_false(q09_verdict_not_upgraded(6, 1, 0, 0))
  assert_false(q09_verdict_not_upgraded(1, 1, 1, 2))
}
