///|
/// Elaine Chew Spiral Array Tonal Tension (Cloud Diameter, Cloud Momentum, Tensile Strain),
/// Polyphonic Counterpoint Hygiene (Parallel P5/P8 & Contrary Motion), and
/// Longuet-Higgins & Lee / Witek Syncopation + Humanization Metrics (`BB2-016`).

///|
const SPIRAL_RADIUS : Double = 1.0

///|
const SPIRAL_HEIGHT : Double = 0.4

///|
const SPIRAL_W0 : Double = 0.536

///|
const SPIRAL_W1 : Double = 0.274

///|
const SPIRAL_W2 : Double = 0.190

///|
const SPIRAL_ALPHA : Double = 0.75

///|
const SPIRAL_BETA : Double = 0.75

///|
/// Tonal tension arc, voice-leading counterpoint hygiene, and rhythmic groove metrics.
#derive(Debug, Eq)
pub(all) struct TonalGrooveMetrics {
  tensile_strain_range : Double
  mean_cloud_momentum : Double
  cadential_release_ratio : Double
  mean_cloud_diameter : Double
  parallel_p5_p8_rate : Double
  parallel_p5_p8_count : Int32
  contrary_motion_ratio : Double
  syncopation_index : Double
  velocity_std : Double
  dur_ratio_std : Double
}

///|
/// Maps chromatic pitch class `0..11` (C..B) onto Elaine Chew's line-of-fifths index `[-6, 5]`.
fn pc_to_fifths_index(pc : Int32) -> Int32 {
  match pc {
    0 => 0
    1 => -5
    2 => 2
    3 => -3
    4 => 4
    5 => -1
    6 => -6
    7 => 1
    8 => -4
    9 => 3
    10 => -2
    _ => 5
  }
}

///|
/// Maps line-of-fifths pitch index `k` onto 3D Spiral Array coordinates `(x, y, z)`.
fn spiral_pitch_pos(k : Int32) -> (Double, Double, Double) {
  let rem = k % 4
  let c = if rem < 0 { rem + 4 } else { rem }
  let x = if c == 1 {
    SPIRAL_RADIUS
  } else if c == 3 {
    -SPIRAL_RADIUS
  } else {
    0.0
  }
  let y = if c == 0 {
    SPIRAL_RADIUS
  } else if c == 2 {
    -SPIRAL_RADIUS
  } else {
    0.0
  }
  (x, y, k.to_double() * SPIRAL_HEIGHT)
}

///|
fn vec3_dist(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
) -> Double {
  let (ax, ay, az) = a
  let (bx, by, bz) = b
  let dx = ax - bx
  let dy = ay - by
  let dz = az - bz
  (dx * dx + dy * dy + dz * dz).sqrt()
}

///|
fn vec3_blend3(
  w0 : Double,
  p0 : (Double, Double, Double),
  w1 : Double,
  p1 : (Double, Double, Double),
  w2 : Double,
  p2 : (Double, Double, Double),
) -> (Double, Double, Double) {
  let (x0, y0, z0) = p0
  let (x1, y1, z1) = p1
  let (x2, y2, z2) = p2
  (
    w0 * x0 + w1 * x1 + w2 * x2,
    w0 * y0 + w1 * y1 + w2 * y2,
    w0 * z0 + w1 * z1 + w2 * z2,
  )
}

///|
fn spiral_major_triad(root_k : Int32) -> (Double, Double, Double) {
  vec3_blend3(
    SPIRAL_W0,
    spiral_pitch_pos(root_k),
    SPIRAL_W1,
    spiral_pitch_pos(root_k + 1),
    SPIRAL_W2,
    spiral_pitch_pos(root_k + 4),
  )
}

///|
fn spiral_minor_triad(root_k : Int32) -> (Double, Double, Double) {
  vec3_blend3(
    SPIRAL_W0,
    spiral_pitch_pos(root_k),
    SPIRAL_W1,
    spiral_pitch_pos(root_k + 1),
    SPIRAL_W2,
    spiral_pitch_pos(root_k - 3),
  )
}

///|
fn spiral_major_key(key_k : Int32) -> (Double, Double, Double) {
  vec3_blend3(
    SPIRAL_W0,
    spiral_major_triad(key_k),
    SPIRAL_W1,
    spiral_major_triad(key_k + 1),
    SPIRAL_W2,
    spiral_major_triad(key_k - 1),
  )
}

