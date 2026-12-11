///|
/// Exact `BigInt`-backed rational arithmetic, Euclidean floor phase, checked
/// calls into `v5_parallax_proofs` verified kernels, scroll/zoom transforms,
/// and cyclic distance parity (`SWBP-002`–`SWBP-005`, `SWBP-011`–`SWBP-017`,
/// `SWBP-022`–`SWBP-026`, `SWBP-043`).

///|
let bi_zero : BigInt = BigInt::from_int(0)

///|
let bi_one : BigInt = BigInt::from_int(1)

///|
let bi_two : BigInt = BigInt::from_int(2)

///|
let bi_ten : BigInt = BigInt::from_int(10)

///|
let bi_proof_max : BigInt = BigInt::from_int(1073741823)

///|
let bi_proof_min : BigInt = BigInt::from_int(-1073741823)

///|
let bi_win_max : BigInt = BigInt::from_int(536870911)

///|
let bi_win_min : BigInt = BigInt::from_int(-536870911)

///|
let bi_i64_max : BigInt = BigInt::from_int64(9223372036854775807L)

///|
let bi_i64_min : BigInt = BigInt::from_int64(-9223372036854775807L)

///|
fn bigint_abs(x : BigInt) -> BigInt {
  if x < bi_zero {
    -x
  } else {
    x
  }
}

///|
fn bigint_gcd(a : BigInt, b : BigInt) -> BigInt {
  let mut x = bigint_abs(a)
  let mut y = bigint_abs(b)
  while y != bi_zero {
    let r = x % y
    x = y
    y = r
  }
  if x == bi_zero {
    bi_one
  } else {
    x
  }
}

///|
fn bigint_pow10(exp : Int) -> BigInt {
  let mut acc = bi_one
  let mut base = bi_ten
  let mut e = exp
  while e > 0 {
    if e % 2 == 1 {
      acc = acc * base
    }
    base = base * base
    e = e / 2
  }
  acc
}

///|
fn rational_normalize(num : BigInt, den : BigInt) -> Result[Rational, ParallaxError] {
  if den == bi_zero {
    return Err(InvalidRational(reason="zero denominator"))
  }
  if num == bi_zero {
    return Ok({ num: bi_zero, den: bi_one })
  }
  let (n, d) = if den < bi_zero { (-num, -den) } else { (num, den) }
  let g = bigint_gcd(n, d)
  Ok({ num: n / g, den: d / g })
}

///|
pub fn Rational::zero() -> Rational {
  { num: bi_zero, den: bi_one }
}

///|
pub fn Rational::one() -> Rational {
  { num: bi_one, den: bi_one }
}

///|
pub fn Rational::from_int(v : Int) -> Rational {
  { num: BigInt::from_int(v), den: bi_one }
}

///|
pub fn Rational::from_int64(v : Int64) -> Rational {
  { num: BigInt::from_int64(v), den: bi_one }
}

///|
pub fn Rational::from_bigint(v : BigInt) -> Rational {
  { num: v, den: bi_one }
}

///|
pub fn Rational::new(num : BigInt, den : BigInt) -> Result[Rational, ParallaxError] {
  rational_normalize(num, den)
}

