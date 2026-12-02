///|
/// Pure `moon prove` formal arithmetic and platform guard kernels (`SCR-010`, `SCR-023`).
/// MIRROR_SOURCE_SHA256 libs/crypto_execution/coordinator.mbt de3f960eed31b44fce123225ac4d2bd4551b4b346ac68aa7c4b7137b4eba323a
///
/// PACKAGE TAXONOMY & SCOPE BOUNDARY (standalone verification package
/// `hoskinson/selune_crypto_proofs`; NOT imported by `libs/crypto_*`):
///   - Section A [ABSTRACT_MODEL_LIMB_KERNELS — NOT production limbs/Fe9]: 5 goals
///       4 radix-2^26 signed `Int64` widening kernels (`widening_adc_limb26`,
///       `widening_sbb_limb26`, `widening_mac_limb26`, `reduce_limb26_carry_bound`) are
///       **abstract model-level carry-chain lemmas** distinct from production
///       `libs/crypto_core/limbs.mbt` (radix-2^64 `UInt64` / split-32-bit unsigned wide
///       arithmetic) and production `libs/crypto_field/fe9.mbt` (radix-2^29 nominal
///       `Fe9Secp256k1`/`Fe9P256`, mirrored directly in `proofs/crypto/mont_fe9_kernels.mbt`),
///       plus 1 generic radix-2^32 `UInt64` add-with-carry helper (`widening_adc_u32_in_u64`).
///   - Section B [PLATFORM_GAS_AND_CREDIT_GUARDS — NON-CRYPTOGRAPHIC]: 5 goals
///       Deterministic gas, resource ceiling, and weighted worker credit guards.
///   - Section C [PLATFORM_TICKET_FENCE_AND_CURSOR_GUARDS — NON-CRYPTOGRAPHIC]: 5 goals
///       Ticket-fence monotonicity, stale-ticket fencing, and ordered cursor commit guards.
///       Exact production counterpart for `advance_ticket_fence`:
///       `libs/crypto_execution/coordinator.mbt::advance_monotonic_counter_checked`
///       (statement-for-statement mirror wired into `next_ticket_id`, `next_snapshot_id`,
///       `attempt_id`, `epoch`, `next_seal_id`, and `next_event_seq`).
///
/// Cryptographic Silverfire field/Montgomery/ECDSA kernels live separately in
/// `proofs/crypto/mont_fe9_kernels.mbt` (19 goals) and `proofs/crypto/ecdsa_kernels.mbt`
/// (13 goals). Zero `proof_axiomatized` assumptions. Proof discharge is established by
/// running `./bin/selune prove crypto` and `./bin/selune prove --machine-int crypto`.

// ============================================================================
// Section A: Abstract Model-Level Widening Limb Lemmas (5 goals)
// Category: ABSTRACT_MODEL_LIMB_KERNELS (radix-2^26 Int64 model lemmas; distinct from
// `libs/crypto_core/limbs.mbt` radix-2^64 UInt64 and `libs/crypto_field/fe9.mbt` radix-2^29)
// ============================================================================

///|
/// Radix-2^26 widening add-with-carry (`SCR-002`, `SCR-004`).
/// Returns `(limb_lo, carry_out)` preserving `limb_lo + carry_out * 2^26 == a + b + carry_in`
/// without signed 64-bit overflow under machine-integer semantics.
pub fn widening_adc_limb26(
  a : Int64,
  b : Int64,
  carry_in : Int64,
) -> (Int64, Int64) where {
  proof_require: 0L <= a &&
    a < 67108864L &&
    0L <= b &&
    b < 67108864L &&
    0L <= carry_in &&
    carry_in <= 1L,
  proof_ensure: res => match res {
    (lo, carry_out) =>
      0L <= lo &&
      lo < 67108864L &&
      0L <= carry_out &&
      carry_out <= 1L &&
      lo + carry_out * 67108864L == a + b + carry_in
  },
} {
  let sum = a + b + carry_in
  if sum >= 67108864L {
    (sum - 67108864L, 1L)
  } else {
    (sum, 0L)
  }
}

