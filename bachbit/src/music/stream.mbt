///|
/// Typed error for stream, step-rhythm, segment-envelope, and Markov validation.
#derive(Debug, Eq)
pub(all) suberror StreamError {
  NonPositiveDuration(index~ : Int, dur~ : Double)
  InvalidSegmentShape(levels~ : Int, durs~ : Int, message~ : String)
  InvalidWeight(index~ : Int, weight~ : Double)
  InvalidParameter(message~ : String)
}

///|
/// Interpolation curve shapes for continuous `p_seg` segment envelopes.
#derive(Debug, Eq)
pub(all) enum CurveShape {
  Linear
  Exp
  Sine
  Welch
  Step
  Power(Double)
}

///|
/// Evaluates a single `CurveShape` segment from `y0` to `y1` at normalized `u in [0.0, 1.0]`.
pub fn eval_curve(
  shape : CurveShape,
  y0 : Double,
  y1 : Double,
  u : Double,
) -> Double {
  let t = clamp_unit(u)
  match shape {
    Linear => y0 + (y1 - y0) * t
    Exp =>
      if y0 > 0.0 && y1 > 0.0 {
        y0 * @math.pow(y1 / y0, t)
      } else {
        y0 + (y1 - y0) * t
      }
    Sine => y0 + (y1 - y0) * (0.5 - 0.5 * @math.cos(@math.PI * t))
    Welch =>
      if y0 <= y1 {
        y0 + (y1 - y0) * @math.sin(0.5 * @math.PI * t)
      } else {
        y1 + (y0 - y1) * @math.sin(0.5 * @math.PI * (1.0 - t))
      }
    Step => if t < 1.0 { y0 } else { y1 }
    Power(p) => {
      let exp = if p > 0.0 && !p.is_nan() && !p.is_inf() { p } else { 1.0 }
      y0 + (y1 - y0) * @math.pow(t, exp)
    }
  }
}

///|
/// Deterministic stateful pull-stream (`() -> A?`).
pub struct Stream[A] {
  priv next_fn : () -> A?
}

///|
/// Wraps a pull closure in a `Stream[A]`.
pub fn[A] Stream::new(next_fn : () -> A?) -> Stream[A] {
  { next_fn, }
}

///|
/// Pulls the next element from the stream, or `None` when exhausted.
pub fn[A] Stream::next(self : Stream[A]) -> A? {
  (self.next_fn)()
}

///|
/// Pulls up to `n` elements from the stream into an `Array[A]`.
pub fn[A] Stream::take(self : Stream[A], n : Int) -> Array[A] {
  let out : Array[A] = []
  if n <= 0 {
    return out
  }
  for _ in 0..<n {
    match self.next() {
      Some(v) => out.push(v)
      None => break
    }
  }
  out
}

///|
/// Maps every element yielded by `self` through `f`.
pub fn[A, B] Stream::map(self : Stream[A], f : (A) -> B) -> Stream[B] {
  Stream::new(() => {
    match self.next() {
      Some(v) => Some(f(v))
      None => None
    }
  })
}

///|
/// Filters yielded elements using predicate `pred`.
pub fn[A] Stream::filter(self : Stream[A], pred : (A) -> Bool) -> Stream[A] {
  Stream::new(() => {
    while true {
      match self.next() {
        Some(v) => if pred(v) { return Some(v) }
        None => return None
      }
    }
    None
  })
}

///|
/// Zips two pull-streams element-by-element using `f`, stopping when either ends.
pub fn[A, B, C] Stream::zip_with(
  self : Stream[A],
  other : Stream[B],
  f : (A, B) -> C,
) -> Stream[C] {
  Stream::new(() => {
    match (self.next(), other.next()) {
      (Some(a), Some(b)) => Some(f(a, b))
      _ => None
    }
  })
}

///|
/// Sequential cycling stream (`Pseq`). `repeats < 0` loops indefinitely.
pub fn[A] p_seq(items : Array[A], repeats? : Int = -1) -> Stream[A] {
  let n = items.length()
  if n == 0 || repeats == 0 {
    return Stream::new(() => None)
  }
  let mut idx = 0
  let mut cycle = 0
  Stream::new(() => {
    if repeats >= 0 && cycle >= repeats {
      return None
    }
    let v = items[idx]
    idx = idx + 1
    if idx >= n {
      idx = 0
      cycle = cycle + 1
    }
    Some(v)
  })
}

