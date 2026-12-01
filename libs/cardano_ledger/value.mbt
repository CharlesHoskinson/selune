///|
/// Widened non-wrapping 128-bit unsigned arithmetic, multi-asset ledger values,
/// and exact rational threshold / collateral arithmetic for Cardano Conway (`CLG-003`, `CLG-004`, `CLG-005`, `CLG-015`).
///
/// Built directly on `libs/crypto_core` portable split-limb primitives
/// (`adc_u64`, `sbb_u64`, `mul_wide_u64`) with zero floating-point arithmetic.

///|
/// Exact unsigned 128-bit integer (`hi * 2^64 + lo`).
#derive(Eq, Debug)
pub(all) struct U128 {
  hi : UInt64
  lo : UInt64
}

///|
pub fn U128::zero() -> U128 {
  { hi: 0UL, lo: 0UL }
}

///|
pub fn U128::one() -> U128 {
  { hi: 0UL, lo: 1UL }
}

///|
pub fn U128::from_u64(v : UInt64) -> U128 {
  { hi: 0UL, lo: v }
}

///|
pub fn U128::from_nonneg_i64(v : Int64) -> U128? {
  if v < 0L {
    None
  } else {
    Some({ hi: 0UL, lo: v.reinterpret_as_uint64() })
  }
}

///|
pub fn U128::is_zero(self : U128) -> Bool {
  self.hi == 0UL && self.lo == 0UL
}

///|
pub fn U128::cmp(self : U128, other : U128) -> Int {
  if self.hi < other.hi {
    -1
  } else if self.hi > other.hi {
    1
  } else if self.lo < other.lo {
    -1
  } else if self.lo > other.lo {
    1
  } else {
    0
  }
}

///|
pub fn U128::ge(self : U128, other : U128) -> Bool {
  self.cmp(other) >= 0
}

///|
pub fn U128::le(self : U128, other : U128) -> Bool {
  self.cmp(other) <= 0
}

///|
pub fn U128::gt(self : U128, other : U128) -> Bool {
  self.cmp(other) > 0
}

///|
/// Exact checked 128-bit unsigned addition via `@ccore.adc_u64`.
/// Returns `None` on overflow past `2^128 - 1`.
pub fn U128::checked_add(self : U128, other : U128) -> U128? {
  let lo_res = @ccore.adc_u64(self.lo, other.lo, 0UL)
  let hi_res = @ccore.adc_u64(self.hi, other.hi, lo_res.carry)
  if hi_res.carry != 0UL {
    None
  } else {
    Some({ hi: hi_res.value, lo: lo_res.value })
  }
}

///|
/// Exact checked 128-bit unsigned subtraction via `@ccore.sbb_u64`.
/// Returns `None` on underflow (`self < other`).
pub fn U128::checked_sub(self : U128, other : U128) -> U128? {
  let lo_res = @ccore.sbb_u64(self.lo, other.lo, 0UL)
  let hi_res = @ccore.sbb_u64(self.hi, other.hi, lo_res.borrow)
  if hi_res.borrow != 0UL {
    None
  } else {
    Some({ hi: hi_res.value, lo: lo_res.value })
  }
}

///|
/// Exact 64x64 -> 128-bit widening multiplication via `@ccore.mul_wide_u64`.
pub fn U128::mul_u64(a : UInt64, b : UInt64) -> U128 {
  let w = @ccore.mul_wide_u64(a, b)
  { hi: w.hi, lo: w.lo }
}

///|
/// Checked conversion to non-negative `Int64` (`<= Int64::max_value`).
pub fn U128::to_nonneg_i64(self : U128) -> Int64? {
  if self.hi != 0UL || self.lo > 0x7FFF_FFFF_FFFF_FFFFUL {
    None
  } else {
    Some(self.lo.reinterpret_as_int64())
  }
}

