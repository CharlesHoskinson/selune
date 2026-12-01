///|
/// RFC 4231 HMAC-SHA-256 test vectors (Tests 1-7) plus key-length boundary
/// (`0`, `<64`, `==64`, `65`, `131`) and streaming parity tests (`ECDSA-011`).

///|
test "hmac_sha256: all 7 RFC 4231 standard test vectors" {
  // RFC 4231 Test Case 1: 20-byte key (0x0b * 20), "Hi There"
  assert_eq(
    hmac_sha256_hex(repeat_byte(b'\x0b', 20), b"Hi There"),
    "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7",
  )

  // RFC 4231 Test Case 2: 4-byte key "Jefe", "what do ya want for nothing?"
  assert_eq(
    hmac_sha256_hex(b"Jefe", b"what do ya want for nothing?"),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )

  // RFC 4231 Test Case 3: 20-byte key (0xaa * 20), 50-byte data (0xdd * 50)
  assert_eq(
    hmac_sha256_hex(repeat_byte(b'\xaa', 20), repeat_byte(b'\xdd', 50)),
    "773ea91e36800e46854db8ebd09181a72959098b3ef8c122d9635514ced565fe",
  )

  // RFC 4231 Test Case 4: 25-byte key (0x01..0x19), 50-byte data (0xcd * 50)
  let key4 = hex_to_bytes("0102030405060708090a0b0c0d0e0f10111213141516171819")
  assert_eq(
    hmac_sha256_hex(key4, repeat_byte(b'\xcd', 50)),
    "82558a389a443c0ea4cc819899f2083a85f0faa3e578f8077a2e3ff46729665b",
  )

  // RFC 4231 Test Case 5: 20-byte key (0x0c * 20), "Test With Truncation"
  // Full 32-byte digest (cross-checked with OpenSSL) & 128-bit truncated prefix
  let mac5_hex = hmac_sha256_hex(
    repeat_byte(b'\x0c', 20),
    b"Test With Truncation",
  )
  assert_eq(
    mac5_hex, "a3b6167473100ee06e0c796c2955552bfa6f7c0a6a8aef8b93f860aab0cd20c5",
  )
  let mac5_bytes = hmac_sha256_bytes(
    repeat_byte(b'\x0c', 20),
    b"Test With Truncation",
  )
  assert_eq(mac5_bytes.length(), 32)
  assert_eq(
    bytes_to_hex(mac5_bytes),
    "a3b6167473100ee06e0c796c2955552bfa6f7c0a6a8aef8b93f860aab0cd20c5",
  )
  assert_eq(
    hmac_sha256_digest(repeat_byte(b'\x0c', 20), b"Test With Truncation").to_hex(),
    mac5_hex,
  )

  // RFC 4231 Test Case 6: 131-byte key (> 64B, hashed with SHA-256 first)
  assert_eq(
    hmac_sha256_hex(
      repeat_byte(b'\xaa', 131),
      b"Test Using Larger Than Block-Size Key - Hash Key First",
    ),
    "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54",
  )

  // RFC 4231 Test Case 7: 131-byte key (> 64B) & 152-byte data (> 64B)
  assert_eq(
    hmac_sha256_hex(
      repeat_byte(b'\xaa', 131),
      b"This is a test using a larger than block-size key and a larger than block-size data. The key needs to be hashed before being used by the HMAC algorithm.",
    ),
    "9b09ffa71b942fcb27635fbcd5b0e944bfdc63644f0713938a7f51535c3a35e2",
  )
}

///|
test "hmac_sha256: key-length boundaries (0, 64, 65) and streaming chunk/clone parity" {
  // Empty key (0 bytes) cross-checked with sha256sum
  assert_eq(
    hmac_sha256_hex(b"", b""),
    "b613679a0814d9ec772f95d778c35fc5ff1697c493715653c6c712144292c5ad",
  )
  assert_eq(
    hmac_sha256_hex(b"", b"abc"),
    "fd7adb152c05ef80dccf50a1fa4c05d5a3ec6da95575fc312ae7c5d091836351",
  )

  // Exact 64-byte block-size key (NOT hashed first) cross-checked with OpenSSL
  let k64 = repeat_byte(b'\x42', 64)
  assert_eq(
    hmac_sha256_hex(k64, b"block-boundary-64"),
    "0f52e9860828ee7754fb9409e41224ef69a8b1a88e211eb2977393648ebeea5e",
  )

  // 65-byte key (1 byte > block size -> hashed with SHA-256 first) cross-checked with OpenSSL
  let k65 = repeat_byte(b'\x42', 65)
  assert_eq(
    hmac_sha256_hex(k65, b"block-boundary-65"),
    "b228c10a3e899db98ba66cbb93384a1fa5a35b6e6bdeb43cc5627ede877cece7",
  )
  // Verify explicit RFC 2104 identity: HMAC(k65, m) == HMAC(SHA256(k65), m)
  assert_eq(
    hmac_sha256_digest(k65, b"block-boundary-65"),
    hmac_sha256_digest(sha256_bytes(k65), b"block-boundary-65"),
  )

  // Streaming chunking, non-mutating finalize, and clone parity (RFC 6979 DRBG pattern)
  let msg = b"This is a test using a larger than block-size key and a larger than block-size data. The key needs to be hashed before being used by the HMAC algorithm."
  let key = repeat_byte(b'\xaa', 131)
  let expected = hmac_sha256_digest(key, msg)
  let stream = HmacSha256::new(key)
  stream.update_slice(msg, 0, 17)
  let mid_hex = stream.finalize_hex()
  assert_eq(mid_hex, hmac_sha256_hex(key, b"This is a test us"))
  let forked = stream.clone()
  for i = 17; i < 40; i = i + 1 {
    stream.update_byte(msg[i])
  }
  stream.update_slice(msg, 40, msg.length() - 40)
  assert_eq(stream.finalize(), expected)
  assert_eq(stream.finalize(), expected)
  assert_eq(stream.finalize_bytes(), expected.to_bytes())
  forked.update_slice(msg, 17, msg.length() - 17)
  assert_eq(forked.finalize(), expected)

  // Exact 32-byte key + 32-byte message fast path (RFC 6979) cross-checked with OpenSSL
  let k32 = repeat_byte(b'\x11', 32)
  let m32 = repeat_byte(b'\x22', 32)
  let expected_32 = "acfecbc329264d7fdf1f0b9428f9fcd8936da6200960a422170f3d7a97eaed0e"
  assert_eq(hmac_sha256_hex(k32, m32), expected_32)
  assert_eq(hmac_sha256_digest(k32, m32).to_hex(), expected_32)
  assert_eq(bytes_to_hex(hmac_sha256_bytes(k32, m32)), expected_32)
  let s32 = HmacSha256::new(k32)
  s32.update(m32)
  assert_eq(s32.finalize_hex(), expected_32)

  // Sweep key lengths (0, 1, 31, 32, 33, 63, 64, 65) x message lengths (0, 32, 55, 56, 64, 128)
  for kl in [0, 1, 31, 32, 33, 63, 64, 65] {
    let k = Bytes::makei(kl, i => ((i * 17 + 3) & 0xff).to_byte())
    for ml in [0, 32, 55, 56, 64, 128] {
      let m = Bytes::makei(ml, i => ((i * 29 + 5) & 0xff).to_byte())
      let st = HmacSha256::new(k)
      st.update(m)
      assert_eq(hmac_sha256_bytes(k, m), st.finalize_bytes())
      assert_eq(hmac_sha256_digest(k, m), st.finalize())
    }
  }
}
