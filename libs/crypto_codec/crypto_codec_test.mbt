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
}
