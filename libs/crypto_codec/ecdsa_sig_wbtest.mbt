///|
/// Strict BIP-66 ASN.1 DER and fixed 64-byte IEEE P1363 / CIP-49 ECDSA
/// signature codec test suite (`ECDSA-008`, `ECDSA-009`, `SCR-008`, `SCR-017`).

///|
fn u256_from_byte(v : Byte) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  out[31] = v
  Bytes::from_array(out)
}

///|
fn u256_with_msb(msb : Byte, lsb : Byte) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  out[0] = msb
  out[31] = lsb
  Bytes::from_array(out)
}

///|
fn expect_der_decode_err(
  der : Bytes,
  expected : @ct.ProtocolErrorCode,
) -> Unit raise {
  let actual = try {
    let _ = decode_ecdsa_der_strict(der)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual, expected)
}

///|
fn expect_der_encode_err(
  sig : RawEcdsaSignature,
  expected : @ct.ProtocolErrorCode,
) -> Unit raise {
  let actual = try {
    let _ = encode_ecdsa_der(sig)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual, expected)
}

///|
fn expect_p1363_decode_err(
  raw : Bytes,
  expected : @ct.ProtocolErrorCode,
) -> Unit raise {
  let actual = try {
    let _ = decode_ecdsa_p1363_exact(raw)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual, expected)
}

///|
fn expect_p1363_encode_err(
  sig : RawEcdsaSignature,
  expected : @ct.ProtocolErrorCode,
) -> Unit raise {
  let actual = try {
    let _ = encode_ecdsa_p1363(sig)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual, expected)
}

///|
test "ecdsa_der: BIP-66 minimal encoding boundaries and exact bidirectional round-trip" {
  // 1. Minimal values r = 1, s = 1 -> 8-byte DER
  let min_sig : RawEcdsaSignature = {
    r: u256_from_byte(b'\x01'),
    s: u256_from_byte(b'\x01'),
  }
  let min_der = encode_ecdsa_der(min_sig)
  assert_eq(min_der, b"\x30\x06\x02\x01\x01\x02\x01\x01")
  assert_eq(decode_ecdsa_der_strict(min_der), min_sig)
  assert_eq(encode_ecdsa_der(decode_ecdsa_der_strict(min_der)), min_der)

  // 2. MSB 0x7f (no pad) vs 0x80 (leading 0x00 pad) on short 1-byte scalars
  let short_msb : RawEcdsaSignature = {
    r: u256_from_byte(b'\x7f'),
    s: u256_from_byte(b'\x80'),
  }
  let short_der = encode_ecdsa_der(short_msb)
  assert_eq(short_der, b"\x30\x07\x02\x01\x7f\x02\x02\x00\x80")
  assert_eq(decode_ecdsa_der_strict(short_der), short_msb)

  // 3. Full 32-byte MSB 0x7f (32-byte DER int) vs MSB 0x80 (33-byte DER int with 0x00)
  let wide_mix : RawEcdsaSignature = {
    r: u256_with_msb(b'\x7f', b'\x01'),
    s: u256_with_msb(b'\x80', b'\x02'),
  }
  let wide_mix_der = encode_ecdsa_der(wide_mix)
  assert_eq(wide_mix_der.length(), 71)
  assert_eq(wide_mix_der[0], b'\x30')
  assert_eq(wide_mix_der[1], (69).to_byte())
  assert_eq(wide_mix_der[2], b'\x02')
  assert_eq(wide_mix_der[3], (32).to_byte())
  assert_eq(wide_mix_der[4], b'\x7f')
  assert_eq(wide_mix_der[36], b'\x02')
  assert_eq(wide_mix_der[37], (33).to_byte())
  assert_eq(wide_mix_der[38], b'\x00')
  assert_eq(wide_mix_der[39], b'\x80')
  assert_eq(decode_ecdsa_der_strict(wide_mix_der), wide_mix)
  assert_eq(
    encode_ecdsa_der(decode_ecdsa_der_strict(wide_mix_der)),
    wide_mix_der,
  )

  // 4. Maximum 32-byte values (r = 2^256 - 1, s = 2^256 - 1) -> 72-byte DER
  let max_sig : RawEcdsaSignature = {
    r: repeat_byte(b'\xff', 32),
    s: repeat_byte(b'\xff', 32),
  }
  let max_der = encode_ecdsa_der(max_sig)
  assert_eq(max_der.length(), 72)
  assert_eq(max_der[1], (70).to_byte())
  assert_eq(decode_ecdsa_der_strict(max_der), max_sig)
  assert_eq(encode_ecdsa_der(decode_ecdsa_der_strict(max_der)), max_der)

  // 5. Real-world RFC 6979 Appendix A.2.5 P-256 "sample" signature round-trip
  let rfc6979_sig : RawEcdsaSignature = {
    r: hex_to_bytes(
      "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
    ),
    s: hex_to_bytes(
      "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
    ),
  }
  let rfc_der = encode_ecdsa_der(rfc6979_sig)
  assert_eq(rfc_der.length(), 72)
  assert_eq(decode_ecdsa_der_strict(rfc_der), rfc6979_sig)
  assert_eq(encode_ecdsa_der(decode_ecdsa_der_strict(rfc_der)), rfc_der)
  // Pinned SHA-256 of DER bytes across all 4 targets
  assert_eq(
    sha256_hex(rfc_der),
    sha256_hex(
      encode_ecdsa_der(
        decode_ecdsa_p1363_exact(encode_ecdsa_p1363(rfc6979_sig)),
      ),
    ),
  )
}

