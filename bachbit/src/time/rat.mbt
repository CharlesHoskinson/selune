///|
const I64_MAX : Int64 = 9223372036854775807L

///|
const I64_MIN : Int64 = -9223372036854775808L

///|
/// Errors raised by checked rational construction or division.
#derive(Debug, Eq)
pub suberror RatError {
  DivisionByZero
  NonFiniteDouble
  InvalidFormat(String)
}

///|
priv enum RatRepr {
  Small(Int64, Int64)
  Big(BigInt, BigInt)
}

///|
/// Exact normalized rational number for musical cycle time.
///
/// Invariants maintained on every value:
/// - denominator is strictly positive (`den > 0`);
/// - numerator and denominator are coprime (`gcd(|num|, den) == 1`);
/// - `Small(n, d)` stores `|n| <= I64_MAX` and `1 <= d <= I64_MAX`, promoting
///   automatically to `Big(BigInt, BigInt)` whenever intermediate arithmetic
///   exceeds signed 64-bit bounds.
pub struct Rat {
  priv repr : RatRepr
}

///|
fn gcd_i64_pos(a : Int64, b : Int64) -> Int64 {
  let mut x = a
  let mut y = b
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  x
}

///|
fn gcd_bigint_nonneg(a : BigInt, b : BigInt) -> BigInt {
  let mut x = a
  let mut y = b
  while !y.is_zero() {
    let t = x % y
    x = y
    y = t
  }
  x
}

///|
fn checked_add_i64(a : Int64, b : Int64) -> Int64? {
  if b > 0L && a > I64_MAX - b {
    None
  } else if b < 0L && a < I64_MIN - b {
    None
  } else {
    let s = a + b
    if s == I64_MIN {
      None
    } else {
      Some(s)
    }
  }
}

///|
fn checked_mul_i64(a : Int64, b : Int64) -> Int64? {
  if a == 0L || b == 0L {
    return Some(0L)
  }
  if a == I64_MIN || b == I64_MIN {
    return None
  }
  let ua = if a < 0L { -a } else { a }
  let ub = if b < 0L { -b } else { b }
  if ua > I64_MAX / ub {
    None
  } else {
    Some(a * b)
  }
}

///|
fn fits_small_bigint(x : BigInt) -> Bool {
  let max_b = BigInt::from_int64(I64_MAX)
  let min_b = -max_b
  x >= min_b && x <= max_b
}

///|
fn norm_small(num : Int64, den : Int64) -> Rat {
  if num == 0L {
    return { repr: Small(0L, 1L) }
  }
  if num == I64_MIN || den == I64_MIN {
    return norm_bigint(BigInt::from_int64(num), BigInt::from_int64(den))
  }
  let (n, d) = if den < 0L { (-num, -den) } else { (num, den) }
  let abs_n = if n < 0L { -n } else { n }
  let g = gcd_i64_pos(abs_n, d)
  { repr: Small(n / g, d / g) }
}

///|
fn norm_bigint(num : BigInt, den : BigInt) -> Rat {
  if num.is_zero() {
    return { repr: Small(0L, 1L) }
  }
  let zero = BigInt::from_int(0)
  let (n, d) = if den < zero { (-num, -den) } else { (num, den) }
  let g = gcd_bigint_nonneg(n.abs(), d)
  let rn = n / g
  let rd = d / g
  if fits_small_bigint(rn) && fits_small_bigint(rd) {
    { repr: Small(rn.to_int64(), rd.to_int64()) }
  } else {
    { repr: Big(rn, rd) }
  }
}

///|
/// Zero rational `0/1`.
pub fn Rat::zero() -> Rat {
  { repr: Small(0L, 1L) }
}

///|
/// Unit rational `1/1`.
pub fn Rat::one() -> Rat {
  { repr: Small(1L, 1L) }
}

///|
/// Constructs an exact integer rational from `Int32`.
pub fn Rat::from_int(n : Int32) -> Rat {
  { repr: Small(n.to_int64(), 1L) }
}

///|
/// Constructs an exact integer rational from `Int64`.
pub fn Rat::from_int64(n : Int64) -> Rat {
  if n == I64_MIN {
    { repr: Big(BigInt::from_int64(n), BigInt::from_int(1)) }
  } else {
    { repr: Small(n, 1L) }
  }
}

///|
/// Constructs an exact integer rational from `BigInt`.
pub fn Rat::from_bigint(n : BigInt) -> Rat {
  if fits_small_bigint(n) {
    { repr: Small(n.to_int64(), 1L) }
  } else {
    { repr: Big(n, BigInt::from_int(1)) }
  }
}

