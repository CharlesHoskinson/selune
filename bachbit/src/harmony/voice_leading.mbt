///|
#derive(Debug, Eq)
pub(all) struct VoiceLeadConfig {
  min_midi : Int32
  max_midi : Int32
  voices : Int32
  low_interval_limit_midi : Int32
  parallel_perfect_penalty : Int32
  leap_penalty_threshold : Int32
  leap_penalty_weight : Int32
  range_center_midi : Int32
}

///|
pub fn VoiceLeadConfig::default(
  min_midi~ : Int32 = 48,
  max_midi~ : Int32 = 84,
  voices~ : Int32 = 4,
) -> VoiceLeadConfig {
  let center = (min_midi + max_midi) / 2
  {
    min_midi,
    max_midi,
    voices,
    low_interval_limit_midi: 52,
    parallel_perfect_penalty: 18,
    leap_penalty_threshold: 7,
    leap_penalty_weight: 2,
    range_center_midi: center,
  }
}

///|
fn i32_abs(x : Int32) -> Int32 {
  if x < 0 {
    -x
  } else {
    x
  }
}

///|
fn voicing_equal(a : Array[Int32], b : Array[Int32]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      return false
    }
  }
  true
}

///|
fn is_strictly_ascending_in_range(
  v : Array[Int32],
  min_midi : Int32,
  max_midi : Int32,
) -> Bool {
  if v.length() == 0 {
    return false
  }
  if v[0] < min_midi || v[v.length() - 1] > max_midi {
    return false
  }
  for i = 1; i < v.length(); i = i + 1 {
    if v[i] <= v[i - 1] {
      return false
    }
  }
  true
}

///|
fn select_chord_pcs(chord : ChordSymbol, target_voices : Int32) -> Array[Int32] {
  let pcs : Array[Int32] = []
  let mut idx = 0
  // Preserve chord pitch classes up to target_voices (prioritizing root, 3rd, 7th, 5th, tensions)
  while idx < chord.pitch_classes.length() && pcs.length() < target_voices {
    pcs.push(chord.pitch_classes[idx])
    idx = idx + 1
  }
  if pcs.length() == 0 {
    pcs.push(chord.root_pc)
  }
  pcs
}

///|
fn build_stacked_from_rotation(
  pcs : Array[Int32],
  rot : Int32,
  target_voices : Int32,
) -> Array[Int32] {
  let n = pcs.length()
  let out : Array[Int32] = []
  let first_pc = pcs[mod_pos(rot, n)]
  out.push(first_pc)
  for k = 1; k < target_voices; k = k + 1 {
    let pc = pcs[mod_pos(rot + k, n)]
    let prev = out[out.length() - 1]
    let next_note = prev + 1 + mod_pos(pc - prev - 1, 12)
    out.push(next_note)
  }
  out
}

///|
fn apply_drop2(v : Array[Int32]) -> Array[Int32]? {
  let n = v.length()
  if n < 4 {
    return None
  }
  let dropped = v[n - 2] - 12
  for x in v {
    if x == dropped {
      return None
    }
  }
  let res : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    if i == n - 2 {
      res.push(dropped)
    } else {
      res.push(v[i])
    }
  }
  res.sort_by((a, b) => a - b)
  Some(res)
}

///|
fn apply_drop3(v : Array[Int32]) -> Array[Int32]? {
  let n = v.length()
  if n < 4 {
    return None
  }
  let dropped = v[n - 3] - 12
  for x in v {
    if x == dropped {
      return None
    }
  }
  let res : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    if i == n - 3 {
      res.push(dropped)
    } else {
      res.push(v[i])
    }
  }
  res.sort_by((a, b) => a - b)
  Some(res)
}

///|
fn push_unique_voicing(
  candidates : Array[Array[Int32]],
  v : Array[Int32],
  min_midi : Int32,
  max_midi : Int32,
) -> Unit {
  if !is_strictly_ascending_in_range(v, min_midi, max_midi) {
    return
  }
  for existing in candidates {
    if voicing_equal(existing, v) {
      return
    }
  }
  candidates.push(v)
}

///|
fn add_octave_shifts(
  candidates : Array[Array[Int32]],
  shape : Array[Int32],
  min_midi : Int32,
  max_midi : Int32,
) -> Unit {
  if shape.length() == 0 {
    return
  }
  let span = shape[shape.length() - 1] - shape[0]
  if span > max_midi - min_midi {
    return
  }
  let first_shift = floor_div(min_midi - shape[0] + 11, 12) * 12
  let mut shift = first_shift
  while shape[shape.length() - 1] + shift <= max_midi {
    let shifted : Array[Int32] = []
    for x in shape {
      shifted.push(x + shift)
    }
    push_unique_voicing(candidates, shifted, min_midi, max_midi)
    shift = shift + 12
  }
}

