///|
#derive(Debug, Eq)
pub(all) struct EvalCtx {
  seed : UInt64
  frozen : Bool
  frozen_value : Double
}

///|
#derive(Debug, Eq)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
#derive(Debug, Eq)
pub(all) struct TensionScore {
  cloud_diameter : Double
  cloud_momentum : Double
  tensile_strain : Double
  total : Double
}

///|
#derive(Debug, Eq)
pub(all) struct MarkovModel {
  num_states : Int32
  transitions : FixedArray[Double]
  initial : FixedArray[Double]
}

///|
#derive(Debug, Eq)
pub(all) struct MarkovConstraints {
  length : Int32
  unary_allowed : Array[Array[Bool]]
  terminal_allowed : Array[Bool]
  state_tensions : Array[Double]?
  target_tension_curve : Array[Double]?
  tension_weight : Double
}

///|
pub suberror GenError {
  Infeasible(String)
  InvalidModel(String)
}

///|
pub fn EvalCtx::new(
  seed : UInt64,
  frozen~ : Bool = false,
  frozen_value~ : Double = 0.999,
) -> EvalCtx {
  { seed, frozen, frozen_value, }
}

///|
pub fn gcd_i64(a : Int64, b : Int64) -> Int64 {
  let mut x = if a < 0L { -a } else { a }
  let mut y = if b < 0L { -b } else { b }
  while y != 0L {
    let t = x % y
    x = y
    y = t
  }
  if x == 0L {
    1L
  } else {
    x
  }
}

///|
/// Stafford Variant 13 SplitMix64 mixing step (deterministic across all targets).
pub fn splitmix64(x : UInt64) -> UInt64 {
  let mut z = x + 0x9e3779b97f4a7c15UL
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
pub fn hash_rational_u64(
  seed : UInt64,
  num : Int64,
  den : Int64,
  draw~ : UInt64 = 0UL,
) -> UInt64 {
  let (c_num, c_den) = if den == 0L {
    (0L, 1L)
  } else {
    let n1 = if den < 0L { -num } else { num }
    let d1 = if den < 0L { -den } else { den }
    let g = gcd_i64(n1, d1)
    (n1 / g, d1 / g)
  }
  let mut h = splitmix64(seed ^ 0x243f6a8885a308d3UL)
  h = splitmix64(h ^ c_num.reinterpret_as_uint64())
  h = splitmix64(h ^ c_den.reinterpret_as_uint64())
  splitmix64(h ^ draw)
}

///|
/// Stateless canonical rational-time PRNG in [0.0, 1.0) with 53-bit IEEE-754 resolution.
/// Equivalent fractions (e.g. 1/2, 2/4, -3/-6) hash identically across native and js.
pub fn hash_rational(seed : UInt64, num : Int64, den : Int64) -> Double {
  let h = hash_rational_u64(seed, num, den, draw=0UL)
  (h >> 11).to_double() / 9007199254740992.0
}

///|
pub fn EvalCtx::rand_at(
  self : EvalCtx,
  num : Int64,
  den : Int64,
  draw~ : UInt64 = 0UL,
) -> Double {
  if self.frozen {
    self.frozen_value
  } else {
    let h = hash_rational_u64(self.seed, num, den, draw~)
    (h >> 11).to_double() / 9007199254740992.0
  }
}

///|
/// Unbiased stateless Fisher-Yates permutation for integer cycle using rejection sampling.
pub fn EvalCtx::permutation(
  self : EvalCtx,
  cycle : Int64,
  n : Int32,
) -> Array[Int32] {
  if n <= 0 {
    return []
  }
  let out : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    out.push(i)
  }
  if self.frozen {
    return out
  }
  let mut draw_ctr : UInt64 = 0UL
  let u32_space : UInt64 = 4294967296UL
  for i = n - 1; i > 0; i = i - 1 {
    let m = (i + 1).to_uint64()
    let limit = u32_space - u32_space % m
    let mut h32 = hash_rational_u64(self.seed, cycle, 1L, draw=draw_ctr) &
      0xffffffffUL
    draw_ctr = draw_ctr + 1UL
    while h32 >= limit {
      h32 = hash_rational_u64(self.seed, cycle, 1L, draw=draw_ctr) &
        0xffffffffUL
      draw_ctr = draw_ctr + 1UL
    }
    let j = (h32 % m).to_int()
    let tmp = out[i]
    out[i] = out[j]
    out[j] = tmp
  }
  out
}

// -----------------------------------------------------------------------------
// Elaine Chew's 3D Spiral Array & Herremans-Chew Tonal Tension Scorer
// -----------------------------------------------------------------------------

///|
pub const SPIRAL_R : Double = 1.0

///|
pub const SPIRAL_H : Double = 0.3651483716701107 // sqrt(2 / 15)

///|
fn vec3_add(a : Vec3, b : Vec3) -> Vec3 {
  { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z, }
}

///|
fn vec3_scale(a : Vec3, s : Double) -> Vec3 {
  { x: a.x * s, y: a.y * s, z: a.z * s, }
}