///|
/// Parses an exact decimal string (optional sign, fractional part, and `e`/`E`
/// exponent) into a reduced `Rational` without floating-point rounding drift.
pub fn Rational::from_decimal_string(
  s : String,
) -> Result[Rational, ParallaxError] {
  let chars = s.to_array()
  let n = chars.length()
  if n == 0 {
    return Err(InvalidRational(reason="empty decimal string"))
  }
  let mut idx = 0
  let mut neg = false
  if chars[idx] == '-' {
    neg = true
    idx += 1
  } else if chars[idx] == '+' {
    idx += 1
  }
  let mut mantissa = bi_zero
  let mut digits = 0
  let mut seen_dot = false
  let mut frac_digits = 0
  let mut exp_sign = 1
  let mut exp_val = 0
  let mut in_exp = false
  let mut exp_digits = 0
  while idx < n {
    let ch = chars[idx]
    if !in_exp {
      if ch >= '0' && ch <= '9' {
        let d = ch.to_int() - '0'.to_int()
        mantissa = mantissa * bi_ten + BigInt::from_int(d)
        digits += 1
        if seen_dot {
          frac_digits += 1
        }
      } else if ch == '.' && !seen_dot {
        seen_dot = true
      } else if ch == 'e' || ch == 'E' {
        in_exp = true
        if idx + 1 < n && (chars[idx + 1] == '+' || chars[idx + 1] == '-') {
          if chars[idx + 1] == '-' {
            exp_sign = -1
          }
          idx += 1
        }
      } else {
        return Err(InvalidRational(reason="invalid decimal syntax: " + s))
      }
    } else if ch >= '0' && ch <= '9' {
      let d = ch.to_int() - '0'.to_int()
      exp_val = exp_val * 10 + d
      exp_digits += 1
      if exp_val > 10000 {
        return Err(InvalidRational(reason="exponent out of range: " + s))
      }
    } else {
      return Err(InvalidRational(reason="invalid exponent syntax: " + s))
    }
    idx += 1
  }
  if digits == 0 || (in_exp && exp_digits == 0) {
    return Err(InvalidRational(reason="missing digits in decimal: " + s))
  }
  let net_exp = exp_sign * exp_val - frac_digits
  let signed_m = if neg { -mantissa } else { mantissa }
  if net_exp >= 0 {
    rational_normalize(signed_m * bigint_pow10(net_exp), bi_one)
  } else {
    rational_normalize(signed_m, bigint_pow10(-net_exp))
  }
}

///|
pub fn is_finite_double(x : Double) -> Bool {
  !x.is_nan() && !x.is_inf()
}

///|
/// Converts an authored finite `Double` to an exact `Rational` via its shortest
/// decimal representation, refusing `NaN` and `±Inf` (`SWBP-015`).
pub fn Rational::from_double(
  field : String,
  x : Double,
) -> Result[Rational, ParallaxError] {
  if !is_finite_double(x) {
    return Err(NonFiniteInput(field~))
  }
  if x == 0.0 {
    return Ok(Rational::zero())
  }
  Rational::from_decimal_string(x.to_string())
}

///|
pub fn Rational::neg(self : Rational) -> Rational {
  { num: -self.num, den: self.den }
}

///|
pub fn Rational::abs(self : Rational) -> Rational {
  { num: bigint_abs(self.num), den: self.den }
}

///|
pub fn Rational::is_zero(self : Rational) -> Bool {
  self.num == bi_zero
}

///|
pub fn Rational::is_positive(self : Rational) -> Bool {
  self.num > bi_zero
}

///|
pub fn Rational::is_negative(self : Rational) -> Bool {
  self.num < bi_zero
}

///|
pub fn Rational::cmp(self : Rational, other : Rational) -> Int {
  let lhs = self.num * other.den
  let rhs = other.num * self.den
  if lhs < rhs {
    -1
  } else if lhs > rhs {
    1
  } else {
    0
  }
}

///|
pub fn Rational::add(self : Rational, other : Rational) -> Rational {
  let n = self.num * other.den + other.num * self.den
  let d = self.den * other.den
  let g = bigint_gcd(n, d)
  { num: n / g, den: d / g }
}

///|
pub fn Rational::sub(self : Rational, other : Rational) -> Rational {
  self.add(other.neg())
}

///|
pub fn Rational::mul(self : Rational, other : Rational) -> Rational {
  let n = self.num * other.num
  let d = self.den * other.den
  let g = bigint_gcd(n, d)
  { num: n / g, den: d / g }
}

///|
pub fn Rational::div(
  self : Rational,
  other : Rational,
) -> Result[Rational, ParallaxError] {
  if other.num == bi_zero {
    return Err(InvalidRational(reason="division by zero"))
  }
  rational_normalize(self.num * other.den, self.den * other.num)
}

///|
/// Exact mathematical floor `floor(num / den)` for signed `Rational`.
pub fn Rational::floor_bigint(self : Rational) -> BigInt {
  let q = self.num / self.den
  let r = self.num % self.den
  if r < bi_zero {
    q - bi_one
  } else {
    q
  }
}

///|
/// Exact mathematical ceil `ceil(num / den)` for signed `Rational`.
pub fn Rational::ceil_bigint(self : Rational) -> BigInt {
  let q = self.num / self.den
  let r = self.num % self.den
  if r > bi_zero {
    q + bi_one
  } else {
    q
  }
}

