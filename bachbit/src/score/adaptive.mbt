///|
fn is_wildcard(state : String) -> Bool {
  state == "*" || state == "Any"
}

///|
fn matches_state(rule_state : String, actual : String) -> Bool {
  rule_state == actual || is_wildcard(rule_state)
}

///|
fn rule_specificity(rule : TransitionRule) -> Int {
  let mut score = 0
  if is_wildcard(rule.from_state) {
    score = score + 1
  }
  if is_wildcard(rule.to_state) {
    score = score + 1
  }
  score
}

///|
pub fn select_transition(
  graph : AdaptiveGraph,
  from_state : String,
  to_state : String,
) -> TransitionRule? {
  let mut best : TransitionRule? = None
  let mut best_spec = 3
  for i in 0..<graph.transitions.length() {
    let rule = graph.transitions[i]
    if matches_state(rule.from_state, from_state) &&
      matches_state(rule.to_state, to_state) {
      let spec = rule_specificity(rule)
      match best {
        None => {
          best = Some(rule)
          best_spec = spec
        }
        Some(prev) =>
          if rule.priority < prev.priority ||
            (rule.priority == prev.priority && spec < best_spec) {
            best = Some(rule)
            best_spec = spec
          }
      }
    }
  }
  best
}

///|
pub fn find_stinger(graph : AdaptiveGraph, stinger_id : String) -> Stinger? {
  for i in 0..<graph.stingers.length() {
    let st = graph.stingers[i]
    if st.id == stinger_id {
      return Some(st)
    }
  }
  None
}

///|
pub fn next_quant_boundary_frame(
  now_frame : Int64,
  cps : Double,
  beats_per_cycle : Int,
  sample_rate : Double,
  quant_beats : Double,
) -> Int64 {
  let safe_now = if now_frame < 0L { 0L } else { now_frame }
  if quant_beats <= 0.0 || cps <= 0.0 || beats_per_cycle <= 0 || sample_rate <= 0.0 {
    return safe_now
  }
  let grid_frames = quant_beats / beats_per_cycle.to_double() / cps * sample_rate
  if grid_frames <= 1.0 {
    return safe_now
  }
  let mut k = (safe_now.to_double() / grid_frames).floor().to_int64()
  if k < 0L {
    k = 0L
  }
  while (k.to_double() * grid_frames).round().to_int64() < safe_now {
    k = k + 1L
  }
  (k.to_double() * grid_frames).round().to_int64()
}

///|
pub fn schedule_stinger_onset(
  now_frame : Int64,
  boundary_frame : Int64,
  pickup_frames : Int64,
) -> Int64 {
  let safe_now = if now_frame < 0L { 0L } else { now_frame }
  let safe_pickup = if pickup_frames < 0L { 0L } else { pickup_frames }
  let target_boundary = if boundary_frame < safe_now {
    safe_now
  } else {
    boundary_frame
  }
  let onset = target_boundary - safe_pickup
  if onset >= safe_now {
    onset
  } else {
    safe_now
  }
}

///|
/// Computes `(pre_entry_onset, apex_boundary)` so a stinger with `pickup_frames`
/// lands its apex on the earliest reachable multiple of `grid_frames` at or after
/// `now_frame + pickup_frames`.
pub fn schedule_stinger_quantized(
  now_frame : Int64,
  grid_frames : Int64,
  pickup_frames : Int64,
) -> (Int64, Int64) {
  let safe_now = if now_frame < 0L { 0L } else { now_frame }
  let safe_pickup = if pickup_frames < 0L { 0L } else { pickup_frames }
  if grid_frames <= 0L {
    return (safe_now, safe_now + safe_pickup)
  }
  let earliest_apex = safe_now + safe_pickup
  let rem = earliest_apex % grid_frames
  let apex = if rem == 0L {
    earliest_apex
  } else {
    earliest_apex + (grid_frames - rem)
  }
  (apex - safe_pickup, apex)
}

///|
pub fn is_event_active_at_intensity(ev : EventV3, intensity : Double) -> Bool {
  if !is_finite(intensity) {
    return false
  }
  let clamped = if intensity < 0.0 {
    0.0
  } else if intensity > 1.0 {
    1.0
  } else {
    intensity
  }
  clamped >= ev.intensity_min && clamped <= ev.intensity_max
}

///|
pub fn track_intensity_gain(track : TrackV3, intensity : Double) -> Double {
  if track.muted || !is_finite(intensity) {
    return 0.0
  }
  let x = if intensity < 0.0 {
    0.0
  } else if intensity > 1.0 {
    1.0
  } else {
    intensity
  }
  if x > track.intensity_max {
    return 0.0
  }
  if track.intensity_min <= 0.0 {
    return track.gain
  }
  // Smoothstep window matching Walzer's 0.24 transition width centered at intensity_min
  let raw = (x - track.intensity_min + 0.12) / 0.24
  let u = if raw <= 0.0 {
    0.0
  } else if raw >= 1.0 {
    1.0
  } else {
    raw
  }
  let smooth = u * u * (3.0 - 2.0 * u)
  track.gain * smooth
}
