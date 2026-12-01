///|
/// Pure `moon prove`-verified bounded audit termination & hard-block dominance kernels
/// (`hoskinson/agentic_policy/proofs`).
/// Zero external imports, zero `proof_axiomatized` assumptions, pure integer arithmetic
/// verified under both default (unbounded) and `--machine-int` (32-bit Int) preludes.

///|
/// Reachable-state Lyapunov measure:
/// `measure(s) = if terminal { 0 } else { 3*rounds_left + 2*(!arbitration_used) + 1*(!recheck_used) }`.
/// Strictly non-negative and zero if and only if the episode is terminal.
pub fn audit_lyapunov_measure(
  rounds_left : Int,
  arbitration_used : Bool,
  recheck_used : Bool,
  terminal : Bool,
) -> Int where {
  proof_require: rounds_left >= 0 &&
    rounds_left <= 1000 &&
    !(!terminal && rounds_left == 0 && arbitration_used && recheck_used),
  proof_ensure: res => res >= 0 && (terminal == (res == 0)),
} {
  if terminal {
    0
  } else {
    let arb_term = if arbitration_used { 0 } else { 2 }
    let rec_term = if recheck_used { 0 } else { 1 }
    3 * rounds_left + arb_term + rec_term
  }
}

///|
/// Non-terminal `step_round` strictly decreases the Lyapunov measure and keeps `rounds_left >= 0`.
pub fn audit_measure_decreases_round(
  rounds_left : Int,
  arbitration_used : Bool,
  recheck_used : Bool,
  ends_terminal : Bool,
) -> Bool where {
  proof_require: rounds_left > 0 &&
    rounds_left <= 1000 &&
    !arbitration_used &&
    !recheck_used,
  proof_ensure: res => res == true,
} {
  let m_before = 3 * rounds_left + 3
  let new_rounds_left = rounds_left - 1
  let m_after = if ends_terminal { 0 } else { 3 * new_rounds_left + 3 }
  new_rounds_left >= 0 && m_after >= 0 && m_after < m_before
}

///|
/// Even when a fix diff latches the tier UP (`current_cap <= next_cap <= max_cap`),
/// `rounds_used` never resets, `new_rounds_left >= 0`, `new_rounds_used <= max_cap`,
/// and the global Lyapunov measure `3 * (max_cap - rounds_used) + 3` strictly decreases.
pub fn audit_measure_decreases_round_with_tier_latch(
  rounds_used : Int,
  current_cap : Int,
  next_cap : Int,
  max_cap : Int,
  ends_terminal : Bool,
) -> Bool where {
  proof_require: rounds_used >= 0 &&
    current_cap >= 1 &&
    next_cap >= current_cap &&
    max_cap >= next_cap &&
    max_cap <= 1000 &&
    rounds_used < current_cap,
  proof_ensure: res => res == true,
} {
  let m_before = 3 * (max_cap - rounds_used) + 3
  let new_rounds_used = rounds_used + 1
  let new_rounds_left = next_cap - new_rounds_used
  let m_after = if ends_terminal {
    0
  } else {
    3 * (max_cap - new_rounds_used) + 3
  }
  new_rounds_used <= next_cap &&
  new_rounds_used <= max_cap &&
  new_rounds_left >= 0 &&
  m_after >= 0 &&
  m_after < m_before
}

///|
/// One-shot `step_arbitrate` at cap (`rounds_left == 0 && !arbitration_used`)
/// strictly decreases the Lyapunov measure (by 2 for `FixThenGateRecheck`, or to 0 if terminal).
pub fn audit_measure_decreases_arbitrate(
  rounds_left : Int,
  arbitration_used : Bool,
  recheck_used : Bool,
  ends_terminal : Bool,
) -> Bool where {
  proof_require: rounds_left == 0 && !arbitration_used && !recheck_used,
  proof_ensure: res => res == true,
} {
  let m_before = 3 * rounds_left + 2 + 1
  let m_after = if ends_terminal { 0 } else { 3 * rounds_left + 1 }
  m_after >= 0 && m_after < m_before
}

///|
/// Single post-arbitration `step_recheck` (`!recheck_used`) always reaches terminal measure `0`
/// and strictly decreases the Lyapunov measure.
pub fn audit_measure_decreases_recheck(
  rounds_left : Int,
  arbitration_used : Bool,
  recheck_used : Bool,
) -> Bool where {
  proof_require: rounds_left == 0 && arbitration_used && !recheck_used,
  proof_ensure: res => res == true,
} {
  let m_before = 3 * rounds_left + 1
  let m_after = 0
  m_after == 0 && m_after < m_before
}

///|
/// Round cap bound: stepping a round never exceeds `cap`, and once `rounds_used == cap`
/// no additional round can be granted.
pub fn audit_rounds_bounded_by_cap(rounds_used : Int, cap : Int) -> Int where {
  proof_require: rounds_used >= 0 &&
    cap >= 1 &&
    cap <= 1000 &&
    rounds_used <= cap,
  proof_ensure: res => res >= rounds_used &&
    res <= cap &&
    !(rounds_used == cap && res != rounds_used) &&
    !(rounds_used < cap && res != rounds_used + 1),
} {
  if rounds_used < cap {
    rounds_used + 1
  } else {
    rounds_used
  }
}

