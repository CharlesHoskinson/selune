///|
/// Whitebox invariants for loop index wrapping, end-fade clamping, and CRC-8/16 determinism.
test "wb: wrap_loop_index totality across negative and overflow indices" {
  for idx = -500; idx <= 500; idx = idx + 1 {
    let w = wrap_loop_index(idx, 64, 192)
    assert_true(w >= 64 && w < 192)
  }
  assert_eq(wrap_loop_index(192, 64, 192), 64)
  assert_eq(wrap_loop_index(63, 64, 192), 191)
}

///|
test "wb: clamp_end_fade stays bounded in [0, 1] for out-of-range positions" {
  assert_eq(clamp_end_fade(0.0, 100.0, 16.0), 1.0)
  assert_eq(clamp_end_fade(92.0, 100.0, 16.0), 0.5)
  assert_eq(clamp_end_fade(100.0, 100.0, 16.0), 0.0)
  assert_eq(clamp_end_fade(105.0, 100.0, 16.0), 0.0)
}

///|
test "wb: crc8_flac and crc16_flac known test vectors" {
  let msg = b"123456789"
  // Standard CRC-8/SMBUS (poly 0x07, init 0x00) of "123456789" is 0xF4.
  assert_eq(crc8_flac(msg, 0, msg.length()), 0xF4U)
  // Standard CRC-16/UMTS (poly 0x8005, init 0x0000, non-reflected) of "123456789" is 0xFEE8.
  assert_eq(crc16_flac(msg, 0, msg.length()), 0xFEE8U)
}
