// Dudect Welch two-sample t-test with 95th-percentile outlier cropping,
// zero-variance / insufficient-timer-resolution rejection, deterministic
// SplitMix64 interleaved scheduling, power-of-two pool validation, and a
// single checkerboard-interleaved shared timed code path to eliminate
// instruction-alignment, cache-line parity, and branch-predictor asymmetry.

///|
pub struct SplitMix64 {
  mut state : UInt64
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
pub struct WelchResult {
  raw_samples : Int64
  cropped_samples : Int64
  n0 : Int64
  n1 : Int64
  p95_cutoff : UInt64
  mean0 : Double
  mean1 : Double
  var0 : Double
  var1 : Double
  stddev0 : Double
  stddev1 : Double
  t_stat : Double
  t_milli_signed : Int64
  abs_t_milli_ceil : Int64
  abs_t_milli_floor : Int64
  zero_variance : Bool
  distinct_tick_values : Int
  min_nonzero_tick_delta : UInt64
}

///|
pub struct WorkloadMeasurement {
  name : String
  role : String
  class0_description : String
  class1_description : String
  inner_reps : Int
  wall_ns : UInt64
  stats : WelchResult
  outcome : @sfct.CtTimingOutcome
  sink_acc : UInt64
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
/// Compute dudect Welch's two-sample t-test cropped at the 95th percentile.
/// Samples strictly exceeding `p95_cutoff` are discarded to reject OS
/// preemption / interrupt / GC scheduling outliers.
/// Records `zero_variance`, `distinct_tick_values`, and `min_nonzero_tick_delta`
/// so coarse/flat timer measurements fail closed as `Unknown` rather than `Pass`.
pub fn compute_welch_dudect(
  classes : FixedArray[Byte],
  ticks : FixedArray[UInt64],
) -> WelchResult {
  let n = ticks.length()
  if n == 0 || classes.length() != n {
    return {
      raw_samples: 0L,
      cropped_samples: 0L,
      n0: 0L,
      n1: 0L,
      p95_cutoff: 0UL,
      mean0: 0.0,
      mean1: 0.0,
      var0: 0.0,
      var1: 0.0,
      stddev0: 0.0,
      stddev1: 0.0,
      t_stat: 0.0,
      t_milli_signed: 0L,
      abs_t_milli_ceil: 0L,
      abs_t_milli_floor: 0L,
      zero_variance: true,
      distinct_tick_values: 0,
      min_nonzero_tick_delta: 0UL,
    }
  }
  let sorted : Array[UInt64] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    sorted.push(ticks[i])
  }
  sorted.sort()
  let mut p95_idx = (n * 95) / 100
  if p95_idx > 0 {
    p95_idx = p95_idx - 1
  }
  if p95_idx >= n {
    p95_idx = n - 1
  }
  let p95_cutoff = sorted[p95_idx]

  let mut distinct_tick_values = 0
  let mut min_nonzero_tick_delta : UInt64 = 0UL
  let mut has_prev = false
  let mut prev_tick : UInt64 = 0UL
  for i = 0; i < n; i = i + 1 {
    let v = sorted[i]
    if v <= p95_cutoff {
      if !has_prev {
        has_prev = true
        prev_tick = v
        distinct_tick_values = 1
      } else if v != prev_tick {
        distinct_tick_values = distinct_tick_values + 1
        let d = v - prev_tick
        if min_nonzero_tick_delta == 0UL || d < min_nonzero_tick_delta {
          min_nonzero_tick_delta = d
        }
        prev_tick = v
      }
    }
  }

  // Welford online mean & M2 per class on samples <= p95_cutoff.
  let mut n0 : Int64 = 0L
  let mut mean0 = 0.0
  let mut m2_0 = 0.0
  let mut n1 : Int64 = 0L
  let mut mean1 = 0.0
  let mut m2_1 = 0.0
  for i = 0; i < n; i = i + 1 {
    let v_u64 = ticks[i]
    if v_u64 <= p95_cutoff {
      let x = v_u64.to_double()
      if classes[i] == b'\x00' {
        n0 = n0 + 1L
        let delta = x - mean0
        mean0 = mean0 + delta / n0.to_double()
        let delta2 = x - mean0
        m2_0 = m2_0 + delta * delta2
      } else {
        n1 = n1 + 1L
        let delta = x - mean1
        mean1 = mean1 + delta / n1.to_double()
        let delta2 = x - mean1
        m2_1 = m2_1 + delta * delta2
      }
    }
  }

  let var0 = if n0 > 1L { m2_0 / (n0 - 1L).to_double() } else { 0.0 }
  let var1 = if n1 > 1L { m2_1 / (n1 - 1L).to_double() } else { 0.0 }
  let se_sq = (if n0 > 0L { var0 / n0.to_double() } else { 0.0 }) +
    (if n1 > 0L { var1 / n1.to_double() } else { 0.0 })

