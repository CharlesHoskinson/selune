///|
#derive(Debug, Eq)
pub(all) enum DepthPlane {
  SubDry
  Foreground
  Midground
  Background
}

///|
/// Default spatial staging parameters `(predelay_ms, air_lpf_hz, hall_send, width)`
/// enforcing ITDG depth ordering `Foreground > Midground > Background` and dry mono `SubDry`.
pub fn depth_plane_defaults(
  p : DepthPlane,
) -> (Double, Double, Double, Double) {
  match p {
    SubDry => (0.0, 20000.0, 0.0, 0.0)
    Foreground => (38.0, 18000.0, 0.10, 0.65)
    Midground => (18.0, 8500.0, 0.28, 1.05)
    Background => (4.0, 4200.0, 0.65, 1.32)
  }
}

///|
pub fn DepthPlane::defaults(
  self : DepthPlane,
) -> (Double, Double, Double, Double) {
  depth_plane_defaults(self)
}

///|
#derive(Debug, Eq)
pub(all) enum TempoCurveKind {
  Step
  Linear
  Smooth
  Exp
}

///|
#derive(Debug, Eq)
pub(all) struct TempoSegment {
  start_beat : Double
  end_beat : Double
  start_bpm : Double
  end_bpm : Double
  kind : TempoCurveKind
}

///|
#derive(Debug, Eq)
pub(all) struct TempoMap {
  segments : Array[TempoSegment]
  default_bpm : Double
}

///|
pub fn TempoMap::constant(bpm : Double) -> TempoMap {
  { segments: [], default_bpm: bpm }
}

///|
fn safe_bpm(bpm : Double) -> Double {
  if !is_finite(bpm) || bpm <= 0.0 {
    120.0
  } else if bpm < 1.0 {
    1.0
  } else if bpm > 1000.0 {
    1000.0
  } else {
    bpm
  }
}

///|
fn eval_tempo_segment(seg : TempoSegment, beat : Double) -> Double {
  let b0 = safe_bpm(seg.start_bpm)
  let b1 = safe_bpm(seg.end_bpm)
  let span = seg.end_beat - seg.start_beat
  if span <= 0.0 {
    return b1
  }
  let raw_u = (beat - seg.start_beat) / span
  let u = if raw_u <= 0.0 {
    0.0
  } else if raw_u >= 1.0 {
    1.0
  } else {
    raw_u
  }
  match seg.kind {
    Step => if u < 1.0 { b0 } else { b1 }
    Linear => b0 + (b1 - b0) * u
    Smooth => {
      let s = u * u * (3.0 - 2.0 * u)
      b0 + (b1 - b0) * s
    }
    Exp => b0 * @math.pow(b1 / b0, u)
  }
}

