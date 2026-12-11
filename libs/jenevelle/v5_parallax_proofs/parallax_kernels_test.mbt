///|
test "swbp011_euclidean_div_mod_positive_and_negative_controls" {
  // Exact multiples and both sides of zero
  assert_eq(@v5_parallax_proofs.euclidean_div_mod_checked(0, 64), (true, 0, 0))
  assert_eq(@v5_parallax_proofs.euclidean_div_mod_checked(135, 64), (true, 2, 7))
  assert_eq(@v5_parallax_proofs.euclidean_div_mod_checked(-1, 64), (true, -1, 63))
  assert_eq(@v5_parallax_proofs.euclidean_div_mod_checked(-64, 64), (true, -1, 0))
  assert_eq(@v5_parallax_proofs.euclidean_div_mod_checked(-65, 64), (true, -2, 63))
  // Negative control: truncating remainder differs on negative non-multiples
  let trunc_rem = -1 % 64
  assert_true(trunc_rem < 0)
  let (ok, _, euclid_rem) = @v5_parallax_proofs.euclidean_div_mod_checked(-1, 64)
  assert_true(ok && euclid_rem != trunc_rem && euclid_rem == 63)
  // Refusals: zero and negative period
  assert_eq(@v5_parallax_proofs.euclidean_div_mod_checked(10, 0), (false, 0, 0))
  assert_eq(@v5_parallax_proofs.euclidean_div_mod_checked(10, -64), (false, 0, 0))
}

///|
test "swbp014_strip_divisible_and_chunk_strip_offset" {
  assert_true(@v5_parallax_proofs.strip_chunk_divisible(384, 64))
  assert_false(@v5_parallax_proofs.strip_chunk_divisible(380, 64))
  assert_false(@v5_parallax_proofs.strip_chunk_divisible(0, 64))
  assert_false(@v5_parallax_proofs.strip_chunk_divisible(384, 0))
  assert_eq(@v5_parallax_proofs.chunk_strip_offset_checked(0, 384, 64), (true, 0, 0, 0))
  assert_eq(@v5_parallax_proofs.chunk_strip_offset_checked(6, 384, 64), (true, 1, 0, 0))
  assert_eq(@v5_parallax_proofs.chunk_strip_offset_checked(-1, 384, 64), (true, -1, 5, 320))
  assert_eq(@v5_parallax_proofs.chunk_strip_offset_checked(1, 380, 64), (false, 0, 0, 0))
}

///|
test "swbp016_017_inclusive_chunk_window_and_capacity_bound" {
  // SpriteCook 320px view, 64px chunks, ahead=2 -> 10 slots at origin and exact boundary
  assert_eq(@v5_parallax_proofs.inclusive_chunk_window_checked(-160, 320, 64, 2), (true, -5, 4))
  assert_eq(@v5_parallax_proofs.inclusive_chunk_window_checked(0, 320, 64, 2), (true, -2, 7))
  assert_eq(@v5_parallax_proofs.max_window_capacity_checked(320, 64, 2), (true, 10))
  assert_true(@v5_parallax_proofs.window_fits_capacity(-5, 4, 10))
  assert_false(@v5_parallax_proofs.window_fits_capacity(-5, 5, 10))
  // Negative controls: ahead < 2 refused
  assert_eq(@v5_parallax_proofs.inclusive_chunk_window_checked(0, 320, 64, 1), (false, 0, 0))
  assert_eq(@v5_parallax_proofs.max_window_capacity_checked(320, 64, 1), (false, 0))
}

///|
test "swbp006_009_foreground_depth_and_elevated_margin_policy" {
  assert_true(@v5_parallax_proofs.foreground_depth_and_margin_valid(true, 10, 0, 2, 4))
  assert_false(@v5_parallax_proofs.foreground_depth_and_margin_valid(true, 0, 0, 2, 4))
  assert_false(@v5_parallax_proofs.foreground_depth_and_margin_valid(true, -1, 0, 2, 4))
  assert_false(@v5_parallax_proofs.foreground_depth_and_margin_valid(true, 10, 0, 2, 2))
  assert_true(@v5_parallax_proofs.foreground_depth_and_margin_valid(false, -10, 0, 2, 2))
}