///|
/// Radix-2^26 widening subtract-with-borrow (`SCR-002`, `SCR-004`).
/// Returns `(limb_lo, borrow_out)` preserving `limb_lo - borrow_out * 2^26 == a - b - borrow_in`
/// with canonical non-negative output limb in `[0, 2^26)`.
pub fn widening_sbb_limb26(
  a : Int64,
  b : Int64,
  borrow_in : Int64,
) -> (Int64, Int64) where {
  proof_require: 0L <= a &&
    a < 67108864L &&
    0L <= b &&
    b < 67108864L &&
    0L <= borrow_in &&
    borrow_in <= 1L,
  proof_ensure: res => match res {
    (lo, borrow_out) =>
      0L <= lo &&
      lo < 67108864L &&
      0L <= borrow_out &&
      borrow_out <= 1L &&
      lo - borrow_out * 67108864L == a - b - borrow_in
  },
} {
  let diff = a - b - borrow_in
  if diff < 0L {
    (diff + 67108864L, 1L)
  } else {
    (diff, 0L)
  }
}

///|
/// Radix-2^26 widening multiply-accumulate (`a * b + acc + carry_in`) into `(lo, hi)` limbs.
/// Maximum intermediate value is `(2^26 - 1)^2 + 2 * (2^26 - 1) = 2^52 - 1 < Int64.max_value`,
/// guaranteeing exact non-overflowing decomposition under machine-integer semantics.
pub fn widening_mac_limb26(
  a : Int64,
  b : Int64,
  acc : Int64,
  carry_in : Int64,
) -> (Int64, Int64) where {
  proof_require: 0L <= a &&
    a < 67108864L &&
    0L <= b &&
    b < 67108864L &&
    0L <= acc &&
    acc < 67108864L &&
    0L <= carry_in &&
    carry_in < 67108864L,
  proof_ensure: res => match res {
    (lo, hi) =>
      0L <= lo &&
      lo < 67108864L &&
      0L <= hi &&
      hi < 67108864L &&
      hi * 67108864L + lo == a * b + acc + carry_in
  },
} {
  let prod = a * b
  proof_assert 0L <= prod
  proof_assert prod <= a * 67108863L
  proof_assert prod <= 4503599493152769L
  let total = prod + acc + carry_in
  proof_assert 0L <= total
  proof_assert total <= 4503599627370495L
  proof_assert total < 67108864L * 67108864L
  let hi = total / 67108864L
  let lo = total % 67108864L
  proof_assert 0L <= hi && hi < 67108864L
  proof_assert 0L <= lo && lo < 67108864L
  proof_assert hi * 67108864L + lo == total
  (lo, hi)
}

///|
/// Radix-2^26 carry-propagation bound for limb normalization.
/// For any non-negative accumulator bounded by `(max_carry + 1) * 2^26 - 1`
/// (with `max_carry <= 1048576`), returns canonical `(lo, hi)` with `0 <= hi <= max_carry`.
pub fn reduce_limb26_carry_bound(
  limb : Int64,
  max_carry : Int64,
) -> (Int64, Int64) where {
  proof_require: 0L <= max_carry &&
    max_carry <= 1048576L &&
    0L <= limb &&
    limb <= (max_carry + 1L) * 67108864L - 1L,
  proof_ensure: res => match res {
    (lo, hi) =>
      0L <= lo &&
      lo < 67108864L &&
      0L <= hi &&
      hi <= max_carry &&
      hi * 67108864L + lo == limb
  },
} {
  let hi = limb / 67108864L
  let lo = limb % 67108864L
  (lo, hi)
}

///|
/// Radix-2^32 unsigned 64-bit widening add-with-carry (`UInt64` machine-int kernel).
/// Returns `(lo, carry_out)` preserving `lo + carry_out * 2^32 == a + b + carry_in`.
pub fn widening_adc_u32_in_u64(
  a : UInt64,
  b : UInt64,
  carry_in : UInt64,
) -> (UInt64, UInt64) where {
  proof_require: a < 4294967296UL &&
    b < 4294967296UL &&
    carry_in <= 1UL,
  proof_ensure: res => match res {
    (lo, carry_out) =>
      lo < 4294967296UL &&
      carry_out <= 1UL &&
      lo + carry_out * 4294967296UL == a + b + carry_in
  },
} {
  let sum = a + b + carry_in
  if sum >= 4294967296UL {
    (sum - 4294967296UL, 1UL)
  } else {
    (sum, 0UL)
  }
}

// ============================================================================
// Section B: Platform Gas, Budget & Weighted Credit Guards (5 goals)
// Category: PLATFORM_GAS_AND_CREDIT_GUARDS (NON-CRYPTOGRAPHIC runtime guards)
// ============================================================================

