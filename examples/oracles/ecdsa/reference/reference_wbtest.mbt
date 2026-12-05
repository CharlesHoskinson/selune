///|
/// Exhaustive pedagogical toy-curve verification (`E(F_79): y^2 = x^3 + 7`, `n = 67`, `G = (1, 18)`),
/// exhaustive `a = -3` verification (`E(F_43): y^2 = x^3 - 3x + 10`, `n = 37`),
/// all pinned adversarial toy vectors from `curve-params.json`, RFC 6979 rejection-sampling loop,
/// exhaustive decompression, and prehashed existential forgery demos (`CRYPTO-Q3`).

///|
test "toy E(F_79): exact prime order 67 (66 affine points + infinity) and parameter sanity" {
  let c = toy_f79_b7()
  assert_true(c.is_a_zero())
  assert_eq(mod_pos(3N * c.b, c.p), c.b3)
  assert_true(is_on_curve(c, c.generator()))

  // Enumerate all affine points on E(F_79) directly from y^2 = x^3 + 7 (mod 79)
  let all_affine : Array[RefPoint] = []
  for x = 0; x < 79; x = x + 1 {
    let xb = BigInt::from_int(x)
    let rhs = mod_pos(xb * xb * xb + 7N, 79N)
    for y = 0; y < 79; y = y + 1 {
      let yb = BigInt::from_int(y)
      if mod_pos(yb * yb, 79N) == rhs {
        all_affine.push(Affine(xb, yb))
      }
    }
  }
  assert_eq(all_affine.length(), 66)

  // Verify [1]G .. [66]G are all distinct affine points on curve and [67]G == Infinity
  let generated : Array[RefPoint] = []
  let mut cur : RefPoint = Infinity
  for k = 0; k < 67; k = k + 1 {
    assert_eq(cur, scalar_mul_affine(c, BigInt::from_int(k), c.generator()))
    assert_true(is_on_curve(c, cur))
    if k == 0 {
      assert_eq(cur, Infinity)
    } else {
      assert_true(cur != Infinity)
      for prev in generated {
        assert_true(prev != cur)
      }
    }
    generated.push(cur)
    cur = add_affine(c, cur, c.generator())
  }
  assert_eq(cur, Infinity)
  assert_eq(scalar_mul_affine(c, 67N, c.generator()), Infinity)
  assert_eq(generated.length(), 67)
}

///|
test "toy E(F_79): exhaustive 4,489 RCB Alg 7 pairs, 4,422 mixed Alg 8 pairs, and 67 Alg 9 doublings" {
  let c = toy_f79_b7()
  let group : Array[RefPoint] = []
  let proj_group : Array[RefProjPoint] = []
  let scaled_proj : Array[RefProjPoint] = []
  let mut cur : RefPoint = Infinity
  for k = 0; k < 67; k = k + 1 {
    group.push(cur)
    let pr = RefProjPoint::from_affine(cur)
    proj_group.push(pr)
    // Also test non-trivial Z != 1 projective representatives using lambda = (k % 78) + 1
    let lam = BigInt::from_int(k % 78 + 1)
    let spr = pr.scale(c, lam)
    assert_true(spr.is_valid_on_curve(c))
    assert_eq(spr.to_affine(c), Some(cur))
    scaled_proj.push(spr)
    cur = add_affine(c, cur, c.generator())
  }

  // Reject invalid projective coordinates: (0,0,0) and (x != 0, y, 0)
  assert_false(({ x: 0N, y: 0N, z: 0N } : RefProjPoint).is_valid_on_curve(c))
  assert_eq(({ x: 0N, y: 0N, z: 0N } : RefProjPoint).to_affine(c), None)
  assert_false(({ x: 5N, y: 1N, z: 0N } : RefProjPoint).is_valid_on_curve(c))
  assert_eq(({ x: 5N, y: 1N, z: 0N } : RefProjPoint).to_affine(c), None)

  // ALL 67 * 67 = 4,489 ordered pairs: complete RCB Alg 7 (a = 0) == affine group law
  // Covers P = Q, P = -Q, P + O, O + Q, O + O, with non-unit projective Z representatives.
  let mut alg7_pairs = 0
  for i = 0; i < 67; i = i + 1 {
    for j = 0; j < 67; j = j + 1 {
      let expected = add_affine(c, group[i], group[j])
      let got_unit = rcb_add_a0(c, proj_group[i], proj_group[j])
      assert_true(got_unit.is_valid_on_curve(c))
      assert_eq(got_unit.to_affine(c), Some(expected))

      let got_scaled = rcb_add_a0(c, scaled_proj[i], scaled_proj[j])
      assert_true(got_scaled.is_valid_on_curve(c))
      assert_eq(got_scaled.to_affine(c), Some(expected))
      alg7_pairs = alg7_pairs + 1
    }
  }
  assert_eq(alg7_pairs, 4489)

  // ALL 67 * 66 = 4,422 ordered pairs (Q != O): complete mixed RCB Alg 8 (a = 0) == affine group law
  let mut alg8_pairs = 0
  for i = 0; i < 67; i = i + 1 {
    for j = 1; j < 67; j = j + 1 {
      let (qx, qy) = match group[j] {
        Affine(x, y) => (x, y)
        Infinity => abort("unreachable finite Q")
      }
      let expected = add_affine(c, group[i], group[j])
      let got = rcb_add_mixed_a0(c, scaled_proj[i], qx, qy)
      assert_true(got.is_valid_on_curve(c))
      assert_eq(got.to_affine(c), Some(expected))
      alg8_pairs = alg8_pairs + 1
    }
  }
  assert_eq(alg8_pairs, 4422)

  // ALL 67 points: exception-free RCB Alg 9 (a = 0) doubling == affine doubling
  for i = 0; i < 67; i = i + 1 {
    let expected = double_affine(c, group[i])
    let got = rcb_double_a0(c, scaled_proj[i])
    assert_true(got.is_valid_on_curve(c))
    assert_eq(got.to_affine(c), Some(expected))
  }
}