  let zero_variance = n0 < 2L ||
    n1 < 2L ||
    distinct_tick_values <= 1 ||
    (var0 <= 0.0 && var1 <= 0.0 && mean0 == mean1)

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
  let t_milli_signed = round_signed_to_i64(t_stat * 1000.0)
  {
    raw_samples: n.to_int64(),
    cropped_samples: n0 + n1,
    n0,
    n1,
    p95_cutoff,
    mean0,
    mean1,
    var0,
    var1,
    stddev0: if var0 > 0.0 { var0.sqrt() } else { 0.0 },
    stddev1: if var1 > 0.0 { var1.sqrt() } else { 0.0 },
    t_stat,
    t_milli_signed,
    abs_t_milli_ceil,
    abs_t_milli_floor,
    zero_variance,
    distinct_tick_values,
    min_nonzero_tick_delta,
  }
}

///|
/// Classify a workload measurement into `Pass`, `Fail`, or `Unknown(reason)`.
/// Enforces post-crop per-class sample floor (`>= max(min_per_class, 2)`, default
/// `@sfct.DEFAULT_MIN_SAMPLES_PER_CLASS = 100` for release admission), zero-variance
/// rejection, and unresolved sub-quantum rejection — NEVER returns `Pass` on
/// degenerate cropped classes.
pub fn classify_workload_outcome(
  role : String,
  stats : WelchResult,
  max_abs_t_milli : Int64,
  min_pos_t_milli : Int64,
  min_samples : Int64,
  timer_step_ticks : UInt64,
  min_per_class? : Int64 = @sfct.DEFAULT_MIN_SAMPLES_PER_CLASS,
) -> @sfct.CtTimingOutcome {
  let required_per_class = if min_per_class < @sfct.MIN_WELCH_SAMPLES_PER_CLASS {
    @sfct.MIN_WELCH_SAMPLES_PER_CLASS
  } else {
    min_per_class
  }
  if stats.n0 < required_per_class ||
    stats.n1 < required_per_class ||
    stats.cropped_samples < min_samples ||
    stats.n0 + stats.n1 < min_samples {
    return Unknown(InsufficientSamples)
  }
  if stats.zero_variance ||
    stats.distinct_tick_values <= 1 ||
    (stats.var0 <= 0.0 && stats.var1 <= 0.0 && stats.mean0 == stats.mean1) {
    return Unknown(ZeroVariance)
  }
  if stats.p95_cutoff == 0UL ||
    (timer_step_ticks > 0UL &&
    stats.mean0 < timer_step_ticks.to_double() &&
    stats.mean1 < timer_step_ticks.to_double()) {
    return Unknown(TimerResolutionInsufficient)
  }
  if role == "positive_control" {
    if min_pos_t_milli > 0L && stats.abs_t_milli_floor >= min_pos_t_milli {
      Pass
    } else {
      Fail
    }
  } else if max_abs_t_milli > 0L &&
    stats.abs_t_milli_ceil >= 0L &&
    stats.abs_t_milli_ceil < max_abs_t_milli {
    Pass
  } else {
    Fail
  }
}

///|
/// Build a pairwise-randomized interleaved schedule of `n` samples (`n / 2` pairs).
/// Each consecutive pair flips an unbiased coin for `(0, 1)` vs `(1, 0)` so class
/// order is unpredictable to branch predictors while bounding cumulative temporal
/// class imbalance to at most 1 sample against thermal/L3 background drift.
pub fn build_interleaved_schedule(
  n : Int,
  rng : SplitMix64,
) -> FixedArray[Byte] {
  let classes = FixedArray::make(n, b'\x00')
  let pairs = n / 2
  for p = 0; p < pairs; p = p + 1 {
    let idx = p * 2
    if (rng.next_u64() & 1UL) == 0UL {
      classes[idx] = b'\x00'
      classes[idx + 1] = b'\x01'
    } else {
      classes[idx] = b'\x01'
      classes[idx + 1] = b'\x00'
    }
  }
  if (n & 1) == 1 {
    classes[n - 1] = if (rng.next_u64() & 1UL) == 0UL { b'\x00' } else { b'\x01' }
  }
  classes
}

///|
/// Execute an interleaved fixed-vs-random timing measurement using ONE shared
/// timed code path (`run_one`) over symmetric checkerboard-interleaved pools
/// (`pool0`, `pool1`).
///
/// Pool symmetry & complete slot coverage:
/// - Rejects empty or mismatched pool lengths via `@sfct.validate_shared_pool_size`,
///   and supports arbitrary positive pool lengths (including non-power-of-two lengths
///   such as `3`) using branch-free `& (period - 1)` for power-of-two periods and
///   exact `% period` wrapping otherwise so no slot is ever skipped.
/// - Checkerboard layout: even `j` stores `(pool0[j % n], pool1[j % n])`, odd `j`
///   stores `(pool1[j % n], pool0[j % n])`, with period `2 * n` when `n` is odd, so
///   lookup `slot = (j << 1) | ((j ^ cls_bit) & 1)` hits 50% even / 50% odd array
///   slots for BOTH classes, eliminating positional cache-line offset asymmetry.
pub fn[T] measure_workload_shared(
  name : String,
  role : String,
  class0_description : String,
  class1_description : String,
  warmup_samples : Int,
  measured_samples : Int,
  inner_reps : Int,
  seed : UInt64,
  timer_step_ticks : UInt64,
  pool0 : FixedArray[T],
  pool1 : FixedArray[T],
  run_one : (T) -> UInt64,
) -> WorkloadMeasurement {
  let n_pool = match
    @sfct.validate_shared_pool_size(pool0.length(), pool1.length()) {
    Ok(v) => v
    Err(msg) => abort("measure_workload_shared invalid pool for " + name + ": " + msg)
  }
  let rng = SplitMix64::new(seed)
  let reps = if inner_reps < 1 { 1 } else { inner_reps }
  let period = if (n_pool & 1) == 0 { n_pool } else { n_pool * 2 }
  let is_pow2_period = (period & (period - 1)) == 0
  let mask = period - 1
  // Checkerboard-interleave pool0 and pool1 into ONE single pointer array so
  // both classes occupy 50% even and 50% odd slots in identical 64-byte L1D lines
  // and every slot in [0, n_pool) is visited uniformly for arbitrary positive lengths.
  let combined = FixedArray::makei(period * 2, fn(idx) {
    let j = idx >> 1
    let pool_idx = j % n_pool
    let parity = (j ^ (idx & 1)) & 1
    if parity == 0 {
      pool0[pool_idx]
    } else {
      pool1[pool_idx]
    }
  })
  let run_batch = if is_pow2_period {
    fn(cls_bit : Int, base_idx : Int) -> UInt64 {
      let mut local_acc : UInt64 = 0UL
      for r = 0; r < reps; r = r + 1 {
        let j = (base_idx + r) & mask
        let slot = (j << 1) | ((j ^ cls_bit) & 1)
        local_acc = local_acc ^ run_one(combined[slot])
      }
      local_acc
    }
  } else {
    fn(cls_bit : Int, base_idx : Int) -> UInt64 {
      let mut local_acc : UInt64 = 0UL
      for r = 0; r < reps; r = r + 1 {
        let rem = (base_idx + r) % period
        let j = if rem < 0 { rem + period } else { rem }
        let slot = (j << 1) | ((j ^ cls_bit) & 1)
        local_acc = local_acc ^ run_one(combined[slot])
      }
      local_acc
    }
  }
  let mut sink : UInt64 = 0UL

  // Warmup phase (interleaved, discarded)
  for w = 0; w < warmup_samples; w = w + 1 {
    sink = sink ^ black_box_u64(run_batch(w & 1, w))
  }

  let classes = build_interleaved_schedule(measured_samples, rng)
  let ticks = FixedArray::make(measured_samples, 0UL)
  let mut idx0 = 0
  let mut idx1 = 0

  let wall_start = now_ns()
  for i = 0; i < measured_samples; i = i + 1 {
    let is_c0 = classes[i] == b'\x00'
    let cls_bit = if is_c0 { 0 } else { 1 }
    let base_idx = if is_c0 {
      let b = idx0
      idx0 = idx0 + 1
      b
    } else {
      let b = idx1
      idx1 = idx1 + 1
      b
    }
    // Single shared timed region for BOTH classes (identical PC, branch predictor,
    // and checkerboard-interleaved pointer-array cache line).
    let t0 = read_cntvct()
    let local_acc = run_batch(cls_bit, base_idx)
    sink = sink ^ black_box_u64(local_acc)
    let t1 = read_cntvct()
    ticks[i] = t1 - t0
  }
  let wall_end = now_ns()
  let stats = compute_welch_dudect(classes, ticks)
  let policy = @core.ConstantTimeGatePolicy::default_v030()
  let outcome = classify_workload_outcome(
    role,
    stats,
    policy.max_allowed_abs_t_milli,
    POSITIVE_CONTROL_MIN_T_MILLI,
    policy.min_samples,
    timer_step_ticks,
  )
  {
    name,
    role,
    class0_description,
    class1_description,
    inner_reps: reps,
    wall_ns: wall_end - wall_start,
    stats,
    outcome,
    sink_acc: black_box_u64(sink),
  }
}
