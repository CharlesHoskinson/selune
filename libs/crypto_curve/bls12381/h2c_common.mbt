///|
/// RFC 9380 section 5.3.1, `expand_message_xmd` with SHA-256.
///
/// The caller ensures that `dst` has at most 255 bytes and that
/// `len_in_bytes` is at most `255 * 32`. The package calls the function with
/// 128 and 256 only.
fn expand_message_xmd(msg : Bytes, dst : Bytes, len_in_bytes : Int) -> Bytes {
  let ell = (len_in_bytes + 31) / 32
  if ell > 255 || dst.length() > 255 {
    abort("bls12_381: expand_message_xmd parameters are out of range")
  }
  let dst_len = dst.length()
  // msg_prime = Z_pad (64) || msg || I2OSP(len, 2) || 0 || DST || len(DST)
  let m0 : FixedArray[Byte] = FixedArray::make(
    64 + msg.length() + 3 + dst_len + 1,
    b'\x00',
  )
  let mut pos = 64
  for i = 0; i < msg.length(); i = i + 1 {
    m0[pos] = msg[i]
    pos = pos + 1
  }
  m0[pos] = (len_in_bytes >> 8).to_byte()
  m0[pos + 1] = (len_in_bytes & 0xff).to_byte()
  m0[pos + 2] = b'\x00'
  pos = pos + 3
  for i = 0; i < dst_len; i = i + 1 {
    m0[pos] = dst[i]
    pos = pos + 1
  }
  m0[pos] = dst_len.to_byte()
  let b0 = sha256(Bytes::from_array(m0))
  // b_i = H(strxor(b_0, b_(i - 1)) || i || DST || len(DST)), with b_0 xor
  // omitted for i = 1.
  let out : FixedArray[Byte] = FixedArray::make(len_in_bytes, b'\x00')
  let block : FixedArray[Byte] = FixedArray::make(32 + 1 + dst_len + 1, b'\x00')
  for i = 0; i < dst_len; i = i + 1 {
    block[33 + i] = dst[i]
  }
  block[33 + dst_len] = dst_len.to_byte()
  let mut prev : Bytes = Bytes::make(32, b'\x00')
  for i = 1; i <= ell; i = i + 1 {
    for j = 0; j < 32; j = j + 1 {
      block[j] = if i == 1 { b0[j] } else { b0[j] ^ prev[j] }
    }
    block[32] = i.to_byte()
    prev = sha256(Bytes::from_array(block))
    for j = 0; j < 32; j = j + 1 {
      let k = 32 * (i - 1) + j
      if k < len_in_bytes {
        out[k] = prev[j]
      }
    }
  }
  Bytes::from_array(out)
}

///|
/// The field element `OS2IP(b[off .. off + 64]) mod p`.
///
/// The integer is `hi * 2^384 + lo` with `hi` below `2^128` and `lo` below
/// `2^384`. `fp_from_raw` reduces each part. As an element, `2^384` is `R`,
/// and its Montgomery form is `fp_r2`.
fn fp_from_be64(b : Bytes, off : Int) -> Fp {
  let hi : FixedArray[UInt] = FixedArray::make(12, 0U)
  for i = 0; i < 4; i = i + 1 {
    let k = off + 12 - 4 * i
    hi[i] = (b[k].to_uint() << 24) |
      (b[k + 1].to_uint() << 16) |
      (b[k + 2].to_uint() << 8) |
      b[k + 3].to_uint()
  }
  let lo = limbs_from_be48(b, off + 16)
  fp_add(fp_mul(fp_from_raw(hi), fp_r2), fp_from_raw(lo))
}

///|
/// RFC 9380 section 5.2, `hash_to_field` with `count = 2`, `m = 1`, `L = 64`.
fn g1_hash_to_field(msg : Bytes, dst : Bytes) -> (Fp, Fp) {
  let u = expand_message_xmd(msg, dst, 128)
  (fp_from_be64(u, 0), fp_from_be64(u, 64))
}

///|
/// RFC 9380 section 5.2, `hash_to_field` with `count = 2`, `m = 2`, `L = 64`.
fn g2_hash_to_field(msg : Bytes, dst : Bytes) -> (Fp2, Fp2) {
  let u = expand_message_xmd(msg, dst, 256)
  (
    { c0: fp_from_be64(u, 0), c1: fp_from_be64(u, 64) },
    { c0: fp_from_be64(u, 128), c1: fp_from_be64(u, 192) },
  )
}

///|
fn fp_table(hex : FixedArray[String]) -> FixedArray[Fp] {
  let out : FixedArray[Fp] = FixedArray::make(hex.length(), fp_zero)
  for i = 0; i < hex.length(); i = i + 1 {
    out[i] = fp_from_hex(hex[i])
  }
  out
}

