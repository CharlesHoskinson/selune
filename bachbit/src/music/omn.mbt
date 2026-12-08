///|
/// Typed error for OMN phrasing, contour quantization, and circular ring operations.
#derive(Debug, Eq)
pub(all) suberror OmnError {
  EmptyLengths
  NonPositiveLength(index~ : Int, length~ : Double)
  InvalidVelocity(value~ : Double)
  EmptyPitches
  EmptyScale
  EmptyRing
}

///|
/// Opusmodus-style factored musical phrase separating length, pitch, velocity, and articulation.
#derive(Debug, Eq)
pub(all) struct OmnPhrase {
  lengths : Array[Double]
  pitches : Array[Int]
  velocities : Array[Double]
  articulations : Array[Articulation]
}

///|
fn validate_omn_fields(
  lengths : Array[Double],
  pitches : Array[Int],
  velocities : Array[Double],
) -> Unit raise OmnError {
  if lengths.length() == 0 {
    raise EmptyLengths
  }
  if pitches.length() == 0 {
    raise EmptyPitches
  }
  for i in 0..<lengths.length() {
    let l = lengths[i]
    if l.is_nan() || l.is_inf() || l <= 0.0 {
      raise NonPositiveLength(index=i, length=l)
    }
  }
  for v in velocities {
    if v.is_nan() || v.is_inf() || v < 0.0 || v > 1.0 {
      raise InvalidVelocity(value=v)
    }
  }
}

///|
/// Validates and constructs an `OmnPhrase`. Rejects empty or non-positive lengths.
pub fn OmnPhrase::new(
  lengths : Array[Double],
  pitches : Array[Int],
  velocities? : Array[Double] = [0.75],
  articulations? : Array[Articulation] = [Normal],
) -> OmnPhrase raise OmnError {
  let vels = if velocities.length() == 0 { [0.75] } else { velocities.copy() }
  let arts = if articulations.length() == 0 {
    [Normal]
  } else {
    articulations.copy()
  }
  validate_omn_fields(lengths, pitches, vels)
  {
    lengths: lengths.copy(),
    pitches: pitches.copy(),
    velocities: vels,
    articulations: arts,
  }
}

///|
/// Re-validates an existing `OmnPhrase` (guards direct struct construction).
pub fn OmnPhrase::validate(self : OmnPhrase) -> Unit raise OmnError {
  validate_omn_fields(self.lengths, self.pitches, self.velocities)
}

///|
/// Applies a linear dynamic hairpin (`start_vel -> end_vel`) across every note in `self`.
pub fn OmnPhrase::apply_hairpin(
  self : OmnPhrase,
  start_vel : Double,
  end_vel : Double,
) -> OmnPhrase raise OmnError {
  self.validate()
  if start_vel.is_nan() || start_vel.is_inf() || start_vel < 0.0 ||
    start_vel > 1.0 {
    raise InvalidVelocity(value=start_vel)
  }
  if end_vel.is_nan() || end_vel.is_inf() || end_vel < 0.0 || end_vel > 1.0 {
    raise InvalidVelocity(value=end_vel)
  }
  let n = self.lengths.length()
  let vels : Array[Double] = []
  for i in 0..<n {
    let u = if n <= 1 {
      0.0
    } else {
      i.to_double() / (n - 1).to_double()
    }
    vels.push(start_vel + (end_vel - start_vel) * u)
  }
  { ..self, velocities: vels }
}

///|
/// Assigns duration-dependent articulations (short -> Staccato, long -> Legato, mid -> Normal).
pub fn OmnPhrase::apply_length_articulation(
  self : OmnPhrase,
  short_thresh? : Double = 0.25,
  long_thresh? : Double = 0.75,
) -> OmnPhrase raise OmnError {
  self.validate()
  let arts : Array[Articulation] = []
  for l in self.lengths {
    let art = if l <= short_thresh {
      Articulation::Staccato(0.5)
    } else if l >= long_thresh {
      Articulation::Legato(1.05)
    } else {
      Articulation::Normal
    }
    arts.push(art)
  }
  { ..self, articulations: arts }
}

///|
/// Expands factored `(lengths, pitches, velocities, articulations)` into timed `ControlMap` events.
pub fn OmnPhrase::to_events(
  self : OmnPhrase,
) -> Array[TimedControlEvent] raise OmnError {
  self.validate()
  let n = self.lengths.length()
  let np = self.pitches.length()
  let nv = self.velocities.length()
  let na = self.articulations.length()
  let out : Array[TimedControlEvent] = []
  let mut cursor = 0.0
  for i in 0..<n {
    let d = self.lengths[i]
    let midi = self.pitches[i % np]
    let vel = if nv > 0 { self.velocities[i % nv] } else { 0.75 }
    let art = if na > 0 { self.articulations[i % na] } else { Normal }
    let leg = match art {
      Staccato(r) => r
      Legato(r) => r
      Slurred(r) => r
      Tenuto => 0.98
      Marcato => 0.85
      Ghost => 0.45
      Normal => 0.9
    }
    let is_slur = match art {
      Slurred(_) | Legato(_) => leg >= 1.0
      _ => false
    }
    let controls = ControlMap::note(midi)
      .with_velocity(vel)
      .with_legato(leg)
      .with_articulation(art)
    out.push({
      onset: cursor,
      dur: d,
      sustain: d * leg,
      portamento: is_slur,
      rearticulate: !is_slur,
      controls,
    })
    cursor = cursor + d
  }
  out
}