///|
pub fn generate_candidate_voicings(
  chord : ChordSymbol,
  cfg : VoiceLeadConfig,
) -> Array[Array[Int32]] {
  let target_voices = if cfg.voices < 1 { 1 } else { cfg.voices }
  let pcs = select_chord_pcs(chord, target_voices)
  let candidates : Array[Array[Int32]] = []
  // Slash-bass anchored voicings first when a slash bass is specified
  match chord.bass_pc {
    Some(bpc) => {
      let upper_pcs : Array[Int32] = []
      for pc in pcs {
        if pc != bpc {
          upper_pcs.push(pc)
        }
      }
      if upper_pcs.length() == 0 {
        upper_pcs.push(chord.root_pc)
      }
      for rot = 0; rot < upper_pcs.length(); rot = rot + 1 {
        let shape : Array[Int32] = [bpc]
        for k = 0; k < target_voices - 1; k = k + 1 {
          let pc = upper_pcs[mod_pos(rot + k, upper_pcs.length())]
          let prev = shape[shape.length() - 1]
          let min_gap = if k == 0 { 5 } else { 1 }
          let nxt = prev + min_gap + mod_pos(pc - prev - min_gap, 12)
          shape.push(nxt)
        }
        add_octave_shifts(candidates, shape, cfg.min_midi, cfg.max_midi)
      }
    }
    None => ()
  }
  // Close inversions, drop-2, and drop-3 across all octave placements in range
  for rot = 0; rot < pcs.length(); rot = rot + 1 {
    let close = build_stacked_from_rotation(pcs, rot, target_voices)
    add_octave_shifts(candidates, close, cfg.min_midi, cfg.max_midi)
    match apply_drop2(close) {
      Some(d2) => add_octave_shifts(candidates, d2, cfg.min_midi, cfg.max_midi)
      None => ()
    }
    match apply_drop3(close) {
      Some(d3) => add_octave_shifts(candidates, d3, cfg.min_midi, cfg.max_midi)
      None => ()
    }
  }
  // Fallback if range is extremely tight: construct minimal strictly ascending chord-tone stack
  if candidates.length() == 0 {
    let fallback : Array[Int32] = []
    let mut cur = cfg.min_midi + mod_pos(chord.root_pc - cfg.min_midi, 12)
    for k = 0; k < target_voices; k = k + 1 {
      let pc = pcs[mod_pos(k, pcs.length())]
      if k > 0 {
        cur = cur + 1 + mod_pos(pc - cur - 1, 12)
      }
      let clamped = if cur > cfg.max_midi { cfg.max_midi } else { cur }
      fallback.push(clamped)
    }
    candidates.push(fallback)
  }
  candidates
}

///|
fn low_interval_penalty(v : Array[Int32], cfg : VoiceLeadConfig) -> Int32 {
  let mut pen : Int32 = 0
  for i = 0; i + 1 < v.length(); i = i + 1 {
    let lo = v[i]
    let gap = v[i + 1] - lo
    if lo < cfg.low_interval_limit_midi && gap < 5 {
      // Penalize muddy low intervals (2nds/3rds below E3)
      pen = pen + 20
    } else if lo < cfg.low_interval_limit_midi - 7 && gap < 7 {
      // Penalize close 4ths/tritones below A2
      pen = pen + 12
    }
  }
  pen
}

///|
fn initial_voicing_cost(
  v : Array[Int32],
  chord : ChordSymbol,
  cfg : VoiceLeadConfig,
) -> Int32 {
  let mut sum : Int32 = 0
  for x in v {
    sum = sum + x
  }
  let mean = sum / v.length()
  let mut cost = i32_abs(mean - cfg.range_center_midi) +
    low_interval_penalty(v, cfg)
  // Slight preference for bass note matching slash bass or chord root
  match chord.bass_pc {
    Some(bpc) => if mod_pos(v[0], 12) != bpc { cost = cost + 12 }
    None => if mod_pos(v[0], 12) != chord.root_pc { cost = cost + 2 }
  }
  cost
}

