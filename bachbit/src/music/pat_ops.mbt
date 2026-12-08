///|
/// Typed error for continuous signal range mapping and pattern combinator validation.
#derive(Debug, Eq)
pub(all) suberror MusicError {
  InvalidRangeBounds(lo~ : Double, hi~ : Double, message~ : String)
  InvalidParameter(message~ : String)
}

///|
/// Per-event expressive parameter map (Tidal/Strudel ControlMap model).
/// Optional fields allow sparse right-biased overrides without mutating track scalars.
#derive(Debug, Eq)
pub(all) struct ControlMap {
  note : Int?
  sound : String?
  velocity : Double?
  gain : Double?
  pan : Double?
  lpf : Double?
  hpf : Double?
  resonance : Double?
  fm : Double?
  fmh : Double?
  legato : Double?
  room : Double?
  delay : Double?
  delayfb : Double?
  orbit : Int?
  cut : Int?
  articulation : Articulation?
}

///|
/// Constructs an empty `ControlMap` with all fields unset.
pub fn ControlMap::empty() -> ControlMap {
  {
    note: None,
    sound: None,
    velocity: None,
    gain: None,
    pan: None,
    lpf: None,
    hpf: None,
    resonance: None,
    fm: None,
    fmh: None,
    legato: None,
    room: None,
    delay: None,
    delayfb: None,
    orbit: None,
    cut: None,
    articulation: None,
  }
}

///|
/// Constructs a `ControlMap` carrying a MIDI note number.
pub fn ControlMap::note(midi : Int) -> ControlMap {
  { ..ControlMap::empty(), note: Some(midi) }
}

///|
/// Constructs a `ControlMap` carrying a synth/sample sound name.
pub fn ControlMap::sound(name : String) -> ControlMap {
  { ..ControlMap::empty(), sound: Some(name) }
}

///|
fn[A] override_opt(base : A?, patch : A?) -> A? {
  match patch {
    Some(_) => patch
    None => base
  }
}

///|
/// Merges two `ControlMap`s with right-biased field overrides.
pub fn ControlMap::merge(self : ControlMap, other : ControlMap) -> ControlMap {
  {
    note: override_opt(self.note, other.note),
    sound: override_opt(self.sound, other.sound),
    velocity: override_opt(self.velocity, other.velocity),
    gain: override_opt(self.gain, other.gain),
    pan: override_opt(self.pan, other.pan),
    lpf: override_opt(self.lpf, other.lpf),
    hpf: override_opt(self.hpf, other.hpf),
    resonance: override_opt(self.resonance, other.resonance),
    fm: override_opt(self.fm, other.fm),
    fmh: override_opt(self.fmh, other.fmh),
    legato: override_opt(self.legato, other.legato),
    room: override_opt(self.room, other.room),
    delay: override_opt(self.delay, other.delay),
    delayfb: override_opt(self.delayfb, other.delayfb),
    orbit: override_opt(self.orbit, other.orbit),
    cut: override_opt(self.cut, other.cut),
    articulation: override_opt(self.articulation, other.articulation),
  }
}

///|
pub fn ControlMap::with_note(self : ControlMap, midi : Int) -> ControlMap {
  { ..self, note: Some(midi) }
}

///|
pub fn ControlMap::with_sound(self : ControlMap, name : String) -> ControlMap {
  { ..self, sound: Some(name) }
}

///|
pub fn ControlMap::with_velocity(self : ControlMap, v : Double) -> ControlMap {
  { ..self, velocity: Some(v) }
}

///|
pub fn ControlMap::with_gain(self : ControlMap, g : Double) -> ControlMap {
  { ..self, gain: Some(g) }
}

///|
pub fn ControlMap::with_pan(self : ControlMap, p : Double) -> ControlMap {
  { ..self, pan: Some(p) }
}

///|
pub fn ControlMap::with_lpf(self : ControlMap, hz : Double) -> ControlMap {
  { ..self, lpf: Some(hz) }
}

///|
pub fn ControlMap::with_hpf(self : ControlMap, hz : Double) -> ControlMap {
  { ..self, hpf: Some(hz) }
}

///|
pub fn ControlMap::with_resonance(self : ControlMap, q : Double) -> ControlMap {
  { ..self, resonance: Some(q) }
}

///|
pub fn ControlMap::with_fm(self : ControlMap, idx : Double) -> ControlMap {
  { ..self, fm: Some(idx) }
}

