///|
/// Exhaustive canonical binary codec test suite (`SCR-008`, `SCR-017`).

///|
fn expect_decode_err(
  input : Bytes,
  expected : @ct.ProtocolErrorCode,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> Unit raise {
  let actual = try {
    let _ = decode_canonical(input, ceiling~)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual, expected)
}

///|
fn expect_encode_err(
  value : CanonicalValue,
  expected : @ct.ProtocolErrorCode,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> Unit raise {
  let actual = try {
    let _ = encode_canonical(value, ceiling~)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual, expected)
}

///|
test "varint: minimal encoding boundaries, exact round-trip, and strict rejections" {
  let boundary_values : Array[(UInt64, Int32)] = [
    (0UL, 1),
    (1UL, 1),
    (127UL, 1),
    (128UL, 2),
    (16383UL, 2),
    (16384UL, 3),
    (2097151UL, 3),
    (2097152UL, 4),
    (0xFFFF_FFFFUL, 5),
    (0x7FFF_FFFF_FFFF_FFFFUL, 9),
    (0x8000_0000_0000_0000UL, 10),
    (0xFFFF_FFFF_FFFF_FFFFUL, 10),
  ]
  for pair in boundary_values {
    let (v, expected_len) = pair
    let enc = encode_uvarint(v)
    assert_eq(enc.length(), expected_len)
    assert_eq(uvarint_encoded_len(v), expected_len)
    let dec = decode_uvarint_exact(enc)
    assert_eq(dec, v)
    // Bijection check: encode(decode(b)) == b
    assert_eq(encode_uvarint(dec), enc)
  }

  // Non-minimal uvarints MUST fail with NonMinimalLength (1003)
  let non_minimal : Array[Bytes] = [
    b"\x80\x00", // 0 in 2 bytes
     b"\x81\x00", // 1 in 2 bytes
     b"\xff\x00", // 127 in 2 bytes
     b"\x80\x80\x00", // 0 in 3 bytes
     b"\x80\x81\x00", // 128 in 3 bytes
     b"\x80\x80\x80\x80\x80\x80\x80\x80\x80\x00", // 0 in 10 bytes
  ]
  for bad in non_minimal {
    let code = try {
      let _ = decode_uvarint_exact(bad)
      @ct.ProtocolErrorCode::Ok
    } catch {
      e => e.code()
    }
    assert_eq(code, @ct.ProtocolErrorCode::NonMinimalLength)
  }

  // Overflow (>64 bits or >10 bytes) & truncated MUST fail with InvalidEncoding (1001)
  let invalid_varints : Array[Bytes] = [
    b"", b"\x80", b"\x80\x80\x80", b"\x80\x80\x80\x80\x80\x80\x80\x80\x80\x02", // 2^64 overflow
     b"\xff\xff\xff\xff\xff\xff\xff\xff\xff\x7f", // overflow
     b"\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80\x01", // 11 bytes
  ]
  for bad in invalid_varints {
    let code = try {
      let _ = decode_uvarint_exact(bad)
      @ct.ProtocolErrorCode::Ok
    } catch {
      e => e.code()
    }
    assert_eq(code, @ct.ProtocolErrorCode::InvalidEncoding)
  }

  // Trailing byte after valid uvarint MUST fail with TrailingBytes (1002)
  let trailing_code = try {
    let _ = decode_uvarint_exact(b"\x01\x00")
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(trailing_code, @ct.ProtocolErrorCode::TrailingBytes)
}

///|
test "canonical_codec: all types, integer boundaries, and exact round-trip both directions" {
  let complex = CanonicalValue::record_sorted([
    ("z_last", U64(0xFFFF_FFFF_FFFF_FFFFUL)),
    ("aa_first", I64(-9223372036854775808L)),
    ("i64_max", I64(9223372036854775807L)),
    ("i32_min", I32(-2147483648)),
    ("i32_max", I32(2147483647)),
    ("u32_max", U32(0xFFFF_FFFFU)),
    ("u16_max", U16((65535).to_uint16())),
    ("u8_max", U8(b'\xff')),
    ("uvarint_max", UVarint(0xFFFF_FFFF_FFFF_FFFFUL)),
    ("bool_t", Bool(true)),
    ("bool_f", Bool(false)),
    ("null_v", Null),
    ("raw_bytes", Bytes(b"\x00\x01\x02\xff")),
    ("utf8_text", Text("selune-🚀-Ω")),
    (
      "nested_map",
      CanonicalValue::map_sorted([
        ("z", U8(b'\x02')),
        ("aa", U8(b'\x01')),
        ("", Null),
      ]),
    ),
    (
      "bmap",
      CanonicalValue::bytes_map_sorted([
        (b"\xff", Bool(true)),
        (b"\x00\x01", Bool(false)),
        (b"\x00", Null),
      ]),
    ),
    ("arr", Array([Null, U8(b'\x00'), I32(-1), Text("ok")])),
  ])

  let encoded = encode_canonical(complex)
  let decoded = decode_canonical(encoded)
  assert_eq(decoded, complex)
  // Exact byte-for-byte round-trip encode(decode(b)) == b
  let reencoded = encode_canonical(decoded)
  assert_eq(reencoded, encoded)

  // Verify map_sorted placed "aa" BEFORE "z" (UTF-8 lex order, NOT shortlex!)
  match decoded {
    Record(fields) => {
      assert_eq(fields[0].0, "aa_first")
      assert_eq(fields[fields.length() - 1].0, "z_last")
    }
    _ => assert_true(false)
  }

  // Pin deterministic canonical digest across all 4 targets (native/wasm/wasm-gc/js)
  let digest = canonical_digest(complex)
  assert_eq(digest, sha256_digest(encoded))
  assert_eq(
    digest.to_hex(),
    "41b894a14cc1c4dea24844450ce17bd37038832dcd1ddf7cc2e87eb5f62fc9c2",
  )
}

///|
test "canonical_codec: exhaustive prefix truncation, trailing bytes, and bit-flip bijectivity property" {
  let sample = CanonicalValue::map_sorted([
    ("alpha", U32(0x01020304U)),
    ("beta", Array([Bool(true), Bool(false), Null, I64(-42L)])),
    ("gamma", Bytes(b"\xde\xad\xbe\xef")),
    ("delta", Text("ok-Ω")),
    ("eps", UVarint(16384UL)),
    ("zeta", Record([("k1", U8(b'\x01')), ("k2", U16((513).to_uint16()))])),
  ])
  let encoded = encode_canonical(sample)
  assert_eq(decode_canonical(encoded), sample)

  // Every strict prefix 0..<len MUST fail with InvalidEncoding
  for cut = 0; cut < encoded.length(); cut = cut + 1 {
    let prefix_arr : Array[Byte] = Array(capacity=cut)
    for i = 0; i < cut; i = i + 1 {
      prefix_arr.push(encoded[i])
    }
    expect_decode_err(
      Bytes::from_array(prefix_arr),
      @ct.ProtocolErrorCode::InvalidEncoding,
    )
  }

  // Every single-byte suffix MUST fail with TrailingBytes
  for suffix in [b'\x00', b'\x01', b'\x7f', b'\x80', b'\xff'] {
    let padded : Array[Byte] = Array(capacity=encoded.length() + 1)
    for i = 0; i < encoded.length(); i = i + 1 {
      padded.push(encoded[i])
    }
    padded.push(suffix)
    expect_decode_err(
      Bytes::from_array(padded),
      @ct.ProtocolErrorCode::TrailingBytes,
    )
  }

  // SCR-017 core property: across deterministic byte mutations at every index,
  // whenever decode_canonical accepts mutated bytes, encode_canonical MUST
  // reproduce the exact same bytes bit-for-bit.
  let masks : Array[Int32] = [0x01, 0x02, 0x10, 0x80, 0xFF]
  let mut accepted_mutants = 0
  let mut rejected_mutants = 0
  for idx = 0; idx < encoded.length(); idx = idx + 1 {
    for mask in masks {
      let mut_arr : Array[Byte] = Array(capacity=encoded.length())
      for i = 0; i < encoded.length(); i = i + 1 {
        let b = if i == idx {
          (encoded[i].to_int() ^ mask).to_byte()
        } else {
          encoded[i]
        }
        mut_arr.push(b)
      }
      let mutated = Bytes::from_array(mut_arr)
      let decoded_opt : CanonicalValue? = Some(decode_canonical(mutated)) catch {
        e => {
          assert_true(e.numeric_code() >= 1001 && e.numeric_code() <= 1006)
          rejected_mutants = rejected_mutants + 1
          None
        }
      }
      match decoded_opt {
        Some(decoded) => {
          let reencoded = encode_canonical(decoded)
          assert_eq(reencoded, mutated)
          accepted_mutants = accepted_mutants + 1
        }
        None => ()
      }
    }
  }
  assert_true(accepted_mutants > 0)
  assert_true(rejected_mutants > 0)
}

///|
test "canonical_codec: map/record key permutation invariance and exact integer wire bytes" {
  // Exact fixed-width integer byte layouts pinned across all 4 targets
  assert_eq(encode_i32_be(-1), b"\xff\xff\xff\xff")
  assert_eq(encode_i32_be(-2147483648), b"\x80\x00\x00\x00")
  assert_eq(encode_i32_be(2147483647), b"\x7f\xff\xff\xff")
  assert_eq(encode_i64_be(-1L), b"\xff\xff\xff\xff\xff\xff\xff\xff")
  assert_eq(
    encode_i64_be(-9223372036854775808L),
    b"\x80\x00\x00\x00\x00\x00\x00\x00",
  )
  assert_eq(
    encode_u64_be(0xFFFF_FFFF_FFFF_FFFFUL),
    b"\xff\xff\xff\xff\xff\xff\xff\xff",
  )
  assert_eq(encode_u32_le(0x01020304U), b"\x04\x03\x02\x01")
  assert_eq(
    encode_u64_le(0x0102030405060708UL),
    b"\x08\x07\x06\x05\x04\x03\x02\x01",
  )
  assert_eq(encode_canonical(Null), b"\x00")
  assert_eq(encode_canonical(Bool(true)), b"\x01\x01")
  assert_eq(
    encode_canonical(Map([("a", U8(b'\x07'))])),
    b"\x21\x01\x01a\x02\x07",
  )

  // Permutation invariance: distinct input orders canonicalize to identical bytes
  let p1 = CanonicalValue::map_sorted([
    ("a", U8(b'\x01')),
    ("aa", U8(b'\x02')),
    ("b", U8(b'\x03')),
    ("z", U8(b'\x04')),
    ("Ω", U8(b'\x05')),
    ("🚀", U8(b'\x06')),
  ])
  let p2 = CanonicalValue::map_sorted([
    ("🚀", U8(b'\x06')),
    ("z", U8(b'\x04')),
    ("aa", U8(b'\x02')),
    ("Ω", U8(b'\x05')),
    ("b", U8(b'\x03')),
    ("a", U8(b'\x01')),
  ])
  let p3 = CanonicalValue::map_sorted([
    ("b", U8(b'\x03')),
    ("Ω", U8(b'\x05')),
    ("a", U8(b'\x01')),
    ("🚀", U8(b'\x06')),
    ("z", U8(b'\x04')),
    ("aa", U8(b'\x02')),
  ])
  let b1 = encode_canonical(p1)
  assert_eq(encode_canonical(p2), b1)
  assert_eq(encode_canonical(p3), b1)
  assert_eq(canonical_digest(p2), canonical_digest(p1))
  assert_eq(canonical_digest(p3), canonical_digest(p1))
}

///|
test "canonical_codec: reject non-minimal lengths, trailing bytes, duplicate & unsorted keys" {
  // 1. Non-minimal lengths in Bytes, Text, Array, Map, Record, UVarint
  expect_decode_err(b"\x10\x80\x00", @ct.ProtocolErrorCode::NonMinimalLength)
  expect_decode_err(b"\x11\x81\x00a", @ct.ProtocolErrorCode::NonMinimalLength)
  expect_decode_err(b"\x20\x80\x00", @ct.ProtocolErrorCode::NonMinimalLength)
  expect_decode_err(b"\x21\x80\x00", @ct.ProtocolErrorCode::NonMinimalLength)
  expect_decode_err(b"\x22\x80\x00", @ct.ProtocolErrorCode::NonMinimalLength)
  expect_decode_err(b"\x23\x80\x00", @ct.ProtocolErrorCode::NonMinimalLength)
  expect_decode_err(b"\x08\x80\x00", @ct.ProtocolErrorCode::NonMinimalLength)
  // Non-minimal key length inside a Map
  expect_decode_err(
    b"\x21\x01\x81\x00a\x00",
    @ct.ProtocolErrorCode::NonMinimalLength,
  )

  // 2. Trailing bytes on valid values
  expect_decode_err(b"\x00\x00", @ct.ProtocolErrorCode::TrailingBytes)
  expect_decode_err(b"\x01\x01\xff", @ct.ProtocolErrorCode::TrailingBytes)
  expect_decode_err(b"\x10\x02ab\x00", @ct.ProtocolErrorCode::TrailingBytes)

  // 3. Invalid bool byte, unknown tag, truncated inputs, invalid UTF-8
  expect_decode_err(b"\x01\x02", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_decode_err(b"\x01\xff", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_decode_err(b"\xfe", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_decode_err(b"", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_decode_err(b"\x05\x00\x01\x02", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_decode_err(b"\x11\x02\xc0\xaf", @ct.ProtocolErrorCode::InvalidEncoding)

  // 4. Out-of-order and duplicate Map keys on decode
  // Map { "b": Null, "a": Null } -> out-of-order
  expect_decode_err(
    b"\x21\x02\x01b\x00\x01a\x00",
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  // Map { "z": Null, "aa": Null } -> shortlex trap MUST be rejected (UTF-8 lex: "aa" < "z")
  expect_decode_err(
    b"\x21\x02\x01z\x00\x02aa\x00",
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  // Map { "a": Null, "a": Null } -> duplicate
  expect_decode_err(
    b"\x21\x02\x01a\x00\x01a\x00",
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  // Record { "k": Null, "k": Null } -> duplicate
  expect_decode_err(
    b"\x22\x02\x01k\x00\x01k\x00",
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  // BytesMap { b"\x02": Null, b"\x01": Null } -> out-of-order
  expect_decode_err(
    b"\x23\x02\x01\x02\x00\x01\x01\x00",
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  // BytesMap { b"\x01": Null, b"\x01": Null } -> duplicate
  expect_decode_err(
    b"\x23\x02\x01\x01\x00\x01\x01\x00",
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )

  // 5. Strict rejection on encode too (cannot emit non-canonical wire bytes)
  expect_encode_err(
    Map([("z", Null), ("aa", Null)]),
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  expect_encode_err(
    Map([("a", Null), ("a", U8(b'\x01'))]),
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  expect_encode_err(
    Record([("b", Null), ("a", Null)]),
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )
  expect_encode_err(
    BytesMap([(b"\x01", Null), (b"\x01", Null)]),
    @ct.ProtocolErrorCode::InvalidFieldOrder,
  )

  // 6. Sorted constructors reject duplicate keys
  let dup_err = try {
    let _ = CanonicalValue::map_sorted([("x", Null), ("a", Null), ("x", Null)])
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(dup_err, @ct.ProtocolErrorCode::InvalidFieldOrder)
}

///|
test "canonical_codec: strict depth, byte size, item count ceilings and allocation-bomb guard" {
  let base = @ct.ResourceCeiling::default_v030()

  // Depth limit exact boundary: max_depth = 3 accepts depth 3, rejects depth 4
  let depth_cap : @ct.ResourceCeiling = { ..base, max_depth: 3, }
  let d0 = CanonicalValue::Null
  let d1 = CanonicalValue::Array([d0])
  let d2 = CanonicalValue::Array([d1])
  let d3 = CanonicalValue::Array([d2])
  let d4 = CanonicalValue::Array([d3])

  let enc3 = encode_canonical(d3, ceiling=depth_cap)
  assert_eq(decode_canonical(enc3, ceiling=depth_cap), d3)

  // Depth 4 rejected on BOTH encode and decode
  expect_encode_err(
    d4,
    @ct.ProtocolErrorCode::DepthLimitExceeded,
    ceiling=depth_cap,
  )
  let enc4_unbounded = encode_canonical(d4)
  expect_decode_err(
    enc4_unbounded,
    @ct.ProtocolErrorCode::DepthLimitExceeded,
    ceiling=depth_cap,
  )

  // max_depth = 0 allows primitives, rejects even empty containers
  let depth0 : @ct.ResourceCeiling = { ..base, max_depth: 0, }
  assert_eq(
    decode_canonical(encode_canonical(Null, ceiling=depth0), ceiling=depth0),
    Null,
  )
  expect_encode_err(
    Array([]),
    @ct.ProtocolErrorCode::DepthLimitExceeded,
    ceiling=depth0,
  )
  expect_decode_err(
    b"\x20\x00",
    @ct.ProtocolErrorCode::DepthLimitExceeded,
    ceiling=depth0,
  )

  // Byte size limit exact boundary: max_bytes = 5
  let bytes_cap : @ct.ResourceCeiling = { ..base, max_bytes: 5, }
  let b3 = CanonicalValue::Bytes(b"abc") // 1 tag + 1 len + 3 payload = 5 bytes
  let b4 = CanonicalValue::Bytes(b"abcd") // 6 bytes
  let enc_b3 = encode_canonical(b3, ceiling=bytes_cap)
  assert_eq(enc_b3.length(), 5)
  assert_eq(decode_canonical(enc_b3, ceiling=bytes_cap), b3)
  expect_encode_err(
    b4,
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=bytes_cap,
  )
  let enc_b4 = encode_canonical(b4)
  expect_decode_err(
    enc_b4,
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=bytes_cap,
  )

  // Item limit exact boundary (cumulative across nested containers): max_items = 3
  let items_cap : @ct.ResourceCeiling = { ..base, max_items: 3, }
  let ok_items = CanonicalValue::Array([U8(b'\x01'), U8(b'\x02'), U8(b'\x03')])
  let enc_ok_items = encode_canonical(ok_items, ceiling=items_cap)
  assert_eq(decode_canonical(enc_ok_items, ceiling=items_cap), ok_items)

  let too_many_flat = CanonicalValue::Array([
    U8(b'\x01'),
    U8(b'\x02'),
    U8(b'\x03'),
    U8(b'\x04'),
  ])
  expect_encode_err(
    too_many_flat,
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=items_cap,
  )
  expect_decode_err(
    encode_canonical(too_many_flat),
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=items_cap,
  )

  // Nested cumulative items: outer 2 + inner 2 = 4 > 3 MUST fail
  let too_many_nested = CanonicalValue::Array([Array([Null, Null]), Null])
  // outer has 2 items, inner has 2 items -> cumulative 4 > 3
  expect_encode_err(
    too_many_nested,
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=items_cap,
  )
  expect_decode_err(
    encode_canonical(too_many_nested),
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=items_cap,
  )

  // Allocation-bomb DoS test: 6-byte input claiming 4 GiB Bytes or 16M Array items
  expect_decode_err(
    b"\x10\xff\xff\xff\xff\x0f",
    @ct.ProtocolErrorCode::SizeLimitExceeded,
  )
  expect_decode_err(
    b"\x20\xff\xff\xff\x07",
    @ct.ProtocolErrorCode::SizeLimitExceeded,
  )
  // Within max_items/max_bytes ceiling, but claiming more items than remaining bytes -> InvalidEncoding
  expect_decode_err(b"\x20\x64\x00", @ct.ProtocolErrorCode::InvalidEncoding)
  expect_decode_err(b"\x21\x10\x00", @ct.ProtocolErrorCode::InvalidEncoding)
}

///|
test "canonical_writer_reader: low-level fixed-width ints and stream round-trip" {
  let w = CanonicalWriter::new()
  w.write_bool(true)
  w.write_bool(false)
  w.write_u8(b'\xab')
  w.write_u16_be((0x1234).to_uint16())
  w.write_u32_be(0x89AB_CDEFU)
  w.write_u64_be(0x0123_4567_89AB_CDEFUL)
  w.write_u32_le(0xDEADBEEFU)
  w.write_u64_le(0xFEDC_BA98_7654_3210UL)
  w.write_i32_be(-2147483648)
  w.write_i64_be(-9223372036854775808L)
  w.write_uvarint(300UL)
  w.write_bytes(b"hello")
  w.write_text("selune-Ω")
  let d = sha256_digest(b"abc")
  w.write_digest32(d)

  let raw = w.to_bytes()
  assert_eq(raw.length(), w.length())

  let r = CanonicalReader::new(raw)
  assert_eq(r.read_bool(), true)
  assert_eq(r.read_bool(), false)
  assert_eq(r.read_u8(), b'\xab')
  assert_eq(r.read_u16_be(), (0x1234).to_uint16())
  assert_eq(r.read_u32_be(), 0x89AB_CDEFU)
  assert_eq(r.read_u64_be(), 0x0123_4567_89AB_CDEFUL)
  assert_eq(r.read_u32_le(), 0xDEADBEEFU)
  assert_eq(r.read_u64_le(), 0xFEDC_BA98_7654_3210UL)
  assert_eq(r.read_i32_be(), -2147483648)
  assert_eq(r.read_i64_be(), -9223372036854775808L)
  assert_eq(r.read_uvarint(), 300UL)
  assert_eq(r.read_bytes(), b"hello")
  assert_eq(r.read_text(), "selune-Ω")
  assert_eq(r.read_digest32(), d)
  assert_true(r.is_eof())
  r.finish()
}