///|
/// Constructs a normalized rational `num / den`, raising on zero denominator.
pub fn Rat::of(num : Int64, den : Int64) -> Rat raise RatError {
  guard den != 0L else { raise DivisionByZero }
  norm_small(num, den)
}

///|
/// Constructs a normalized rational from 32-bit integers.
pub fn Rat::of_int(num : Int32, den : Int32) -> Rat raise RatError {
  guard den != 0 else { raise DivisionByZero }
  norm_small(num.to_int64(), den.to_int64())
}

///|
/// Constructs a normalized rational from arbitrary-precision integers.
pub fn Rat::of_bigint(num : BigInt, den : BigInt) -> Rat raise RatError {
  guard !den.is_zero() else { raise DivisionByZero }
  norm_bigint(num, den)
}

///|
/// Approximates a finite `Double` by continued-fraction convergents within `tol`.
pub fn Rat::from_double(
  x : Double,
  tol? : Double = 1.0e-9,
) -> Rat raise RatError {
  guard !x.is_nan() && !x.is_inf() else { raise NonFiniteDouble }
  if x == 0.0 {
    return Rat::zero()
  }
  let neg = x < 0.0
  let target = if neg { -x } else { x }
  let scale = if target > 1.0 { target } else { 1.0 }
  let limit = tol * scale
  let mut h0 = BigInt::from_int(0)
  let mut h1 = BigInt::from_int(1)
  let mut k0 = BigInt::from_int(1)
  let mut k1 = BigInt::from_int(0)
  let mut rest = target
  for _i in 0..<64 {
    let a_f = rest.floor()
    let a = if a_f >= 9223372036854775807.0 {
      break
    } else {
      BigInt::from_int64(a_f.to_int64())
    }
    let h2 = a * h1 + h0
    let k2 = a * k1 + k0
    h0 = h1
    h1 = h2
    k0 = k1
    k1 = k2
    let approx = h1.to_double() / k1.to_double()
    let diff = if target >= approx { target - approx } else { approx - target }
    if diff <= limit {
      break
    }
    let frac = rest - a_f
    if frac == 0.0 {
      break
    }
    rest = 1.0 / frac
  }
  guard !k1.is_zero() else { raise NonFiniteDouble }
  let signed_h = if neg { -h1 } else { h1 }
  norm_bigint(signed_h, k1)
}

///|
/// Parses an exact decimal or rational string (`"3/4"`, `"-2"`, `"0.25"`).
pub fn Rat::parse(text : String) -> Rat raise RatError {
  let bytes = @utf8.encode(text)
  let len = bytes.length()
  let mut start = 0
  while start < len &&
        (
          bytes[start] == b' ' ||
          bytes[start] == b'\t' ||
          bytes[start] == b'\n' ||
          bytes[start] == b'\r'
        ) {
    start = start + 1
  }
  let mut end = len
  while end > start &&
        (
          bytes[end - 1] == b' ' ||
          bytes[end - 1] == b'\t' ||
          bytes[end - 1] == b'\n' ||
          bytes[end - 1] == b'\r'
        ) {
    end = end - 1
  }
  guard start < end else { raise InvalidFormat(text) }
  let mut slash = -1
  for i in start..<end {
    if bytes[i] == b'/' {
      slash = i
      break
    }
  }
  if slash >= 0 {
    let left = parse_decimal_bytes(bytes, start, slash, text)
    let right = parse_decimal_bytes(bytes, slash + 1, end, text)
    return left.div(right)
  }
  parse_decimal_bytes(bytes, start, end, text)
}

///|
fn parse_decimal_bytes(
  bytes : Bytes,
  start : Int32,
  end : Int32,
  orig : String,
) -> Rat raise RatError {
  guard start < end else { raise InvalidFormat(orig) }
  let mut pos = start
  let mut neg = false
  if bytes[pos] == b'-' {
    neg = true
    pos = pos + 1
  } else if bytes[pos] == b'+' {
    pos = pos + 1
  }
  guard pos < end else { raise InvalidFormat(orig) }
  let ten = BigInt::from_int(10)
  let mut num = BigInt::from_int(0)
  let mut den = BigInt::from_int(1)
  let mut saw_dot = false
  let mut saw_digit = false
  while pos < end {
    let ch = bytes[pos]
    if ch >= b'0' && ch <= b'9' {
      saw_digit = true
      let d = (ch.to_int() - b'0'.to_int())
      num = num * ten + BigInt::from_int(d)
      if saw_dot {
        den = den * ten
      }
      pos = pos + 1
    } else if ch == b'.' && !saw_dot {
      saw_dot = true
      pos = pos + 1
    } else {
      raise InvalidFormat(orig)
    }
  }
  guard saw_digit else { raise InvalidFormat(orig) }
  let signed_num = if neg { -num } else { num }
  norm_bigint(signed_num, den)
}

