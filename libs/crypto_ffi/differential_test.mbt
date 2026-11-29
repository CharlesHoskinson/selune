///| Differential HMAC-SHA256 & SHA-256 test suite comparing native C-FFI
/// (`libs/crypto_ffi` -> `csrc/mbcrypto.c`) against pure MoonBit
/// `moonbitlang/x/crypto` (`@crypto.hmac` + `@crypto.sha256`), RFC 4231
/// Cases 1–7, NIST FIPS 180-4 SHA-256 vectors, and the 368-case Wycheproof
/// edge + seeded PRNG differential corpus.

///|
struct SplitMix64 {
  mut state : UInt64
}

///|
fn SplitMix64::new(seed : UInt64) -> SplitMix64 {
  { state: seed }
}

///|
fn SplitMix64::next_u64(self : SplitMix64) -> UInt64 {
  self.state = self.state + 0x9E3779B97F4A7C15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
fn SplitMix64::rand_int(self : SplitMix64, upper_inclusive : Int) -> Int {
  let bound = (upper_inclusive + 1).to_uint64()
  (self.next_u64() % bound).to_int()
}

///|
fn SplitMix64::rand_bytes(self : SplitMix64, len : Int) -> Bytes {
  if len <= 0 {
    return Bytes::make(0, b'\x00')
  }
  let buf = FixedArray::make(len, b'\x00')
  let mut i = 0
  while i < len {
    let mut w = self.next_u64()
    for _j = 0; _j < 8 && i < len; _j = _j + 1 {
      buf[i] = (w & 0xFFUL).to_byte()
      w = w >> 8
      i = i + 1
    }
  }
  Bytes::makei(len, fn(idx) { buf[idx] })
}

///|
fn pure_hmac_sha256_via_sha256(key : Bytes, msg : Bytes) -> FixedArray[Byte] {
  // Independent RFC 2104 construction using @crypto.sha256 directly
  let block_size = 64
  let key_block = FixedArray::make(block_size, b'\x00')
  if key.length() > block_size {
    let kh = @crypto.sha256(key)
    for i = 0; i < 32; i = i + 1 {
      key_block[i] = kh[i]
    }
  } else {
    for i = 0; i < key.length(); i = i + 1 {
      key_block[i] = key[i]
    }
  }
  let inner = FixedArray::make(block_size + msg.length(), b'\x00')
  for i = 0; i < block_size; i = i + 1 {
    inner[i] = (key_block[i].to_int() ^ 0x36).to_byte()
  }
  for i = 0; i < msg.length(); i = i + 1 {
    inner[block_size + i] = msg[i]
  }
  let inner_hash = @crypto.sha256(inner)
  let outer = FixedArray::make(block_size + 32, b'\x00')
  for i = 0; i < block_size; i = i + 1 {
    outer[i] = (key_block[i].to_int() ^ 0x5c).to_byte()
  }
  for i = 0; i < 32; i = i + 1 {
    outer[block_size + i] = inner_hash[i]
  }
  @crypto.sha256(outer)
}

///|
fn assert_differential_case(key : Bytes, msg : Bytes) -> Unit raise {
  let handle = @agentic_crypto_ffi.hmac_key_new(key)
  let ffi_mac = handle.hmac_sha256(msg)
  let st = handle.free()
  assert_eq(st.code, @agentic_crypto_ffi.MBCRYPTO_OK)

  let pure_mac = @crypto.hmac(@crypto.SHA256::new(), key[:], msg[:])
  assert_eq(ffi_mac.length(), 32)
  assert_eq(pure_mac.length(), 32)
  assert_true(@agentic_crypto_ffi.ct_equal32(ffi_mac, pure_mac))
  assert_eq(
    @agentic_crypto_ffi.bytes_to_hex(ffi_mac),
    @crypto.bytes_to_hex_string(pure_mac),
  )
}

///|
test "NIST FIPS 180-4 SHA-256 vectors and independent RFC 2104 HMAC cross-check" {
  // Empty string
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(""))),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  // "abc"
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode("abc"))),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  // 448-bit (56-byte) exact padding boundary
  assert_eq(
    @crypto.bytes_to_hex_string(
      @crypto.sha256(
        @utf8.encode(
          "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
        ),
      ),
    ),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // 896-bit (112-byte) multi-block
  assert_eq(
    @crypto.bytes_to_hex_string(
      @crypto.sha256(
        @utf8.encode(
          "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
        ),
      ),
    ),
    "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
  )

  // Three-way agreement: C FFI mbcrypto == @crypto.hmac == independent @crypto.sha256 RFC 2104
  let key = Bytes::make(131, b'\xaa')
  let msg = @utf8.encode(
    "Test Using Larger Than Block-Size Key - Hash Key First",
  )
  let h = @agentic_crypto_ffi.hmac_key_new(key)
  let ffi_mac = h.hmac_sha256(msg)
  let _ = h.free()
  let x_mac = @crypto.hmac(@crypto.SHA256::new(), key[:], msg[:])
  let ref_mac = pure_hmac_sha256_via_sha256(key, msg)
  assert_true(@agentic_crypto_ffi.ct_equal32(ffi_mac, x_mac))
  assert_true(@agentic_crypto_ffi.ct_equal32(ffi_mac, ref_mac))
  assert_eq(@agentic_crypto_ffi.active_slots_count(), 0U)
}

