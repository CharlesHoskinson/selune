///|
/// Iannis Xenakis Boolean Sieve algebra (modulo residue classes under Union,
/// Intersection, Complement, Symmetric Difference) and Poisson/Cauchy stochastic clouds.

///|
#derive(Debug, Eq)
pub(all) enum SieveExpr {
  Residue(Int, Int)
  Union(SieveExpr, SieveExpr)
  Inter(SieveExpr, SieveExpr)
  Compl(SieveExpr)
  SymDiff(SieveExpr, SieveExpr)
}

///|
/// Validates that every `Residue(modulus, _)` inside `expr` has `modulus > 0`.
pub fn validate_sieve(expr : SieveExpr) -> Unit raise ComposeError {
  match expr {
    Residue(m, _) =>
      if m <= 0 {
        raise InvalidSieveModulus(
          modulus=m,
          message="Xenakis sieve modulus must be strictly positive",
        )
      }
    Compl(inner) => validate_sieve(inner)
    Union(a, b) | Inter(a, b) | SymDiff(a, b) => {
      validate_sieve(a)
      validate_sieve(b)
    }
  }
}

///|
fn eval_sieve_unchecked(expr : SieveExpr, n : Int) -> Bool {
  match expr {
    Residue(m, shift) => @harmony.mod_pos(n, m) == @harmony.mod_pos(shift, m)
    Union(a, b) => eval_sieve_unchecked(a, n) || eval_sieve_unchecked(b, n)
    Inter(a, b) => eval_sieve_unchecked(a, n) && eval_sieve_unchecked(b, n)
    Compl(inner) => !eval_sieve_unchecked(inner, n)
    SymDiff(a, b) => eval_sieve_unchecked(a, n) != eval_sieve_unchecked(b, n)
  }
}

///|
/// Evaluates whether integer `n` belongs to the Xenakis sieve `expr`.
/// Raises `ComposeError::InvalidSieveModulus` if any residue modulus is `<= 0`.
pub fn sieve_contains(expr : SieveExpr, n : Int) -> Bool raise ComposeError {
  validate_sieve(expr)
  eval_sieve_unchecked(expr, n)
}

///|
fn lcm_pos_i64(a : Int64, b : Int64) -> Int64 raise ComposeError {
  let g = @harmony.gcd_i64(a, b)
  if g <= 0L {
    raise InvalidSieveModulus(modulus=0, message="invalid sieve lcm gcd")
  }
  let q = a / g
  if q > 2147483647L / b {
    raise InvalidConfig(message="sieve period exceeds 32-bit integer bounds")
  }
  q * b
}

///|
fn sieve_period_i64(expr : SieveExpr) -> Int64 raise ComposeError {
  match expr {
    Residue(m, _) => {
      if m <= 0 {
        raise InvalidSieveModulus(
          modulus=m,
          message="Xenakis sieve modulus must be strictly positive",
        )
      }
      m.to_int64()
    }
    Compl(inner) => sieve_period_i64(inner)
    Union(a, b) | Inter(a, b) | SymDiff(a, b) => {
      let pa = sieve_period_i64(a)
      let pb = sieve_period_i64(b)
      lcm_pos_i64(pa, pb)
    }
  }
}

///|
/// Computes the exact positive least-common-multiple period of a Xenakis sieve.
/// For example, `(3@0 & !4@0) | 7@2` has exact period `lcm(3, 4, 7) = 84`.
pub fn sieve_period(expr : SieveExpr) -> Int raise ComposeError {
  sieve_period_i64(expr).to_int()
}

///|
/// Enumerates all integers `n` in `[lo, hi]` accepted by `expr`.
pub fn sieve_points(
  expr : SieveExpr,
  lo : Int,
  hi : Int,
) -> Array[Int] raise ComposeError {
  validate_sieve(expr)
  if hi < lo {
    raise InvalidConfig(message="sieve_points requires lo <= hi")
  }
  let out : Array[Int] = []
  for n = lo; n <= hi; n = n + 1 {
    if eval_sieve_unchecked(expr, n) {
      out.push(n)
    }
  }
  out
}

