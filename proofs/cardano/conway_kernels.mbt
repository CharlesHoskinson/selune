///|
/// Formal `moon prove` SMT verification bindings for Selune Stage 3 Cardano Conway Ledger
/// (`CLG-003`, `CLG-004`, `CLG-005`, `CLG-015`, `CLG-018`, `CLG-024`).
///
/// Zero-drift architecture: every function delegates directly to the canonical shipped
/// implementation in `hoskinson/selune_cardano_conway/kernels` (`libs/cardano_ledger/kernels/`),
/// which is also proved directly by `moon prove` under both default and `--machine-int` preludes.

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
  @ck.conway_checked_add_i64(a, b)
}

///|
/// Ada value conservation kernel (`CLG-003`).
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
  @ck.conway_value_conserved(
    in_sum, refund, withdraw, out_sum, fee, deposit, donation,
  )
}

///|
/// Phase-2 gated treasury donation accrual (`CLG-003`).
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
  @ck.donation_accrual_gated(is_phase2_valid, prev_donation, tx_donation)
}

///|
/// Deterministic Conway min-fee & tiered reference-script fee calculation (`CLG-004`).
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
  @ck.conway_min_fee_checked(
    base_a, per_byte_b, tx_size, script_fee, ref_script_fee,
  )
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
  @ck.conway_min_fee_monotone(
    base_a, per_byte_b, tx_size1, tx_size2, script_fee, ref_script_fee1, ref_script_fee2,
  )
}

///|
/// Overflow-free radix-2^32 widened multiplication of `x : UInt64` by `k < 2^32`.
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
  @ck.conway_mul_u64_u32_wide(x, k)
}

///|
/// Lexicographic `>=` comparison of two exact radix-2^32 widened products.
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
  @ck.conway_wide_ge(h1, l1, h2, l2)
}

///|
/// Collateral balance & percentage sufficiency kernel (`CLG-005`).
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
  @ck.conway_collateral_sufficient(col_in, col_ret, fee, col_pct)
}

///|
/// Exact bounded collateral sufficiency check over realistic Cardano Ada bounds.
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
  @ck.conway_collateral_sufficient_bounded(col_in, col_ret, fee, col_pct)
}

///|
/// Collateral Ada conservation kernel (`CLG-005`).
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
  @ck.collateral_conserves_ada(col_in, col_ret, prev_fees)
}

///|
/// Overflow-free rational ratification threshold check (`CLG-015`).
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
  @ck.conway_meets_threshold(yes, denom, thresh_num, thresh_den)
}

///|
/// Conway zero-threshold / zero-denominator ratification guard (`CLG-015`).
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
  @ck.conway_meets_threshold_zero_guard(yes, denom, thresh_num, thresh_den)
}

///|
/// Exact bounded rational threshold check and monotonicity in `yes` (`CLG-015`).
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
  @ck.conway_meets_threshold_monotone(
    yes1, yes2, denom, thresh_num, thresh_den,
  )
}

///|
/// Epoch deposit-obligation reconciliation & single-refund Ada conservation (`CLG-018`).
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
  @ck.conway_epoch_reconcile(
    prev_deposited, prev_treasury, prev_donation, refund_paid, unclaimed_deposit,
    new_obligations,
  )
}