///|
/// Exact `(a * b + den - 1) / den` ceiling division for non-negative `UInt64` fee calculations,
/// using binary long division on `U128` without overflow or floating point.
pub fn mul_div_ceil_u64(a : UInt64, b : UInt64, den : UInt64) -> UInt64? {
  if den == 0UL {
    return None
  }
  let prod = U128::mul_u64(a, b)
  let den_minus_1 = U128::from_u64(den - 1UL)
  let num = match prod.checked_add(den_minus_1) {
    Some(v) => v
    None => return None
  }
  // If num.hi >= den, quotient overflows UInt64.
  if num.hi >= den {
    return None
  }
  let mut rem_hi : UInt64 = 0UL
  let mut rem_lo : UInt64 = num.hi
  let mut quot : UInt64 = 0UL
  let mut bit = 63
  while bit >= 0 {
    // Shift (rem_hi, rem_lo) left by 1, bring in bit of num.lo
    let next_bit = (num.lo >> bit) & 1UL
    let carry_out = rem_lo >> 63
    rem_hi = (rem_hi << 1) | carry_out
    rem_lo = (rem_lo << 1) | next_bit
    if rem_hi > 0UL || rem_lo >= den {
      let sub_lo = @ccore.sbb_u64(rem_lo, den, 0UL)
      rem_lo = sub_lo.value
      rem_hi = rem_hi - sub_lo.borrow
      quot = quot | (1UL << bit)
    }
    bit -= 1
  }
  Some(quot)
}

///|
/// Exact signed 128-bit magnitude value for overflow-free multi-asset accounting.
#derive(Eq, Debug)
pub(all) struct WideSigned {
  neg : Bool
  mag : U128
}

///|
pub fn WideSigned::zero() -> WideSigned {
  { neg: false, mag: U128::zero() }
}

///|
pub fn WideSigned::from_i64(v : Int64) -> WideSigned {
  if v >= 0L {
    { neg: false, mag: U128::from_u64(v.reinterpret_as_uint64()) }
  } else if v == -9223372036854775808L {
    { neg: true, mag: U128::from_u64(0x8000_0000_0000_0000UL) }
  } else {
    { neg: true, mag: U128::from_u64((-v).reinterpret_as_uint64()) }
  }
}

///|
pub fn WideSigned::negate(self : WideSigned) -> WideSigned {
  if self.mag.is_zero() {
    WideSigned::zero()
  } else {
    { neg: !self.neg, mag: self.mag }
  }
}

///|
pub fn WideSigned::checked_add(
  self : WideSigned,
  other : WideSigned,
) -> WideSigned? {
  if self.neg == other.neg {
    match self.mag.checked_add(other.mag) {
      Some(m) =>
        if m.is_zero() {
          Some(WideSigned::zero())
        } else {
          Some({ neg: self.neg, mag: m })
        }
      None => None
    }
  } else {
    let c = self.mag.cmp(other.mag)
    if c == 0 {
      Some(WideSigned::zero())
    } else if c > 0 {
      match self.mag.checked_sub(other.mag) {
        Some(m) => Some({ neg: self.neg, mag: m })
        None => None
      }
    } else {
      match other.mag.checked_sub(self.mag) {
        Some(m) => Some({ neg: other.neg, mag: m })
        None => None
      }
    }
  }
}

///|
pub fn WideSigned::is_zero(self : WideSigned) -> Bool {
  self.mag.is_zero()
}

///|
/// Checked non-negative `Int64` addition directly invoking the formally proved
/// `@ck.conway_checked_add_i64` kernel (`CLG-003`, `CLG-024`).
pub fn checked_add_coin(a : Int64, b : Int64) -> Int64? {
  let (ok, sum) = @ck.conway_checked_add_i64(a, b)
  if ok {
    Some(sum)
  } else {
    None
  }
}

///|
/// Checked non-negative `Int64` subtraction (`a >= b >= 0`).
pub fn checked_sub_coin(a : Int64, b : Int64) -> Int64? {
  if a < 0L || b < 0L || a < b {
    None
  } else {
    Some(a - b)
  }
}

///|
/// Exact non-negative rational `num / den` (`den > 0`).
#derive(Eq, Debug)
pub(all) struct Rational {
  num : UInt64
  den : UInt64
}

