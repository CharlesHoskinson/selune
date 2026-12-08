///|
/// Resampling quality mode for sample playback.
#derive(Debug, Eq)
pub(all) enum ResampleMode {
  Hermite4
  WindowedSinc8
  Adaptive
}

///|
/// Wraps an arbitrary sample tap index into [loop_start, loop_end) modulo loop length.
/// Guarantees loop_start <= result < loop_end whenever loop_start < loop_end.
pub fn wrap_loop_index(idx : Int, loop_start : Int, loop_end : Int) -> Int {
  let span = loop_end - loop_start
  if span <= 0 {
    return loop_start
  }
  let rel = (idx - loop_start) % span
  if rel < 0 {
    loop_start + rel + span
  } else {
    loop_start + rel
  }
}

///|
/// Computes a monotonic one-shot end-fade multiplier strictly clamped into [0.0, 1.0].
/// Must be evaluated before advancing the phase to avoid negative terminal-sample spikes.
pub fn clamp_end_fade(
  pos : Double,
  end_pos : Double,
  fade_frames : Double,
) -> Double {
  if fade_frames <= 0.0 {
    return if pos < end_pos { 1.0 } else { 0.0 }
  }
  let rem = end_pos - pos
  if rem <= 0.0 {
    0.0
  } else if rem >= fade_frames {
    1.0
  } else {
    rem / fade_frames
  }
}

///|
/// Zero-order modified Bessel function of the first kind I_0(x) for Kaiser windowing.
fn bessel_i0(x : Double) -> Double {
  let half_x = x * 0.5
  let mut sum = 1.0
  let mut term = 1.0
  for k in 1..<=18 {
    let kf = k.to_double()
    term = term * (half_x * half_x) / (kf * kf)
    sum = sum + term
    if term < 1.0e-15 * sum {
      break
    }
  }
  sum
}

///|
/// Normalized sinc function sin(pi * x) / (pi * x).
fn sinc(x : Double) -> Double {
  let ax = x.abs()
  if ax < 1.0e-9 {
    1.0
  } else {
    let px = PI * x
    @math.sin(px) / px
  }
}

///|
/// Kaiser window evaluated at signed offset `u` within [-half_width, +half_width].
fn kaiser_win(u : Double, half_width : Double, beta : Double) -> Double {
  if half_width <= 0.0 {
    return 1.0
  }
  let ratio = u / half_width
  let sq = 1.0 - ratio * ratio
  if sq <= 0.0 {
    0.0
  } else {
    bessel_i0(beta * sq.sqrt()) / bessel_i0(beta)
  }
}

///|
/// Resolves a signed tap index against buffer bounds and optional sustain loop wrapping.
fn resolve_tap_index(
  tap : Int,
  buf_len : Int,
  loop_start : Int,
  loop_end : Int,
  wrap_loop : Bool,
) -> Int {
  let last = buf_len - 1
  if wrap_loop && loop_end > loop_start {
    let wrapped = wrap_loop_index(tap, loop_start, loop_end)
    if wrapped < 0 {
      0
    } else if wrapped > last {
      last
    } else {
      wrapped
    }
  } else if tap < 0 {
    0
  } else if tap > last {
    last
  } else {
    tap
  }
}

///|
/// Evaluates 4-point cubic Hermite (Catmull-Rom) interpolation with loop-aware tap wrapping.
pub fn eval_hermite4(
  data : FixedArray[Double],
  pos : Double,
  loop_start : Int,
  loop_end : Int,
  wrap_loop : Bool,
) -> Double {
  let n = data.length()
  if n == 0 {
    return 0.0
  }
  let j = pos.floor().to_int()
  let t = pos - j.to_double()
  let i0 = resolve_tap_index(j - 1, n, loop_start, loop_end, wrap_loop)
  let i1 = resolve_tap_index(j, n, loop_start, loop_end, wrap_loop)
  let i2 = resolve_tap_index(j + 1, n, loop_start, loop_end, wrap_loop)
  let i3 = resolve_tap_index(j + 2, n, loop_start, loop_end, wrap_loop)
  let a = data[i0]
  let b = data[i1]
  let c = data[i2]
  let d = data[i3]
  let c1 = 0.5 * (c - a)
  let c2 = a - 2.5 * b + 2.0 * c - 0.5 * d
  let c3 = 0.5 * (d - a) + 1.5 * (b - c)
  ((c3 * t + c2) * t + c1) * t + b
}