///|
test "RFC 4231 Cases 1-7 differential agreement: C-FFI vs moonbitlang/x/crypto" {
  // Case 1: 20-byte 0x0b key
  let k1 = Bytes::make(20, b'\x0b')
  let m1 = @utf8.encode("Hi There")
  assert_differential_case(k1, m1)
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k1[:], m1[:])),
    "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7",
  )

  // Case 2: "Jefe"
  let k2 = @utf8.encode("Jefe")
  let m2 = @utf8.encode("what do ya want for nothing?")
  assert_differential_case(k2, m2)
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k2[:], m2[:])),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )

  // Case 3: 20-byte 0xaa key, 50-byte 0xdd data
  let k3 = Bytes::make(20, b'\xaa')
  let m3 = Bytes::make(50, b'\xdd')
  assert_differential_case(k3, m3)
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k3[:], m3[:])),
    "773ea91e36800e46854db8ebd09181a72959098b3ef8c122d9635514ced565fe",
  )

  // Case 4: 25-byte incrementing key 0x01..0x19, 50-byte 0xcd data
  let k4 = Bytes::makei(25, fn(i) { (i + 1).to_byte() })
  let m4 = Bytes::make(50, b'\xcd')
  assert_differential_case(k4, m4)
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k4[:], m4[:])),
    "82558a389a443c0ea4cc819899f2083a85f0faa3e578f8077a2e3ff46729665b",
  )

  // Case 5: Truncation test vector (128-bit prefix = a3b6167473100ee06e0c796c2955552b)
  let k5 = Bytes::make(20, b'\x0c')
  let m5 = @utf8.encode("Test With Truncation")
  assert_differential_case(k5, m5)
  let d5 = @crypto.bytes_to_hex_string(
    @crypto.hmac(@crypto.SHA256::new(), k5[:], m5[:]),
  )
  assert_true(d5.has_prefix("a3b6167473100ee06e0c796c2955552b"))

  // Case 6: 131-byte key > 64-byte block
  let k6 = Bytes::make(131, b'\xaa')
  let m6 = @utf8.encode(
    "Test Using Larger Than Block-Size Key - Hash Key First",
  )
  assert_differential_case(k6, m6)
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k6[:], m6[:])),
    "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54",
  )

  // Case 7: 131-byte key + 152-byte message
  let k7 = Bytes::make(131, b'\xaa')
  let m7 = @utf8.encode(
    "This is a test using a larger than block-size key and a larger than block-size data. The key needs to be hashed before being used by the HMAC algorithm.",
  )
  assert_differential_case(k7, m7)
  assert_eq(
    @crypto.bytes_to_hex_string(@crypto.hmac(@crypto.SHA256::new(), k7[:], m7[:])),
    "9b09ffa71b942fcb27635fbcd5b0e944bfdc63644f0713938a7f51535c3a35e2",
  )
  assert_eq(@agentic_crypto_ffi.active_slots_count(), 0U)
}

