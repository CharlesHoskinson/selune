///|
/// Whitebox group-law, SEC 1 v2.0 rejection, and 16/16 frozen OpenSSL 3.6.5
/// pubkey parity tests for `libs/crypto_curve` (`ECDSA-005`, `ECDSA-006`, `ECDSA-007`).

///|
fn bytes_to_hex_curve(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=src.length() * 2)
  for i = 0; i < src.length(); i = i + 1 {
    let b = src[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
fn hex_nibble_curve(c : Char) -> Int {
  let v = c.to_int()
  if v >= 48 && v <= 57 {
    v - 48
  } else if v >= 97 && v <= 102 {
    v - 87
  } else {
    abort("invalid hex char")
  }
}

///|
fn hex_to_bytes_curve(hex : String) -> Bytes {
  let n = hex.length() / 2
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    let hi = hex_nibble_curve(hex.get_char(i * 2).unwrap())
    let lo = hex_nibble_curve(hex.get_char(i * 2 + 1).unwrap())
    out[i] = ((hi << 4) | lo).to_byte()
  }
  Bytes::from_array(out)
}

///|
test "frozen-corpus parity: all 10 secp256k1 pubkeys match OpenSSL 3.6.5 bit-for-bit" {
  // Exact 10 vectors from examples/oracles/ecdsa/frozen-corpus.json
  let vectors : Array[(String, String, String, String)] = [
    (
      "k1-priv1-sample",
      "0000000000000000000000000000000000000000000000000000000000000001",
      "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    ),
    (
      "k1-priv1-test",
      "0000000000000000000000000000000000000000000000000000000000000001",
      "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    ),
    (
      "k1-priv1-empty",
      "0000000000000000000000000000000000000000000000000000000000000001",
      "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
    ),
    (
      "k1-nminus1-sample",
      "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140",
      "0379be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
      "0479be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798b7c52588d95c3b9aa25b0403f1eef75702e84bb7597aabe663b82f6f04ef2777",
    ),
    (
      "k1-rfc-seed-sample",
      "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
      "042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085",
    ),
    (
      "k1-rfc-seed-test",
      "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645",
      "042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085",
    ),
    (
      "k1-cip49-tx",
      "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
      "03580567531f710747180a50c4505d3fa4b7f5f76077646d1558badf4cc51aa7c8",
      "04580567531f710747180a50c4505d3fa4b7f5f76077646d1558badf4cc51aa7c8493b1aee19ad07c23cfe552a955c4c0ff026711814f1c7d2388fd6df2845a789",
    ),
    (
      "k1-high-bit-priv",
      "8000000000000000000000000000000000000000000000000000000000000001",
      "02885f71c4561e1733119c66fce72d2209771e096a8305ff8fd36a405afbcbbe10",
      "04885f71c4561e1733119c66fce72d2209771e096a8305ff8fd36a405afbcbbe100887d9db657cf382a6fef4f8269fe0f754c3c33a0c5c87b8f4d006db0392d260",
    ),
    (
      "k1-half-n-priv",
      "7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0",
      "0300000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c63",
      "0400000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c633f3979bf72ae8202983dc989aec7f2ff2ed91bdd69ce02fc0700ca100e59ddf3",
    ),
    (
      "k1-max-carry",
      "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd036413f",
      "03c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5",
      "04c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5e51e970159c23cc65c3a7be6b99315110809cd9acd992f1edc9bce55af301705",
    ),
  ]

  assert_eq(vectors.length(), 10)
  for v in vectors {
    let (_id, priv_hex, exp_comp, exp_uncomp) = v
    let priv_bytes = hex_to_bytes_curve(priv_hex)
    let sk = @field.SecretScalarSecp256k1::from_be_bytes(priv_bytes).unwrap()
    let q_ct = scalar_mul_base_ct_secp256k1(sk).to_affine().unwrap()
    let fn_k = @field.FnSecp256k1::from_be_bytes(priv_bytes).unwrap()
    let q_pub = scalar_mul_base_public_secp256k1(fn_k).to_affine().unwrap()
    assert_eq(q_ct, q_pub)
    assert_eq(bytes_to_hex_curve(q_ct.to_sec1_compressed()), exp_comp)
    assert_eq(bytes_to_hex_curve(q_ct.to_sec1_uncompressed()), exp_uncomp)
    // SEC 1 compressed & uncompressed decode roundtrip
    assert_eq(
      AffinePointSecp256k1::from_sec1_bytes(hex_to_bytes_curve(exp_comp)),
      Ok(q_ct),
    )
    assert_eq(
      AffinePointSecp256k1::from_sec1_bytes(hex_to_bytes_curve(exp_uncomp)),
      Ok(q_ct),
    )
  }
}

///|
test "frozen-corpus parity: all 6 P-256 pubkeys match OpenSSL 3.6.5 bit-for-bit" {
  // Exact 6 vectors from examples/oracles/ecdsa/frozen-corpus.json
  let vectors : Array[(String, String, String, String)] = [
    (
      "p256-rfc6979-a25-sample",
      "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
      "0460fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb67903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299",
    ),
    (
      "p256-rfc6979-a25-test",
      "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
      "0460fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb67903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299",
    ),
    (
      "p256-priv1-empty",
      "0000000000000000000000000000000000000000000000000000000000000001",
      "036b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
      "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c2964fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
    ),
    (
      "p256-nminus1-sample",
      "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632550",
      "026b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
      "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296b01cbd1c01e58065711814b583f061e9d431cca994cea1313449bf97c840ae0a",
    ),
    (
      "p256-fips-custody",
      "1f2e3d4c5b6a798897a6b5c4d3e2f1000112233445566778899aabbccddeeff0",
      "03f87cfddcb8d7434d2f23210c28675a4a278e3318b43bafe30a57de683c0a28e2",
      "04f87cfddcb8d7434d2f23210c28675a4a278e3318b43bafe30a57de683c0a28e22159a5abf96848abe655a7b8e5ac6c244eb7be2a6555967d4490b72613f66ed7",
    ),
    (
      "p256-half-n",
      "7fffffff800000007fffffffffffffffde737d56d38bcf4279dce5617e3192a8",
      "022afa386b3f2bdcdb83f4d83f8fa3874d7b74dcb454bd644fdd6bf3d1f2da8db6",
      "042afa386b3f2bdcdb83f4d83f8fa3874d7b74dcb454bd644fdd6bf3d1f2da8db672184be1caa8563462b536f10852d665ae8a64fdf1eb8d4c946ad589796f729c",
    ),
  ]

  assert_eq(vectors.length(), 6)
  for v in vectors {
    let (_id, priv_hex, exp_comp, exp_uncomp) = v
    let priv_bytes = hex_to_bytes_curve(priv_hex)
    let sk = @field.SecretScalarP256::from_be_bytes(priv_bytes).unwrap()
    let q_ct = scalar_mul_base_ct_p256(sk).to_affine().unwrap()
    let fn_k = @field.FnP256::from_be_bytes(priv_bytes).unwrap()
    let q_pub = scalar_mul_base_public_p256(fn_k).to_affine().unwrap()
    assert_eq(q_ct, q_pub)
    assert_eq(bytes_to_hex_curve(q_ct.to_sec1_compressed()), exp_comp)
    assert_eq(bytes_to_hex_curve(q_ct.to_sec1_uncompressed()), exp_uncomp)
    // SEC 1 compressed & uncompressed decode roundtrip
    assert_eq(
      AffinePointP256::from_sec1_bytes(hex_to_bytes_curve(exp_comp)),
      Ok(q_ct),
    )
    assert_eq(
      AffinePointP256::from_sec1_bytes(hex_to_bytes_curve(exp_uncomp)),
      Ok(q_ct),
    )
  }
}

///|
test "ECDSA-005: secp256k1 complete RCB Alg 7/8/9 group axioms, scaling, and linear comb" {
  assert_eq(secp256k1_b().add(secp256k1_b()).add(secp256k1_b()), secp256k1_b3())
  let o = ProjectivePointSecp256k1::identity()
  let g_aff = generator_secp256k1()
  let g = ProjectivePointSecp256k1::generator()
  let neg_g = g.neg()

  // Identity laws & Z == 0 guard on to_affine()
  assert_true(o.is_identity())
  assert_eq(o.to_affine(), None)
  assert_eq(o.add(o), o)
  assert_eq(o.double(), o)
  assert_eq(o.add(g), g)
  assert_eq(g.add(o), g)
  assert_eq(o.add_mixed(g_aff), g)

  // Inverse & order laws: [n - 1]G == -G, [n]G == O, [0]G == O
  assert_eq(g.add(neg_g), o)
  assert_eq(g.add(neg_g).to_affine(), None)
  assert_eq(g.add_mixed(g_aff.neg()), o)
  assert_eq(scalar_mul_base_public_secp256k1(@field.FnSecp256k1::zero()), o)
  let n_minus_1 = @field.FnSecp256k1::one().neg()
  let p_nm1 = scalar_mul_base_public_secp256k1(n_minus_1)
  assert_eq(p_nm1, neg_g)
  assert_eq(p_nm1.add(g), o)
  assert_eq(p_nm1.add(g).to_affine(), None)

  // Doubling & mixed-add completeness including P == Q and nontrivial projective scaling
  let g2_add = g.add(g)
  let g2_dbl = g.double()
  let g2_mix = g.add_mixed(g_aff)
  assert_eq(g2_add, g2_dbl)
  assert_eq(g2_mix, g2_dbl)
  let lam = @field.FpSecp256k1::from_u64(123456789UL)
  let g_scaled : ProjectivePointSecp256k1 = {
    x: g_aff.x.mul(lam),
    y: g_aff.y.mul(lam),
    z: lam,
  }
  assert_eq(g_scaled, g)
  assert_eq(g_scaled.to_affine(), Some(g_aff))
  assert_eq(g_scaled.add(g), g2_dbl)
  assert_eq(g_scaled.double(), g2_dbl)
  assert_eq(g_scaled.add(g_scaled.neg()), o)
  assert_eq(g_scaled.add_mixed(g_aff), g2_dbl)
  assert_eq(g_scaled.add_mixed(g_aff.neg()), o)

  // Verify linear combination [u1]G + [u2]Q
  let d = @field.FnSecp256k1::from_u64(23UL)
  let q = scalar_mul_base_public_secp256k1(d).to_affine().unwrap()
  let u1 = @field.FnSecp256k1::from_u64(17UL)
  let u2 = @field.FnSecp256k1::from_u64(31UL)
  let expected = scalar_mul_base_public_secp256k1(u1.add(u2.mul(d)))
  assert_eq(verify_linear_comb_secp256k1(u1, u2, q), expected)
  // Corner cases: u1 = 0, and cancellation to O
  assert_eq(
    verify_linear_comb_secp256k1(@field.FnSecp256k1::zero(), @field.FnSecp256k1::one(), q).to_affine(),
    Some(q),
  )
  assert_eq(
    verify_linear_comb_secp256k1(
      @field.FnSecp256k1::from_u64(8UL),
      @field.FnSecp256k1::from_u64(8UL),
      g_aff.neg(),
    ),
    o,
  )
}

///|
test "ECDSA-005: P-256 complete RCB Alg 4/5/6 group axioms, scaling, and linear comb" {
  assert_eq(p256_b().add(p256_b()).add(p256_b()), p256_b3())
  let o = ProjectivePointP256::identity()
  let g_aff = generator_p256()
  let g = ProjectivePointP256::generator()
  let neg_g = g.neg()

  // Identity laws & Z == 0 guard on to_affine()
  assert_true(o.is_identity())
  assert_eq(o.to_affine(), None)
  assert_eq(o.add(o), o)
  assert_eq(o.double(), o)
  assert_eq(o.add(g), g)
  assert_eq(g.add(o), g)
  assert_eq(o.add_mixed(g_aff), g)

  // Inverse & order laws: [n - 1]G == -G, [n]G == O, [0]G == O
  assert_eq(g.add(neg_g), o)
  assert_eq(g.add(neg_g).to_affine(), None)
  assert_eq(g.add_mixed(g_aff.neg()), o)
  assert_eq(scalar_mul_base_public_p256(@field.FnP256::zero()), o)
  let n_minus_1 = @field.FnP256::one().neg()
  let p_nm1 = scalar_mul_base_public_p256(n_minus_1)
  assert_eq(p_nm1, neg_g)
  assert_eq(p_nm1.add(g), o)
  assert_eq(p_nm1.add(g).to_affine(), None)

  // Doubling & mixed-add completeness + nontrivial projective scaling
  let g2_add = g.add(g)
  let g2_dbl = g.double()
  let g2_mix = g.add_mixed(g_aff)
  assert_eq(g2_add, g2_dbl)
  assert_eq(g2_mix, g2_dbl)
  let lam = @field.FpP256::from_u64(987654321UL)
  let g_scaled : ProjectivePointP256 = {
    x: g_aff.x.mul(lam),
    y: g_aff.y.mul(lam),
    z: lam,
  }
  assert_eq(g_scaled, g)
  assert_eq(g_scaled.to_affine(), Some(g_aff))
  assert_eq(g_scaled.add(g), g2_dbl)
  assert_eq(g_scaled.double(), g2_dbl)
  assert_eq(g_scaled.add(g_scaled.neg()), o)
  assert_eq(g_scaled.add_mixed(g_aff), g2_dbl)
  assert_eq(g_scaled.add_mixed(g_aff.neg()), o)

  // Verify linear combination [u1]G + [u2]Q
  let d = @field.FnP256::from_u64(29UL)
  let q = scalar_mul_base_public_p256(d).to_affine().unwrap()
  let u1 = @field.FnP256::from_u64(19UL)
  let u2 = @field.FnP256::from_u64(41UL)
  let expected = scalar_mul_base_public_p256(u1.add(u2.mul(d)))
  assert_eq(verify_linear_comb_p256(u1, u2, q), expected)
  assert_eq(
    verify_linear_comb_p256(
      @field.FnP256::from_u64(11UL),
      @field.FnP256::from_u64(11UL),
      g_aff.neg(),
    ),
    o,
  )
}

///|
test "ECDSA-006: SEC 1 strict rejections (0x00, 0x06/0x07, x=p, off-curve, twist, lengths)" {
  // Helper to prepend 1 tag byte to 32-byte payload
  let tag33 = fn(tag : Byte, x_bytes : Bytes) -> Bytes {
    let out = FixedArray::make(33, b'\x00')
    out[0] = tag
    for i = 0; i < 32; i = i + 1 {
      out[1 + i] = x_bytes[i]
    }
    Bytes::from_array(out)
  }
  let tag65 = fn(tag : Byte, x_bytes : Bytes, y_bytes : Bytes) -> Bytes {
    let out = FixedArray::make(65, b'\x00')
    out[0] = tag
    for i = 0; i < 32; i = i + 1 {
      out[1 + i] = x_bytes[i]
      out[33 + i] = y_bytes[i]
    }
    Bytes::from_array(out)
  }

  // ---- secp256k1 rejections ----
  let kg = generator_secp256k1()
  let kg_x = kg.x.to_be_bytes()
  let kg_y = kg.y.to_be_bytes()
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(b""),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(b"\x00"),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(tag33(b'\x00', kg_x)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // Hybrid 0x06 / 0x07 rejected
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(tag65(b'\x06', kg_x, kg_y)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(tag65(b'\x07', kg_x, kg_y)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // x == p and y == p rejected
  let kp_bytes = @field.secp256k1_p().to_be_bytes()
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(tag33(b'\x02', kp_bytes)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(tag65(b'\x04', kp_bytes, kg_y)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(tag65(b'\x04', kg_x, kp_bytes)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // Off-curve uncompressed (Gx, Gy + 1) rejected
  let bad_ky = kg.y.add(@field.FpSecp256k1::one()).to_be_bytes()
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(tag65(b'\x04', kg_x, bad_ky)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // Trailing & short lengths
  let k_comp = kg.to_sec1_compressed()
  let k_comp_trail = FixedArray::make(34, b'\x00')
  for i = 0; i < 33; i = i + 1 {
    k_comp_trail[i] = k_comp[i]
  }
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(Bytes::from_array(k_comp_trail)),
    Err(@crypto_types.ProtocolErrorCode::TrailingBytes),
  )
  assert_eq(
    AffinePointSecp256k1::from_sec1_bytes(slice_bytes(k_comp, 0, 32)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  // Quadratic twist / non-residue x on secp256k1 (x = 5 => 5^3 + 7 = 132 is QNR mod p, or search small x)
  let mut found_k1_twist = false
  for cand = 0UL; cand < 32UL; cand = cand + 1UL {
    let x = @field.FpSecp256k1::from_u64(cand)
    if secp256k1_rhs(x).sqrt_opt() == None {
      found_k1_twist = true
      assert_eq(
        AffinePointSecp256k1::from_sec1_bytes(tag33(b'\x02', x.to_be_bytes())),
        Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
      )
      assert_eq(
        AffinePointSecp256k1::from_sec1_bytes(tag33(b'\x03', x.to_be_bytes())),
        Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
      )
    }
  }
  assert_true(found_k1_twist)

  // ---- P-256 rejections ----
  let pg = generator_p256()
  let pg_x = pg.x.to_be_bytes()
  let pg_y = pg.y.to_be_bytes()
  assert_eq(
    AffinePointP256::from_sec1_bytes(b"\x00"),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointP256::from_sec1_bytes(tag65(b'\x06', pg_x, pg_y)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointP256::from_sec1_bytes(tag65(b'\x07', pg_x, pg_y)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  let pp_bytes = @field.p256_p().to_be_bytes()
  assert_eq(
    AffinePointP256::from_sec1_bytes(tag33(b'\x02', pp_bytes)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointP256::from_sec1_bytes(tag65(b'\x04', pg_x, pp_bytes)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  let bad_py = pg.y.add(@field.FpP256::one()).to_be_bytes()
  assert_eq(
    AffinePointP256::from_sec1_bytes(tag65(b'\x04', pg_x, bad_py)),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  let p_uncomp = pg.to_sec1_uncompressed()
  let p_uncomp_trail = FixedArray::make(66, b'\x00')
  for i = 0; i < 65; i = i + 1 {
    p_uncomp_trail[i] = p_uncomp[i]
  }
  assert_eq(
    AffinePointP256::from_sec1_bytes(Bytes::from_array(p_uncomp_trail)),
    Err(@crypto_types.ProtocolErrorCode::TrailingBytes),
  )
  // Quadratic twist / non-residue x on P-256
  let mut found_p256_twist = false
  for cand = 0UL; cand < 32UL; cand = cand + 1UL {
    let x = @field.FpP256::from_u64(cand)
    if p256_rhs(x).sqrt_opt() == None {
      found_p256_twist = true
      assert_eq(
        AffinePointP256::from_sec1_bytes(tag33(b'\x02', x.to_be_bytes())),
        Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
      )
      assert_eq(
        AffinePointP256::from_sec1_bytes(tag33(b'\x03', x.to_be_bytes())),
        Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
      )
    }
  }
  assert_true(found_p256_twist)
}

///|
fn hc_curve_next_u64(state : FixedArray[UInt64]) -> UInt64 {
  let z0 = state[0] + 0x9E37_79B9_7F4A_7C15UL
  state[0] = z0
  let mut z = z0
  z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
  z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
  z ^ (z >> 31)
}

///|
fn hc_curve_rand_u256_below(
  state : FixedArray[UInt64],
  bound : @core.U256,
) -> @core.U256 {
  let l0 = hc_curve_next_u64(state)
  let l1 = hc_curve_next_u64(state)
  let l2 = hc_curve_next_u64(state)
  let l3 = hc_curve_next_u64(state)
  let mut u = @core.U256::from_limbs(l0, l1, l2, l3)
  while !@core.ct_lt_u256(u, bound).to_bool() {
    u = u.sbb(bound, 0UL).value
  }
  u
}

///|
/// Independent naive double-and-add RCB reference for secp256k1 (zero precomp/Comb/GLV).
fn ref_mul_rcb_secp256k1(
  k_u : @core.U256,
  base : ProjectivePointSecp256k1,
) -> ProjectivePointSecp256k1 {
  let mut acc = ProjectivePointSecp256k1::identity()
  for limb_i = 3; limb_i >= 0; limb_i = limb_i - 1 {
    let limb = match limb_i {
      0 => k_u.l0
      1 => k_u.l1
      2 => k_u.l2
      _ => k_u.l3
    }
    for bit = 63; bit >= 0; bit = bit - 1 {
      acc = acc.double()
      if ((limb >> bit) & 1UL) == 1UL {
        acc = acc.add(base)
      }
    }
  }
  acc
}

///|
/// Independent naive double-and-add RCB reference for P-256 (zero precomp/Comb).
fn ref_mul_rcb_p256(
  k_u : @core.U256,
  base : ProjectivePointP256,
) -> ProjectivePointP256 {
  let mut acc = ProjectivePointP256::identity()
  for limb_i = 3; limb_i >= 0; limb_i = limb_i - 1 {
    let limb = match limb_i {
      0 => k_u.l0
      1 => k_u.l1
      2 => k_u.l2
      _ => k_u.l3
    }
    for bit = 63; bit >= 0; bit = bit - 1 {
      acc = acc.double()
      if ((limb >> bit) & 1UL) == 1UL {
        acc = acc.add(base)
      }
    }
  }
  acc
}

///|
test "RUNG2-GLV: secp256k1 GLV decomposition exact identity & <2^128 bound on 10,000+ scalars" {
  let n = @field.secp256k1_n()
  let half_n = @field.secp256k1_half_n()
  let edges : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    @core.U256::from_u64(0xFFFF_FFFF_FFFF_FFFFUL),
    @core.U256::from_limbs(0UL, 0UL, 1UL, 0UL),
    @core.U256::from_limbs(0xFFFF_FFFF_FFFF_FFFFUL, 0xFFFF_FFFF_FFFF_FFFFUL, 0UL, 0UL),
    @core.U256::from_limbs(1UL, 0UL, 1UL, 0UL),
    half_n,
    half_n.adc(@core.U256::one(), 0UL).value,
    n.sbb(@core.U256::one(), 0UL).value,
    n.sbb(@core.U256::from_u64(2UL), 0UL).value,
    k_secp_glv_lam.to_u256(),
    k_secp_glv_lam.mul(k_secp_glv_lam).to_u256(),
    k_secp_glv_mb1.to_u256(),
    k_secp_glv_b2.to_u256(),
  ]
  for u in edges {
    let k = @field.FnSecp256k1::from_u256_checked(u).unwrap()
    let (neg1, abs1, neg2, abs2) = glv_split_secp256k1(k)
    assert_eq(abs1.l2, 0UL)
    assert_eq(abs1.l3, 0UL)
    assert_eq(abs2.l2, 0UL)
    assert_eq(abs2.l3, 0UL)
    let f1 = @field.FnSecp256k1::from_u256_checked(abs1).unwrap()
    let f2 = @field.FnSecp256k1::from_u256_checked(abs2).unwrap()
    let s1 = if neg1 { f1.neg() } else { f1 }
    let s2 = if neg2 { f2.neg() } else { f2 }
    assert_eq(s1.add(s2.mul(k_secp_glv_lam)), k)
  }

  let rng : FixedArray[UInt64] = [0x6C76_5370_6C69_7431UL]
  for _i = 0; _i < 10000; _i = _i + 1 {
    let u = hc_curve_rand_u256_below(rng, n)
    let k = @field.FnSecp256k1::from_u256_checked(u).unwrap()
    let (neg1, abs1, neg2, abs2) = glv_split_secp256k1(k)
    assert_eq(abs1.l2, 0UL)
    assert_eq(abs1.l3, 0UL)
    assert_eq(abs2.l2, 0UL)
    assert_eq(abs2.l3, 0UL)
    let f1 = @field.FnSecp256k1::from_u256_checked(abs1).unwrap()
    let f2 = @field.FnSecp256k1::from_u256_checked(abs2).unwrap()
    let s1 = if neg1 { f1.neg() } else { f1 }
    let s2 = if neg2 { f2.neg() } else { f2 }
    assert_eq(s1.add(s2.mul(k_secp_glv_lam)), k)
  }

  // Verify endomorphism phi(P) = (beta * P.x, P.y) == [lambda]P on G and 13*G
  let g = generator_secp256k1()
  let beta_fp = @field.fe9_secp_to_fp(k_secp_beta_fe9)
  let phi_g = AffinePointSecp256k1::from_coords_checked(g.x().mul(beta_fp), g.y()).unwrap()
  let lam_g = scalar_mul_base_public_secp256k1(k_secp_glv_lam).to_affine().unwrap()
  assert_eq(phi_g, lam_g)
}

///|
test "RUNG3-COMB: secp256k1 & P-256 CT Comb == public Comb == naive RCB double-and-add" {
  let rng : FixedArray[UInt64] = [0x436F_6D62_5465_7374UL]

  // secp256k1
  let sn = @field.secp256k1_n()
  let g_k1 = ProjectivePointSecp256k1::generator()
  let k1_scalars : Array[@core.U256] = [
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    @core.U256::from_u64(15UL),
    @core.U256::from_u64(16UL),
    @core.U256::from_u64(17UL),
    @core.U256::from_u64(0xFFFFUL),
    @core.U256::from_u64(0x1_0000UL),
    @core.U256::from_u64(0x1_0001UL),
    @core.U256::from_limbs(0UL, 1UL, 0UL, 0UL),
    @core.U256::from_limbs(0UL, 0UL, 1UL, 0UL),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 1UL),
    @field.secp256k1_half_n(),
    sn.sbb(@core.U256::from_u64(2UL), 0UL).value,
    sn.sbb(@core.U256::one(), 0UL).value,
  ]
  for _i = 0; _i < 12; _i = _i + 1 {
    let v = hc_curve_rand_u256_below(rng, sn)
    if !@core.ct_is_zero_u256(v).to_bool() {
      k1_scalars.push(v)
    }
  }
  for u in k1_scalars {
    let fn_k = @field.FnSecp256k1::from_u256_checked(u).unwrap()
    let sk = @field.SecretScalarSecp256k1::from_nonzero(fn_k.to_nonzero().unwrap())
    let p_ct = scalar_mul_base_ct_secp256k1(sk)
    let p_pub = scalar_mul_base_public_secp256k1(fn_k)
    let p_ref = ref_mul_rcb_secp256k1(u, g_k1)
    assert_eq(p_ct, p_pub)
    assert_eq(p_ct, p_ref)
  }

  // P-256
  let pn = @field.p256_n()
  let g_p2 = ProjectivePointP256::generator()
  let p2_scalars : Array[@core.U256] = [
    @core.U256::one(),
    @core.U256::from_u64(2UL),
    @core.U256::from_u64(3UL),
    @core.U256::from_u64(15UL),
    @core.U256::from_u64(16UL),
    @core.U256::from_u64(17UL),
    @core.U256::from_u64(0xFFFFUL),
    @core.U256::from_u64(0x1_0000UL),
    @core.U256::from_limbs(0UL, 1UL, 0UL, 0UL),
    @core.U256::from_limbs(0UL, 0UL, 1UL, 0UL),
    @core.U256::from_limbs(0UL, 0UL, 0UL, 1UL),
    @field.p256_half_n(),
    pn.sbb(@core.U256::from_u64(2UL), 0UL).value,
    pn.sbb(@core.U256::one(), 0UL).value,
  ]
  for _i = 0; _i < 12; _i = _i + 1 {
    let v = hc_curve_rand_u256_below(rng, pn)
    if !@core.ct_is_zero_u256(v).to_bool() {
      p2_scalars.push(v)
    }
  }
  for u in p2_scalars {
    let fn_k = @field.FnP256::from_u256_checked(u).unwrap()
    let sk = @field.SecretScalarP256::from_nonzero(fn_k.to_nonzero().unwrap())
    let p_ct = scalar_mul_base_ct_p256(sk)
    let p_pub = scalar_mul_base_public_p256(fn_k)
    let p_ref = ref_mul_rcb_p256(u, g_p2)
    assert_eq(p_ct, p_pub)
    assert_eq(p_ct, p_ref)
  }
}

///|
test "RUNG2+4: Joint Straus wNAF & inversion-free verify_x_matches_r including r+n<p boundaries" {
  let rng : FixedArray[UInt64] = [0x5665_7269_6679_5831UL]

  // --- secp256k1 ---
  let sn = @field.secp256k1_n()
  let sp = @field.secp256k1_p()
  let d_k1 = @field.FnSecp256k1::from_u256_checked(
    hc_curve_rand_u256_below(rng, sn),
  ).unwrap()
  let q_k1 = scalar_mul_base_public_secp256k1(d_k1).to_affine().unwrap()
  // Corner cases: (0,0), (0,1), (1,0), exact cancellation -> O, doubling collision (u1 == u2*d)
  assert_true(
    verify_linear_comb_secp256k1(
      @field.FnSecp256k1::zero(),
      @field.FnSecp256k1::zero(),
      q_k1,
    ).is_identity(),
  )
  assert_eq(
    verify_linear_comb_secp256k1(
      @field.FnSecp256k1::zero(),
      @field.FnSecp256k1::one(),
      q_k1,
    ).to_affine(),
    Some(q_k1),
  )
  assert_eq(
    verify_linear_comb_secp256k1(
      @field.FnSecp256k1::one(),
      @field.FnSecp256k1::zero(),
      q_k1,
    ).to_affine(),
    Some(generator_secp256k1()),
  )
  let u2_c = @field.FnSecp256k1::from_u64(19UL)
  let u1_cancel = u2_c.mul(d_k1).neg()
  let r_one_k1 = @field.NonZeroScalarSecp256k1::from_u256_checked(@core.U256::one()).unwrap()
  assert_eq(
    verify_x_matches_r_secp256k1(u1_cancel, u2_c, q_k1, r_one_k1),
    InfinityResult,
  )
  let u1_same = u2_c.mul(d_k1)
  assert_eq(
    verify_linear_comb_secp256k1(u1_same, u2_c, q_k1),
    scalar_mul_base_public_secp256k1(u1_same.add(u1_same)),
  )

  for _i = 0; _i < 25; _i = _i + 1 {
    let u1 = @field.FnSecp256k1::from_u256_checked(
      hc_curve_rand_u256_below(rng, sn),
    ).unwrap()
    let u2 = @field.FnSecp256k1::from_u256_checked(
      hc_curve_rand_u256_below(rng, sn),
    ).unwrap()
    let expected = scalar_mul_base_public_secp256k1(u1.add(u2.mul(d_k1)))
    let got = verify_linear_comb_secp256k1(u1, u2, q_k1)
    assert_eq(got, expected)
    match expected.to_affine() {
      None => assert_eq(verify_x_matches_r_secp256k1(u1, u2, q_k1, r_one_k1), InfinityResult)
      Some(aff) => {
        let r_fn = @field.fp_to_fn_secp256k1(aff.x())
        match r_fn.to_nonzero() {
          Some(r_nz) => {
            assert_eq(verify_x_matches_r_secp256k1(u1, u2, q_k1, r_nz), Matches)
            let wrong_r = r_fn.add(@field.FnSecp256k1::one()).to_nonzero().unwrap()
            assert_eq(verify_x_matches_r_secp256k1(u1, u2, q_k1, wrong_r), Mismatch)
          }
          None => ()
        }
      }
    }
  }

  // Deterministic secp256k1 r + n < p boundary point with non-trivial Jacobian Z != 1
  let mut found_k1_rn = false
  for cand = 1UL; cand < 64UL && !found_k1_rn; cand = cand + 1UL {
    let x_u = sn.adc(@core.U256::from_u64(cand), 0UL).value
    if @core.ct_lt_u256(x_u, sp).to_bool() {
      let x_fp = @field.FpSecp256k1::from_u256_checked(x_u).unwrap()
      match secp256k1_rhs(x_fp).sqrt_opt() {
        Some(y_fp) => {
          found_k1_rn = true
          let pt_rn = AffinePointSecp256k1::from_coords_checked(x_fp, y_fp).unwrap()
          let r_nz = @field.NonZeroScalarSecp256k1::from_u256_checked(
            @core.U256::from_u64(cand),
          ).unwrap()
          // Direct (u1=0, u2=1): Z=1
          assert_eq(
            verify_x_matches_r_secp256k1(
              @field.FnSecp256k1::zero(),
              @field.FnSecp256k1::one(),
              pt_rn,
              r_nz,
            ),
            Matches,
          )
          // Non-trivial Z != 1: Q' = pt_rn - 3*G, R = 3*G + Q' == pt_rn!
          let three = @field.FnSecp256k1::from_u64(3UL)
          let q_shifted = ProjectivePointSecp256k1::from_affine(pt_rn)
            .add(scalar_mul_base_public_secp256k1(three).neg())
            .to_affine()
            .unwrap()
          assert_eq(
            verify_x_matches_r_secp256k1(
              three,
              @field.FnSecp256k1::one(),
              q_shifted,
              r_nz,
            ),
            Matches,
          )
          let r_wrong = @field.NonZeroScalarSecp256k1::from_u256_checked(
            @core.U256::from_u64(cand + 1UL),
          ).unwrap()
          assert_eq(
            verify_x_matches_r_secp256k1(
              three,
              @field.FnSecp256k1::one(),
              q_shifted,
              r_wrong,
            ),
            Mismatch,
          )
        }
        None => ()
      }
    }
  }
  assert_true(found_k1_rn)

  // --- P-256 ---
  let pn = @field.p256_n()
  let pp = @field.p256_p()
  let d_p2 = @field.FnP256::from_u256_checked(
    hc_curve_rand_u256_below(rng, pn),
  ).unwrap()
  let q_p2 = scalar_mul_base_public_p256(d_p2).to_affine().unwrap()
  let r_one_p2 = @field.NonZeroScalarP256::from_u256_checked(@core.U256::one()).unwrap()
  let u2_p2 = @field.FnP256::from_u64(23UL)
  assert_eq(
    verify_x_matches_r_p256(u2_p2.mul(d_p2).neg(), u2_p2, q_p2, r_one_p2),
    InfinityResult,
  )
  let u1_p2_same = u2_p2.mul(d_p2)
  assert_eq(
    verify_linear_comb_p256(u1_p2_same, u2_p2, q_p2),
    scalar_mul_base_public_p256(u1_p2_same.add(u1_p2_same)),
  )

  for _i = 0; _i < 25; _i = _i + 1 {
    let u1 = @field.FnP256::from_u256_checked(
      hc_curve_rand_u256_below(rng, pn),
    ).unwrap()
    let u2 = @field.FnP256::from_u256_checked(
      hc_curve_rand_u256_below(rng, pn),
    ).unwrap()
    let expected = scalar_mul_base_public_p256(u1.add(u2.mul(d_p2)))
    let got = verify_linear_comb_p256(u1, u2, q_p2)
    assert_eq(got, expected)
    match expected.to_affine() {
      None => assert_eq(verify_x_matches_r_p256(u1, u2, q_p2, r_one_p2), InfinityResult)
      Some(aff) => {
        let r_fn = @field.fp_to_fn_p256(aff.x())
        match r_fn.to_nonzero() {
          Some(r_nz) => {
            assert_eq(verify_x_matches_r_p256(u1, u2, q_p2, r_nz), Matches)
            let wrong_r = r_fn.add(@field.FnP256::one()).to_nonzero().unwrap()
            assert_eq(verify_x_matches_r_p256(u1, u2, q_p2, wrong_r), Mismatch)
          }
          None => ()
        }
      }
    }
  }

  // Deterministic P-256 r + n < p boundary point with non-trivial Jacobian Z != 1
  let mut found_p2_rn = false
  for cand = 1UL; cand < 64UL && !found_p2_rn; cand = cand + 1UL {
    let x_u = pn.adc(@core.U256::from_u64(cand), 0UL).value
    if @core.ct_lt_u256(x_u, pp).to_bool() {
      let x_fp = @field.FpP256::from_u256_checked(x_u).unwrap()
      match p256_rhs(x_fp).sqrt_opt() {
        Some(y_fp) => {
          found_p2_rn = true
          let pt_rn = AffinePointP256::from_coords_checked(x_fp, y_fp).unwrap()
          let r_nz = @field.NonZeroScalarP256::from_u256_checked(
            @core.U256::from_u64(cand),
          ).unwrap()
          assert_eq(
            verify_x_matches_r_p256(
              @field.FnP256::zero(),
              @field.FnP256::one(),
              pt_rn,
              r_nz,
            ),
            Matches,
          )
          let three = @field.FnP256::from_u64(3UL)
          let q_shifted = ProjectivePointP256::from_affine(pt_rn)
            .add(scalar_mul_base_public_p256(three).neg())
            .to_affine()
            .unwrap()
          assert_eq(
            verify_x_matches_r_p256(
              three,
              @field.FnP256::one(),
              q_shifted,
              r_nz,
            ),
            Matches,
          )
          let r_wrong = @field.NonZeroScalarP256::from_u256_checked(
            @core.U256::from_u64(cand + 1UL),
          ).unwrap()
          assert_eq(
            verify_x_matches_r_p256(
              three,
              @field.FnP256::one(),
              q_shifted,
              r_wrong,
            ),
            Mismatch,
          )
        }
        None => ()
      }
    }
  }
  assert_true(found_p2_rn)
}

///|
test "CAG-06 negative control: forged r + n >= p wraparound (both carry=0 and carry=1) rejected on secp256k1 and P-256" {
  // ---- secp256k1 ----
  let sp = @field.secp256k1_p()
  let sn = @field.secp256k1_n()
  let s_delta = sp.sbb(sn, 0UL).value // p - n > 0
  let s_three = @field.FnSecp256k1::from_u64(3UL)

  // Case A (carry == 1): R = G has x_G >= 2^256 - p, so r_forge = x_G + (p - n) < n
  // satisfies r_forge + n = x_G + p >= 2^256 and (r_forge + n) mod p == x_G.
  let sg = generator_secp256k1()
  let sg_r_forge_u = sg.x().to_u256().adc(s_delta, 0UL).value
  assert_true(@core.ct_lt_u256(sg_r_forge_u, sn).to_bool())
  let sg_sum = sg_r_forge_u.adc(sn, 0UL)
  assert_eq(sg_sum.carry, 1UL)
  let sg_r_forge = @field.NonZeroScalarSecp256k1::from_u256_checked(sg_r_forge_u).unwrap()
  assert_eq(
    verify_x_matches_r_secp256k1(
      @field.FnSecp256k1::one(),
      @field.FnSecp256k1::zero(),
      sg,
      sg_r_forge,
    ),
    Mismatch,
  )
  let sg_q_shift = ProjectivePointSecp256k1::from_affine(sg)
    .add(scalar_mul_base_public_secp256k1(s_three).neg())
    .to_affine()
    .unwrap()
  assert_eq(
    verify_x_matches_r_secp256k1(
      s_three,
      @field.FnSecp256k1::one(),
      sg_q_shift,
      sg_r_forge,
    ),
    Mismatch,
  )

  // Case B (carry == 0, p <= r_forge + n < 2^256): find small x_R < 2^256 - p on curve
  let mut found_secp_c0 = false
  for cand = 1UL; cand < 64UL && !found_secp_c0; cand = cand + 1UL {
    let x_fp = @field.FpSecp256k1::from_u64(cand)
    match secp256k1_rhs(x_fp).sqrt_opt() {
      Some(y_fp) => {
        found_secp_c0 = true
        let pt = AffinePointSecp256k1::from_coords_checked(x_fp, y_fp).unwrap()
        let r_forge_u = x_fp.to_u256().adc(s_delta, 0UL).value
        assert_true(@core.ct_lt_u256(r_forge_u, sn).to_bool())
        let sum = r_forge_u.adc(sn, 0UL)
        assert_eq(sum.carry, 0UL)
        assert_true(!@core.ct_lt_u256(sum.value, sp).to_bool())
        let r_forge = @field.NonZeroScalarSecp256k1::from_u256_checked(r_forge_u).unwrap()
        let r_real = @field.NonZeroScalarSecp256k1::from_u256_checked(x_fp.to_u256()).unwrap()
        let q_shift = ProjectivePointSecp256k1::from_affine(pt)
          .add(scalar_mul_base_public_secp256k1(s_three).neg())
          .to_affine()
          .unwrap()
        assert_eq(
          verify_x_matches_r_secp256k1(s_three, @field.FnSecp256k1::one(), q_shift, r_real),
          Matches,
        )
        assert_eq(
          verify_x_matches_r_secp256k1(s_three, @field.FnSecp256k1::one(), q_shift, r_forge),
          Mismatch,
        )
      }
      None => ()
    }
  }
  assert_true(found_secp_c0)

  // ---- P-256 ----
  let pp = @field.p256_p()
  let pn = @field.p256_n()
  let p_delta = pp.sbb(pn, 0UL).value
  let p_three = @field.FnP256::from_u64(3UL)

  // Case A (carry == 1): R = G
  let pg = generator_p256()
  let pg_r_forge_u = pg.x().to_u256().adc(p_delta, 0UL).value
  assert_true(@core.ct_lt_u256(pg_r_forge_u, pn).to_bool())
  let pg_sum = pg_r_forge_u.adc(pn, 0UL)
  assert_eq(pg_sum.carry, 1UL)
  let pg_r_forge = @field.NonZeroScalarP256::from_u256_checked(pg_r_forge_u).unwrap()
  assert_eq(
    verify_x_matches_r_p256(
      @field.FnP256::one(),
      @field.FnP256::zero(),
      pg,
      pg_r_forge,
    ),
    Mismatch,
  )
  let pg_q_shift = ProjectivePointP256::from_affine(pg)
    .add(scalar_mul_base_public_p256(p_three).neg())
    .to_affine()
    .unwrap()
  assert_eq(
    verify_x_matches_r_p256(p_three, @field.FnP256::one(), pg_q_shift, pg_r_forge),
    Mismatch,
  )

  // Case B (carry == 0, p <= r_forge + n < 2^256): find small x_R < 2^256 - p on curve
  let mut found_p2_c0 = false
  for cand = 1UL; cand < 64UL && !found_p2_c0; cand = cand + 1UL {
    let x_fp = @field.FpP256::from_u64(cand)
    match p256_rhs(x_fp).sqrt_opt() {
      Some(y_fp) => {
        found_p2_c0 = true
        let pt = AffinePointP256::from_coords_checked(x_fp, y_fp).unwrap()
        let r_forge_u = x_fp.to_u256().adc(p_delta, 0UL).value
        assert_true(@core.ct_lt_u256(r_forge_u, pn).to_bool())
        let sum = r_forge_u.adc(pn, 0UL)
        assert_eq(sum.carry, 0UL)
        assert_true(!@core.ct_lt_u256(sum.value, pp).to_bool())
        let r_forge = @field.NonZeroScalarP256::from_u256_checked(r_forge_u).unwrap()
        let r_real = @field.NonZeroScalarP256::from_u256_checked(x_fp.to_u256()).unwrap()
        let q_shift = ProjectivePointP256::from_affine(pt)
          .add(scalar_mul_base_public_p256(p_three).neg())
          .to_affine()
          .unwrap()
        assert_eq(
          verify_x_matches_r_p256(p_three, @field.FnP256::one(), q_shift, r_real),
          Matches,
        )
        assert_eq(
          verify_x_matches_r_p256(p_three, @field.FnP256::one(), q_shift, r_forge),
          Mismatch,
        )
      }
      None => ()
    }
  }
  assert_true(found_p2_c0)
}

///|
test "Bones 1, 4a & 5a: SecretScalar* direct CT comb + ct_sign_s + LowSScalar* quotient end-to-end verify" {
  // Boundary scalars: 1, floor(n/2), floor(n/2)+1, n-1 on both curves
  let sn = @field.secp256k1_n()
  let sh = @field.secp256k1_half_n()
  let k1_bounds : Array[@core.U256] = [
    @core.U256::one(),
    sh,
    sh.wrapping_add(@core.U256::one()),
    sn.sbb(@core.U256::one(), 0UL).value,
  ]
  for u in k1_bounds {
    let f = @field.FnSecp256k1::from_u256_checked(u).unwrap()
    let sk = @field.SecretScalarSecp256k1::from_be_bytes(u.to_be_bytes()).unwrap()
    assert_eq(
      scalar_mul_base_ct_secp256k1(sk).to_affine(),
      scalar_mul_base_public_secp256k1(f).to_affine(),
    )
  }

  let pn = @field.p256_n()
  let ph = @field.p256_half_n()
  let p2_bounds : Array[@core.U256] = [
    @core.U256::one(),
    ph,
    ph.wrapping_add(@core.U256::one()),
    pn.sbb(@core.U256::one(), 0UL).value,
  ]
  for u in p2_bounds {
    let f = @field.FnP256::from_u256_checked(u).unwrap()
    let sk = @field.SecretScalarP256::from_be_bytes(u.to_be_bytes()).unwrap()
    assert_eq(
      scalar_mul_base_ct_p256(sk).to_affine(),
      scalar_mul_base_public_p256(f).to_affine(),
    )
  }

  // Full secp256k1 sign+verify with ZERO raw scalar escape:
  // SecretScalar -> scalar_mul_base_ct -> fp_to_fn -> ct_sign_s -> normalize_low_s_typed -> verify_x_matches_r
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_limbs(
      0x1122_3344_5566_7788UL,
      0x99AA_BBCC_DDEE_FF01UL,
      0x0123_4567_89AB_CDEFUL,
      0x00FE_DCBA_9876_5432UL,
    ).to_be_bytes(),
  ).unwrap()
  let q_k1 = scalar_mul_base_ct_secp256k1(d_k1).to_affine().unwrap()
  let mut saw_high_k1 = false
  let mut saw_low_k1 = false
  for nonce_i = 1UL; nonce_i <= 16UL; nonce_i = nonce_i + 1UL {
    let k_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
      @core.U256::from_u64(0x1000UL + nonce_i).to_be_bytes(),
    ).unwrap()
    let z_k1 = @field.FnSecp256k1::from_u64(0xDEAD_BEEFUL + nonce_i)
    let r_pt = scalar_mul_base_ct_secp256k1(k_k1).to_affine().unwrap()
    let r_nz = @field.fp_to_fn_secp256k1(r_pt.x()).to_nonzero().unwrap()
    let s_raw = @field.SecretScalarSecp256k1::ct_sign_s(k_k1, r_nz, d_k1, z_k1).unwrap()
    let (s_low, was_high) = @field.normalize_low_s_typed_secp256k1(s_raw)
    if was_high {
      saw_high_k1 = true
    } else {
      saw_low_k1 = true
    }
    assert_true(s_low.is_low_s())
    let (qj, qj_hi) = @field.normalize_low_s_typed_secp256k1(s_low.as_nonzero())
    assert_eq(qj, s_low)
    assert_false(qj_hi)
    // Verify with normalized low-S representative
    let w = s_low.as_nonzero().inv_public().to_fn()
    let u1 = z_k1.mul(w)
    let u2 = r_nz.to_fn().mul(w)
    assert_eq(verify_x_matches_r_secp256k1(u1, u2, q_k1, r_nz), Matches)
  }
  assert_true(saw_high_k1 && saw_low_k1)

  // Full P-256 sign+verify with ZERO raw scalar escape
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    @core.U256::from_limbs(
      0xCAFE_BABE_1234_5678UL,
      0x8765_4321_FEDC_BA98UL,
      0x0F1E_2D3C_4B5A_6978UL,
      0x0011_2233_4455_6677UL,
    ).to_be_bytes(),
  ).unwrap()
  let q_p2 = scalar_mul_base_ct_p256(d_p2).to_affine().unwrap()
  let mut saw_high_p2 = false
  let mut saw_low_p2 = false
  for nonce_i = 1UL; nonce_i <= 16UL; nonce_i = nonce_i + 1UL {
    let k_p2 = @field.SecretScalarP256::from_be_bytes(
      @core.U256::from_u64(0x2000UL + nonce_i).to_be_bytes(),
    ).unwrap()
    let z_p2 = @field.FnP256::from_u64(0xBADC_0FFEUL + nonce_i)
    let r_pt = scalar_mul_base_ct_p256(k_p2).to_affine().unwrap()
    let r_nz = @field.fp_to_fn_p256(r_pt.x()).to_nonzero().unwrap()
    let s_raw = @field.SecretScalarP256::ct_sign_s(k_p2, r_nz, d_p2, z_p2).unwrap()
    let (s_low, was_high) = @field.normalize_low_s_typed_p256(s_raw)
    if was_high {
      saw_high_p2 = true
    } else {
      saw_low_p2 = true
    }
    assert_true(s_low.is_low_s())
    let (qj, qj_hi) = @field.normalize_low_s_typed_p256(s_low.as_nonzero())
    assert_eq(qj, s_low)
    assert_false(qj_hi)
    let w = s_low.as_nonzero().inv_public().to_fn()
    let u1 = z_p2.mul(w)
    let u2 = r_nz.to_fn().mul(w)
    assert_eq(verify_x_matches_r_p256(u1, u2, q_p2, r_nz), Matches)
  }
  assert_true(saw_high_p2 && saw_low_p2)
}

///|
test "secp256k1 x-only lift_x, from_x_with_parity, and verify_schnorr_r_secp256k1" {
  let g = generator_secp256k1()
  let gx = g.x()
  assert_eq(AffinePointSecp256k1::lift_x(gx), Some(g))
  assert_eq(AffinePointSecp256k1::from_x_with_parity(gx, false), Some(g))
  assert_eq(AffinePointSecp256k1::from_x_with_parity(gx, true), Some(g.neg()))

  let g_xonly = g.to_xonly_bytes()
  assert_eq(g_xonly.length(), 32)
  assert_eq(AffinePointSecp256k1::from_xonly_bytes(g_xonly), Ok(g))

  // Short / long x-only encodings rejected properly
  assert_eq(
    AffinePointSecp256k1::from_xonly_bytes(hex_to_bytes_curve("79be667ef9dcbbac")),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    AffinePointSecp256k1::from_xonly_bytes(
      hex_to_bytes_curve(
        "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f8179800",
      ),
    ),
    Err(@crypto_types.ProtocolErrorCode::TrailingBytes),
  )
  // x = 5 is off-curve (5^3 + 7 = 132 non-residue mod p)
  let x5 = @field.FpSecp256k1::from_u64(5UL)
  assert_eq(AffinePointSecp256k1::lift_x(x5), None)
  assert_eq(
    AffinePointSecp256k1::from_xonly_bytes(x5.to_be_bytes()),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  // verify_schnorr_r_secp256k1 checks R = s*G - e*P matches x and has even y
  let two = @field.FnSecp256k1::from_u64(2UL)
  let three = @field.FnSecp256k1::from_u64(3UL)
  // P = G, k = 1 -> R = G (even y). s = k + e*1 = 4, neg_e = -3 => [4]G + [-3]G = G
  assert_eq(
    verify_schnorr_r_secp256k1(
      @field.FnSecp256k1::from_u64(4UL),
      three.neg(),
      g,
      g.x(),
    ),
    Matches,
  )
  // R = -G has odd y -> Mismatch even though x matches!
  let neg_g = g.neg()
  assert_true(neg_g.y().is_odd_choice().to_bool())
  // [2]G + [-3]G = -G (x == g.x(), y is odd)
  assert_eq(
    verify_schnorr_r_secp256k1(two, three.neg(), g, g.x()),
    Mismatch,
  )
  // [3]G + [-3]G = O -> InfinityResult
  assert_eq(
    verify_schnorr_r_secp256k1(three, three.neg(), g, g.x()),
    InfinityResult,
  )
}

///|
test "R2 Global-Z effective-affine Q-table, Co-Z w=12 G-table, zscaled madd, and edge-case verify parity" {
  let ws_k1 = SecpWs::new()
  let g_k1 = generator_secp256k1()
  let g_p2 = generator_p256()

  // 1. Direct verification of Global-Z effective-affine Q-table [Q, 3Q, ..., 15Q] (ZERO inversions!)
  let d_vals : Array[UInt64] = [1UL, 2UL, 7UL, 123456789UL]
  for dv in d_vals {
    let d_sc = @field.FnSecp256k1::from_u64(dv)
    let q_aff = scalar_mul_base_public_secp256k1(d_sc).to_affine().unwrap()
    let q_x = @field.Fe9TableSecp256k1::new(8)
    let q_y = @field.Fe9TableSecp256k1::new(8)
    let z_global = @field.fe9_secp_zero()
    let q0x = @field.fe9_secp_zero()
    let q0y = @field.fe9_secp_zero()
    @field.fe9_secp_from_fp(q0x, q_aff.x())
    @field.fe9_secp_from_fp(q0y, q_aff.y())
    assert_true(
      secp_build_odd_multiples_globalz(q0x, q0y, 8, q_x, q_y, z_global, ws_k1),
    )
    assert_false(@field.fe9_secp_is_zero(z_global))
    let z_inv = @field.fe9_secp_zero()
    let z2_inv = @field.fe9_secp_zero()
    let z3_inv = @field.fe9_secp_zero()
    @field.fe9_secp_inv_public(z_inv, z_global)
    @field.fe9_secp_sqr(z2_inv, z_inv)
    @field.fe9_secp_mul(z3_inv, z2_inv, z_inv)
    let tx = @field.fe9_secp_zero()
    let ty = @field.fe9_secp_zero()
    for i = 0; i < 8; i = i + 1 {
      assert_true(q_x.load_into(i, tx))
      assert_true(q_y.load_into(i, ty))
      @field.fe9_secp_mul(tx, tx, z2_inv)
      @field.fe9_secp_mul(ty, ty, z3_inv)
      let odd_k = @field.FnSecp256k1::from_u64((2 * i + 1).to_uint64())
      let expected = scalar_mul_base_public_secp256k1(d_sc.mul(odd_k))
        .to_affine()
        .unwrap()
      assert_eq(@field.fe9_secp_to_fp(tx), expected.x())
      assert_eq(@field.fe9_secp_to_fp(ty), expected.y())
    }
  }

  // 2. Spot-check w=12 precomputed G & phi(G) tables (1024 entries: [G, 3G, ..., 2047G])
  let spot_indices : Array[Int] = [0, 1, 7, 63, 255, 511, 1023]
  let tx_k1 = @field.fe9_secp_zero()
  let ty_k1 = @field.fe9_secp_zero()
  let tp_k1 = @field.fe9_secp_zero()
  let beta_fp = @field.fe9_secp_to_fp(k_secp_beta_fe9)
  for idx in spot_indices {
    let odd_k = @field.FnSecp256k1::from_u64((2 * idx + 1).to_uint64())
    let expected = scalar_mul_base_public_secp256k1(odd_k).to_affine().unwrap()
    assert_true(k_secp_tables.g_x.load_into(idx, tx_k1))
    assert_true(k_secp_tables.g_y.load_into(idx, ty_k1))
    assert_true(k_secp_tables.phig_x.load_into(idx, tp_k1))
    assert_eq(@field.fe9_secp_to_fp(tx_k1), expected.x())
    assert_eq(@field.fe9_secp_to_fp(ty_k1), expected.y())
    assert_eq(@field.fe9_secp_to_fp(tp_k1), expected.x().mul(beta_fp))
  }

  let tx_p2 = @field.fe9_p256_zero()
  let ty_p2 = @field.fe9_p256_zero()
  for idx in spot_indices {
    let odd_k = @field.FnP256::from_u64((2 * idx + 1).to_uint64())
    let expected = scalar_mul_base_public_p256(odd_k).to_affine().unwrap()
    assert_true(k_p256_tables.g_x.load_into(idx, tx_p2))
    assert_true(k_p256_tables.g_y.load_into(idx, ty_p2))
    assert_eq(@field.fe9_p256_to_fp(tx_p2), expected.x())
    assert_eq(@field.fe9_p256_to_fp(ty_p2), expected.y())
  }

  // 3. Direct edge-case tests of secp_jac_add_mixed_zscaled (O + G, G + G, G + (-G), 2G + G)
  let zg = @field.fe9_secp_zero()
  @field.fe9_secp_set_u64(zg, 0x1234_5678_9ABCUL)
  let rx = @field.fe9_secp_zero()
  let ry = @field.fe9_secp_zero()
  let rz = @field.fe9_secp_zero()
  @field.fe9_secp_set_u64(ry, 1UL)
  let gx_fe = @field.fe9_secp_zero()
  let gy_fe = @field.fe9_secp_zero()
  let ngy_fe = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(gx_fe, g_k1.x())
  @field.fe9_secp_from_fp(gy_fe, g_k1.y())
  @field.fe9_secp_neg(ngy_fe, gy_fe)
  // O + G = G (on Z_global curve)
  secp_jac_add_mixed_zscaled(rx, ry, rz, gx_fe, gy_fe, zg, ws_k1)
  // G + G = 2G (triggers doubling branch!)
  secp_jac_add_mixed_zscaled(rx, ry, rz, gx_fe, gy_fe, zg, ws_k1)
  // 2G + G = 3G (general addition)
  secp_jac_add_mixed_zscaled(rx, ry, rz, gx_fe, gy_fe, zg, ws_k1)
  // Apply Z_global and compare with 3G
  let rz_true = @field.fe9_secp_zero()
  @field.fe9_secp_mul(rz_true, rz, zg)
  assert_eq(
    secp_jac_to_projective(rx, ry, rz_true, ws_k1).to_affine(),
    scalar_mul_base_public_secp256k1(@field.FnSecp256k1::from_u64(3UL)).to_affine(),
  )
  // 3G + (-G) + (-G) + (-G) = O (triggers cancellation branch!)
  secp_jac_add_mixed_zscaled(rx, ry, rz, gx_fe, ngy_fe, zg, ws_k1)
  secp_jac_add_mixed_zscaled(rx, ry, rz, gx_fe, ngy_fe, zg, ws_k1)
  secp_jac_add_mixed_zscaled(rx, ry, rz, gx_fe, ngy_fe, zg, ws_k1)
  assert_true(@field.fe9_secp_is_zero(rz))

  // 4. Exhaustive edge cases + 80 PRNG pairs for verify_linear_comb & verify_x_matches_r on both curves
  let mut st = 0x2026_1202_BEEF_CAFEUL
  fn next_u64() -> UInt64 {
    st = st + 0x9E37_79B9_7F4A_7C15UL
    let mut z = st
    z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
    z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
    z ^ (z >> 31)
  }
  fn rand_k1() -> @field.FnSecp256k1 {
    let raw = @core.U256::from_limbs(
      next_u64(),
      next_u64(),
      next_u64(),
      next_u64() & 0x7FFF_FFFF_FFFF_FFFFUL,
    )
    @field.FnSecp256k1::from_u256_checked(raw).unwrap()
  }
  fn rand_p2() -> @field.FnP256 {
    let raw = @core.U256::from_limbs(
      next_u64(),
      next_u64(),
      next_u64(),
      next_u64() & 0x7FFF_FFFF_FFFF_FFFFUL,
    )
    @field.FnP256::from_u256_checked(raw).unwrap()
  }

  // Degenerate Q and scalar combinations on secp256k1 (including l4 == 0, l3 == 0, Q == ±G, Q == phi(G))
  let phi_g_k1 = scalar_mul_base_public_secp256k1(k_secp_glv_lam)
    .to_affine()
    .unwrap()
  let edge_q_k1 : Array[(AffinePointSecp256k1, @field.FnSecp256k1)] = [
    (g_k1, @field.FnSecp256k1::one()),
    (g_k1.neg(), @field.FnSecp256k1::one().neg()),
    (phi_g_k1, k_secp_glv_lam),
    (phi_g_k1.neg(), k_secp_glv_lam.neg()),
  ]
  let edge_u_k1 : Array[(@field.FnSecp256k1, @field.FnSecp256k1)] = [
    (@field.FnSecp256k1::zero(), @field.FnSecp256k1::zero()),
    (@field.FnSecp256k1::zero(), @field.FnSecp256k1::from_u64(17UL)),
    (@field.FnSecp256k1::from_u64(17UL), @field.FnSecp256k1::zero()),
    (@field.FnSecp256k1::from_u64(5UL), k_secp_glv_lam),
    (k_secp_glv_lam, @field.FnSecp256k1::from_u64(1UL)),
    (@field.FnSecp256k1::one(), @field.FnSecp256k1::one()),
    (@field.FnSecp256k1::one(), @field.FnSecp256k1::one().neg()),
  ]
  for qp in edge_q_k1 {
    let (q, dq) = qp
    for up in edge_u_k1 {
      let (u1, u2) = up
      let got = verify_linear_comb_secp256k1(u1, u2, q)
      let exp_sc = u1.add(u2.mul(dq))
      let expected = scalar_mul_base_public_secp256k1(exp_sc)
      assert_eq(got, expected)
      match expected.to_affine() {
        None =>
          assert_eq(
            verify_x_matches_r_secp256k1(
              u1,
              u2,
              q,
              @field.NonZeroScalarSecp256k1::from_u256_checked(@core.U256::one()).unwrap(),
            ),
            InfinityResult,
          )
        Some(aff) =>
          match @field.fp_to_fn_secp256k1(aff.x()).to_nonzero() {
            Some(r_nz) => {
              assert_eq(verify_x_matches_r_secp256k1(u1, u2, q, r_nz), Matches)
              let expected_schnorr = if aff.y().is_odd_choice().to_bool() {
                Mismatch
              } else {
                Matches
              }
              assert_eq(
                verify_schnorr_r_secp256k1(u1, u2, q, aff.x()),
                expected_schnorr,
              )
            }
            None => ()
          }
      }
    }
  }

  for _i = 0; _i < 80; _i = _i + 1 {
    let d1 = rand_k1()
    let u1 = rand_k1()
    let u2 = rand_k1()
    let q1 = scalar_mul_base_public_secp256k1(d1).to_affine().unwrap()
    let got1 = verify_linear_comb_secp256k1(u1, u2, q1)
    let exp1 = scalar_mul_base_public_secp256k1(u1.add(u2.mul(d1)))
    assert_eq(got1, exp1)
    match exp1.to_affine() {
      Some(aff) =>
        match @field.fp_to_fn_secp256k1(aff.x()).to_nonzero() {
          Some(r_nz) =>
            assert_eq(verify_x_matches_r_secp256k1(u1, u2, q1, r_nz), Matches)
          None => ()
        }
      None => ()
    }

    let d2 = rand_p2()
    let v1 = rand_p2()
    let v2 = rand_p2()
    let q2 = scalar_mul_base_public_p256(d2).to_affine().unwrap()
    let got2 = verify_linear_comb_p256(v1, v2, q2)
    let exp2 = scalar_mul_base_public_p256(v1.add(v2.mul(d2)))
    assert_eq(got2, exp2)
    match exp2.to_affine() {
      Some(aff) =>
        match @field.fp_to_fn_p256(aff.x()).to_nonzero() {
          Some(r_nz) =>
            assert_eq(verify_x_matches_r_p256(v1, v2, q2, r_nz), Matches)
          None => ()
        }
      None => ()
    }
  }
  let _ = g_p2
}

///|
test "wb: bounds-checked wnaf_encode_u256 and Fe9Table OOB checks" {
  let scalars : Array[@core.U256] = [
    @core.U256::zero(),
    @core.U256::one(),
    @core.U256::from_u64(0xFFFF_FFFF_FFFF_FFFFUL),
    @core.U256::from_limbs(
      0xFFFF_FFFF_FFFF_FFFFUL,
      0xFFFF_FFFF_FFFF_FFFFUL,
      0UL,
      0UL,
    ),
    @field.secp256k1_n().sbb(@core.U256::one(), 0UL).value,
    @field.p256_n().sbb(@core.U256::one(), 0UL).value,
  ]
  let widths : Array[Int] = [2, 5, 11, 12]
  for w in widths {
    let half = 1 << (w - 1)
    for k in scalars {
      let out = FixedArray::make(258, 0)
      let len = wnaf_encode_u256(k, w, out)
      assert_true(len >= 0 && len <= 257)
      // Reconstruct scalar from wNAF digits in Fn/BigInt-free exact U256-safe check via secp256k1 scalar field
      let mut acc = @field.FnSecp256k1::zero()
      let two = @field.FnSecp256k1::from_u64(2UL)
      let mut i = len - 1
      while i >= 0 {
        acc = acc.mul(two)
        let d = out[i]
        if d != 0 {
          let abs_d = if d < 0 { -d } else { d }
          assert_true((abs_d & 1) == 1 && abs_d < half)
          let df = @field.FnSecp256k1::from_u64(abs_d.to_uint64())
          acc = if d < 0 { acc.sub(df) } else { acc.add(df) }
        }
        i = i - 1
      }
      let expected = @field.reduce_u512_mod_n_secp256k1({
        lo: k,
        hi: @core.U256::zero(),
      })
      assert_eq(acc, expected)
    }
  }
  // Confirm Fe9Table OOB indices return false so callers fail closed
  let tx_k1 = @field.fe9_secp_zero()
  assert_false(k_secp_tables.g_x.load_into(-1, tx_k1))
  assert_false(k_secp_tables.g_x.load_into(SECP_G_TABLE_SIZE, tx_k1))
  let tx_p2 = @field.fe9_p256_zero()
  assert_false(k_p256_tables.g_x.load_into(-1, tx_p2))
  assert_false(k_p256_tables.g_x.load_into(P256_G_TABLE_SIZE, tx_p2))
}
