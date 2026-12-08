///|
/// Mini-IDyOM (Order-4 PPM* LTM+STM), Normalized Lempel-Ziv (LZ76) Complexity,
/// Adjacent-Phrase Normalized Compression Distance (NCD_LZ), and Pitch/IOI Entropy (`BB2-016`).

///|
const PPM_MAX_ORDER : Int32 = 4

///|
const PITCH_INTERVAL_ALPHA : Int32 = 49

///|
const IOI_BUCKET_ALPHA : Int32 = 8

///|
/// Information-theoretic melodic and rhythmic complexity metrics.
#derive(Debug, Eq)
pub(all) struct IdyomLzMetrics {
  mean_ic_bits : Double
  ic_std_bits : Double
  mean_entropy_bits : Double
  lz76_norm : Double
  mean_phrase_ncd : Double
  pitch_entropy_norm : Double
  ioi_entropy_norm : Double
  melody_note_count : Int32
}

///|
/// Checks whether an event is a non-pitched percussion drum voice.
fn is_percussion_synth(synth : @score.SynthKind) -> Bool {
  match synth {
    @score.DrumKick808
    | @score.DrumSnare909
    | @score.DrumHat
    | @score.DrumClap => true
    _ => false
  }
}

///|
/// Extracts a chronologically ordered skyline melody stream from a `ScoreV3`,
/// ignoring drum tracks unless the score contains only percussion events.
fn extract_skyline_events(score : @score.ScoreV3) -> Array[@score.EventV3] {
  let pitched : Array[@score.EventV3] = []
  for i = 0; i < score.events.length(); i = i + 1 {
    let ev = score.events[i]
    if !is_percussion_synth(ev.synth) {
      pitched.push(ev)
    }
  }
  let pool = if pitched.length() > 0 { pitched } else { score.events.copy() }
  pool.sort_by(fn(a, b) {
    let dt = a.onset_cycles - b.onset_cycles
    if dt < -1.0e-5 {
      -1
    } else if dt > 1.0e-5 {
      1
    } else if a.midi_note > b.midi_note {
      -1
    } else if a.midi_note < b.midi_note {
      1
    } else {
      0
    }
  })
  let skyline : Array[@score.EventV3] = []
  let chord_window = 0.018
  for i = 0; i < pool.length(); i = i + 1 {
    let ev = pool[i]
    if skyline.length() == 0 {
      skyline.push(ev)
    } else {
      let last_idx = skyline.length() - 1
      let prev = skyline[last_idx]
      if ev.onset_cycles - prev.onset_cycles > chord_window {
        skyline.push(ev)
      } else if ev.midi_note > prev.midi_note {
        skyline[last_idx] = ev
      }
    }
  }
  skyline
}

///|
/// Quantizes a semitone interval into `[0, 48]` (`24` = unison, clamped to `[-24, +24]`).
fn quantize_interval(delta_midi : Double) -> Int32 {
  let r = @math.floor(delta_midi + 0.5).to_int()
  let clamped = if r < -24 { -24 } else if r > 24 { 24 } else { r }
  clamped + 24
}

///|
/// Quantizes an inter-onset interval (in cycles) into 8 musical rhythmic buckets `0..7`.
fn quantize_ioi(ioi_cycles : Double) -> Int32 {
  if ioi_cycles <= 0.08 {
    0
  } else if ioi_cycles <= 0.14 {
    1
  } else if ioi_cycles <= 0.21 {
    2
  } else if ioi_cycles <= 0.30 {
    3
  } else if ioi_cycles <= 0.42 {
    4
  } else if ioi_cycles <= 0.60 {
    5
  } else if ioi_cycles <= 0.85 {
    6
  } else {
    7
  }
}

///|
/// Stylistic Long-Term Model (LTM) prior over pitch intervals `0..48` (`24` = unison, stepwise bias).
fn build_pitch_ltm_prior() -> FixedArray[Double] {
  let prior = FixedArray::make(PITCH_INTERVAL_ALPHA, 0.001)
  // Stepwise diatonic motion (+/-1, +/-2, +/-3, +/-4, +/-5, +/-7, +/-12) carries higher prior.
  let weights : Array[(Int32, Double)] = [
    (12, 0.015),
    (17, 0.050),
    (19, 0.060),
    (20, 0.055),
    (21, 0.075),
    (22, 0.145),
    (23, 0.115),
    (24, 0.080),
    (25, 0.115),
    (26, 0.145),
    (27, 0.075),
    (28, 0.055),
    (29, 0.060),
    (31, 0.050),
    (36, 0.015),
  ]
  for i = 0; i < weights.length(); i = i + 1 {
    let (idx, w) = weights[i]
    prior[idx] = w
  }
  let mut sum = 0.0
  for i = 0; i < PITCH_INTERVAL_ALPHA; i = i + 1 {
    sum = sum + prior[i]
  }
  for i = 0; i < PITCH_INTERVAL_ALPHA; i = i + 1 {
    prior[i] = prior[i] / sum
  }
  prior
}