///|
pub fn ControlMap::with_fmh(self : ControlMap, ratio : Double) -> ControlMap {
  { ..self, fmh: Some(ratio) }
}

///|
pub fn ControlMap::with_legato(self : ControlMap, leg : Double) -> ControlMap {
  { ..self, legato: Some(leg) }
}

///|
pub fn ControlMap::with_room(self : ControlMap, mix : Double) -> ControlMap {
  { ..self, room: Some(mix) }
}

///|
pub fn ControlMap::with_delay(self : ControlMap, mix : Double) -> ControlMap {
  { ..self, delay: Some(mix) }
}

///|
pub fn ControlMap::with_delayfb(self : ControlMap, fb : Double) -> ControlMap {
  { ..self, delayfb: Some(fb) }
}

///|
pub fn ControlMap::with_orbit(self : ControlMap, orb : Int) -> ControlMap {
  { ..self, orbit: Some(orb) }
}

///|
pub fn ControlMap::with_cut(self : ControlMap, group : Int) -> ControlMap {
  { ..self, cut: Some(group) }
}

///|
pub fn ControlMap::with_articulation(
  self : ControlMap,
  art : Articulation,
) -> ControlMap {
  { ..self, articulation: Some(art) }
}

///|
/// Builds a discrete sequence of MIDI note `ControlMap` events over one cycle.
pub fn pat_note(notes : Array[Int]) -> @time.Pat[ControlMap] {
  @time.Pat::seq(notes.map(n => @time.Pat::pure(ControlMap::note(n))))
}

///|
/// Structure-preserving left-aligned combine (`WholePolicy::KeepLeft`) merging `ControlMap`s.
pub fn combine_controls(
  left : @time.Pat[ControlMap],
  right : @time.Pat[ControlMap],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, left, right, (a, b) => {
    a.merge(b)
  })
}

///|
/// Attaches a per-event `lpf` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_lpf(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, hz) => {
    c.with_lpf(hz)
  })
}

///|
/// Attaches a per-event `hpf` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_hpf(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, hz) => {
    c.with_hpf(hz)
  })
}

///|
/// Attaches a per-event `resonance` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_resonance(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, q) => {
    c.with_resonance(q)
  })
}

///|
/// Attaches a per-event `pan` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_pan(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, p) => {
    c.with_pan(p)
  })
}

///|
/// Attaches a per-event `gain` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_gain(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, g) => {
    c.with_gain(g)
  })
}

///|
/// Attaches a per-event `velocity` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_velocity(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, v) => {
    c.with_velocity(v)
  })
}

///|
/// Attaches a per-event `legato` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_legato(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, leg) => {
    c.with_legato(leg)
  })
}

///|
/// Attaches a per-event `room` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_room(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, r) => {
    c.with_room(r)
  })
}

///|
/// Attaches a per-event `delay` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_delay(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, d) => {
    c.with_delay(d)
  })
}

///|
/// Attaches a per-event `fm` pattern/signal while preserving `pat`'s discrete structure.
pub fn set_fm(
  pat : @time.Pat[ControlMap],
  sig : @time.Pat[Double],
) -> @time.Pat[ControlMap] {
  @time.combine_with(@time.WholePolicy::KeepLeft, pat, sig, (c, idx) => {
    c.with_fm(idx)
  })
}

