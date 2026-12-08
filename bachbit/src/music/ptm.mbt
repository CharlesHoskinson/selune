///|
/// Dynamic phrase attributes (HSoM/Euterpea canonical set).
#derive(Debug, Eq)
pub(all) enum Dynamic {
  Accent(Double)
  Crescendo(Double)
  Diminuendo(Double)
  Loudness(Double)
  Swell(Double)
}

///|
/// Rubato tempo-curve phrase attributes (`x > -0.5` required for gapless positivity).
#derive(Debug, Eq)
pub(all) enum TempoCurve {
  Ritardando(Double)
  Accelerando(Double)
}

///|
/// Articulation phrase attributes.
#derive(Debug, Eq)
pub(all) enum Articulation {
  Normal
  Staccato(Double)
  Legato(Double)
  Slurred(Double)
  Tenuto
  Marcato
  Ghost
}

///|
/// Ornament phrase attributes.
#derive(Debug, Eq)
pub(all) enum Ornament {
  Trill
  Mordent
  Turn
  Appoggiatura
  Acciaccatura
  Arpeggio
}

///|
/// Canonical expressive phrase attribute ADT.
#derive(Debug, Eq)
pub(all) enum PhraseAttr {
  Dyn(Dynamic)
  Tmp(TempoCurve)
  Art(Articulation)
  Orn(Ornament)
}

///|
/// Seven diatonic modes used for diatonic transposition and inversion.
#derive(Debug, Eq)
pub(all) enum KeyMode {
  Major
  Minor
  Dorian
  Phrygian
  Lydian
  Mixolydian
  Locrian
}

///|
/// Control modifiers attached to `Music[A]` subtrees.
#derive(Debug, Eq)
pub(all) enum Control {
  Tempo(@time.Rat)
  Transpose(Int)
  DiatonicTranspose(Int)
  Instrument(String)
  Phrase(Array[PhraseAttr])
  KeySig(Int, KeyMode)
  Custom(String)
}

///|
/// Polymorphic Temporal Media (PTM) algebraic music data type.
#derive(Debug, Eq)
pub(all) enum Music[A] {
  Note(@time.Rat, A)
  Rest(@time.Rat)
  Seq(Music[A], Music[A])
  Par(Music[A], Music[A])
  Modify(Control, Music[A])
}

///|
/// Typed PTM evaluation and rubato guard errors.
#derive(Debug, Eq)
pub(all) suberror PtmError {
  InvalidStretch(x~ : Double, message~ : String)
  InvalidDuration(message~ : String)
  InvalidFactor(message~ : String)
}

///|
/// Realized performance event in exact rational time for observational law checks.
#derive(Debug, Eq)
pub(all) struct PerfEvent {
  onset : @time.Rat
  dur : @time.Rat
  pitch : Int
  velocity : Double
  instrument : String
  articulation : Articulation
}

///|
/// Interpretation context threaded through `perform_music`.
#derive(Debug, Eq)
pub(all) struct PerfContext {
  onset : @time.Rat
  tempo : @time.Rat
  transpose : Int
  diatonic_shift : Int
  key_pc : Int
  key_mode : KeyMode
  velocity : Double
  instrument : String
  articulation : Articulation
}

///|
/// Default performance context (onset 0, tempo 1, C Major, velocity 0.8).
pub fn PerfContext::default() -> PerfContext {
  {
    onset: @time.Rat::zero(),
    tempo: @time.Rat::one(),
    transpose: 0,
    diatonic_shift: 0,
    key_pc: 0,
    key_mode: Major,
    velocity: 0.8,
    instrument: "default",
    articulation: Normal,
  }
}

///|
fn rat_div_safe(a : @time.Rat, b : @time.Rat) -> @time.Rat {
  a.div(b) catch {
    _ => @time.Rat::zero()
  }
}

