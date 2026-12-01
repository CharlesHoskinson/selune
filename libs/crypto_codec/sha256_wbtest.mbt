///|
/// Pure-MoonBit FIPS 180-4 SHA-256 & strict UTF-8 test suite (`SCR-008`, `SCR-017`).

///|
fn repeat_byte(b : Byte, count : Int32) -> Bytes {
  let arr = FixedArray::make(count, b)
  Bytes::from_array(arr)
}

///|
test "sha256: NIST FIPS 180-4 standard test vectors" {
  // Vector 1: empty string ""
  assert_eq(
    sha256_hex(b""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  // Vector 2: "abc" (1 block)
  assert_eq(
    sha256_hex(b"abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  // Vector 3: 448-bit message (2 blocks)
  assert_eq(
    sha256_hex(b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // Vector 4: 896-bit message (3 blocks)
  assert_eq(
    sha256_hex(
      b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
    ),
    "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
  )
  // Vector 5: 1,000,000 repetitions of 'a' (FIPS 180-4 / NIST CAVP long message)
  let h = Sha256Hasher::new()
  let chunk = repeat_byte(b'a', 1000)
  for i = 0; i < 1000; i = i + 1 {
    h.update(chunk)
  }
  assert_eq(
    h.finalize_hex(),
    "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0",
  )
}

///|
test "sha256: block-boundary padding lengths (0..128) match sha256sum" {
  let vectors : Array[(Int32, String)] = [
    (0, "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
    (1, "ca978112ca1bbdcafac231b39a23dc4da786eff8147c4e72b9807785afee48bb"),
    (31, "61c60b487d1a921e0bcc9bf853dda0fb159b30bf57b2e2d2c753b00be15b5a09"),
    (32, "3ba3f5f43b92602683c19aee62a20342b084dd5971ddd33808d81a328879a547"),
    (33, "852785c805c77e71a22340a54e9d95933ed49121e7d2bf3c2d358854bc1359ea"),
    (55, "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318"),
    (56, "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a"),
    (57, "f13b2d724659eb3bf47f2dd6af1accc87b81f09f59f2b75e5c0bed6589dfe8c6"),
    (63, "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34"),
    (64, "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb"),
    (65, "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0"),
    (119, "31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb"),
    (120, "2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c"),
    (127, "c57e9278af78fa3cab38667bef4ce29d783787a2f731d4e12200270f0c32320a"),
    (128, "6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e"),
  ]
  for vec in vectors {
    let (n, expected) = vec
    let msg = repeat_byte(b'a', n)
    assert_eq(sha256_hex(msg), expected)
    // Verify Digest32 raw byte length & hex parity
    let d = sha256_digest(msg)
    assert_eq(d.to_bytes().length(), 32)
    assert_eq(d.to_hex(), expected)
    assert_eq(bytes_to_hex(sha256_bytes(msg)), expected)
    // Verify streaming Sha256Hasher parity against one-shot fast paths
    let sh = Sha256Hasher::new()
    sh.update(msg)
    assert_eq(sh.finalize(), d)
    assert_eq(sh.finalize_bytes(), sha256_bytes(msg))
  }
  // Sweep every message length 0..130 comparing one-shot vs byte-by-byte streaming
  for n = 0; n <= 130; n = n + 1 {
    let msg = Bytes::makei(n, i => ((i * 31 + 7) & 0xff).to_byte())
    let sh = Sha256Hasher::new()
    for i = 0; i < n; i = i + 1 {
      sh.update_byte(msg[i])
    }
    assert_eq(sha256_bytes(msg), sh.finalize_bytes())
    assert_eq(sha256_digest(msg), sh.finalize())
  }
}

///|
test "sha256: streaming chunking, clone, and non-mutating finalize parity" {
  let msg = b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"
  let expected = sha256_digest(msg)

  // Byte-by-byte streaming
  let h1 = Sha256Hasher::new()
  for i = 0; i < msg.length(); i = i + 1 {
    h1.update_byte(msg[i])
  }
  assert_eq(h1.finalize(), expected)
  // Calling finalize twice is idempotent
  assert_eq(h1.finalize(), expected)

  // Arbitrary uneven chunk sizes + intermediate finalize + clone
  let h2 = Sha256Hasher::new()
  h2.update_slice(msg, 0, 7)
  let mid_digest = h2.finalize()
  assert_eq(mid_digest, sha256_digest(b"abcdefg"))
  let h2_clone = h2.clone()
  h2.update_slice(msg, 7, 60)
  h2.update_slice(msg, 67, msg.length() - 67)
  assert_eq(h2.finalize(), expected)

  // Clone remained independent at offset 7
  h2_clone.update_slice(msg, 7, msg.length() - 7)
  assert_eq(h2_clone.finalize(), expected)

  // Non-ASCII multi-byte UTF-8 string matches host sha256sum
  assert_eq(
    sha256_utf8_hex("selune-v0.3.0-🚀-Ω-中"),
    "e0692d270b1f5f41c9907a9b030b3e44731744b89af4cb851c3e64dac59834ec",
  )
}

///|
test "utf8_strict: round-trip across 1/2/3/4-byte scalars and strict rejection of malformed UTF-8" {
  let samples = [
    "", "ascii-0123", "café-Ω", "中文テスト", "🚀𐐷\u{10ffff}",
  ]
  for s in samples {
    let encoded = utf8_encode_strict(s)
    let decoded = utf8_decode_strict(encoded)
    assert_eq(decoded, s)
    assert_eq(utf8_encode_strict(decoded), encoded)
  }

  // Reject overlong encodings, surrogates, >U+10FFFF, stray continuations, truncations
  let invalid_utf8 : Array[Bytes] = [
    b"\x80", // stray continuation
     b"\xc0\xaf", // overlong 2-byte '/'
     b"\xc1\xbf", // overlong 2-byte U+007F
     b"\xe0\x80\xaf", // overlong 3-byte '/'
     b"\xe0\x9f\xbf", // overlong 3-byte U+07FF
     b"\xed\xa0\x80", // UTF-16 high surrogate U+D800
     b"\xed\xbf\xbf", // UTF-16 low surrogate U+DFFF
     b"\xf0\x80\x80\xaf", // overlong 4-byte '/'
     b"\xf0\x8f\xbf\xbf", // overlong 4-byte U+FFFF
     b"\xf4\x90\x80\x80", // U+110000 (> U+10FFFF)
     b"\xf5\x80\x80\x80", // invalid lead byte 0xF5
     b"\xff", // invalid lead byte 0xFF
     b"\xc2", // truncated 2-byte
     b"\xe2\x82", // truncated 3-byte
     b"\xf0\x9f\x9a", // truncated 4-byte
  ]
  for bad in invalid_utf8 {
    let err_code = try {
      let _ = utf8_decode_strict(bad)
      @ct.ProtocolErrorCode::Ok
    } catch {
      e => e.code()
    }
    assert_eq(err_code, @ct.ProtocolErrorCode::InvalidEncoding)
  }

  // Verify lexicographical UTF-8 ordering vs MoonBit shortlex String::compare
  assert_true(compare_utf8_lex("aa", "z") < 0)
  assert_true(compare_utf8_lex("z", "aa") > 0)
  assert_true(compare_utf8_lex("", "a") < 0)
  assert_true(compare_utf8_lex("a", "aa") < 0)
  assert_eq(compare_utf8_lex("🚀", "🚀"), 0)

  // Verify hex round-trip and error rejection
  let raw = b"\x00\x01\x7f\x80\xfe\xff"
  let hex = bytes_to_hex(raw)
  assert_eq(hex, "00017f80feff")
  assert_eq(hex_to_bytes(hex), raw)
  assert_eq(hex_to_bytes("00017F80FEFF"), raw)
  let bad_hex_code = try {
    let _ = hex_to_bytes("abc")
    @ct.ProtocolErrorCode::Ok
  } catch {
    e => e.code()
  }
  assert_eq(bad_hex_code, @ct.ProtocolErrorCode::InvalidEncoding)
}

///|
test "D1-F10: Sha256Hasher::update_slice allows valid empty slices" {
  let msg = b"abc"
  let h = Sha256Hasher::new()
  h.update_slice(b"", 0, 0)
  h.update_slice(msg, 0, 0)
  h.update_slice(msg, 0, 3)
  h.update_slice(msg, 3, 0)
  assert_eq(h.finalize(), sha256_digest(msg))
}

///|
test "panic D1-F10: Sha256Hasher::update_slice aborts on negative start" {
  let h = Sha256Hasher::new()
  h.update_slice(b"abc", -1, 1)
}

///|
test "panic D1-F10: Sha256Hasher::update_slice aborts on negative len" {
  let h = Sha256Hasher::new()
  h.update_slice(b"abc", 0, -1)
}

///|
test "panic D1-F10: Sha256Hasher::update_slice aborts on start past end" {
  let h = Sha256Hasher::new()
  h.update_slice(b"abc", 4, 0)
}

///|
test "panic D1-F10: Sha256Hasher::update_slice aborts on len past end" {
  let h = Sha256Hasher::new()
  h.update_slice(b"abc", 1, 3)
}

///|
test "panic D1-F10: Sha256Hasher::update_slice aborts on start+len overflow" {
  let h = Sha256Hasher::new()
  h.update_slice(b"abc", 2_147_483_647, 1)
}
