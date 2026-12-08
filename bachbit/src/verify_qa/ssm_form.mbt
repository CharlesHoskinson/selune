///|
/// Bar-Level 16D Self-Similarity Matrix (SSM), Short-Period Loop-Trap Lag Detector,
/// and Foote Gaussian-Tapered Checkerboard Novelty Curve (`BB2-016`).

///|
const BAR_FEAT_DIM : Int32 = 16

///|
/// Macro-form structure and anti-loop metrics derived from the bar-level cosine SSM.
#derive(Debug, Eq)
pub(all) struct SsmFormMetrics {
  bar_count : Int32
  max_lag_1_2_4 : Double
  lag_1_sim : Double
  lag_2_sim : Double
  lag_4_sim : Double
  mean_off_diag_sim : Double
  foote_section_peaks : Int32
  max_novelty_peak : Double
}

///|
/// Computes total integer bar count of a `ScoreV3` (1 cycle = 1 bar).
fn score_bar_count(score : @score.ScoreV3) -> Int32 {
  let mut max_end = score.loop_cycles
  for i = 0; i < score.events.length(); i = i + 1 {
    let e = score.events[i]
    let end_c = e.onset_cycles + e.dur_cycles
    if end_c > max_end {
      max_end = end_c
    }
  }
  let bars = @math.floor(max_end + 0.9999).to_int()
  if bars < 1 { 1 } else if bars > 512 { 512 } else { bars }
}

///|
/// Builds L2-normalized 16-dimensional per-bar feature vectors:
/// dims 0..11 = weighted pitch-class chroma, dim 12 = onset density,
/// dim 13 = normalized register, dim 14 = normalized cutoff brightness, dim 15 = mean energy.
fn build_bar_features(score : @score.ScoreV3, bars : Int32) -> FixedArray[Double] {
  let feats = FixedArray::make(bars * BAR_FEAT_DIM, 0.0)
  let counts = FixedArray::make(bars, 0)
  let midi_sum = FixedArray::make(bars, 0.0)
  let cut_sum = FixedArray::make(bars, 0.0)
  let eng_sum = FixedArray::make(bars, 0.0)
  for i = 0; i < score.events.length(); i = i + 1 {
    let e = score.events[i]
    let b = @math.floor(e.onset_cycles).to_int()
    if b >= 0 && b < bars {
      let base = b * BAR_FEAT_DIM
      let pc_raw = @math.floor(e.midi_note + 0.5).to_int() % 12
      let pc = if pc_raw < 0 { pc_raw + 12 } else { pc_raw }
      let dur_w = if e.dur_cycles > 0.02 { e.dur_cycles } else { 0.02 }
      let vel_w = if e.velocity > 0.01 { e.velocity } else { 0.01 }
      feats[base + pc] = feats[base + pc] + dur_w * vel_w
      counts[b] = counts[b] + 1
      midi_sum[b] = midi_sum[b] + e.midi_note
      let cf = if e.cutoff_hz > 20.0 { e.cutoff_hz } else { 20.0 }
      cut_sum[b] = cut_sum[b] + @math.log10(cf) / 4.3
      eng_sum[b] = eng_sum[b] + e.velocity * e.gain
    }
  }
  for b = 0; b < bars; b = b + 1 {
    let base = b * BAR_FEAT_DIM
    let cnt = counts[b]
    if cnt > 0 {
      let cf = cnt.to_double()
      // Normalize chroma sub-vector first so 12 chroma bins and 4 structural dims balance cleanly.
      let mut chroma_sq = 0.0
      for pc = 0; pc < 12; pc = pc + 1 {
        let v = feats[base + pc]
        chroma_sq = chroma_sq + v * v
      }
      let chroma_norm = chroma_sq.sqrt()
      if chroma_norm > 1.0e-9 {
        for pc = 0; pc < 12; pc = pc + 1 {
          feats[base + pc] = feats[base + pc] / chroma_norm
        }
      }
      feats[base + 12] = cf / 8.0
      let mean_midi = midi_sum[b] / cf
      feats[base + 13] = (mean_midi - 24.0) / 72.0
      feats[base + 14] = cut_sum[b] / cf
      feats[base + 15] = eng_sum[b] / cf
      // L2-normalize full 16D bar vector.
      let mut sq = 0.0
      for d = 0; d < BAR_FEAT_DIM; d = d + 1 {
        let v = feats[base + d]
        sq = sq + v * v
      }
      let norm = sq.sqrt()
      if norm > 1.0e-12 {
        for d = 0; d < BAR_FEAT_DIM; d = d + 1 {
          feats[base + d] = feats[base + d] / norm
        }
      }
    }
  }
  feats
}

///|
/// Computes the `bars x bars` cosine Self-Similarity Matrix `S(a, b) = <x_a, x_b>`.
pub fn compute_bar_ssm(score : @score.ScoreV3) -> (FixedArray[Double], Int32) {
  let bars = score_bar_count(score)
  let feats = build_bar_features(score, bars)
  let ssm = FixedArray::make(bars * bars, 0.0)
  for a = 0; a < bars; a = a + 1 {
    for b = a; b < bars; b = b + 1 {
      let mut dot = 0.0
      let ba = a * BAR_FEAT_DIM
      let bb = b * BAR_FEAT_DIM
      for d = 0; d < BAR_FEAT_DIM; d = d + 1 {
        dot = dot + feats[ba + d] * feats[bb + d]
      }
      let clamped = if dot < 0.0 { 0.0 } else if dot > 1.0 { 1.0 } else { dot }
      ssm[a * bars + b] = clamped
      ssm[b * bars + a] = clamped
    }
  }
  (ssm, bars)
}

