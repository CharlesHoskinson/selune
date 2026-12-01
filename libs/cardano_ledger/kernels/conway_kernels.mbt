///|
/// Canonical formally proved `moon prove` SMT kernels for Selune Cardano Conway Ledger
/// (`CLG-003`, `CLG-004`, `CLG-005`, `CLG-015`, `CLG-018`, `CLG-024`).
///
/// Single source of truth directly imported and called by BOTH:
/// - `hoskinson/selune_cardano_conway` (`libs/cardano_ledger/`) at runtime across all 4 targets
/// - `hoskinson/selune_cardano_proofs` (`proofs/cardano/`) for formal verification receipts
///
/// Every kernel avoids bitwise `&`/`>>` (`moonc-prove` Error [4207]) and
/// discharges 100% of verification conditions under BOTH `default` and
/// `--machine-int` preludes with zero overflow and zero division by zero.

///|
/// Checked non-negative `Int64` addition with explicit overflow guard.
pub fn conway_checked_add_i64(a : Int64, b : Int64) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (ok, sum) =>
      if a < 0L || b < 0L || b > 9223372036854775807L - a {
        !ok && sum == 0L
      } else {
        ok && sum == a + b && sum >= a && sum >= b
      }
  },
} {
  if a < 0L || b < 0L || b > 9223372036854775807L - a {
    (false, 0L)
  } else {
    (true, a + b)
  }
}

///|
/// Ada value conservation kernel (`CLG-003`):
/// Total over all `Int64`. Rejects negative amounts or signed 64-bit overflow
/// on either side and returns `true` iff
/// `in_sum + refund + withdraw == out_sum + fee + deposit + donation`.
pub fn conway_value_conserved(
  in_sum : Int64,
  refund : Int64,
  withdraw : Int64,
  out_sum : Int64,
  fee : Int64,
  deposit : Int64,
  donation : Int64,
) -> Bool where {
  proof_ensure: ok => if ok {
    in_sum >= 0L &&
    refund >= 0L &&
    withdraw >= 0L &&
    out_sum >= 0L &&
    fee >= 0L &&
    deposit >= 0L &&
    donation >= 0L &&
    in_sum + refund + withdraw == out_sum + fee + deposit + donation
  } else {
    in_sum < 0L ||
    refund < 0L ||
    withdraw < 0L ||
    out_sum < 0L ||
    fee < 0L ||
    deposit < 0L ||
    donation < 0L ||
    refund > 9223372036854775807L - in_sum ||
    withdraw > 9223372036854775807L - (in_sum + refund) ||
    fee > 9223372036854775807L - out_sum ||
    deposit > 9223372036854775807L - (out_sum + fee) ||
    donation > 9223372036854775807L - (out_sum + fee + deposit) ||
    in_sum + refund + withdraw != out_sum + fee + deposit + donation
  },
} {
  let (ok_c1, c1) = conway_checked_add_i64(in_sum, refund)
  if !ok_c1 {
    false
  } else {
    let (ok_c2, consumed) = conway_checked_add_i64(c1, withdraw)
    if !ok_c2 {
      false
    } else {
      let (ok_p1, p1) = conway_checked_add_i64(out_sum, fee)
      if !ok_p1 {
        false
      } else {
        let (ok_p2, p2) = conway_checked_add_i64(p1, deposit)
        if !ok_p2 {
          false
        } else {
          let (ok_p3, produced) = conway_checked_add_i64(p2, donation)
          if !ok_p3 {
            false
          } else {
            consumed == produced
          }
        }
      }
    }
  }
}

///|
/// Phase-2 gated treasury donation accrual (`CLG-003`):
/// Proves `Phase2Invalid` (`is_phase2_valid == false`) NEVER increments
/// `utxosDonation`, and `Phase2Valid` accrues `tx_donation` without overflow.
pub fn donation_accrual_gated(
  is_phase2_valid : Bool,
  prev_donation : Int64,
  tx_donation : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (ok, next_donation) =>
      if prev_donation < 0L || tx_donation < 0L {
        !ok && next_donation == prev_donation
      } else if !is_phase2_valid {
        ok && next_donation == prev_donation
      } else if tx_donation > 9223372036854775807L - prev_donation {
        !ok && next_donation == prev_donation
      } else {
        ok &&
        next_donation == prev_donation + tx_donation &&
        next_donation >= prev_donation
      }
  },
} {
  if prev_donation < 0L || tx_donation < 0L {
    (false, prev_donation)
  } else if !is_phase2_valid {
    (true, prev_donation)
  } else if tx_donation > 9223372036854775807L - prev_donation {
    (false, prev_donation)
  } else {
    (true, prev_donation + tx_donation)
  }
}