///|
/// Yields exactly `count` elements cycling through `items` (`Pser`).
pub fn[A] p_ser(items : Array[A], count : Int) -> Stream[A] {
  let n = items.length()
  if n == 0 || count <= 0 {
    return Stream::new(() => None)
  }
  let mut emitted = 0
  Stream::new(() => {
    if emitted >= count {
      return None
    }
    let v = items[emitted % n]
    emitted = emitted + 1
    Some(v)
  })
}

///|
/// Random selection with no consecutive duplicate index (`Pxrand`).
/// Terminates cleanly on 0- or 1-element arrays without infinite retry loops.
pub fn[A] p_xrand(
  items : Array[A],
  seed : UInt64,
  repeats? : Int = -1,
) -> Stream[A] {
  let n = items.length()
  if n == 0 || repeats == 0 {
    return Stream::new(() => None)
  }
  let rng = @time.SplitMix64::new(seed)
  let mut prev = -1
  let mut emitted = 0
  Stream::new(() => {
    if repeats >= 0 && emitted >= repeats {
      return None
    }
    emitted = emitted + 1
    if n == 1 {
      return Some(items[0])
    }
    let idx = if prev < 0 {
      rng.next_range(n)
    } else {
      let step = 1 + rng.next_range(n - 1)
      (prev + step) % n
    }
    prev = idx
    Some(items[idx])
  })
}

///|
/// Weighted random selection (`Pwrand`) using deterministic `SplitMix64`.
pub fn[A] p_wrand(
  items : Array[A],
  weights : Array[Double],
  seed : UInt64,
  repeats? : Int = -1,
) -> Stream[A] raise StreamError {
  let n = items.length()
  if n == 0 || n != weights.length() {
    raise InvalidParameter(
      message="p_wrand requires non-empty items and matching weights length",
    )
  }
  let cdf : Array[Double] = []
  let mut total = 0.0
  for i in 0..<n {
    let w = weights[i]
    if w.is_nan() || w.is_inf() || w < 0.0 {
      raise InvalidWeight(index=i, weight=w)
    }
    total = total + w
    cdf.push(total)
  }
  if total <= 0.0 {
    raise InvalidWeight(index=0, weight=0.0)
  }
  if repeats == 0 {
    return Stream::new(() => None)
  }
  let rng = @time.SplitMix64::new(seed)
  let mut emitted = 0
  Stream::new(() => {
    if repeats >= 0 && emitted >= repeats {
      return None
    }
    emitted = emitted + 1
    let target = rng.next_unit() * total
    for i in 0..<n {
      if target < cdf[i] {
        return Some(items[i])
      }
    }
    Some(items[n - 1])
  })
}

///|
/// Random permutation without replacement per period (`Pheap`).
/// When `no_seam_repeat` is true and at least two distinct values exist, guarantees
/// the first element of period `k + 1` differs from the final element of period `k`
/// in O(N) without retry loops; single-element arrays terminate deterministically.
pub fn[A : Eq] p_heap(
  items : Array[A],
  seed : UInt64,
  repeats? : Int = -1,
  no_seam_repeat? : Bool = true,
) -> Stream[A] {
  let n = items.length()
  if n == 0 || repeats == 0 {
    return Stream::new(() => None)
  }
  let rng = @time.SplitMix64::new(seed)
  let buf : Array[A] = items.copy()
  let mut pos = n
  let mut periods_done = 0
  let mut prev_last : A? = None
  Stream::new(() => {
    if pos >= n {
      if repeats >= 0 && periods_done >= repeats {
        return None
      }
      if n > 1 {
        // Deterministic Fisher-Yates shuffle.
        let mut i = n - 1
        while i > 0 {
          let j = rng.next_range(i + 1)
          let tmp = buf[i]
          buf[i] = buf[j]
          buf[j] = tmp
          i = i - 1
        }
        // Anti-seam fixup without retry loop.
        if no_seam_repeat {
          match prev_last {
            Some(last) =>
              if buf[0] == last {
                let candidates : Array[Int] = []
                for k in 1..<n {
                  if buf[k] != last {
                    candidates.push(k)
                  }
                }
                if candidates.length() > 0 {
                  let pick = candidates[rng.next_range(candidates.length())]
                  let tmp = buf[0]
                  buf[0] = buf[pick]
                  buf[pick] = tmp
                }
              }
            None => ()
          }
        }
      }
      pos = 0
      periods_done = periods_done + 1
    }
    let v = buf[pos]
    pos = pos + 1
    if pos == n {
      prev_last = Some(v)
    }
    Some(v)
  })
}

