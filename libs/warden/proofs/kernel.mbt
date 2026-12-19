///|
/// Formally verified pure-integer Silverfire Q09 Warden registry & overlay
/// kernels (`libs/warden/proofs/kernel.mbt`).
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
/// Q09-06: Effective verdict code for an overlay check record.
/// Verdict encoding (10-word vocabulary):
///   0 = proved, 1 = passed, 2 = failed, 3 = disproved, 4 = counterexample,
///   5 = timeout, 6 = unknown, 7 = unsupported, 8 = cancelled, 9 = tool-error.
/// Whenever `has_native_handler == false`, the effective verdict is strictly `6` (`unknown`),
/// never `proved` (`0`) or `passed` (`1`).
pub fn q09_overlay_effective_verdict(
  has_native_handler : Bool,
  raw_verdict : Int,
) -> Int where {
  proof_require: raw_verdict >= 0 && raw_verdict <= 9,
  proof_ensure: res =>
    res >= 0 &&
    res <= 9 &&
    (if !has_native_handler { res == 6 } else { res == raw_verdict }) &&
    !(!has_native_handler && (res == 0 || res == 1)),
} {
  if has_native_handler {
    raw_verdict
  } else {
    6
  }
}

///|
/// Q09-06: Effective evidence level code (`0=L0, 1=L1, 2=L2, 3=L3`) for an overlay check record.
/// Whenever `has_native_handler == false`, the effective level is strictly `0` (`L0`).
pub fn q09_overlay_effective_level(
  has_native_handler : Bool,
  raw_level : Int,
) -> Int where {
  proof_require: raw_level >= 0 && raw_level <= 3,
  proof_ensure: res =>
    res >= 0 &&
    res <= 3 &&
    (if !has_native_handler { res == 0 } else { res == raw_level }) &&
    !(!has_native_handler && res > 0),
} {
  if has_native_handler {
    raw_level
  } else {
    0
  }
}

///|
/// Q09-06 validator: rejects any overlay tick record lacking a native handler
/// that emits a verdict other than `unknown` (`6`) or a level above `L0` (`0`).
pub fn q09_overlay_record_valid(
  has_native_handler : Bool,
  emitted_verdict : Int,
  emitted_level : Int,
) -> Bool where {
  proof_require: emitted_verdict >= 0 &&
  emitted_verdict <= 9 &&
  emitted_level >= 0 &&
  emitted_level <= 3,
  proof_ensure: res =>
    (if !has_native_handler {
      res == (emitted_verdict == 6 && emitted_level == 0)
    } else {
      res
    }) &&
    !(!has_native_handler && res && (emitted_verdict != 6 || emitted_level != 0)),
} {
  if has_native_handler {
    true
  } else {
    emitted_verdict == 6 && emitted_level == 0
  }
}

///|
/// Q09-05: A release gate citing a WD-SF check may accept native execution ONLY
/// when the check is registered, backed by a native handler, AND verified over
/// real decoded Receipt bytes.
pub fn q09_gate_cited_check_admissible(
  is_registered : Bool,
  has_native_handler : Bool,
  receipt_bytes_verified : Bool,
) -> Bool where {
  proof_ensure: res =>
    res == (is_registered && has_native_handler && receipt_bytes_verified) &&
    !(!is_registered && res) &&
    !(!has_native_handler && res) &&
    !(!receipt_bytes_verified && res),
} {
  is_registered && has_native_handler && receipt_bytes_verified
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
  proof_require: observed_verdict >= 0 &&
  observed_verdict <= 9 &&
  claimed_verdict >= 0 &&
  claimed_verdict <= 9 &&
  observed_level >= 0 &&
  observed_level <= 3 &&
  claimed_level >= 0 &&
  claimed_level <= 3,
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

  // Q09-06
  assert_eq(q09_overlay_effective_verdict(false, 1), 6)
  assert_eq(q09_overlay_effective_verdict(false, 0), 6)
  assert_eq(q09_overlay_effective_verdict(true, 1), 1)
  assert_eq(q09_overlay_effective_level(false, 3), 0)
  assert_eq(q09_overlay_effective_level(true, 2), 2)
  assert_true(q09_overlay_record_valid(false, 6, 0))
  assert_false(q09_overlay_record_valid(false, 1, 0))
  assert_false(q09_overlay_record_valid(false, 6, 1))
  assert_true(q09_overlay_record_valid(true, 1, 2))

  // Q09-05
  assert_true(q09_gate_cited_check_admissible(true, true, true))
  assert_false(q09_gate_cited_check_admissible(true, false, true))
  assert_false(q09_gate_cited_check_admissible(true, true, false))
  assert_false(q09_gate_cited_check_admissible(false, true, true))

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