///|
fn spiral_minor_key(key_k : Int32) -> (Double, Double, Double) {
  let dom_maj = spiral_major_triad(key_k + 1)
  let dom_min = spiral_minor_triad(key_k + 1)
  let sub_min = spiral_minor_triad(key_k - 1)
  let sub_maj = spiral_major_triad(key_k - 1)
  let dom = (
    SPIRAL_ALPHA * dom_maj.0 + (1.0 - SPIRAL_ALPHA) * dom_min.0,
    SPIRAL_ALPHA * dom_maj.1 + (1.0 - SPIRAL_ALPHA) * dom_min.1,
    SPIRAL_ALPHA * dom_maj.2 + (1.0 - SPIRAL_ALPHA) * dom_min.2,
  )
  let sub = (
    SPIRAL_BETA * sub_min.0 + (1.0 - SPIRAL_BETA) * sub_maj.0,
    SPIRAL_BETA * sub_min.1 + (1.0 - SPIRAL_BETA) * sub_maj.1,
    SPIRAL_BETA * sub_min.2 + (1.0 - SPIRAL_BETA) * sub_maj.2,
  )
  vec3_blend3(
    SPIRAL_W0,
    spiral_minor_triad(key_k),
    SPIRAL_W1,
    dom,
    SPIRAL_W2,
    sub,
  )
}

///|
/// Estimates the global Spiral Array key centroid nearest to the piece's overall Center of Effect.
fn estimate_spiral_key_pos(
  ce_piece : (Double, Double, Double),
) -> (Double, Double, Double) {
  let mut best_pos = spiral_major_key(0)
  let mut best_dist = 1.0e9
  for k = -6; k <= 5; k = k + 1 {
    let maj = spiral_major_key(k)
    let dmaj = vec3_dist(ce_piece, maj)
    if dmaj < best_dist {
      best_dist = dmaj
      best_pos = maj
    }
    let min = spiral_minor_key(k)
    let dmin = vec3_dist(ce_piece, min)
    if dmin < best_dist {
      best_dist = dmin
      best_pos = min
    }
  }
  best_pos
}

///|
/// Longuet-Higgins & Lee (1984) 4/4 16th-note metric weight hierarchy (`0` downbeat .. `-4` 16th).
fn lhl_metric_weight(step16 : Int32) -> Int32 {
  let s = step16 % 16
  let idx = if s < 0 { s + 16 } else { s }
  match idx {
    0 => 0
    8 => -1
    4 | 12 => -2
    2 | 6 | 10 | 14 => -3
    _ => -4
  }
}