///|
/// Deterministic bounded Brownian random walk (`Pbrown`) with reflecting walls in `[lo, hi]`.
pub fn p_brown(
  lo : Double,
  hi : Double,
  step : Double,
  seed : UInt64,
  start? : Double = 0.0,
  use_start? : Bool = false,
  length? : Int = -1,
) -> Stream[Double] {
  if length == 0 {
    return Stream::new(() => None)
  }
  let min_v = if lo <= hi { lo } else { hi }
  let max_v = if lo <= hi { hi } else { lo }
  let s = if step < 0.0 { -step } else { step }
  let rng = @time.SplitMix64::new(seed)
  let mut cur = if use_start {
    clamp_range(start, min_v, max_v)
  } else {
    rng.next_double_range(min_v, max_v)
  }
  let mut emitted = 0
  Stream::new(() => {
    if length >= 0 && emitted >= length {
      return None
    }
    let out = cur
    emitted = emitted + 1
    let mut next_v = cur + rng.next_signed() * s
    if next_v < min_v {
      next_v = min_v + (min_v - next_v)
    }
    if next_v > max_v {
      next_v = max_v - (next_v - max_v)
    }
    cur = clamp_range(next_v, min_v, max_v)
    Some(out)
  })
}

///|
/// Deterministic Box-Muller Gaussian stream (`Pgauss`).
pub fn p_gauss(
  mean : Double,
  dev : Double,
  seed : UInt64,
  length? : Int = -1,
) -> Stream[Double] {
  if length == 0 {
    return Stream::new(() => None)
  }
  let rng = @time.SplitMix64::new(seed)
  let mut emitted = 0
  let mut has_spare = false
  let mut spare = 0.0
  Stream::new(() => {
    if length >= 0 && emitted >= length {
      return None
    }
    emitted = emitted + 1
    if has_spare {
      has_spare = false
      return Some(mean + dev * spare)
    }
    let raw_u1 = rng.next_unit()
    let u1 = if raw_u1 < 1.0e-15 { 1.0e-15 } else { raw_u1 }
    let u2 = rng.next_unit()
    let mag = (-2.0 * @math.ln(u1)).sqrt()
    let theta = 2.0 * @math.PI * u2
    spare = mag * @math.sin(theta)
    has_spare = true
    Some(mean + dev * mag * @math.cos(theta))
  })
}

///|
/// Sliding window stream (`Pslide`): yields `window_len` items shifting by `step` across `repeats`.
pub fn[A] p_slide(
  items : Array[A],
  repeats : Int,
  window_len : Int,
  step? : Int = 1,
  start? : Int = 0,
  wrap_at_end? : Bool = true,
) -> Stream[A] {
  let n = items.length()
  if n == 0 || repeats == 0 || window_len <= 0 {
    return Stream::new(() => None)
  }
  let mut win_idx = 0
  let mut inner_idx = 0
  let mut origin = start
  Stream::new(() => {
    while true {
      if repeats >= 0 && win_idx >= repeats {
        return None
      }
      if inner_idx >= window_len {
        inner_idx = 0
        win_idx = win_idx + 1
        origin = origin + step
        if repeats >= 0 && win_idx >= repeats {
          return None
        }
      }
      let raw_pos = origin + inner_idx
      inner_idx = inner_idx + 1
      if wrap_at_end {
        let (_, wrapped) = div_mod_floor(raw_pos, n)
        return Some(items[wrapped])
      } else if raw_pos >= 0 && raw_pos < n {
        return Some(items[raw_pos])
      }
    }
    None
  })
}