///|
fn clamp_unit(v : Double) -> Double {
  if v.is_nan() {
    0.0
  } else if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn clamp_range(v : Double, lo : Double, hi : Double) -> Double {
  if v.is_nan() {
    lo
  } else if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn fade_quintic(t : Double) -> Double {
  t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
}

///|
fn mix_u64(x : UInt64) -> UInt64 {
  let mut z = x + 0x9e3779b97f4a7c15UL
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
fn hash_1d_unit(ix : Int64, seed : UInt64) -> Double {
  let h = mix_u64(seed ^ ix.reinterpret_as_uint64())
  (h >> 11).to_double() / 9007199254740992.0
}

///|
fn grad_dot_2d(
  ix : Int64,
  iy : Int64,
  dx : Double,
  dy : Double,
  seed : UInt64,
) -> Double {
  let h1 = mix_u64(seed ^ ix.reinterpret_as_uint64())
  let h2 = mix_u64(h1 ^ (iy.reinterpret_as_uint64() * 0x517cc1b727220a95UL))
  let dir = (h2 & 7UL).to_int()
  let inv_s2 = 0.7071067811865476
  match dir {
    0 => dx
    1 => inv_s2 * (dx + dy)
    2 => dy
    3 => inv_s2 * (-dx + dy)
    4 => -dx
    5 => inv_s2 * (-dx - dy)
    6 => -dy
    _ => inv_s2 * (dx - dy)
  }
}

///|
fn perlin_2d_unit(x : Double, y : Double, seed : UInt64) -> Double {
  let x0_f = x.floor()
  let y0_f = y.floor()
  let x0 = x0_f.to_int64()
  let y0 = y0_f.to_int64()
  let fx = x - x0_f
  let fy = y - y0_f
  let u = fade_quintic(fx)
  let v = fade_quintic(fy)
  let n00 = grad_dot_2d(x0, y0, fx, fy, seed)
  let n10 = grad_dot_2d(x0 + 1L, y0, fx - 1.0, fy, seed)
  let n01 = grad_dot_2d(x0, y0 + 1L, fx, fy - 1.0, seed)
  let n11 = grad_dot_2d(x0 + 1L, y0 + 1L, fx - 1.0, fy - 1.0, seed)
  let nx0 = n00 + u * (n10 - n00)
  let nx1 = n01 + u * (n11 - n01)
  let raw = nx0 + v * (nx1 - nx0)
  clamp_unit(0.5 + 0.5 * (raw / 0.7071067811865476))
}

///|
/// Builds a continuous signal pattern (`Hap.whole = None`) evaluated at rational onset time.
pub fn[A] signal(f : (@time.Rat) -> A) -> @time.Pat[A] {
  @time.Custom(span => {
    if !span.is_valid() {
      []
    } else {
      [@time.Hap::new(None, span, f(span.begin))]
    }
  })
}

///|
/// Continuous sine LFO in `[0.0, 1.0]` with 1-cycle period (`0.5` at integer cycles).
pub fn sig_sine() -> @time.Pat[Double] {
  signal(t => {
    let u = t.cycle_pos().to_double()
    0.5 * (1.0 + @math.sin(2.0 * @math.PI * u))
  })
}

///|
/// Continuous cosine LFO in `[0.0, 1.0]` with 1-cycle period (`1.0` at integer cycles).
pub fn sig_cosine() -> @time.Pat[Double] {
  signal(t => {
    let u = t.cycle_pos().to_double()
    0.5 * (1.0 + @math.cos(2.0 * @math.PI * u))
  })
}

///|
/// Continuous triangle wave in `[0.0, 1.0]` with 1-cycle period.
pub fn sig_tri() -> @time.Pat[Double] {
  signal(t => {
    let u = t.cycle_pos().to_double()
    if u < 0.5 {
      2.0 * u
    } else {
      2.0 * (1.0 - u)
    }
  })
}

///|
/// Continuous sawtooth ramp in `[0.0, 1.0)` with 1-cycle period.
pub fn sig_saw() -> @time.Pat[Double] {
  signal(t => t.cycle_pos().to_double())
}

///|
/// Continuous deterministic uniform hash signal in `[0.0, 1.0)` keyed by exact rational time.
pub fn sig_rand(seed? : UInt64 = 0x517cc1b727220a95UL) -> @time.Pat[Double] {
  signal(t => @time.hash_time_unit(t, seed))
}

///|
/// Continuous 1D smoothstep-interpolated deterministic Perlin value signal in `[0.0, 1.0]`.
pub fn sig_perlin(seed? : UInt64 = 0x9e3779b97f4a7c15UL) -> @time.Pat[Double] {
  signal(t => {
    let tf = t.to_double()
    let i0_f = tf.floor()
    let i0 = i0_f.to_int64()
    let frac = tf - i0_f
    let w = fade_quintic(frac)
    let a = hash_1d_unit(i0, seed)
    let b = hash_1d_unit(i0 + 1L, seed)
    clamp_unit(a + w * (b - a))
  })
}

///|
/// Circular 2D gradient Perlin signal over a closed loop of `radius` per cycle.
/// Produces strictly zero jump discontinuity across integer cycle wrap boundaries.
pub fn sig_perlin2_loop(
  radius : Double,
  seed? : UInt64 = 0x243f6a8885a308d3UL,
) -> @time.Pat[Double] {
  let r = if radius.is_nan() || radius.is_inf() {
    1.0
  } else if radius < 0.0 {
    -radius
  } else {
    radius
  }
  signal(t => {
    let u = t.cycle_pos().to_double()
    let angle = 2.0 * @math.PI * u
    let x = 3.17 + r * @math.cos(angle)
    let y = 7.41 + r * @math.sin(angle)
    perlin_2d_unit(x, y, seed)
  })
}

///|
/// Linearly maps a `[0.0, 1.0]` signal into `[lo, hi]`.
pub fn range(
  pat : @time.Pat[Double],
  lo : Double,
  hi : Double,
) -> @time.Pat[Double] {
  pat.fmap(v => lo + v * (hi - lo))
}

///|
/// Logarithmically maps a `[0.0, 1.0]` signal into `[lo, hi]`.
/// Rejects invalid bounds (`lo <= 0.0`, `hi < lo`, or non-finite) with `MusicError::InvalidRangeBounds`.
pub fn rangex(
  pat : @time.Pat[Double],
  lo : Double,
  hi : Double,
) -> @time.Pat[Double] raise MusicError {
  if lo.is_nan() || hi.is_nan() || lo.is_inf() || hi.is_inf() || lo <= 0.0 ||
    hi < lo {
    raise InvalidRangeBounds(
      lo~,
      hi~,
      message="rangex requires finite bounds with 0.0 < lo <= hi",
    )
  }
  let ratio = hi / lo
  pat.fmap(v => {
    let c = clamp_unit(v)
    lo * @math.pow(ratio, c)
  })
}

///|
/// Discretizes a continuous signal (or pattern) into `n` equal events per cycle.
pub fn[A] segment(n : Int, pat : @time.Pat[A]) -> @time.Pat[A] {
  if n <= 0 {
    @time.Pat::silence()
  } else {
    let grid = @time.Pat::pure(()).fast(@time.Rat::from_int(n))
    @time.combine_with(@time.WholePolicy::KeepLeft, grid, pat, (_, v) => v)
  }
}

///|
/// Applies `f` on cycles where `cycle mod n == 0` (higher-order `every_fn`).
pub fn[A] every_fn(
  n : Int,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  pat.every(n, f)
}

///|
/// Alias for `every_fn`.
pub fn[A] every(
  n : Int,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  pat.every(n, f)
}

///|
/// Applies `f` on integer cycles where `pred(cycle)` holds.
pub fn[A] when(
  pred : (Int64) -> Bool,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  let transformed = f(pat)
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let out : Array[@time.Hap[A]] = []
    for sub in span.split_cycles() {
      let c = sub.begin.floor_bigint().to_int64()
      let active = if pred(c) { transformed } else { pat }
      for h in active.query(sub) {
        out.push(h)
      }
    }
    out
  })
}

///|
/// Applies `f` whenever Euclidean `(cycle mod modulus) >= threshold`.
pub fn[A] whenmod(
  modulus : Int,
  threshold : Int,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if modulus <= 0 {
    return pat
  }
  let m = modulus.to_int64()
  let thr = threshold.to_int64()
  when(
    c => {
      let mut r = c % m
      if r < 0L {
        r = r + m
      }
      r >= thr
    },
    f,
    pat,
  )
}

///|
/// Deterministically applies `f` on whole cycles with probability `prob`.
pub fn[A] some_cycles_by(
  prob : Double,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
  seed? : UInt64 = 0x6a09e667f3bcc908UL,
) -> @time.Pat[A] {
  if prob <= 0.0 {
    pat
  } else if prob >= 1.0 {
    f(pat)
  } else {
    when(
      c => @time.hash_time_unit(@time.Rat::from_int64(c), seed) < prob,
      f,
      pat,
    )
  }
}

///|
/// Deterministically applies `f` per-event with probability `prob` (split-span invariant).
pub fn[A] sometimes_by(
  prob : Double,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
  seed? : UInt64 = 0xbb67ae8584caa73bUL,
) -> @time.Pat[A] {
  if prob <= 0.0 {
    return pat
  }
  if prob >= 1.0 {
    return f(pat)
  }
  let transformed = f(pat)
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let out : Array[@time.Hap[A]] = []
    for h in pat.query(span) {
      if @time.hash_time_unit(h.whole_or_part().begin, seed) >= prob {
        out.push(h)
      }
    }
    for h in transformed.query(span) {
      if @time.hash_time_unit(h.whole_or_part().begin, seed) < prob {
        out.push(h)
      }
    }
    out
  })
}