///|
/// Range-safe BigInt to finite `Double` conversion without 64-bit wrapping
/// (`P2D-R1-H04`). Accumulates base-`10^9` decimal chunks and fails closed on
/// IEEE-754 overflow (`±Inf`).
fn bigint_to_double_checked(
  field : String,
  v : BigInt,
) -> Result[Double, ParallaxError] {
  if v == bi_zero {
    return Ok(0.0)
  }
  let neg = v < bi_zero
  let mut rem = bigint_abs(v)
  let base_bi = BigInt::from_int(1000000000)
  let base_f = 1.0e9
  let chunks : Array[Int] = []
  while rem > bi_zero {
    let c = (rem % base_bi).to_int()
    chunks.push(c)
    rem = rem / base_bi
    if chunks.length() > 35 {
      // > 10^315 exceeds finite IEEE-754 Double (~1.8e308)
      return Err(NonFiniteInput(field~))
    }
  }
  let mut acc = 0.0
  let mut i = chunks.length() - 1
  while i >= 0 {
    acc = acc * base_f + chunks[i].to_double()
    if !is_finite_double(acc) {
      return Err(NonFiniteInput(field~))
    }
    i -= 1
  }
  Ok(if neg { -acc } else { acc })
}

///|
/// Range-checked conversion from `Rational` to finite `Double` (`P2D-R1-H04`).
/// Never narrows a `BigInt` quotient via wrapping `to_int64()`.
pub fn Rational::to_double_checked(
  self : Rational,
  field : String,
) -> Result[Double, ParallaxError] {
  let q = self.num / self.den
  let r = self.num % self.den
  let q_f = match bigint_to_double_checked(field, q) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if r == bi_zero {
    return Ok(q_f)
  }
  let scale = bigint_pow10(15)
  let scaled = (r * scale) / self.den
  let frac_f = match bigint_to_double_checked(field, scaled) {
    Ok(v) => v / 1.0e15
    Err(e) => return Err(e)
  }
  let out = q_f + frac_f
  if !is_finite_double(out) {
    Err(NonFiniteInput(field~))
  } else {
    Ok(out)
  }
}

///|
/// Converts a `Rational` to `Double` without 64-bit integer wraparound
/// (`P2D-R1-H04`). Values exceeding finite `Double` saturate to signed `±Inf`.
pub fn Rational::to_double(self : Rational) -> Double {
  match self.to_double_checked("rational") {
    Ok(v) => v
    Err(_) => if self.num < bi_zero { -1.0 / 0.0 } else { 1.0 / 0.0 }
  }
}

///|
/// Rounds an exact rational half-away-from-zero to two decimal places for UI
/// display only (`SWBP-025`: `1.2025 -> "1.20"`, `2.0875 -> "2.09"`).
pub fn display_round_2dp(r : Rational) -> String {
  let neg = r.num < bi_zero
  let abs_num = bigint_abs(r.num)
  let hundred = BigInt::from_int(100)
  // Round half-up: floor((abs_num * 100 * 2 + den) / (2 * den))
  let scaled = (abs_num * hundred * bi_two + r.den) / (bi_two * r.den)
  let whole = scaled / hundred
  let frac = (scaled % hundred).to_int()
  let frac_str = if frac < 10 {
    "0" + frac.to_string()
  } else {
    frac.to_string()
  }
  let prefix = if neg && scaled != bi_zero { "-" } else { "" }
  prefix + whole.to_string() + "." + frac_str
}

