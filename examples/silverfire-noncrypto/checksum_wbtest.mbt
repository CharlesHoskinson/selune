///|
/// Whitebox unit tests for the Silverfire v1.0.0 non-crypto rolling checksum example.

///|
test "adler16_reduce normalizes boundary values modulo 251" {
  assert_eq(adler16_reduce(0), 0)
  assert_eq(adler16_reduce(250), 250)
  assert_eq(adler16_reduce(251), 0)
  assert_eq(adler16_reduce(501), 250)
  assert_eq(adler16_reduce(502), 0)
  assert_eq(adler16_reduce(506), 4)
}

///|
test "adler16_step and bounded_checksum match exact modular specification" {
  // Seed (1, 0), feed [65, 66, 67] ("ABC"):
  // byte 65: s1 = (1+65)%251 = 66, s2 = (0+66)%251 = 66
  // byte 66: s1 = (66+66)%251 = 132, s2 = (66+132)%251 = 198
  // byte 67: s1 = (132+67)%251 = 199, s2 = (198+199)%251 = 397-251 = 146
  // packed = 146 * 256 + 199 = 37575
  let (s1a, s2a) = adler16_step(1, 0, 65)
  assert_eq((s1a, s2a), (66, 66))
  let (s1b, s2b) = adler16_step(s1a, s2a, 66)
  assert_eq((s1b, s2b), (132, 198))
  let (s1c, s2c) = adler16_step(s1b, s2b, 67)
  assert_eq((s1c, s2c), (199, 146))
  assert_eq(adler16_pack(s1c, s2c), 37575)
  assert_eq(bounded_checksum_step(s1b, s2b, 67), 37575)
  assert_eq(bounded_checksum([65, 66, 67]), 37575)

  // Streaming accumulator matches batch bounded_checksum
  let acc = ChecksumAcc::new().feed_byte(65).feed_byte(66).feed_byte(67)
  assert_eq(acc.digest(), 37575)
  assert_eq(acc.count, 3)
}

///|
test "saturating_counter_add and clamp_byte preserve bounds without wraparound" {
  assert_eq(saturating_counter_add(10, 5, 20), 15)
  assert_eq(saturating_counter_add(10, 50, 20), 20)
  assert_eq(saturating_counter_add(0, 0, 0), 0)
  assert_eq(clamp_byte(-9), 0)
  assert_eq(clamp_byte(0), 0)
  assert_eq(clamp_byte(128), 128)
  assert_eq(clamp_byte(999), 255)
}