///|
fn clamp01_ptm(v : Double) -> Double {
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
fn div_mod_floor(a : Int, b : Int) -> (Int, Int) {
  let mut q = a / b
  let mut r = a % b
  if r < 0 {
    r = r + b
    q = q - 1
  }
  (q, r)
}

///|
fn mod12(x : Int) -> Int {
  let (_, r) = div_mod_floor(x, 12)
  r
}

///|
fn scale_intervals(mode : KeyMode) -> FixedArray[Int] {
  match mode {
    Major => [0, 2, 4, 5, 7, 9, 11]
    Minor => [0, 2, 3, 5, 7, 8, 10]
    Dorian => [0, 2, 3, 5, 7, 9, 10]
    Phrygian => [0, 1, 3, 5, 7, 8, 10]
    Lydian => [0, 2, 4, 6, 7, 9, 11]
    Mixolydian => [0, 2, 4, 5, 7, 9, 10]
    Locrian => [0, 1, 3, 5, 6, 8, 10]
  }
}

///|
fn pitch_to_diatonic(midi : Int, key_pc : Int, mode : KeyMode) -> (Int, Int) {
  let tonic = mod12(key_pc)
  let (oct, pc) = div_mod_floor(midi - tonic, 12)
  let ints = scale_intervals(mode)
  let mut deg = 0
  for i in 0..<7 {
    if ints[i] <= pc {
      deg = i
    }
  }
  (oct * 7 + deg, pc - ints[deg])
}

///|
fn diatonic_to_pitch(
  step : Int,
  acc : Int,
  key_pc : Int,
  mode : KeyMode,
) -> Int {
  let tonic = mod12(key_pc)
  let (oct, deg) = div_mod_floor(step, 7)
  let ints = scale_intervals(mode)
  tonic + oct * 12 + ints[deg] + acc
}

///|
fn diatonic_transpose_pitch(
  midi : Int,
  shift : Int,
  key_pc : Int,
  mode : KeyMode,
) -> Int {
  if shift == 0 {
    return midi
  }
  let (step, acc) = pitch_to_diatonic(midi, key_pc, mode)
  diatonic_to_pitch(step + shift, acc, key_pc, mode)
}

///|
/// Computes the exact rational duration of a `Music[A]` value.
pub fn[A] dur(m : Music[A]) -> @time.Rat {
  let zero = @time.Rat::zero()
  match m {
    Note(d, _) => if d > zero { d } else { zero }
    Rest(d) => if d > zero { d } else { zero }
    Seq(m1, m2) => dur(m1) + dur(m2)
    Par(m1, m2) => dur(m1).max(dur(m2))
    Modify(Tempo(r), inner) =>
      if r <= zero {
        zero
      } else {
        rat_div_safe(dur(inner), r)
      }
    Modify(_, inner) => dur(inner)
  }
}

///|
/// Sequential composition of an array of phrases (`line([]) == Rest(0)`).
pub fn[A] line(xs : Array[Music[A]]) -> Music[A] {
  let n = xs.length()
  if n == 0 {
    Rest(@time.Rat::zero())
  } else {
    let mut acc = xs[n - 1]
    let mut i = n - 2
    while i >= 0 {
      acc = Seq(xs[i], acc)
      i = i - 1
    }
    acc
  }
}

///|
/// Parallel composition of an array of phrases (`chord([]) == Rest(0)`).
pub fn[A] chord(xs : Array[Music[A]]) -> Music[A] {
  let n = xs.length()
  if n == 0 {
    Rest(@time.Rat::zero())
  } else {
    let mut acc = xs[n - 1]
    let mut i = n - 2
    while i >= 0 {
      acc = Par(xs[i], acc)
      i = i - 1
    }
    acc
  }
}

///|
/// Delays `m` by prepending a `Rest(d)` (no-op when `d <= 0`).
pub fn[A] offset(d : @time.Rat, m : Music[A]) -> Music[A] {
  if d <= @time.Rat::zero() {
    m
  } else {
    Seq(Rest(d), m)
  }
}

///|
/// Repeats `m` sequentially `n` times (`n <= 0` yields `Rest(0)`).
pub fn[A] times(n : Int, m : Music[A]) -> Music[A] {
  if n <= 0 {
    return Rest(@time.Rat::zero())
  }
  let mut acc = m
  for _ in 1..<n {
    acc = Seq(m, acc)
  }
  acc
}

///|
/// Exact retrograde with right-aligned rest padding for uneven `Par` branches.
pub fn[A] retro(m : Music[A]) -> Music[A] {
  match m {
    Note(d, x) => Note(d, x)
    Rest(d) => Rest(d)
    Seq(m1, m2) => Seq(retro(m2), retro(m1))
    Par(m1, m2) => {
      let d1 = dur(m1)
      let d2 = dur(m2)
      if d1 > d2 {
        Par(retro(m1), Seq(Rest(d1 - d2), retro(m2)))
      } else if d2 > d1 {
        Par(Seq(Rest(d2 - d1), retro(m1)), retro(m2))
      } else {
        Par(retro(m1), retro(m2))
      }
    }
    Modify(c, inner) => Modify(c, retro(inner))
  }
}

///|
/// Chromatic pitch inversion around `axis`: maps `p -> 2 * axis - p`.
pub fn invert_chromatic(axis : Int, m : Music[Int]) -> Music[Int] {
  match m {
    Note(d, p) => Note(d, 2 * axis - p)
    Rest(d) => Rest(d)
    Seq(m1, m2) => Seq(invert_chromatic(axis, m1), invert_chromatic(axis, m2))
    Par(m1, m2) => Par(invert_chromatic(axis, m1), invert_chromatic(axis, m2))
    Modify(Transpose(k), inner) =>
      Modify(Transpose(-k), invert_chromatic(axis, inner))
    Modify(c, inner) => Modify(c, invert_chromatic(axis, inner))
  }
}

///|
/// Alias for chromatic inversion around `axis` (`invert_at`).
pub fn invert_at(axis : Int, m : Music[Int]) -> Music[Int] {
  invert_chromatic(axis, m)
}

///|
/// Diatonic pitch inversion around `axis` inside `(key_pc, mode)`.
/// Preserves scale membership and acts as an exact involution on diatonic phrases.
pub fn invert_diatonic(
  axis : Int,
  key_pc : Int,
  mode : KeyMode,
  m : Music[Int],
) -> Music[Int] {
  let (axis_step, _) = pitch_to_diatonic(axis, key_pc, mode)
  match m {
    Note(d, p) => {
      let (step, acc) = pitch_to_diatonic(p, key_pc, mode)
      Note(d, diatonic_to_pitch(2 * axis_step - step, -acc, key_pc, mode))
    }
    Rest(d) => Rest(d)
    Seq(m1, m2) =>
      Seq(
        invert_diatonic(axis, key_pc, mode, m1),
        invert_diatonic(axis, key_pc, mode, m2),
      )
    Par(m1, m2) =>
      Par(
        invert_diatonic(axis, key_pc, mode, m1),
        invert_diatonic(axis, key_pc, mode, m2),
      )
    Modify(DiatonicTranspose(k), inner) =>
      Modify(DiatonicTranspose(-k), invert_diatonic(axis, key_pc, mode, inner))
    Modify(Transpose(k), inner) =>
      Modify(Transpose(-k), invert_diatonic(axis, key_pc, mode, inner))
    Modify(KeySig(kpc, km), inner) =>
      Modify(KeySig(kpc, km), invert_diatonic(axis, kpc, km, inner))
    Modify(c, inner) => Modify(c, invert_diatonic(axis, key_pc, mode, inner))
  }
}

///|
/// Truncates `m` so its duration does not exceed `max(0, d)`.
pub fn[A] cut(d : @time.Rat, m : Music[A]) -> Music[A] {
  let zero = @time.Rat::zero()
  if d <= zero {
    return Rest(zero)
  }
  match m {
    Note(old_d, x) => {
      let nd = old_d.min(d)
      if nd <= zero {
        Rest(zero)
      } else {
        Note(nd, x)
      }
    }
    Rest(old_d) => {
      let nd = old_d.min(d)
      if nd <= zero {
        Rest(zero)
      } else {
        Rest(nd)
      }
    }
    Par(m1, m2) => Par(cut(d, m1), cut(d, m2))
    Seq(m1, m2) => {
      let m1c = cut(d, m1)
      let rem = d - dur(m1c)
      if rem <= zero {
        m1c
      } else {
        Seq(m1c, cut(rem, m2))
      }
    }
    Modify(Tempo(r), inner) =>
      if r <= zero {
        Rest(zero)
      } else {
        Modify(Tempo(r), cut(d * r, inner))
      }
    Modify(c, inner) => Modify(c, cut(d, inner))
  }
}

///|
/// Removes the first `d` duration units from the start of `m`.
pub fn[A] remove(d : @time.Rat, m : Music[A]) -> Music[A] {
  let zero = @time.Rat::zero()
  if d <= zero {
    return m
  }
  match m {
    Note(old_d, x) => if d >= old_d { Rest(zero) } else { Note(old_d - d, x) }
    Rest(old_d) => if d >= old_d { Rest(zero) } else { Rest(old_d - d) }
    Par(m1, m2) => Par(remove(d, m1), remove(d, m2))
    Seq(m1, m2) => {
      let d1 = dur(m1)
      if d >= d1 {
        remove(d - d1, m2)
      } else {
        Seq(remove(d, m1), m2)
      }
    }
    Modify(Tempo(r), inner) =>
      if r <= zero {
        Rest(zero)
      } else {
        Modify(Tempo(r), remove(d * r, inner))
      }
    Modify(c, inner) => Modify(c, remove(d, inner))
  }
}

///|
/// Eliminates zero-duration notes and redundant `Rest(0)` monoid identities.
pub fn[A] remove_zeros(m : Music[A]) -> Music[A] {
  let zero = @time.Rat::zero()
  match m {
    Note(d, x) => if d <= zero { Rest(zero) } else { Note(d, x) }
    Rest(d) => if d <= zero { Rest(zero) } else { Rest(d) }
    Seq(m1, m2) => {
      let a = remove_zeros(m1)
      let b = remove_zeros(m2)
      match (a, b) {
        (Rest(d1), _) if d1 <= zero => b
        (_, Rest(d2)) if d2 <= zero => a
        _ => Seq(a, b)
      }
    }
    Par(m1, m2) => {
      let a = remove_zeros(m1)
      let b = remove_zeros(m2)
      match (a, b) {
        (Rest(d1), _) if d1 <= zero => b
        (_, Rest(d2)) if d2 <= zero => a
        _ => Par(a, b)
      }
    }
    Modify(c, inner) =>
      match remove_zeros(inner) {
        Rest(d) if d <= zero => Rest(zero)
        cleaned => Modify(c, cleaned)
      }
  }
}

///|
/// Truncating parallel composition (`/=:`): cuts both voices to `min(dur(m1), dur(m2))`.
pub fn[A] par_trunc(m1 : Music[A], m2 : Music[A]) -> Music[A] {
  let d = dur(m1).min(dur(m2))
  Par(cut(d, m1), cut(d, m2))
}

///|
/// Self-similar fractal combinator from HSoM (`rep f g n m`).
pub fn[A] rep(
  f : (Music[A]) -> Music[A],
  g : (Music[A]) -> Music[A],
  n : Int,
  m : Music[A],
) -> Music[A] {
  if n <= 0 {
    Rest(@time.Rat::zero())
  } else {
    Par(m, g(rep(f, g, n - 1, f(m))))
  }
}

///|
/// Functor map over note payloads inside `Music[A]`.
pub fn[A, B] m_map(f : (A) -> B, m : Music[A]) -> Music[B] {
  match m {
    Note(d, x) => Note(d, f(x))
    Rest(d) => Rest(d)
    Seq(m1, m2) => Seq(m_map(f, m1), m_map(f, m2))
    Par(m1, m2) => Par(m_map(f, m1), m_map(f, m2))
    Modify(c, inner) => Modify(c, m_map(f, inner))
  }
}

///|
/// Structural catamorphism over `Music[A]`.
pub fn[A, B] m_fold(
  on_note : (@time.Rat, A) -> B,
  on_rest : (@time.Rat) -> B,
  on_seq : (B, B) -> B,
  on_par : (B, B) -> B,
  on_mod : (Control, B) -> B,
  m : Music[A],
) -> B {
  match m {
    Note(d, x) => on_note(d, x)
    Rest(d) => on_rest(d)
    Seq(m1, m2) =>
      on_seq(
        m_fold(on_note, on_rest, on_seq, on_par, on_mod, m1),
        m_fold(on_note, on_rest, on_seq, on_par, on_mod, m2),
      )
    Par(m1, m2) =>
      on_par(
        m_fold(on_note, on_rest, on_seq, on_par, on_mod, m1),
        m_fold(on_note, on_rest, on_seq, on_par, on_mod, m2),
      )
    Modify(c, inner) =>
      on_mod(c, m_fold(on_note, on_rest, on_seq, on_par, on_mod, inner))
  }
}

///|
/// Clamps a rubato stretch parameter into the safe strictly-positive region `[-0.49, 8.0]`.
pub fn clamp_stretch(x : Double) -> Double {
  if x.is_nan() || x.is_inf() {
    0.0
  } else if x < -0.49 {
    -0.49
  } else if x > 8.0 {
    8.0
  } else {
    x
  }
}

///|
/// Exact rational quadratic rubato stretch (`x > -1/2`), returning `(t', d')`.
/// Guarantees `d' > 0`, gapless adjacency `t'_i + d'_i == t'_{i+1}`,
/// and total stretched duration `(1 + x) * total_dur`.
pub fn stretch_event_rat(
  t : @time.Rat,
  d : @time.Rat,
  total_dur : @time.Rat,
  x : @time.Rat,
) -> (@time.Rat, @time.Rat) raise PtmError {
  let zero = @time.Rat::zero()
  if total_dur <= zero {
    raise InvalidDuration(message="stretch_event requires total_dur > 0")
  }
  if d <= zero {
    raise InvalidDuration(message="stretch_event requires event dur > 0")
  }
  if t < zero || t + d > total_dur {
    raise InvalidDuration(
      message="stretch_event requires 0 <= t and t + d <= total_dur",
    )
  }
  let neg_half = @time.Rat::of_int(-1, 2) catch { _ => zero }
  if x <= neg_half {
    raise InvalidStretch(
      x=x.to_double(),
      message="quadratic rubato stretch requires x > -0.5",
    )
  }
  let r = x.div(total_dur) catch {
    _ => raise InvalidDuration(message="total_dur division failed")
  }
  let one = @time.Rat::one()
  let two = @time.Rat::from_int(2)
  let t_prime = (one + t * r) * t
  let d_prime = (one + (two * t + d) * r) * d
  (t_prime, d_prime)
}

///|
/// Bounded quadratic rubato stretch taking `x : Double`, rejecting `x <= -0.5`
/// with `PtmError::InvalidStretch` and computing exact rational `(t', d')`.
pub fn stretch_event(
  t : @time.Rat,
  d : @time.Rat,
  total_dur : @time.Rat,
  x : Double,
) -> (@time.Rat, @time.Rat) raise PtmError {
  if x.is_nan() || x.is_inf() || x <= -0.5 {
    raise InvalidStretch(
      x~,
      message="quadratic rubato stretch requires finite x > -0.5",
    )
  }
  let x_rat = @time.Rat::from_double(x) catch {
    _ =>
      raise InvalidStretch(
        x~,
        message="stretch parameter could not be converted to exact rational",
      )
  }
  stretch_event_rat(t, d, total_dur, x_rat)
}

///|
/// Non-throwing clamped variant of `stretch_event` that clamps `x` to `[-0.49, 8.0]`.
pub fn stretch_event_clamped(
  t : @time.Rat,
  d : @time.Rat,
  total_dur : @time.Rat,
  x : Double,
) -> (@time.Rat, @time.Rat) {
  let zero = @time.Rat::zero()
  if total_dur <= zero || d <= zero || t < zero || t + d > total_dur {
    return (t, if d > zero { d } else { zero })
  }
  let safe_x = clamp_stretch(x)
  stretch_event(t, d, total_dur, safe_x) catch {
    _ => (t, d)
  }
}

///|
fn compare_perf_events(a : PerfEvent, b : PerfEvent) -> Int {
  let c1 = a.onset.compare(b.onset)
  if c1 != 0 {
    return c1
  }
  let c2 = a.dur.compare(b.dur)
  if c2 != 0 {
    return c2
  }
  if a.pitch < b.pitch {
    -1
  } else if a.pitch > b.pitch {
    1
  } else {
    0
  }
}

///|
fn perform_inner(
  m : Music[Int],
  ctx : PerfContext,
  strict_rubato : Bool,
) -> (Array[PerfEvent], @time.Rat) raise PtmError {
  let zero = @time.Rat::zero()
  match m {
    Note(d, p) => {
      if d <= zero || ctx.tempo <= zero {
        return ([], zero)
      }
      let scaled_d = rat_div_safe(d, ctx.tempo)
      let pitched = diatonic_transpose_pitch(
          p,
          ctx.diatonic_shift,
          ctx.key_pc,
          ctx.key_mode,
        ) +
        ctx.transpose
      let ev : PerfEvent = {
        onset: ctx.onset,
        dur: scaled_d,
        pitch: pitched,
        velocity: clamp01_ptm(ctx.velocity),
        instrument: ctx.instrument,
        articulation: ctx.articulation,
      }
      ([ev], scaled_d)
    }
    Rest(d) =>
      if d <= zero || ctx.tempo <= zero {
        ([], zero)
      } else {
        ([], rat_div_safe(d, ctx.tempo))
      }
    Seq(m1, m2) => {
      let (evs1, d1) = perform_inner(m1, ctx, strict_rubato)
      let ctx2 = { ..ctx, onset: ctx.onset + d1 }
      let (evs2, d2) = perform_inner(m2, ctx2, strict_rubato)
      for ev in evs2 {
        evs1.push(ev)
      }
      (evs1, d1 + d2)
    }
    Par(m1, m2) => {
      let (evs1, d1) = perform_inner(m1, ctx, strict_rubato)
      let (evs2, d2) = perform_inner(m2, ctx, strict_rubato)
      for ev in evs2 {
        evs1.push(ev)
      }
      (evs1, d1.max(d2))
    }
    Modify(ctrl, inner) =>
      match ctrl {
        Tempo(r) =>
          if r <= zero {
            ([], zero)
          } else {
            perform_inner(inner, { ..ctx, tempo: ctx.tempo * r }, strict_rubato)
          }
        Transpose(k) =>
          perform_inner(
            inner,
            { ..ctx, transpose: ctx.transpose + k },
            strict_rubato,
          )
        DiatonicTranspose(k) =>
          perform_inner(
            inner,
            { ..ctx, diatonic_shift: ctx.diatonic_shift + k },
            strict_rubato,
          )
        Instrument(name) =>
          perform_inner(inner, { ..ctx, instrument: name }, strict_rubato)
        KeySig(kpc, km) =>
          perform_inner(
            inner,
            { ..ctx, key_pc: mod12(kpc), key_mode: km },
            strict_rubato,
          )
        Custom(_) => perform_inner(inner, ctx, strict_rubato)
        Phrase(attrs) => {
          let local_ctx = { ..ctx, onset: zero }
          let (raw_evs, raw_dur) = perform_inner(
            inner, local_ctx, strict_rubato,
          )
          let mut cur_evs = raw_evs
          let mut cur_dur = raw_dur
          for attr in attrs {
            match attr {
              Dyn(dyn_attr) =>
                if cur_dur > zero {
                  let total_f = cur_dur.to_double()
                  let next_evs : Array[PerfEvent] = []
                  for ev in cur_evs {
                    let u = if total_f > 0.0 {
                      clamp01_ptm(ev.onset.to_double() / total_f)
                    } else {
                      0.0
                    }
                    let vel = match dyn_attr {
                      Accent(factor) => clamp01_ptm(ev.velocity * factor)
                      Loudness(v) => clamp01_ptm(v)
                      Crescendo(amt) =>
                        clamp01_ptm(ev.velocity * (1.0 + amt * u))
                      Diminuendo(amt) =>
                        clamp01_ptm(ev.velocity * (1.0 - amt * u))
                      Swell(amt) =>
                        clamp01_ptm(
                          ev.velocity * (1.0 + amt * @math.sin(@math.PI * u)),
                        )
                    }
                    next_evs.push({ ..ev, velocity: vel })
                  }
                  cur_evs = next_evs
                }
              Art(art) => {
                let next_evs : Array[PerfEvent] = []
                for ev in cur_evs {
                  next_evs.push({ ..ev, articulation: art })
                }
                cur_evs = next_evs
              }
              Orn(_) => ()
              Tmp(curve) => {
                let raw_x = match curve {
                  Ritardando(x) => x
                  Accelerando(x) => -x
                }
                if cur_dur <= zero {
                  // Empty or zero-duration phrase: guard without panicking.
                  if strict_rubato &&
                    (raw_x.is_nan() || raw_x.is_inf() || raw_x <= -0.5) {
                    raise InvalidStretch(
                      x=raw_x,
                      message="quadratic rubato stretch requires finite x > -0.5",
                    )
                  }
                } else {
                  let eff_x = if strict_rubato {
                    if raw_x.is_nan() || raw_x.is_inf() || raw_x <= -0.5 {
                      raise InvalidStretch(
                        x=raw_x,
                        message="quadratic rubato stretch requires finite x > -0.5",
                      )
                    }
                    raw_x
                  } else {
                    clamp_stretch(raw_x)
                  }
                  let x_rat = @time.Rat::from_double(eff_x) catch {
                    _ =>
                      if strict_rubato {
                        raise InvalidStretch(
                          x=eff_x,
                          message="rubato parameter failed rational conversion",
                        )
                      } else {
                        zero
                      }
                  }
                  let stretched : Array[PerfEvent] = []
                  for ev in cur_evs {
                    let (t_p, d_p) = stretch_event_rat(
                      ev.onset,
                      ev.dur,
                      cur_dur,
                      x_rat,
                    )
                    stretched.push({ ..ev, onset: t_p, dur: d_p })
                  }
                  cur_evs = stretched
                  cur_dur = (@time.Rat::one() + x_rat) * cur_dur
                }
              }
            }
          }
          let shifted : Array[PerfEvent] = []
          for ev in cur_evs {
            shifted.push({ ..ev, onset: ev.onset + ctx.onset })
          }
          (shifted, cur_dur)
        }
      }
  }
}

///|
/// Evaluates `Music[Int]` into canonically sorted `PerfEvent`s, clamping invalid
/// rubato parameters (`x <= -0.5`) safely and handling rest-only phrases cleanly.
pub fn perform_music(
  m : Music[Int],
  ctx? : PerfContext = PerfContext::default(),
) -> Array[PerfEvent] {
  let (evs, _) = perform_inner(m, ctx, false) catch {
    _ => ([], @time.Rat::zero())
  }
  evs.sort_by(compare_perf_events)
  evs
}

///|
/// Strictly checked evaluator that raises `PtmError::InvalidStretch` when any
/// `Ritardando`/`Accelerando` phrase attribute has `x <= -0.5`.
pub fn perform_music_checked(
  m : Music[Int],
  ctx? : PerfContext = PerfContext::default(),
) -> (Array[PerfEvent], @time.Rat) raise PtmError {
  let (evs, total_d) = perform_inner(m, ctx, true)
  evs.sort_by(compare_perf_events)
  (evs, total_d)
}

///|
/// Observational equivalence check: equal performance event multisets and equal durations.
pub fn same_performance(a : Music[Int], b : Music[Int]) -> Bool {
  dur(a) == dur(b) && perform_music(a) == perform_music(b)
}

///|
/// Converts a discrete `Pat[A]` over `span` into a finite `Music[A]` phrase.
pub fn[A] pat_to_music(pat : @time.Pat[A], span : @time.Span) -> Music[A] {
  let zero = @time.Rat::zero()
  if !span.is_valid() || span.duration() <= zero {
    return Rest(zero)
  }
  let total = span.duration()
  let haps = pat.query_onsets(span)
  if haps.length() == 0 {
    return Rest(total)
  }
  // Extract (rel_onset, dur, value) sorted by (rel_onset, dur).
  let items : Array[(@time.Rat, @time.Rat, A)] = []
  for h in haps {
    let w = h.whole_or_part()
    let rel_on = w.begin - span.begin
    let clipped_end = w.end.min(span.end)
    let ev_dur = clipped_end - w.begin
    if rel_on >= zero && ev_dur > zero {
      items.push((rel_on, ev_dur, h.value))
    }
  }
  if items.length() == 0 {
    return Rest(total)
  }
  items.sort_by((a, b) => {
    let c = a.0.compare(b.0)
    if c != 0 {
      c
    } else {
      a.1.compare(b.1)
    }
  })
  // Partition into non-overlapping monophonic lanes.
  let lane_ends : Array[@time.Rat] = []
  let lane_parts : Array[Array[Music[A]]] = []
  for item in items {
    let (on, d, v) = item
    let mut placed = false
    for idx in 0..<lane_ends.length() {
      if lane_ends[idx] <= on {
        let gap = on - lane_ends[idx]
        if gap > zero {
          lane_parts[idx].push(Rest(gap))
        }
        lane_parts[idx].push(Note(d, v))
        lane_ends[idx] = on + d
        placed = true
        break
      }
    }
    if !placed {
      let lane : Array[Music[A]] = []
      if on > zero {
        lane.push(Rest(on))
      }
      lane.push(Note(d, v))
      lane_parts.push(lane)
      lane_ends.push(on + d)
    }
  }
  // Pad the first lane to exact `total` duration so `dur(result) == span.duration()`.
  if lane_ends.length() > 0 && lane_ends[0] < total {
    lane_parts[0].push(Rest(total - lane_ends[0]))
  }
  let voices : Array[Music[A]] = []
  for lp in lane_parts {
    voices.push(line(lp))
  }
  chord(voices)
}

///|
fn[A] collect_music_events(
  m : Music[A],
  onset : @time.Rat,
  tempo : @time.Rat,
  out : Array[(@time.Rat, @time.Rat, A)],
) -> @time.Rat {
  let zero = @time.Rat::zero()
  match m {
    Note(d, v) =>
      if d <= zero || tempo <= zero {
        zero
      } else {
        let sd = rat_div_safe(d, tempo)
        out.push((onset, sd, v))
        sd
      }
    Rest(d) => if d <= zero || tempo <= zero { zero } else { rat_div_safe(d, tempo) }
    Seq(m1, m2) => {
      let d1 = collect_music_events(m1, onset, tempo, out)
      let d2 = collect_music_events(m2, onset + d1, tempo, out)
      d1 + d2
    }
    Par(m1, m2) => {
      let d1 = collect_music_events(m1, onset, tempo, out)
      let d2 = collect_music_events(m2, onset, tempo, out)
      d1.max(d2)
    }
    Modify(Tempo(r), inner) =>
      if r <= zero {
        zero
      } else {
        collect_music_events(inner, onset, tempo * r, out)
      }
    Modify(_, inner) => collect_music_events(inner, onset, tempo, out)
  }
}

///|
/// Converts a finite `Music[A]` phrase into a periodic, split-span-invariant `@time.Pat[A]`
/// with period equal to `dur(m)`.
pub fn[A] music_to_pat(m : Music[A]) -> @time.Pat[A] {
  let zero = @time.Rat::zero()
  let events : Array[(@time.Rat, @time.Rat, A)] = []
  let total = collect_music_events(m, zero, @time.Rat::one(), events)
  if total <= zero || events.length() == 0 {
    return @time.Pat::silence()
  }
  @time.Custom(span => {
    if !span.is_valid() {
      return []
    }
    let k_start = rat_div_safe(span.begin, total).floor_bigint()
    let k_end = if span.is_point() {
      k_start + BigInt::from_int(1)
    } else {
      rat_div_safe(span.end, total).ceil_bigint()
    }
    let out : Array[@time.Hap[A]] = []
    let one_b = BigInt::from_int(1)
    let mut k = k_start
    while k < k_end {
      let base = @time.Rat::from_bigint(k) * total
      for ev in events {
        let (ev_on, ev_dur, val) = ev
        let whole = @time.Span::new(base + ev_on, base + ev_on + ev_dur)
        match whole.intersect(span) {
          Some(part) => out.push(@time.Hap::new(Some(whole), part, val))
          None => ()
        }
      }
      k = k + one_b
    }
    out
  })
}
