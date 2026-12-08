///|
/// Cross-target deterministic 64-bit SplitMix64 pseudo-random generator.
/// Uses pure UInt64 arithmetic for bit-identical streams across native, JS, and Wasm.
pub struct SplitMix64 {
  mut state : UInt64
}

///|
/// Creates a new deterministic SplitMix64 generator from `seed`.
pub fn SplitMix64::new(seed : UInt64) -> SplitMix64 {
  { state: seed }
}

///|
/// Returns the current internal 64-bit state.
pub fn SplitMix64::state(self : SplitMix64) -> UInt64 {
  self.state
}

///|
/// Advances state and returns the next 64-bit unsigned integer.
pub fn SplitMix64::next_u64(self : SplitMix64) -> UInt64 {
  self.state = self.state + 0x9e3779b97f4a7c15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
/// Returns a uniform double in `[0.0, 1.0)` using 53 bits of precision.
pub fn SplitMix64::next_unit(self : SplitMix64) -> Double {
  (self.next_u64() >> 11).to_double() / 9007199254740992.0
}

///|
/// Returns a uniform double in `[-1.0, 1.0)`.
pub fn SplitMix64::next_signed(self : SplitMix64) -> Double {
  self.next_unit() * 2.0 - 1.0
}

///|
/// Returns an unbiased uniform integer in `[0, bound)`. Returns `0` when `bound <= 1`.
pub fn SplitMix64::next_range(self : SplitMix64, bound : Int) -> Int {
  if bound <= 1 {
    return 0
  }
  let b = bound.to_uint64()
  let thresh = (0UL - b) % b
  while true {
    let r = self.next_u64()
    if r >= thresh {
      return (r % b).to_int()
    }
  }
  0
}

///|
/// Returns `true` with probability `prob` clamped to `[0.0, 1.0]`.
pub fn SplitMix64::next_bool(self : SplitMix64, prob : Double) -> Bool {
  if prob <= 0.0 {
    false
  } else if prob >= 1.0 {
    true
  } else {
    self.next_unit() < prob
  }
}

///|
/// Returns a uniform double in `[lo, hi)`. Swaps bounds if `lo > hi`.
pub fn SplitMix64::next_double_range(
  self : SplitMix64,
  lo : Double,
  hi : Double,
) -> Double {
  let a = if lo <= hi { lo } else { hi }
  let b = if lo <= hi { hi } else { lo }
  a + self.next_unit() * (b - a)
}

///|
fn clamp_alpha(alpha : Double) -> Double {
  if alpha.is_nan() {
    1.0
  } else if alpha < 0.0 {
    0.0
  } else if alpha > 2.0 {
    2.0
  } else {
    alpha
  }
}

///|
fn clamp_octaves(octaves : Int) -> Int {
  if octaves < 1 {
    1
  } else if octaves > 32 {
    32
  } else {
    octaves
  }
}

///|
/// Generalized O(1) Voss-McCartney `1/f^alpha` noise generator (`alpha in [0.0, 2.0]`).
/// Updates at most one octave row per step using `ctz`, plus one white term,
/// with exact weight normalization guaranteeing output in `[-1.0, 1.0]`.
pub struct PinkVoss {
  octaves : Int
  alpha : Double
  seed : UInt64
  rng : SplitMix64
  rows : FixedArray[Double]
  weights : FixedArray[Double]
  white_weight : Double
  inv_weight_sum : Double
  mut running_sum : Double
  mut step : UInt64
}

///|
/// Constructs a deterministic `PinkVoss` generator with `octaves` rows (default 16)
/// and spectral exponent `alpha` clamped to `[0.0, 2.0]` (default `1.0` pink noise).
pub fn PinkVoss::new(
  seed : UInt64,
  alpha? : Double = 1.0,
  octaves? : Int = 16,
) -> PinkVoss {
  let a = clamp_alpha(alpha)
  let oct = clamp_octaves(octaves)
  let rng = SplitMix64::new(seed)
  let rows = FixedArray::make(oct, 0.0)
  let weights = FixedArray::make(oct, 0.0)
  let alpha_scale = if a < 1.0 { a } else { 1.0 }
  let white_weight = if a < 1.0 {
    1.0
  } else {
    @math.pow(2.0, -0.5 * (a - 1.0))
  }
  let mut weight_sum = white_weight
  let mut running_sum = 0.0
  for k in 0..<oct {
    let w = alpha_scale * @math.pow(2.0, 0.5 * k.to_double() * (a - 1.0))
    weights[k] = w
    weight_sum = weight_sum + w
    let v = rng.next_signed() * w
    rows[k] = v
    running_sum = running_sum + v
  }
  let inv_weight_sum = if weight_sum > 0.0 { 1.0 / weight_sum } else { 1.0 }
  {
    octaves: oct,
    alpha: a,
    seed,
    rng,
    rows,
    weights,
    white_weight,
    inv_weight_sum,
    running_sum,
    step: 0UL,
  }
}

///|
/// Returns the configured octave row count.
pub fn PinkVoss::octaves(self : PinkVoss) -> Int {
  self.octaves
}

///|
/// Returns the clamped spectral exponent `alpha in [0.0, 2.0]`.
pub fn PinkVoss::alpha(self : PinkVoss) -> Double {
  self.alpha
}

///|
/// Resets the generator back to its initial deterministic seed state.
pub fn PinkVoss::reset(self : PinkVoss) -> Unit {
  self.rng.state = self.seed
  self.step = 0UL
  let mut sum = 0.0
  for k in 0..<self.octaves {
    let v = self.rng.next_signed() * self.weights[k]
    self.rows[k] = v
    sum = sum + v
  }
  self.running_sum = sum
}

///|
/// Advances one step in O(1) via `ctz` single-row update and returns
/// a deterministic sample strictly bounded in `[-1.0, 1.0]`.
pub fn PinkVoss::next_sample(self : PinkVoss) -> Double {
  self.step = self.step + 1UL
  let row_idx = self.step.ctz()
  if row_idx < self.octaves {
    let old_val = self.rows[row_idx]
    let new_val = self.rng.next_signed() * self.weights[row_idx]
    self.rows[row_idx] = new_val
    self.running_sum = self.running_sum - old_val + new_val
  }
  let white = self.rng.next_signed() * self.white_weight
  let out = (self.running_sum + white) * self.inv_weight_sum
  if out < -1.0 {
    -1.0
  } else if out > 1.0 {
    1.0
  } else {
    out
  }
}

///|
/// Alias for `PinkVoss::next_sample` matching Layer 1 API contract.
pub fn PinkVoss::next(self : PinkVoss) -> Double {
  self.next_sample()
}
