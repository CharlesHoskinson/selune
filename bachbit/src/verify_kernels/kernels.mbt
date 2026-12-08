///|
/// Dual-prelude `moon prove`-verified pure-Int32 audio safety kernels (`WM-023`).
///
/// Every function discharges 100% of verification conditions under BOTH:
/// - default mathematical-integer prelude (`prelude_proof`)
/// - 32-bit machine-integer prelude (`prelude_proof_machine_int`)
/// with zero external dependencies, zero bitwise operators, and zero `sorry`.

///|
/// Wraps an arbitrary signed index `idx` into `[0, cap)` for positive buffer capacity `cap`.
pub fn ring_wrap_index(idx : Int32, cap : Int32) -> Int32 where {
  proof_require: cap > 0,
  proof_ensure: res => 0 <= res && res < cap,
} {
  let rem = idx % cap
  if rem < 0 {
    rem + cap
  } else {
    rem
  }
}

///|
/// Advances a valid circular cursor `pos` in `[0, cap)` by one frame without overflow.
pub fn ring_advance(pos : Int32, cap : Int32) -> Int32 where {
  proof_require: cap > 0 && 0 <= pos && pos < cap,
  proof_ensure: res => 0 <= res && res < cap,
} {
  if pos == cap - 1 {
    0
  } else {
    pos + 1
  }
}

///|
/// Symmetrically clamps `sample` into `[-ceiling, ceiling]` for any non-negative `ceiling`.
pub fn clamp_i32_ceiling(sample : Int32, ceiling : Int32) -> Int32 where {
  proof_require: ceiling >= 0,
  proof_ensure: res => -ceiling <= res && res <= ceiling,
} {
  let neg = -ceiling
  if sample > ceiling {
    ceiling
  } else if sample < neg {
    neg
  } else {
    sample
  }
}

///|
/// Admits one note onset into a bounded voice pool (`max_poly` sounding + `fade_res` fading).
/// When `active == max_poly`, moves the oldest active voice into the fade reserve (or reclaims
/// a fading slot if the fade reserve is saturated) while preserving all capacity bounds.
pub fn polyphony_admit_step(
  active : Int32,
  fading : Int32,
  max_poly : Int32,
  fade_res : Int32,
) -> (Int32, Int32) where {
  proof_require: max_poly >= 1 &&
  fade_res >= 0 &&
  max_poly <= 2147483647 - fade_res &&
  0 <= active &&
  active <= max_poly &&
  0 <= fading &&
  fading <= fade_res,
  proof_ensure: res => match res {
    (next_active, next_fading) =>
      0 <= next_active &&
      next_active <= max_poly &&
      0 <= next_fading &&
      next_fading <= fade_res &&
      next_active + next_fading <= max_poly + fade_res
  },
} {
  if active < max_poly {
    (active + 1, fading)
  } else if fading < fade_res {
    (active, fading + 1)
  } else {
    (active, fading)
  }
}

///|
/// Exact cycle-boundary ownership partition for live score hot-swap:
/// onsets strictly before `boundary` belong to `cur_gen`; onsets at or after `boundary`
/// belong to `next_gen`.
pub fn hotswap_partition_gen(
  onset : Int32,
  boundary : Int32,
  cur_gen : Int32,
  next_gen : Int32,
) -> Int32 where {
  proof_ensure: res => if onset < boundary {
    res == cur_gen
  } else {
    res == next_gen
  },
} {
  if onset < boundary {
    cur_gen
  } else {
    next_gen
  }
}

///|
/// Exact non-negative rational Euclidean floor division returning `(quotient, remainder)`
/// satisfying `0 <= rem < den` and `q * den + rem == num`.
pub fn rat_euclid_floor_nonneg(num : Int32, den : Int32) -> (Int32, Int32) where {
  proof_require: num >= 0 && den > 0,
  proof_ensure: res => match res {
    (q, rem) => 0 <= q && 0 <= rem && rem < den && q * den + rem == num
  },
} {
  (num / den, num % den)
}

///|
/// Computes the safe sub-block render length bounded by remaining block frames and the
/// sample-accurate offset to the next scheduled event.
pub fn block_slice_len(
  rem_frames : Int32,
  next_event_offset : Int32,
) -> Int32 where {
  proof_require: rem_frames > 0 && next_event_offset > 0,
  proof_ensure: res => 1 <= res &&
  res <= rem_frames &&
  res <= next_event_offset,
} {
  if rem_frames <= next_event_offset {
    rem_frames
  } else {
    next_event_offset
  }
}

///|
/// Overflow-free signed midpoint kernel for quantized ADAA fallback intervals (`WM-023`),
/// proving the computed midpoint lies inclusively between `x0` and `x1` without `x0 + x1` overflow.
pub fn adaa_midpoint_i32(x0 : Int32, x1 : Int32) -> Int32 where {
  proof_require: -2147483647 <= x0 &&
  x0 <= 2147483647 &&
  -2147483647 <= x1 &&
  x1 <= 2147483647,
  proof_ensure: res => if x0 <= x1 {
    x0 <= res && res <= x1
  } else {
    x1 <= res && res <= x0
  },
} {
  let q0 = x0 / 2
  let q1 = x1 / 2
  let r0 = x0 % 2
  let r1 = x1 % 2
  q0 + q1 + (r0 + r1) / 2
}
