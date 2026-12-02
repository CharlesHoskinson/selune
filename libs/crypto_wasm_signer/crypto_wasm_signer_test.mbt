///|
/// Blackbox public API tests for `hoskinson/agentic_crypto_wasm_signer`.

///|
test "public profile ids and ABI layout constants match selune-wasm-signer-abi-v1" {
  assert_eq(@agentic_crypto_wasm_signer.WS_ABI_VERSION, 1)
  assert_eq(@agentic_crypto_wasm_signer.WS_EXPECTED_MEMORY_BYTES, 4194304)
  assert_eq(@agentic_crypto_wasm_signer.WS_SECRET_BASE, 4096)
  assert_eq(@agentic_crypto_wasm_signer.WS_SECRET_LEN, 8192)
  assert_eq(@agentic_crypto_wasm_signer.WS_HEAP_START, 1310720)
  for id = 1; id <= 6; id = id + 1 {
    let p = @agentic_crypto_wasm_signer.SigningProfile::from_id(id).unwrap()
    assert_eq(p.to_id(), id)
  }
  assert_true(@agentic_crypto_wasm_signer.SigningProfile::from_id(0) is None)
  assert_true(@agentic_crypto_wasm_signer.SigningProfile::from_id(7) is None)
}

///|
test "public ZeroShareScalar admits 0 from 1-based candidate 1 and rejects 0" {
  assert_true(
    @agentic_crypto_wasm_signer.ZeroShareScalar::from_one_based_u256(
      @core.U256::zero(),
    )
    is None,
  )
  let z = @agentic_crypto_wasm_signer.ZeroShareScalar::from_one_based_u256(
    @core.U256::one(),
  ).unwrap()
  assert_true(z.is_zero_choice().to_bool())
}
