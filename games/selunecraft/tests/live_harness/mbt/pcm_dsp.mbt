///|
/// Pure MoonBit 1.0 RC1 PipeWire PCM & DSP Analyzer for SelûneCraft Tier 3 Live Harness.
///
/// Implements Layer 1 DSP verification gates with zero Python dependencies:
/// 1. Stereo s16le RIFF/WAVE parsing and encoding.
/// 2. 20 ms window / 10 ms hop independent L & R stereo RMS continuity
///    (zero unexpected dropouts > 40 ms below -55 dBFS on BOTH channels;
///    mean active RMS >= -32 dBFS; p05 >= -46 dBFS; out-of-phase stereo passes).
/// 3. Bounded zero-sample run detection (zero runs >= 64 consecutive stereo
///    zero frames bounded by active PCM).
/// 4. Sample clipping (>= 32766 / <= -32767) and 4x Catmull-Rom inter-sample
///    true peak headroom (>= 1.0 dB below 0 dBFS, i.e., <= -1.0 dBFS).
/// 5. 1.5-8 kHz 2nd-order bandpass transient crest verification
///    (>= +3.0 dB footsteps/mining, >= +3.5 dB combat vs 500 ms pre-cue baseline).
/// 6. 2- or 3-pulse asymmetric sync train alignment detector (500 ms + 750 ms
///    within +/- 25 ms tolerance).
/// 7. PipeWire `pw-top` 1 Hz snapshot parser (err_delta == 0, rate == 48000,
///    bound sink & Chromium node-ID quantum/error checks).

///|
let eps_power : Double = 1.0e-12

///|
let full_scale : Double = 32768.0

///|
pub struct WavPcm {
  sample_rate : Int
  channels : Int
  left : Array[Int]
  right : Array[Int]
}

///|
pub struct ContinuityResult {
  passed : Bool
  mean_active_dbfs : Double
  p05_active_dbfs : Double
  max_dropout_ms : Double
  dropout_count : Int
  reason : String
}

///|
pub struct ZeroFillResult {
  passed : Bool
  bounded_zero_runs_count : Int
  max_run_frames : Int
  reason : String
}

///|
pub struct ClippingResult {
  passed : Bool
  clipped_sample_count : Int
  max_sample : Int
  min_sample : Int
  sample_peak_dbfs : Double
  reconstructed_peak_dbfs : Double
  headroom_margin_db : Double
  reason : String
}

///|
pub struct CrestResult {
  passed : Bool
  baseline_dbfs : Double
  peak_dbfs : Double
  crest_db : Double
  threshold_db : Double
  reason : String
}

///|
pub struct SyncTrainResult {
  passed : Bool
  pulse_times_ms : Array[Double]
  spacing_12_ms : Double
  spacing_23_ms : Double
  reason : String
}

///|
pub struct PwTopResult {
  passed : Bool
  selected_sink_err_delta : Int
  chromium_err_delta : Int
  selected_sink_rate_ok : Bool
  selected_sink_quantum_ok : Bool
  bound_sink_found : Bool
  bound_chromium_found : Bool
  reason : String
}

///|
pub fn power_to_dbfs(mean_sq_norm : Double) -> Double {
  let clamped = if mean_sq_norm < eps_power { eps_power } else { mean_sq_norm }
  10.0 * @math.log10(clamped)
}

///|
pub fn amp_to_dbfs(amp_norm : Double) -> Double {
  let a = if amp_norm < 0.0 { -amp_norm } else { amp_norm }
  let clamped = if a < 1.0e-6 { 1.0e-6 } else { a }
  20.0 * @math.log10(clamped)
}

///|
fn read_u16_le(buf : Bytes, off : Int) -> Int {
  buf[off].to_int() | (buf[off + 1].to_int() << 8)
}

///|
fn read_u32_le(buf : Bytes, off : Int) -> Int {
  buf[off].to_int() |
  (buf[off + 1].to_int() << 8) |
  (buf[off + 2].to_int() << 16) |
  (buf[off + 3].to_int() << 24)
}

///|
fn read_i16_le(buf : Bytes, off : Int) -> Int {
  let u = read_u16_le(buf, off)
  if u >= 32768 {
    u - 65536
  } else {
    u
  }
}