///|
/// Returns the exact numerator as a `BigInt`.
pub fn Rat::num_bigint(self : Rat) -> BigInt {
  match self.repr {
    Small(n, _) => BigInt::from_int64(n)
    Big(n, _) => n
  }
}

///|
/// Returns the exact positive denominator as a `BigInt`.
pub fn Rat::den_bigint(self : Rat) -> BigInt {
  match self.repr {
    Small(_, d) => BigInt::from_int64(d)
    Big(_, d) => d
  }
}

///|
/// Returns true when stored in the unboxed `Int64` fast path.
pub fn Rat::is_small(self : Rat) -> Bool {
  match self.repr {
    Small(_, _) => true
    Big(_, _) => false
  }
}

///|
/// Returns true when equal to zero.
pub fn Rat::is_zero(self : Rat) -> Bool {
  match self.repr {
    Small(n, _) => n == 0L
    Big(n, _) => n.is_zero()
  }
}

///|
/// Returns true when equal to an integer (`den == 1`).
pub fn Rat::is_integer(self : Rat) -> Bool {
  match self.repr {
    Small(_, d) => d == 1L
    Big(_, d) => d == BigInt::from_int(1)
  }
}

///|
/// Exact negation.
pub fn Rat::neg(self : Rat) -> Rat {
  match self.repr {
    Small(n, d) => { repr: Small(-n, d) }
    Big(n, d) => norm_bigint(-n, d)
  }
}

///|
/// Exact absolute value.
pub fn Rat::abs(self : Rat) -> Rat {
  match self.repr {
    Small(n, d) => if n < 0L { { repr: Small(-n, d) } } else { self }
    Big(n, d) =>
      if n < BigInt::from_int(0) {
        norm_bigint(-n, d)
      } else {
        self
      }
  }
}

///|
/// Exact rational addition with automatic `BigInt` promotion on overflow.
pub fn Rat::add(self : Rat, other : Rat) -> Rat {
  match (self.repr, other.repr) {
    (Small(n1, d1), Small(n2, d2)) => {
      if d1 == d2 {
        match checked_add_i64(n1, n2) {
          Some(s) => return norm_small(s, d1)
          None => ()
        }
      } else {
        let g = gcd_i64_pos(d1, d2)
        let da = d1 / g
        let db = d2 / g
        match
          (
            checked_mul_i64(n1, db),
            checked_mul_i64(n2, da),
            checked_mul_i64(d1, db),
          ) {
          (Some(p1), Some(p2), Some(den)) =>
            match checked_add_i64(p1, p2) {
              Some(num) => return norm_small(num, den)
              None => ()
            }
          _ => ()
        }
      }
      add_big(
        BigInt::from_int64(n1),
        BigInt::from_int64(d1),
        BigInt::from_int64(n2),
        BigInt::from_int64(d2),
      )
    }
    _ =>
      add_big(
        self.num_bigint(),
        self.den_bigint(),
        other.num_bigint(),
        other.den_bigint(),
      )
  }
}

///|
fn add_big(n1 : BigInt, d1 : BigInt, n2 : BigInt, d2 : BigInt) -> Rat {
  if d1 == d2 {
    return norm_bigint(n1 + n2, d1)
  }
  let g = gcd_bigint_nonneg(d1, d2)
  let da = d1 / g
  let db = d2 / g
  norm_bigint(n1 * db + n2 * da, d1 * db)
}

///|
/// Exact rational subtraction.
pub fn Rat::sub(self : Rat, other : Rat) -> Rat {
  self.add(other.neg())
}

///|
/// Exact rational multiplication with cross-cancellation and `BigInt` promotion.
pub fn Rat::mul(self : Rat, other : Rat) -> Rat {
  match (self.repr, other.repr) {
    (Small(n1, d1), Small(n2, d2)) => {
      if n1 == 0L || n2 == 0L {
        return Rat::zero()
      }
      let abs_n1 = if n1 < 0L { -n1 } else { n1 }
      let abs_n2 = if n2 < 0L { -n2 } else { n2 }
      let g1 = gcd_i64_pos(abs_n1, d2)
      let g2 = gcd_i64_pos(abs_n2, d1)
      match
        (
          checked_mul_i64(n1 / g1, n2 / g2),
          checked_mul_i64(d1 / g2, d2 / g1),
        ) {
        (Some(num), Some(den)) => norm_small(num, den)
        _ =>
          mul_big(
            BigInt::from_int64(n1),
            BigInt::from_int64(d1),
            BigInt::from_int64(n2),
            BigInt::from_int64(d2),
          )
      }
    }
    _ =>
      mul_big(
        self.num_bigint(),
        self.den_bigint(),
        other.num_bigint(),
        other.den_bigint(),
      )
  }
}

