///|
/// Portable 4-target (`native`, `wasm`, `wasm-gc`, `js`) dudect Welch two-sample
/// t-test statistics, Welford online variance accumulator, p95 outlier cropping,
/// and deterministic SplitMix64 interleaved class schedule generator.

///|
/// Deterministic SplitMix64 PRNG for balanced randomized interleaving schedules.
pub struct SplitMix64 {
  priv mut state : UInt64
}

///|
pub fn SplitMix64::new(seed : UInt64) -> SplitMix64 {
  { state: seed }
}

///|
pub fn SplitMix64::next_u64(self : SplitMix64) -> UInt64 {
  self.state = self.state + 0x9E37_79B9_7F4A_7C15UL
  let mut z = self.state
  z = (z ^ (z >> 30)) * 0xBF58_476D_1CE4_E5B9UL
  z = (z ^ (z >> 27)) * 0x94D0_49BB_1331_11EBUL
  z ^ (z >> 31)
}

///|
pub fn SplitMix64::next_bounded(self : SplitMix64, bound : Int) -> Int {
  if bound <= 1 {
    return 0
  }
  let b = bound.to_uint64()
  (self.next_u64() % b).to_int()
}

///|
/// Numerically stable Welford online mean and variance accumulator.
#derive(Eq, Debug)
pub struct WelfordStats {
  priv mut n : Int64
  priv mut mean : Double
  priv mut m2 : Double
}

///|
pub fn WelfordStats::new() -> WelfordStats {
  { n: 0L, mean: 0.0, m2: 0.0 }
}

///|
pub fn WelfordStats::push(self : WelfordStats, x : Double) -> Unit {
  self.n = self.n + 1L
  let delta = x - self.mean
  self.mean = self.mean + delta / self.n.to_double()
  let delta2 = x - self.mean
  self.m2 = self.m2 + delta * delta2
}

///|
pub fn WelfordStats::count(self : WelfordStats) -> Int64 {
  self.n
}

///|
pub fn WelfordStats::mean(self : WelfordStats) -> Double {
  self.mean
}

///|
/// Unbiased sample variance (`M2 / (n - 1)`), or `0.0` when `n < 2`.
pub fn WelfordStats::variance(self : WelfordStats) -> Double {
  if self.n > 1L {
    self.m2 / (self.n - 1L).to_double()
  } else {
    0.0
  }
}

///|
pub fn WelfordStats::stddev(self : WelfordStats) -> Double {
  let v = self.variance()
  if v > 0.0 {
    v.sqrt()
  } else {
    0.0
  }
}

///|
/// Welch two-sample t-test result with percentile cropping metadata and
/// integer milli-unit bounds (`4500L` == `4.500`).
#derive(Eq, Debug)
pub(all) struct WelchTResult {
  raw_samples : Int64
  cropped_samples : Int64
  crop_percentile : Int
  p95_cutoff : UInt64
  n0 : Int64
  n1 : Int64
  mean0 : Double
  mean1 : Double
  var0 : Double
  var1 : Double
  stddev0 : Double
  stddev1 : Double
  t_stat : Double
  t_milli : Int64
  abs_t_milli : Int64
  abs_t_milli_ceil : Int64
  abs_t_milli_floor : Int64
}

///|
fn double_abs(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn ceil_nonneg_to_i64(x : Double) -> Int64 {
  if x <= 0.0 {
    return 0L
  }
  let floored = x.to_int64()
  if x > floored.to_double() {
    floored + 1L
  } else {
    floored
  }
}

///|
fn round_signed_to_i64(x : Double) -> Int64 {
  if x >= 0.0 {
    (x + 0.5).to_int64()
  } else {
    (x - 0.5).to_int64()
  }
}

///|
/// Compute the inclusive upper-tail cutoff at `percentile` (`1..=100`) for
/// outlier cropping (rejecting OS preemption, interrupt, and GC jitter spikes).
pub fn crop_percentile_cutoff(
  ticks : FixedArray[UInt64],
  percentile : Int,
) -> UInt64 {
  let n = ticks.length()
  if n == 0 {
    return 0UL
  }
  let p = if percentile < 1 {
    1
  } else if percentile > 100 {
    100
  } else {
    percentile
  }
  let sorted : Array[UInt64] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    sorted.push(ticks[i])
  }
  sorted.sort()
  if p == 100 {
    return sorted[n - 1]
  }
  let mut idx = (n * p) / 100
  if idx > 0 {
    idx = idx - 1
  }
  if idx >= n {
    idx = n - 1
  }
  sorted[idx]
}

