///|
test "ring_wrap_index handles positive, negative, zero, and extreme Int32 indices" {
  assert_eq(@verify_kernels.ring_wrap_index(0, 8), 0)
  assert_eq(@verify_kernels.ring_wrap_index(7, 8), 7)
  assert_eq(@verify_kernels.ring_wrap_index(8, 8), 0)
  assert_eq(@verify_kernels.ring_wrap_index(-1, 8), 7)
  assert_eq(@verify_kernels.ring_wrap_index(-8, 8), 0)
  assert_eq(@verify_kernels.ring_wrap_index(-9, 8), 7)
  assert_eq(@verify_kernels.ring_wrap_index(2147483647, 16), 15)
  assert_eq(@verify_kernels.ring_wrap_index(-2147483648, 16), 0)
  assert_eq(@verify_kernels.ring_wrap_index(-2147483648, 1), 0)
  assert_eq(@verify_kernels.ring_wrap_index(2147483647, 2147483647), 0)
}

///|
test "ring_advance wraps at cap - 1 including Int32 max boundary" {
  assert_eq(@verify_kernels.ring_advance(0, 1), 0)
  assert_eq(@verify_kernels.ring_advance(0, 4), 1)
  assert_eq(@verify_kernels.ring_advance(2, 4), 3)
  assert_eq(@verify_kernels.ring_advance(3, 4), 0)
  assert_eq(@verify_kernels.ring_advance(2147483645, 2147483647), 2147483646)
  assert_eq(@verify_kernels.ring_advance(2147483646, 2147483647), 0)
}

///|
test "clamp_i32_ceiling bounds symmetric range cleanly including zero and Int32 extremes" {
  assert_eq(@verify_kernels.clamp_i32_ceiling(0, 0), 0)
  assert_eq(@verify_kernels.clamp_i32_ceiling(500, 0), 0)
  assert_eq(@verify_kernels.clamp_i32_ceiling(-500, 0), 0)
  assert_eq(@verify_kernels.clamp_i32_ceiling(1000, 32767), 1000)
  assert_eq(@verify_kernels.clamp_i32_ceiling(40000, 32767), 32767)
  assert_eq(@verify_kernels.clamp_i32_ceiling(-40000, 32767), -32767)
  assert_eq(@verify_kernels.clamp_i32_ceiling(-2147483648, 2147483647), -2147483647)
  assert_eq(@verify_kernels.clamp_i32_ceiling(2147483647, 2147483647), 2147483647)
}

///|
test "polyphony_admit_step enforces active cap, fade reserve, and saturation" {
  // Below max_poly: increments active without touching fading.
  assert_eq(@verify_kernels.polyphony_admit_step(0, 0, 4, 2), (1, 0))
  assert_eq(@verify_kernels.polyphony_admit_step(3, 1, 4, 2), (4, 1))
  // At max_poly with free fade slot: steals oldest into fading.
  assert_eq(@verify_kernels.polyphony_admit_step(4, 0, 4, 2), (4, 1))
  assert_eq(@verify_kernels.polyphony_admit_step(4, 1, 4, 2), (4, 2))
  // Saturated active + fade reserve: reclaims without exceeding cap + reserve.
  assert_eq(@verify_kernels.polyphony_admit_step(4, 2, 4, 2), (4, 2))
  // Zero fade reserve still preserves bounds.
  assert_eq(@verify_kernels.polyphony_admit_step(4, 0, 4, 0), (4, 0))
}

///|
test "hotswap_partition_gen splits strictly before vs at/after cycle boundary" {
  assert_eq(@verify_kernels.hotswap_partition_gen(47999, 48000, 1, 2), 1)
  assert_eq(@verify_kernels.hotswap_partition_gen(48000, 48000, 1, 2), 2)
  assert_eq(@verify_kernels.hotswap_partition_gen(48001, 48000, 1, 2), 2)
  assert_eq(@verify_kernels.hotswap_partition_gen(-1, 0, 10, 11), 10)
  assert_eq(@verify_kernels.hotswap_partition_gen(0, 0, 10, 11), 11)
}

///|
test "rat_euclid_floor_nonneg satisfies exact Euclidean quotient and remainder" {
  assert_eq(@verify_kernels.rat_euclid_floor_nonneg(0, 7), (0, 0))
  assert_eq(@verify_kernels.rat_euclid_floor_nonneg(17, 5), (3, 2))
  assert_eq(@verify_kernels.rat_euclid_floor_nonneg(25, 5), (5, 0))
  assert_eq(@verify_kernels.rat_euclid_floor_nonneg(2147483647, 3), (715827882, 1))
  let (q, r) = @verify_kernels.rat_euclid_floor_nonneg(1000003, 997)
  assert_eq(q * 997 + r, 1000003)
  assert_true(0 <= r && r < 997)
}

///|
test "block_slice_len picks minimum positive sub-block length" {
  assert_eq(@verify_kernels.block_slice_len(128, 64), 64)
  assert_eq(@verify_kernels.block_slice_len(32, 64), 32)
  assert_eq(@verify_kernels.block_slice_len(1, 1), 1)
  assert_eq(@verify_kernels.block_slice_len(2147483647, 128), 128)
}

///|
test "adaa_midpoint_i32 computes overflow-free midpoint within [min, max]" {
  assert_eq(@verify_kernels.adaa_midpoint_i32(0, 0), 0)
  assert_eq(@verify_kernels.adaa_midpoint_i32(10, 20), 15)
  assert_eq(@verify_kernels.adaa_midpoint_i32(20, 10), 15)
  assert_eq(@verify_kernels.adaa_midpoint_i32(-10, 10), 0)
  assert_eq(@verify_kernels.adaa_midpoint_i32(2147483647, 2147483647), 2147483647)
  assert_eq(@verify_kernels.adaa_midpoint_i32(-2147483647, -2147483647), -2147483647)
  assert_eq(@verify_kernels.adaa_midpoint_i32(-2147483647, 2147483647), 0)
  let m = @verify_kernels.adaa_midpoint_i32(2147483645, 2147483647)
  assert_eq(m, 2147483646)
}