///|
/// Stylistic LTM prior over 8 rhythmic IOI buckets.
fn build_ioi_ltm_prior() -> FixedArray[Double] {
  let raw : Array[Double] = [0.10, 0.24, 0.10, 0.24, 0.08, 0.12, 0.06, 0.06]
  let prior = FixedArray::make(IOI_BUCKET_ALPHA, 0.125)
  for i = 0; i < IOI_BUCKET_ALPHA; i = i + 1 {
    prior[i] = raw[i]
  }
  prior
}

///|
/// Packs up to 4 historical symbols (`0..48`) plus order tag into a deterministic `Int64` key.
fn pack_context_key(seq : Array[Int32], pos : Int32, order : Int32) -> Int64 {
  let mut key = order.to_int64()
  for k = order; k >= 1; k = k - 1 {
    let sym = seq[pos - k].to_int64()
    key = key * 64L + (sym + 1L)
  }
  key
}

///|
/// Computes Order-4 PPM* (Escape Method C) predictive distribution for position `pos`,
/// blending STM with LTM prior via geometric mean weighting.
fn ppm_predict_dist(
  seq : Array[Int32],
  pos : Int32,
  alpha_size : Int32,
  counts : Map[Int64, FixedArray[Int32]],
  ltm_prior : FixedArray[Double],
) -> FixedArray[Double] {
  let dist = FixedArray::make(alpha_size, 0.0)
  let max_ord = if pos < PPM_MAX_ORDER { pos } else { PPM_MAX_ORDER }
  let mut remaining_mass = 1.0
  for ord = max_ord; ord >= 0; ord = ord - 1 {
    let key = pack_context_key(seq, pos, ord)
    match counts.get(key) {
      None => ()
      Some(tbl) => {
        let mut total = 0
        let mut distinct = 0
        for s = 0; s < alpha_size; s = s + 1 {
          if tbl[s] > 0 {
            total = total + tbl[s]
            distinct = distinct + 1
          }
        }
        if total > 0 {
          let denom = (total + distinct).to_double()
          for s = 0; s < alpha_size; s = s + 1 {
            if tbl[s] > 0 {
              dist[s] = dist[s] + remaining_mass * tbl[s].to_double() / denom
            }
          }
          remaining_mass = remaining_mass * distinct.to_double() / denom
        }
      }
    }
  }
  // Back off remaining escape mass to LTM prior.
  for s = 0; s < alpha_size; s = s + 1 {
    let p_stm = dist[s] + remaining_mass * ltm_prior[s]
    // Combine STM and LTM (0.78 STM / 0.22 LTM) so learned loops collapse IC while
    // unfamiliar leaps remain genuinely surprising.
    let p_ltm = ltm_prior[s]
    let p_blend = 0.78 * p_stm + 0.22 * p_ltm
    dist[s] = if p_blend < 1.0e-9 { 1.0e-9 } else { p_blend }
  }
  let mut norm = 0.0
  for s = 0; s < alpha_size; s = s + 1 {
    norm = norm + dist[s]
  }
  for s = 0; s < alpha_size; s = s + 1 {
    dist[s] = dist[s] / norm
  }
  dist
}

///|
/// Updates Order-0..4 STM PPM counts after observing `seq[pos]`.
fn ppm_update_counts(
  seq : Array[Int32],
  pos : Int32,
  alpha_size : Int32,
  counts : Map[Int64, FixedArray[Int32]],
) -> Unit {
  let sym = seq[pos]
  let max_ord = if pos < PPM_MAX_ORDER { pos } else { PPM_MAX_ORDER }
  for ord = 0; ord <= max_ord; ord = ord + 1 {
    let key = pack_context_key(seq, pos, ord)
    match counts.get(key) {
      Some(tbl) => tbl[sym] = tbl[sym] + 1
      None => {
        let tbl = FixedArray::make(alpha_size, 0)
        tbl[sym] = 1
        counts.set(key, tbl)
      }
    }
  }
}