///|
fn sorted_valid_segments(segments : Array[TempoSegment]) -> Array[TempoSegment] {
  let out : Array[TempoSegment] = []
  for i in 0..<segments.length() {
    let s = segments[i]
    if is_finite(s.start_beat) &&
      is_finite(s.end_beat) &&
      s.end_beat >= s.start_beat {
      out.push(s)
    }
  }
  // Stable insertion sort by (start_beat, end_beat) — TempoMaps have few segments
  for i in 1..<out.length() {
    let key = out[i]
    let mut j = i
    while j > 0 &&
          (
            out[j - 1].start_beat > key.start_beat ||
            (
              out[j - 1].start_beat == key.start_beat &&
              out[j - 1].end_beat > key.end_beat
            )
          ) {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[j] = key
  }
  out
}

///|
pub fn TempoMap::bpm_at(self : TempoMap, beat : Double) -> Double {
  let base_bpm = safe_bpm(self.default_bpm)
  if !is_finite(beat) || self.segments.length() == 0 {
    return base_bpm
  }
  let segs = sorted_valid_segments(self.segments)
  let n = segs.length()
  if n == 0 || beat < segs[0].start_beat {
    return base_bpm
  }
  let mut held_bpm = base_bpm
  for i in 0..<n {
    let seg = segs[i]
    if beat < seg.start_beat {
      return held_bpm
    }
    if seg.end_beat > seg.start_beat && beat < seg.end_beat {
      return eval_tempo_segment(seg, beat)
    }
    held_bpm = safe_bpm(seg.end_bpm)
  }
  held_bpm
}

///|
fn simpson_segment_seconds(
  seg : TempoSegment,
  a : Double,
  b : Double,
) -> Double {
  let span = b - a
  if span <= 0.0 {
    return 0.0
  }
  let b0 = safe_bpm(seg.start_bpm)
  let b1 = safe_bpm(seg.end_bpm)
  match seg.kind {
    Step => span * (60.0 / b0)
    _ => {
      if b0 == b1 {
        return span * (60.0 / b0)
      }
      // Composite Simpson's rule with 64 even subintervals over smooth [a, b]
      let panels = 64
      let h = span / panels.to_double()
      let mut sum = 60.0 / eval_tempo_segment(seg, a) +
        60.0 / eval_tempo_segment(seg, b)
      for k in 1..<panels {
        let x = a + k.to_double() * h
        let w = if k % 2 == 1 { 4.0 } else { 2.0 }
        sum = sum + w * (60.0 / eval_tempo_segment(seg, x))
      }
      sum * h / 3.0
    }
  }
}

///|
fn integrate_beats_positive(
  segs : Array[TempoSegment],
  default_bpm : Double,
  lo : Double,
  hi : Double,
) -> Double {
  if hi <= lo {
    return 0.0
  }
  let base_bpm = safe_bpm(default_bpm)
  let n = segs.length()
  if n == 0 {
    return (hi - lo) * (60.0 / base_bpm)
  }
  let mut cur = lo
  let mut total_sec = 0.0
  let mut held_bpm = base_bpm
  for i in 0..<n {
    let seg = segs[i]
    if seg.end_beat <= cur {
      held_bpm = safe_bpm(seg.end_bpm)
      continue
    }
    if cur >= hi {
      break
    }
    if seg.start_beat > cur {
      let gap_end = if seg.start_beat < hi { seg.start_beat } else { hi }
      total_sec = total_sec + (gap_end - cur) * (60.0 / held_bpm)
      cur = gap_end
      if cur >= hi {
        break
      }
    }
    if seg.end_beat > seg.start_beat && cur < seg.end_beat {
      let seg_end = if seg.end_beat < hi { seg.end_beat } else { hi }
      total_sec = total_sec + simpson_segment_seconds(seg, cur, seg_end)
      cur = seg_end
    }
    if cur >= seg.end_beat {
      held_bpm = safe_bpm(seg.end_bpm)
    }
  }
  if cur < hi {
    total_sec = total_sec + (hi - cur) * (60.0 / held_bpm)
  }
  total_sec
}

///|
/// Strictly monotonic numerical integration of `60 / bpm(b)` from beat `0.0` to `beat`.
pub fn TempoMap::beat_to_sec(self : TempoMap, beat : Double) -> Double {
  if !is_finite(beat) || beat == 0.0 {
    return 0.0
  }
  let segs = sorted_valid_segments(self.segments)
  if beat > 0.0 {
    integrate_beats_positive(segs, self.default_bpm, 0.0, beat)
  } else {
    // Negative beats integrate symmetrically backwards using default_bpm (or earlier segments)
    -integrate_beats_positive(segs, self.default_bpm, beat, 0.0)
  }
}

///|
/// Binary search inverse of `TempoMap::beat_to_sec`, accurate within `< 1e-10` beats.
pub fn TempoMap::sec_to_beat(self : TempoMap, sec : Double) -> Double {
  if !is_finite(sec) || sec == 0.0 {
    return 0.0
  }
  let segs = sorted_valid_segments(self.segments)
  let base_bpm = safe_bpm(self.default_bpm)
  let target = sec.abs()
  let sign = if sec < 0.0 { -1.0 } else { 1.0 }
  let eval = fn(b : Double) -> Double {
    if sign > 0.0 {
      integrate_beats_positive(segs, base_bpm, 0.0, b)
    } else {
      integrate_beats_positive(segs, base_bpm, -b, 0.0)
    }
  }
  let mut lo = 0.0
  let mut hi = target * (base_bpm / 60.0)
  if hi < 1.0 {
    hi = 1.0
  }
  let mut expand = 0
  while eval(hi) < target && expand < 64 {
    lo = hi
    hi = hi * 2.0
    expand = expand + 1
  }
  for _ in 0..<80 {
    let mid = 0.5 * (lo + hi)
    if eval(mid) < target {
      lo = mid
    } else {
      hi = mid
    }
  }
  sign * (0.5 * (lo + hi))
}

///|
#derive(Debug, Eq)
pub(all) struct SectionArc {
  name : String
  start_bar : Int
  end_bar : Int
  target_lufs : Double
  target_tension : Double
  target_novelty : Double
  width_start : Double
  width_end : Double
  pre_breath_beats : Double
  is_climax : Bool
}

///|
pub fn SectionArc::default(
  name~ : String,
  start_bar~ : Int,
  end_bar~ : Int,
) -> SectionArc {
  {
    name,
    start_bar,
    end_bar,
    target_lufs: -14.0,
    target_tension: 0.5,
    target_novelty: 0.382,
    width_start: 0.85,
    width_end: 1.0,
    pre_breath_beats: 0.0,
    is_climax: false,
  }
}

///|
pub fn SectionArc::width_at(self : SectionArc, bar_pos : Double) -> Double {
  let span = (self.end_bar - self.start_bar).to_double()
  if !is_finite(bar_pos) || span <= 0.0 {
    return self.width_start
  }
  let raw_u = (bar_pos - self.start_bar.to_double()) / span
  let u = if raw_u <= 0.0 {
    0.0
  } else if raw_u >= 1.0 {
    1.0
  } else {
    raw_u
  }
  self.width_start + (self.width_end - self.width_start) * u
}

///|
/// Safe finite evaluator for `AutoCurve` breakpoints with clamping outside range.
pub fn eval_auto_curve(curve : AutoCurve, pos : Double) -> Double {
  let n = curve.breakpoints.length()
  if n == 0 {
    return 0.0
  }
  let safe_val = fn(v : Double) -> Double { if is_finite(v) { v } else { 0.0 } }
  let first = curve.breakpoints[0]
  if !is_finite(pos) || pos <= first.time_cycles || n == 1 {
    return safe_val(first.value)
  }
  let last = curve.breakpoints[n - 1]
  if pos >= last.time_cycles {
    return safe_val(last.value)
  }
  let raw = curve.eval_at(pos)
  safe_val(raw)
}

///|
/// Ergonomic builder for an `AutoCurve` from `(time_cycles, value)` pairs with a uniform `CurveKind`.
pub fn make_auto_curve(
  param : String,
  points : Array[(Double, Double)],
  curve? : CurveKind = Linear,
) -> AutoCurve {
  let breakpoints : Array[AutoBreakpoint] = []
  for i in 0..<points.length() {
    let (t, v) = points[i]
    breakpoints.push({ time_cycles: t, value: v, curve })
  }
  { target_param: param, breakpoints }
}

///|
/// Builder for an `AutoCurve` with per-breakpoint `CurveKind`.
pub fn make_auto_curve_typed(
  param : String,
  points : Array[(Double, Double, CurveKind)],
) -> AutoCurve {
  let breakpoints : Array[AutoBreakpoint] = []
  for i in 0..<points.length() {
    let (t, v, k) = points[i]
    breakpoints.push({ time_cycles: t, value: v, curve: k })
  }
  { target_param: param, breakpoints }
}

///|
#derive(Debug, Eq)
pub(all) struct ExpressiveMeta {
  tempo_map : TempoMap?
  section_arcs : Array[SectionArc]
  track_planes : Array[(Int, DepthPlane)]
  track_macros : Array[(Int, Array[AutoCurve])]
}

///|
pub fn ExpressiveMeta::empty() -> ExpressiveMeta {
  { tempo_map: None, section_arcs: [], track_planes: [], track_macros: [] }
}

///|
pub fn ExpressiveMeta::plane_for_track(
  self : ExpressiveMeta,
  track_id : Int,
) -> DepthPlane {
  for i in 0..<self.track_planes.length() {
    let (tid, plane) = self.track_planes[i]
    if tid == track_id {
      return plane
    }
  }
  Midground
}

///|
pub fn ExpressiveMeta::macros_for_track(
  self : ExpressiveMeta,
  track_id : Int,
) -> Array[AutoCurve] {
  for i in 0..<self.track_macros.length() {
    let (tid, curves) = self.track_macros[i]
    if tid == track_id {
      return curves
    }
  }
  []
}

///|
pub fn ExpressiveMeta::section_at_bar(
  self : ExpressiveMeta,
  bar : Int,
) -> SectionArc? {
  for i in 0..<self.section_arcs.length() {
    let sec = self.section_arcs[i]
    if bar >= sec.start_bar && bar < sec.end_bar {
      return Some(sec)
    }
  }
  None
}

///|
pub fn validate_expressive_meta(
  meta : ExpressiveMeta,
) -> Unit raise ScoreValidationError {
  match meta.tempo_map {
    None => ()
    Some(tm) => {
      check_range("expressive.tempo_map.default_bpm", tm.default_bpm, 1.0, 1000.0)
      for i in 0..<tm.segments.length() {
        let s = tm.segments[i]
        let p = "expressive.tempo_map.segments[\{i}]"
        check_finite("\{p}.start_beat", s.start_beat)
        check_finite("\{p}.end_beat", s.end_beat)
        if s.end_beat < s.start_beat {
          raise NonMonotonicAutomation(
            path="\{p}.end_beat",
            index=i,
            prev=s.start_beat,
            curr=s.end_beat,
          )
        }
        check_range("\{p}.start_bpm", s.start_bpm, 1.0, 1000.0)
        check_range("\{p}.end_bpm", s.end_bpm, 1.0, 1000.0)
      }
    }
  }
  for i in 0..<meta.section_arcs.length() {
    let arc = meta.section_arcs[i]
    let p = "expressive.section_arcs[\{i}]"
    if arc.name.length() == 0 {
      raise InvalidAdaptiveRule(path="\{p}.name", reason="empty section name")
    }
    if arc.end_bar <= arc.start_bar {
      raise InvalidAdaptiveRule(
        path="\{p}.end_bar",
        reason="section end_bar must exceed start_bar",
      )
    }
    check_range("\{p}.target_lufs", arc.target_lufs, -60.0, 0.0)
    check_range("\{p}.target_tension", arc.target_tension, 0.0, 1.0)
    check_range("\{p}.target_novelty", arc.target_novelty, 0.0, 1.0)
    check_range("\{p}.width_start", arc.width_start, 0.0, 2.0)
    check_range("\{p}.width_end", arc.width_end, 0.0, 2.0)
    check_range("\{p}.pre_breath_beats", arc.pre_breath_beats, 0.0, 16.0)
  }
  for i in 0..<meta.track_macros.length() {
    let (tid, curves) = meta.track_macros[i]
    if tid < 0 {
      raise InvalidReference(
        path="expressive.track_macros[\{i}].track_id",
        index=tid,
        count=MAX_TRACKS,
      )
    }
    for j in 0..<curves.length() {
      validate_curve(curves[j], "expressive.track_macros[\{i}][\{j}]")
    }
  }
}