///|
fn fp2_table(hex : FixedArray[(String, String)]) -> FixedArray[Fp2] {
  let out : FixedArray[Fp2] = FixedArray::make(hex.length(), fp2_zero)
  for i = 0; i < hex.length(); i = i + 1 {
    let (c0, c1) = hex[i]
    out[i] = { c0: fp_from_hex(c0), c1: fp_from_hex(c1) }
  }
  out
}

// Parameters of the suite BLS12381G1_XMD:SHA-256_SSWU_RO_ (RFC 9380, 8.8.1).

///|
/// `A'` of the curve `E1': y^2 = x^3 + A' x + B'`, which is 11-isogenous to E.
let g1_sswu_a : Fp = fp_from_hex(
  "144698a3b8e9433d693a02c96d4982b0ea985383ee66a8d8e8981aefd881ac98936f8da0e0f97f5cf428082d584c1d",
)

///|
let g1_sswu_b : Fp = fp_from_hex(
  "12e2908d11688030018b12e8753eee3b2016c1f0f24f4070a0b9c14fcef35ef55a23215a316ceaa5d1cc48e98e172be0",
)

///|
/// `Z = 11`.
let g1_sswu_z : Fp = fp_from_uint(11U)

///|
let g1_iso_xnum : FixedArray[Fp] = fp_table(iso1_xnum_hex)

///|
let g1_iso_xden : FixedArray[Fp] = fp_table(iso1_xden_hex)

///|
let g1_iso_ynum : FixedArray[Fp] = fp_table(iso1_ynum_hex)

///|
let g1_iso_yden : FixedArray[Fp] = fp_table(iso1_yden_hex)

///|
/// Multiply by `h_eff = 1 - x = z + 1 = 0xd201000000010001`. The result is
/// in G1 for every point of the curve.
fn g1_clear_cofactor(p : G1) -> G1 {
  g1_add(g1_mul_z(p), p)
}

// Parameters of the suite BLS12381G2_XMD:SHA-256_SSWU_RO_ (RFC 9380, 8.8.2).

///|
/// `A' = 240 u` of the curve `E2'`, which is 3-isogenous to E2.
let g2_sswu_a : Fp2 = { c0: fp_zero, c1: fp_from_uint(240U) }

///|
/// `B' = 1012 (1 + u)`.
let g2_sswu_b : Fp2 = { c0: fp_from_uint(1012U), c1: fp_from_uint(1012U) }

///|
/// `Z = -(2 + u)`.
let g2_sswu_z : Fp2 = fp2_neg({ c0: fp_from_uint(2U), c1: fp_one })

///|
let g2_iso_xnum : FixedArray[Fp2] = fp2_table(iso2_xnum_hex)

///|
let g2_iso_xden : FixedArray[Fp2] = fp2_table(iso2_xden_hex)

///|
let g2_iso_ynum : FixedArray[Fp2] = fp2_table(iso2_ynum_hex)

///|
let g2_iso_yden : FixedArray[Fp2] = fp2_table(iso2_yden_hex)

///|
/// `1 / xi^((p - 1) / 3)`: the `x` constant of the endomorphism `psi`.
let g2_psi_cx : Fp2 = fp2_inv(fp12_frob_gamma[2])

///|
/// `1 / xi^((p - 1) / 2)`: the `y` constant of the endomorphism `psi`.
let g2_psi_cy : Fp2 = fp2_inv(fp12_frob_gamma[3])

///|
/// The endomorphism `psi` of E2 (RFC 9380, appendix G.3): the Frobenius map
/// of E, moved to E2 through the twist. In Jacobian coordinates it is
/// `(conj(X) cx, conj(Y) cy, conj(Z))`.
fn g2_psi(p : G2) -> G2 {
  {
    x: fp2_mul(fp2_conj(p.x), g2_psi_cx),
    y: fp2_mul(fp2_conj(p.y), g2_psi_cy),
    z: fp2_conj(p.z),
  }
}

///|
/// `[x] p` for the negative curve parameter `x`.
fn g2_mul_x(p : G2) -> G2 {
  g2_neg(g2_mul_z(p))
}

///|
/// RFC 9380 appendix G.3, `clear_cofactor_bls12381_g2` (Budroni and Pintore):
/// `[x^2 - x - 1] P + [x - 1] psi(P) + psi(psi([2] P))`. The result equals
/// `[h_eff] P` and is in G2 for every point of the curve.
fn g2_clear_cofactor(p : G2) -> G2 {
  let t1 = g2_mul_x(p)
  let t2 = g2_psi(p)
  let t3 = g2_sub(g2_psi(g2_psi(g2_double(p))), t2)
  let t2b = g2_mul_x(g2_add(t1, t2))
  g2_sub(g2_sub(g2_add(t3, t2b), t1), p)
}

///|
fn g2_sub(p : G2, q : G2) -> G2 {
  g2_add(p, g2_neg(q))
}