///|
/// Exact Lempel-Ziv (LZ76) exhaustive phrase count `c(n)` over an integer token sequence.
pub fn lz76_phrase_count(seq : Array[Int32]) -> Int32 {
  let n = seq.length()
  if n == 0 {
    return 0
  }
  let mut phrases = 1
  let mut i = 0
  let mut k = 1
  let mut l = 1
  let mut k_max = 1
  while l + k <= n {
    if seq[i + k - 1] == seq[l + k - 1] {
      k = k + 1
      if l + k > n {
        phrases = phrases + 1
      }
    } else {
      if k > k_max {
        k_max = k
      }
      i = i + 1
      if i == l {
        phrases = phrases + 1
        l = l + k_max
        if l >= n {
          break
        }
        i = 0
        k = 1
        k_max = 1
      } else {
        k = 1
      }
    }
  }
  phrases
}

///|
/// Computes LZ76 normalized complexity `c(n) * log_12(n) / n` (12-tone chromatic baseline).
pub fn lz76_normalized_complexity(seq : Array[Int32]) -> Double {
  let n = seq.length()
  if n < 2 {
    return 0.0
  }
  let c = lz76_phrase_count(seq).to_double()
  let log12_n = @math.ln(n.to_double()) / @math.ln(12.0)
  c * log12_n / n.to_double()
}

///|
/// Approximates compressed length `C(x)` via exact subadditive LZ76 phrase count `c(x)`.
fn lz_compressed_size(seq : Array[Int32]) -> Double {
  lz76_phrase_count(seq).to_double()
}

///|
/// Cilibrasi-Vitanyi Normalized Compression Distance using subadditive LZ76 phrase count.
pub fn ncd_lz(a : Array[Int32], b : Array[Int32]) -> Double {
  if a.length() == 0 || b.length() == 0 {
    return 0.0
  }
  let ca = lz_compressed_size(a)
  let cb = lz_compressed_size(b)
  let ab : Array[Int32] = []
  for i = 0; i < a.length(); i = i + 1 {
    ab.push(a[i])
  }
  for i = 0; i < b.length(); i = i + 1 {
    ab.push(b[i])
  }
  let cab = lz_compressed_size(ab)
  let min_c = if ca < cb { ca } else { cb }
  let max_c = if ca > cb { ca } else { cb }
  if max_c <= 1.0e-9 {
    0.0
  } else {
    let raw = (cab - min_c) / max_c
    if raw < 0.0 { 0.0 } else if raw > 1.05 { 1.05 } else { raw }
  }
}

///|
/// Normalized Shannon entropy `H(X) / log2(alpha_size)` in `[0, 1]`.
fn normalized_shannon_entropy(seq : Array[Int32], alpha_size : Int32) -> Double {
  let n = seq.length()
  if n == 0 || alpha_size <= 1 {
    return 0.0
  }
  let hist = FixedArray::make(alpha_size, 0)
  for i = 0; i < n; i = i + 1 {
    let v = seq[i]
    if v >= 0 && v < alpha_size {
      hist[v] = hist[v] + 1
    }
  }
  let nf = n.to_double()
  let mut h = 0.0
  for s = 0; s < alpha_size; s = s + 1 {
    if hist[s] > 0 {
      let p = hist[s].to_double() / nf
      h = h - p * @math.log2(p)
    }
  }
  h / @math.log2(alpha_size.to_double())
}