///|
test "exhaustive a = -3 toy curve E(F_43): 1,369 RCB Alg 4 pairs, 1,332 mixed Alg 5 pairs, 37 Alg 6 doublings" {
  let c : RefCurve = {
    name: "toy_f43_am3_b10",
    p: 43N,
    n: 37N,
    a: 40N, // -3 mod 43
    b: 10N,
    b3: 30N,
    gx: 0N,
    gy: 15N,
    half_n: 18N,
    qlen_bits: 6,
    rlen_bytes: 1,
  }
  assert_true(c.is_a_minus_3())
  assert_eq(scalar_mul_affine(c, 37N, c.generator()), Infinity)

  let group : Array[RefPoint] = []
  let scaled_proj : Array[RefProjPoint] = []
  let mut cur : RefPoint = Infinity
  for k = 0; k < 37; k = k + 1 {
    group.push(cur)
    let spr = RefProjPoint::from_affine(cur).scale(
      c,
      BigInt::from_int(k % 42 + 1),
    )
    assert_true(spr.is_valid_on_curve(c))
    assert_eq(spr.to_affine(c), Some(cur))
    scaled_proj.push(spr)
    cur = add_affine(c, cur, c.generator())
  }

  let mut alg4_pairs = 0
  for i = 0; i < 37; i = i + 1 {
    for j = 0; j < 37; j = j + 1 {
      let expected = add_affine(c, group[i], group[j])
      let got = rcb_add_a_minus_3(c, scaled_proj[i], scaled_proj[j])
      assert_true(got.is_valid_on_curve(c))
      assert_eq(got.to_affine(c), Some(expected))
      alg4_pairs = alg4_pairs + 1
    }
  }
  assert_eq(alg4_pairs, 1369)

  let mut alg5_pairs = 0
  for i = 0; i < 37; i = i + 1 {
    for j = 1; j < 37; j = j + 1 {
      let (qx, qy) = match group[j] {
        Affine(x, y) => (x, y)
        Infinity => abort("unreachable finite Q")
      }
      let expected = add_affine(c, group[i], group[j])
      let got = rcb_add_mixed_a_minus_3(c, scaled_proj[i], qx, qy)
      assert_true(got.is_valid_on_curve(c))
      assert_eq(got.to_affine(c), Some(expected))
      alg5_pairs = alg5_pairs + 1
    }
  }
  assert_eq(alg5_pairs, 1332)

  for i = 0; i < 37; i = i + 1 {
    let expected = double_affine(c, group[i])
    let got = rcb_double_a_minus_3(c, scaled_proj[i])
    assert_true(got.is_valid_on_curve(c))
    assert_eq(got.to_affine(c), Some(expected))
  }
}