///|
/// Expanding prefix accumulation stream (`[x0], [x0, x1], [x0, x1, x2], ...`).
pub fn[A] p_accumulation(items : Array[A], repeats? : Int = 1) -> Stream[A] {
  let n = items.length()
  if n == 0 || repeats == 0 {
    return Stream::new(() => None)
  }
  let mut prefix_len = 1
  let mut idx = 0
  let mut cycle = 0
  Stream::new(() => {
    if repeats >= 0 && cycle >= repeats {
      return None
    }
    let v = items[idx]
    idx = idx + 1
    if idx >= prefix_len {
      idx = 0
      prefix_len = prefix_len + 1
      if prefix_len > n {
        prefix_len = 1
        cycle = cycle + 1
      }
    }
    Some(v)
  })
}

///|
/// First-order discrete Markov chain stream (`Pmarkov`) driven by `SplitMix64`.
pub fn[A] p_markov(
  states : Array[A],
  transitions : Array[Array[Double]],
  start_index : Int,
  seed : UInt64,
  length? : Int = -1,
) -> Stream[A] raise StreamError {
  let n = states.length()
  if n == 0 || transitions.length() != n {
    raise InvalidParameter(
      message="p_markov requires non-empty states matching transition matrix rows",
    )
  }
  if start_index < 0 || start_index >= n {
    raise InvalidParameter(message="p_markov start_index out of range")
  }
  let cdfs : Array[Array[Double]] = []
  let totals : Array[Double] = []
  for r in 0..<n {
    let row = transitions[r]
    if row.length() != n {
      raise InvalidParameter(message="p_markov transition row length mismatch")
    }
    let row_cdf : Array[Double] = []
    let mut sum = 0.0
    for c in 0..<n {
      let w = row[c]
      if w.is_nan() || w.is_inf() || w < 0.0 {
        raise InvalidWeight(index=r * n + c, weight=w)
      }
      sum = sum + w
      row_cdf.push(sum)
    }
    if sum <= 0.0 {
      raise InvalidWeight(index=r, weight=0.0)
    }
    cdfs.push(row_cdf)
    totals.push(sum)
  }
  if length == 0 {
    return Stream::new(() => None)
  }
  let rng = @time.SplitMix64::new(seed)
  let mut cur = start_index
  let mut emitted = 0
  Stream::new(() => {
    if length >= 0 && emitted >= length {
      return None
    }
    let out = states[cur]
    emitted = emitted + 1
    let target = rng.next_unit() * totals[cur]
    let row_cdf = cdfs[cur]
    let mut next_state = n - 1
    for j in 0..<n {
      if target < row_cdf[j] {
        next_state = j
        break
      }
    }
    cur = next_state
    Some(out)
  })
}

///|
/// Decoupled time-based step sequence (`Pstep`): holds each item for its exact duration.
pub struct StepStream[A] {
  items : Array[A]
  durs : Array[Double]
  prefix : Array[Double]
  total_dur : Double
  repeats : Int
}

///|
/// Validates and constructs a `StepStream[A]` (`p_step`). Rejects non-positive durations.
pub fn[A] p_step(
  items : Array[A],
  durs : Array[Double],
  repeats? : Int = -1,
) -> StepStream[A] raise StreamError {
  let n = items.length()
  if n == 0 || n != durs.length() {
    raise InvalidSegmentShape(
      levels=n,
      durs=durs.length(),
      message="p_step requires non-empty items and equal-length durs",
    )
  }
  let prefix : Array[Double] = [0.0]
  let mut acc = 0.0
  for i in 0..<n {
    let d = durs[i]
    if d.is_nan() || d.is_inf() || d <= 0.0 {
      raise NonPositiveDuration(index=i, dur=d)
    }
    acc = acc + d
    prefix.push(acc)
  }
  { items: items.copy(), durs: durs.copy(), prefix, total_dur: acc, repeats }
}

///|
/// Returns the total single-period duration of `self`.
pub fn[A] StepStream::total_dur(self : StepStream[A]) -> Double {
  self.total_dur
}

///|
/// Evaluates the active item of the step sequence at time `t` (in beats/cycles).
pub fn[A] StepStream::eval_at(self : StepStream[A], t : Double) -> A? {
  if t.is_nan() || t < 0.0 || self.repeats == 0 {
    return None
  }
  if self.repeats > 0 && t >= self.total_dur * self.repeats.to_double() {
    return None
  }
  let periods = (t / self.total_dur).floor()
  let mut local_t = t - periods * self.total_dur
  if local_t < 0.0 {
    local_t = 0.0
  }
  let n = self.items.length()
  for i in 0..<n {
    if local_t < self.prefix[i + 1] {
      return Some(self.items[i])
    }
  }
  Some(self.items[n - 1])
}