///|
/// Computes Mini-IDyOM (Order-4 PPM* LTM+STM), LZ76, adjacent-phrase NCD_LZ,
/// and normalized pitch-class & IOI entropy directly from a compiled `ScoreV3`.
pub fn evaluate_idyom_and_lz(score : @score.ScoreV3) -> IdyomLzMetrics {
  let skyline = extract_skyline_events(score)
  let n = skyline.length()
  if n < 2 {
    return {
      mean_ic_bits: 0.0,
      ic_std_bits: 0.0,
      mean_entropy_bits: 0.0,
      lz76_norm: 0.0,
      mean_phrase_ncd: 0.0,
      pitch_entropy_norm: 0.0,
      ioi_entropy_norm: 0.0,
      melody_note_count: n,
    }
  }
  let intervals : Array[Int32] = []
  let ioi_buckets : Array[Int32] = []
  let pitch_classes : Array[Int32] = []
  for i = 0; i < n; i = i + 1 {
    let pc_raw = @math.floor(skyline[i].midi_note + 0.5).to_int() % 12
    pitch_classes.push(if pc_raw < 0 { pc_raw + 12 } else { pc_raw })
    if i > 0 {
      let dp = quantize_interval(skyline[i].midi_note - skyline[i - 1].midi_note)
      let ioi = quantize_ioi(skyline[i].onset_cycles - skyline[i - 1].onset_cycles)
      intervals.push(dp)
      ioi_buckets.push(ioi)
    }
  }
  // Order-4 PPM* Mini-IDyOM over linked (pitch_interval, ioi_bucket) viewpoints.
  let p_ltm = build_pitch_ltm_prior()
  let r_ltm = build_ioi_ltm_prior()
  let p_counts : Map[Int64, FixedArray[Int32]] = Map([])
  let r_counts : Map[Int64, FixedArray[Int32]] = Map([])
  let m = intervals.length()
  let ics = FixedArray::make(m, 0.0)
  let mut sum_ic = 0.0
  let mut sum_ent = 0.0
  for i = 0; i < m; i = i + 1 {
    let p_dist = ppm_predict_dist(intervals, i, PITCH_INTERVAL_ALPHA, p_counts, p_ltm)
    let r_dist = ppm_predict_dist(ioi_buckets, i, IOI_BUCKET_ALPHA, r_counts, r_ltm)
    let p_prob = p_dist[intervals[i]]
    let r_prob = r_dist[ioi_buckets[i]]
    // Joint information content weighted across melodic interval + rhythmic expectation (bits).
    let ic = -0.82 * @math.log2(p_prob) - 0.18 * @math.log2(r_prob)
    let mut hp = 0.0
    for s = 0; s < PITCH_INTERVAL_ALPHA; s = s + 1 {
      hp = hp - p_dist[s] * @math.log2(p_dist[s])
    }
    let mut hr = 0.0
    for s = 0; s < IOI_BUCKET_ALPHA; s = s + 1 {
      hr = hr - r_dist[s] * @math.log2(r_dist[s])
    }
    let ent = 0.82 * hp + 0.18 * hr
    ics[i] = ic
    sum_ic = sum_ic + ic
    sum_ent = sum_ent + ent
    ppm_update_counts(intervals, i, PITCH_INTERVAL_ALPHA, p_counts)
    ppm_update_counts(ioi_buckets, i, IOI_BUCKET_ALPHA, r_counts)
  }
  let mean_ic = sum_ic / m.to_double()
  let mean_ent = sum_ent / m.to_double()
  let mut var_ic = 0.0
  for i = 0; i < m; i = i + 1 {
    let diff = ics[i] - mean_ic
    var_ic = var_ic + diff * diff
  }
  let ic_std = (var_ic / m.to_double()).sqrt()
  // Normalized LZ76 complexity over 12-tone pitch-class stream (matches log_12(n) baseline).
  let lz76_norm = lz76_normalized_complexity(pitch_classes)
  // Adjacent 4-bar phrase NCD_LZ over transposition-invariant melodic intervals (falls back to 2-bar if < 8 bars).
  let total_cycles = if score.loop_cycles > 0.0 {
    score.loop_cycles
  } else {
    skyline[n - 1].onset_cycles + skyline[n - 1].dur_cycles
  }
  let phrase_bars = if total_cycles >= 8.0 { 4.0 } else { 2.0 }
  let num_phrases = @math.floor(total_cycles / phrase_bars + 0.9999).to_int()
  let phrases : Array[Array[Int32]] = []
  for p = 0; p < num_phrases; p = p + 1 {
    phrases.push([])
  }
  for i = 0; i < m; i = i + 1 {
    let p_idx = @math.floor(skyline[i + 1].onset_cycles / phrase_bars).to_int()
    if p_idx >= 0 && p_idx < num_phrases {
      phrases[p_idx].push(intervals[i])
    }
  }
  let mut ncd_sum = 0.0
  let mut ncd_pairs = 0
  for p = 0; p + 1 < num_phrases; p = p + 1 {
    if phrases[p].length() >= 2 && phrases[p + 1].length() >= 2 {
      ncd_sum = ncd_sum + ncd_lz(phrases[p], phrases[p + 1])
      ncd_pairs = ncd_pairs + 1
    }
  }
  let mean_ncd = if ncd_pairs > 0 { ncd_sum / ncd_pairs.to_double() } else { 0.0 }
  {
    mean_ic_bits: mean_ic,
    ic_std_bits: ic_std,
    mean_entropy_bits: mean_ent,
    lz76_norm,
    mean_phrase_ncd: mean_ncd,
    pitch_entropy_norm: normalized_shannon_entropy(pitch_classes, 12),
    ioi_entropy_norm: normalized_shannon_entropy(ioi_buckets, IOI_BUCKET_ALPHA),
    melody_note_count: n,
  }
}