///|
test "toy E(F_79): ALL pinned adversarial vectors from curve-params.json" {
  let c = toy_f79_b7()
  let g = c.generator()

  // 1. xr_ge_n_k17: [17]G = (75, 41), x_R >= n (75 >= 67) -> r = 8
  assert_eq(scalar_mul_affine(c, 17N, g), Affine(75N, 41N))
  assert_eq(mod_pos(75N, c.n), 8N)

  // 2. xr_ge_n_k19_collides_gx: [19]G = (68, _), r = 68 mod 67 = 1 = G_x
  match scalar_mul_affine(c, 19N, g) {
    Affine(rx, _) => {
      assert_eq(rx, 68N)
      assert_eq(mod_pos(rx, c.n), 1N)
      assert_eq(mod_pos(rx, c.n), c.gx)
    }
    Infinity => abort("expected finite [19]G")
  }

  // 3. verify_u1_zero_q_eq_g: Q = G, (z, r, s) = (0, 8, 32) verifies with u1 = 0, x_R = 75
  assert_true(verify_z_ref(c, g, 0N, 8N, 32N, AllowHighS))
  assert_true(verify_z_ref(c, g, 0N, 8N, 32N, StrictLowS))

  // 4. verify_infinity_q_eq_neg_g: Q = -G = (1, 61), (z, r, s) = (8, 8, 32) rejects (R = O)
  let neg_g = neg_affine(c, g)
  assert_eq(neg_g, Affine(1N, 61N))
  assert_false(verify_z_ref(c, neg_g, 8N, 8N, 32N, AllowHighS))

  // 5. nonce_reuse_demo: d = 23, Q = (35, 71), k = 10, r = 26, (z1=7, s1=27), (z2=41, s2=17)
  let q23 = scalar_mul_affine(c, 23N, g)
  assert_eq(q23, Affine(35N, 71N))
  let sig1 = sign_with_k_ref(c, 23N, 7N, 10N, false).unwrap()
  let sig2 = sign_with_k_ref(c, 23N, 41N, 10N, false).unwrap()
  assert_eq(sig1.r, 26N)
  assert_eq(sig1.s, 27N)
  assert_eq(sig2.r, 26N)
  assert_eq(sig2.s, 17N)
  assert_true(verify_z_ref(c, q23, 7N, sig1.r, sig1.s, StrictLowS))
  assert_true(verify_z_ref(c, q23, 41N, sig2.r, sig2.s, StrictLowS))
  let cands = recover_priv_from_nonce_reuse(c.n, 7N, 41N, 26N, 27N, 17N)
  assert_eq(cands[0], (10N, 23N))
  assert_eq(
    recover_verified_priv_from_nonce_reuse(c, q23, 7N, 41N, 26N, 27N, 17N),
    Some((10N, 23N)),
  )

  // 6. low_s_recovery_trap: d = 23, k = 10, z = 6 -> r = 26, s_raw = 47 -> s_low = 20
  //    Naive (s1 - s2_low) fails, but ±s recovery recovers exact (k = 10, d = 23)!
  let sig_trap_raw = sign_with_k_ref(c, 23N, 6N, 10N, false).unwrap()
  let sig_trap_low = sign_with_k_ref(c, 23N, 6N, 10N, true).unwrap()
  assert_eq(sig_trap_raw.r, 26N)
  assert_eq(sig_trap_raw.s, 47N)
  assert_true(sig_trap_raw.was_high_s)
  assert_eq(sig_trap_low.s, 20N)
  assert_true(verify_z_ref(c, q23, 6N, 26N, 47N, AllowHighS))
  assert_false(verify_z_ref(c, q23, 6N, 26N, 47N, StrictLowS))
  assert_true(verify_z_ref(c, q23, 6N, 26N, 20N, StrictLowS))
  let trap_cands = recover_priv_from_nonce_reuse(c.n, 7N, 6N, 26N, 27N, 20N)
  assert_true(trap_cands[0] != (10N, 23N)) // naive +s fails!
  assert_eq(trap_cands[1], (10N, 23N)) // -s branch nails (10, 23)!
  assert_eq(
    recover_verified_priv_from_nonce_reuse(c, q23, 7N, 6N, 26N, 27N, 20N),
    Some((10N, 23N)),
  )

  // 7. reachable_s_zero: d = 23, k = 10, z = 5 -> r = 26, s = 0 (Err(ZeroS))
  assert_eq(sign_with_k_ref(c, 23N, 5N, 10N, false), Err(ZeroS))

  // Verify r = 0 is unreachable on E(F_79): no finite point has x ≡ 0 (mod 67)
  // (x = 0 -> rhs = 7 is non-residue mod 79; x = 67 -> 67^3 + 7 mod 79 is non-residue)
  assert_eq(decompress_point(c, b'\x02', 0N), None)
  assert_eq(decompress_point(c, b'\x03', 0N), None)
  assert_eq(decompress_point(c, b'\x02', 67N), None)
  assert_eq(decompress_point(c, b'\x03', 67N), None)
}

