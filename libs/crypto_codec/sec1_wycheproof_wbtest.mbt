///|
/// Wycheproof ECDH invalid-point & malformed SEC1 public-key edge corpora
/// for `secp256k1` and `P-256` (`CAG-05`, `CAG-09`, `C13`, audit `09-best-practice-gap` F7).
///
/// Verifies BOTH:
/// 1. Fine-grained `Sec1RejectClass` via `classify_sec1_pubkey_strict`, and
/// 2. Canonical `CodecError` (`ProtocolErrorCode::InvalidEncoding` vs `TrailingBytes`)
///    via `decode_sec1_pubkey_strict`.

///|
fn sec1_test_hex(hex : String) -> Bytes raise {
  hex_to_bytes(hex)
}

///|
fn sec1_test_concat(parts : Array[Bytes]) -> Bytes {
  let mut total = 0
  for i = 0; i < parts.length(); i = i + 1 {
    total = total + parts[i].length()
  }
  let out = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for i = 0; i < parts.length(); i = i + 1 {
    let p = parts[i]
    for j = 0; j < p.length(); j = j + 1 {
      out[pos] = p[j]
      pos = pos + 1
    }
  }
  Bytes::from_array(out)
}

///|
fn sec1_test_slice(src : Bytes, start : Int32, len : Int32) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[start + i]
  }
  Bytes::from_array(out)
}

///|
fn sec1_test_expect_reject(
  curve : Sec1Curve,
  raw : Bytes,
  expected_class : Sec1RejectClass,
  expected_code : @ct.ProtocolErrorCode,
) -> Unit raise {
  assert_eq(classify_sec1_pubkey_strict(curve, raw), Err(expected_class))
  let actual_code = try {
    let _ = decode_sec1_pubkey_strict(curve, raw)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual_code, expected_code)
}

