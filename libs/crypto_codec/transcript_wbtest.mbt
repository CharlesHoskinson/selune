///|
/// Domain-separated versioned transcript framer test suite (`SCR-008`, `SCR-017`).

///|
fn sample_header() -> @ct.TranscriptHeader {
  {
    protocol_id: "selune.frost.sign",
    version: 1,
    suite: @ct.CryptoSuite::FrostEd25519,
    role: "coordinator",
    message_type: "round1-commit",
  }
}

///|
fn expect_tx_decode_err(
  input : Bytes,
  expected : @ct.ProtocolErrorCode,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> Unit raise {
  let actual = try {
    let _ = decode_transcript(input, ceiling~)
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(actual, expected)
}

///|
test "transcript: canonical framing, exact round-trip, and cross-target pinned digest" {
  let tx = Transcript::new(sample_header())
  tx.append_text("session_id", "sess-001")
  tx.append_u64("key_epoch", 7UL)
  tx.append_digest32("intent_digest", sha256_digest(b"mint-100"))
  tx.append_canonical(
    "payload",
    CanonicalValue::record_sorted([("nonce", U64(42UL)), ("amount", U64(100UL))]),
  )

  let framed = tx.frame()
  let decoded = decode_transcript(framed)
  assert_eq(decoded, tx)
  // Bijective round-trip: frame(decode(b)) == b
  assert_eq(decoded.frame(), framed)

  // Verify every CryptoSuite wire tag round-trips
  let suites : Array[@ct.CryptoSuite] = [
    Sha256,
    Ed25519Pure,
    ChaCha20Poly1305,
    X25519Wrap,
    FrostEd25519,
  ]
  for s in suites {
    let t = tx.with_suite(s)
    let f = t.frame()
    assert_eq(decode_transcript(f), t)
    assert_eq(decode_transcript(f).frame(), f)
  }

  // Pin deterministic transcript digest across all 4 targets
  assert_eq(
    tx.digest_hex(),
    "07b2f3b32dfb31a43e2a76f0ba69b272e264fe7ae726e4017909ccb1841202ef",
  )
}

///|
test "transcript: exhaustive prefix truncation and bit-flip bijectivity property" {
  let tx = Transcript::new(sample_header())
  tx.append_bytes("nonce", b"\x01\x02\x03\x04")
  tx.append_text("scope", "cell-07")
  let framed = tx.frame()

  // Every truncated prefix MUST fail with InvalidEncoding
  for cut = 0; cut < framed.length(); cut = cut + 1 {
    let prefix : Array[Byte] = Array(capacity=cut)
    for i = 0; i < cut; i = i + 1 {
      prefix.push(framed[i])
    }
    expect_tx_decode_err(
      Bytes::from_array(prefix),
      @ct.ProtocolErrorCode::InvalidEncoding,
    )
  }

  // Every accepted single-byte mutation MUST re-frame identically bit-for-bit
  let masks : Array[Int32] = [0x01, 0x04, 0x80, 0xFF]
  let mut accepted = 0
  let mut rejected = 0
  for idx = 0; idx < framed.length(); idx = idx + 1 {
    for mask in masks {
      let arr : Array[Byte] = Array(capacity=framed.length())
      for i = 0; i < framed.length(); i = i + 1 {
        arr.push(
          if i == idx {
            (framed[i].to_int() ^ mask).to_byte()
          } else {
            framed[i]
          },
        )
      }
      let mutated = Bytes::from_array(arr)
      let parsed_opt : Transcript? = Some(decode_transcript(mutated)) catch {
        e => {
          assert_true(e.numeric_code() >= 1001 && e.numeric_code() <= 1006)
          rejected = rejected + 1
          None
        }
      }
      match parsed_opt {
        Some(parsed) => {
          assert_eq(parsed.frame(), mutated)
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
test "transcript: role, version, suite, protocol_id, message_type, and field-boundary mutations alter framed bytes & digest" {
  let base = Transcript::new(sample_header())
  base.append_bytes("a", b"bc")
  base.append_bytes("f1", b"xy")

  let base_bytes = base.frame()
  let base_digest = base.digest()

  // 1. Changing role alters framed bytes and digest
  let diff_role = base.with_role("signer")
  assert_true(diff_role.frame() != base_bytes)
  assert_true(diff_role.digest() != base_digest)

  // 2. Changing version alters framed bytes and digest
  let diff_ver = base.with_version(2)
  assert_true(diff_ver.frame() != base_bytes)
  assert_true(diff_ver.digest() != base_digest)

  // 3. Changing suite alters framed bytes and digest
  let diff_suite = base.with_suite(@ct.CryptoSuite::Ed25519Pure)
  assert_true(diff_suite.frame() != base_bytes)
  assert_true(diff_suite.digest() != base_digest)

  // 4. Changing protocol_id alters framed bytes and digest
  let diff_proto = base.with_protocol_id("selune.frost.sign.v2")
  assert_true(diff_proto.frame() != base_bytes)
  assert_true(diff_proto.digest() != base_digest)

  // 5. Changing message_type alters framed bytes and digest
  let diff_msg = base.with_message_type("round2-share")
  assert_true(diff_msg.frame() != base_bytes)
  assert_true(diff_msg.digest() != base_digest)

  // 6. Field label/payload boundary shift: ("a", "bc") vs ("ab", "c")
  let boundary_label = Transcript::new(sample_header())
  boundary_label.append_bytes("ab", b"c")
  boundary_label.append_bytes("f1", b"xy")
  assert_true(boundary_label.frame() != base_bytes)
  assert_true(boundary_label.digest() != base_digest)

  // 7. Cross-field payload split: [("a", "bc"), ("f1", "xy")] vs [("a", "b"), ("cf1", "xy")]
  let boundary_fields = Transcript::new(sample_header())
  boundary_fields.append_bytes("a", b"b")
  boundary_fields.append_bytes("cf1", b"xy")
  assert_true(boundary_fields.frame() != base_bytes)
  assert_true(boundary_fields.digest() != base_digest)

  // 8. Splitting one field into two fields: [("f", "ab")] vs [("f", "a"), ("", "b")]
  let single = Transcript::new(sample_header())
  single.append_bytes("f", b"ab")
  let split = Transcript::new(sample_header())
  split.append_bytes("f", b"a")
  split.append_bytes("", b"b")
  assert_true(single.frame() != split.frame())
  assert_true(single.digest() != split.digest())

  // 9. Header boundary shift: (role="ab", message_type="c") vs (role="a", message_type="bc")
  let hdr1 = Transcript::new({
    ..sample_header(),
    role: "ab",
    message_type: "c",
  })
  let hdr2 = Transcript::new({
    ..sample_header(),
    role: "a",
    message_type: "bc",
  })
  assert_true(hdr1.frame() != hdr2.frame())
  assert_true(hdr1.digest() != hdr2.digest())

  // 10. Field order swap alters framed bytes and digest
  let swapped = Transcript::new(sample_header())
  swapped.append_bytes("f1", b"xy")
  swapped.append_bytes("a", b"bc")
  assert_true(swapped.frame() != base_bytes)
  assert_true(swapped.digest() != base_digest)
}

///|
test "transcript: strict rejection of malformed magic, version, suite, lengths, trailing bytes, and ceilings" {
  let tx = Transcript::new(sample_header())
  tx.append_bytes("k", b"v")
  let good = tx.frame()

  // 1. Corrupted magic (flip 1 bit in byte 0) -> InvalidEncoding
  let bad_magic_arr : Array[Byte] = Array(capacity=good.length())
  for i = 0; i < good.length(); i = i + 1 {
    bad_magic_arr.push(
      if i == 0 {
        (good[i].to_int() ^ 1).to_byte()
      } else {
        good[i]
      },
    )
  }
  expect_tx_decode_err(
    Bytes::from_array(bad_magic_arr),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 2. Trailing byte -> TrailingBytes
  let trailing_arr : Array[Byte] = Array(capacity=good.length() + 1)
  for i = 0; i < good.length(); i = i + 1 {
    trailing_arr.push(good[i])
  }
  trailing_arr.push(b'\x00')
  expect_tx_decode_err(
    Bytes::from_array(trailing_arr),
    @ct.ProtocolErrorCode::TrailingBytes,
  )

  // 3. Negative version on frame() -> InvalidEncoding
  let neg_ver = tx.with_version(-1)
  let neg_code = try {
    let _ = neg_ver.frame()
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(neg_code, @ct.ProtocolErrorCode::InvalidEncoding)

  // 4. Hand-crafted unknown suite wire tag (99) -> InvalidEncoding
  let w_bad_suite = CanonicalWriter::new()
  w_bad_suite.write_raw_bytes(transcript_domain_magic)
  w_bad_suite.write_text("p")
  w_bad_suite.write_u32_be(1U)
  w_bad_suite.write_u8((99).to_byte())
  w_bad_suite.write_text("r")
  w_bad_suite.write_text("m")
  w_bad_suite.write_length(0)
  expect_tx_decode_err(
    w_bad_suite.to_bytes(),
    @ct.ProtocolErrorCode::InvalidEncoding,
  )

  // 5. Hand-crafted non-minimal protocol_id length (0x80 0x00) -> NonMinimalLength
  let w_nonmin = CanonicalWriter::new()
  w_nonmin.write_raw_bytes(transcript_domain_magic)
  w_nonmin.write_raw_bytes(b"\x80\x00")
  w_nonmin.write_u32_be(1U)
  w_nonmin.write_u8(b'\x01')
  w_nonmin.write_text("r")
  w_nonmin.write_text("m")
  w_nonmin.write_length(0)
  expect_tx_decode_err(
    w_nonmin.to_bytes(),
    @ct.ProtocolErrorCode::NonMinimalLength,
  )

  // 6. Ceiling enforcement: max_items = 0 rejects 1-field transcript; max_bytes rejects overflow
  let base_cap = @ct.ResourceCeiling::default_v030()
  let zero_items : @ct.ResourceCeiling = { ..base_cap, max_items: 0, }
  expect_tx_decode_err(
    good,
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=zero_items,
  )
  let tiny_bytes : @ct.ResourceCeiling = {
    ..base_cap,
    max_bytes: good.length() - 1,
  }
  expect_tx_decode_err(
    good,
    @ct.ProtocolErrorCode::SizeLimitExceeded,
    ceiling=tiny_bytes,
  )
}