///|
test "toy E(F_79): exhaustive decompression (33 valid x -> 66 points, 46 rejected incl. 0,2,3,4,5)" {
  let c = toy_f79_b7()
  let mut valid_x_count = 0
  let mut valid_pt_count = 0
  let mut rejected_x_count = 0

  for x_int = 0; x_int < 79; x_int = x_int + 1 {
    let x = BigInt::from_int(x_int)
    let even_pt = decompress_point(c, b'\x02', x)
    let odd_pt = decompress_point(c, b'\x03', x)
    match (even_pt, odd_pt) {
      (Some(Affine(x0, y0)), Some(Affine(x1, y1))) => {
        assert_eq(x0, x)
        assert_eq(x1, x)
        assert_eq(y0 & 1N, 0N)
        assert_eq(y1 & 1N, 1N)
        assert_eq(mod_pos(y0 + y1, c.p), 0N)
        assert_true(is_on_curve(c, Affine(x0, y0)))
        assert_true(is_on_curve(c, Affine(x1, y1)))
        // Round-trip encode/decode
        let enc0 = encode_compressed(c, Affine(x0, y0)).unwrap()
        let enc1 = encode_compressed(c, Affine(x1, y1)).unwrap()
        assert_eq(decode_sec1_point(c, enc0), Some(Affine(x0, y0)))
        assert_eq(decode_sec1_point(c, enc1), Some(Affine(x1, y1)))
        valid_x_count = valid_x_count + 1
        valid_pt_count = valid_pt_count + 2
      }
      (None, None) => rejected_x_count = rejected_x_count + 1
      _ => abort("expected either both parities or neither on prime-order curve")
    }
  }
  assert_eq(valid_x_count, 33)
  assert_eq(valid_pt_count, 66)
  assert_eq(rejected_x_count, 46)

  // Explicit pinned non-residues x = 0, 2, 3, 4, 5 and out-of-range x = 79 + invalid prefixes
  for bad_x in [0N, 2N, 3N, 4N, 5N, 79N, 80N] {
    assert_eq(decompress_point(c, b'\x02', bad_x), None)
    assert_eq(decompress_point(c, b'\x03', bad_x), None)
  }
  assert_eq(decompress_point(c, b'\x00', 1N), None)
  assert_eq(decompress_point(c, b'\x04', 1N), None)
  assert_eq(decompress_point(c, b'\x06', 1N), None)
  assert_eq(decompress_point(c, b'\x07', 1N), None)
  assert_eq(decode_sec1_point(c, b"\x00"), None)
  assert_eq(decode_sec1_point(c, b"\x06\x01\x12"), None)
  assert_eq(decode_sec1_point(c, b"\x07\x01\x12"), None)
}