///|
/// Exact deterministic gas charge kernel (`SCR-009`, non-cryptographic platform guard).
/// Total over all `Int64` inputs: rejects negative inputs or `cost > remaining` without mutating
/// remaining gas; when admitted, exact conservation `next + cost == remaining` holds.
pub fn charge_gas_exact(remaining : Int64, cost : Int64) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_remaining) =>
      if remaining < 0L || cost < 0L || cost > remaining {
        !admitted && next_remaining == remaining
      } else {
        admitted &&
        next_remaining >= 0L &&
        next_remaining <= remaining &&
        next_remaining == remaining - cost &&
        next_remaining + cost == remaining
      }
  },
} {
  if remaining < 0L || cost < 0L || cost > remaining {
    (false, remaining)
  } else {
    (true, remaining - cost)
  }
}

///|
/// Cumulative gas budget admission (`SCR-009`, `SCR-030`).
/// Checks `step_cost <= budget - used` BEFORE adding so `used + step_cost` never overflows `Int64`.
pub fn admit_gas_step(
  budget : Int64,
  used : Int64,
  step_cost : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_used) =>
      if budget < 0L || used < 0L || step_cost < 0L || used > budget {
        !admitted && next_used == used
      } else {
        admitted == (step_cost <= budget - used) &&
        (if admitted {
          next_used == used + step_cost &&
          next_used >= used &&
          next_used <= budget &&
          next_used - used == step_cost
        } else {
          next_used == used && next_used <= budget
        })
      }
  },
} {
  if budget < 0L || used < 0L || step_cost < 0L || used > budget {
    (false, used)
  } else if step_cost <= budget - used {
    (true, used + step_cost)
  } else {
    (false, used)
  }
}

///|
/// Weighted worker credit reservation (`SCR-026`).
/// Requires strictly positive `weight > 0` and checks `weight <= credit_limit - reserved`
/// before addition so `reserved + weight` never exceeds `credit_limit` or overflows `Int64`.
pub fn admit_weighted_credit(
  credit_limit : Int64,
  reserved : Int64,
  weight : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_reserved) =>
      if credit_limit < 0L ||
        reserved < 0L ||
        weight <= 0L ||
        reserved > credit_limit {
        !admitted && next_reserved == reserved
      } else {
        admitted == (weight <= credit_limit - reserved) &&
        (if admitted {
          next_reserved == reserved + weight &&
          next_reserved > reserved &&
          next_reserved <= credit_limit
        } else {
          next_reserved == reserved && next_reserved <= credit_limit
        })
      }
  },
} {
  if credit_limit < 0L ||
    reserved < 0L ||
    weight <= 0L ||
    reserved > credit_limit {
    (false, reserved)
  } else if weight <= credit_limit - reserved {
    (true, reserved + weight)
  } else {
    (false, reserved)
  }
}

///|
/// Weighted worker credit release (`SCR-026`).
/// Rejects negative reserved balances, non-positive weights, or over-release (`weight > reserved`)
/// so credit release can never underflow or inflate available worker capacity.
pub fn release_weighted_credit(
  reserved : Int64,
  weight : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (released, next_reserved) =>
      if reserved < 0L || weight <= 0L || weight > reserved {
        !released && next_reserved == reserved
      } else {
        released &&
        next_reserved >= 0L &&
        next_reserved < reserved &&
        next_reserved == reserved - weight &&
        next_reserved + weight == reserved
      }
  },
} {
  if reserved < 0L || weight <= 0L || weight > reserved {
    (false, reserved)
  } else {
    (true, reserved - weight)
  }
}

///|
/// Canonical parser resource ceiling guard (`SCR-017`, `SCR-023`).
/// Enforces non-negative payload bytes and nesting depth within explicit resource ceilings.
pub fn admit_canonical_frame_budget(
  payload_len : Int,
  max_bytes : Int,
  depth : Int,
  max_depth : Int,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (max_bytes >= 0 &&
    max_depth >= 0 &&
    payload_len >= 0 &&
    payload_len <= max_bytes &&
    depth >= 0 &&
    depth <= max_depth),
} {
  max_bytes >= 0 &&
  max_depth >= 0 &&
  payload_len >= 0 &&
  payload_len <= max_bytes &&
  depth >= 0 &&
  depth <= max_depth
}

// ============================================================================
// Section C: Platform Ticket-Fence & Ordered Cursor Guards (5 goals)
// Category: PLATFORM_TICKET_FENCE_AND_CURSOR_GUARDS (NON-CRYPTOGRAPHIC runtime guards)
// ============================================================================