///|
/// `SWBP-011` / `SWBP-012` / `SWBP-043`: Exact signed Euclidean division &
/// non-negative remainder `x = q * period + r`, `0 <= r < period`.
/// Calls the dual-prelude proved kernel `@v5_parallax_proofs.euclidean_div_mod_checked`
/// directly on its checked 32-bit machine-Int domain, reuses `@canvas.floor_div_i64` /
/// `@canvas.floor_mod_i64` on `Int64`, and widens seamlessly to `BigInt` beyond `2^53`.
pub fn euclidean_div_mod_bigint(
  x : BigInt,
  period : BigInt,
) -> Result[(BigInt, BigInt), ParallaxError] {
  if period <= bi_zero {
    return Err(
      InvalidDimension(layer_id="", field="period", value=period.to_int()),
    )
  }
  if x >= bi_proof_min &&
    x <= bi_proof_max &&
    period >= bi_one &&
    period <= bi_proof_max {
    let (ok, q, r) = @v5_parallax_proofs.euclidean_div_mod_checked(
      x.to_int(),
      period.to_int(),
    )
    if ok {
      return Ok((BigInt::from_int(q), BigInt::from_int(r)))
    }
    return Err(InvalidDimension(layer_id="", field="period", value=0))
  }
  if x >= bi_i64_min && x <= bi_i64_max && period <= bi_i64_max {
    let xi = x.to_int64()
    let pi = period.to_int64()
    let q = @canvas.floor_div_i64(xi, pi)
    let r = @canvas.floor_mod_i64(xi, pi)
    return Ok((BigInt::from_int64(q), BigInt::from_int64(r)))
  }
  let q0 = x / period
  let r0 = x % period
  if r0 < bi_zero {
    Ok((q0 - bi_one, r0 + period))
  } else {
    Ok((q0, r0))
  }
}

///|
/// Exact signed Euclidean phase for a `Rational` coordinate and positive integer
/// `period`: returns `(q, r)` with `0 <= r < period` and `q * period + r == x`
/// (`SWBP-011`, `SWBP-012`).
pub fn euclidean_phase_rational(
  x : Rational,
  period : BigInt,
) -> Result[(BigInt, Rational), ParallaxError] {
  if period <= bi_zero {
    return Err(
      InvalidDimension(layer_id="", field="period", value=period.to_int()),
    )
  }
  let floor_int = x.floor_bigint()
  let frac = x.sub(Rational::from_bigint(floor_int))
  match euclidean_div_mod_bigint(floor_int, period) {
    Err(e) => Err(e)
    Ok((q, rem_int)) => Ok((q, Rational::from_bigint(rem_int).add(frac)))
  }
}

///|
/// `SWBP-011` / `SWBP-013` / `SWBP-014` / `SWBP-043`: Computes the exact wrapped
/// strip offset `floor_mod(chunk_idx, strip_w / chunk_w) * chunk_w` without forming
/// `chunk_idx * chunk_w`, routing every valid offset through the proved kernel
/// `@v5_parallax_proofs.chunk_strip_offset_checked`.
pub fn strip_chunk_offset_exact(
  layer_id : String,
  chunk_idx : BigInt,
  strip_w : Int,
  chunk_w : Int,
) -> Result[(BigInt, Int, Int), ParallaxError] {
  if strip_w <= 0 {
    return Err(InvalidDimension(layer_id~, field="strip_w", value=strip_w))
  }
  if chunk_w <= 0 {
    return Err(InvalidDimension(layer_id~, field="chunk_w", value=chunk_w))
  }
  if !@v5_parallax_proofs.strip_chunk_divisible(strip_w, chunk_w) {
    return Err(NonDividingChunkWidth(layer_id~, strip_w~, chunk_w~))
  }
  if chunk_idx >= bi_proof_min && chunk_idx <= bi_proof_max {
    let (ok, wrap_q, slot, offset) = @v5_parallax_proofs.chunk_strip_offset_checked(
      chunk_idx.to_int(),
      strip_w,
      chunk_w,
    )
    if ok {
      return Ok((BigInt::from_int(wrap_q), slot, offset))
    }
    return Err(NonDividingChunkWidth(layer_id~, strip_w~, chunk_w~))
  }
  let count = BigInt::from_int(strip_w / chunk_w)
  match euclidean_div_mod_bigint(chunk_idx, count) {
    Err(e) => Err(e)
    Ok((wrap_q, slot_bi)) => {
      let (ok, _, slot, offset) = @v5_parallax_proofs.chunk_strip_offset_checked(
        slot_bi.to_int(),
        strip_w,
        chunk_w,
      )
      if ok {
        Ok((wrap_q, slot, offset))
      } else {
        Err(NonDividingChunkWidth(layer_id~, strip_w~, chunk_w~))
      }
    }
  }
}