///|
/// Computes mean off-diagonal similarity at lag `period` bars: `R(P) = mean_b S(b, b + P)`.
fn lag_similarity(ssm : FixedArray[Double], bars : Int32, period : Int32) -> Double {
  if period <= 0 || period >= bars {
    return 0.0
  }
  let count = bars - period
  let mut sum = 0.0
  for b = 0; b < count; b = b + 1 {
    sum = sum + ssm[b * bars + (b + period)]
  }
  sum / count.to_double()
}

///|
/// Computes Foote's Gaussian-tapered checkerboard novelty curve along the SSM diagonal
/// (`K_G(k, l) = sgn(k) * sgn(l) * exp(-eps^2 * (k^2 + l^2))`, Müller FMP C4S4).
pub fn compute_foote_novelty_curve(
  ssm : FixedArray[Double],
  bars : Int32,
) -> FixedArray[Double] {
  let nov = FixedArray::make(bars, 0.0)
  if bars < 4 {
    return nov
  }
  let half_l = if bars >= 24 { 4 } else if bars >= 12 { 3 } else { 2 }
  let eps = 2.0 / half_l.to_double()
  let eps2 = eps * eps
  let side = 2 * half_l + 1
  let kernel = FixedArray::make(side * side, 0.0)
  for ki = -half_l; ki <= half_l; ki = ki + 1 {
    for li = -half_l; li <= half_l; li = li + 1 {
      let sgn_k = if ki < 0 { -1.0 } else if ki > 0 { 1.0 } else { 0.0 }
      let sgn_l = if li < 0 { -1.0 } else if li > 0 { 1.0 } else { 0.0 }
      let r2 = (ki * ki + li * li).to_double()
      kernel[(ki + half_l) * side + (li + half_l)] = sgn_k * sgn_l * @math.exp(-eps2 * r2)
    }
  }
  for b = 0; b < bars; b = b + 1 {
    let mut pos_sum = 0.0
    let mut pos_w = 0.0
    let mut neg_sum = 0.0
    let mut neg_w = 0.0
    for ki = -half_l; ki <= half_l; ki = ki + 1 {
      let row = b + ki
      if row >= 0 && row < bars {
        for li = -half_l; li <= half_l; li = li + 1 {
          let col = b + li
          if col >= 0 && col < bars {
            let w = kernel[(ki + half_l) * side + (li + half_l)]
            if w > 0.0 {
              pos_sum = pos_sum + w * ssm[row * bars + col]
              pos_w = pos_w + w
            } else if w < 0.0 {
              let aw = -w
              neg_sum = neg_sum + aw * ssm[row * bars + col]
              neg_w = neg_w + aw
            }
          }
        }
      }
    }
    let val = if pos_w > 1.0e-9 && neg_w > 1.0e-9 {
      pos_sum / pos_w - neg_sum / neg_w
    } else {
      0.0
    }
    nov[b] = if val > 0.0 { val } else { 0.0 }
  }
  nov
}

///|
/// Evaluates bar-level cosine SSM, short-period loop lag (`P in {1, 2, 4}`),
/// and Foote Gaussian checkerboard section boundary peaks.
pub fn evaluate_ssm_form(score : @score.ScoreV3) -> SsmFormMetrics {
  let (ssm, bars) = compute_bar_ssm(score)
  let r1 = lag_similarity(ssm, bars, 1)
  let r2 = lag_similarity(ssm, bars, 2)
  let r4 = lag_similarity(ssm, bars, 4)
  let mut max_lag = r1
  if r2 > max_lag {
    max_lag = r2
  }
  if r4 > max_lag {
    max_lag = r4
  }
  let mut off_sum = 0.0
  let mut off_cnt = 0
  for a = 0; a < bars; a = a + 1 {
    for b = a + 1; b < bars; b = b + 1 {
      off_sum = off_sum + ssm[a * bars + b]
      off_cnt = off_cnt + 1
    }
  }
  let mean_off = if off_cnt > 0 { off_sum / off_cnt.to_double() } else { 0.0 }
  let nov = compute_foote_novelty_curve(ssm, bars)
  let mut nov_sum = 0.0
  let mut max_nov = 0.0
  for b = 0; b < bars; b = b + 1 {
    nov_sum = nov_sum + nov[b]
    if nov[b] > max_nov {
      max_nov = nov[b]
    }
  }
  let nov_mean = nov_sum / bars.to_double()
  let mut nov_var = 0.0
  for b = 0; b < bars; b = b + 1 {
    let d = nov[b] - nov_mean
    nov_var = nov_var + d * d
  }
  let nov_std = (nov_var / bars.to_double()).sqrt()
  let adaptive_thresh = nov_mean + 0.55 * nov_std
  let peak_thresh = if adaptive_thresh > 0.06 { adaptive_thresh } else { 0.06 }
  // Pick distinct structural peaks separated by at least 3 bars.
  let mut peaks = 0
  let mut last_peak = -10
  for b = 2; b < bars - 2; b = b + 1 {
    let v = nov[b]
    if v >= peak_thresh && v >= nov[b - 1] && v > nov[b + 1] && b - last_peak >= 3 {
      peaks = peaks + 1
      last_peak = b
    }
  }
  {
    bar_count: bars,
    max_lag_1_2_4: max_lag,
    lag_1_sim: r1,
    lag_2_sim: r2,
    lag_4_sim: r4,
    mean_off_diag_sim: mean_off,
    foote_section_peaks: peaks,
    max_novelty_peak: max_nov,
  }
}