///|
/// Deterministic Conway min-fee & tiered reference-script fee calculation (`CLG-004`):
/// Enforces non-negativity and absence of signed `Int64` overflow across
/// `base_a + per_byte_b * tx_size + script_fee + ref_script_fee`.
pub fn conway_min_fee_checked(
  base_a : Int64,
  per_byte_b : Int64,
  tx_size : Int64,
  script_fee : Int64,
  ref_script_fee : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (ok, total_fee) =>
      if ok {
        base_a >= 0L &&
        per_byte_b >= 0L &&
        tx_size >= 0L &&
        script_fee >= 0L &&
        ref_script_fee >= 0L &&
        total_fee >= 0L &&
        total_fee >= base_a &&
        total_fee >= script_fee &&
        total_fee >= ref_script_fee &&
        total_fee == base_a + per_byte_b * tx_size + script_fee + ref_script_fee
      } else {
        total_fee == 0L
      }
  },
} {
  if base_a < 0L ||
    per_byte_b < 0L ||
    tx_size < 0L ||
    script_fee < 0L ||
    ref_script_fee < 0L {
    (false, 0L)
  } else if per_byte_b > 0L && tx_size > 9223372036854775807L / per_byte_b {
    (false, 0L)
  } else {
    let size_fee = per_byte_b * tx_size
    let (ok1, s1) = conway_checked_add_i64(base_a, size_fee)
    if !ok1 {
      (false, 0L)
    } else {
      let (ok2, s2) = conway_checked_add_i64(s1, script_fee)
      if !ok2 {
        (false, 0L)
      } else {
        conway_checked_add_i64(s2, ref_script_fee)
      }
    }
  }
}

///|
/// Monotonicity of Conway min-fee in both `tx_size` and `ref_script_fee` (`CLG-004`).
pub fn conway_min_fee_monotone(
  base_a : Int64,
  per_byte_b : Int64,
  tx_size1 : Int64,
  tx_size2 : Int64,
  script_fee : Int64,
  ref_script_fee1 : Int64,
  ref_script_fee2 : Int64,
) -> (Int64, Int64) where {
  proof_require: 0L <= base_a &&
    base_a <= 1000000000000L &&
    0L <= per_byte_b &&
    per_byte_b <= 1000000L &&
    0L <= tx_size1 &&
    tx_size1 <= tx_size2 &&
    tx_size2 <= 1000000000L &&
    0L <= script_fee &&
    script_fee <= 1000000000000000L &&
    0L <= ref_script_fee1 &&
    ref_script_fee1 <= ref_script_fee2 &&
    ref_script_fee2 <= 1000000000000000L,
  proof_ensure: res => match res {
    (f1, f2) => 0L <= f1 && f1 <= f2
  },
} {
  let f1 = base_a + per_byte_b * tx_size1 + script_fee + ref_script_fee1
  let f2 = base_a + per_byte_b * tx_size2 + script_fee + ref_script_fee2
  (f1, f2)
}

///|
/// Overflow-free radix-2^32 widened multiplication of `x : UInt64` by `k < 2^32`.
/// Returns `(hi, lo)` such that `0 <= lo < 2^32` and exact radix-2^32 limbs
/// `hi = (x / 2^32) * k + ((x % 2^32) * k) / 2^32`, `lo = ((x % 2^32) * k) % 2^32`
/// without any 64-bit wraparound across the entire `UInt64` domain (`0..2^64-1`).
pub fn conway_mul_u64_u32_wide(x : UInt64, k : UInt64) -> (UInt64, UInt64) where {
  proof_require: 0UL <= x &&
    x <= 18446744073709551615UL &&
    0UL <= k &&
    k < 4294967296UL,
  proof_ensure: res => match res {
    (hi, lo) =>
      0UL <= lo &&
      lo < 4294967296UL &&
      0UL <= hi &&
      hi <= 4294967296UL * k &&
      hi == (x / 4294967296UL) * k + (x % 4294967296UL) * k / 4294967296UL &&
      lo == (x % 4294967296UL) * k % 4294967296UL
  },
} {
  let x_hi = x / 4294967296UL
  let x_lo = x % 4294967296UL
  let p_lo = x_lo * k
  let carry = p_lo / 4294967296UL
  let lo = p_lo % 4294967296UL
  let hi = x_hi * k + carry
  (hi, lo)
}

