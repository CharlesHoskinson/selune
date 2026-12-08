///|
/// Strict O(log n) zero-heap-allocation exact Bjorklund trace-inversion recursion.
///
/// Batches repeated `bc >= ac` subtractions via Euclidean quotient `q = bc / ac`,
/// guaranteeing worst-case stack depth <= 45 frames even on adversarial Fibonacci
/// pairs up to `Int32::MAX` while maintaining `ac * al + bc * bl == steps`.
fn bjorklund_recurse(
  ac : Int32,
  bc : Int32,
  al : Int32,
  bl : Int32,
  idx : Int32,
) -> (Bool, Int32) {
  if bc <= 1 || ac <= 0 {
    let a_total = ac * al
    if idx < a_total {
      (true, idx % al)
    } else {
      (false, (idx - a_total) % bl)
    }
  } else if bc >= ac {
    let q = bc / ac
    let rem = bc % ac
    let (in_a, off) = bjorklund_recurse(ac, rem, al + q * bl, bl, idx)
    if in_a {
      if off < al {
        (true, off)
      } else {
        (false, (off - al) % bl)
      }
    } else {
      (false, off)
    }
  } else {
    let (in_a, off) = bjorklund_recurse(bc, ac - bc, al + bl, al, idx)
    if in_a {
      if off < al {
        (true, off)
      } else {
        (false, off - al)
      }
    } else {
      (true, off)
    }
  }
}

///|
/// Returns the exact Bjorklund Euclidean rhythm bit at step `idx` (0-indexed)
/// for `pulses` onsets over `steps` subdivisions rotated right by `rot` steps.
///
/// Negative `pulses` selects the bitwise complement (matching Tidal/Walzer).
/// Runs in `O(log steps)` time with zero heap allocation.
pub fn euclid_bit(
  pulses : Int32,
  steps : Int32,
  idx : Int32,
  rot : Int32,
) -> Bool {
  if steps <= 0 {
    return false
  }
  let invert = pulses < 0
  let abs_p = if pulses < 0 { -pulses } else { pulses }
  let k = if abs_p > steps { steps } else { abs_p }
  let norm_i = (idx % steps + steps) % steps
  let norm_r = (rot % steps + steps) % steps
  let src_i = (norm_i - norm_r + steps) % steps
  let bit = if k == 0 {
    false
  } else if k == steps {
    true
  } else {
    let (in_a, _) = bjorklund_recurse(k, steps - k, 1, 1, src_i)
    in_a
  }
  if invert {
    !bit
  } else {
    bit
  }
}

///|
/// Returns the minimal cyclic period `steps / gcd(|pulses|, steps)` of a Euclidean rhythm
/// (Morrill 2022, Corollary 2).
pub fn euclid_minimal_period(pulses : Int32, steps : Int32) -> Int32 {
  if steps <= 0 {
    return 0
  }
  let abs_p = if pulses < 0 { -pulses } else { pulses }
  let k = if abs_p > steps { steps } else { abs_p }
  if k == 0 || k == steps {
    return 1
  }
  let g = gcd_i64_pos(k.to_int64(), steps.to_int64()).to_int()
  steps / g
}