///|
fn mul_big(n1 : BigInt, d1 : BigInt, n2 : BigInt, d2 : BigInt) -> Rat {
  if n1.is_zero() || n2.is_zero() {
    return Rat::zero()
  }
  let g1 = gcd_bigint_nonneg(n1.abs(), d2)
  let g2 = gcd_bigint_nonneg(n2.abs(), d1)
  norm_bigint(n1 / g1 * (n2 / g2), d1 / g2 * (d2 / g1))
}

///|
/// Exact multiplicative inverse, raising `DivisionByZero` on zero.
pub fn Rat::inv(self : Rat) -> Rat raise RatError {
  guard !self.is_zero() else { raise DivisionByZero }
  match self.repr {
    Small(n, d) => norm_small(d, n)
    Big(n, d) => norm_bigint(d, n)
  }
}

///|
/// Exact rational division, raising `DivisionByZero` when `other == 0`.
pub fn Rat::div(self : Rat, other : Rat) -> Rat raise RatError {
  self.mul(other.inv())
}

///|
/// Exact total order comparison (`-1`, `0`, or `1`).
pub fn Rat::compare(self : Rat, other : Rat) -> Int32 {
  match (self.repr, other.repr) {
    (Small(n1, d1), Small(n2, d2)) => {
      if d1 == d2 {
        return n1.compare(n2)
      }
      let g = gcd_i64_pos(d1, d2)
      match (checked_mul_i64(n1, d2 / g), checked_mul_i64(n2, d1 / g)) {
        (Some(lhs), Some(rhs)) => lhs.compare(rhs)
        _ =>
          (BigInt::from_int64(n1) * BigInt::from_int64(d2)).compare(
            BigInt::from_int64(n2) * BigInt::from_int64(d1),
          )
      }
    }
    _ =>
      (self.num_bigint() * other.den_bigint()).compare(
        other.num_bigint() * self.den_bigint(),
      )
  }
}

///|
/// Exact Euclidean floor quotient as a `BigInt` (`floor(n/d) <= n/d < floor(n/d) + 1`).
pub fn Rat::floor_bigint(self : Rat) -> BigInt {
  match self.repr {
    Small(n, d) => {
      let q = n / d
      let r = n % d
      let res = if r < 0L { q - 1L } else { q }
      BigInt::from_int64(res)
    }
    Big(n, d) => {
      let q = n / d
      let r = n % d
      if r < BigInt::from_int(0) {
        q - BigInt::from_int(1)
      } else {
        q
      }
    }
  }
}

///|
/// Exact Euclidean floor quotient as an integer `Rat`.
pub fn Rat::floor(self : Rat) -> Rat {
  match self.repr {
    Small(n, d) => {
      let q = n / d
      let r = n % d
      let res = if r < 0L { q - 1L } else { q }
      Rat::from_int64(res)
    }
    Big(_, _) => Rat::from_bigint(self.floor_bigint())
  }
}

///|
/// Exact Euclidean ceiling quotient as a `BigInt`.
pub fn Rat::ceil_bigint(self : Rat) -> BigInt {
  match self.repr {
    Small(n, d) => {
      let q = n / d
      let r = n % d
      let res = if r > 0L { q + 1L } else { q }
      BigInt::from_int64(res)
    }
    Big(n, d) => {
      let q = n / d
      let r = n % d
      if r > BigInt::from_int(0) {
        q + BigInt::from_int(1)
      } else {
        q
      }
    }
  }
}

///|
/// Exact Euclidean ceiling quotient as an integer `Rat`.
pub fn Rat::ceil(self : Rat) -> Rat {
  match self.repr {
    Small(n, d) => {
      let q = n / d
      let r = n % d
      let res = if r > 0L { q + 1L } else { q }
      Rat::from_int64(res)
    }
    Big(_, _) => Rat::from_bigint(self.ceil_bigint())
  }
}

///|
/// Start of the cycle containing this time (`floor`).
pub fn Rat::sam(self : Rat) -> Rat {
  self.floor()
}

