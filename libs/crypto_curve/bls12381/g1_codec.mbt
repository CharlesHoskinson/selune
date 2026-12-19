///|
/// The curve constant of `E: y^2 = x^3 + 4`.
let g1_b : Fp = fp_from_uint(4U)

///|
let g1_gen : G1 = g1_from_affine(
  fp_from_hex(
    "17f1d3a73197d7942695638c4fa9ac0fc3688c4f9774b905a14e3a3f171bac586c55e83ff97a1aeffb3af00adb22c6bb",
  ),
  fp_from_hex(
    "08b3f481e3aaa0f1a09e30ed741d8ae4fcf5e095d5d00af600db18cb2c04b3edd03cc744a2888ae40caa232946c5e7e1",
  ),
)

///|
/// The standard generator of G1.
pub fn g1_generator() -> G1 {
  g1_gen
}

///|
/// The Zcash compressed encoding: 48 bytes. The bytes are the big-endian `x`
/// coordinate. The 3 top bits of byte 0 are flags: `0x80` is always set
/// (compressed form), `0x40` marks the point at infinity, and `0x20` is set
/// if `y` is above `p - y`. The point at infinity is `0xc0` and 47 zero bytes.
pub fn g1_compress(p : G1) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(48, b'\x00')
  match g1_to_affine(p) {
    None => out[0] = b'\xc0'
    Some((x, y)) => {
      fp_write_be48(x, out, 0)
      let flags = if fp_is_lex_largest(y) { 0xa0 } else { 0x80 }
      out[0] = (out[0].to_int() | flags).to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
/// Decode the Zcash compressed encoding of a point of G1.
///
/// The function refuses: a length other than 48 bytes; a clear compression
/// flag; an infinity flag with any other bit set outside the compression flag;
/// an `x` that is not below `p`; an `x` with no point on the curve; and a
/// point of the curve that is not in the subgroup of order `r`.
pub fn g1_uncompress(b : Bytes) -> Result[G1, String] {
  if b.length() != 48 {
    return Err("bls12_381 G1: encoding must have 48 bytes")
  }
  let b0 = b[0].to_int()
  if (b0 & 0x80) == 0 {
    return Err("bls12_381 G1: compression flag is not set")
  }
  if (b0 & 0x40) != 0 {
    if b0 != 0xc0 {
      return Err("bls12_381 G1: malformed encoding of the point at infinity")
    }
    for i = 1; i < 48; i = i + 1 {
      if b[i] != b'\x00' {
        return Err("bls12_381 G1: malformed encoding of the point at infinity")
      }
    }
    return Ok(g1_zero())
  }
  let sign = (b0 & 0x20) != 0
  let body : FixedArray[Byte] = FixedArray::make(48, b'\x00')
  for i = 0; i < 48; i = i + 1 {
    body[i] = b[i]
  }
  body[0] = (b0 & 0x1f).to_byte()
  let x = match fp_from_be48(Bytes::from_array(body), 0) {
    Some(x) => x
    None => return Err("bls12_381 G1: x coordinate is not below p")
  }
  let rhs = fp_add(fp_mul(fp_sq(x), x), g1_b)
  let y0 = match fp_sqrt(rhs) {
    Some(y) => y
    None => return Err("bls12_381 G1: x is not the coordinate of a curve point")
  }
  let y = if fp_is_lex_largest(y0) == sign { y0 } else { fp_neg(y0) }
  let p = g1_from_affine(x, y)
  if !g1_in_subgroup(p) {
    return Err("bls12_381 G1: point is not in the subgroup of order r")
  }
  Ok(p)
}
