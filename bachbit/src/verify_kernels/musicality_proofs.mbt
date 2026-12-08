///|
/// Dual-prelude `moon prove`-verified BachBit Musicality v2 kernels (`MUS_001..MUS_008`).
///
/// Every kernel discharges 100% of verification conditions under BOTH:
/// - default mathematical-integer prelude (`prelude_proof`)
/// - 32-bit machine-integer prelude (`prelude_proof_machine_int`)
/// with zero external dependencies, zero bitwise operators, and zero `sorry`.

///|
/// `MUS_001` (`BB2-001`, `BB2-010`): Quadratic/linear rubato stretch duration positivity.
/// For any positive duration `d` and stretch factor `x > -1/2` (`x_milli > -500`, scaled x1000),
/// returns a strictly positive stretched duration without signed 32-bit overflow.
pub fn stretch_dur_positive(d : Int, x_milli : Int) -> Int where {
  proof_require: 1 <= d &&
  d <= 500000 &&
  -499 <= x_milli &&
  x_milli <= 1000,
  proof_ensure: res => res > 0,
} {
  let factor = 1000 + 2 * x_milli
  (d * factor + 999) / 1000
}

///|
/// `MUS_002` (`BB2-010`): Final ritardando strict timestamp monotonicity.
/// Advancing any non-negative timestamp `t_prev` by a positive step `dt` strictly increases time.
pub fn ritard_monotone_step(t_prev : Int, dt : Int) -> Int where {
  proof_require: 0 <= t_prev && 0 < dt && t_prev <= 2147483647 - dt,
  proof_ensure: res => res > t_prev && res == t_prev + dt,
} {
  t_prev + dt
}

///|
/// `MUS_003` (`BB2-009`): L-system exact rational split duration conservation.
/// Any non-negative child split `(r1, r2)` summing to `denom > 0` conserves total duration exactly.
pub fn lsystem_ratio_conserved(r1 : Int, r2 : Int, denom : Int) -> Int where {
  proof_require: denom > 0 &&
  0 <= r1 &&
  r1 <= denom &&
  0 <= r2 &&
  r2 == denom - r1,
  proof_ensure: res => res == denom && res > 0,
} {
  r1 + r2
}

///|
/// `MUS_004` (`BB2-009`): Factor Oracle suffix link and repeated-suffix length validity guard.
/// Returns `true` iff `idx > 0`, `0 <= sfx < idx`, and `0 <= lrs <= idx`.
pub fn factor_oracle_link_valid(idx : Int, sfx : Int, lrs : Int) -> Bool where {
  proof_ensure: res => res ==
    (idx > 0 && 0 <= sfx && sfx < idx && 0 <= lrs && lrs <= idx),
} {
  idx > 0 && 0 <= sfx && sfx < idx && 0 <= lrs && lrs <= idx
}

///|
/// `MUS_005` (`BB2-006`): Invertible counterpoint interval involution at the octave (`8`),
/// tenth (`10`), or twelfth (`12`): applying `(n + 1) - d` twice restores `d` identically.
pub fn invertible_interval_involution(n : Int, d : Int) -> Int where {
  proof_require: (n == 8 || n == 10 || n == 12) && 1 <= d && d <= n,
  proof_ensure: res => res == d,
} {
  let inv1 = n + 1 - d
  n + 1 - inv1
}

///|
/// `MUS_006` (`BB2-009`): Xenakis sieve combined period positivity.
/// Any two positive sieve moduli `p1, p2` yield a strictly positive common period `>= max(p1, p2)`.
pub fn sieve_period_positive(p1 : Int, p2 : Int) -> Int where {
  proof_require: 1 <= p1 && p1 <= 46340 && 1 <= p2 && p2 <= 46340,
  proof_ensure: res => res > 0 && res >= p1 && res >= p2,
} {
  p1 * p2
}

///|
/// `MUS_007` (`BB2-013`): Coupled-string acoustic bridge passivity guard.
/// Returns `true` iff normalized bridge coupling `gamma_milli` lies strictly inside `[0, 500)`
/// (`0.0 <= gamma < 0.5`), guaranteeing passive energy-preserving reflection.
pub fn bridge_coupling_passive(gamma_milli : Int) -> Bool where {
  proof_ensure: res => res == (0 <= gamma_milli && gamma_milli < 500),
} {
  0 <= gamma_milli && gamma_milli < 500
}

///|
/// `MUS_008` (`BB2-012`): Control-rate modulation matrix cutoff clamp strictly below Nyquist.
/// Clamps any modulated cutoff `hz` into `[10, sr / 2 - 1]` for valid sample rates `1000..=192000`.
pub fn ctr_cutoff_bounded_nyquist(hz : Int, sr : Int) -> Int where {
  proof_require: 1000 <= sr && sr <= 192000,
  proof_ensure: res => 10 <= res && res < sr / 2,
} {
  let max_hz = sr / 2 - 1
  if hz < 10 {
    10
  } else if hz > max_hz {
    max_hz
  } else {
    hz
  }
}
