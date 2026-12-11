///|
/// Positive reachability witnesses and one-premise drop negative controls for all
/// `v5_parallax_proofs` production kernels (`SWBP-011`, `SWBP-014`, `SWBP-016`,
/// `SWBP-017`, `SWBP-006`, `SWBP-009`, `SWBP-043`).
/// Discharged under BOTH the default mathematical-Int prelude and
/// `prelude_proof_machine_int`.

///|
fn wit_euclidean_positive_and_negative() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok1, q1, r1) = euclidean_div_mod_checked(135, 64)
  let (ok2, q2, r2) = euclidean_div_mod_checked(-1, 64)
  let (ok3, q3, r3) = euclidean_div_mod_checked(-64, 64)
  ok1 && q1 == 2 && r1 == 7 &&
  ok2 && q2 == -1 && r2 == 63 &&
  ok3 && q3 == -1 && r3 == 0
}

///|
fn drop_euclidean_zero_period() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = euclidean_div_mod_checked(10, 0)
  ok
}

///|
fn drop_euclidean_negative_period() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = euclidean_div_mod_checked(10, -64)
  ok
}

///|
fn wit_strip_chunk_divisible_positive() -> Bool where {
  proof_ensure: res => res,
} {
  strip_chunk_divisible(384, 64)
}

///|
fn drop_strip_chunk_nondividing() -> Bool where {
  proof_ensure: res => !res,
} {
  strip_chunk_divisible(380, 64)
}

///|
fn wit_chunk_strip_offset_negative_idx() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok, wrap_q, slot, off) = chunk_strip_offset_checked(-1, 384, 64)
  ok && wrap_q == -1 && slot == 5 && off == 320
}

///|
fn drop_chunk_strip_offset_nondividing() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _, _) = chunk_strip_offset_checked(3, 380, 64)
  ok
}

///|
fn wit_inclusive_chunk_window_spritecook() -> Bool where {
  proof_ensure: res => res,
} {
  // SpriteCook fixture: view_w = 320, chunk_w = 64, ahead = 2 at cam_center = 0 -> left = -160
  let (ok, first, last) = inclusive_chunk_window_checked(-160, 320, 64, 2)
  ok && first == -5 && last == 4 && last - first + 1 == 10
}

///|
fn drop_inclusive_chunk_window_ahead_below_2() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = inclusive_chunk_window_checked(0, 320, 64, 1)
  ok
}

///|
fn drop_inclusive_chunk_window_zero_chunk_w() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = inclusive_chunk_window_checked(0, 320, 0, 2)
  ok
}

///|
fn wit_max_window_capacity_spritecook() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok, bound) = max_window_capacity_checked(320, 64, 2)
  ok && bound == 10
}

///|
fn drop_max_window_capacity_ahead_below_2() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = max_window_capacity_checked(320, 64, 1)
  ok
}

///|
fn wit_window_fits_capacity_positive() -> Bool where {
  proof_ensure: res => res,
} {
  window_fits_capacity(-5, 4, 10)
}

///|
fn drop_window_fits_capacity_exceeded() -> Bool where {
  proof_ensure: res => !res,
} {
  window_fits_capacity(-5, 5, 10)
}

///|
fn wit_foreground_policy_positive() -> Bool where {
  proof_ensure: res => res,
} {
  foreground_depth_and_margin_valid(true, 10, 0, 2, 4) &&
  foreground_depth_and_margin_valid(false, -10, 0, 2, 2)
}

///|
fn drop_foreground_policy_bad_depth() -> Bool where {
  proof_ensure: res => !res,
} {
  foreground_depth_and_margin_valid(true, 0, 0, 2, 4)
}

///|
fn drop_foreground_policy_non_elevated_margin() -> Bool where {
  proof_ensure: res => !res,
} {
  foreground_depth_and_margin_valid(true, 10, 0, 2, 2)
}

///|
fn init {
  let _ = wit_euclidean_positive_and_negative()
  let _ = drop_euclidean_zero_period()
  let _ = drop_euclidean_negative_period()
  let _ = wit_strip_chunk_divisible_positive()
  let _ = drop_strip_chunk_nondividing()
  let _ = wit_chunk_strip_offset_negative_idx()
  let _ = drop_chunk_strip_offset_nondividing()
  let _ = wit_inclusive_chunk_window_spritecook()
  let _ = drop_inclusive_chunk_window_ahead_below_2()
  let _ = drop_inclusive_chunk_window_zero_chunk_w()
  let _ = wit_max_window_capacity_spritecook()
  let _ = drop_max_window_capacity_ahead_below_2()
  let _ = wit_window_fits_capacity_positive()
  let _ = drop_window_fits_capacity_exceeded()
  let _ = wit_foreground_policy_positive()
  let _ = drop_foreground_policy_bad_depth()
  let _ = drop_foreground_policy_non_elevated_margin()
}