///|
/// Deterministically drops events with probability `prob`.
pub fn[A] degrade_by(
  prob : Double,
  pat : @time.Pat[A],
  seed? : UInt64 = 0UL,
) -> @time.Pat[A] {
  pat.degrade(prob, seed~)
}

///|
/// Stereo juxtaposition (`juxBy`): pans original left (`0.5 - 0.5*w`) and `f(pat)` right (`0.5 + 0.5*w`).
pub fn jux_by(
  width : Double,
  f : (@time.Pat[ControlMap]) -> @time.Pat[ControlMap],
  pat : @time.Pat[ControlMap],
) -> @time.Pat[ControlMap] {
  let w = clamp_range(width, 0.0, 1.0)
  let left_pan = 0.5 - 0.5 * w
  let right_pan = 0.5 + 0.5 * w
  let left = pat.map(c => c.with_pan(left_pan))
  let right = f(pat).map(c => c.with_pan(right_pan))
  @time.Pat::stack([left, right])
}

///|
/// Layers `pat` with a delayed transformed copy `f(pat).late(dt)`.
pub fn[A] off(
  dt : @time.Rat,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  @time.Pat::stack([pat, f(pat).late(dt)])
}

///|
/// Layers `pat` simultaneously with `f(pat)`.
pub fn[A] superimpose(
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  @time.Pat::stack([pat, f(pat)])
}