///|
fn push_u16_le(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn push_u32_le(out : Array[Byte], v : Int) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn push_ascii(out : Array[Byte], s : String) -> Unit {
  for ch in s {
    out.push((ch.to_int() & 0xFF).to_byte())
  }
}

///|
/// Encode stereo s16le sample arrays into a standard 44-byte header RIFF/WAVE payload.
pub fn encode_wav_s16le(
  left : Array[Int],
  right : Array[Int],
  sample_rate : Int,
) -> Bytes {
  let n = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  let data_bytes = n * 4
  let out : Array[Byte] = Array(capacity=44 + data_bytes)
  push_ascii(out, "RIFF")
  push_u32_le(out, 36 + data_bytes)
  push_ascii(out, "WAVE")
  push_ascii(out, "fmt ")
  push_u32_le(out, 16)
  push_u16_le(out, 1) // PCM
  push_u16_le(out, 2) // stereo
  push_u32_le(out, sample_rate)
  push_u32_le(out, sample_rate * 4)
  push_u16_le(out, 4) // block align
  push_u16_le(out, 16) // bits per sample
  push_ascii(out, "data")
  push_u32_le(out, data_bytes)
  for i = 0; i < n; i = i + 1 {
    let l = if left[i] < -32768 {
      -32768
    } else if left[i] > 32767 {
      32767
    } else {
      left[i]
    }
    let r = if right[i] < -32768 {
      -32768
    } else if right[i] > 32767 {
      32767
    } else {
      right[i]
    }
    push_u16_le(out, l & 0xFFFF)
    push_u16_le(out, r & 0xFFFF)
  }
  Bytes::from_array(out[:])
}

///|
/// Parse a RIFF/WAVE s16le file (mono or stereo) into channel integer arrays.
pub fn parse_wav_s16le(data : Bytes) -> WavPcm? {
  if data.length() < 44 {
    return None
  }
  if data[0] != b'R' ||
    data[1] != b'I' ||
    data[2] != b'F' ||
    data[3] != b'F' ||
    data[8] != b'W' ||
    data[9] != b'A' ||
    data[10] != b'V' ||
    data[11] != b'E' {
    return None
  }
  let mut off = 12
  let mut channels = 0
  let mut sample_rate = 0
  let mut bits_per_sample = 0
  let mut data_off = -1
  let mut data_len = 0
  while off + 8 <= data.length() {
    let c0 = data[off]
    let c1 = data[off + 1]
    let c2 = data[off + 2]
    let c3 = data[off + 3]
    let chunk_size = read_u32_le(data, off + 4)
    let body = off + 8
    if chunk_size < 0 || body + chunk_size > data.length() {
      break
    }
    if c0 == b'f' && c1 == b'm' && c2 == b't' && c3 == b' ' && chunk_size >= 16 {
      let audio_fmt = read_u16_le(data, body)
      if audio_fmt != 1 {
        return None
      }
      channels = read_u16_le(data, body + 2)
      sample_rate = read_u32_le(data, body + 4)
      bits_per_sample = read_u16_le(data, body + 14)
    } else if c0 == b'd' && c1 == b'a' && c2 == b't' && c3 == b'a' {
      data_off = body
      data_len = chunk_size
      break
    }
    let padded = if (chunk_size & 1) == 1 { chunk_size + 1 } else { chunk_size }
    off = body + padded
  }
  if data_off < 0 ||
    bits_per_sample != 16 ||
    (channels != 1 && channels != 2) ||
    sample_rate <= 0 {
    return None
  }
  let frame_bytes = channels * 2
  let frames = data_len / frame_bytes
  let left : Array[Int] = Array(capacity=frames)
  let right : Array[Int] = Array(capacity=frames)
  for i = 0; i < frames; i = i + 1 {
    let p = data_off + i * frame_bytes
    let l = read_i16_le(data, p)
    let r = if channels == 2 { read_i16_le(data, p + 2) } else { l }
    left.push(l)
    right.push(r)
  }
  Some({ sample_rate, channels, left, right })
}

///|
/// Detect consecutive stereo zero-fill runs (`>= min_run_frames`) strictly
/// bounded on both sides by active PCM (`|L| > 2 || |R| > 2`).
pub fn check_zero_fill_runs(
  left : Array[Int],
  right : Array[Int],
  min_run_frames? : Int = 64,
) -> ZeroFillResult {
  let n = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  let mut first_active = -1
  let mut last_active = -1
  for i = 0; i < n; i = i + 1 {
    let al = if left[i] < 0 { -left[i] } else { left[i] }
    let ar = if right[i] < 0 { -right[i] } else { right[i] }
    if al > 2 || ar > 2 {
      if first_active < 0 {
        first_active = i
      }
      last_active = i
    }
  }
  if first_active < 0 || last_active <= first_active {
    return {
      passed: false,
      bounded_zero_runs_count: 0,
      max_run_frames: 0,
      reason: "no active PCM found in capture",
    }
  }
  let mut count = 0
  let mut max_run = 0
  let mut cur_run = 0
  for i = first_active; i <= last_active; i = i + 1 {
    if left[i] == 0 && right[i] == 0 {
      cur_run = cur_run + 1
    } else {
      if cur_run >= min_run_frames {
        count = count + 1
        if cur_run > max_run {
          max_run = cur_run
        }
      }
      cur_run = 0
    }
  }
  if cur_run >= min_run_frames {
    count = count + 1
    if cur_run > max_run {
      max_run = cur_run
    }
  }
  let passed = count == 0
  let reason = if passed {
    "zero bounded >=" + min_run_frames.to_string() + "-sample zero-fill runs"
  } else {
    "detected " +
    count.to_string() +
    " bounded zero-fill run(s), max=" +
    max_run.to_string() +
    " frames"
  }
  { passed, bounded_zero_runs_count: count, max_run_frames: max_run, reason }
}

///|
/// 4x Catmull-Rom inter-sample true peak amplitude (in normalized [0, ~1.5] units)
/// across a single channel.
pub fn catmull_rom_4x_peak_norm(samples : Array[Int]) -> Double {
  let n = samples.length()
  if n == 0 {
    return 0.0
  }
  let mut peak = 0.0
  for i = 0; i < n; i = i + 1 {
    let v = samples[i].to_double() / full_scale
    let av = if v < 0.0 { -v } else { v }
    if av > peak {
      peak = av
    }
  }
  if n < 4 {
    return peak
  }
  for i = 1; i + 2 < n; i = i + 1 {
    let p0 = samples[i - 1].to_double() / full_scale
    let p1 = samples[i].to_double() / full_scale
    let p2 = samples[i + 1].to_double() / full_scale
    let p3 = samples[i + 2].to_double() / full_scale
    // Only evaluate cubic sub-samples near high-amplitude regions for speed
    let local_max = @cmp.maximum(
      @cmp.maximum(p0.abs(), p1.abs()),
      @cmp.maximum(p2.abs(), p3.abs()),
    )
    if local_max < peak * 0.65 && local_max < 0.70 {
      continue
    }
    for step = 1; step <= 3; step = step + 1 {
      let t = step.to_double() * 0.25
      let t2 = t * t
      let t3 = t2 * t
      let y = 0.5 *
        (
          2.0 * p1 +
          (-p0 + p2) * t +
          (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
          (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
        )
      let ay = y.abs()
      if ay > peak {
        peak = ay
      }
    }
  }
  peak
}

///|
/// Check s16le sample clipping (`>= 32766` or `<= -32767`) and 4x Catmull-Rom
/// reconstructed true peak ceiling (`<= -1.0 dBFS`, i.e., `>= 1.0 dB` headroom).
pub fn check_clipping(
  left : Array[Int],
  right : Array[Int],
  min_headroom_db? : Double = 1.0,
) -> ClippingResult {
  let n = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  let mut clipped = 0
  let mut max_s = 0
  let mut min_s = 0
  for i = 0; i < n; i = i + 1 {
    let l = left[i]
    let r = right[i]
    if l >= 32766 || l <= -32767 {
      clipped = clipped + 1
    }
    if r >= 32766 || r <= -32767 {
      clipped = clipped + 1
    }
    if l > max_s {
      max_s = l
    }
    if r > max_s {
      max_s = r
    }
    if l < min_s {
      min_s = l
    }
    if r < min_s {
      min_s = r
    }
  }
  let sample_peak_abs = @cmp.maximum(
    max_s.to_double().abs(),
    min_s.to_double().abs(),
  )
  let sample_peak_dbfs = amp_to_dbfs(sample_peak_abs / full_scale)
  let tp_l = catmull_rom_4x_peak_norm(left)
  let tp_r = catmull_rom_4x_peak_norm(right)
  let tp_max = @cmp.maximum(tp_l, tp_r)
  let reconstructed_peak_dbfs = amp_to_dbfs(tp_max)
  let headroom_margin_db = -reconstructed_peak_dbfs
  let passed = clipped == 0 && headroom_margin_db >= min_headroom_db
  let reason = if passed {
    "zero clipped samples and reconstructed peak <= -1.0 dBFS (>= 1.0 dB headroom)"
  } else if clipped > 0 {
    "detected " + clipped.to_string() + " clipped sample(s)"
  } else {
    "reconstructed true peak exceeds headroom ceiling"
  }
  {
    passed,
    clipped_sample_count: clipped,
    max_sample: max_s,
    min_sample: min_s,
    sample_peak_dbfs,
    reconstructed_peak_dbfs,
    headroom_margin_db,
    reason,
  }
}

///|
/// Measure 20 ms window / 10 ms hop stereo continuity independently across L & R
/// channels so out-of-phase stereo (which cancels on mono downmix) still passes.
pub fn check_stereo_continuity(
  left : Array[Int],
  right : Array[Int],
  sample_rate : Int,
  dropout_thresh_dbfs? : Double = -55.0,
  max_allowed_dropout_ms? : Double = 40.0,
  min_mean_dbfs? : Double = -32.0,
  min_p05_dbfs? : Double = -46.0,
) -> ContinuityResult {
  let n = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  let win = sample_rate * 20 / 1000
  let hop = sample_rate * 10 / 1000
  if win <= 0 || hop <= 0 || n < win {
    return {
      passed: false,
      mean_active_dbfs: -120.0,
      p05_active_dbfs: -120.0,
      max_dropout_ms: 0.0,
      dropout_count: 0,
      reason: "capture shorter than one 20 ms analysis window",
    }
  }
  let hop_ms = 1000.0 * hop.to_double() / sample_rate.to_double()
  let stereo_db : Array[Double] = []
  let inv_fs2 = 1.0 / (full_scale * full_scale)
  let mut pos = 0
  while pos + win <= n {
    let mut sum_l = 0.0
    let mut sum_r = 0.0
    for j = 0; j < win; j = j + 1 {
      let lv = left[pos + j].to_double()
      let rv = right[pos + j].to_double()
      sum_l = sum_l + lv * lv
      sum_r = sum_r + rv * rv
    }
    let p_l = sum_l / win.to_double() * inv_fs2
    let p_r = sum_r / win.to_double() * inv_fs2
    // Independent stereo energy (max of L, R power) preserves out-of-phase stereo
    let p_stereo = @cmp.maximum(p_l, p_r)
    stereo_db.push(power_to_dbfs(p_stereo))
    pos = pos + hop
  }
  // Trim leading/trailing silence (< -55 dBFS) to locate active playback span
  let mut first_idx = -1
  let mut last_idx = -1
  for i = 0; i < stereo_db.length(); i = i + 1 {
    if stereo_db[i] >= dropout_thresh_dbfs {
      if first_idx < 0 {
        first_idx = i
      }
      last_idx = i
    }
  }
  if first_idx < 0 || last_idx <= first_idx {
    return {
      passed: false,
      mean_active_dbfs: -120.0,
      p05_active_dbfs: -120.0,
      max_dropout_ms: 0.0,
      dropout_count: 1,
      reason: "no active stereo signal above -55 dBFS",
    }
  }
  let active_vals : Array[Double] = []
  let mut sum_db = 0.0
  let mut cur_drop = 0
  let mut max_drop_hops = 0
  let mut drop_events = 0
  for i = first_idx; i <= last_idx; i = i + 1 {
    let db = stereo_db[i]
    active_vals.push(db)
    sum_db = sum_db + db
    if db < dropout_thresh_dbfs {
      cur_drop = cur_drop + 1
    } else {
      if cur_drop.to_double() * hop_ms > max_allowed_dropout_ms {
        drop_events = drop_events + 1
      }
      if cur_drop > max_drop_hops {
        max_drop_hops = cur_drop
      }
      cur_drop = 0
    }
  }
  if cur_drop.to_double() * hop_ms > max_allowed_dropout_ms {
    drop_events = drop_events + 1
  }
  if cur_drop > max_drop_hops {
    max_drop_hops = cur_drop
  }
  let mean_db = sum_db / active_vals.length().to_double()
  active_vals.sort()
  let p05_idx = active_vals.length() * 5 / 100
  let p05_db = active_vals[p05_idx]
  let max_dropout_ms = max_drop_hops.to_double() * hop_ms
  let passed = drop_events == 0 &&
    mean_db >= min_mean_dbfs &&
    p05_db >= min_p05_dbfs
  let reason = if passed {
    "stereo continuity clean (zero dropouts > 40 ms, mean >= -32 dBFS, p05 >= -46 dBFS)"
  } else if drop_events > 0 {
    "detected " +
    drop_events.to_string() +
    " stereo dropout(s) > 40 ms below -55 dBFS"
  } else {
    "active stereo loudness below threshold"
  }
  {
    passed,
    mean_active_dbfs: mean_db,
    p05_active_dbfs: p05_db,
    max_dropout_ms,
    dropout_count: drop_events,
    reason,
  }
}

///|
/// 2nd-order RBJ biquad bandpass filter centered on 1.5–8 kHz (f0 = 3464 Hz, Q = 0.533)
/// applied to normalized samples.
pub fn biquad_bandpass_1500_8000(
  samples : Array[Int],
  sample_rate : Int,
) -> Array[Double] {
  let n = samples.length()
  let out : Array[Double] = Array::make(n, 0.0)
  if n == 0 || sample_rate <= 0 {
    return out
  }
  let pi = 3.141592653589793
  let f0 = 3464.1016
  let q = 0.533
  let w0 = 2.0 * pi * f0 / sample_rate.to_double()
  let alpha = @math.sin(w0) / (2.0 * q)
  let cos_w0 = @math.cos(w0)
  let a0 = 1.0 + alpha
  let b0 = alpha / a0
  let b1 = 0.0
  let b2 = -alpha / a0
  let a1 = -2.0 * cos_w0 / a0
  let a2 = (1.0 - alpha) / a0
  let mut x1 = 0.0
  let mut x2 = 0.0
  let mut y1 = 0.0
  let mut y2 = 0.0
  for i = 0; i < n; i = i + 1 {
    let x0 = samples[i].to_double() / full_scale
    let y0 = b0 * x0 + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
    out[i] = y0
    x2 = x1
    x1 = x0
    y2 = y1
    y1 = y0
  }
  out
}

///|
/// Measure mixed SFX 1.5–8 kHz bandpass transient crest at `cue_time_ms` against
/// the local 500 ms pre-cue baseline.
pub fn check_mixed_sfx_crest(
  left : Array[Int],
  right : Array[Int],
  sample_rate : Int,
  cue_time_ms : Double,
  threshold_db : Double,
) -> CrestResult {
  let n = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  let bp_l = biquad_bandpass_1500_8000(left, sample_rate)
  let bp_r = biquad_bandpass_1500_8000(right, sample_rate)
  let cue_idx = (cue_time_ms * sample_rate.to_double() / 1000.0).to_int()
  let base_start = @cmp.maximum(0, cue_idx - sample_rate * 550 / 1000)
  let base_end = @cmp.maximum(base_start + 1, cue_idx - sample_rate * 50 / 1000)
  let win_end = @cmp.minimum(n, cue_idx + sample_rate * 150 / 1000)
  if base_end <= base_start || win_end <= cue_idx || cue_idx < 0 || cue_idx >= n {
    return {
      passed: false,
      baseline_dbfs: -120.0,
      peak_dbfs: -120.0,
      crest_db: 0.0,
      threshold_db,
      reason: "cue timestamp out of capture range",
    }
  }
  let mut base_sum = 0.0
  for i = base_start; i < base_end; i = i + 1 {
    base_sum = base_sum + 0.5 * (bp_l[i] * bp_l[i] + bp_r[i] * bp_r[i])
  }
  let base_db = power_to_dbfs(base_sum / (base_end - base_start).to_double())
  let sub_win = @cmp.maximum(1, sample_rate * 20 / 1000)
  let sub_hop = @cmp.maximum(1, sample_rate * 5 / 1000)
  let mut peak_db = -120.0
  let mut p = cue_idx
  while p + sub_win <= win_end {
    let mut s = 0.0
    for j = 0; j < sub_win; j = j + 1 {
      let vl = bp_l[p + j]
      let vr = bp_r[p + j]
      s = s + 0.5 * (vl * vl + vr * vr)
    }
    let db = power_to_dbfs(s / sub_win.to_double())
    if db > peak_db {
      peak_db = db
    }
    p = p + sub_hop
  }
  let crest = peak_db - base_db
  let passed = crest >= threshold_db
  let reason = if passed {
    "mixed SFX bandpass crest meets threshold"
  } else {
    "mixed SFX bandpass crest below threshold"
  }
  {
    passed,
    baseline_dbfs: base_db,
    peak_dbfs: peak_db,
    crest_db: crest,
    threshold_db,
    reason,
  }
}

///|
/// Detect 2- or 3-pulse sync train (expected spacing 500 ms, optional 3rd pulse
/// at +750 ms within `tolerance_ms = 25.0 ms`).
pub fn detect_sync_train(
  left : Array[Int],
  right : Array[Int],
  sample_rate : Int,
  require_three_pulses? : Bool = false,
  tolerance_ms? : Double = 25.0,
) -> SyncTrainResult {
  let n = if left.length() < right.length() {
    left.length()
  } else {
    right.length()
  }
  let win = @cmp.maximum(1, sample_rate * 10 / 1000)
  let hop = @cmp.maximum(1, sample_rate * 2 / 1000)
  let inv_fs2 = 1.0 / (full_scale * full_scale)
  let pulse_times : Array[Double] = []
  let mut in_pulse = false
  let mut last_pulse_ms = -1000.0
  let mut pos = 0
  while pos + win <= n {
    let mut s = 0.0
    for j = 0; j < win; j = j + 1 {
      let lv = left[pos + j].to_double()
      let rv = right[pos + j].to_double()
      s = s + 0.5 * (lv * lv + rv * rv)
    }
    let db = power_to_dbfs(s / win.to_double() * inv_fs2)
    let t_ms = 1000.0 * pos.to_double() / sample_rate.to_double()
    if db >= -22.0 {
      if !in_pulse && t_ms - last_pulse_ms >= 150.0 {
        pulse_times.push(t_ms)
        last_pulse_ms = t_ms
        in_pulse = true
      }
    } else if db <= -38.0 {
      in_pulse = false
    }
    pos = pos + hop
  }
  let needed = if require_three_pulses { 3 } else { 2 }
  if pulse_times.length() < needed {
    return {
      passed: false,
      pulse_times_ms: pulse_times,
      spacing_12_ms: 0.0,
      spacing_23_ms: 0.0,
      reason: "detected fewer than " + needed.to_string() + " sync pulses",
    }
  }
  let s12 = pulse_times[1] - pulse_times[0]
  let err12 = (s12 - 500.0).abs()
  let mut s23 = 0.0
  let mut ok = err12 <= tolerance_ms
  if require_three_pulses {
    s23 = pulse_times[2] - pulse_times[1]
    let err23 = (s23 - 750.0).abs()
    ok = ok && err23 <= tolerance_ms
  }
  let reason = if ok {
    "sync pulse spacing within tolerance"
  } else {
    "sync pulse spacing drift exceeds +/- 25 ms tolerance"
  }
  {
    passed: ok,
    pulse_times_ms: pulse_times,
    spacing_12_ms: s12,
    spacing_23_ms: s23,
    reason,
  }
}

///|
fn parse_int_prefix(s : String) -> Int? {
  let mut neg = false
  let mut idx = 0
  let len = s.length()
  if len == 0 {
    return None
  }
  if s[0] == '-' {
    neg = true
    idx = 1
  }
  let mut acc = 0
  let mut digits = 0
  while idx < len {
    let c = s[idx].to_int()
    if c >= 48 && c <= 57 {
      acc = acc * 10 + (c - 48)
      digits = digits + 1
      idx = idx + 1
    } else {
      break
    }
  }
  if digits == 0 {
    None
  } else if neg {
    Some(-acc)
  } else {
    Some(acc)
  }
}

///|
fn split_ws(line : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for ch in line {
    if ch == ' ' || ch == '\t' || ch == '\r' {
      if sb.to_string().length() > 0 {
        out.push(sb.to_string())
        sb.reset()
      }
    } else {
      sb.write_char(ch)
    }
  }
  if sb.to_string().length() > 0 {
    out.push(sb.to_string())
  }
  out
}

///|
/// Parse PipeWire `pw-top -b` 1 Hz snapshot log and verify zero error deltas,
/// 48000 Hz rate, and exact expected quantum on bound sink & Chromium nodes.
pub fn parse_pw_top_log(
  log_text : String,
  expected_quantum : Int,
  sink_name : String,
  bound_sink_id? : Int = -1,
  bound_chromium_ids? : Array[Int] = [],
) -> PwTopResult {
  let first_err : Map[Int, Int] = Map([])
  let last_err : Map[Int, Int] = Map([])
  let node_names : Map[Int, String] = Map([])
  let node_quanta : Map[Int, Int] = Map([])
  let node_rates : Map[Int, Int] = Map([])
  for raw_line in log_text.split("\n") {
    let line = raw_line.trim().to_owned()
    if line.length() == 0 ||
      line.has_prefix("#") ||
      line.has_prefix("S ") ||
      line.has_prefix("S\t") {
      continue
    }
    let cols = split_ws(line)
    // pw-top columns: S ID QUANT RATE WAIT BUSY W/Q B/Q ERR FORMAT NAME...
    if cols.length() < 10 {
      continue
    }
    match parse_int_prefix(cols[1]) {
      Some(id) => {
        let q = match parse_int_prefix(cols[2]) {
          Some(v) => v
          None => 0
        }
        let r = match parse_int_prefix(cols[3]) {
          Some(v) => v
          None => 0
        }
        let err = match parse_int_prefix(cols[8]) {
          Some(v) => v
          None => 0
        }
        if first_err.get(id) is None {
          first_err.set(id, err)
        }
        last_err.set(id, err)
        if q > 0 {
          node_quanta.set(id, q)
        }
        if r > 0 {
          node_rates.set(id, r)
        }
        // Reconstruct trailing NAME columns
        let name_sb = StringBuilder()
        for k = 9; k < cols.length(); k = k + 1 {
          if k > 9 {
            name_sb.write_char(' ')
          }
          name_sb.write_string(cols[k])
        }
        node_names.set(id, name_sb.to_string())
      }
      None => ()
    }
  }
  let mut sink_found = false
  let mut sink_err_delta = 0
  let mut sink_rate_ok = false
  let mut sink_quantum_ok = expected_quantum <= 0
  let mut chrom_found = false
  let mut chrom_err_delta = 0
  for id, name in node_names {
    let f = match first_err.get(id) {
      Some(v) => v
      None => 0
    }
    let l = match last_err.get(id) {
      Some(v) => v
      None => 0
    }
    let delta = if l >= f { l - f } else { 0 }
    let is_sink = if bound_sink_id >= 0 {
      id == bound_sink_id
    } else {
      sink_name.length() > 0 && name.contains(sink_name)
    }
    if is_sink {
      sink_found = true
      sink_err_delta = sink_err_delta + delta
      let r = match node_rates.get(id) {
        Some(v) => v
        None => 0
      }
      let q = match node_quanta.get(id) {
        Some(v) => v
        None => 0
      }
      if r == 48000 {
        sink_rate_ok = true
      }
      if expected_quantum <= 0 || q == expected_quantum {
        sink_quantum_ok = true
      }
    }
    let mut is_chrom = false
    if bound_chromium_ids.length() > 0 {
      for cid in bound_chromium_ids {
        if cid == id {
          is_chrom = true
        }
      }
    } else if name.to_lower().contains("chrom") {
      is_chrom = true
    }
    if is_chrom {
      chrom_found = true
      chrom_err_delta = chrom_err_delta + delta
    }
  }
  let passed = sink_found &&
    chrom_found &&
    sink_err_delta == 0 &&
    chrom_err_delta == 0 &&
    sink_rate_ok &&
    sink_quantum_ok
  let reason = if passed {
    "pw-top zero error deltas at 48000 Hz on bound sink and Chromium nodes"
  } else if !sink_found {
    "selected PipeWire sink node not found in pw-top log"
  } else if !chrom_found {
    "bound Chromium audio node not found in pw-top log"
  } else if sink_err_delta > 0 || chrom_err_delta > 0 {
    "pw-top xrun/error delta > 0 detected"
  } else if !sink_rate_ok {
    "selected sink sample rate != 48000 Hz"
  } else {
    "selected sink quantum mismatch"
  }
  {
    passed,
    selected_sink_err_delta: sink_err_delta,
    chromium_err_delta: chrom_err_delta,
    selected_sink_rate_ok: sink_rate_ok,
    selected_sink_quantum_ok: sink_quantum_ok,
    bound_sink_found: sink_found,
    bound_chromium_found: chrom_found,
    reason,
  }
}
