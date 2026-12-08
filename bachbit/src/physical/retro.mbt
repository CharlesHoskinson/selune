///|
/// Full 21-parameter ZzFX configuration (including restored 21st filter parameter).
#derive(Debug, Eq)
pub(all) struct ZzfxParams {
  volume : Double
  randomness : Double
  frequency : Double
  attack : Double
  sustain : Double
  release : Double
  /// 0 sine, 1 triangle, 2 PolyBLEP saw, 3 clamped tan, 4 broadband seeded noise, 5 PolyBLEP square
  shape : Int
  shape_curve : Double
  slide : Double
  delta_slide : Double
  pitch_jump : Double
  pitch_jump_time : Double
  repeat_time : Double
  noise : Double
  modulation : Double
  bit_crush : Double
  delay : Double
  sustain_volume : Double
  decay : Double
  tremolo : Double
  /// 21st ZzFX parameter: > 0 lowpass Hz, < 0 highpass Hz, 0 bypass
  filter_hz : Double
}

///|
pub fn ZzfxParams::default() -> ZzfxParams {
  {
    volume: 1.0,
    randomness: 0.05,
    frequency: 220.0,
    attack: 0.0,
    sustain: 0.0,
    release: 0.1,
    shape: 0,
    shape_curve: 1.0,
    slide: 0.0,
    delta_slide: 0.0,
    pitch_jump: 0.0,
    pitch_jump_time: 0.0,
    repeat_time: 0.0,
    noise: 0.0,
    modulation: 0.0,
    bit_crush: 0.0,
    delay: 0.0,
    sustain_volume: 1.0,
    decay: 0.0,
    tremolo: 0.0,
    filter_hz: 0.0,
  }
}

///|
fn poly_blep(phase : Double, step : Double) -> Double {
  let dt = if step.abs() < 1.0e-6 { 1.0e-6 } else { step.abs() }
  if phase < dt {
    let x = phase / dt
    x + x - x * x - 1.0
  } else if phase > 1.0 - dt {
    let x = (phase - 1.0) / dt
    x * x + x + x + 1.0
  } else {
    0.0
  }
}

///|
/// Preallocated anti-aliased ZzFX retro sound-effect synthesizer.
pub struct ZzfxSynth {
  priv sample_rate : Double
  priv mut index : Int
  priv length : Int
  priv attack : Double
  priv decay : Double
  priv sustain : Double
  priv release : Double
  priv delay_frames : Int
  priv sustain_volume : Double
  priv volume : Double
  priv shape : Int
  priv curve : Double
  priv tremolo : Double
  priv noise_amt : Double
  priv mut phase : Double
  priv mut freq_step : Double
  priv mut start_freq_step : Double
  priv mut slide_step : Double
  priv start_slide_step : Double
  priv delta_slide_step : Double
  priv mod_step : Double
  priv jump_step : Double
  priv jump_time_frames : Double
  priv mut jump_count : Int
  priv repeat_frames : Int
  priv mut repeat_count : Int
  priv crush_stride : Int
  priv mut crush_count : Int
  priv mut held : Double
  priv filter_mode : Int // 0 bypass, 1 lowpass, -1 highpass
  priv svf : ZdfSvf
  priv echo_buf : FixedArray[Double]
  priv rng : Rng
}