///|
/// Divides each cycle into `n` chunks and rotates `f` across one chunk per cycle.
pub fn[A] chunk(
  n : Int,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if n <= 0 {
    return pat
  }
  let transformed = f(pat)
  let n_rat = @time.Rat::from_int(n)
  let nb = BigInt::from_int(n)
  let zero_b = BigInt::from_int(0)
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let out : Array[@time.Hap[A]] = []
    for sub in span.split_cycles() {
      let sam = sub.begin.sam()
      let c = sub.begin.floor_bigint()
      let mut rem = c % nb
      if rem < zero_b {
        rem = rem + nb
      }
      let idx = rem.to_int()
      let seg_b = sam + rat_div_safe(@time.Rat::from_int(idx), n_rat)
      let seg_e = sam + rat_div_safe(@time.Rat::from_int(idx + 1), n_rat)
      for h in pat.query(sub) {
        let on = h.whole_or_part().begin
        if on < seg_b || on >= seg_e {
          out.push(h)
        }
      }
      for h in transformed.query(sub) {
        let on = h.whole_or_part().begin
        if on >= seg_b && on < seg_e {
          out.push(h)
        }
      }
    }
    out
  })
}

///|
/// Rotates the cycle start by `1/n` each cycle over `n` cycles.
pub fn[A] iter(n : Int, pat : @time.Pat[A]) -> @time.Pat[A] {
  if n <= 1 {
    return pat
  }
  let n_rat = @time.Rat::from_int(n)
  let nb = BigInt::from_int(n)
  let zero_b = BigInt::from_int(0)
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let out : Array[@time.Hap[A]] = []
    for sub in span.split_cycles() {
      let c = sub.begin.floor_bigint()
      let mut rem = c % nb
      if rem < zero_b {
        rem = rem + nb
      }
      let shift = rat_div_safe(@time.Rat::from_int(rem.to_int()), n_rat)
      for h in pat.early(shift).query(sub) {
        out.push(h)
      }
    }
    out
  })
}

///|
/// Alternates forward (`even` cycles) and reversed (`odd` cycles) playback.
pub fn[A] palindrome(pat : @time.Pat[A]) -> @time.Pat[A] {
  when(c => c % 2L != 0L, p => p.rev(), pat)
}

///|
/// Subdivides every discrete event into `n` equal sub-events, applying `f^k` to sub-event `k`.
pub fn[A] ply_with(
  n : Int,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if n <= 0 {
    return @time.Pat::silence()
  }
  if n == 1 {
    return pat
  }
  let layers : Array[@time.Pat[A]] = [pat]
  let mut cur = pat
  for _ in 1..<n {
    cur = f(cur)
    layers.push(cur)
  }
  let n_rat = @time.Rat::from_int(n)
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let out : Array[@time.Hap[A]] = []
    for k in 0..<n {
      let k_rat = @time.Rat::from_int(k)
      let k1_rat = @time.Rat::from_int(k + 1)
      for h in layers[k].query(span) {
        let w = h.whole_or_part()
        let step = rat_div_safe(w.duration(), n_rat)
        let sub_w = @time.Span::new(
          w.begin + step * k_rat,
          w.begin + step * k1_rat,
        )
        match h.part.intersect(sub_w) {
          Some(part) =>
            out.push(@time.Hap::new(Some(sub_w), part, h.value, locs=h.locs))
          None => ()
        }
      }
    }
    out
  })
}