///|
test "sec1_c13_valid_roundtrip_secp256k1_and_p256" {
  // secp256k1 generator G (even y -> 0x02) and 2*G (even y -> 0x02)
  let k1_gx = sec1_test_hex(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_gy = sec1_test_hex(
    "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
  )
  let k1_uncomp = sec1_test_concat([b"\x04", k1_gx, k1_gy])
  let k1_comp = sec1_test_concat([b"\x02", k1_gx])
  let k1_from_u = decode_sec1_pubkey_strict(Sec1Curve::Secp256k1, k1_uncomp)
  let k1_from_c = decode_sec1_pubkey_strict(Sec1Curve::Secp256k1, k1_comp)
  assert_eq(k1_from_u.x, k1_gx)
  assert_eq(k1_from_u.y, k1_gy)
  assert_eq(k1_from_u.was_compressed, false)
  assert_eq(k1_from_c.x, k1_gx)
  assert_eq(k1_from_c.y, k1_gy)
  assert_eq(k1_from_c.was_compressed, true)
  assert_eq(encode_sec1_compressed(k1_from_u), k1_comp)
  assert_eq(encode_sec1_uncompressed(k1_from_c), k1_uncomp)

  // Negated generator -G uses odd tag 0x03 and recovers y = p - Gy
  let k1_neg_c = decode_sec1_pubkey_strict(
    Sec1Curve::Secp256k1,
    sec1_test_concat([b"\x03", k1_gx]),
  )
  assert_eq(k1_neg_c.x, k1_gx)
  assert_eq(
    encode_sec1_compressed(k1_neg_c),
    sec1_test_concat([b"\x03", k1_gx]),
  )
  let (k1_p, _, _) = sec1_curve_params(Sec1Curve::Secp256k1)
  assert_eq(
    sec1_bytes_to_bigint_be(k1_gy, 0, 32) +
    sec1_bytes_to_bigint_be(k1_neg_c.y, 0, 32),
    k1_p,
  )

  // secp256k1 2*G
  let k1_2gx = sec1_test_hex(
    "c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5",
  )
  let k1_2gy = sec1_test_hex(
    "1ae168fea63dc339a3c58419466ceaeef7f632653266d0e1236431a950cfe52a",
  )
  let k1_2g = decode_sec1_pubkey_strict(
    Sec1Curve::Secp256k1,
    sec1_test_concat([b"\x02", k1_2gx]),
  )
  assert_eq(k1_2g.y, k1_2gy)

  // P-256 generator G (odd y -> 0x03) and 2*G (odd y -> 0x03)
  let p_gx = sec1_test_hex(
    "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
  )
  let p_gy = sec1_test_hex(
    "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
  )
  let p_uncomp = sec1_test_concat([b"\x04", p_gx, p_gy])
  let p_comp = sec1_test_concat([b"\x03", p_gx])
  let p_from_u = decode_sec1_pubkey_strict(Sec1Curve::P256, p_uncomp)
  let p_from_c = decode_sec1_pubkey_strict(Sec1Curve::P256, p_comp)
  assert_eq(p_from_u.x, p_gx)
  assert_eq(p_from_u.y, p_gy)
  assert_eq(p_from_c.x, p_gx)
  assert_eq(p_from_c.y, p_gy)
  assert_eq(encode_sec1_compressed(p_from_u), p_comp)
  assert_eq(encode_sec1_uncompressed(p_from_c), p_uncomp)

  // Negated P-256 generator -G uses even tag 0x02 and recovers y = p - Gy
  let p_neg_c = decode_sec1_pubkey_strict(
    Sec1Curve::P256,
    sec1_test_concat([b"\x02", p_gx]),
  )
  let (p256_p, _, _) = sec1_curve_params(Sec1Curve::P256)
  assert_eq(
    sec1_bytes_to_bigint_be(p_gy, 0, 32) +
    sec1_bytes_to_bigint_be(p_neg_c.y, 0, 32),
    p256_p,
  )

  // P-256 2*G
  let p_2gx = sec1_test_hex(
    "7cf27b188d034f7e8a52380304b51ac3c08969e277f21b35a60b48fc47669978",
  )
  let p_2gy = sec1_test_hex(
    "07775510db8ed040293d9ac69f7430dbba7dade63ce982299e04b79d227873d1",
  )
  let p_2g = decode_sec1_pubkey_strict(
    Sec1Curve::P256,
    sec1_test_concat([b"\x03", p_2gx]),
  )
  assert_eq(p_2g.y, p_2gy)
}

///|
test "sec1_c13_wycheproof_ecdh_invalid_point_corpus_secp256k1" {
  let curve = Sec1Curve::Secp256k1
  let inv = @ct.ProtocolErrorCode::InvalidEncoding
  let trail = @ct.ProtocolErrorCode::TrailingBytes
  let gx = sec1_test_hex(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let gy = sec1_test_hex(
    "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
  )
  let p = sec1_test_hex(
    "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
  )
  let p_plus_1 = sec1_test_hex(
    "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc30",
  )
  let all_ff = sec1_test_hex(
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  )
  let zero32 = sec1_test_hex(
    "0000000000000000000000000000000000000000000000000000000000000000",
  )
  let one32 = sec1_test_hex(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let three32 = sec1_test_hex(
    "0000000000000000000000000000000000000000000000000000000000000003",
  )
  let gy_plus_1 = sec1_test_hex(
    "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b9",
  )
  let gy_minus_1 = sec1_test_hex(
    "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b7",
  )
  let gx_plus_1 = sec1_test_hex(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81799",
  )
  let p256_gx = sec1_test_hex(
    "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
  )
  let p256_gy = sec1_test_hex(
    "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
  )

  // 1. Empty & Point at infinity (canonical 0x00 and zero-padded 33/65-byte forms)
  sec1_test_expect_reject(curve, b"", Sec1RejectClass::EmptyInput, inv)
  sec1_test_expect_reject(curve, b"\x00", Sec1RejectClass::PointAtInfinity, inv)
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x00", zero32]),
    Sec1RejectClass::PointAtInfinity,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x00", zero32, zero32]),
    Sec1RejectClass::PointAtInfinity,
    inv,
  )

  // 2. Wrong / unsupported prefix bytes: 0x01, 0x05, 0x06/0x07 hybrid, 0x08, 0xFF
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x01", gx]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x01", gx, gy]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x05", gx]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x05", gx, gy]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x06", gx, gy]),
    Sec1RejectClass::HybridEncodingUnsupported,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x07", gx, gy]),
    Sec1RejectClass::HybridEncodingUnsupported,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x06", gx]),
    Sec1RejectClass::HybridEncodingUnsupported,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x08", gx, gy]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\xff", gx]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )

  // 3. Out-of-range coordinates (x >= p, y >= p — Wycheproof CoordinateOutOfRange)
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x02", p]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x03", p]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x02", p_plus_1]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x03", all_ff]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", p, gy]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", p_plus_1, gy]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", all_ff, gy]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, p]),
    Sec1RejectClass::CoordinateYOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, p_plus_1]),
    Sec1RejectClass::CoordinateYOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, all_ff]),
    Sec1RejectClass::CoordinateYOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", p, p]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )

  // 4. Off-curve / invalid-curve / origin / cross-curve points (Wycheproof InvalidPublic)
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", zero32, zero32]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, gy_plus_1]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, gy_minus_1]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx_plus_1, gy]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", one32, three32]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", zero32, one32]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  // Cross-curve attack: P-256 generator passed to secp256k1 decoder
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", p256_gx, p256_gy]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )

  // 5. Quadratic twist / non-residue compressed points (x in [0..31] where x^3 + 7 is QNR mod p)
  // Explicitly verify x = 5 (5^3 + 7 = 132 is QNR mod p_secp256k1) plus sweep small x.
  let five32 = sec1_test_hex(
    "0000000000000000000000000000000000000000000000000000000000000005",
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x02", five32]),
    Sec1RejectClass::CompressedNonResidue,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x03", five32]),
    Sec1RejectClass::CompressedNonResidue,
    inv,
  )
  let mut twist_count = 0
  let (k1_p, k1_a, k1_b) = sec1_curve_params(curve)
  let exp = (k1_p + @bigint.BigInt::from_int(1)) >> 2
  for cand = 0; cand < 32; cand = cand + 1 {
    let x_bi = @bigint.BigInt::from_int(cand)
    let rhs = sec1_curve_rhs(x_bi, k1_p, k1_a, k1_b)
    let y = sec1_mod_pow(rhs, exp, k1_p)
    if (y * y) % k1_p != rhs {
      twist_count = twist_count + 1
      let xb = sec1_bigint_to_bytes32_be(x_bi)
      sec1_test_expect_reject(
        curve,
        sec1_test_concat([b"\x02", xb]),
        Sec1RejectClass::CompressedNonResidue,
        inv,
      )
      sec1_test_expect_reject(
        curve,
        sec1_test_concat([b"\x03", xb]),
        Sec1RejectClass::CompressedNonResidue,
        inv,
      )
    }
  }
  assert_true(twist_count >= 10)

  // 6. Truncated & trailing bytes (compressed and uncompressed, incl. prefix/length mismatches)
  let valid_comp = sec1_test_concat([b"\x02", gx])
  let valid_uncomp = sec1_test_concat([b"\x04", gx, gy])
  sec1_test_expect_reject(
    curve,
    b"\x02",
    Sec1RejectClass::TruncatedCompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_slice(valid_comp, 0, 32),
    Sec1RejectClass::TruncatedCompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([valid_comp, b"\x00"]),
    Sec1RejectClass::TrailingBytesCompressed,
    trail,
  )
  // Wycheproof classic: 0x02 compressed prefix with 64-byte (x || y) uncompressed body
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x02", gx, gy]),
    Sec1RejectClass::TrailingBytesCompressed,
    trail,
  )
  sec1_test_expect_reject(
    curve,
    b"\x04",
    Sec1RejectClass::TruncatedUncompressed,
    inv,
  )
  // Wycheproof classic: 0x04 uncompressed prefix with 32-byte x-only compressed body
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx]),
    Sec1RejectClass::TruncatedUncompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_slice(valid_uncomp, 0, 64),
    Sec1RejectClass::TruncatedUncompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([valid_uncomp, b"\x00"]),
    Sec1RejectClass::TrailingBytesUncompressed,
    trail,
  )
}

