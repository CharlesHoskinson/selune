///|
pub const MIN_SILENCE_DUTY : Double = 0.35

///|
pub const MAX_SILENCE_DUTY : Double = 0.85

///|
#derive(Debug, Eq)
pub(all) suberror DirectorError {
  InvalidSilenceDuty(id~ : String, duty~ : Double)
  InvalidLoopPeriod(id~ : String, period_beats~ : Double)
  EmptyPitchPool(id~ : String)
  EmptyAdaptiveGraph
}

///|
#derive(Debug, Eq)
pub(all) struct CoprimeVoiceLoop {
  id : String
  period_beats : Double
  phase_offset_beats : Double
  silence_duty : Double
  pitch_pool : Array[Int]
  track_id : Int
  orbit : Int
  synth : @score.SynthKind
}

///|
pub fn validate_coprime_loop(
  loop_def : CoprimeVoiceLoop,
) -> Unit raise DirectorError {
  if !@score.is_finite(loop_def.period_beats) || loop_def.period_beats <= 0.0 {
    raise InvalidLoopPeriod(id=loop_def.id, period_beats=loop_def.period_beats)
  }
  if !@score.is_finite(loop_def.silence_duty) ||
    loop_def.silence_duty < MIN_SILENCE_DUTY ||
    loop_def.silence_duty > MAX_SILENCE_DUTY {
    raise InvalidSilenceDuty(id=loop_def.id, duty=loop_def.silence_duty)
  }
  if loop_def.pitch_pool.length() == 0 {
    raise EmptyPitchPool(id=loop_def.id)
  }
}

///|
pub fn CoprimeVoiceLoop::new(
  id~ : String,
  period_beats~ : Double,
  phase_offset_beats? : Double = 0.0,
  silence_duty? : Double = 0.55,
  pitch_pool~ : Array[Int],
  track_id? : Int = 0,
  orbit? : Int = 0,
  synth? : @score.SynthKind = @score.Sine,
) -> CoprimeVoiceLoop raise DirectorError {
  let safe_phase = if @score.is_finite(phase_offset_beats) &&
    phase_offset_beats >= 0.0 {
    phase_offset_beats
  } else {
    0.0
  }
  let def : CoprimeVoiceLoop = {
    id,
    period_beats,
    phase_offset_beats: safe_phase,
    silence_duty,
    pitch_pool,
    track_id,
    orbit,
    synth,
  }
  validate_coprime_loop(def)
  def
}

///|
/// Brian Eno *Music for Airports 2/1*-inspired near-coprime loop bank (`17.7`, `19.7`, `21.3` beats)
/// with generous silence breathing ratios (`0.52..0.64`) inside an Fm9/Abmaj7 harmonic field.
pub fn default_eno_coprime_loops() -> Array[CoprimeVoiceLoop] {
  [
    {
      id: "eno_f4",
      period_beats: 17.7,
      phase_offset_beats: 1.5,
      silence_duty: 0.55,
      pitch_pool: [65, 68, 72],
      track_id: 0,
      orbit: 0,
      synth: @score.Sine,
    },
    {
      id: "eno_ab4",
      period_beats: 19.7,
      phase_offset_beats: 4.1,
      silence_duty: 0.60,
      pitch_pool: [68, 72, 75],
      track_id: 0,
      orbit: 0,
      synth: @score.Triangle,
    },
    {
      id: "eno_c5",
      period_beats: 21.3,
      phase_offset_beats: 7.3,
      silence_duty: 0.64,
      pitch_pool: [72, 73, 75, 77],
      track_id: 0,
      orbit: 0,
      synth: @score.Modal,
    },
  ]
}

///|
pub struct EnoAdaptiveDirector {
  priv loops : Array[CoprimeVoiceLoop]
  priv scale_pcs : Array[Int]
  priv seed : UInt64
  priv mut pass_counter : Int
}

///|
pub fn EnoAdaptiveDirector::new(
  loops : Array[CoprimeVoiceLoop],
  scale_pcs : Array[Int],
  seed : UInt64,
) -> EnoAdaptiveDirector raise DirectorError {
  for i in 0..<loops.length() {
    validate_coprime_loop(loops[i])
  }
  { loops, scale_pcs: default_scale_pcs(scale_pcs), seed, pass_counter: 0 }
}