///|
/// Evaluates Chew Spiral Array tension ribbons, counterpoint parallel P5/P8 & contrary motion,
/// Longuet-Higgins & Lee syncopation index, and velocity / duration spread on `ScoreV3`.
pub fn evaluate_tonal_and_groove(score : @score.ScoreV3) -> TonalGrooveMetrics {
  let bars = score_bar_count(score)
  // Collect pitched events for Spiral Array & counterpoint.
  let pitched : Array[@score.EventV3] = []
  for i = 0; i < score.events.length(); i = i + 1 {
    let e = score.events[i]
    if !is_percussion_synth(e.synth) {
      pitched.push(e)
    }
  }
  // 1. Spiral Array per-bar Center of Effect, Cloud Diameter, Cloud Momentum, Tensile Strain.
  let bar_pitches : Array[Array[Int32]] = []
  for b = 0; b < bars; b = b + 1 {
    bar_pitches.push([])
  }
  let mut all_x = 0.0
  let mut all_y = 0.0
  let mut all_z = 0.0
  let mut all_w = 0.0
  for i = 0; i < pitched.length(); i = i + 1 {
    let e = pitched[i]
    let b = @math.floor(e.onset_cycles).to_int()
    let pc_raw = @math.floor(e.midi_note + 0.5).to_int() % 12
    let pc = if pc_raw < 0 { pc_raw + 12 } else { pc_raw }
    let fifths_k = pc_to_fifths_index(pc)
    let pos = spiral_pitch_pos(fifths_k)
    let w = if e.dur_cycles > 0.02 { e.dur_cycles } else { 0.02 }
    all_x = all_x + pos.0 * w
    all_y = all_y + pos.1 * w
    all_z = all_z + pos.2 * w
    all_w = all_w + w
    if b >= 0 && b < bars {
      bar_pitches[b].push(fifths_k)
    }
  }
  let piece_ce = if all_w > 1.0e-9 {
    (all_x / all_w, all_y / all_w, all_z / all_w)
  } else {
    (0.0, 0.0, 0.0)
  }
  let key_pos = estimate_spiral_key_pos(piece_ce)
  let bar_ces : Array[(Double, Double, Double)] = []
  let bar_has_notes : Array[Bool] = []
  let mut diam_sum = 0.0
  let mut active_bars = 0
  let mut t_min = 1.0e9
  let mut t_max = 0.0
  let mut t_last = 0.0
  for b = 0; b < bars; b = b + 1 {
    let ps = bar_pitches[b]
    if ps.length() == 0 {
      bar_ces.push((0.0, 0.0, 0.0))
      bar_has_notes.push(false)
    } else {
      let mut sx = 0.0
      let mut sy = 0.0
      let mut sz = 0.0
      for j = 0; j < ps.length(); j = j + 1 {
        let p = spiral_pitch_pos(ps[j])
        sx = sx + p.0
        sy = sy + p.1
        sz = sz + p.2
      }
      let cnt = ps.length().to_double()
      let ce = (sx / cnt, sy / cnt, sz / cnt)
      bar_ces.push(ce)
      bar_has_notes.push(true)
      let ts = vec3_dist(ce, key_pos)
      if ts < t_min {
        t_min = ts
      }
      if ts > t_max {
        t_max = ts
      }
      t_last = ts
      // Cloud Diameter: max pairwise 3D distance in bar.
      let mut max_d = 0.0
      for j = 0; j < ps.length(); j = j + 1 {
        let pj = spiral_pitch_pos(ps[j])
        for k = j + 1; k < ps.length(); k = k + 1 {
          let d = vec3_dist(pj, spiral_pitch_pos(ps[k]))
          if d > max_d {
            max_d = d
          }
        }
      }
      diam_sum = diam_sum + max_d
      active_bars = active_bars + 1
    }
  }
  let mut mom_sum = 0.0
  let mut mom_cnt = 0
  let mut prev_ce_idx = -1
  for b = 0; b < bars; b = b + 1 {
    if bar_has_notes[b] {
      if prev_ce_idx >= 0 {
        mom_sum = mom_sum + vec3_dist(bar_ces[b], bar_ces[prev_ce_idx])
        mom_cnt = mom_cnt + 1
      }
      prev_ce_idx = b
    }
  }
  let t_range = if active_bars > 0 && t_max >= t_min { t_max - t_min } else { 0.0 }
  let m_mean = if mom_cnt > 0 { mom_sum / mom_cnt.to_double() } else { 0.0 }
  let cad_release = if t_max > 1.0e-6 { t_last / t_max } else { 1.0 }
  let mean_diam = if active_bars > 0 { diam_sum / active_bars.to_double() } else { 0.0 }

  // 2. Polyphonic Counterpoint Hygiene: parallel P5/P8 detector & outer-voice contrary motion.
  pitched.sort_by(fn(a, b) {
    let dt = a.onset_cycles - b.onset_cycles
    if dt < -1.0e-5 { -1 } else if dt > 1.0e-5 { 1 } else { 0 }
  })
  let slices : Array[Array[Int32]] = []
  let mut s_idx = 0
  while s_idx < pitched.length() {
    let t0 = pitched[s_idx].onset_cycles
    let chord : Array[Int32] = []
    while s_idx < pitched.length() && pitched[s_idx].onset_cycles - t0 <= 0.03 {
      let m = @math.floor(pitched[s_idx].midi_note + 0.5).to_int()
      if !chord.contains(m) {
        chord.push(m)
      }
      s_idx = s_idx + 1
    }
    chord.sort()
    if chord.length() >= 2 {
      slices.push(chord)
    }
  }
  let mut pair_transitions = 0
  let mut parallel_p5_p8 = 0
  let mut outer_moves = 0
  let mut contrary_or_oblique = 0
  for i = 1; i < slices.length(); i = i + 1 {
    let prev = slices[i - 1]
    let curr = slices[i]
    let k_voices = if prev.length() < curr.length() {
      prev.length()
    } else {
      curr.length()
    }
    // Check all voice pairs (a < b) for parallel perfect fifths or octaves.
    for a = 0; a < k_voices; a = a + 1 {
      for b = a + 1; b < k_voices; b = b + 1 {
        let da = curr[a] - prev[a]
        let db = curr[b] - prev[b]
        if da != 0 || db != 0 {
          pair_transitions = pair_transitions + 1
          if (da > 0 && db > 0) || (da < 0 && db < 0) {
            let iv_prev = (prev[b] - prev[a]).abs() % 12
            let iv_curr = (curr[b] - curr[a]).abs() % 12
            if (iv_prev == 7 && iv_curr == 7) || (iv_prev == 0 && iv_curr == 0) {
              parallel_p5_p8 = parallel_p5_p8 + 1
            }
          }
        }
      }
    }
    // Outer voices (lowest bass vs highest soprano) contrary/oblique ratio.
    let dbass = curr[0] - prev[0]
    let dsop = curr[curr.length() - 1] - prev[prev.length() - 1]
    if dbass != 0 || dsop != 0 {
      outer_moves = outer_moves + 1
      if dbass * dsop <= 0 {
        contrary_or_oblique = contrary_or_oblique + 1
      }
    }
  }
  let p5_p8_rate = if pair_transitions > 0 {
    parallel_p5_p8.to_double() / pair_transitions.to_double()
  } else {
    0.0
  }
  let contrary_ratio = if outer_moves > 0 {
    contrary_or_oblique.to_double() / outer_moves.to_double()
  } else {
    1.0
  }

  // 3. Longuet-Higgins & Lee Syncopation Index + Velocity & Duration-Ratio Spread.
  let all_ev = score.events
  let n_ev = all_ev.length()
  let mut sync_sum = 0.0
  let mut vel_sum = 0.0
  let mut dur_sum = 0.0
  for i = 0; i < n_ev; i = i + 1 {
    let e = all_ev[i]
    vel_sum = vel_sum + e.velocity
    dur_sum = dur_sum + e.dur_cycles
    let frac_bar = e.onset_cycles - @math.floor(e.onset_cycles)
    let step = @math.floor(frac_bar * 16.0 + 0.5).to_int() % 16
    let span_steps = @math.floor(e.dur_cycles * 16.0 + 0.5).to_int()
    let w_start = lhl_metric_weight(step)
    if w_start < 0 && span_steps >= 2 {
      let check_len = if span_steps > 8 { 8 } else { span_steps }
      let mut best_w = w_start
      for off = 1; off < check_len; off = off + 1 {
        let w_cov = lhl_metric_weight((step + off) % 16)
        if w_cov > best_w {
          best_w = w_cov
        }
      }
      if best_w > w_start {
        sync_sum = sync_sum + (best_w - w_start).to_double() / 4.0
      }
    }
  }
  let sync_index = if n_ev > 0 { sync_sum / n_ev.to_double() } else { 0.0 }
  let mean_vel = if n_ev > 0 { vel_sum / n_ev.to_double() } else { 0.0 }
  let mean_dur = if n_ev > 0 { dur_sum / n_ev.to_double() } else { 0.0 }
  let mut vel_var = 0.0
  let mut dur_var = 0.0
  for i = 0; i < n_ev; i = i + 1 {
    let dv = all_ev[i].velocity - mean_vel
    vel_var = vel_var + dv * dv
    let dd = all_ev[i].dur_cycles - mean_dur
    dur_var = dur_var + dd * dd
  }
  let velocity_std = if n_ev > 0 { (vel_var / n_ev.to_double()).sqrt() } else { 0.0 }
  let dur_ratio_std = if n_ev > 0 && mean_dur > 1.0e-6 {
    (dur_var / n_ev.to_double()).sqrt() / mean_dur
  } else {
    0.0
  }
  {
    tensile_strain_range: t_range,
    mean_cloud_momentum: m_mean,
    cadential_release_ratio: cad_release,
    mean_cloud_diameter: mean_diam,
    parallel_p5_p8_rate: p5_p8_rate,
    parallel_p5_p8_count: parallel_p5_p8,
    contrary_motion_ratio: contrary_ratio,
    syncopation_index: sync_index,
    velocity_std,
    dur_ratio_std,
  }
}
