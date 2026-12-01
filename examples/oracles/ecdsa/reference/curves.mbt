///|
/// Textbook Short-Weierstrass elliptic curve domain parameters, modular arithmetic,
/// affine group law, and strict SEC 1 point encoding/decompression over unbounded `BigInt`.

///|
/// Canonical Euclidean remainder in `[0, m - 1]` for positive modulus `m`.
pub fn mod_pos(x : BigInt, m : BigInt) -> BigInt {
  let r = x % m
  if r < 0N {
    r + m
  } else {
    r
  }
}

///|
/// Modular exponentiation `base^exp mod m` for `exp >= 0`, `m > 0`.
pub fn mod_pow(base : BigInt, exp : BigInt, m : BigInt) -> BigInt {
  mod_pos(base, m).pow(exp, modulus=m)
}

///|
/// Modular inverse modulo prime `m` via extended Euclidean algorithm.
/// Returns `None` iff `gcd(x, m) != 1` (e.g. `x ≡ 0 (mod m)`).
pub fn mod_inv(x : BigInt, m : BigInt) -> BigInt? {
  let a0 = mod_pos(x, m)
  if a0 == 0N {
    return None
  }
  let mut t = 0N
  let mut new_t = 1N
  let mut r = m
  let mut new_r = a0
  while new_r != 0N {
    let q = r / new_r
    let next_t = t - q * new_t
    t = new_t
    new_t = next_t
    let next_r = r - q * new_r
    r = new_r
    new_r = next_r
  }
  if r != 1N {
    return None
  }
  Some(mod_pos(t, m))
}

///|
/// Short-Weierstrass prime-order elliptic curve `y^2 = x^3 + a*x + b (mod p)`.
#derive(Eq, Debug)
pub(all) struct RefCurve {
  name : String
  p : BigInt
  n : BigInt
  a : BigInt
  b : BigInt
  b3 : BigInt
  gx : BigInt
  gy : BigInt
  half_n : BigInt
  qlen_bits : Int
  rlen_bytes : Int
}

///|
pub fn RefCurve::generator(self : RefCurve) -> RefPoint {
  Affine(self.gx, self.gy)
}

///|
pub fn RefCurve::is_a_zero(self : RefCurve) -> Bool {
  mod_pos(self.a, self.p) == 0N
}

///|
pub fn RefCurve::is_a_minus_3(self : RefCurve) -> Bool {
  mod_pos(self.a, self.p) == mod_pos(self.p - 3N, self.p)
}

///|
/// Pedagogical exhaustive toy curve `E(F_79): y^2 = x^3 + 7`, prime order `n = 67`, `G = (1, 18)`.
/// Pinned from `openspec/changes/selune-ecdsa/curve-params.json`.
pub fn toy_f79_b7() -> RefCurve {
  {
    name: "toy_f79_b7",
    p: 79N,
    n: 67N,
    a: 0N,
    b: 7N,
    b3: 21N,
    gx: 1N,
    gy: 18N,
    half_n: 33N,
    qlen_bits: 7,
    rlen_bytes: 1,
  }
}