///|
/// Generates a boolean rhythm onset mask of length `steps` from a Xenakis sieve.
pub fn sieve_rhythm_onsets(
  expr : SieveExpr,
  steps : Int,
) -> Array[Bool] raise ComposeError {
  validate_sieve(expr)
  if steps < 0 {
    raise InvalidConfig(message="sieve_rhythm_onsets requires steps >= 0")
  }
  let out : Array[Bool] = Array(capacity=steps)
  for i = 0; i < steps; i = i + 1 {
    out.push(eval_sieve_unchecked(expr, i))
  }
  out
}

///|
/// Generates a Xenakis Poisson/Cauchy stochastic note cloud constrained to the
/// pitch set carved out by `sieve` across `[lo_midi, hi_midi]` over `bars` bars.
/// Inter-onset times follow an exponential Poisson process (`density` events/beat),
/// and pitches disperse with a clamped Cauchy kernel around a slowly drifting center.
pub fn generate_sieve_cloud(
  sieve : SieveExpr,
  bars : Int,
  density : Double,
  seed : UInt64,
  lo_midi? : Int = 48,
  hi_midi? : Int = 84,
) -> Array[ComposedNote] raise ComposeError {
  validate_sieve(sieve)
  if bars <= 0 {
    raise InvalidConfig(message="generate_sieve_cloud requires bars > 0")
  }
  if density.is_nan() || density.is_inf() || density <= 0.0 {
    raise InvalidConfig(
      message="generate_sieve_cloud requires finite density > 0",
    )
  }
  if hi_midi < lo_midi {
    raise InvalidConfig(message="lo_midi must be <= hi_midi")
  }
  let pool = sieve_points(sieve, lo_midi, hi_midi)
  if pool.length() == 0 {
    return []
  }
  let rng = @time.SplitMix64::new(seed)
  let total_beats = (bars * 4).to_double()
  let max_events = bars * 64
  let out : Array[ComposedNote] = []
  let mut t_beats = 0.0
  let mut count = 0
  while t_beats < total_beats && count < max_events {
    // Exponential waiting time dt = -ln(1 - u) / lambda
    let u = clamp_double(rng.next_unit(), 1.0e-6, 1.0 - 1.0e-6)
    let dt = -@math.ln(1.0 - u) / density
    let onset_beats = t_beats
    t_beats = t_beats + (if dt < 0.0625 { 0.0625 } else { dt })
    if onset_beats >= total_beats {
      break
    }
    // Quantize onset & duration to exact rational 1/16th-beat ticks (1/64th bar)
    let onset_ticks = (onset_beats * 16.0 + 0.5).floor().to_int()
    let raw_dur_beats = clamp_double(
      (0.35 + rng.next_unit() * 0.9) / (0.5 + density * 0.25),
      0.125,
      2.0,
    )
    let dur_ticks = (raw_dur_beats * 16.0 + 0.5).floor().to_int()
    let safe_dur_ticks = if dur_ticks < 2 { 2 } else { dur_ticks }
    // Slowly drifting center + Cauchy pitch dispersion clamped to pool range
    let frac = onset_beats / total_beats
    let center = (pool.length() - 1).to_double() *
      (0.5 + 0.25 * @math.sin(frac * @math.PI * 2.0))
    let u_c = clamp_double(rng.next_unit(), 0.04, 0.96)
    let cauchy = @math.tan(@math.PI * (u_c - 0.5)) * 1.6
    let idx_d = clamp_double(
      (center + cauchy + 0.5).floor(),
      0.0,
      (pool.length() - 1).to_double(),
    )
    let midi = pool[idx_d.to_int()]
    let arch_vel = 0.45 + 0.35 * @math.sin(frac * @math.PI) + rng.next_signed() * 0.10
    let vel = clamp_double(arch_vel, 0.22, 0.95)
    let onset_rat = rat_of_int_safe(onset_ticks, 64)
    let dur_rat = rat_of_int_safe(safe_dur_ticks, 64)
    let is_strong = onset_ticks % 32 == 0
    out.push({
      onset: onset_rat,
      dur: dur_rat,
      midi,
      velocity: vel,
      voice: 0,
      is_strong_beat: is_strong,
    })
    count = count + 1
  }
  out
}