///|
/// Hard-block & independence dominance kernel for arbitration verdict folding:
///   0 = Accepted, 1 = FixThenGateRecheck, 2 = EscalatedToOwner.
/// Proves that whenever `has_hard_block == true` OR `!arbiter_independent` OR
/// `has_uphold_escalate`, the outcome is unconditionally `2` (EscalatedToOwner)
/// and can NEVER be `0` (Accepted).
pub fn audit_hard_block_dominates(
  has_hard_block : Bool,
  arbiter_independent : Bool,
  arbiter_wants_accept : Bool,
  has_uphold_fix : Bool,
  has_uphold_escalate : Bool,
) -> Int where {
  proof_ensure: res => res >= 0 &&
    res <= 2 &&
    !(has_hard_block && res != 2) &&
    !(!arbiter_independent && res != 2) &&
    !(has_uphold_escalate && res != 2) &&
    !(has_hard_block && res == 0) &&
    !(res == 0 &&
      !(!has_hard_block &&
        arbiter_independent &&
        !has_uphold_escalate &&
        !has_uphold_fix &&
        arbiter_wants_accept)),
} {
  if has_hard_block {
    2
  } else if !arbiter_independent {
    2
  } else if has_uphold_escalate {
    2
  } else if has_uphold_fix {
    1
  } else if arbiter_wants_accept {
    0
  } else {
    2
  }
}

///|
/// Monotone tier latching: `max(tier_a, tier_b)` maps to an effective cap
/// that is never below either input tier's cap and never exceeds `cap3`.
pub fn audit_tier_cap_monotone(
  tier_a : Int,
  tier_b : Int,
  cap0 : Int,
  cap1 : Int,
  cap2 : Int,
  cap3 : Int,
) -> Int where {
  proof_require: tier_a >= 0 &&
    tier_a <= 3 &&
    tier_b >= 0 &&
    tier_b <= 3 &&
    cap0 >= 1 &&
    cap1 >= cap0 &&
    cap2 >= cap1 &&
    cap3 >= cap2 &&
    cap3 <= 1000,
  proof_ensure: res => res >= cap0 &&
    res <= cap3 &&
    !(tier_a == 0 && res < cap0) &&
    !(tier_a == 1 && res < cap1) &&
    !(tier_a == 2 && res < cap2) &&
    !(tier_a == 3 && res < cap3) &&
    !(tier_b == 0 && res < cap0) &&
    !(tier_b == 1 && res < cap1) &&
    !(tier_b == 2 && res < cap2) &&
    !(tier_b == 3 && res < cap3),
} {
  let eff_tier = if tier_a >= tier_b { tier_a } else { tier_b }
  if eff_tier == 0 {
    cap0
  } else if eff_tier == 1 {
    cap1
  } else if eff_tier == 2 {
    cap2
  } else {
    cap3
  }
}

///|
/// Terminal absorption kernel: once terminal, measure remains 0 regardless of replayed events.
pub fn audit_terminal_absorbing(
  terminal : Bool,
  rounds_left : Int,
  arbitration_used : Bool,
  recheck_used : Bool,
) -> Int where {
  proof_require: rounds_left >= 0 && rounds_left <= 1000,
  proof_ensure: res => res >= 0 && !(terminal && res != 0),
} {
  if terminal {
    0
  } else {
    let arb_term = if arbitration_used { 0 } else { 2 }
    let rec_term = if recheck_used { 0 } else { 1 }
    3 * rounds_left + arb_term + rec_term
  }
}

///|
test "audit termination proof kernels match runtime expectations" {
  assert_eq(audit_lyapunov_measure(3, false, false, false), 12)
  assert_eq(audit_lyapunov_measure(0, false, false, false), 3)
  assert_eq(audit_lyapunov_measure(0, true, false, false), 1)
  assert_eq(audit_lyapunov_measure(0, true, true, true), 0)
  assert_true(audit_measure_decreases_round(3, false, false, false))
  assert_true(audit_measure_decreases_round(1, false, false, true))
  assert_true(audit_measure_decreases_round_with_tier_latch(0, 1, 3, 3, false))
  assert_true(audit_measure_decreases_round_with_tier_latch(1, 2, 3, 3, false))
  assert_true(audit_measure_decreases_arbitrate(0, false, false, false))
  assert_true(audit_measure_decreases_arbitrate(0, false, false, true))
  assert_true(audit_measure_decreases_recheck(0, true, false))
  assert_eq(audit_rounds_bounded_by_cap(2, 3), 3)
  assert_eq(audit_rounds_bounded_by_cap(3, 3), 3)
  assert_eq(audit_hard_block_dominates(true, true, true, false, false), 2)
  assert_eq(audit_hard_block_dominates(false, false, true, false, false), 2)
  assert_eq(audit_hard_block_dominates(false, true, true, false, false), 0)
  assert_eq(audit_hard_block_dominates(false, true, true, true, false), 1)
  assert_eq(audit_tier_cap_monotone(1, 3, 1, 2, 3, 4), 4)
  assert_eq(audit_terminal_absorbing(true, 3, false, false), 0)
}