///|
test "sec1_c13_wycheproof_ecdh_invalid_point_corpus_p256" {
  let curve = Sec1Curve::P256
  let inv = @ct.ProtocolErrorCode::InvalidEncoding
  let trail = @ct.ProtocolErrorCode::TrailingBytes
  let gx = sec1_test_hex(
    "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
  )
  let gy = sec1_test_hex(
    "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
  )
  let p = sec1_test_hex(
    "ffffffff00000001000000000000000000000000ffffffffffffffffffffffff",
  )
  let p_plus_1 = sec1_test_hex(
    "ffffffff00000001000000000000000000000001000000000000000000000000",
  )
  let p_overflow = sec1_test_hex(
    "ffffffff00000002000000000000000000000000ffffffffffffffffffffffff",
  )
  let all_ff = sec1_test_hex(
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  )
  let zero32 = sec1_test_hex(
    "0000000000000000000000000000000000000000000000000000000000000000",
  )
  let two32 = sec1_test_hex(
    "0000000000000000000000000000000000000000000000000000000000000002",
  )
  let gy_plus_1 = sec1_test_hex(
    "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f6",
  )
  let gy_minus_1 = sec1_test_hex(
    "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f4",
  )
  let gx_plus_1 = sec1_test_hex(
    "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c297",
  )
  let k1_gx = sec1_test_hex(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_gy = sec1_test_hex(
    "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
  )

  // 1. Empty & Point at infinity
  sec1_test_expect_reject(curve, b"", Sec1RejectClass::EmptyInput, inv)
  sec1_test_expect_reject(curve, b"\x00", Sec1RejectClass::PointAtInfinity, inv)
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x00", zero32]),
    Sec1RejectClass::PointAtInfinity,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x00", zero32, zero32]),
    Sec1RejectClass::PointAtInfinity,
    inv,
  )

  // 2. Wrong prefixes: 0x01, 0x05, 0x06/0x07 hybrid, 0x80
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x01", gx]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x05", gx, gy]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x06", gx, gy]),
    Sec1RejectClass::HybridEncodingUnsupported,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x07", gx, gy]),
    Sec1RejectClass::HybridEncodingUnsupported,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x80", gx]),
    Sec1RejectClass::UnknownPrefixByte,
    inv,
  )

  // 3. Coordinates >= p (Wycheproof P-256 non-canonical modular wrap vectors)
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x02", p]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x03", p_plus_1]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x02", p_overflow]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x03", all_ff]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", p, gy]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", p_overflow, gy]),
    Sec1RejectClass::CoordinateXOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, p]),
    Sec1RejectClass::CoordinateYOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, p_plus_1]),
    Sec1RejectClass::CoordinateYOutOfRange,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, all_ff]),
    Sec1RejectClass::CoordinateYOutOfRange,
    inv,
  )

  // 4. Off-curve / small-order invalid-curve / origin / cross-curve points
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", zero32, zero32]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", two32, two32]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, gy_plus_1]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx, gy_minus_1]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx_plus_1, gy]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )
  // Cross-curve attack: secp256k1 generator passed to P-256 decoder
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", k1_gx, k1_gy]),
    Sec1RejectClass::PointNotOnCurve,
    inv,
  )

  // 5. Quadratic twist / non-residue compressed points on P-256
  let mut twist_count = 0
  let (p256_p, p256_a, p256_b) = sec1_curve_params(curve)
  let exp = (p256_p + @bigint.BigInt::from_int(1)) >> 2
  for cand = 0; cand < 32; cand = cand + 1 {
    let x_bi = @bigint.BigInt::from_int(cand)
    let rhs = sec1_curve_rhs(x_bi, p256_p, p256_a, p256_b)
    let y = sec1_mod_pow(rhs, exp, p256_p)
    if (y * y) % p256_p != rhs {
      twist_count = twist_count + 1
      let xb = sec1_bigint_to_bytes32_be(x_bi)
      sec1_test_expect_reject(
        curve,
        sec1_test_concat([b"\x02", xb]),
        Sec1RejectClass::CompressedNonResidue,
        inv,
      )
      sec1_test_expect_reject(
        curve,
        sec1_test_concat([b"\x03", xb]),
        Sec1RejectClass::CompressedNonResidue,
        inv,
      )
    }
  }
  assert_true(twist_count >= 10)

  // 6. Truncated & trailing bytes (compressed and uncompressed)
  let valid_comp = sec1_test_concat([b"\x03", gx])
  let valid_uncomp = sec1_test_concat([b"\x04", gx, gy])
  sec1_test_expect_reject(
    curve,
    b"\x03",
    Sec1RejectClass::TruncatedCompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_slice(valid_comp, 0, 32),
    Sec1RejectClass::TruncatedCompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([valid_comp, b"\x00"]),
    Sec1RejectClass::TrailingBytesCompressed,
    trail,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x03", gx, gy]),
    Sec1RejectClass::TrailingBytesCompressed,
    trail,
  )
  sec1_test_expect_reject(
    curve,
    b"\x04",
    Sec1RejectClass::TruncatedUncompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([b"\x04", gx]),
    Sec1RejectClass::TruncatedUncompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_slice(valid_uncomp, 0, 64),
    Sec1RejectClass::TruncatedUncompressed,
    inv,
  )
  sec1_test_expect_reject(
    curve,
    sec1_test_concat([valid_uncomp, b"\x00"]),
    Sec1RejectClass::TrailingBytesUncompressed,
    trail,
  )
}