///|
test "Wycheproof boundary lengths and 368-case seeded differential corpus" {
  assert_eq(@agentic_crypto_ffi.abi_version(), 1U)
  let rng = SplitMix64::new(20261128UL)
  let key_lens = [
    0, 1, 16, 20, 31, 32, 33, 55, 56, 63, 64, 65, 127, 128, 131, 256, 1024,
    4096,
  ]
  let msg_lens = [0, 1, 7, 32, 55, 56, 63, 64, 65, 127, 128, 152, 512, 4096]
  let zero_msg = @utf8.encode("zero-key-test")
  let ff_msg = @utf8.encode("ff-key-test")
  let edge_key = @utf8.encode("wycheproof-edge-key-0123456789abcdef")

  let mut tested = 0
  for kl in key_lens {
    assert_differential_case(Bytes::make(kl, b'\x00'), zero_msg)
    tested = tested + 1
    assert_differential_case(Bytes::make(kl, b'\xFF'), ff_msg)
    tested = tested + 1
    let ml = msg_lens[rng.rand_int(msg_lens.length() - 1)]
    assert_differential_case(rng.rand_bytes(kl), rng.rand_bytes(ml))
    tested = tested + 1
  }
  for ml in msg_lens {
    assert_differential_case(edge_key, rng.rand_bytes(ml))
    tested = tested + 1
  }
  for _i = 0; _i < 300; _i = _i + 1 {
    let kl = rng.rand_int(300)
    let ml = rng.rand_int(2048)
    assert_differential_case(rng.rand_bytes(kl), rng.rand_bytes(ml))
    tested = tested + 1
  }
  assert_eq(tested, 368)
  assert_eq(@agentic_crypto_ffi.active_slots_count(), 0U)
}

///|
test "single-bit flips in key or message agree differentially and alter MAC" {
  let base_key = @utf8.encode("single-bit-flip-key-material-0123456789")
  let base_msg = @utf8.encode("single-bit-flip-message-payload-abcdef")
  assert_differential_case(base_key, base_msg)

  let h_base = @agentic_crypto_ffi.hmac_key_new(base_key)
  let base_mac = h_base.hmac_sha256(base_msg)
  let _ = h_base.free()

  // Flip bit 0 of byte 0 in key
  let flipped_key = Bytes::makei(base_key.length(), fn(i) {
    if i == 0 {
      (base_key[i].to_int() ^ 1).to_byte()
    } else {
      base_key[i]
    }
  })
  assert_differential_case(flipped_key, base_msg)
  let h_fk = @agentic_crypto_ffi.hmac_key_new(flipped_key)
  let fk_mac = h_fk.hmac_sha256(base_msg)
  let _ = h_fk.free()
  assert_false(@agentic_crypto_ffi.ct_equal32(base_mac, fk_mac))

  // Flip bit 0 of last byte in message
  let last = base_msg.length() - 1
  let flipped_msg = Bytes::makei(base_msg.length(), fn(i) {
    if i == last {
      (base_msg[i].to_int() ^ 1).to_byte()
    } else {
      base_msg[i]
    }
  })
  assert_differential_case(base_key, flipped_msg)
  let h_fm = @agentic_crypto_ffi.hmac_key_new(base_key)
  let fm_mac = h_fm.hmac_sha256(flipped_msg)
  let _ = h_fm.free()
  assert_false(@agentic_crypto_ffi.ct_equal32(base_mac, fm_mac))
  assert_eq(@agentic_crypto_ffi.active_slots_count(), 0U)
}
