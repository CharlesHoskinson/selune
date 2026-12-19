///|
/// Deterministic generator for test inputs (xorshift64*).
priv struct Rng {
  mut s : UInt64
}

///|
fn Rng::next(self : Rng) -> UInt64 {
  let mut x = self.s
  x = x ^ (x >> 12)
  x = x ^ (x << 25)
  x = x ^ (x >> 27)
  self.s = x
  x * 0x2545F4914F6CDD1DUL
}

///|
fn Rng::bytes(self : Rng, n : Int) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    out[i] = (self.next() >> 32).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn Rng::big(self : Rng, n_bytes : Int) -> @bigint.BigInt {
  @bigint.BigInt::from_octets(self.bytes(n_bytes))
}

///|
let tb_p : @bigint.BigInt = @bigint.BigInt::from_octets(bytes_from_hex(FP_HEX_P))

///|
let tb_zero : @bigint.BigInt = @bigint.BigInt::from_int(0)

///|
let tb_one : @bigint.BigInt = @bigint.BigInt::from_int(1)

///|
fn tb_int(v : Int) -> @bigint.BigInt {
  @bigint.BigInt::from_int(v)
}

///|
/// `a mod m` in `[0, m)`.
fn tb_mod(a : @bigint.BigInt, m : @bigint.BigInt) -> @bigint.BigInt {
  let r = a % m
  if r < tb_zero {
    r + m
  } else {
    r
  }
}

///|
fn fp_to_big(a : Fp) -> @bigint.BigInt {
  let out : FixedArray[Byte] = FixedArray::make(48, b'\x00')
  fp_write_be48(a, out, 0)
  @bigint.BigInt::from_octets(Bytes::from_array(out))
}

///|
/// The field element for an integer in `[0, p)`.
fn fp_from_big(v : @bigint.BigInt) -> Fp {
  fp_from_be48(v.to_octets(length=48), 0).unwrap()
}

///|
fn Rng::fp(self : Rng) -> Fp {
  fp_from_big(tb_mod(self.big(64), tb_p))
}

///|
fn Rng::fp2(self : Rng) -> Fp2 {
  { c0: self.fp(), c1: self.fp() }
}

///|
fn Rng::fp6(self : Rng) -> Fp6 {
  { c0: self.fp2(), c1: self.fp2(), c2: self.fp2() }
}

///|
fn Rng::fp12(self : Rng) -> Fp12 {
  { c0: self.fp6(), c1: self.fp6() }
}

///|
fn hex_of(b : Bytes) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 0; i < b.length(); i = i + 1 {
    let v = b[i].to_int()
    sb.write_char(digits.get_char(v >> 4).unwrap())
    sb.write_char(digits.get_char(v & 15).unwrap())
  }
  sb.to_string()
}

///|
fn fp_hex(a : Fp) -> String {
  let out : FixedArray[Byte] = FixedArray::make(48, b'\x00')
  fp_write_be48(a, out, 0)
  hex_of(Bytes::from_array(out))
}

///|
/// Reference model of `Fp12` as `Fp[w] / (w^12 - 2 w^6 + 2)`: 12 integer
/// coefficients, lowest power first. The model shares no code with the tower:
/// `u = w^6 - 1`, so `u^2 = -1` gives `w^12 = 2 w^6 - 2`.
fn ref_of_fp12(a : Fp12) -> Array[@bigint.BigInt] {
  let ak : Array[Fp2] = [a.c0.c0, a.c1.c0, a.c0.c1, a.c1.c1, a.c0.c2, a.c1.c2]
  let out : Array[@bigint.BigInt] = Array::make(12, tb_zero)
  for k = 0; k < 6; k = k + 1 {
    let x = fp_to_big(ak[k].c0)
    let y = fp_to_big(ak[k].c1)
    // x + y u = (x - y) + y w^6
    out[k] = tb_mod(x - y, tb_p)
    out[k + 6] = y
  }
  out
}

///|
fn ref_mul(
  a : Array[@bigint.BigInt],
  b : Array[@bigint.BigInt],
) -> Array[@bigint.BigInt] {
  let t : Array[@bigint.BigInt] = Array::make(23, tb_zero)
  for i = 0; i < 12; i = i + 1 {
    for j = 0; j < 12; j = j + 1 {
      t[i + j] = t[i + j] + a[i] * b[j]
    }
  }
  // w^k = 2 w^(k - 6) - 2 w^(k - 12) for k >= 12
  for k = 22; k >= 12; k = k - 1 {
    let c = t[k]
    t[k - 6] = t[k - 6] + tb_int(2) * c
    t[k - 12] = t[k - 12] - tb_int(2) * c
    t[k] = tb_zero
  }
  let out : Array[@bigint.BigInt] = Array::make(12, tb_zero)
  for k = 0; k < 12; k = k + 1 {
    out[k] = tb_mod(t[k], tb_p)
  }
  out
}

///|
fn ref_show(a : Array[@bigint.BigInt]) -> String {
  let sb = StringBuilder()
  for x in a {
    sb.write_string(x.to_string(radix=16))
    sb.write_char(',')
  }
  sb.to_string()
}

///|
fn fp12_show(a : Fp12) -> String {
  ref_show(ref_of_fp12(a))
}

///|
fn fp12_of_fp6(a : Fp6) -> Fp12 {
  { c0: a, c1: fp6_zero }
}

///|
fn fp12_of_fp2(a : Fp2) -> Fp12 {
  fp12_of_fp6({ c0: a, c1: fp2_zero, c2: fp2_zero })
}

///|
/// `a^e` by square and multiply, for an arbitrary non-negative exponent.
fn fp12_pow_big(a : Fp12, e : @bigint.BigInt) -> Fp12 {
  let n = e.bit_length()
  let mut acc = fp12_one
  for i = n - 1; i >= 0; i = i - 1 {
    acc = fp12_sq(acc)
    if ((e >> i) & tb_one) == tb_one {
      acc = fp12_mul(acc, a)
    }
  }
  acc
}

///|
/// `true` if the affine point is on `E: y^2 = x^3 + 4`.
fn g1_on_curve(x : Fp, y : Fp) -> Bool {
  fp_eq(fp_sq(y), fp_add(fp_mul(fp_sq(x), x), g1_b))
}

///|
/// `true` if the affine point is on `E2: y^2 = x^3 + 4 (1 + u)`.
fn g2_on_curve(x : Fp2, y : Fp2) -> Bool {
  fp2_eq(fp2_sq(y), fp2_add(fp2_mul(fp2_sq(x), x), g2_b))
}

///|
fn fp6_is_zero(a : Fp6) -> Bool {
  fp2_is_zero(a.c0) && fp2_is_zero(a.c1) && fp2_is_zero(a.c2)
}

///|
fn g1_hex(p : G1) -> String {
  hex_of(g1_compress(p))
}

///|
fn g2_hex(p : G2) -> String {
  hex_of(g2_compress(p))
}