///|
/// Monotonic ticket-fence advancement (`SCR-025`, `SCR-027`, `SCR-028`, non-cryptographic).
/// Total over all `Int64` values: refuses negative fences and `Int64.max_value` saturation
/// (never wraps), and otherwise strictly advances `next == current_fence + 1 > current_fence`.
/// Production counterpart: `libs/crypto_execution/coordinator.mbt::advance_monotonic_counter_checked`
/// (statement-for-statement mirror guarding `next_ticket_id`, `next_snapshot_id`, `attempt_id`,
/// `epoch`, `next_seal_id`, and `next_event_seq`).
pub fn advance_ticket_fence(current_fence : Int64) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (advanced, next_fence) =>
      if current_fence < 0L || current_fence == 9223372036854775807L {
        !advanced && next_fence == current_fence
      } else {
        advanced &&
        next_fence == current_fence + 1L &&
        next_fence > current_fence &&
        next_fence >= 1L
      }
  },
} {
  if current_fence < 0L || current_fence == 9223372036854775807L {
    (false, current_fence)
  } else {
    (true, current_fence + 1L)
  }
}

///|
/// Writer ticket-fence validation (`SCR-025`, `SCR-027`).
/// Admits a write iff both epochs are non-negative and equal, `active_fence >= 0`,
/// and `presented_ticket == active_fence`. Strictly rejects stale, future, or cross-epoch writes.
pub fn check_ticket_fence(
  presented_ticket : Int64,
  active_fence : Int64,
  presented_epoch : Int64,
  active_epoch : Int64,
) -> Bool where {
  proof_ensure: res =>
    if active_epoch < 0L ||
      active_fence < 0L ||
      presented_epoch != active_epoch ||
      presented_ticket < active_fence ||
      presented_ticket > active_fence {
      !res
    } else {
      res && presented_ticket == active_fence && presented_epoch == active_epoch
    },
} {
  active_epoch >= 0L &&
  active_fence >= 0L &&
  presented_epoch == active_epoch &&
  presented_ticket == active_fence
}

///|
/// Stale-ticket permanent fencing lemma (`SCR-025`, `SCR-027`).
/// Once `advance_ticket_fence(old_fence)` succeeds with `new_fence`, every ticket `t <= old_fence`
/// is strictly less than `new_fence` and permanently rejected by `check_ticket_fence`.
pub fn stale_ticket_rejected_after_advance(
  old_fence : Int64,
  stale_ticket : Int64,
  epoch : Int64,
) -> Bool where {
  proof_require: old_fence >= 0L &&
    old_fence < 9223372036854775807L &&
    stale_ticket <= old_fence &&
    epoch >= 0L,
  proof_ensure: res => !res,
} {
  let (_, new_fence) = advance_ticket_fence(old_fence)
  check_ticket_fence(stale_ticket, new_fence, epoch, epoch)
}

///|
/// Multi-hop ticket-fence transitivity lemma (`SCR-025`, `SCR-027`).
/// Proves strict ordering is preserved across repeated handoffs (`t0 < t1 && t1 < t2 ==> t0 < t2`).
pub fn ticket_fence_chain_strict(
  t0 : Int64,
  t1 : Int64,
  t2 : Int64,
) -> Bool where {
  proof_require: 0L <= t0 && t0 < t1 && t1 < t2,
  proof_ensure: res => res && t0 < t2 && t0 != t2,
} {
  t0 < t2 && t0 != t2
}

///|
/// Ordered commit cursor advancement with ticket fencing (`SCR-025`, `SCR-028`, `SCR-031`).
/// Advances cursor by exactly `+1` without overflow iff cursor matches `expected_cursor`
/// and `presented_ticket == active_fence`; otherwise preserves `expected_cursor` unchanged.
pub fn admit_ordered_cursor_commit(
  expected_cursor : Int64,
  candidate_cursor : Int64,
  presented_ticket : Int64,
  active_fence : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (committed, next_cursor) =>
      if expected_cursor < 0L ||
        expected_cursor == 9223372036854775807L ||
        active_fence < 0L ||
        candidate_cursor != expected_cursor ||
        presented_ticket != active_fence {
        !committed && next_cursor == expected_cursor
      } else {
        committed &&
        next_cursor == expected_cursor + 1L &&
        next_cursor > expected_cursor
      }
  },
} {
  if expected_cursor < 0L ||
    expected_cursor == 9223372036854775807L ||
    active_fence < 0L ||
    candidate_cursor != expected_cursor ||
    presented_ticket != active_fence {
    (false, expected_cursor)
  } else {
    (true, expected_cursor + 1L)
  }
}