///|
/// Stacks `steps` delayed copies of `pat`, applying `f^k` to echo `k` delayed by `dt * k`.
pub fn[A] stut_with(
  steps : Int,
  dt : @time.Rat,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if steps <= 0 {
    return @time.Pat::silence()
  }
  let layers : Array[@time.Pat[A]] = []
  let mut cur = pat
  for k in 0..<steps {
    layers.push(cur.late(dt * @time.Rat::from_int(k)))
    if k + 1 < steps {
      cur = f(cur)
    }
  }
  @time.Pat::stack(layers)
}

///|
/// Applies `f` inside a faster timescale (`f(pat.fast(factor)).slow(factor)`).
pub fn[A] inside(
  factor : @time.Rat,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if factor <= @time.Rat::zero() {
    @time.Pat::silence()
  } else {
    f(pat.fast(factor)).slow(factor)
  }
}

///|
/// Applies `f` outside on a slower macro timescale (`f(pat.slow(factor)).fast(factor)`).
pub fn[A] outside(
  factor : @time.Rat,
  f : (@time.Pat[A]) -> @time.Pat[A],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if factor <= @time.Rat::zero() {
    @time.Pat::silence()
  } else {
    f(pat.slow(factor)).fast(factor)
  }
}

///|
/// Exact rational piecewise-linear swing warp across `sub_divisions` pairs per cycle.
/// `amount = 1/3` produces exact 2:1 triplet swing while maintaining split-span invariance.
pub fn[A] swing_by(
  amount : @time.Rat,
  sub_divisions : Int,
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if sub_divisions <= 0 || amount.is_zero() {
    return pat
  }
  let zero = @time.Rat::zero()
  let one = @time.Rat::one()
  let two = @time.Rat::from_int(2)
  let half = @time.Rat::of_int(1, 2) catch { _ => zero }
  let min_amt = @time.Rat::of_int(-9, 10) catch { _ => zero }
  let max_amt = @time.Rat::of_int(9, 10) catch { _ => zero }
  let a = if amount < min_amt {
    min_amt
  } else if amount > max_amt {
    max_amt
  } else {
    amount
  }
  let mid = (one + a) * half
  let two_mid = two * mid
  let two_rem = two * (one - mid)
  let n_rat = @time.Rat::from_int(sub_divisions)
  let warp = (t : @time.Rat) => {
    let scaled = t * n_rat
    let cell = scaled.floor()
    let u = scaled - cell
    let v = if u <= half { two_mid * u } else { mid + two_rem * (u - half) }
    rat_div_safe(cell + v, n_rat)
  }
  let unwarp = (t : @time.Rat) => {
    let scaled = t * n_rat
    let cell = scaled.floor()
    let v = scaled - cell
    let u = if v <= mid {
      rat_div_safe(v, two_mid)
    } else {
      half + rat_div_safe(v - mid, two_rem)
    }
    rat_div_safe(cell + u, n_rat)
  }
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let q_in = @time.Span::new(unwarp(span.begin), unwarp(span.end))
    let out : Array[@time.Hap[A]] = []
    for h in pat.query(q_in) {
      let mapped = h.with_span(s => @time.Span::new(warp(s.begin), warp(s.end)))
      match mapped.part.intersect(span) {
        Some(part) =>
          out.push(
            @time.Hap::new(mapped.whole, part, mapped.value, locs=mapped.locs),
          )
        None => ()
      }
    }
    out
  })
}