///|
test "ecdsa_der: strict BIP-66 negative controls (long-form, negative MSB, redundant 0x00, trailing, overflow, zero, truncated)" {
  // 1. Empty / truncated header / wrong outer tag
  expect_der_decode_err(b"", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_der_decode_err(b"\x30", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_der_decode_err(
    b"\x31\x06\x02\x01\x01\x02\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 2. Long-form and indefinite lengths -> NonMinimalLength
  expect_der_decode_err(
    b"\x30\x81\x06\x02\x01\x01\x02\x01\x01",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )
  expect_der_decode_err(
    b"\x30\x80\x02\x01\x01\x02\x01\x01\x00\x00",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )
  expect_der_decode_err(
    b"\x30\x07\x02\x81\x01\x01\x02\x01\x01",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )
  expect_der_decode_err(
    b"\x30\x07\x02\x01\x01\x02\x81\x01\x01",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )

  // 3. Trailing bytes (outside SEQUENCE and inside SEQUENCE) -> TrailingBytes
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x01\x02\x01\x01\x00",
    @ct.ProtocolErrorCode::TrailingBytes,
  )
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x01\x02\x01\x01\x01",
    @ct.ProtocolErrorCode::TrailingBytes,
  )
  expect_der_decode_err(
    b"\x30\x07\x02\x01\x01\x02\x01\x01\x00",
    @ct.ProtocolErrorCode::TrailingBytes,
  )

  // 4. Truncated DER payloads -> InvalidEncoding
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x01\x02\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x08\x02\x01\x01\x02\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x04\x02\x01\x01\x02",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x06\x02\x05\x01\x02\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 5. Wrong integer tags & empty integers -> InvalidEncoding
  expect_der_decode_err(
    b"\x30\x06\x03\x01\x01\x02\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x01\x04\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x05\x02\x00\x02\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x05\x02\x01\x01\x02\x00",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 6. Negative integers (MSB >= 0x80 without leading 0x00) -> InvalidEncoding
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x80\x02\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x01\x02\x01\xff",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 7. Unnecessary leading 0x00 padding -> NonMinimalLength
  expect_der_decode_err(
    b"\x30\x07\x02\x02\x00\x7f\x02\x01\x01",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )
  expect_der_decode_err(
    b"\x30\x07\x02\x01\x01\x02\x02\x00\x01",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )
  expect_der_decode_err(
    b"\x30\x07\x02\x02\x00\x00\x02\x01\x01",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )
  expect_der_decode_err(
    b"\x30\x08\x02\x03\x00\x00\x80\x02\x01\x01",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )

  // 8. Zero r or zero s -> InvalidEncoding
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x00\x02\x01\x01",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_decode_err(
    b"\x30\x06\x02\x01\x01\x02\x01\x00",
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 9. 33-byte integer WITHOUT leading 0x00 (overflow > 32 unsigned bytes) -> InvalidEncoding
  let ovf33_r : Array[Byte] = Array(capacity=40)
  ovf33_r.push(b'\x30')
  ovf33_r.push((38).to_byte())
  ovf33_r.push(b'\x02')
  ovf33_r.push((33).to_byte())
  ovf33_r.push(b'\x01')
  for i = 0; i < 32; i = i + 1 {
    ovf33_r.push(b'\x00')
  }
  ovf33_r.push(b'\x02')
  ovf33_r.push(b'\x01')
  ovf33_r.push(b'\x01')
  expect_der_decode_err(
    Bytes::from_array(ovf33_r),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 10. 34-byte integer WITH leading 0x00 + 0x80 (33 unsigned bytes overflow) -> InvalidEncoding
  let ovf34_s : Array[Byte] = Array(capacity=41)
  ovf34_s.push(b'\x30')
  ovf34_s.push((39).to_byte())
  ovf34_s.push(b'\x02')
  ovf34_s.push(b'\x01')
  ovf34_s.push(b'\x01')
  ovf34_s.push(b'\x02')
  ovf34_s.push((34).to_byte())
  ovf34_s.push(b'\x00')
  ovf34_s.push(b'\x80')
  for i = 0; i < 32; i = i + 1 {
    ovf34_s.push(b'\x00')
  }
  expect_der_decode_err(
    Bytes::from_array(ovf34_s),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 11. Encode DER rejects non-32-byte or all-zero components -> InvalidEncoding
  let zero32 = repeat_byte(b'\x00', 32)
  let one32 = u256_from_byte(b'\x01')
  expect_der_encode_err(
    { r: zero32, s: one32, },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_encode_err(
    { r: one32, s: zero32, },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_encode_err(
    { r: repeat_byte(b'\x01', 31), s: one32, },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_der_encode_err(
    { r: one32, s: repeat_byte(b'\x01', 33), },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
}

///|
test "ecdsa_p1363: exact 64-byte round-trip and length/zero rejections" {
  let sig : RawEcdsaSignature = {
    r: hex_to_bytes(
      "0000000000000000000000000000000000000000000000000000000000000001",
    ),
    s: hex_to_bytes(
      "7fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0",
    ),
  }
  let raw = encode_ecdsa_p1363(sig)
  assert_eq(raw.length(), 64)
  assert_eq(
    bytes_to_hex(raw),
    "00000000000000000000000000000000000000000000000000000000000000017fffffffffffffffffffffffffffffff5d576e7357a4501ddfe92f46681b20a0",
  )
  let decoded = decode_ecdsa_p1363_exact(raw)
  assert_eq(decoded, sig)
  assert_eq(encode_ecdsa_p1363(decoded), raw)

  // Wrong lengths (0, 63, 65) -> InvalidEncoding
  expect_p1363_decode_err(b"", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_p1363_decode_err(
    repeat_byte(b'\x01', 63),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_p1363_decode_err(
    repeat_byte(b'\x01', 65),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // All-zero r or all-zero s in 64-byte raw input -> InvalidEncoding
  let zero_r_arr = FixedArray::make(64, b'\x00')
  zero_r_arr[63] = b'\x01'
  expect_p1363_decode_err(
    Bytes::from_array(zero_r_arr),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  let zero_s_arr = FixedArray::make(64, b'\x00')
  zero_s_arr[31] = b'\x01'
  expect_p1363_decode_err(
    Bytes::from_array(zero_s_arr),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // Encode P1363 rejects wrong component lengths and all-zero components
  let zero32 = repeat_byte(b'\x00', 32)
  let one32 = u256_from_byte(b'\x01')
  expect_p1363_encode_err(
    { r: repeat_byte(b'\x01', 31), s: one32, },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_p1363_encode_err(
    { r: one32, s: repeat_byte(b'\x01', 33), },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_p1363_encode_err(
    { r: zero32, s: one32, },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
  expect_p1363_encode_err(
    { r: one32, s: zero32, },
    @ct.ProtocolErrorCode::InvalidEncoding,
  )
}

///|
test "ecdsa_der: exhaustive prefix truncation and bit-flip bijectivity property" {
  let sig : RawEcdsaSignature = {
    r: hex_to_bytes(
      "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    ),
    s: hex_to_bytes(
      "8000000000000000000000000000000000000000000000000000000000000001",
    ),
  }
  let der = encode_ecdsa_der(sig)

  // Every strict prefix MUST fail with InvalidEncoding
  for cut = 0; cut < der.length(); cut = cut + 1 {
    let prefix : Array[Byte] = Array(capacity=cut)
    for i = 0; i < cut; i = i + 1 {
      prefix.push(der[i])
    }
    expect_der_decode_err(
      Bytes::from_array(prefix),
      @ct.ProtocolErrorCode::InvalidEncoding,
    )
  }

  // Every accepted single-byte mutation MUST round-trip identically bit-for-bit
  let masks : Array[Int32] = [0x01, 0x02, 0x80, 0xFF]
  let mut accepted = 0
  let mut rejected = 0
  for idx = 0; idx < der.length(); idx = idx + 1 {
    for mask in masks {
      let arr : Array[Byte] = Array(capacity=der.length())
      for i = 0; i < der.length(); i = i + 1 {
        arr.push(
          if i == idx {
            (der[i].to_int() ^ mask).to_byte()
          } else {
            der[i]
          },
        )
      }
      let mutated = Bytes::from_array(arr)
      let parsed_opt : RawEcdsaSignature? = Some(
        decode_ecdsa_der_strict(mutated),
      ) catch {
        e => {
          assert_true(e.numeric_code() >= 1001 && e.numeric_code() <= 1003)
          rejected = rejected + 1
          None
        }
      }
      match parsed_opt {
        Some(parsed) => {
          assert_eq(encode_ecdsa_der(parsed), mutated)
          accepted = accepted + 1
        }
        None => ()
      }
    }
  }
  assert_true(accepted > 0)
  assert_true(rejected > 0)
}

///|
fn assert_strict_der_reject_code(
  der : Bytes,
  expected_code : @ct.ProtocolErrorCode,
  label : String,
) -> Unit raise {
  try {
    let _ = decode_ecdsa_der_strict(der)
    abort("expected decode_ecdsa_der_strict rejection for " + label)
  } catch {
    e => assert_eq(e.code(), expected_code)
  }
}

///|
fn assert_bip66_reject(
  der : Bytes,
  expected_code : @ct.ProtocolErrorCode,
  label : String,
) -> Unit raise {
  try {
    let _ = decode_ecdsa_der_bip66(der)
    abort("expected decode_ecdsa_der_bip66 rejection for " + label)
  } catch {
    e => assert_eq(e.code(), expected_code)
  }
}

///|
test "V032-H-011: shared proof-enabled DER framing kernel strict vs Bitcoin BIP-66 parity and profile boundary negative controls" {
  // 1. Canonical non-zero DER signatures decode identically across both strict and BIP-66 routes
  let valid_der = hex_to_bytes(
    "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69",
  )
  let strict_ok = decode_ecdsa_der_strict(valid_der)
  let bip66_ok = decode_ecdsa_der_bip66(valid_der)
  assert_eq(strict_ok, bip66_ok)
  assert_eq(encode_ecdsa_der(bip66_ok), valid_der)

  // 2. Canonical zero integer (`02 01 00`): admitted structurally by BIP-66, rejected by strict DER
  let zero_r = hex_to_bytes("3006020100020101")
  let zero_s = hex_to_bytes("3006020101020100")
  let zero_both = hex_to_bytes("3006020100020100")
  let z32 = Bytes::make(32, b'\x00')
  let o32 = hex_to_bytes(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  assert_eq(decode_ecdsa_der_bip66(zero_r), { r: z32, s: o32 })
  assert_eq(decode_ecdsa_der_bip66(zero_s), { r: o32, s: z32 })
  assert_eq(decode_ecdsa_der_bip66(zero_both), { r: z32, s: z32 })
  assert_strict_der_reject_code(
    zero_r,
    @ct.ProtocolErrorCode::InvalidEncoding,
    "strict zero r",
  )
  assert_strict_der_reject_code(
    zero_s,
    @ct.ProtocolErrorCode::InvalidEncoding,
    "strict zero s",
  )
  assert_strict_der_reject_code(
    zero_both,
    @ct.ProtocolErrorCode::InvalidEncoding,
    "strict zero both",
  )

  // 3. Negative controls: non-canonical zero (`02 02 00 00`), redundant `0x00`, negative MSB,
  //    long-form length, zero-length integer, >32 unsigned bytes, truncation, and trailing bytes
  //    MUST be rejected with identical ProtocolErrorCode on BOTH strict and BIP-66 routes.
  let bad_cases : Array[(String, String, @ct.ProtocolErrorCode)] = [
    ("non_canonical_zero_r", "300702020000020101", @ct.ProtocolErrorCode::NonMinimalLength),
    ("non_canonical_zero_s", "300702010102020000", @ct.ProtocolErrorCode::NonMinimalLength),
    ("redundant_pad_r", "300702020001020101", @ct.ProtocolErrorCode::NonMinimalLength),
    ("redundant_pad_s", "30070201010202007f", @ct.ProtocolErrorCode::NonMinimalLength),
    ("negative_msb_r", "3006020180020101", @ct.ProtocolErrorCode::InvalidEncoding),
    ("negative_msb_s", "30060201010201ff", @ct.ProtocolErrorCode::InvalidEncoding),
    ("zero_len_int_r", "30050200020101", @ct.ProtocolErrorCode::InvalidEncoding),
    ("long_form_seq_len", "308106020101020101", @ct.ProtocolErrorCode::NonMinimalLength),
    ("long_form_int_len", "300702810101020101", @ct.ProtocolErrorCode::NonMinimalLength),
    ("trailing_outer", "300602010102010100", @ct.ProtocolErrorCode::TrailingBytes),
    ("trailing_inner", "300702010102010100", @ct.ProtocolErrorCode::TrailingBytes),
    ("truncated_seq", "30060201010201", @ct.ProtocolErrorCode::InvalidEncoding),
    ("over_32_bytes_r", "3026022101" + "0000000000000000000000000000000000000000000000000000000000000000" + "020101", @ct.ProtocolErrorCode::InvalidEncoding),
  ]
  for item in bad_cases {
    let (label, hex_s, code) = item
    let b = hex_to_bytes(hex_s)
    assert_strict_der_reject_code(b, code, "strict:" + label)
    assert_bip66_reject(b, code, "bip66:" + label)
  }
}