///|
/// Samples `StepStream[A]` at uniform intervals `0, step_dur, 2*step_dur, ...`.
pub fn[A] StepStream::sample_stream(
  self : StepStream[A],
  step_dur : Double,
  count : Int,
) -> Stream[A] {
  if step_dur <= 0.0 || count <= 0 {
    return Stream::new(() => None)
  }
  let mut i = 0
  Stream::new(() => {
    if i >= count {
      return None
    }
    let t = i.to_double() * step_dur
    i = i + 1
    self.eval_at(t)
  })
}

///|
/// Converts a `StepStream[A]` into a periodic `@time.Pat[A]` over its total duration.
pub fn[A] StepStream::to_pat(self : StepStream[A]) -> @time.Pat[A] {
  let pairs : Array[(@time.Rat, @time.Pat[A])] = []
  for i in 0..<self.items.length() {
    let r = @time.Rat::from_double(self.durs[i]) catch { _ => @time.Rat::one() }
    pairs.push((r, @time.Pat::pure(self.items[i])))
  }
  let total_r = @time.Rat::from_double(self.total_dur) catch {
    _ => @time.Rat::one()
  }
  @time.Pat::timecat(pairs).slow(total_r)
}

///|
/// Continuous time-based breakpoint envelope stream (`Pseg`).
pub struct SegStream {
  levels : Array[Double]
  durs : Array[Double]
  curves : Array[CurveShape]
  prefix : Array[Double]
  total_dur : Double
  repeats : Int
}

///|
/// Validates and constructs a `SegStream` (`p_seg`).
/// Rejects negative/zero segment durations and mismatched array lengths.
pub fn p_seg(
  levels : Array[Double],
  durs : Array[Double],
  curves : Array[CurveShape],
  repeats? : Int = 1,
) -> SegStream raise StreamError {
  let m = durs.length()
  if m == 0 || levels.length() != m + 1 {
    raise InvalidSegmentShape(
      levels=levels.length(),
      durs=m,
      message="p_seg requires durs.length() > 0 and levels.length() == durs.length() + 1",
    )
  }
  if curves.length() != m && curves.length() != 1 {
    raise InvalidSegmentShape(
      levels=levels.length(),
      durs=m,
      message="p_seg curves length must equal durs.length() or 1",
    )
  }
  for lv in levels {
    if lv.is_nan() || lv.is_inf() {
      raise InvalidParameter(message="p_seg levels must be finite")
    }
  }
  let prefix : Array[Double] = [0.0]
  let mut acc = 0.0
  for i in 0..<m {
    let d = durs[i]
    if d.is_nan() || d.is_inf() || d <= 0.0 {
      raise NonPositiveDuration(index=i, dur=d)
    }
    acc = acc + d
    prefix.push(acc)
  }
  let expanded_curves : Array[CurveShape] = []
  for i in 0..<m {
    expanded_curves.push(if curves.length() == 1 { curves[0] } else { curves[i] })
  }
  {
    levels: levels.copy(),
    durs: durs.copy(),
    curves: expanded_curves,
    prefix,
    total_dur: acc,
    repeats,
  }
}

///|
/// Returns the total single-period duration of `self`.
pub fn SegStream::total_dur(self : SegStream) -> Double {
  self.total_dur
}

///|
/// Evaluates the continuous segment envelope at time `t`.
pub fn SegStream::eval_at(self : SegStream, t : Double) -> Double {
  let m = self.durs.length()
  if t.is_nan() || t <= 0.0 {
    return self.levels[0]
  }
  let local_t = if self.repeats < 0 {
    let periods = (t / self.total_dur).floor()
    t - periods * self.total_dur
  } else {
    let max_t = self.total_dur * self.repeats.to_double()
    if t >= max_t {
      return self.levels[m]
    }
    let periods = (t / self.total_dur).floor()
    t - periods * self.total_dur
  }
  for i in 0..<m {
    if local_t <= self.prefix[i + 1] {
      let u = (local_t - self.prefix[i]) / self.durs[i]
      return eval_curve(self.curves[i], self.levels[i], self.levels[i + 1], u)
    }
  }
  self.levels[m]
}