///|
pub fn ZzfxSynth::new(
  params : ZzfxParams,
  sample_rate? : Double = 48000.0,
  seed? : UInt = 0x22F10005U,
) -> ZzfxSynth {
  let sr = sanitize_sample_rate(sample_rate)
  let rng = Rng::new(seed)
  let attack = clamp_double(params.attack, 0.0, 10.0) * sr + 9.0
  let decay = clamp_double(params.decay, 0.0, 10.0) * sr
  let sustain = clamp_double(params.sustain, 0.0, 10.0) * sr
  let release = clamp_double(params.release, 0.0, 10.0) * sr
  let delay_sec = clamp_double(params.delay, 0.0, 1.0)
  let delay_frames = (delay_sec * sr).floor().to_int()
  let length = (attack + decay + sustain + release).floor().to_int() + delay_frames

  let r = rng.next_bipolar()
  let rand_amt = clamp_double(params.randomness, 0.0, 1.0)
  let base_hz = clamp_double(params.frequency, 1.0, sr * 0.45) * (1.0 + rand_amt * r)
  let freq_step = base_hz / sr
  let slide_step = clamp_double(params.slide, -1000.0, 1000.0) * 500.0 / (sr * sr)
  let delta_slide_step = clamp_double(params.delta_slide, -1000.0, 1000.0) * 500.0 / (sr * sr * sr)
  let mod_step = clamp_double(params.modulation, 0.0, 10000.0) * TAU / sr
  let jump_step = clamp_double(params.pitch_jump, -10000.0, 10000.0) / sr
  let jump_time_frames = clamp_double(params.pitch_jump_time, 0.0, 60.0) * sr
  let repeat_frames = (clamp_double(params.repeat_time, 0.0, 60.0) * sr).floor().to_int()
  let crush_stride = (clamp_double(params.bit_crush, 0.0, 10.0) * 100.0 * sr / 44100.0).floor().to_int()

  let svf = ZdfSvf::new()
  let filter_mode = if params.filter_hz > 1.0 {
    svf.set_freq_q(params.filter_hz, 0.7071, sr)
    1
  } else if params.filter_hz < -1.0 {
    svf.set_freq_q(-params.filter_hz, 0.7071, sr)
    -1
  } else {
    0
  }

  let echo_cap = if delay_frames > 0 { delay_frames + 2 } else { 1 }
  {
    sample_rate: sr,
    index: 0,
    length: if length < 1 { 1 } else { length },
    attack,
    decay,
    sustain,
    release,
    delay_frames,
    sustain_volume: clamp_double(params.sustain_volume, 0.0, 2.0),
    volume: clamp_double(params.volume, 0.0, 4.0),
    shape: if params.shape < 0 { 0 } else if params.shape > 5 { 5 } else { params.shape },
    curve: clamp_double(params.shape_curve, 0.1, 10.0),
    tremolo: clamp_double(params.tremolo, 0.0, 1.0),
    noise_amt: clamp_double(params.noise, 0.0, 10.0),
    phase: 0.0,
    freq_step,
    start_freq_step: freq_step,
    slide_step,
    start_slide_step: slide_step,
    delta_slide_step,
    mod_step,
    jump_step,
    jump_time_frames,
    jump_count: 1,
    repeat_frames,
    repeat_count: 0,
    crush_stride,
    crush_count: 0,
    held: 0.0,
    filter_mode,
    svf,
    echo_buf: FixedArray::make(echo_cap, 0.0),
    rng,
  }
}

///|
pub fn ZzfxSynth::is_done(self : ZzfxSynth) -> Bool {
  self.index >= self.length
}

///|
pub fn ZzfxSynth::length(self : ZzfxSynth) -> Int {
  self.length
}

///|
pub fn ZzfxSynth::sample_rate(self : ZzfxSynth) -> Double {
  self.sample_rate
}

///|
fn ZzfxSynth::envelope(self : ZzfxSynth) -> Double {
  let i = self.index.to_double()
  let a = self.attack
  let d = self.decay
  let s = self.sustain
  let end = (self.length - self.delay_frames).to_double()
  if i < a {
    i / a
  } else if i < a + d {
    1.0 - (i - a) / (if d < 1.0 { 1.0 } else { d }) * (1.0 - self.sustain_volume)
  } else if i < a + d + s {
    self.sustain_volume
  } else if i < end {
    let rel = if self.release < 1.0 { 1.0 } else { self.release }
    (end - i) / rel * self.sustain_volume
  } else {
    0.0
  }
}

///|
fn ZzfxSynth::wave(self : ZzfxSynth, step : Double) -> Double {
  let p = self.phase - self.phase.floor()
  let t = p * TAU
  match self.shape {
    1 => 1.0 - 4.0 * ((p + 0.5).floor() - p).abs()
    2 => {
      // PolyBLEP anti-aliased sawtooth
      2.0 * p - 1.0 - poly_blep(p, step)
    }
    3 => clamp_double(@math.tan(t), -1.0, 1.0)
    4 => self.rng.next_bipolar() // true broadband seeded noise (fixes Walzer's periodic cubic-sine)
    5 => {
      // PolyBLEP anti-aliased square
      let naive = if p < 0.5 { 1.0 } else { -1.0 }
      let fall = p - 0.5
      let fall_wrap = fall - fall.floor()
      naive + poly_blep(p, step) - poly_blep(fall_wrap, step)
    }
    _ => @math.sin(t)
  }
}