///|
test "V032-H-008: SEC 1 curve parameters are initialized once (request-count independent) and hex/UTF-8 case policies are preserved" {
  // 1. Curve parameter initialization count is strictly constant (2: secp256k1 + P-256)
  //    regardless of how many SEC 1 decodes are executed.
  let init_before = k_sec1_param_init_count.val
  assert_eq(init_before, 2)

  let k1_gx = sec1_test_hex(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_gy = sec1_test_hex(
    "483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8",
  )
  let p2_gx = sec1_test_hex(
    "6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
  )
  let p2_gy = sec1_test_hex(
    "4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5",
  )
  let k1_comp = sec1_test_concat([b"\x02", k1_gx])
  let k1_uncomp = sec1_test_concat([b"\x04", k1_gx, k1_gy])
  let p2_comp = sec1_test_concat([b"\x03", p2_gx])
  let p2_uncomp = sec1_test_concat([b"\x04", p2_gx, p2_gy])

  for _i = 0; _i < 50; _i = _i + 1 {
    let dk1c = classify_sec1_pubkey_strict(Sec1Curve::Secp256k1, k1_comp).unwrap()
    assert_eq(dk1c.y, k1_gy)
    let dk1u = classify_sec1_pubkey_strict(Sec1Curve::Secp256k1, k1_uncomp).unwrap()
    assert_eq(dk1u.x, k1_gx)
    let dp2c = classify_sec1_pubkey_strict(Sec1Curve::P256, p2_comp).unwrap()
    assert_eq(dp2c.y, p2_gy)
    let dp2u = classify_sec1_pubkey_strict(Sec1Curve::P256, p2_uncomp).unwrap()
    assert_eq(dp2u.x, p2_gx)
    // Malformed point negative controls inside repeated loop
    assert_eq(
      classify_sec1_pubkey_strict(Sec1Curve::Secp256k1, b"\x00"),
      Err(Sec1RejectClass::PointAtInfinity),
    )
    assert_eq(
      classify_sec1_pubkey_strict(Sec1Curve::P256, b"\x06"),
      Err(Sec1RejectClass::HybridEncodingUnsupported),
    )
  }
  assert_eq(k_sec1_param_init_count.val, init_before)

  // 2. Documented hex_to_bytes case policy: accepts lower, upper, mixed; bytes_to_hex emits lowercase
  let lower_b = hex_to_bytes("0123456789abcdef")
  let upper_b = hex_to_bytes("0123456789ABCDEF")
  let mixed_b = hex_to_bytes("0123456789AbCdEf")
  assert_eq(lower_b, upper_b)
  assert_eq(lower_b, mixed_b)
  assert_eq(bytes_to_hex(upper_b), "0123456789abcdef")
  assert_eq(hex_to_bytes(""), b"")

  // 3. Negative controls for hex_to_bytes: odd length, 0x prefix, whitespace, invalid char, non-ASCII
  let bad_hex_inputs : Array[String] = [
    "a", "abc", "0x1234", " 00", "00 ", "0g", "0G", "é0",
  ]
  for bad in bad_hex_inputs {
    let mut rejected = false
    try {
      ignore(hex_to_bytes(bad))
    } catch {
      e => {
        assert_eq(e.code(), @ct.ProtocolErrorCode::InvalidEncoding)
        rejected = true
      }
    }
    assert_true(rejected)
  }

  // 4. Negative controls for strict RFC 3629 UTF-8 decoder: overlong, surrogate, >U+10FFFF, truncated
  let bad_utf8_inputs : Array[Bytes] = [
    b"\xC0\xAF", // overlong '/'
    b"\xE0\x80\xAF", // overlong 3-byte
    b"\xED\xA0\x80", // UTF-16 high surrogate U+D800
    b"\xF4\x90\x80\x80", // U+110000 (> U+10FFFF)
    b"\xE2\x82", // truncated 3-byte
  ]
  for bad_u in bad_utf8_inputs {
    let mut rejected = false
    try {
      ignore(utf8_decode_strict(bad_u))
    } catch {
      e => {
        assert_eq(e.code(), @ct.ProtocolErrorCode::InvalidEncoding)
        rejected = true
      }
    }
    assert_true(rejected)
  }
}
