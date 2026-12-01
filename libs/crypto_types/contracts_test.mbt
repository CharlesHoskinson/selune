///|
test "A4 (blackbox): Digest32 is opaque and immutable against external array mutation" {
  let raw = FixedArray::make(32, b'\x42')
  let d = @agentic_crypto_types.Digest32::from_fixed(raw).unwrap()
  // External mutation of the source FixedArray must not alias Digest32's private storage
  raw[0] = b'\xFF'
  raw[15] = b'\x00'
  raw[31] = b'\xEE'
  let snapshot = d.to_bytes()
  assert_eq(snapshot.length(), 32)
  for i = 0; i < 32; i = i + 1 {
    assert_eq(snapshot[i], b'\x42')
  }
  let d2 = @agentic_crypto_types.Digest32::from_bytes(snapshot).unwrap()
  assert_eq(d2, d)
  assert_eq(
    d.to_hex(),
    "4242424242424242424242424242424242424242424242424242424242424242",
  )
}