///|
pub fn ZzfxSynth::tick(self : ZzfxSynth) -> Double {
  if self.is_done() {
    return 0.0
  }
  self.crush_count = self.crush_count + 1
  let step_now = clamp_double(self.freq_step, -0.45, 0.45)
  if self.crush_stride <= 1 || self.crush_count % self.crush_stride == 0 {
    let w = self.wave(step_now)
    let sign = if w < 0.0 { -1.0 } else { 1.0 }
    let mut s = sign * @math.pow(w.abs(), self.curve)
    if self.repeat_frames > 0 && self.tremolo > 0.0 {
      s = s * (1.0 - self.tremolo + self.tremolo * @math.sin(TAU * self.index.to_double() / self.repeat_frames.to_double()))
    }
    self.held = sanitize_finite(s * self.volume * self.envelope())
  }

  let mut out = self.held
  if self.delay_frames > 0 && self.echo_buf.length() > 1 {
    let cap = self.echo_buf.length()
    let echo = if self.index < self.delay_frames {
      0.0
    } else {
      let fade = if self.index < self.length - self.delay_frames {
        1.0
      } else {
        (self.length - self.index).to_double() / self.delay_frames.to_double()
      }
      fade * self.echo_buf[(self.index - self.delay_frames) % cap]
    }
    out = out * 0.5 + echo * 0.5
    self.echo_buf[self.index % cap] = sanitize_finite(out)
  }

  if self.filter_mode > 0 {
    out = self.svf.tick_lp(out)
  } else if self.filter_mode < 0 {
    out = self.svf.tick_hp(out)
  }

  // Advance pitch state
  self.slide_step = self.slide_step + self.delta_slide_step
  self.freq_step = clamp_double(self.freq_step + self.slide_step, -0.45, 0.45)
  let mod_factor = if self.mod_step != 0.0 {
    @math.cos(self.mod_step * self.index.to_double())
  } else {
    1.0
  }
  let f = self.freq_step * mod_factor
  let wobble = if self.noise_amt != 0.0 {
    self.noise_amt * self.rng.next_bipolar()
  } else {
    0.0
  }
  let next_phase = self.phase + f * (1.0 - wobble)
  self.phase = next_phase - next_phase.floor()

  if self.jump_count > 0 {
    self.jump_count = self.jump_count + 1
    if self.jump_count.to_double() > self.jump_time_frames && self.jump_time_frames > 0.0 {
      self.freq_step = clamp_double(self.freq_step + self.jump_step, -0.45, 0.45)
      self.start_freq_step = clamp_double(self.start_freq_step + self.jump_step, -0.45, 0.45)
      self.jump_count = 0
    }
  }
  if self.repeat_frames > 0 {
    self.repeat_count = self.repeat_count + 1
    if self.repeat_count % self.repeat_frames == 0 {
      self.freq_step = self.start_freq_step
      self.slide_step = self.start_slide_step
      if self.jump_count == 0 {
        self.jump_count = 1
      }
    }
  }
  self.index = self.index + 1
  sanitize_finite(out)
}

///|
/// Deterministic exact frame skip preserving slides, jumps, repeats, and echoes.
pub fn ZzfxSynth::skip_frames(self : ZzfxSynth, frames : Int) -> Unit {
  if frames <= 0 {
    return
  }
  let limit = if frames > self.length - self.index {
    self.length - self.index
  } else {
    frames
  }
  for _i in 0..<limit {
    let _ = self.tick()
  }
}

///|
pub fn ZzfxSynth::render_block(
  self : ZzfxSynth,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    out[i] = self.tick()
  }
}

///|
/// Safe bounded integer AST for Bytebeat synthesis.
/// Eliminates div-by-zero panics, mod-by-zero panics, and invalid shiftUB.
#derive(Debug, Eq)
pub(all) enum BytebeatExpr {
  VarT
  Const(Int)
  Add(BytebeatExpr, BytebeatExpr)
  Sub(BytebeatExpr, BytebeatExpr)
  Mul(BytebeatExpr, BytebeatExpr)
  SafeDiv(BytebeatExpr, BytebeatExpr)
  SafeMod(BytebeatExpr, BytebeatExpr)
  BitAnd(BytebeatExpr, BytebeatExpr)
  BitOr(BytebeatExpr, BytebeatExpr)
  BitXor(BytebeatExpr, BytebeatExpr)
  Shl(BytebeatExpr, BytebeatExpr)
  Shr(BytebeatExpr, BytebeatExpr)
}

///|
/// Classic Sierpinski harmony bytebeat: `t & (t >> 8)`.
pub fn BytebeatExpr::sierpinski() -> BytebeatExpr {
  BytebeatExpr::BitAnd(
    BytebeatExpr::VarT,
    BytebeatExpr::Shr(BytebeatExpr::VarT, BytebeatExpr::Const(8)),
  )
}

///|
/// Classic Viznut bytebeat: `t * ((t >> 12 | t >> 8) & 63 & (t >> 4))`.
pub fn BytebeatExpr::viznut_classic() -> BytebeatExpr {
  BytebeatExpr::Mul(
    BytebeatExpr::VarT,
    BytebeatExpr::BitAnd(
      BytebeatExpr::BitAnd(
        BytebeatExpr::BitOr(
          BytebeatExpr::Shr(BytebeatExpr::VarT, BytebeatExpr::Const(12)),
          BytebeatExpr::Shr(BytebeatExpr::VarT, BytebeatExpr::Const(8)),
        ),
        BytebeatExpr::Const(63),
      ),
      BytebeatExpr::Shr(BytebeatExpr::VarT, BytebeatExpr::Const(4)),
    ),
  )
}