///|
/// `SWBP-013`: Shortest cyclic distance on `[0, period)`:
/// `d = floor_mod(u - v, period)`, result = `min(d, period - d)`.
pub fn shortest_cyclic_distance(
  u : Rational,
  v : Rational,
  period : BigInt,
) -> Result[Rational, ParallaxError] {
  if period <= bi_zero {
    return Err(
      InvalidDimension(layer_id="", field="period", value=period.to_int()),
    )
  }
  match euclidean_phase_rational(u.sub(v), period) {
    Err(e) => Err(e)
    Ok((_, d)) => {
      let alt = Rational::from_bigint(period).sub(d)
      if d.cmp(alt) <= 0 {
        Ok(d)
      } else {
        Ok(alt)
      }
    }
  }
}

///|
/// `SWBP-016` / `SWBP-043`: Computes the exact inclusive chunk window
/// `[floor(layer_left / chunk_w) - ahead, floor((layer_left + vis_w) / chunk_w) + ahead]`.
/// Uses the exact identity `floor(x / W) == floor(floor(x) / W)` for positive
/// integer `W`, routing directly through `@v5_parallax_proofs.inclusive_chunk_window_checked`
/// whenever operands fit its verified machine-Int domain.
pub fn compute_inclusive_chunk_window(
  layer_id : String,
  layer_left : Rational,
  vis_w : Rational,
  chunk_w : Int,
  ahead : Int,
) -> Result[(Int, Int), ParallaxError] {
  if chunk_w <= 0 {
    return Err(InvalidDimension(layer_id~, field="chunk_w", value=chunk_w))
  }
  if ahead < PARALLAX_MIN_AHEAD {
    return Err(AheadBelowMinimum(layer_id~, ahead~))
  }
  if vis_w.is_negative() {
    return Err(InvalidDimension(layer_id~, field="vis_w", value=-1))
  }
  let left_int = layer_left.floor_bigint()
  let right_int = layer_left.add(vis_w).floor_bigint()
  let span_int = right_int - left_int
  if left_int >= bi_win_min &&
    left_int <= bi_win_max &&
    span_int >= bi_zero &&
    span_int <= bi_win_max &&
    chunk_w <= 1073741823 &&
    ahead <= 268435455 {
    let (ok, first, last) = @v5_parallax_proofs.inclusive_chunk_window_checked(
      left_int.to_int(),
      span_int.to_int(),
      chunk_w,
      ahead,
    )
    if ok {
      return Ok((first, last))
    }
    return Err(InvalidDimension(layer_id~, field="chunk_window", value=chunk_w))
  }
  let cw = BigInt::from_int(chunk_w)
  let ah = BigInt::from_int(ahead)
  match
    (euclidean_div_mod_bigint(left_int, cw), euclidean_div_mod_bigint(right_int, cw)) {
    (Ok((q0, _)), Ok((q1, _))) => {
      let first_bi = q0 - ah
      let last_bi = q1 + ah
      if first_bi < bi_proof_min || last_bi > bi_proof_max {
        Err(
          CapacityExceeded(
            layer_id~,
            needed=(last_bi - first_bi + bi_one).to_int(),
            capacity=0,
          ),
        )
      } else {
        Ok((first_bi.to_int(), last_bi.to_int()))
      }
    }
    (Err(e), _) => Err(e)
    (_, Err(e)) => Err(e)
  }
}

///|
/// `SWBP-017` / `SWBP-043`: Viewport-derived O(1) active chunk capacity bound via
/// the proved kernel `@v5_parallax_proofs.max_window_capacity_checked`.
pub fn compute_max_window_capacity(
  layer_id : String,
  max_vis_w : Int,
  chunk_w : Int,
  max_ahead : Int,
) -> Result[Int, ParallaxError] {
  if chunk_w <= 0 {
    return Err(InvalidDimension(layer_id~, field="chunk_w", value=chunk_w))
  }
  if max_vis_w < 0 {
    return Err(
      InvalidDimension(layer_id~, field="max_vis_w", value=max_vis_w),
    )
  }
  if max_ahead < PARALLAX_MIN_AHEAD {
    return Err(AheadBelowMinimum(layer_id~, ahead=max_ahead))
  }
  let (ok, bound) = @v5_parallax_proofs.max_window_capacity_checked(
    max_vis_w, chunk_w, max_ahead,
  )
  if ok {
    Ok(bound)
  } else {
    Err(InvalidDimension(layer_id~, field="max_capacity", value=max_vis_w))
  }
}