///|
test "toy E(F_79): RFC 6979 qlen=7 rlen=1 candidate-rejection loop (62/128 domain rejected) and sign/verify" {
  let c = toy_f79_b7()
  // Exactly 66 of 128 7-bit values (1..66) are valid; 62 of 128 (0 and 67..127) MUST reject!
  let mut valid_7bit = 0
  let mut rejected_7bit = 0
  for v = 0; v < 128; v = v + 1 {
    let b = Bytes::from_array([(v << 1).to_byte()])
    let parsed = bits2int(b, c.qlen_bits)
    assert_eq(parsed, BigInt::from_int(v))
    if parsed >= 1N && parsed < c.n {
      valid_7bit = valid_7bit + 1
    } else {
      rejected_7bit = rejected_7bit + 1
    }
  }
  assert_eq(valid_7bit, 66)
  assert_eq(rejected_7bit, 62)

  // Exercise live RFC 6979 signing across 64 distinct messages on toy curve and verify:
  // (a) DRBG rejection loop fires repeatedly (total rejected candidates > 0),
  // (b) every produced signature verifies under AllowHighS and (when normalized) StrictLowS!
  let d = 23N
  let q = scalar_mul_affine(c, d, c.generator())
  let mut total_drbg_rejects = 0
  let mut saw_retry = false
  for i = 0; i < 64; i = i + 1 {
    let h1 = sha256_utf8("toy-rfc6979-msg-" + i.to_string())
    let sig = sign_ref(c, d, h1, true).unwrap()
    total_drbg_rejects = total_drbg_rejects + sig.drbg_rejected_candidates
    if sig.drbg_rejected_candidates > 0 {
      saw_retry = true
    }
    assert_true(sig.k >= 1N && sig.k < c.n)
    assert_true(verify_hash_ref(c, q, h1, sig.r, sig.s_rfc6979, AllowHighS))
    assert_true(verify_hash_ref(c, q, h1, sig.r, sig.s_low, StrictLowS))
    if sig.was_high_s {
      assert_false(verify_hash_ref(c, q, h1, sig.r, sig.s_rfc6979, StrictLowS))
    }
  }
  // Expected ~64 * (62/66) ≈ 60 DRBG rejections across 64 signatures
  assert_true(saw_retry)
  assert_true(total_drbg_rejects >= 20)
}

///|
test "ALG-Q5: bits2int and bits2octets boundary values (0, n-1, n, n+1, 2^256-1)" {
  for c in [secp256k1(), secp256r1()] {
    let zero_b = bigint_to_bytes_be(0N, 32)
    let nm1_b = bigint_to_bytes_be(c.n - 1N, 32)
    let n_b = bigint_to_bytes_be(c.n, 32)
    let np1_b = bigint_to_bytes_be(c.n + 1N, 32)
    let max256 = (1N << 256) - 1N
    let max_b = bigint_to_bytes_be(max256, 32)

    assert_eq(bits2int(zero_b, 256), 0N)
    assert_eq(bits2int(nm1_b, 256), c.n - 1N)
    assert_eq(bits2int(n_b, 256), c.n)
    assert_eq(bits2int(np1_b, 256), c.n + 1N)
    assert_eq(bits2int(max_b, 256), max256)

    assert_eq(bits2octets(zero_b, c.n, 256, 32), zero_b)
    assert_eq(bits2octets(nm1_b, c.n, 256, 32), nm1_b)
    assert_eq(bits2octets(n_b, c.n, 256, 32), zero_b)
    assert_eq(bits2octets(np1_b, c.n, 256, 32), bigint_to_bytes_be(1N, 32))
    assert_eq(
      bits2octets(max_b, c.n, 256, 32),
      bigint_to_bytes_be(max256 - c.n, 32),
    )
  }
}

///|
test "CRYPTO-Q3: prehashed existential forgery demo verifies WITHOUT knowing private key (toy, secp256k1, secp256r1)" {
  for pair in [
    (toy_f79_b7(), 23N, 5N, 11N),
    (
      secp256k1(),
      hex_to_bigint(
        "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
      ),
      1337N,
      424242N,
    ),
    (
      secp256r1(),
      hex_to_bigint(
        "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
      ),
      77777N,
      99999N,
    ),
  ] {
    let (curve, secret_d, a, b) = pair
    // Forger receives ONLY public key Q (never secret_d!)
    let pub_q = scalar_mul_affine(curve, secret_d, curve.generator())
    let (z_forged, r_forged, s_forged) = forge_prehashed_ecdsa(
      curve, pub_q, a, b,
    ).unwrap()
    assert_true(verify_z_ref(curve, pub_q, z_forged, r_forged, s_forged, AllowHighS))
    assert_true(verify_z_ref(curve, pub_q, z_forged, r_forged, s_forged, StrictLowS))
  }
}

