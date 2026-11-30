///|
test "crypto_primitives: FIPS 180-4 SHA-256 and SHA-512 vectors" {
  assert_eq(
    sha256_digest(b"").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_digest(b"abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_digest(b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq").to_hex(),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  assert_eq(
    fixed_to_hex(sha512_raw(b"")),
    "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
  )
  assert_eq(
    fixed_to_hex(sha512_raw(b"abc")),
    "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
  )
}

///|
test "crypto_primitives: RFC 5869 HKDF-SHA256 Appendix A.1 vector" {
  let ikm = hex_to_bytes("0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b").unwrap()
  let salt = hex_to_bytes("000102030405060708090a0b0c").unwrap()
  let info = hex_to_bytes("f0f1f2f3f4f5f6f7f8f9").unwrap()
  let okm = hkdf_sha256(ikm, salt, info, 42).unwrap()
  assert_eq(
    bytes_to_hex(okm),
    "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865",
  )
}

///|
test "crypto_primitives: RFC 8439 ChaCha20-Poly1305 AEAD Section 2.8.2 vector" {
  let key = hex_to_fixed(
    "808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9f",
    32,
  ).unwrap()
  let nonce = hex_to_fixed("070000004041424344454647", 12).unwrap()
  let aad = hex_to_bytes("50515253c0c1c2c3c4c5c6c7").unwrap()
  let pt = @utf8.encode(
    "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it.",
  )
  let (ct, tag) = chacha20_poly1305_seal(key, nonce, aad, pt).unwrap()
  assert_eq(
    bytes_to_hex(ct),
    "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b6116",
  )
  assert_eq(fixed_to_hex(tag), "1ae10b594f09e26a7e902ecbd0600691")

  // Round-trip open succeeds
  let opened = chacha20_poly1305_open(key, nonce, aad, ct, tag).unwrap()
  assert_true(ct_equal_bytes(opened, pt))

  // Tampered tag rejected
  let bad_tag = clone_fixed(tag)
  bad_tag[0] = (bad_tag[0].to_int() ^ 1).to_byte()
  assert_eq(chacha20_poly1305_open(key, nonce, aad, ct, bad_tag), None)

  // Tampered AAD rejected
  let bad_aad = hex_to_bytes("50515253c0c1c2c3c4c5c6c8").unwrap()
  assert_eq(chacha20_poly1305_open(key, nonce, bad_aad, ct, tag), None)
}

///|
test "crypto_primitives: RFC 7748 X25519 Section 6.1 vectors and low-order rejection" {
  let alice_sk = hex_to_fixed(
    "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a",
    32,
  ).unwrap()
  let bob_sk = hex_to_fixed(
    "5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb",
    32,
  ).unwrap()
  let alice_pk = x25519_public_key(alice_sk).unwrap()
  let bob_pk = x25519_public_key(bob_sk).unwrap()
  assert_eq(
    fixed_to_hex(alice_pk),
    "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a",
  )
  assert_eq(
    fixed_to_hex(bob_pk),
    "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f",
  )
  let shared_ab = x25519_scalarmult(alice_sk, bob_pk).unwrap()
  let shared_ba = x25519_scalarmult(bob_sk, alice_pk).unwrap()
  assert_eq(
    fixed_to_hex(shared_ab),
    "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742",
  )
  assert_true(ct_equal_fixed(shared_ab, shared_ba))

  // Low-order all-zero u-coordinate MUST be rejected
  let zero_u = FixedArray::make(32, b'\x00')
  assert_eq(x25519_scalarmult(alice_sk, zero_u), None)
}

///|
test "crypto_primitives: RFC 8032 Ed25519 Section 7.1 vectors and strict malleability rejection" {
  // TEST 1: empty message
  let seed1 = hex_to_fixed(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
    32,
  ).unwrap()
  let pub1 = ed25519_public_key(seed1).unwrap()
  assert_eq(
    fixed_to_hex(pub1),
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let sig1 = ed25519_sign(seed1, b"").unwrap()
  assert_eq(
    fixed_to_hex(sig1),
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  assert_true(ed25519_verify(pub1, b"", sig1))
  assert_false(ed25519_verify(pub1, b"x", sig1))

  // TEST 2: 0x72
  let seed2 = hex_to_fixed(
    "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
    32,
  ).unwrap()
  let pub2 = ed25519_public_key(seed2).unwrap()
  assert_eq(
    fixed_to_hex(pub2),
    "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
  )
  let msg2 = hex_to_bytes("72").unwrap()
  let sig2 = ed25519_sign(seed2, msg2).unwrap()
  assert_eq(
    fixed_to_hex(sig2),
    "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
  )
  assert_true(ed25519_verify(pub2, msg2, sig2))

  // TEST 3: 0xaf82
  let seed3 = hex_to_fixed(
    "c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7",
    32,
  ).unwrap()
  let pub3 = ed25519_public_key(seed3).unwrap()
  assert_eq(
    fixed_to_hex(pub3),
    "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025",
  )
  let msg3 = hex_to_bytes("af82").unwrap()
  let sig3 = ed25519_sign(seed3, msg3).unwrap()
  assert_eq(
    fixed_to_hex(sig3),
    "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a",
  )
  assert_true(ed25519_verify(pub3, msg3, sig3))

  // Malleability check: adding L to S MUST fail strict verification
  let malleable = clone_fixed(sig1)
  let mut carry = 0
  for i = 0; i < 32; i = i + 1 {
    let sum = malleable[32 + i].to_int() + ed_l[i].to_int() + carry
    malleable[32 + i] = (sum & 0xff).to_byte()
    carry = sum >> 8
  }
  assert_false(ed25519_verify(pub1, b"", malleable))

  // Small-order R or A (identity point 0x01, 0x00*31) MUST fail strict verification
  let identity_pt = FixedArray::make(32, b'\x00')
  identity_pt[0] = b'\x01'
  let small_order_sig = FixedArray::make(64, b'\x00')
  small_order_sig[0] = b'\x01'
  assert_false(ed25519_verify(identity_pt, b"", small_order_sig))
  assert_false(ed25519_verify(pub1, b"", small_order_sig))
}

///|
test "crypto_primitives: lex_compare is UTF-8 lexicographical (not shortlex) and arithmetic Int64 shift" {
  assert_true(lex_compare("b", "aa") > 0)
  assert_true(lex_compare("alice", "bob") < 0)
  assert_true(lex_compare("rcp-10", "rcp-2") < 0)
  assert_eq(lex_compare("same", "same"), 0)
  assert_eq((-1L) >> 16, -1L)
}