///|
/// Evaluates Kaiser-windowed sinc interpolation whose lowpass cutoff automatically scales
/// to output Nyquist when `rate > 1.0`, wrapping tap indices modulo loop length when looping.
pub fn eval_windowed_sinc(
  data : FixedArray[Double],
  pos : Double,
  rate : Double,
  loop_start : Int,
  loop_end : Int,
  wrap_loop : Bool,
  base_half_taps? : Int = 4,
) -> Double {
  let n = data.length()
  if n == 0 {
    return 0.0
  }
  let abs_rate = rate.abs()
  let cutoff = if abs_rate > 1.0 { 1.0 / abs_rate } else { 1.0 }
  let scaled_half = if abs_rate > 1.0 {
    (base_half_taps.to_double() * abs_rate).ceil().to_int()
  } else {
    base_half_taps
  }
  let half = if scaled_half < 4 {
    4
  } else if scaled_half > 32 {
    32
  } else {
    scaled_half
  }
  let half_f = half.to_double()
  let j = pos.floor().to_int()
  let frac = pos - j.to_double()
  let mut acc = 0.0
  let mut wsum = 0.0
  for k = -half + 1; k <= half; k = k + 1 {
    let x = k.to_double() - frac
    let w = sinc(x * cutoff) * kaiser_win(x, half_f, 6.5)
    let idx = resolve_tap_index(j + k, n, loop_start, loop_end, wrap_loop)
    acc = acc + data[idx] * w
    wsum = wsum + w
  }
  if wsum.abs() > 1.0e-12 {
    acc / wsum
  } else {
    acc
  }
}

///|
/// Stateful zero-allocation sample voice resampler supporting Hermite4, WindowedSinc8,
/// Adaptive anti-aliased resampling, loop-wrapped taps, ping-pong loops, and clamped end-fade.
pub struct Resampler {
  mut pos : Double
  mut rate : Double
  mut direction : Double
  mut in_loop : Bool
  mut finished : Bool
  mode : ResampleMode
  loop_mode : LoopMode
  loop_start : Int
  loop_end : Int
  fade_frames : Double
}

///|
/// Constructs a Resampler configured for a given playback rate, mode, and sustain loop span.
pub fn Resampler::new(
  rate : Double,
  mode? : ResampleMode = Adaptive,
  loop_mode? : LoopMode = NoLoop,
  loop_start? : Int = 0,
  loop_end? : Int = 0,
  fade_frames? : Double = 64.0,
) -> Resampler {
  let valid_loop = match loop_mode {
    ForwardLoop | SustainLoop | PingPong => loop_end > loop_start && loop_start >= 0
    NoLoop | OneShot => false
  }
  let start_in_loop = valid_loop && loop_start == 0
  {
    pos: 0.0,
    rate: rate.abs(),
    direction: if rate < 0.0 { -1.0 } else { 1.0 },
    in_loop: start_in_loop,
    finished: false,
    mode,
    loop_mode,
    loop_start: if valid_loop { loop_start } else { 0 },
    loop_end: if valid_loop { loop_end } else { 0 },
    fade_frames,
  }
}

///|
/// Updates the playback rate (supports live pitch modulation and direction changes).
pub fn Resampler::set_rate(self : Resampler, rate : Double) -> Unit {
  self.rate = rate.abs()
  self.direction = if rate < 0.0 { -1.0 } else { 1.0 }
}

///|
/// Sets a new playback position (in source sample frames).
pub fn Resampler::seek(self : Resampler, pos : Double) -> Unit {
  self.pos = pos
  self.finished = false
  if self.loop_end > self.loop_start && pos >= self.loop_start.to_double() {
    self.in_loop = true
  }
}