///|
/// Converts `SegStream` into a continuous signal `@time.Pat[Double]` (`Hap.whole = None`).
pub fn SegStream::to_signal(self : SegStream) -> @time.Pat[Double] {
  signal(t => self.eval_at(t.to_double()))
}

///|
/// Articulated timed event produced by `p_mono_artic`, `Spawner`, and `OmnPhrase`.
#derive(Debug, Eq)
pub(all) struct TimedControlEvent {
  onset : Double
  dur : Double
  sustain : Double
  portamento : Bool
  rearticulate : Bool
  controls : ControlMap
}

///|
/// Monophonic articulated stream compiler (`PmonoArtic`).
/// Marks `legato >= 1.0` events for portamento slur (`portamento = true`, `rearticulate = false`)
/// and `legato < 1.0` events for crisp re-articulation (`portamento = false`, `rearticulate = true`).
pub fn p_mono_artic(
  notes : Stream[Int],
  durs : Stream[Double],
  legatos : Stream[Double],
  velocities? : Stream[Double] = p_seq([0.8]),
  count? : Int = 64,
) -> Array[TimedControlEvent] raise StreamError {
  let out : Array[TimedControlEvent] = []
  let mut cursor = 0.0
  for i in 0..<count {
    match (notes.next(), durs.next(), legatos.next(), velocities.next()) {
      (Some(midi), Some(d), Some(leg), Some(vel)) => {
        if d.is_nan() || d.is_inf() || d <= 0.0 {
          raise NonPositiveDuration(index=i, dur=d)
        }
        let safe_leg = if leg.is_nan() || leg < 0.0 { 0.0 } else { leg }
        let is_slur = safe_leg >= 1.0
        let art = if is_slur {
          Articulation::Slurred(safe_leg)
        } else if safe_leg <= 0.5 {
          Articulation::Staccato(safe_leg)
        } else {
          Articulation::Normal
        }
        let controls = ControlMap::note(midi)
          .with_legato(safe_leg)
          .with_velocity(clamp_unit(vel))
          .with_articulation(art)
        out.push({
          onset: cursor,
          dur: d,
          sustain: d * safe_leg,
          portamento: is_slur,
          rearticulate: !is_slur,
          controls,
        })
        cursor = cursor + d
      }
      _ => break
    }
  }
  out
}

///|
/// Deterministic timeline spawner (`Pspawner`) supporting `par`, `seq`, and `wait`.
pub struct Spawner {
  mut now : Double
  events : Array[TimedControlEvent]
}

///|
/// Creates an empty `Spawner` positioned at time `0.0`.
pub fn Spawner::new() -> Spawner {
  { now: 0.0, events: [] }
}

///|
/// Returns the current spawner cursor time.
pub fn Spawner::now(self : Spawner) -> Double {
  self.now
}

///|
/// Spawns `events` in parallel at `self.now` without advancing the cursor.
pub fn Spawner::par(self : Spawner, events : Array[TimedControlEvent]) -> Unit {
  for ev in events {
    self.events.push({ ..ev, onset: self.now + ev.onset })
  }
}

///|
/// Spawns `events` at `self.now` and advances `self.now` by the phrase span.
pub fn Spawner::seq(self : Spawner, events : Array[TimedControlEvent]) -> Unit {
  let mut max_end = 0.0
  for ev in events {
    let end_t = ev.onset + ev.dur
    if end_t > max_end {
      max_end = end_t
    }
    self.events.push({ ..ev, onset: self.now + ev.onset })
  }
  self.now = self.now + max_end
}

///|
/// Advances `self.now` by `dt >= 0.0`. Rejects negative or non-finite `dt`.
pub fn Spawner::wait(self : Spawner, dt : Double) -> Unit raise StreamError {
  if dt.is_nan() || dt.is_inf() || dt < 0.0 {
    raise NonPositiveDuration(index=0, dur=dt)
  }
  self.now = self.now + dt
}

///|
/// Returns all spawned events sorted deterministically by `(onset, dur)`.
pub fn Spawner::collect(self : Spawner) -> Array[TimedControlEvent] {
  let out = self.events.copy()
  out.sort_by((a, b) => {
    if a.onset < b.onset {
      -1
    } else if a.onset > b.onset {
      1
    } else if a.dur < b.dur {
      -1
    } else if a.dur > b.dur {
      1
    } else {
      0
    }
  })
  out
}