///|
/// Compute the 95th-percentile inclusive cutoff (`crop_p95`).
pub fn crop_p95(ticks : FixedArray[UInt64]) -> UInt64 {
  crop_percentile_cutoff(ticks, 95)
}

///|
/// Compute Welch's two-sample t-test with percentile cropping (`crop_percentile`, default 95)
/// using Welford online variance per class.
///
/// Rounding conservatism:
/// - `abs_t_milli` and `abs_t_milli_ceil` round UP (strict upper bound for CT pass gates).
/// - `abs_t_milli_floor` rounds DOWN (strict lower bound for positive leaky control detection).
pub fn compute_welch_t(
  classes : FixedArray[Byte],
  ticks : FixedArray[UInt64],
  crop_percentile? : Int = 95,
) -> WelchTResult {
  let n = ticks.length()
  let pct = if crop_percentile < 1 {
    1
  } else if crop_percentile > 100 {
    100
  } else {
    crop_percentile
  }
  if n == 0 || classes.length() != n {
    return {
      raw_samples: 0L,
      cropped_samples: 0L,
      crop_percentile: pct,
      p95_cutoff: 0UL,
      n0: 0L,
      n1: 0L,
      mean0: 0.0,
      mean1: 0.0,
      var0: 0.0,
      var1: 0.0,
      stddev0: 0.0,
      stddev1: 0.0,
      t_stat: 0.0,
      t_milli: 0L,
      abs_t_milli: 0L,
      abs_t_milli_ceil: 0L,
      abs_t_milli_floor: 0L,
    }
  }
  let cutoff = crop_percentile_cutoff(ticks, pct)
  let s0 = WelfordStats::new()
  let s1 = WelfordStats::new()
  for i = 0; i < n; i = i + 1 {
    let v = ticks[i]
    if v <= cutoff {
      if classes[i] == b'\x00' {
        s0.push(v.to_double())
      } else {
        s1.push(v.to_double())
      }
    }
  }
  let n0 = s0.count()
  let n1 = s1.count()
  let mean0 = s0.mean()
  let mean1 = s1.mean()
  let var0 = s0.variance()
  let var1 = s1.variance()
  let se_sq = (if n0 > 0L { var0 / n0.to_double() } else { 0.0 }) +
    (if n1 > 0L { var1 / n1.to_double() } else { 0.0 })

  let t_stat = if n0 < 2L || n1 < 2L {
    0.0
  } else if se_sq <= 0.0 {
    if mean0 == mean1 {
      0.0
    } else if mean0 > mean1 {
      999999.0
    } else {
      -999999.0
    }
  } else {
    (mean0 - mean1) / se_sq.sqrt()
  }

  let abs_t = double_abs(t_stat)
  let abs_milli_exact = abs_t * 1000.0
  let abs_t_milli_ceil = ceil_nonneg_to_i64(abs_milli_exact)
  let abs_t_milli_floor = abs_milli_exact.to_int64()
  let t_milli = round_signed_to_i64(t_stat * 1000.0)
  {
    raw_samples: n.to_int64(),
    cropped_samples: n0 + n1,
    crop_percentile: pct,
    p95_cutoff: cutoff,
    n0,
    n1,
    mean0,
    mean1,
    var0,
    var1,
    stddev0: s0.stddev(),
    stddev1: s1.stddev(),
    t_stat,
    t_milli,
    abs_t_milli: abs_t_milli_ceil,
    abs_t_milli_ceil,
    abs_t_milli_floor,
  }
}

///|
/// Build a deterministic, balanced randomized pairwise-blocked (AB / BA) class
/// schedule of `2 * samples_per_class` entries (`samples_per_class` class-0 and
/// `samples_per_class` class-1). Every adjacent pair `[2*k, 2*k + 1]` contains
/// one class-0 and one class-1 sample in random coin-flip order so macro CPU
/// DVFS frequency steps and thermal drift cancel out identically across classes
/// without `O(sqrt(N))` prefix imbalance.
pub fn build_interleaved_schedule(
  samples_per_class : Int,
  seed : UInt64,
) -> FixedArray[Byte] {
  if samples_per_class <= 0 {
    return FixedArray::make(0, b'\x00')
  }
  let total = samples_per_class * 2
  let classes = FixedArray::make(total, b'\x00')
  let rng = SplitMix64::new(seed)
  for k = 0; k < samples_per_class; k = k + 1 {
    if (rng.next_u64() & 1UL) == 0UL {
      classes[k * 2] = b'\x00'
      classes[k * 2 + 1] = b'\x01'
    } else {
      classes[k * 2] = b'\x01'
      classes[k * 2 + 1] = b'\x00'
    }
  }
  classes
}