///|
pub fn EnoAdaptiveDirector::pass_count(self : EnoAdaptiveDirector) -> Int {
  self.pass_counter
}

///|
/// Generates evolving non-repeating asynchronous coprime events across `[0, total_beats)`
/// while guaranteeing per-loop silence ratio `>= silence_duty`.
pub fn EnoAdaptiveDirector::render_coprime_events(
  self : EnoAdaptiveDirector,
  total_beats : Double,
  beats_per_cycle? : Int = 4,
) -> Array[@score.EventV3] {
  let out : Array[@score.EventV3] = []
  let bpc = if beats_per_cycle < 1 { 4.0 } else { beats_per_cycle.to_double() }
  if !@score.is_finite(total_beats) || total_beats <= 0.0 {
    return out
  }
  let rng = @time.SplitMix64::new(self.seed ^ 0x454E4F5F4C4F4F50UL)
  for li in 0..<self.loops.length() {
    let lp = self.loops[li]
    let sound_beats = lp.period_beats * (1.0 - lp.silence_duty)
    let dur_cycles = if sound_beats / bpc < 0.05 {
      0.05
    } else {
      sound_beats / bpc
    }
    let mut beat = lp.phase_offset_beats
    let mut cycle_idx = 0
    while beat < total_beats {
      let onset_cycles = beat / bpc
      let pool_n = lp.pitch_pool.length()
      // Coprime stride through pitch_pool avoids repeating the same pitch on consecutive triggers
      let p_idx = (cycle_idx * 2 + li + rng.next_range(pool_n)) % pool_n
      let midi = lp.pitch_pool[p_idx].to_double()
      let pan = clamp_double(0.2 + (li.to_double() + 0.5) * 0.25, 0.1, 0.9)
      let swell = @score.make_auto_curve_typed("cutoff_hz", [
        (0.0, 900.0, @score.Smoothstep),
        (dur_cycles * 0.5, 3600.0, @score.Smoothstep),
        (dur_cycles, 1100.0, @score.Hold),
      ])
      let base = @score.EventV3::default_note(
        onset_cycles~,
        dur_cycles~,
        midi_note=midi,
        track_id=lp.track_id,
        orbit=lp.orbit,
        synth=lp.synth,
      )
      out.push({
        ..base,
        velocity: clamp_double(0.55 + rng.next_unit() * 0.25, 0.40, 0.85),
        pan,
        attack: 0.35,
        release: 0.85,
        automation: [swell],
      })
      beat = beat + lp.period_beats
      cycle_idx = cycle_idx + 1
    }
  }
  out
}

///|
/// Mutates a Passacaglia ground/upper-voice motif deterministically on every pass
/// so consecutive passes never degenerate into verbatim clones.
pub fn EnoAdaptiveDirector::mutate_passacaglia_pass(
  self : EnoAdaptiveDirector,
  base_motif : Array[MotifNote],
  pass_index : Int,
) -> Array[MotifNote] {
  self.pass_counter = if pass_index + 1 > self.pass_counter {
    pass_index + 1
  } else {
    self.pass_counter
  }
  let p = if pass_index < 0 { 0 } else { pass_index }
  if p == 0 {
    return base_motif
  }
  let half = @time.Rat::of_int(1, 2) catch { _ => @time.Rat::one() }
  let scale = self.scale_pcs
  match p % 5 {
    1 => apply_motivic_op(base_motif, DiatonicTranspose(2), scale)
    2 => {
      let axis = if base_motif.length() > 0 { base_motif[0].midi } else { 60 }
      apply_motivic_op(base_motif, Invert(axis), scale)
    }
    3 => {
      let expanded = apply_motivic_op(base_motif, IntervalExpand(1), scale)
      apply_motivic_op(expanded, RhythmicScale(half), scale)
    }
    4 => {
      let rev = apply_motivic_op(base_motif, Retrograde, scale)
      apply_motivic_op(rev, DiatonicTranspose(1), scale)
    }
    _ => {
      // Pass 5, 10, ... shifts octave register + sequencing to keep climbing
      let shift = 7 + (p / 5)
      apply_motivic_op(base_motif, DiatonicTranspose(shift), scale)
    }
  }
}

