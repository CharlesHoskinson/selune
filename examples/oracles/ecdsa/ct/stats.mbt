// Dudect Welch two-sample t-test with 95th-percentile outlier cropping,
// deterministic SplitMix64 interleaved scheduling, and a single shared timed code path
// to eliminate instruction-alignment and branch-predictor harness asymmetry.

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
  stddev0 : Double
  stddev1 : Double
  t_stat : Double
  t_milli_signed : Int64
  abs_t_milli_ceil : Int64
  abs_t_milli_floor : Int64
}

///|
pub struct WorkloadMeasurement {
  name : String
  role : String
  inner_reps : Int
  wall_ns : UInt64
  stats : WelchResult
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
      stddev0: 0.0,
      stddev1: 0.0,
      t_stat: 0.0,
      t_milli_signed: 0L,
      abs_t_milli_ceil: 0L,
      abs_t_milli_floor: 0L,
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
    stddev0: if var0 > 0.0 { var0.sqrt() } else { 0.0 },
    stddev1: if var1 > 0.0 { var1.sqrt() } else { 0.0 },
    t_stat,
    t_milli_signed,
    abs_t_milli_ceil,
    abs_t_milli_floor,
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
/// timed code path (`run_one`) over symmetric power-of-two pools (`pool0`, `pool1`).
/// Pool selection happens strictly BEFORE `read_cntvct()` so class 0 and class 1
/// execute identical instructions at identical PCs inside `[t0, t1]`.
pub fn[T] measure_workload_shared(
  name : String,
  role : String,
  warmup_samples : Int,
  measured_samples : Int,
  inner_reps : Int,
  seed : UInt64,
  pool0 : FixedArray[T],
  pool1 : FixedArray[T],
  run_one : (T) -> UInt64,
) -> WorkloadMeasurement {
  let rng = SplitMix64::new(seed)
  let reps = if inner_reps < 1 { 1 } else { inner_reps }
  let n_pool = if pool0.length() < pool1.length() {
    pool0.length()
  } else {
    pool1.length()
  }
  let mask = n_pool - 1
  // Interleave pool0 and pool1 into ONE single pointer array so adjacent
  // (class 0, class 1) entries occupy the exact same 16-byte quadword,
  // 64-byte L1D cache line, and 4 KiB TLB page (eliminating 4K-aliasing
  // bias between separate 4 KiB pool arrays on ARM64 Cortex-X925).
  let combined = FixedArray::makei(n_pool * 2, fn(idx) {
    let slot = idx >> 1
    if (idx & 1) == 0 {
      pool0[slot]
    } else {
      pool1[slot]
    }
  })
  let mut sink : UInt64 = 0UL

  // Warmup phase (interleaved, discarded)
  for w = 0; w < warmup_samples; w = w + 1 {
    let cls_bit = w & 1
    let mut local_acc : UInt64 = 0UL
    for r = 0; r < reps; r = r + 1 {
      local_acc = local_acc ^ run_one(combined[(((w + r) & mask) << 1) | cls_bit])
    }
    sink = sink ^ black_box_u64(local_acc)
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
    // and interleaved pointer-array cache line).
    let t0 = read_cntvct()
    let mut local_acc : UInt64 = 0UL
    for r = 0; r < reps; r = r + 1 {
      local_acc = local_acc ^
        run_one(combined[(((base_idx + r) & mask) << 1) | cls_bit])
    }
    sink = sink ^ black_box_u64(local_acc)
    let t1 = read_cntvct()
    ticks[i] = t1 - t0
  }
  let wall_end = now_ns()
  let stats = compute_welch_dudect(classes, ticks)
  {
    name,
    role,
    inner_reps: reps,
    wall_ns: wall_end - wall_start,
    stats,
    sink_acc: black_box_u64(sink),
  }
}