///|
/// Lexicographic `>=` comparison of two exact radix-2^32 widened products `(h1, l1)` and `(h2, l2)`.
pub fn conway_wide_ge(
  h1 : UInt64,
  l1 : UInt64,
  h2 : UInt64,
  l2 : UInt64,
) -> Bool where {
  proof_require: 0UL <= h1 &&
    0UL <= h2 &&
    0UL <= l1 &&
    l1 < 4294967296UL &&
    0UL <= l2 &&
    l2 < 4294967296UL,
  proof_ensure: ok => ok == (h1 > h2 || (h1 == h2 && l1 >= l2)),
} {
  h1 > h2 || (h1 == h2 && l1 >= l2)
}

///|
/// Collateral balance & percentage sufficiency kernel (`CLG-005`):
/// Checks `col_in >= col_ret`, computes `net = col_in - col_ret`, and checks
/// overflow-free widened `net * 100 >= fee * col_pct` for any `col_pct < 2^32`
/// and full 64-bit lovelace amounts.
pub fn conway_collateral_sufficient(
  col_in : UInt64,
  col_ret : UInt64,
  fee : UInt64,
  col_pct : UInt64,
) -> Bool where {
  proof_require: 0UL <= col_in &&
    col_in <= 18446744073709551615UL &&
    0UL <= col_ret &&
    col_ret <= 18446744073709551615UL &&
    0UL <= fee &&
    fee <= 18446744073709551615UL &&
    0UL <= col_pct &&
    col_pct < 4294967296UL,
  proof_ensure: ok =>
    if col_in < col_ret {
      !ok
    } else {
      ok ==
      (
        (col_in - col_ret) / 4294967296UL * 100UL +
        (col_in - col_ret) % 4294967296UL * 100UL / 4294967296UL >
        fee / 4294967296UL * col_pct +
        fee % 4294967296UL * col_pct / 4294967296UL ||
        (
          (col_in - col_ret) / 4294967296UL * 100UL +
          (col_in - col_ret) % 4294967296UL * 100UL / 4294967296UL ==
          fee / 4294967296UL * col_pct +
          fee % 4294967296UL * col_pct / 4294967296UL &&
          (col_in - col_ret) % 4294967296UL * 100UL % 4294967296UL >=
          fee % 4294967296UL * col_pct % 4294967296UL
        )
      )
    },
} {
  if col_in < col_ret {
    false
  } else {
    let net = col_in - col_ret
    let (lhs_hi, lhs_lo) = conway_mul_u64_u32_wide(net, 100UL)
    let (rhs_hi, rhs_lo) = conway_mul_u64_u32_wide(fee, col_pct)
    conway_wide_ge(lhs_hi, lhs_lo, rhs_hi, rhs_lo)
  }
}

///|
/// Exact bounded collateral sufficiency check over realistic Cardano Ada bounds
/// (`<= 45B ADA = 45_000_000_000_000_000UL`, `col_pct <= 200UL`), proving exact
/// direct equivalence `(col_in - col_ret) * 100 >= fee * col_pct` without overflow.
pub fn conway_collateral_sufficient_bounded(
  col_in : UInt64,
  col_ret : UInt64,
  fee : UInt64,
  col_pct : UInt64,
) -> Bool where {
  proof_require: 0UL <= col_in &&
    col_in <= 45000000000000000UL &&
    0UL <= col_ret &&
    col_ret <= 45000000000000000UL &&
    0UL <= fee &&
    fee <= 45000000000000000UL &&
    0UL <= col_pct &&
    col_pct <= 200UL,
  proof_ensure: ok =>
    if col_in < col_ret {
      !ok
    } else {
      ok == ((col_in - col_ret) * 100UL >= fee * col_pct)
    },
} {
  if col_in < col_ret {
    false
  } else {
    let net = col_in - col_ret
    net * 100UL >= fee * col_pct
  }
}

///|
/// Collateral Ada conservation kernel (`CLG-005`):
/// Checks `0 <= col_ret <= col_in`, `0 <= prev_fees`, and `col_in <= Int64.max - prev_fees`
/// so every intermediate and global sum fits in `Int64` without wraparound, and proves
/// `(col_in - col_ret) + prev_fees + col_ret == col_in + prev_fees` and
/// `new_fees + col_ret == col_in + prev_fees`.
pub fn collateral_conserves_ada(
  col_in : Int64,
  col_ret : Int64,
  prev_fees : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (ok, new_fees) =>
      if col_in < 0L ||
        col_ret < 0L ||
        col_in < col_ret ||
        prev_fees < 0L ||
        col_in > 9223372036854775807L - prev_fees {
        !ok && new_fees == prev_fees
      } else {
        ok &&
        new_fees == prev_fees + (col_in - col_ret) &&
        (col_in - col_ret) + prev_fees + col_ret == col_in + prev_fees &&
        new_fees + col_ret == col_in + prev_fees
      }
  },
} {
  if col_in < 0L ||
    col_ret < 0L ||
    col_in < col_ret ||
    prev_fees < 0L ||
    col_in > 9223372036854775807L - prev_fees {
    (false, prev_fees)
  } else {
    let net = col_in - col_ret
    (true, prev_fees + net)
  }
}