///|
pub fn vec3_dist(a : Vec3, b : Vec3) -> Double {
  let dx = a.x - b.x
  let dy = a.y - b.y
  let dz = a.z - b.z
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
/// Pitch-class helix P(k) = [r * sin(k*pi/2), r * cos(k*pi/2), k * h].
pub fn spiral_pitch_point(fifths_k : Int32) -> Vec3 {
  let angle = fifths_k.to_double() * @math.PI / 2.0
  {
    x: SPIRAL_R * @math.sin(angle),
    y: SPIRAL_R * @math.cos(angle),
    z: fifths_k.to_double() * SPIRAL_H,
  }
}

///|
/// Major chord helix CM(k) = w1*P(k) + w2*P(k+1) + w3*P(k+4).
pub fn spiral_chord_major(root_k : Int32) -> Vec3 {
  let p0 = vec3_scale(spiral_pitch_point(root_k), 0.536)
  let p5 = vec3_scale(spiral_pitch_point(root_k + 1), 0.274)
  let p3 = vec3_scale(spiral_pitch_point(root_k + 4), 0.190)
  vec3_add(vec3_add(p0, p5), p3)
}

///|
/// Minor chord helix Cm(k) = u1*P(k) + u2*P(k+1) + u3*P(k-3).
pub fn spiral_chord_minor(root_k : Int32) -> Vec3 {
  let p0 = vec3_scale(spiral_pitch_point(root_k), 0.536)
  let p5 = vec3_scale(spiral_pitch_point(root_k + 1), 0.274)
  let p3 = vec3_scale(spiral_pitch_point(root_k - 3), 0.190)
  vec3_add(vec3_add(p0, p5), p3)
}

///|
/// Major key helix TM(k) = w1*CM(k) + w2*CM(k+1) + w3*CM(k-1).
pub fn spiral_key_major(tonic_k : Int32) -> Vec3 {
  let c1 = vec3_scale(spiral_chord_major(tonic_k), 0.536)
  let c5 = vec3_scale(spiral_chord_major(tonic_k + 1), 0.274)
  let c4 = vec3_scale(spiral_chord_major(tonic_k - 1), 0.190)
  vec3_add(vec3_add(c1, c5), c4)
}

///|
/// Minor key helix Tm(k).
pub fn spiral_key_minor(tonic_k : Int32) -> Vec3 {
  let c1 = vec3_scale(spiral_chord_minor(tonic_k), 0.536)
  let dom = vec3_add(
    vec3_scale(spiral_chord_major(tonic_k + 1), 0.75),
    vec3_scale(spiral_chord_minor(tonic_k + 1), 0.25),
  )
  let sub = vec3_add(
    vec3_scale(spiral_chord_minor(tonic_k - 1), 0.75),
    vec3_scale(spiral_chord_major(tonic_k - 1), 0.25),
  )
  vec3_add(vec3_add(c1, vec3_scale(dom, 0.274)), vec3_scale(sub, 0.190))
}

///|
pub fn spiral_center_of_effect(fifths_ks : Array[Int32]) -> Vec3 {
  if fifths_ks.length() == 0 {
    return { x: 0.0, y: 0.0, z: 0.0, }
  }
  let mut sx = 0.0
  let mut sy = 0.0
  let mut sz = 0.0
  for k in fifths_ks {
    let p = spiral_pitch_point(k)
    sx = sx + p.x
    sy = sy + p.y
    sz = sz + p.z
  }
  let inv = 1.0 / fifths_ks.length().to_double()
  { x: sx * inv, y: sy * inv, z: sz * inv, }
}

///|
/// Computes Herremans-Chew 3-metric tonal tension on the Spiral Array:
/// Cloud Diameter, Cloud Momentum, and Tensile Strain.
pub fn score_spiral_tension(
  slice_ks : Array[Int32],
  prev_ce : Vec3?,
  key_ce : Vec3,
) -> TensionScore {
  let pts : Array[Vec3] = []
  for k in slice_ks {
    pts.push(spiral_pitch_point(k))
  }
  let mut diameter = 0.0
  for i = 0; i < pts.length(); i = i + 1 {
    for j = i + 1; j < pts.length(); j = j + 1 {
      let d = vec3_dist(pts[i], pts[j])
      if d > diameter {
        diameter = d
      }
    }
  }
  let ce = spiral_center_of_effect(slice_ks)
  let momentum = match prev_ce {
    Some(prev) => vec3_dist(ce, prev)
    None => 0.0
  }
  let strain = vec3_dist(ce, key_ce)
  {
    cloud_diameter: diameter,
    cloud_momentum: momentum,
    tensile_strain: strain,
    total: diameter + momentum + strain,
  }
}

///|
pub fn score_progression_tension(
  slices : Array[Array[Int32]],
  key_tonic_k : Int32,
  is_minor_key~ : Bool = false,
) -> Array[TensionScore] {
  let key_ce = if is_minor_key {
    spiral_key_minor(key_tonic_k)
  } else {
    spiral_key_major(key_tonic_k)
  }
  let out : Array[TensionScore] = []
  let mut prev_ce : Vec3? = None
  for sl in slices {
    let score = score_spiral_tension(sl, prev_ce, key_ce)
    out.push(score)
    prev_ce = Some(spiral_center_of_effect(sl))
  }
  out
}

// -----------------------------------------------------------------------------
// Bounded-State Exact Constrained Markov Generator (Pachet & Roy 2026 DP)
// -----------------------------------------------------------------------------

///|
fn step_emission_weight(
  constraints : MarkovConstraints,
  t : Int32,
  s : Int32,
) -> Double {
  if t < constraints.unary_allowed.length() {
    let row = constraints.unary_allowed[t]
    if s < row.length() && !row[s] {
      return 0.0
    }
  }
  if t == constraints.length - 1 && s < constraints.terminal_allowed.length() {
    if !constraints.terminal_allowed[s] {
      return 0.0
    }
  }
  match (constraints.state_tensions, constraints.target_tension_curve) {
    (Some(st), Some(tc)) =>
      if s < st.length() && t < tc.length() && constraints.tension_weight > 0.0 {
        let diff = (st[s] - tc[t]).abs()
        @math.pow(2.0, -constraints.tension_weight * diff)
      } else {
        1.0
      }
    _ => 1.0
  }
}

///|
fn validate_markov_inputs(
  model : MarkovModel,
  constraints : MarkovConstraints,
) -> Unit raise GenError {
  let n = model.num_states
  if n <= 0 {
    raise GenError::InvalidModel("num_states must be positive")
  }
  if model.transitions.length() != n * n {
    raise GenError::InvalidModel("transitions length must equal num_states^2")
  }
  if model.initial.length() != n {
    raise GenError::InvalidModel("initial length must equal num_states")
  }
  if constraints.length <= 0 {
    raise GenError::InvalidModel("constraint sequence length must be positive")
  }
  for x in model.transitions {
    if x.is_nan() || x.is_inf() || x < 0.0 {
      raise GenError::InvalidModel(
        "transition weights must be finite and non-negative",
      )
    }
  }
  for x in model.initial {
    if x.is_nan() || x.is_inf() || x < 0.0 {
      raise GenError::InvalidModel(
        "initial weights must be finite and non-negative",
      )
    }
  }
}

///|
/// Exact bounded-state backward-partition conditional sampling over a finite-state Markov chain.
/// Guarantees every emitted sequence satisfies all unary & terminal constraints with zero bias,
/// or raises GenError::Infeasible when no valid completion exists.
pub fn generate_constrained(
  model : MarkovModel,
  constraints : MarkovConstraints,
  ctx : EvalCtx,
) -> Array[Int32] raise GenError {
  validate_markov_inputs(model, constraints)
  let n = model.num_states
  let t_len = constraints.length
  // Backward partition table beta[t * n + s]
  let beta = FixedArray::make(t_len * n, 0.0)
  for s = 0; s < n; s = s + 1 {
    beta[(t_len - 1) * n + s] = step_emission_weight(constraints, t_len - 1, s)
  }
  for t = t_len - 2; t >= 0; t = t - 1 {
    for s = 0; s < n; s = s + 1 {
      let em = step_emission_weight(constraints, t, s)
      if em == 0.0 {
        beta[t * n + s] = 0.0
      } else {
        let mut sum = 0.0
        for nxt = 0; nxt < n; nxt = nxt + 1 {
          sum = sum + model.transitions[s * n + nxt] * beta[(t + 1) * n + nxt]
        }
        beta[t * n + s] = em * sum
      }
    }
  }
  let mut z0 = 0.0
  for s = 0; s < n; s = s + 1 {
    z0 = z0 + model.initial[s] * beta[s]
  }
  if z0 <= 0.0 {
    raise GenError::Infeasible(
      "no valid Markov path satisfies unary and terminal constraints",
    )
  }
  // Forward exact conditional sampling using stateless rational draws
  let seq : Array[Int32] = []
  let r0 = ctx.rand_at(0L, t_len.to_int64(), draw=0UL) * z0
  let mut acc = 0.0
  let mut cur_state : Int32 = 0
  for s = 0; s < n; s = s + 1 {
    let w = model.initial[s] * beta[s]
    if w > 0.0 {
      cur_state = s
      acc = acc + w
      if r0 < acc {
        break
      }
    }
  }
  seq.push(cur_state)
  for t = 1; t < t_len; t = t + 1 {
    let mut zt = 0.0
    for s = 0; s < n; s = s + 1 {
      zt = zt + model.transitions[cur_state * n + s] * beta[t * n + s]
    }
    if zt <= 0.0 {
      raise GenError::Infeasible("unreachable constrained transition")
    }
    let rt = ctx.rand_at(t.to_int64(), t_len.to_int64(), draw=0UL) * zt
    let mut a = 0.0
    let mut chosen : Int32 = 0
    for s = 0; s < n; s = s + 1 {
      let w = model.transitions[cur_state * n + s] * beta[t * n + s]
      if w > 0.0 {
        chosen = s
        a = a + w
        if rt < a {
          break
        }
      }
    }
    cur_state = chosen
    seq.push(cur_state)
  }
  seq
}