///|
/// Tymoczko orbifold L1 non-crossing voice-leading cost plus contrapuntal penalties.
pub fn voice_leading_cost(
  prev : Array[Int32],
  next : Array[Int32],
  cfg : VoiceLeadConfig,
) -> Int32 {
  let n = if prev.length() < next.length() {
    prev.length()
  } else {
    next.length()
  }
  let mut cost : Int32 = 0
  // 1. Tymoczko L1 voice motion + leap penalty
  for i = 0; i < n; i = i + 1 {
    let d = i32_abs(next[i] - prev[i])
    cost = cost + d
    if d > cfg.leap_penalty_threshold {
      cost = cost + (d - cfg.leap_penalty_threshold) * cfg.leap_penalty_weight
    }
  }
  // 2. Parallel perfect fifths and octaves penalty
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      let iv_prev = mod_pos(prev[j] - prev[i], 12)
      let iv_next = mod_pos(next[j] - next[i], 12)
      if (iv_prev == 0 && iv_next == 0) || (iv_prev == 7 && iv_next == 7) {
        let di = next[i] - prev[i]
        let dj = next[j] - prev[j]
        if (di > 0 && dj > 0) || (di < 0 && dj < 0) {
          cost = cost + cfg.parallel_perfect_penalty
        }
      }
    }
  }
  // 3. Low-interval limit penalty on destination voicing
  cost = cost + low_interval_penalty(next, cfg)
  // 4. Contrary outer-voice motion preference (bounded non-negative)
  if n >= 2 {
    let d_bass = next[0] - prev[0]
    let d_top = next[n - 1] - prev[n - 1]
    if (d_bass > 0 && d_top > 0) || (d_bass < 0 && d_top < 0) {
      cost = cost + 2
    }
  }
  cost
}

///|
pub fn voice_progression_with_config(
  chords : Array[ChordSymbol],
  cfg : VoiceLeadConfig,
) -> Array[Array[Int32]] {
  let t_len = chords.length()
  if t_len == 0 {
    return []
  }
  let cand_table : Array[Array[Array[Int32]]] = []
  for chord in chords {
    cand_table.push(generate_candidate_voicings(chord, cfg))
  }
  let inf_cost : Int32 = 1000000000
  let dp_costs : Array[FixedArray[Int32]] = []
  let dp_prev : Array[FixedArray[Int32]] = []
  // Step 0 initialization
  let k0 = cand_table[0].length()
  let c0 = FixedArray::makei(k0, i => {
    initial_voicing_cost(cand_table[0][i], chords[0], cfg)
  })
  let p0 = FixedArray::make(k0, -1)
  dp_costs.push(c0)
  dp_prev.push(p0)
  // Forward Viterbi DP transitions
  for t = 1; t < t_len; t = t + 1 {
    let prev_cands = cand_table[t - 1]
    let cur_cands = cand_table[t]
    let kt = cur_cands.length()
    let ct = FixedArray::make(kt, inf_cost)
    let pt = FixedArray::make(kt, 0)
    for j = 0; j < kt; j = j + 1 {
      let mut best_cost = inf_cost
      let mut best_prev : Int32 = 0
      let bass_pen = match chords[t].bass_pc {
        Some(bpc) => if mod_pos(cur_cands[j][0], 12) != bpc { 12 } else { 0 }
        None => 0
      }
      for i = 0; i < prev_cands.length(); i = i + 1 {
        let total = dp_costs[t - 1][i] +
          voice_leading_cost(prev_cands[i], cur_cands[j], cfg) +
          bass_pen
        if total < best_cost {
          best_cost = total
          best_prev = i
        }
      }
      ct[j] = best_cost
      pt[j] = best_prev
    }
    dp_costs.push(ct)
    dp_prev.push(pt)
  }
  // Backtrack globally optimal trajectory
  let last_costs = dp_costs[t_len - 1]
  let mut best_last : Int32 = 0
  let mut best_last_cost = last_costs[0]
  for j = 1; j < last_costs.length(); j = j + 1 {
    if last_costs[j] < best_last_cost {
      best_last_cost = last_costs[j]
      best_last = j
    }
  }
  let chosen_idx = FixedArray::make(t_len, 0)
  chosen_idx[t_len - 1] = best_last
  for t = t_len - 1; t > 0; t = t - 1 {
    chosen_idx[t - 1] = dp_prev[t][chosen_idx[t]]
  }
  let result : Array[Array[Int32]] = []
  for t = 0; t < t_len; t = t + 1 {
    result.push(cand_table[t][chosen_idx[t]])
  }
  result
}

///|
pub fn voice_progression(
  chords : Array[ChordSymbol],
  min_midi~ : Int32 = 48,
  max_midi~ : Int32 = 84,
  voices~ : Int32 = 4,
) -> Array[Array[Int32]] {
  let cfg = VoiceLeadConfig::default(min_midi~, max_midi~, voices~)
  voice_progression_with_config(chords, cfg)
}

///|
pub fn voice_chord_names(
  symbols : Array[String],
  min_midi~ : Int32 = 48,
  max_midi~ : Int32 = 84,
  voices~ : Int32 = 4,
) -> Array[Array[Int32]] raise HarmonyError {
  let chords : Array[ChordSymbol] = []
  for s in symbols {
    chords.push(parse_chord_symbol(s))
  }
  voice_progression(chords, min_midi~, max_midi~, voices~)
}