///|
/// `SWBP-017` / `SWBP-043`: Checks inclusive `[first, last]` against `max_cap`
/// via the proved kernel `@v5_parallax_proofs.window_fits_capacity`.
pub fn check_window_fits_capacity(
  first : Int,
  last : Int,
  max_cap : Int,
) -> Bool {
  @v5_parallax_proofs.window_fits_capacity(first, last, max_cap)
}

///|
/// `SWBP-006` / `SWBP-009` / `SWBP-043`: Validates foreground depth & elevated
/// margin policy via `@v5_parallax_proofs.foreground_depth_and_margin_valid`.
pub fn check_foreground_policy(
  is_fg_scroll : Bool,
  z_order : Int,
  gameplay_z : Int,
  gameplay_margin : Int,
  layer_margin : Int,
) -> Bool {
  @v5_parallax_proofs.foreground_depth_and_margin_valid(
    is_fg_scroll, z_order, gameplay_z, gameplay_margin, layer_margin,
  )
}

///|
/// `SWBP-022` / `SWBP-025` / `SWBP-026`: Computes depth-coupled uniform growth
/// `grow = 1 + (zoom - 1) * scroll_x` and `layer_scale = grow / zoom`, refusing
/// non-positive `zoom` or non-positive `grow` before division.
pub fn compute_zoom_growth(
  layer_id : String,
  zoom : Rational,
  scroll_x : Rational,
) -> Result[(Rational, Rational), ParallaxError] {
  if !zoom.is_positive() {
    return Err(InvalidZoom(reason="camera zoom must be strictly positive"))
  }
  let grow = Rational::one().add(zoom.sub(Rational::one()).mul(scroll_x))
  if !grow.is_positive() {
    return Err(
      NonPositiveGrowth(
        layer_id~,
        reason="computed layer growth must be strictly positive",
      ),
    )
  }
  match grow.div(zoom) {
    Err(e) => Err(e)
    Ok(layer_scale) => Ok((grow, layer_scale))
  }
}

///|
/// `SWBP-002`–`SWBP-004` / `SWBP-023` / `SWBP-024`: Computes the screen-center
/// pivot `mid = cam_center * scroll_axis + (V / 2) * (1 - scroll_axis)` and
/// zoom-adjusted visible layer interval `[mid - V / (2 * grow), mid + V / (2 * grow)]`.
/// At unity zoom (`grow = 1`), `left == (cam_center - V / 2) * scroll_axis`.
pub fn compute_axis_visible_interval(
  layer_id : String,
  cam_center : Rational,
  viewport_extent : Rational,
  scroll_axis : Rational,
  grow : Rational,
) -> Result[(Rational, Rational, Rational), ParallaxError] {
  if !viewport_extent.is_positive() {
    return Err(InvalidDimension(layer_id~, field="viewport_extent", value=0))
  }
  if !grow.is_positive() {
    return Err(
      NonPositiveGrowth(layer_id~, reason="growth must be positive"),
    )
  }
  let two = Rational::from_int(2)
  let half_v = match viewport_extent.div(two) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let one_minus_s = Rational::one().sub(scroll_axis)
  let mid = cam_center.mul(scroll_axis).add(half_v.mul(one_minus_s))
  let half_vis = match viewport_extent.div(two.mul(grow)) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok((mid, mid.sub(half_vis), mid.add(half_vis)))
}

///|
/// Computes the signed layer world origin `C * (1 - s)` and screen translation
/// `-C * s` for an axis edge `cam_edge = cam_center - V / 2` (`SWBP-002..004`).
pub fn compute_layer_origin_and_screen_offset(
  cam_center : Rational,
  viewport_extent : Rational,
  scroll_axis : Rational,
) -> (Rational, Rational) {
  let half_v = { num: viewport_extent.num, den: viewport_extent.den * bi_two }
  let g = bigint_gcd(half_v.num, half_v.den)
  let half_v_norm : Rational = { num: half_v.num / g, den: half_v.den / g }
  let cam_edge = cam_center.sub(half_v_norm)
  let layer_edge = cam_edge.mul(scroll_axis)
  let layer_origin = cam_edge.sub(layer_edge)
  let screen_offset = layer_edge.neg()
  (layer_origin, screen_offset)
}