///|
/// Start of the next cycle (`floor + 1`).
pub fn Rat::next_sam(self : Rat) -> Rat {
  self.floor().add(Rat::one())
}

///|
/// Exact position within the current cycle, strictly in `[0, 1)`.
pub fn Rat::cycle_pos(self : Rat) -> Rat {
  self.sub(self.floor())
}

///|
/// Exact reduced rational GCD: `gcd(a/b, c/d) = gcd(|a|, |c|) / lcm(b, d)`.
pub fn Rat::gcd(self : Rat, other : Rat) -> Rat {
  if self.is_zero() {
    return other.abs()
  }
  if other.is_zero() {
    return self.abs()
  }
  let n1 = self.num_bigint().abs()
  let d1 = self.den_bigint()
  let n2 = other.num_bigint().abs()
  let d2 = other.den_bigint()
  let gn = gcd_bigint_nonneg(n1, n2)
  let gd = gcd_bigint_nonneg(d1, d2)
  let ld = d1 / gd * d2
  norm_bigint(gn, ld)
}

///|
/// Exact reduced rational LCM: `lcm(a/b, c/d) = lcm(|a|, |c|) / gcd(b, d)`.
pub fn Rat::lcm(self : Rat, other : Rat) -> Rat {
  if self.is_zero() || other.is_zero() {
    return Rat::zero()
  }
  let n1 = self.num_bigint().abs()
  let d1 = self.den_bigint()
  let n2 = other.num_bigint().abs()
  let d2 = other.den_bigint()
  let gn = gcd_bigint_nonneg(n1, n2)
  let gd = gcd_bigint_nonneg(d1, d2)
  let ln = n1 / gn * n2
  norm_bigint(ln, gd)
}

///|
/// Converts to `Double`, scaling huge `BigInt` pairs so finite ratios never produce `NaN`.
pub fn Rat::to_double(self : Rat) -> Double {
  match self.repr {
    Small(n, d) => n.to_double() / d.to_double()
    Big(n, d) => {
      let nb = n.abs().bit_length()
      let db = d.bit_length()
      let max_b = if nb > db { nb } else { db }
      if max_b > 900 {
        let shift = max_b - 900
        let sn = n >> shift
        let sd = d >> shift
        sn.to_double() / sd.to_double()
      } else {
        n.to_double() / d.to_double()
      }
    }
  }
}

///|
/// Canonical fraction string (`"3/4"`, `"-1/3"`, or `"2"`).
pub fn Rat::to_string(self : Rat) -> String {
  match self.repr {
    Small(n, d) => if d == 1L { n.to_string() } else { "\{n}/\{d}" }
    Big(n, d) =>
      if d == BigInt::from_int(1) {
        n.to_string()
      } else {
        "\{n}/\{d}"
      }
  }
}

///|
/// Returns the smaller of two rationals.
pub fn Rat::min(self : Rat, other : Rat) -> Rat {
  if self.compare(other) <= 0 {
    self
  } else {
    other
  }
}

///|
/// Returns the larger of two rationals.
pub fn Rat::max(self : Rat, other : Rat) -> Rat {
  if self.compare(other) >= 0 {
    self
  } else {
    other
  }
}

///|
pub impl Eq for Rat with equal(self, other) {
  match (self.repr, other.repr) {
    (Small(n1, d1), Small(n2, d2)) => n1 == n2 && d1 == d2
    (Big(n1, d1), Big(n2, d2)) => n1 == n2 && d1 == d2
    _ => false
  }
}

///|
pub impl Compare for Rat with compare(self, other) {
  Rat::compare(self, other)
}

///|
pub impl Hash for Rat with hash_combine(self, hasher) {
  match self.repr {
    Small(n, d) => {
      hasher.combine_int64(n)
      hasher.combine_int64(d)
    }
    Big(n, d) => {
      hasher.combine(n)
      hasher.combine(d)
    }
  }
}

///|
pub impl Add for Rat with add(self, other) {
  Rat::add(self, other)
}

///|
pub impl Sub for Rat with sub(self, other) {
  Rat::sub(self, other)
}

///|
pub impl Mul for Rat with mul(self, other) {
  Rat::mul(self, other)
}

///|
pub impl Neg for Rat with neg(self) {
  Rat::neg(self)
}

///|
pub impl Show for Rat with output(self, logger) {
  logger.write_string(self.to_string())
}

///|
pub impl Debug for Rat with to_repr(self) {
  @debug.Repr::literal(self.to_string())
}