///|
/// Evaluate a `BytebeatExpr` safely with depth bound `max_depth` and zero panics.
pub fn eval_bytebeat_bounded(
  expr : BytebeatExpr,
  t : Int,
  depth_left : Int,
) -> Int {
  if depth_left <= 0 {
    return 0
  }
  let next = depth_left - 1
  match expr {
    BytebeatExpr::VarT => t
    BytebeatExpr::Const(c) => c
    BytebeatExpr::Add(a, b) =>
      eval_bytebeat_bounded(a, t, next) + eval_bytebeat_bounded(b, t, next)
    BytebeatExpr::Sub(a, b) =>
      eval_bytebeat_bounded(a, t, next) - eval_bytebeat_bounded(b, t, next)
    BytebeatExpr::Mul(a, b) =>
      eval_bytebeat_bounded(a, t, next) * eval_bytebeat_bounded(b, t, next)
    BytebeatExpr::SafeDiv(a, b) => {
      let denom = eval_bytebeat_bounded(b, t, next)
      if denom == 0 {
        0
      } else {
        eval_bytebeat_bounded(a, t, next) / denom
      }
    }
    BytebeatExpr::SafeMod(a, b) => {
      let denom = eval_bytebeat_bounded(b, t, next)
      if denom == 0 {
        0
      } else {
        eval_bytebeat_bounded(a, t, next) % denom
      }
    }
    BytebeatExpr::BitAnd(a, b) =>
      eval_bytebeat_bounded(a, t, next) & eval_bytebeat_bounded(b, t, next)
    BytebeatExpr::BitOr(a, b) =>
      eval_bytebeat_bounded(a, t, next) | eval_bytebeat_bounded(b, t, next)
    BytebeatExpr::BitXor(a, b) =>
      eval_bytebeat_bounded(a, t, next) ^ eval_bytebeat_bounded(b, t, next)
    BytebeatExpr::Shl(a, b) => {
      let sh = eval_bytebeat_bounded(b, t, next) & 31
      eval_bytebeat_bounded(a, t, next) << sh
    }
    BytebeatExpr::Shr(a, b) => {
      let sh = eval_bytebeat_bounded(b, t, next) & 31
      eval_bytebeat_bounded(a, t, next) >> sh
    }
  }
}

///|
/// Safe bounded integer Bytebeat synthesizer outputting normalized `[-1.0, 1.0]` samples.
pub struct BytebeatSynth {
  priv sample_rate : Double
  priv mut expr : BytebeatExpr
  priv mut clock_hz : Double
  priv mut phase : Double
  priv mut last_tick : Int
  priv mut last_sample : Double
  priv max_depth : Int
}

///|
pub fn BytebeatSynth::new(
  expr : BytebeatExpr,
  sample_rate? : Double = 48000.0,
  clock_hz? : Double = 8000.0,
  max_depth? : Int = 32,
) -> BytebeatSynth {
  let sr = sanitize_sample_rate(sample_rate)
  {
    sample_rate: sr,
    expr,
    clock_hz: clamp_double(clock_hz, 500.0, sr),
    phase: 0.0,
    last_tick: -1,
    last_sample: 0.0,
    max_depth: if max_depth < 4 { 4 } else if max_depth > 128 { 128 } else { max_depth },
  }
}

///|
pub fn BytebeatSynth::set_expr(self : BytebeatSynth, expr : BytebeatExpr) -> Unit {
  self.expr = expr
  self.last_tick = -1
}

///|
pub fn BytebeatSynth::set_clock_hz(self : BytebeatSynth, hz : Double) -> Unit {
  self.clock_hz = clamp_double(hz, 500.0, self.sample_rate)
}

///|
pub fn BytebeatSynth::skip_frames(self : BytebeatSynth, frames : Int) -> Unit {
  if frames <= 0 {
    return
  }
  self.phase = self.phase + frames.to_double() * (self.clock_hz / self.sample_rate)
}

///|
pub fn BytebeatSynth::tick(self : BytebeatSynth) -> Double {
  let tick_idx = self.phase.floor().to_int()
  if tick_idx != self.last_tick {
    self.last_tick = tick_idx
    let raw = eval_bytebeat_bounded(self.expr, tick_idx, self.max_depth)
    let byte_val = raw & 255
    self.last_sample = byte_val.to_double() / 127.5 - 1.0
  }
  self.phase = self.phase + self.clock_hz / self.sample_rate
  sanitize_finite(self.last_sample)
}

///|
pub fn BytebeatSynth::render_block(
  self : BytebeatSynth,
  out : FixedArray[Double],
  frames : Int,
) -> Unit {
  let n = if frames < out.length() { frames } else { out.length() }
  if n <= 0 {
    return
  }
  for i in 0..<n {
    out[i] = self.tick()
  }
}