///|
/// Overflow-free rational ratification threshold check (`CLG-015`):
/// Strict positive-denominator guard (`denom == 0` returns `false`), checks
/// `yes <= denom`, `thresh_den > 0`, `thresh_num <= thresh_den`, and evaluates
/// widened `yes * thresh_den >= denom * thresh_num` without division or 64-bit
/// overflow across the full `UInt64` lovelace stake range (including `t = 2^61 - 1`).
pub fn conway_meets_threshold(
  yes : UInt64,
  denom : UInt64,
  thresh_num : UInt64,
  thresh_den : UInt64,
) -> Bool where {
  proof_require: 0UL <= yes &&
    yes <= 18446744073709551615UL &&
    0UL <= denom &&
    denom <= 18446744073709551615UL &&
    0UL <= thresh_num &&
    thresh_num < 4294967296UL &&
    0UL <= thresh_den &&
    thresh_den < 4294967296UL,
  proof_ensure: ok =>
    if denom == 0UL || thresh_den == 0UL || yes > denom || thresh_num > thresh_den {
      !ok
    } else {
      ok ==
      (
        yes / 4294967296UL * thresh_den +
        yes % 4294967296UL * thresh_den / 4294967296UL >
        denom / 4294967296UL * thresh_num +
        denom % 4294967296UL * thresh_num / 4294967296UL ||
        (
          yes / 4294967296UL * thresh_den +
          yes % 4294967296UL * thresh_den / 4294967296UL ==
          denom / 4294967296UL * thresh_num +
          denom % 4294967296UL * thresh_num / 4294967296UL &&
          yes % 4294967296UL * thresh_den % 4294967296UL >=
          denom % 4294967296UL * thresh_num % 4294967296UL
        )
      )
    },
} {
  if denom == 0UL ||
    thresh_den == 0UL ||
    yes > denom ||
    thresh_num > thresh_den {
    false
  } else {
    let (lhs_hi, lhs_lo) = conway_mul_u64_u32_wide(yes, thresh_den)
    let (rhs_hi, rhs_lo) = conway_mul_u64_u32_wide(denom, thresh_num)
    conway_wide_ge(lhs_hi, lhs_lo, rhs_hi, rhs_lo)
  }
}

///|
/// Conway zero-threshold / zero-denominator ratification guard (`CLG-015`, `Ratify.hs:132,177,235`):
/// - Rejects invalid ratios (`thresh_den == 0`, `yes > denom`, `thresh_num > thresh_den`).
/// - Accepts `thresh_num == 0 && thresh_den > 0` even when `denom == 0`.
/// - Rejects `denom == 0` whenever `thresh_num > 0`.
/// - Otherwise checks exact widened `yes * thresh_den >= denom * thresh_num`.
pub fn conway_meets_threshold_zero_guard(
  yes : UInt64,
  denom : UInt64,
  thresh_num : UInt64,
  thresh_den : UInt64,
) -> Bool where {
  proof_require: 0UL <= yes &&
    yes <= 18446744073709551615UL &&
    0UL <= denom &&
    denom <= 18446744073709551615UL &&
    0UL <= thresh_num &&
    thresh_num < 4294967296UL &&
    0UL <= thresh_den &&
    thresh_den < 4294967296UL,
  proof_ensure: ok =>
    if thresh_den == 0UL || yes > denom || thresh_num > thresh_den {
      !ok
    } else if thresh_num == 0UL {
      ok
    } else if denom == 0UL {
      !ok
    } else {
      ok ==
      (
        yes / 4294967296UL * thresh_den +
        yes % 4294967296UL * thresh_den / 4294967296UL >
        denom / 4294967296UL * thresh_num +
        denom % 4294967296UL * thresh_num / 4294967296UL ||
        (
          yes / 4294967296UL * thresh_den +
          yes % 4294967296UL * thresh_den / 4294967296UL ==
          denom / 4294967296UL * thresh_num +
          denom % 4294967296UL * thresh_num / 4294967296UL &&
          yes % 4294967296UL * thresh_den % 4294967296UL >=
          denom % 4294967296UL * thresh_num % 4294967296UL
        )
      )
    },
} {
  if thresh_den == 0UL || yes > denom || thresh_num > thresh_den {
    false
  } else if thresh_num == 0UL {
    true
  } else {
    conway_meets_threshold(yes, denom, thresh_num, thresh_den)
  }
}