///|
pub fn Rational::of(num : UInt64, den : UInt64) -> Rational? {
  if den == 0UL {
    None
  } else {
    Some({ num, den })
  }
}

///|
pub fn Rational::zero() -> Rational {
  { num: 0UL, den: 1UL }
}

///|
/// Exact Conway `RATIFY` threshold check (`Ratify.hs:132,177,235`, `CLG-015`):
/// - `None` (absent threshold, e.g. disallowed body or no-confidence) => `false`
/// - `threshold.den == 0` => `false`
/// - `threshold.num == 0` => `true` (explicit zero-threshold short-circuit per `RatifySpec.hs`)
/// - `denom == 0` with `threshold.num > 0` => `false` (strict zero-denominator guard)
/// - otherwise exact widened `yes * threshold.den >= denom * threshold.num` via `U128::mul_u64`.
pub fn meets_rational_threshold(
  yes : UInt64,
  denom : UInt64,
  threshold : Rational?,
) -> Bool {
  match threshold {
    None => false
    Some(r) =>
      if r.num < 4294967296UL &&
        r.den < 4294967296UL &&
        yes <= denom &&
        r.num <= r.den {
        @ck.conway_meets_threshold_zero_guard(yes, denom, r.num, r.den)
      } else {
        if r.den == 0UL {
          return false
        }
        if r.num == 0UL {
          return true
        }
        if denom == 0UL {
          return false
        }
        let lhs = U128::mul_u64(yes, r.den)
        let rhs = U128::mul_u64(denom, r.num)
        lhs.ge(rhs)
      }
  }
}

///|
/// Exact Conway collateral percentage check (`CLG-005`, `CLG-024`):
/// delegates directly to the formally proved `@ck.conway_collateral_sufficient` kernel
/// for all `collateral_pct < 2^32`, with `U128::mul_u64` fallback above `2^32`.
pub fn collateral_meets_percentage(
  net_collateral : UInt64,
  fee : UInt64,
  collateral_pct : UInt64,
) -> Bool {
  if collateral_pct < 4294967296UL {
    @ck.conway_collateral_sufficient(net_collateral, 0UL, fee, collateral_pct)
  } else {
    let lhs = U128::mul_u64(net_collateral, 100UL)
    let rhs = U128::mul_u64(fee, collateral_pct)
    lhs.ge(rhs)
  }
}

///|
/// Canonical asset identifier `(policy_id, asset_name)`.
#derive(Eq, Debug)
pub(all) struct AssetKey {
  policy_id : String
  asset_name : String
}

///|
pub fn AssetKey::cmp(self : AssetKey, other : AssetKey) -> Int {
  let c1 = compare_str_lex(self.policy_id, other.policy_id)
  if c1 != 0 {
    c1
  } else {
    compare_str_lex(self.asset_name, other.asset_name)
  }
}