///|
/// Quantizes a continuous contour vector onto a sorted pitch-class scale across `span_octaves`.
pub fn vector_to_scale_pitches(
  vec : Array[Double],
  scale_pcs : Array[Int],
  base_oct? : Int = 4,
  span_octaves? : Int = 2,
) -> Array[Int] raise OmnError {
  if scale_pcs.length() == 0 {
    raise EmptyScale
  }
  if vec.length() == 0 {
    return []
  }
  let pcs : Array[Int] = []
  for pc in scale_pcs {
    pcs.push(mod12(pc))
  }
  pcs.sort()
  // Deduplicate sorted pitch classes.
  let uniq : Array[Int] = []
  for pc in pcs {
    if uniq.length() == 0 || uniq[uniq.length() - 1] != pc {
      uniq.push(pc)
    }
  }
  let octs = if span_octaves < 1 { 1 } else { span_octaves }
  let palette : Array[Int] = []
  for o in 0..<octs {
    for pc in uniq {
      palette.push((base_oct + o) * 12 + pc)
    }
  }
  let mut min_v = vec[0]
  let mut max_v = vec[0]
  for x in vec {
    if !x.is_nan() {
      if x < min_v {
        min_v = x
      }
      if x > max_v {
        max_v = x
      }
    }
  }
  let span = max_v - min_v
  let max_idx = palette.length() - 1
  let out : Array[Int] = []
  for x in vec {
    let norm = if x.is_nan() || span <= 1.0e-12 {
      0.5
    } else {
      clamp_unit((x - min_v) / span)
    }
    let idx = (norm * max_idx.to_double() + 0.5).floor().to_int()
    let clamped_idx = if idx < 0 {
      0
    } else if idx > max_idx {
      max_idx
    } else {
      idx
    }
    out.push(palette[clamped_idx])
  }
  out
}

///|
/// Immutable circular ring (`Ring[A]`) supporting wrap-around indexing and Sonic Pi transforms.
#derive(Debug, Eq)
pub struct Ring[A] {
  priv items : Array[A]
}

///|
/// Constructs a `Ring[A]` from a snapshot copy of `items`.
pub fn[A] Ring::of(items : Array[A]) -> Ring[A] {
  { items: items.copy() }
}

///|
/// Returns the number of elements in `self`.
pub fn[A] Ring::length(self : Ring[A]) -> Int {
  self.items.length()
}

///|
/// Returns `true` when the ring contains zero elements.
pub fn[A] Ring::is_empty(self : Ring[A]) -> Bool {
  self.items.length() == 0
}

///|
/// Returns a fresh copy of the underlying elements.
pub fn[A] Ring::to_array(self : Ring[A]) -> Array[A] {
  self.items.copy()
}

///|
/// Circular Euclidean indexing (handles negative and out-of-bounds indices cleanly).
pub fn[A] Ring::at(self : Ring[A], index : Int) -> A? {
  let n = self.items.length()
  if n == 0 {
    None
  } else {
    let (_, idx) = div_mod_floor(index, n)
    Some(self.items[idx])
  }
}

///|
/// Palindromic bounce without repeating endpoints (`[a, b, c, d] -> [a, b, c, d, c, b]`).
pub fn[A] Ring::reflect(self : Ring[A]) -> Ring[A] {
  let n = self.items.length()
  if n <= 2 {
    return Ring::of(self.items)
  }
  let out = self.items.copy()
  let mut i = n - 2
  while i >= 1 {
    out.push(self.items[i])
    i = i - 1
  }
  { items: out }
}

///|
/// Full mirror palindrome including endpoints (`[a, b, c] -> [a, b, c, c, b, a]`).
pub fn[A] Ring::mirror(self : Ring[A]) -> Ring[A] {
  let n = self.items.length()
  if n == 0 {
    return Ring::of([])
  }
  let out = self.items.copy()
  let mut i = n - 1
  while i >= 0 {
    out.push(self.items[i])
    i = i - 1
  }
  { items: out }
}

///|
/// Run-length constructor (`Ring::knit([(a, 3), (b, 2)]) -> [a, a, a, b, b]`).
pub fn[A] Ring::knit(pairs : Array[(A, Int)]) -> Ring[A] {
  let out : Array[A] = []
  for pair in pairs {
    let (v, count) = pair
    if count > 0 {
      for _ in 0..<count {
        out.push(v)
      }
    }
  }
  { items: out }
}

///|
/// Euclidean rhythm boolean ring (`spread(pulses, steps, rot?)`) backed by `@time.euclid_bit`.
pub fn ring_spread(pulses : Int, steps : Int, rot? : Int = 0) -> Ring[Bool] {
  if steps <= 0 {
    return Ring::of([])
  }
  let out : Array[Bool] = []
  for i in 0..<steps {
    out.push(@time.euclid_bit(pulses, steps, i, rot))
  }
  { items: out }
}