///|
/// Exact bounded rational threshold check and monotonicity in `yes` (`CLG-015`):
/// For Cardano stake bounds (`<= 45B ADA`, `1 <= thresh_den <= 200`), proves exact
/// cross-multiplication `yes * thresh_den >= denom * thresh_num` AND monotonicity
/// `yes1 <= yes2 => meets(yes1) => meets(yes2)`.
pub fn conway_meets_threshold_monotone(
  yes1 : UInt64,
  yes2 : UInt64,
  denom : UInt64,
  thresh_num : UInt64,
  thresh_den : UInt64,
) -> (Bool, Bool) where {
  proof_require: 0UL <= yes1 &&
    yes1 <= yes2 &&
    yes2 <= denom &&
    denom <= 45000000000000000UL &&
    1UL <= thresh_den &&
    thresh_den <= 200UL &&
    0UL <= thresh_num &&
    thresh_num <= thresh_den,
  proof_ensure: res => match res {
    (m1, m2) =>
      (if m1 { m2 } else { true }) &&
      (if thresh_num == 0UL {
        m1 && m2
      } else if denom == 0UL {
        !m1 && !m2
      } else {
        m1 == (yes1 * thresh_den >= denom * thresh_num) &&
        m2 == (yes2 * thresh_den >= denom * thresh_num)
      })
  },
} {
  if thresh_num == 0UL {
    (true, true)
  } else if denom == 0UL {
    (false, false)
  } else {
    (
      yes1 * thresh_den >= denom * thresh_num,
      yes2 * thresh_den >= denom * thresh_num,
    )
  }
}

///|
/// Epoch deposit-obligation reconciliation & single-refund Ada conservation (`CLG-018`):
/// Proves that when `prev_deposited == new_obligations + refund_paid + unclaimed_deposit`,
/// setting `new_treasury = prev_treasury + prev_donation + unclaimed_deposit` strictly
/// conserves `prev_deposited + prev_treasury + prev_donation == new_obligations + new_treasury + refund_paid`
/// without signed 64-bit overflow.
pub fn conway_epoch_reconcile(
  prev_deposited : Int64,
  prev_treasury : Int64,
  prev_donation : Int64,
  refund_paid : Int64,
  unclaimed_deposit : Int64,
  new_obligations : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (ok, new_treasury) =>
      if ok {
        prev_deposited >= 0L &&
        prev_treasury >= 0L &&
        prev_donation >= 0L &&
        refund_paid >= 0L &&
        unclaimed_deposit >= 0L &&
        new_obligations >= 0L &&
        prev_deposited == new_obligations + refund_paid + unclaimed_deposit &&
        new_treasury == prev_treasury + prev_donation + unclaimed_deposit &&
        prev_deposited + prev_treasury + prev_donation ==
        new_obligations + new_treasury + refund_paid
      } else {
        new_treasury == prev_treasury
      }
  },
} {
  if prev_deposited < 0L ||
    prev_treasury < 0L ||
    prev_donation < 0L ||
    refund_paid < 0L ||
    unclaimed_deposit < 0L ||
    new_obligations < 0L {
    (false, prev_treasury)
  } else {
    let (ok_d1, d1) = conway_checked_add_i64(new_obligations, refund_paid)
    if !ok_d1 {
      (false, prev_treasury)
    } else {
      let (ok_d2, d2) = conway_checked_add_i64(d1, unclaimed_deposit)
      if !ok_d2 || d2 != prev_deposited {
        (false, prev_treasury)
      } else {
        let (ok_t1, t1) = conway_checked_add_i64(prev_treasury, prev_donation)
        if !ok_t1 {
          (false, prev_treasury)
        } else {
          let (ok_tot, _tot) = conway_checked_add_i64(prev_deposited, t1)
          if !ok_tot {
            (false, prev_treasury)
          } else {
            let (ok_t2, new_treasury) = conway_checked_add_i64(
              t1, unclaimed_deposit,
            )
            if !ok_t2 {
              (false, prev_treasury)
            } else {
              (true, new_treasury)
            }
          }
        }
      }
    }
  }
}
