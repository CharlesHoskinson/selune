///|
/// Formally verified pure-Int production kernels for Jenevelle 2D Parallax
/// (`libs/jenevelle/v5_parallax_proofs/parallax_kernels.mbt`).
/// Discharged via `moon prove` under BOTH default math-Int and 32-bit
/// `prelude_proof_machine_int` preludes, and imported directly by `v5_parallax`.

///|
/// `SWBP-011` / `SWBP-043`: Checked Euclidean floor division & non-negative phase.
/// Guarantees `q * period + r == x` with `0 <= r < period` for signed `x` and
/// positive `period`, rejecting `period <= 0` and `INT_MIN` wraparound.
pub fn euclidean_div_mod_checked(
  x : Int,
  period : Int,
) -> (Bool, Int, Int) where {
  proof_ensure: res => {
    match res {
      (ok, q, r) =>
        if ok {
          euclidean_result_valid(x, period, q, r)
        } else {
          q == 0 && r == 0 && !euclidean_inputs_valid(x, period)
        }
    }
  },
} {
  if period <= 0 || period > 1073741823 || x < -1073741823 || x > 1073741823 {
    (false, 0, 0)
  } else {
    let q0 = x / period
    let r0 = x % period
    if r0 < 0 {
      (true, q0 - 1, r0 + period)
    } else {
      (true, q0, r0)
    }
  }
}

///|
/// `SWBP-014`: Checks that `strip_w` and `chunk_w` are positive within the
/// checked machine-Int domain and `chunk_w` divides `strip_w` exactly.
pub fn strip_chunk_divisible(strip_w : Int, chunk_w : Int) -> Bool where {
  proof_ensure: res => res == strip_chunk_divisible_spec(strip_w, chunk_w),
} {
  if strip_w >= 1 && strip_w <= 1073741823 && chunk_w >= 1 && chunk_w <= 1073741823 {
    strip_w % chunk_w == 0
  } else {
    false
  }
}

///|
/// `SWBP-011` / `SWBP-013`: Computes `(ok, wrap_q, slot, offset)` where
/// `wrap_q * (strip_w / chunk_w) + slot == chunk_idx`, `0 <= slot < strip_w / chunk_w`,
/// and `offset == slot * chunk_w`, without forming `chunk_idx * chunk_w`.
pub fn chunk_strip_offset_checked(
  chunk_idx : Int,
  strip_w : Int,
  chunk_w : Int,
) -> (Bool, Int, Int, Int) where {
  proof_ensure: res => {
    match res {
      (ok, wrap_q, slot, offset) =>
        if ok {
          chunk_strip_offset_result_valid(
            chunk_idx, strip_w, chunk_w, wrap_q, slot, offset,
          )
        } else {
          wrap_q == 0 &&
          slot == 0 &&
          offset == 0 &&
          !(strip_chunk_divisible_spec(strip_w, chunk_w) &&
          chunk_idx >= -1073741823 &&
          chunk_idx <= 1073741823)
        }
    }
  },
} {
  if !strip_chunk_divisible(strip_w, chunk_w) ||
    chunk_idx < -1073741823 ||
    chunk_idx > 1073741823 {
    (false, 0, 0, 0)
  } else {
    let count = strip_w / chunk_w
    let (ok, wrap_q, slot) = euclidean_div_mod_checked(chunk_idx, count)
    if ok {
      (true, wrap_q, slot, slot * chunk_w)
    } else {
      (false, 0, 0, 0)
    }
  }
}

///|
/// `SWBP-016` / `SWBP-043`: Checked exact inclusive chunk window `[first, last]`
/// for `[layer_left, layer_left + vis_w]` with spare margin `ahead >= 2` on both sides.
pub fn inclusive_chunk_window_checked(
  layer_left : Int,
  vis_w : Int,
  chunk_w : Int,
  ahead : Int,
) -> (Bool, Int, Int) where {
  proof_ensure: res => {
    match res {
      (ok, first, last) =>
        if ok {
          chunk_window_result_valid(layer_left, vis_w, chunk_w, ahead, first, last)
        } else {
          first == 0 &&
          last == 0 &&
          !chunk_window_inputs_valid(layer_left, vis_w, chunk_w, ahead)
        }
    }
  },
} {
  if chunk_w <= 0 ||
    chunk_w > 1073741823 ||
    vis_w < 0 ||
    vis_w > 536870911 ||
    ahead < 2 ||
    ahead > 268435455 ||
    layer_left < -536870911 ||
    layer_left > 536870911 {
    (false, 0, 0)
  } else {
    let (ok0, q0, _) = euclidean_div_mod_checked(layer_left, chunk_w)
    let (ok1, q1, _) = euclidean_div_mod_checked(layer_left + vis_w, chunk_w)
    if ok0 && ok1 {
      (true, q0 - ahead, q1 + ahead)
    } else {
      (false, 0, 0)
    }
  }
}

///|
/// `SWBP-017` / `SWBP-043`: Viewport-derived O(1) active chunk capacity bound:
/// `ceil(max_vis_w / chunk_w) + 1 + 2 * max_ahead`.
pub fn max_window_capacity_checked(
  max_vis_w : Int,
  chunk_w : Int,
  max_ahead : Int,
) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (ok, bound) =>
        if ok {
          max_capacity_result_valid(max_vis_w, chunk_w, max_ahead, bound)
        } else {
          bound == 0 && !max_capacity_inputs_valid(max_vis_w, chunk_w, max_ahead)
        }
    }
  },
} {
  if max_vis_w < 0 ||
    max_vis_w > 536870911 ||
    chunk_w <= 0 ||
    max_ahead < 2 ||
    max_ahead > 268435455 {
    (false, 0)
  } else {
    let tiles = if max_vis_w == 0 {
      0
    } else {
      (max_vis_w - 1) / chunk_w + 1
    }
    (true, tiles + 1 + 2 * max_ahead)
  }
}

///|
/// `SWBP-017`: Overflow-safe check that inclusive `[first, last]` fits within `max_cap`.
pub fn window_fits_capacity(
  first : Int,
  last : Int,
  max_cap : Int,
) -> Bool where {
  proof_ensure: res => res == window_fits_capacity_spec(first, last, max_cap),
} {
  if max_cap >= 1 &&
    first >= -1073741823 &&
    last <= 1073741823 &&
    first <= last {
    last - first <= max_cap - 1
  } else {
    false
  }
}

///|
/// `SWBP-006` / `SWBP-009`: Pure foreground depth and elevated margin admission gate.
pub fn foreground_depth_and_margin_valid(
  is_foreground_scroll : Bool,
  z_order : Int,
  gameplay_z : Int,
  gameplay_ahead : Int,
  layer_ahead : Int,
) -> Bool where {
  proof_ensure: res => {
    res ==
    foreground_policy_spec(
      is_foreground_scroll, z_order, gameplay_z, gameplay_ahead, layer_ahead,
    )
  },
} {
  if gameplay_ahead < 2 || layer_ahead < 2 {
    false
  } else if is_foreground_scroll {
    z_order > gameplay_z && layer_ahead > gameplay_ahead
  } else {
    true
  }
}