///|
/// SEC 2 v2.0 `secp256k1` (`y^2 = x^3 + 7 mod p`).
/// Pinned from `openspec/changes/selune-ecdsa/curve-params.json`.
pub fn secp256k1() -> RefCurve {
  {
    name: "secp256k1",
    p: hex_to_bigint(
      "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
    ),
    n: hex_to_bigint(
      "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141",
    ),
    a: 0N,
    b: 7N,
    b3: 21N,
    gx: hex_to_bigint(
      "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    ),
    gy: hex_to_bigint(
      "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    ),
    half_n: hex_to_bigint(
      "7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0",
    ),
    qlen_bits: 256,
    rlen_bytes: 32,
  }
}

///|
/// SEC 2 v2.0 / FIPS 186-5 `secp256r1` (P-256, `y^2 = x^3 - 3x + b mod p`).
/// Pinned from `openspec/changes/selune-ecdsa/curve-params.json`.
pub fn secp256r1() -> RefCurve {
  {
    name: "secp256r1",
    p: hex_to_bigint(
      "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
    ),
    n: hex_to_bigint(
      "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551",
    ),
    a: hex_to_bigint(
      "ffffffff00000001000000000000000000000000fffffffffffffffffffffffc",
    ),
    b: hex_to_bigint(
      "5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b",
    ),
    b3: hex_to_bigint(
      "1052a18afeafbbb61bc3380063c994352f57141164fb12e2b36ab4ba777720e2",
    ),
    gx: hex_to_bigint(
      "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
    ),
    gy: hex_to_bigint(
      "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
    ),
    half_n: hex_to_bigint(
      "7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8",
    ),
    qlen_bits: 256,
    rlen_bytes: 32,
  }
}

///|
/// Textbook affine elliptic curve point (`𝒪` or finite `(x, y)`).
#derive(Eq, Debug)
pub(all) enum RefPoint {
  Infinity
  Affine(BigInt, BigInt)
}

///|
/// Check whether `pt` is a valid point on `curve` (`𝒪` or canonical `0 <= x, y < p` satisfying curve equation).
pub fn is_on_curve(curve : RefCurve, pt : RefPoint) -> Bool {
  match pt {
    Infinity => true
    Affine(x, y) => {
      if x < 0N || x >= curve.p || y < 0N || y >= curve.p {
        return false
      }
      let lhs = mod_pos(y * y, curve.p)
      let rhs = mod_pos(x * x * x + curve.a * x + curve.b, curve.p)
      lhs == rhs
    }
  }
}

///|
/// Affine point negation `-P`.
pub fn neg_affine(curve : RefCurve, pt : RefPoint) -> RefPoint {
  match pt {
    Infinity => Infinity
    Affine(x, y) => Affine(mod_pos(x, curve.p), mod_pos(-y, curve.p))
  }
}

///|
/// Textbook affine point doubling `[2]P`.
pub fn double_affine(curve : RefCurve, pt : RefPoint) -> RefPoint {
  match pt {
    Infinity => Infinity
    Affine(x, y) => {
      let yp = mod_pos(y, curve.p)
      if yp == 0N {
        return Infinity
      }
      let xp = mod_pos(x, curve.p)
      let num = mod_pos(3N * xp * xp + curve.a, curve.p)
      let den_inv = mod_inv(mod_pos(2N * yp, curve.p), curve.p).unwrap()
      let lam = mod_pos(num * den_inv, curve.p)
      let x3 = mod_pos(lam * lam - 2N * xp, curve.p)
      let y3 = mod_pos(lam * (xp - x3) - yp, curve.p)
      Affine(x3, y3)
    }
  }
}

///|
/// Textbook affine point addition `P + Q` (explicitly handling `𝒪`, `P = Q`, `P = -Q`).
pub fn add_affine(curve : RefCurve, p1 : RefPoint, p2 : RefPoint) -> RefPoint {
  match (p1, p2) {
    (Infinity, q) => q
    (p, Infinity) => p
    (Affine(x1, y1), Affine(x2, y2)) => {
      let x1p = mod_pos(x1, curve.p)
      let y1p = mod_pos(y1, curve.p)
      let x2p = mod_pos(x2, curve.p)
      let y2p = mod_pos(y2, curve.p)
      if x1p == x2p {
        if y1p == y2p {
          return double_affine(curve, Affine(x1p, y1p))
        }
        return Infinity
      }
      let num = mod_pos(y2p - y1p, curve.p)
      let den_inv = mod_inv(mod_pos(x2p - x1p, curve.p), curve.p).unwrap()
      let lam = mod_pos(num * den_inv, curve.p)
      let x3 = mod_pos(lam * lam - x1p - x2p, curve.p)
      let y3 = mod_pos(lam * (x1p - x3) - y1p, curve.p)
      Affine(x3, y3)
    }
  }
}

///|
/// Textbook affine scalar multiplication `[k]P` via binary double-and-add.
/// Does NOT pre-reduce `k mod n`, so `[n]G == Infinity` tests the true group order directly.
pub fn scalar_mul_affine(
  curve : RefCurve,
  k : BigInt,
  pt : RefPoint,
) -> RefPoint {
  if k == 0N || pt == Infinity {
    return Infinity
  }
  let (scalar, base) = if k < 0N { (-k, neg_affine(curve, pt)) } else { (k, pt) }
  let mut acc : RefPoint = Infinity
  let mut cur = base
  let mut rem = scalar
  while rem > 0N {
    if (rem & 1N) == 1N {
      acc = add_affine(curve, acc, cur)
    }
    rem = rem >> 1
    if rem > 0N {
      cur = double_affine(curve, cur)
    }
  }
  acc
}

///|
/// SEC 1 compressed point encoding (`0x02`/`0x03 || x`), returning `None` for `𝒪` or off-curve points.
pub fn encode_compressed(curve : RefCurve, pt : RefPoint) -> Bytes? {
  match pt {
    Infinity => None
    Affine(x, y) => {
      if !is_on_curve(curve, pt) {
        return None
      }
      let prefix : Byte = if (y & 1N) == 0N { b'\x02' } else { b'\x03' }
      let xb = bigint_to_bytes_be(x, curve.rlen_bytes)
      let out = FixedArray::make(1 + curve.rlen_bytes, b'\x00')
      out[0] = prefix
      for i = 0; i < curve.rlen_bytes; i = i + 1 {
        out[1 + i] = xb[i]
      }
      Some(Bytes::from_array(out))
    }
  }
}

///|
/// SEC 1 uncompressed point encoding (`0x04 || x || y`), returning `None` for `𝒪` or off-curve points.
pub fn encode_uncompressed(curve : RefCurve, pt : RefPoint) -> Bytes? {
  match pt {
    Infinity => None
    Affine(x, y) => {
      if !is_on_curve(curve, pt) {
        return None
      }
      let xb = bigint_to_bytes_be(x, curve.rlen_bytes)
      let yb = bigint_to_bytes_be(y, curve.rlen_bytes)
      let out = FixedArray::make(1 + 2 * curve.rlen_bytes, b'\x00')
      out[0] = b'\x04'
      for i = 0; i < curve.rlen_bytes; i = i + 1 {
        out[1 + i] = xb[i]
        out[1 + curve.rlen_bytes + i] = yb[i]
      }
      Some(Bytes::from_array(out))
    }
  }
}

///|
/// Strict SEC 1 point decompression for curves with `p ≡ 3 (mod 4)` (`ALG-Q5`).
/// Rejects invalid prefixes (only `0x02`/`0x03` accepted), rejects `x >= p` (never reduces),
/// checks `y^2 == x^3 + a*x + b (mod p)` (rejecting quadratic non-residues & twist points),
/// and enforces parity matching.
pub fn decompress_point(
  curve : RefCurve,
  prefix : Byte,
  x : BigInt,
) -> RefPoint? {
  if prefix != b'\x02' && prefix != b'\x03' {
    return None
  }
  if x < 0N || x >= curve.p {
    return None
  }
  if mod_pos(curve.p, 4N) != 3N {
    return None
  }
  let alpha = mod_pos(x * x * x + curve.a * x + curve.b, curve.p)
  let exp = (curve.p + 1N) / 4N
  let y0 = mod_pow(alpha, exp, curve.p)
  if mod_pos(y0 * y0, curve.p) != alpha {
    return None
  }
  let want_odd = prefix == b'\x03'
  if y0 == 0N {
    if want_odd {
      return None
    }
    return Some(Affine(x, 0N))
  }
  let is_odd = (y0 & 1N) == 1N
  let y = if is_odd == want_odd { y0 } else { curve.p - y0 }
  Some(Affine(x, y))
}

///|
/// Strict SEC 1 point decoder accepting ONLY canonical compressed (`0x02`/`0x03`) or
/// uncompressed (`0x04`) finite on-curve points. Rejects `0x00` infinity, hybrid `0x06`/`0x07`,
/// wrong byte lengths, non-canonical coordinates `>= p`, and off-curve points.
pub fn decode_sec1_point(curve : RefCurve, data : Bytes) -> RefPoint? {
  if data.length() == 0 {
    return None
  }
  let prefix = data[0]
  let coord_len = curve.rlen_bytes
  if prefix == b'\x02' || prefix == b'\x03' {
    if data.length() != 1 + coord_len {
      return None
    }
    let xb = FixedArray::make(coord_len, b'\x00')
    for i = 0; i < coord_len; i = i + 1 {
      xb[i] = data[1 + i]
    }
    let x = bytes_to_bigint_be(Bytes::from_array(xb))
    return decompress_point(curve, prefix, x)
  }
  if prefix == b'\x04' {
    if data.length() != 1 + 2 * coord_len {
      return None
    }
    let xb = FixedArray::make(coord_len, b'\x00')
    let yb = FixedArray::make(coord_len, b'\x00')
    for i = 0; i < coord_len; i = i + 1 {
      xb[i] = data[1 + i]
      yb[i] = data[1 + coord_len + i]
    }
    let x = bytes_to_bigint_be(Bytes::from_array(xb))
    let y = bytes_to_bigint_be(Bytes::from_array(yb))
    let pt = RefPoint::Affine(x, y)
    if is_on_curve(curve, pt) {
      return Some(pt)
    }
    return None
  }
  None
}
