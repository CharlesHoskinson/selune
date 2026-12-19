///|
/// The curve constant of `E2: y^2 = x^3 + 4 (1 + u)`.
let g2_b : Fp2 = { c0: fp_from_uint(4U), c1: fp_from_uint(4U) }

///|
let g2_gen : G2 = g2_from_affine(
  {
    c0: fp_from_hex(
      "024aa2b2f08f0a91260805272dc51051c6e47ad4fa403b02b4510b647ae3d1770bac0326a805bbefd48056c8c121bdb8",
    ),
    c1: fp_from_hex(
      "13e02b6052719f607dacd3a088274f65596bd0d09920b61ab5da61bbdc7f5049334cf11213945d57e5ac7d055d042b7e",
    ),
  },
  {
    c0: fp_from_hex(
      "0ce5d527727d6e118cc9cdc6da2e351aadfd9baa8cbdd3a76d429a695160d12c923ac9cc3baca289e193548608b82801",
    ),
    c1: fp_from_hex(
      "0606c4a02ea734cc32acd2b02bc28b99cb3e287e85a763af267492ab572e99ab3f370d275cec1da1aaa9075ff05f79be",
    ),
  },
)

///|
/// The standard generator of G2.
pub fn g2_generator() -> G2 {
  g2_gen
}

///|
/// The Zcash compressed encoding: 96 bytes. Bytes 0..47 are the big-endian
/// `c1` part of `x` and bytes 48..95 are the `c0` part. The 3 top bits of byte
/// 0 are flags: `0x80` is always set (compressed form), `0x40` marks the point
/// at infinity, and `0x20` is set if `y` is above `-y` in the order that
/// compares `c1` first. The point at infinity is `0xc0` and 95 zero bytes.
pub fn g2_compress(p : G2) -> Bytes {
  let out : FixedArray[Byte] = FixedArray::make(96, b'\x00')
  match g2_to_affine(p) {
    None => out[0] = b'\xc0'
    Some((x, y)) => {
      fp_write_be48(x.c1, out, 0)
      fp_write_be48(x.c0, out, 48)
      let flags = if fp2_is_lex_largest(y) { 0xa0 } else { 0x80 }
      out[0] = (out[0].to_int() | flags).to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
/// Decode the Zcash compressed encoding of a point of G2.
///
/// The function refuses: a length other than 96 bytes; a clear compression
/// flag; an infinity flag with any other bit set outside the compression flag;
/// a part of `x` that is not below `p`; an `x` with no point on the curve;
/// and a point of the curve that is not in the subgroup of order `r`.
pub fn g2_uncompress(b : Bytes) -> Result[G2, String] {
  if b.length() != 96 {
    return Err("bls12_381 G2: encoding must have 96 bytes")
  }
  let b0 = b[0].to_int()
  if (b0 & 0x80) == 0 {
    return Err("bls12_381 G2: compression flag is not set")
  }
  if (b0 & 0x40) != 0 {
    if b0 != 0xc0 {
      return Err("bls12_381 G2: malformed encoding of the point at infinity")
    }
    for i = 1; i < 96; i = i + 1 {
      if b[i] != b'\x00' {
        return Err("bls12_381 G2: malformed encoding of the point at infinity")
      }
    }
    return Ok(g2_zero())
  }
  let sign = (b0 & 0x20) != 0
  let body : FixedArray[Byte] = FixedArray::make(96, b'\x00')
  for i = 0; i < 96; i = i + 1 {
    body[i] = b[i]
  }
  body[0] = (b0 & 0x1f).to_byte()
  let bb = Bytes::from_array(body)
  let x1 = match fp_from_be48(bb, 0) {
    Some(v) => v
    None => return Err("bls12_381 G2: x coordinate is not below p")
  }
  let x0 = match fp_from_be48(bb, 48) {
    Some(v) => v
    None => return Err("bls12_381 G2: x coordinate is not below p")
  }
  let x : Fp2 = { c0: x0, c1: x1 }
  let rhs = fp2_add(fp2_mul(fp2_sq(x), x), g2_b)
  let y0 = match fp2_sqrt(rhs) {
    Some(y) => y
    None => return Err("bls12_381 G2: x is not the coordinate of a curve point")
  }
  let y = if fp2_is_lex_largest(y0) == sign { y0 } else { fp2_neg(y0) }
  let p = g2_from_affine(x, y)
  if !g2_in_subgroup(p) {
    return Err("bls12_381 G2: point is not in the subgroup of order r")
  }
  Ok(p)
}