///|
/// Loops the slice `[offset, offset + cycles)` of `pat` indefinitely (Strudel `ribbon`).
pub fn[A] ribbon(
  offset : @time.Rat,
  cycles : @time.Rat,
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if cycles <= @time.Rat::zero() {
    return @time.Pat::silence()
  }
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let k_start = rat_div_safe(span.begin, cycles).floor_bigint()
    let k_end = if span.is_point() {
      k_start + BigInt::from_int(1)
    } else {
      rat_div_safe(span.end, cycles).ceil_bigint()
    }
    let out : Array[@time.Hap[A]] = []
    let one_b = BigInt::from_int(1)
    let mut k = k_start
    while k < k_end {
      let k_base = @time.Rat::from_bigint(k) * cycles
      let win = @time.Span::new(k_base, k_base + cycles)
      match span.intersect(win) {
        None => ()
        Some(clipped) => {
          let shift = offset - k_base
          let q_in = clipped.with_time(t => t + shift)
          for h in pat.query(q_in) {
            let mapped = h.with_span(s => s.with_time(u => u - shift))
            match mapped.part.intersect(clipped) {
              Some(part) =>
                out.push(
                  @time.Hap::new(
                    mapped.whole,
                    part,
                    mapped.value,
                    locs=mapped.locs,
                  ),
                )
              None => ()
            }
          }
        }
      }
      k = k + one_b
    }
    out
  })
}

///|
/// Slices each cycle of `pat` into `n` chunks and re-sequences them via `slices`.
pub fn[A] bite(
  n : Int,
  slices : @time.Pat[Int],
  pat : @time.Pat[A],
) -> @time.Pat[A] {
  if n <= 0 {
    return @time.Pat::silence()
  }
  let n_rat = @time.Rat::from_int(n)
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let out : Array[@time.Hap[A]] = []
    for sh in slices.query(span) {
      let sw = sh.whole_or_part()
      let sw_dur = sw.duration()
      if sw_dur <= @time.Rat::zero() {
        continue
      }
      let (_, idx) = div_mod_floor(sh.value, n)
      let sam = sw.begin.sam()
      let slice_b = sam + rat_div_safe(@time.Rat::from_int(idx), n_rat)
      let slice_e = sam + rat_div_safe(@time.Rat::from_int(idx + 1), n_rat)
      let slice_dur = slice_e - slice_b
      let slice_span = @time.Span::new(slice_b, slice_e)
      let scale_to_sw = rat_div_safe(sw_dur, slice_dur)
      for ph in pat.query(slice_span) {
        let mapped = ph.with_span(s => {
          s.with_time(u => sw.begin + (u - slice_b) * scale_to_sw)
        })
        match mapped.part.intersect(sh.part) {
          Some(part) =>
            out.push(
              @time.Hap::new(
                mapped.whole,
                part,
                mapped.value,
                locs=@time.merge_locs(sh.locs, mapped.locs),
              ),
            )
          None => ()
        }
      }
    }
    out
  })
}

///|
fn split_colon(s : String) -> Array[String] {
  let parts : Array[String] = []
  let mut buf = StringBuilder::StringBuilder()
  for ch in s {
    if ch == ':' {
      parts.push(buf.to_string())
      buf = StringBuilder::StringBuilder()
    } else {
      buf.write_char(ch)
    }
  }
  parts.push(buf.to_string())
  parts
}

///|
/// Macro-form pattern-of-patterns combinator (`ur total_cycles structure patterns transforms`).
/// Each `structure` label has form `"name"` or `"name:fx1:fx2"` stretched over `total_cycles`.
pub fn[A] ur(
  total_cycles : @time.Rat,
  structure : @time.Pat[String],
  patterns : Map[String, @time.Pat[A]],
  transforms? : Map[String, (@time.Pat[A]) -> @time.Pat[A]] = Map([]),
) -> @time.Pat[A] {
  if total_cycles <= @time.Rat::zero() {
    return @time.Pat::silence()
  }
  let macro_pat = structure.slow(total_cycles)
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let out : Array[@time.Hap[A]] = []
    for sh in macro_pat.query(span) {
      let tokens = split_colon(sh.value)
      if tokens.length() == 0 {
        continue
      }
      match patterns.get(tokens[0]) {
        None => ()
        Some(base_pat) => {
          let mut cur = base_pat
          for i in 1..<tokens.length() {
            match transforms.get(tokens[i]) {
              Some(fn_tx) => cur = fn_tx(cur)
              None => ()
            }
          }
          for h in cur.query(sh.part) {
            match h.part.intersect(sh.part) {
              Some(part) =>
                out.push(
                  @time.Hap::new(
                    h.whole,
                    part,
                    h.value,
                    locs=@time.merge_locs(sh.locs, h.locs),
                  ),
                )
              None => ()
            }
          }
        }
      }
    }
    out
  })
}