///|
/// Evaluates one channel at the current phase using the configured ResampleMode.
fn Resampler::eval_channel(
  self : Resampler,
  data : FixedArray[Double],
  wrap_loop : Bool,
) -> Double {
  match self.mode {
    Hermite4 =>
      eval_hermite4(data, self.pos, self.loop_start, self.loop_end, wrap_loop)
    WindowedSinc8 =>
      eval_windowed_sinc(
        data,
        self.pos,
        self.rate,
        self.loop_start,
        self.loop_end,
        wrap_loop,
      )
    Adaptive =>
      if self.rate > 1.0 {
        eval_windowed_sinc(
          data,
          self.pos,
          self.rate,
          self.loop_start,
          self.loop_end,
          wrap_loop,
        )
      } else {
        eval_hermite4(
          data,
          self.pos,
          self.loop_start,
          self.loop_end,
          wrap_loop,
        )
      }
  }
}

///|
/// Renders up to `frames` stereo frames directly into caller-owned FixedArrays (zero allocation).
/// Returns the number of frames rendered before stopping (equals `frames` while active/looping).
pub fn Resampler::render_block(
  self : Resampler,
  sample : AudioSample,
  out_l : FixedArray[Double],
  out_r : FixedArray[Double],
  frames : Int,
) -> Int {
  let buf_len = sample.frames
  if buf_len <= 0 || self.finished {
    return 0
  }
  let max_n = if frames < out_l.length() { frames } else { out_l.length() }
  let limit = if max_n < out_r.length() { max_n } else { out_r.length() }
  let end_f = buf_len.to_double()
  let has_loop = self.loop_end > self.loop_start && self.loop_end <= buf_len
  let ls_f = self.loop_start.to_double()
  let le_f = self.loop_end.to_double()
  let loop_len_f = le_f - ls_f
  let mut rendered = 0
  for i in 0..<limit {
    if has_loop {
      match self.loop_mode {
        ForwardLoop | SustainLoop => {
          if self.pos >= ls_f {
            self.in_loop = true
          }
          if self.pos >= le_f {
            let offset = self.pos - ls_f
            let wraps = (offset / loop_len_f).floor()
            self.pos = ls_f + (offset - wraps * loop_len_f)
            self.in_loop = true
          } else if self.pos < ls_f && self.in_loop {
            let offset = self.pos - ls_f
            let wraps = (offset / loop_len_f).floor()
            self.pos = ls_f + (offset - wraps * loop_len_f)
          }
        }
        PingPong => {
          if self.pos >= ls_f {
            self.in_loop = true
          }
          if self.pos >= le_f {
            self.pos = le_f - (self.pos - le_f)
            if self.pos < ls_f {
              self.pos = ls_f
            }
            self.direction = -1.0
            self.in_loop = true
          } else if self.pos < ls_f && self.in_loop {
            self.pos = ls_f + (ls_f - self.pos)
            if self.pos >= le_f {
              self.pos = le_f - 1.0e-6
            }
            self.direction = 1.0
          }
        }
        NoLoop | OneShot => ()
      }
    } else if self.pos < 0.0 || self.pos >= end_f {
      self.finished = true
      break
    }
    let wrap_now = has_loop &&
      self.in_loop &&
      (match self.loop_mode {
        ForwardLoop | SustainLoop => true
        _ => false
      })
    // Compute monotonic clamped end-fade BEFORE advancing pos.
    let edge = if has_loop {
      1.0
    } else {
      clamp_end_fade(self.pos, end_f, self.fade_frames * self.rate.max(1.0))
    }
    let l = self.eval_channel(sample.left, wrap_now) * edge
    let r = match sample.right {
      Some(rbuf) => self.eval_channel(rbuf, wrap_now) * edge
      None => l
    }
    out_l[i] = l
    out_r[i] = r
    rendered = i + 1
    self.pos = self.pos + self.rate * self.direction
  }
  rendered
}