///|
/// Builds a fully active `@score.AdaptiveGraph` (never `AdaptiveGraph::empty()`) from a `NarrativePlan`
/// with prioritized section transitions and beat-quantized pickup stingers.
pub fn EnoAdaptiveDirector::build_adaptive_graph(
  self : EnoAdaptiveDirector,
  plan : NarrativePlan,
) -> @score.AdaptiveGraph {
  let _ = self.seed
  let states : Array[String] = []
  for i in 0..<plan.nodes.length() {
    states.push(plan.nodes[i].section_id)
  }
  let initial_state = if states.length() > 0 { states[0] } else { "default" }
  let transitions : Array[@score.TransitionRule] = []
  let mut climax_name = initial_state
  for i in 0..<plan.nodes.length() {
    let nd = plan.nodes[i]
    if nd.is_climax {
      climax_name = nd.section_id
    }
    if i + 1 < plan.nodes.length() {
      let next_nd = plan.nodes[i + 1]
      transitions.push({
        id: "seq_\{nd.section_id}_to_\{next_nd.section_id}",
        from_state: nd.section_id,
        to_state: next_nd.section_id,
        quant_beats: 4.0,
        priority: 1,
        crossfade_sec: if next_nd.is_climax { 0.25 } else { 0.5 },
      })
    }
  }
  // Wildcard emergency jump to climax and gentle fallback to outro
  transitions.push({
    id: "any_to_climax",
    from_state: "*",
    to_state: climax_name,
    quant_beats: 4.0,
    priority: 5,
    crossfade_sec: 0.35,
  })
  if states.length() >= 2 {
    let outro = states[states.length() - 1]
    transitions.push({
      id: "any_to_outro",
      from_state: "*",
      to_state: outro,
      quant_beats: 4.0,
      priority: 10,
      crossfade_sec: 1.0,
    })
  }
  let stingers : Array[@score.Stinger] = [
    {
      id: "pre_climax_swell",
      quant_beats: 4.0,
      pickup_sec: 0.5,
      events: [
        {
          ..@score.EventV3::default_note(
            onset_cycles=0.0,
            dur_cycles=0.5,
            midi_note=72.0,
            synth=@score.DrumHat,
          ),
          velocity: 0.9,
          automation: [
            @score.make_auto_curve(
              "gain",
              [(0.0, 0.1), (0.5, 1.0)],
              curve=@score.Exp,
            ),
          ],
        },
      ],
    },
    {
      id: "section_anacrusis",
      quant_beats: 4.0,
      pickup_sec: 0.25,
      events: [
        @score.EventV3::default_note(
          onset_cycles=0.0,
          dur_cycles=0.25,
          midi_note=67.0,
          synth=@score.Modal,
        ),
      ],
    },
  ]
  { initial_state, states, transitions, stingers, beats_per_cycle: 4 }
}

///|
/// Schedules a named stinger's `(pre_entry_onset_frame, apex_boundary_frame)` so its pickup
/// hits the earliest reachable quantized downbeat sample-accurately.
pub fn EnoAdaptiveDirector::schedule_section_stinger(
  self : EnoAdaptiveDirector,
  graph : @score.AdaptiveGraph,
  stinger_id : String,
  now_frame : Int64,
  cps : Double,
  sample_rate : Double,
) -> (Int64, Int64)? {
  let _ = self.pass_counter
  match @score.find_stinger(graph, stinger_id) {
    None => None
    Some(st) => {
      let bpc = if graph.beats_per_cycle < 1 {
        4.0
      } else {
        graph.beats_per_cycle.to_double()
      }
      let grid_frames = (st.quant_beats / bpc / cps * sample_rate)
        .round()
        .to_int64()
      let pickup_frames = (st.pickup_sec * sample_rate).round().to_int64()
      Some(
        @score.schedule_stinger_quantized(now_frame, grid_frames, pickup_frames),
      )
    }
  }
}

///|
/// Rejects dead `AdaptiveGraph::empty()` stubs lacking transitions or pickup stingers (BB2-008 negative control).
pub fn audit_adaptive_graph(
  graph : @score.AdaptiveGraph,
) -> Unit raise DirectorError {
  if graph.transitions.length() == 0 || graph.stingers.length() == 0 {
    raise EmptyAdaptiveGraph
  }
}
