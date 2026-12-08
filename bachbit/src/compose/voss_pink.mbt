///|
/// Shared generative composition types, errors, 1/f Voss-McCartney fractal melody
/// generator with strong-beat chord gravity, spectral slope verifier, and @music bridges.

///|
#derive(Debug, Eq)
pub(all) suberror ComposeError {
  InvalidConfig(message~ : String)
  DurationConservationFailed(
    rule_lhs~ : Int,
    sum_str~ : String,
    message~ : String,
  )
  InvalidLSystemRule(message~ : String)
  FuelExhausted(limit~ : Int)
  InvalidSieveModulus(modulus~ : Int, message~ : String)
  InvalidOracleInput(message~ : String)
  InvalidBeamInput(message~ : String)
}

///|
#derive(Debug, Eq)
pub(all) struct ComposedNote {
  onset : @time.Rat
  dur : @time.Rat
  midi : Int
  velocity : Double
  voice : Int
  is_strong_beat : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct PinkMelodyConfig {
  alpha : Double
  bars : Int
  root_midi : Int
  scale_pcs : Array[Int]
  chord_pcs_per_bar : Array[Array[Int]]
  seed : UInt64
  density_rest_prob : Double
  phrase_arch_semis : Double
}

///|
pub fn PinkMelodyConfig::new(
  alpha? : Double = 1.0,
  bars? : Int = 8,
  root_midi? : Int = 62,
  scale_pcs? : Array[Int] = [2, 4, 5, 7, 9, 10, 0],
  chord_pcs_per_bar? : Array[Array[Int]] = [
    [2, 5, 9],
    [10, 2, 5],
    [7, 10, 2],
    [9, 1, 4],
  ],
  seed? : UInt64 = 0x5741_4C5A_0000_0009UL,
  density_rest_prob? : Double = 0.22,
  phrase_arch_semis? : Double = 5.0,
) -> PinkMelodyConfig {
  {
    alpha,
    bars,
    root_midi,
    scale_pcs,
    chord_pcs_per_bar,
    seed,
    density_rest_prob,
    phrase_arch_semis,
  }
}

///|
fn rat_of_int_safe(num : Int, den : Int) -> @time.Rat {
  @time.Rat::of_int(num, den) catch {
    _ => @time.Rat::zero()
  }
}

///|
fn clamp_double(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
fn soft_reflect(x : Double, lo : Double, hi : Double) -> Double {
  if hi <= lo {
    return lo
  }
  let mut v = x
  let mut guard_iter = 0
  while (v < lo || v > hi) && guard_iter < 8 {
    if v < lo {
      v = lo + (lo - v)
    } else if v > hi {
      v = hi - (v - hi)
    }
    guard_iter = guard_iter + 1
  }
  clamp_double(v, lo, hi)
}

///|
fn has_pitch_class(pcs : Array[Int], pc : Int) -> Bool {
  let norm = @harmony.mod_pos(pc, 12)
  for p in pcs {
    if @harmony.mod_pos(p, 12) == norm {
      return true
    }
  }
  false
}

///|
/// Snaps a continuous MIDI target to the nearest MIDI integer within `[lo, hi]`
/// whose pitch class belongs to `allowed_pcs`.
fn snap_midi_to_pcs(
  target : Double,
  allowed_pcs : Array[Int],
  lo : Int,
  hi : Int,
) -> Int {
  let center = clamp_double(
    (target + 0.5).floor(),
    lo.to_double(),
    hi.to_double(),
  ).to_int()
  if allowed_pcs.length() == 0 {
    return center
  }
  let mut best = center
  let mut best_dist = 1000000.0
  let mut found = false
  for cand = lo; cand <= hi; cand = cand + 1 {
    if has_pitch_class(allowed_pcs, cand) {
      let d = (cand.to_double() - target).abs()
      if !found || d < best_dist {
        best = cand
        best_dist = d
        found = true
      }
    }
  }
  best
}

///|
/// Golden-ratio phrase arch in `[0.0, 1.0]`: rises smoothly to peak at `phi ~ 0.618`,
/// then resolves gently back toward `0.0` at the cadence.
fn golden_phrase_arch(step : Int, total_steps : Int) -> Double {
  if total_steps <= 1 {
    return 0.0
  }
  let t = step.to_double() / (total_steps - 1).to_double()
  let phi = 0.61803398875
  if t <= phi {
    let u = t / phi
    @math.sin(u * @math.PI * 0.5)
  } else {
    let u = (t - phi) / (1.0 - phi)
    @math.cos(u * @math.PI * 0.5)
  }
}

///|
/// Generates a deterministic 1/f Voss-McCartney fractal melody (`@time.PinkVoss`)
/// with strong-beat chord-tone gravity, weak-beat scale passing tones, a secondary
/// slow 1/f rest/density breathing stream, and a 1/f micro-velocity contour.
pub fn generate_pink_melody(
  cfg : PinkMelodyConfig,
  steps_per_bar? : Int = 8,
) -> Array[ComposedNote] {
  if cfg.bars <= 0 || steps_per_bar <= 0 {
    return []
  }
  let total_steps = cfg.bars * steps_per_bar
  let lo_midi = if cfg.root_midi - 12 > 24 { cfg.root_midi - 12 } else { 24 }
  let hi_midi = if cfg.root_midi + 19 < 108 { cfg.root_midi + 19 } else { 108 }
  let pitch_voss = @time.PinkVoss::new(cfg.seed, alpha=cfg.alpha, octaves=10)
  let rest_voss = @time.PinkVoss::new(
    cfg.seed ^ 0x9E37_79B9_7F4A_7C15UL,
    alpha=1.2,
    octaves=6,
  )
  let vel_voss = @time.PinkVoss::new(
    cfg.seed ^ 0xBF58_476D_1CE4_E5B9UL,
    alpha=1.0,
    octaves=8,
  )
  let step_dur = rat_of_int_safe(1, steps_per_bar)
  let rest_prob = clamp_double(cfg.density_rest_prob, 0.0, 0.85)
  let out : Array[ComposedNote] = Array(capacity=total_steps)
  for i = 0; i < total_steps; i = i + 1 {
    let bar = i / steps_per_bar
    let step_in_bar = i % steps_per_bar
    let is_downbeat = step_in_bar == 0
    let is_strong = is_downbeat ||
      (steps_per_bar >= 4 && step_in_bar == steps_per_bar / 2)
    let p_val = pitch_voss.next()
    let r_val = rest_voss.next()
    let v_val = vel_voss.next()
    // Secondary slow 1/f stream breathes rests on weak/non-downbeat slots
    if !is_downbeat && rest_prob > 0.0 {
      let breathe = (r_val + 1.0) * 0.5
      if breathe < rest_prob {
        continue
      }
    }
    let arch = cfg.phrase_arch_semis * golden_phrase_arch(i, total_steps)
    let raw_target = soft_reflect(
      cfg.root_midi.to_double() + arch + p_val * 12.0,
      lo_midi.to_double(),
      hi_midi.to_double(),
    )
    let active_chord : Array[Int] = if cfg.chord_pcs_per_bar.length() > 0 {
      cfg.chord_pcs_per_bar[bar % cfg.chord_pcs_per_bar.length()]
    } else {
      cfg.scale_pcs
    }
    let midi = if is_strong && active_chord.length() > 0 {
      snap_midi_to_pcs(raw_target, active_chord, lo_midi, hi_midi)
    } else {
      snap_midi_to_pcs(raw_target, cfg.scale_pcs, lo_midi, hi_midi)
    }
    let base_vel = if is_downbeat {
      0.78
    } else if is_strong {
      0.70
    } else {
      0.58
    }
    let velocity = clamp_double(base_vel + v_val * 0.16, 0.25, 0.96)
    let onset = rat_of_int_safe(i, steps_per_bar)
    out.push({
      onset,
      dur: step_dur,
      midi,
      velocity,
      voice: 0,
      is_strong_beat: is_strong,
    })
  }
  out
}

///|
/// Alias matching the design document name for fractal melody synthesis.
pub fn generate_fractal_melody(
  cfg : PinkMelodyConfig,
  steps_per_bar? : Int = 8,
) -> Array[ComposedNote] {
  generate_pink_melody(cfg, steps_per_bar~)
}

///|
/// Estimates the spectral power-law exponent `alpha` (`S(f) ~ 1/f^alpha`) of a
/// sequence via ordinary least-squares fit on the log-log DFT periodogram.
/// White noise yields `~0.0`, pink 1/f noise yields `~1.0`, Brownian yields `~2.0`.
pub fn estimate_spectral_slope(series : Array[Double]) -> Double {
  let n = series.length()
  if n < 16 {
    return 0.0
  }
  let mut mean = 0.0
  for v in series {
    mean = mean + v
  }
  mean = mean / n.to_double()
  let half = n / 2
  let mut sum_x = 0.0
  let mut sum_y = 0.0
  let mut sum_xx = 0.0
  let mut sum_xy = 0.0
  let mut count = 0.0
  let two_pi_over_n = 2.0 * @math.PI / n.to_double()
  for k = 1; k <= half; k = k + 1 {
    let mut re = 0.0
    let mut im = 0.0
    let wk = two_pi_over_n * k.to_double()
    for t = 0; t < n; t = t + 1 {
      let centered = series[t] - mean
      let ang = wk * t.to_double()
      re = re + centered * @math.cos(ang)
      im = im - centered * @math.sin(ang)
    }
    let power = re * re + im * im
    if power > 1.0e-18 {
      let lx = @math.log10(k.to_double())
      let ly = @math.log10(power)
      sum_x = sum_x + lx
      sum_y = sum_y + ly
      sum_xx = sum_xx + lx * lx
      sum_xy = sum_xy + lx * ly
      count = count + 1.0
    }
  }
  if count < 2.0 {
    return 0.0
  }
  let denom = count * sum_xx - sum_x * sum_x
  if denom.abs() < 1.0e-12 {
    return 0.0
  }
  let slope = (count * sum_xy - sum_x * sum_y) / denom
  -slope
}

///|
/// Converts an array of `ComposedNote` events into a polyphonic `@music.Music[Int]`
/// grouped by `voice` with exact rational rest gaps between consecutive onsets.
pub fn composed_to_music(notes : Array[ComposedNote]) -> @music.Music[Int] {
  if notes.length() == 0 {
    return @music.Rest(@time.Rat::zero())
  }
  let mut max_voice = 0
  for n in notes {
    if n.voice > max_voice {
      max_voice = n.voice
    }
  }
  let voice_lines : Array[@music.Music[Int]] = []
  for v = 0; v <= max_voice; v = v + 1 {
    let vnotes : Array[ComposedNote] = []
    for n in notes {
      if n.voice == v {
        vnotes.push(n)
      }
    }
    if vnotes.length() == 0 {
      continue
    }
    vnotes.sort_by((a, b) => a.onset.compare(b.onset))
    let items : Array[@music.Music[Int]] = []
    let mut cursor = @time.Rat::zero()
    for n in vnotes {
      if n.onset > cursor {
        items.push(@music.Rest(n.onset - cursor))
        cursor = n.onset
      }
      items.push(@music.Note(n.dur, n.midi))
      cursor = n.onset + n.dur
    }
    voice_lines.push(@music.line(items))
  }
  if voice_lines.length() == 0 {
    @music.Rest(@time.Rat::zero())
  } else if voice_lines.length() == 1 {
    voice_lines[0]
  } else {
    @music.chord(voice_lines)
  }
}

///|
/// Converts `ComposedNote` events into `(onset, dur, @music.ControlMap)` triples.
pub fn composed_to_control_maps(
  notes : Array[ComposedNote],
) -> Array[(@time.Rat, @time.Rat, @music.ControlMap)] {
  let out : Array[(@time.Rat, @time.Rat, @music.ControlMap)] = Array(
    capacity=notes.length(),
  )
  for n in notes {
    let cm = @music.ControlMap::note(n.midi).with_velocity(n.velocity)
    out.push((n.onset, n.dur, cm))
  }
  out
}
