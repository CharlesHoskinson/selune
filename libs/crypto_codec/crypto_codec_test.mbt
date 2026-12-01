///|
/// Blackbox consumer API test verifying public exports of
/// `hoskinson/agentic_crypto_codec` (`SCR-008`, `SCR-017`).

///|
test "blackbox: public codec, transcript, and sha256 surface" {
  let hdr : @ct.TranscriptHeader = {
    protocol_id: "selune.attest",
    version: 3,
    suite: @ct.CryptoSuite::Ed25519Pure,
    role: "prover",
    message_type: "receipt",
  }
  let val = @agentic_crypto_codec.CanonicalValue::map_sorted([
    ("z", @agentic_crypto_codec.CanonicalValue::U32(9U)),
    ("a", @agentic_crypto_codec.CanonicalValue::Text("hello")),
  ])
  let bytes = @agentic_crypto_codec.encode_canonical(val)
  let decoded = @agentic_crypto_codec.decode_canonical(bytes)
  assert_eq(decoded, val)
  assert_eq(@agentic_crypto_codec.encode_canonical(decoded), bytes)

  let tx = @agentic_crypto_codec.Transcript::new(hdr)
  tx.append_canonical("body", val)
  let framed = tx.frame()
  let parsed = @agentic_crypto_codec.decode_transcript(framed)
  assert_eq(parsed, tx)
  assert_eq(parsed.frame(), framed)
  assert_eq(tx.digest(), @agentic_crypto_codec.sha256_digest(framed))
  assert_eq(
    @agentic_crypto_codec.sha256_hex(b"abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )

  // Blackbox HMAC-SHA-256 surface (RFC 4231 Test Case 2)
  assert_eq(
    @agentic_crypto_codec.hmac_sha256_hex(
      b"Jefe", b"what do ya want for nothing?",
    ),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
  assert_eq(
    @agentic_crypto_codec.hmac_sha256_bytes(
      b"Jefe", b"what do ya want for nothing?",
    ).length(),
    32,
  )
  assert_eq(
    @agentic_crypto_codec.hmac_sha256_digest(
      b"Jefe", b"what do ya want for nothing?",
    ).to_hex(),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )

  // Blackbox ECDSA BIP-66 DER & P1363 surface
  let sig : @agentic_crypto_codec.RawEcdsaSignature = {
    r: @agentic_crypto_codec.hex_to_bytes(
      "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    ),
    s: @agentic_crypto_codec.hex_to_bytes(
      "8000000000000000000000000000000000000000000000000000000000000001",
    ),
  }
  let der = @agentic_crypto_codec.encode_ecdsa_der(sig)
  assert_eq(@agentic_crypto_codec.decode_ecdsa_der_strict(der), sig)
  let p1363 = @agentic_crypto_codec.encode_ecdsa_p1363(sig)
  assert_eq(p1363.length(), 64)
  assert_eq(@agentic_crypto_codec.decode_ecdsa_p1363_exact(p1363), sig)
}