///|
/// Deterministic code-unit lexicographic string comparison (identical across all 4 targets).
pub fn compare_str_lex(a : String, b : String) -> Int {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i = 0; i < n; i = i + 1 {
    let ca = a.code_unit_at(i)
    let cb = b.code_unit_at(i)
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
/// Canonical sorted multi-asset bundle (`entries` sorted strictly ascending by `AssetKey`,
/// zero quantities normalized away).
#derive(Eq, Debug)
pub(all) struct MultiAsset {
  entries : Array[(AssetKey, Int64)]
}

///|
pub fn MultiAsset::empty() -> MultiAsset {
  { entries: [] }
}

///|
pub fn MultiAsset::is_empty(self : MultiAsset) -> Bool {
  self.entries.length() == 0
}

///|
/// Build a canonical `MultiAsset`, summing duplicate keys via checked `Int64` and stripping zeros.
pub fn MultiAsset::from_entries(
  raw : Array[(AssetKey, Int64)],
) -> MultiAsset? {
  let acc : Array[(AssetKey, WideSigned)] = []
  for i = 0; i < raw.length(); i = i + 1 {
    let (k, qty) = raw[i]
    if qty == 0L {
      continue
    }
    let mut found = false
    for j = 0; j < acc.length(); j = j + 1 {
      if acc[j].0 == k {
        match acc[j].1.checked_add(WideSigned::from_i64(qty)) {
          Some(sum) => acc[j] = (k, sum)
          None => return None
        }
        found = true
        break
      }
    }
    if !found {
      acc.push((k, WideSigned::from_i64(qty)))
    }
  }
  // Filter zeros and convert back to checked Int64
  let out : Array[(AssetKey, Int64)] = []
  for i = 0; i < acc.length(); i = i + 1 {
    let (k, ws) = acc[i]
    if ws.is_zero() {
      continue
    }
    if ws.neg {
      if ws.mag.hi != 0UL || ws.mag.lo > 0x8000_0000_0000_0000UL {
        return None
      }
      if ws.mag.lo == 0x8000_0000_0000_0000UL {
        out.push((k, -9223372036854775808L))
      } else {
        out.push((k, -ws.mag.lo.reinterpret_as_int64()))
      }
    } else {
      match ws.mag.to_nonneg_i64() {
        Some(v) => out.push((k, v))
        None => return None
      }
    }
  }
  // Canonical insertion sort by AssetKey
  for i = 1; i < out.length(); i = i + 1 {
    let cur = out[i]
    let mut j = i - 1
    while j >= 0 && out[j].0.cmp(cur.0) > 0 {
      out[j + 1] = out[j]
      j -= 1
    }
    out[j + 1] = cur
  }
  Some({ entries: out })
}

///|
pub fn MultiAsset::is_all_positive(self : MultiAsset) -> Bool {
  for i = 0; i < self.entries.length(); i = i + 1 {
    if self.entries[i].1 <= 0L {
      return false
    }
  }
  true
}

///|
/// Widened exact multi-asset map accumulator (`AssetKey -> WideSigned`) used for
/// overflow-free UTxO & collateral native-token conservation.
pub(all) struct WideMultiAsset {
  entries : Array[(AssetKey, WideSigned)]
}

///|
pub fn WideMultiAsset::empty() -> WideMultiAsset {
  { entries: [] }
}

///|
pub fn WideMultiAsset::add_asset(
  self : WideMultiAsset,
  key : AssetKey,
  delta : WideSigned,
) -> Bool {
  if delta.is_zero() {
    return true
  }
  for i = 0; i < self.entries.length(); i = i + 1 {
    if self.entries[i].0 == key {
      match self.entries[i].1.checked_add(delta) {
        Some(s) => {
          self.entries[i] = (key, s)
          return true
        }
        None => return false
      }
    }
  }
  self.entries.push((key, delta))
  true
}

///|
pub fn WideMultiAsset::add_multi_asset(
  self : WideMultiAsset,
  ma : MultiAsset,
  negate : Bool,
) -> Bool {
  for i = 0; i < ma.entries.length(); i = i + 1 {
    let (k, q) = ma.entries[i]
    let ws = if negate {
      WideSigned::from_i64(q).negate()
    } else {
      WideSigned::from_i64(q)
    }
    if !self.add_asset(k, ws) {
      return false
    }
  }
  true
}

///|
/// Check whether every accumulated multi-asset key sums to exact zero.
pub fn WideMultiAsset::is_all_zero(self : WideMultiAsset) -> Bool {
  for i = 0; i < self.entries.length(); i = i + 1 {
    if !self.entries[i].1.is_zero() {
      return false
    }
  }
  true
}

///|
/// Ledger `Value`: lovelace `coin` (non-negative in UTxOs) plus canonical `MultiAsset`.
#derive(Eq, Debug)
pub(all) struct Value {
  coin : Int64
  assets : MultiAsset
}

///|
pub fn Value::ada(lovelace : Int64) -> Value {
  { coin: lovelace, assets: MultiAsset::empty() }
}

///|
pub fn Value::with_assets(
  lovelace : Int64,
  assets : MultiAsset,
) -> Value {
  { coin: lovelace, assets }
}

///|
pub fn Value::is_ada_only(self : Value) -> Bool {
  self.assets.is_empty()
}