///|
test "FIPS 180-4 SHA-256 classic vectors and 55/56/63/64/112/128-byte block boundaries" {
  // Empty string (0 bytes, 1 block)
  assert_eq(
    bytes_to_hex(sha256_utf8("")),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  // Classic FIPS 180-4 short vector "abc" (3 bytes, 1 block)
  assert_eq(
    bytes_to_hex(sha256_utf8("abc")),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  // Exact 55-byte single-block padding boundary (55 + 1 + 0 + 8 = 64 bytes)
  assert_eq(
    bytes_to_hex(sha256(Bytes::make(55, b'a'))),
    "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318",
  )
  // Classic FIPS 180-4 56-byte two-block boundary vector
  assert_eq(
    bytes_to_hex(
      sha256_utf8("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // 63-byte two-block boundary
  assert_eq(
    bytes_to_hex(sha256(Bytes::make(63, b'a'))),
    "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34",
  )
  // Exact 64-byte full-block multi-block boundary (2 blocks)
  assert_eq(
    bytes_to_hex(sha256(Bytes::make(64, b'a'))),
    "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb",
  )
  // Classic FIPS 180-4 112-byte multi-block vector (2 blocks)
  assert_eq(
    bytes_to_hex(
      sha256_utf8(
        "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
      ),
    ),
    "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
  )
  // 128-byte exact 2-data-block / 3-padded-block multi-block input
  assert_eq(
    bytes_to_hex(sha256(Bytes::make(128, b'a'))),
    "6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e",
  )
}

///|
test "rcb_scalar_mul edge cases: k = 0, 1, -1, n-1, n, n+1 and identity base point across a=0 and a=-3" {
  for c in [toy_f79_b7(), secp256k1(), secp256r1()] {
    let g_aff = c.generator()
    let neg_g_aff = neg_affine(c, g_aff)
    let g_unit = RefProjPoint::from_affine(g_aff)
    let g_scaled = g_unit.scale(c, 17N)
    let inf_unit = RefProjPoint::infinity()
    let inf_scaled = inf_unit.scale(c, 23N)

    for g_proj in [g_unit, g_scaled] {
      // k = 0 -> Infinity
      let p0 = rcb_scalar_mul(c, 0N, g_proj)
      assert_true(p0.is_valid_on_curve(c))
      assert_eq(p0.to_affine(c), Some(Infinity))

      // k = 1 -> G
      let p1 = rcb_scalar_mul(c, 1N, g_proj)
      assert_true(p1.is_valid_on_curve(c))
      assert_eq(p1.to_affine(c), Some(g_aff))

      // k = -1 -> -G
      let pm1 = rcb_scalar_mul(c, -1N, g_proj)
      assert_true(pm1.is_valid_on_curve(c))
      assert_eq(pm1.to_affine(c), Some(neg_g_aff))

      // k = n - 1 -> -G, and [n - 1]G + G == Infinity
      let pnm1 = rcb_scalar_mul(c, c.n - 1N, g_proj)
      assert_true(pnm1.is_valid_on_curve(c))
      assert_eq(pnm1.to_affine(c), Some(neg_g_aff))
      let p_check = rcb_add(c, pnm1, g_proj)
      assert_true(p_check.is_valid_on_curve(c))
      assert_eq(p_check.to_affine(c), Some(Infinity))

      // k = n -> Infinity
      let pn = rcb_scalar_mul(c, c.n, g_proj)
      assert_true(pn.is_valid_on_curve(c))
      assert_eq(pn.to_affine(c), Some(Infinity))

      // k = n + 1 -> G
      let pnp1 = rcb_scalar_mul(c, c.n + 1N, g_proj)
      assert_true(pnp1.is_valid_on_curve(c))
      assert_eq(pnp1.to_affine(c), Some(g_aff))
    }

    // Identity base point (both canonical (0:1:0) and scaled (0:23:0)) stays Infinity for all scalars
    for inf_proj in [inf_unit, inf_scaled] {
      for k in [0N, 1N, 2N, 7N, -1N, c.n - 1N, c.n] {
        let q = rcb_scalar_mul(c, k, inf_proj)
        assert_true(q.is_valid_on_curve(c))
        assert_eq(q.to_affine(c), Some(Infinity))
      }
    }
  }
}
