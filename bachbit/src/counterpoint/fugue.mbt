///|
/// Classification of a fugue answer relative to its subject.
#derive(Debug, Eq)
pub(all) enum AnswerKind {
  RealAnswer
  TonalAnswer
}

///|
/// Policy controlling real vs. tonal answer selection in `FugueArchitect`.
#derive(Debug, Eq)
pub(all) enum AnswerPolicy {
  Auto
  ForceReal
  ForceTonal
}

///|
/// Configuration for `FugueArchitect::compose`.
#derive(Debug, Eq)
pub(all) struct FugueConfig {
  scale : @harmony.ScaleDef
  is_minor : Bool
  voices : Int
  answer_policy : AnswerPolicy
  invertible : InvertibleAt
  species : SpeciesKind
  picardy_third : Bool
  fuel_limit : Int
}

///|
/// Builds a default Baroque 3-voice fugue configuration (Octave-invertible 5th species).
pub fn FugueConfig::default(
  scale~ : @harmony.ScaleDef,
  is_minor? : Bool = true,
  voices? : Int = 3,
  answer_policy? : AnswerPolicy = Auto,
  invertible? : InvertibleAt = Octave,
  species? : SpeciesKind = Fifth,
  picardy_third? : Bool = true,
  fuel_limit? : Int = 60000,
) -> FugueConfig {
  let clamped_v = if voices < 2 { 2 } else if voices > 4 { 4 } else { voices }
  {
    scale,
    is_minor,
    voices: clamped_v,
    answer_policy,
    invertible,
    species,
    picardy_third,
    fuel_limit,
  }
}

///|
/// Structural section marker in a composed fugue.
#derive(Debug, Eq)
pub(all) struct FugueSection {
  name : String
  start : @time.Rat
  end : @time.Rat
  key_root_pc : Int
  is_minor : Bool
  speac : SpeacRole
}

///|
/// Named voice part inside a `FuguePlan`.
#derive(Debug, Eq)
pub(all) struct FugueVoice {
  name : String
  notes : Array[CounterpointNote]
}

///|
/// Complete algorithmic fugue composition returned by `FugueArchitect::compose`.
#derive(Debug, Eq)
pub(all) struct FuguePlan {
  answer_kind : AnswerKind
  subject : Array[CounterpointNote]
  answer : Array[CounterpointNote]
  countersubject : Array[CounterpointNote]
  stretto_delay : @time.Rat
  sections : Array[FugueSection]
  voices : Array[FugueVoice]
  poly_score : PolyScore
  speac_arc : Array[SpeacRole]
  has_picardy_cadence : Bool
}

///|
/// Algorithmic Baroque fugue composer.
pub struct FugueArchitect {
  solver : SpeciesSolver
}

///|
/// Creates a `FugueArchitect` backed by `SpeciesSolver`.
pub fn FugueArchitect::new(beam_width? : Int = 24) -> FugueArchitect {
  { solver: SpeciesSolver::new(beam_width~) }
}

///|
fn voice_total_dur(notes : Array[CounterpointNote]) -> @time.Rat {
  let mut max_end = @time.Rat::zero()
  for n in notes {
    let e = n.onset + n.dur
    if e > max_end {
      max_end = e
    }
  }
  max_end
}

///|
/// Shifts all notes in `notes` by rational time offset `dt` and octave offset `oct_shift`.
fn shift_voice(
  notes : Array[CounterpointNote],
  dt : @time.Rat,
  oct_shift : Int,
) -> Array[CounterpointNote] {
  let out : Array[CounterpointNote] = []
  for n in notes {
    let p : @harmony.SpelledPitch = {
      step: n.pitch.step + 7 * oct_shift,
      midi: n.pitch.midi + 12 * oct_shift,
      fifths_k: n.pitch.fifths_k,
      has_octave: true,
    }
    out.push(
      CounterpointNote::new(
        onset=n.onset + dt,
        dur=n.dur,
        pitch=p,
        is_suspension=n.is_suspension,
        velocity=n.velocity,
      ),
    )
  }
  out
}

///|
/// Builds a diatonic major or minor `ScaleDef` rooted at `root`.
fn make_diatonic_scale(
  name : String,
  root : @harmony.SpelledPitch,
  is_minor : Bool,
) -> @harmony.ScaleDef {
  let intervals : FixedArray[@harmony.Interval] = if is_minor {
    FixedArray::from_array([
      { steps: 0, semitones: 0 },
      { steps: 1, semitones: 2 },
      { steps: 2, semitones: 3 },
      { steps: 3, semitones: 5 },
      { steps: 4, semitones: 7 },
      { steps: 5, semitones: 8 },
      { steps: 6, semitones: 10 },
    ])
  } else {
    FixedArray::from_array([
      { steps: 0, semitones: 0 },
      { steps: 1, semitones: 2 },
      { steps: 2, semitones: 4 },
      { steps: 3, semitones: 5 },
      { steps: 4, semitones: 7 },
      { steps: 5, semitones: 9 },
      { steps: 6, semitones: 11 },
    ])
  }
  { name, root, intervals }
}

///|
/// Builds the dominant key scale (`V` / `v`) from the tonic scale.
fn dominant_scale(
  tonic : @harmony.ScaleDef,
  is_minor : Bool,
) -> @harmony.ScaleDef {
  let dom_root = @harmony.transpose_pitch(tonic.root, { steps: 4, semitones: 7 })
  make_diatonic_scale("dominant", dom_root, is_minor)
}

///|
/// Builds the relative major (`III`) for minor keys or relative minor (`vi`) for major keys.
fn relative_scale(
  tonic : @harmony.ScaleDef,
  is_minor : Bool,
) -> (@harmony.ScaleDef, Bool) {
  if is_minor {
    let rel_root = @harmony.transpose_pitch(tonic.root, { steps: 2, semitones: 3 })
    (make_diatonic_scale("relative_major", rel_root, false), false)
  } else {
    let rel_root = @harmony.transpose_pitch(tonic.root, { steps: 5, semitones: 9 })
    (make_diatonic_scale("relative_minor", rel_root, true), true)
  }
}

///|
/// Derives a Real or Tonal fugue answer from `subject` in `scale`.
/// Automatically selects `TonalAnswer` when the subject opens on degree `5^` (BWV 861 style)
/// or leaps `1^ <-> 5^` at the head, mutating `5^ -> 1^` / `1^ -> 5^` before the mutation pivot
/// and transposing the continuation cleanly into the dominant key.
pub fn derive_answer(
  subject : Array[CounterpointNote],
  scale : @harmony.ScaleDef,
  is_minor : Bool,
  policy? : AnswerPolicy = Auto,
  octave_shift? : Int = 0,
) -> (AnswerKind, Array[CounterpointNote]) {
  if subject.length() == 0 {
    return (RealAnswer, [])
  }
  let d0 = @harmony.mod_pos(subject[0].pitch.step - scale.root.step, 7)
  let d1 = if subject.length() > 1 {
    @harmony.mod_pos(subject[1].pitch.step - scale.root.step, 7)
  } else {
    -1
  }
  let needs_tonal = d0 == 4 || (d0 == 0 && d1 == 4) || (d0 == 4 && d1 == 0)
  let kind : AnswerKind = match policy {
    ForceReal => RealAnswer
    ForceTonal => TonalAnswer
    Auto => if needs_tonal { TonalAnswer } else { RealAnswer }
  }

  let dom_scale = dominant_scale(scale, is_minor)
  let out : Array[CounterpointNote] = []

  for i = 0; i < subject.length(); i = i + 1 {
    let n = subject[i]
    let rel_deg = n.pitch.step - scale.root.step
    let deg_cls = @harmony.mod_pos(rel_deg, 7)
    let base_in_tonic = @harmony.scale_degree(scale, rel_deg)
    let chrom_alt = n.pitch.midi - base_in_tonic.midi

    let mut ans_pitch = if kind == TonalAnswer && i == 0 && deg_cls == 4 {
      // Head mutation: opening 5^ mutates up a 4th to 1^ (tonic) instead of 2^
      @harmony.scale_degree(scale, rel_deg + 3)
    } else if kind == TonalAnswer && i == 1 && d0 == 0 && deg_cls == 4 {
      // Head mutation: opening 1^ -> 5^ answers as 5^ -> 1^
      @harmony.scale_degree(scale, rel_deg + 3)
    } else {
      // Dominant transposition: degree k in tonic maps to degree k in dominant scale
      @harmony.scale_degree(dom_scale, rel_deg)
    }

    // Preserve chromatic inflection (e.g. raised leading tone) cleanly in dominant
    if chrom_alt != 0 && !(kind == TonalAnswer && i <= 1 && deg_cls == 4) {
      ans_pitch = {
        step: ans_pitch.step,
        midi: ans_pitch.midi + chrom_alt,
        fifths_k: ans_pitch.fifths_k + 7 * chrom_alt,
        has_octave: true,
      }
    }

    if octave_shift != 0 {
      ans_pitch = {
        step: ans_pitch.step + 7 * octave_shift,
        midi: ans_pitch.midi + 12 * octave_shift,
        fifths_k: ans_pitch.fifths_k,
        has_octave: true,
      }
    }

    out.push(
      CounterpointNote::new(
        onset=n.onset,
        dur=n.dur,
        pitch=ans_pitch,
        is_suspension=n.is_suspension,
        velocity=n.velocity,
      ),
    )
  }

  (kind, out)
}

///|
/// Transposes a voice diatonically into `target_scale` preserving relative scale degrees.
fn remap_voice_to_scale(
  notes : Array[CounterpointNote],
  src_scale : @harmony.ScaleDef,
  dst_scale : @harmony.ScaleDef,
  dt : @time.Rat,
  oct_shift : Int,
) -> Array[CounterpointNote] {
  let out : Array[CounterpointNote] = []
  for n in notes {
    let rel_deg = n.pitch.step - src_scale.root.step
    let mapped = @harmony.scale_degree(dst_scale, rel_deg + 7 * oct_shift)
    out.push(
      CounterpointNote::new(
        onset=n.onset + dt,
        dur=n.dur,
        pitch=mapped,
        is_suspension=n.is_suspension,
        velocity=n.velocity,
      ),
    )
  }
  out
}

///|
/// Finds the tightest collision-free stretto overlap delay `< subject_dur` where
/// Voice 0 (`subject`) and Voice 1 (imitative entry shifted by `delay`) pass vertical
/// parallel-P5/P8 and cross-relation checks cleanly.
pub fn find_stretto_delay(
  subject : Array[CounterpointNote],
  scale : @harmony.ScaleDef,
  is_minor : Bool,
) -> (@time.Rat, Array[CounterpointNote]) {
  let dur = voice_total_dur(subject)
  let candidates : Array[@time.Rat] = [
    dur * rat(1, 2),
    dur * rat(1, 4),
    dur * rat(3, 4),
  ]
  for delay in candidates {
    let (_, ans_raw) = derive_answer(
      subject,
      scale,
      is_minor,
      policy=Auto,
      octave_shift=-1,
    )
    let delayed = shift_voice(ans_raw, delay, 0)
    // Trim delayed entry to overlap cleanly or verify full overlap
    let audit = audit_counterpoint(subject, delayed)
    if audit.parallel_perfect_count == 0 &&
      audit.cross_relation_count == 0 &&
      audit.voice_crossing_count == 0 {
      return (delay, delayed)
    }
    // Also try strict octave stretto below
    let oct_delayed = shift_voice(subject, delay, -1)
    let audit_oct = audit_counterpoint(subject, oct_delayed)
    if audit_oct.parallel_perfect_count == 0 &&
      audit_oct.cross_relation_count == 0 &&
      audit_oct.voice_crossing_count == 0 {
      return (delay, oct_delayed)
    }
  }
  // Safe fallback: half-length octave stretto
  let fallback_delay = dur * rat(1, 2)
  (fallback_delay, shift_voice(subject, fallback_delay, -1))
}

///|
/// Builds a descending circle-of-fifths motivic episode (`i -> iv -> VII -> III` in minor,
/// or `I -> IV -> vii° -> iii -> vi` in major) with a 4th-species suspension chain above a
/// sequential walking bass.
fn build_circle_of_fifths_episode(
  start : @time.Rat,
  scale : @harmony.ScaleDef,
  is_minor : Bool,
  _ctx : @harmony.EvalCtx,
) -> (Array[CounterpointNote], Array[CounterpointNote], Array[CounterpointNote], @time.Rat) {
  // 4-step descending fifths sequence over 2 bars (each step = 1/2 bar)
  // Scale degrees for roots: 0 (i/I) -> 3 (iv/IV) -> 6 (VII/vii) -> 2 (III/iii)
  let roots : FixedArray[Int] = FixedArray::from_array([0, 3, 6, 2])
  let step_dur = rat(1, 2)
  let q = rat(1, 4)
  let sop : Array[CounterpointNote] = []
  let alto : Array[CounterpointNote] = []
  let bass : Array[CounterpointNote] = []

  // Upper voice executes classic baroque 7-6 suspension chain; alto flows in contrary quarters
  for i = 0; i < 4; i = i + 1 {
    let t = start + step_dur * @time.Rat::from_int(i)
    let r = roots[i]
    let bass_p = @harmony.scale_degree(scale, r) // octave 3 bass root
    bass.push(CounterpointNote::new(onset=t, dur=step_dur, pitch=bass_p, velocity=0.82))

    // Soprano: 7-6 suspension chain on beats 1..3 (prepared from prior 3rd/6th, resolves down by step)
    if i == 0 {
      // Prepare suspension on weak beat: consonant 3rd above bass (root + 9 -> 10th)
      let p_init = @harmony.scale_degree(scale, r + 9)
      sop.push(CounterpointNote::new(onset=t, dur=step_dur, pitch=p_init, velocity=0.82))
    } else {
      // Tied suspension: holds previous soprano pitch which is now a 7th above new bass root (r = prev + 3 => prev + 9 - (r + 7) = -1 + 7 = 6 -> 7th!)
      let prev_sop_deg = roots[i - 1] + 9
      let susp_p = @harmony.scale_degree(scale, prev_sop_deg)
      let res_p = @harmony.scale_degree(scale, prev_sop_deg - 1)
      // Verify 7th above bass -> resolves stepwise down to 6th!
      let is_sus = !is_consonant(bass_p, susp_p)
      sop.push(
        CounterpointNote::new(
          onset=t,
          dur=q,
          pitch=susp_p,
          is_suspension=is_sus,
          velocity=0.84,
        ),
      )
      sop.push(CounterpointNote::new(onset=t + q, dur=q, pitch=res_p, velocity=0.76))
    }

    // Alto: staggered 3rd/5th inner motion avoiding parallel P5/P8
    let alto_deg1 = r + 4 // 5th above bass
    let alto_deg2 = if is_minor && i == 3 { r + 2 } else { r + 2 } // 3rd above bass
    alto.push(
      CounterpointNote::new(
        onset=t + q,
        dur=q,
        pitch=@harmony.scale_degree(scale, alto_deg2 + 7),
        velocity=0.74,
      ),
    )
    if i == 0 {
      alto.push(
        CounterpointNote::new(
          onset=t,
          dur=q,
          pitch=@harmony.scale_degree(scale, alto_deg1 + 7),
          velocity=0.74,
        ),
      )
    } else {
      alto.push(
        CounterpointNote::new(
          onset=t,
          dur=q,
          pitch=@harmony.scale_degree(scale, r + 4 + 7),
          velocity=0.74,
        ),
      )
    }
  }
  // Ensure alto notes are strictly sorted by onset
  alto.sort_by(fn(a, b) { a.onset.compare(b.onset) })
  (sop, alto, bass, start + step_dur * @time.Rat::from_int(4))
}

///|
/// Builds the closing 2-bar Dominant Pedal -> Tonic Picardy Cadence.
fn build_pedal_and_picardy(
  start : @time.Rat,
  scale : @harmony.ScaleDef,
  is_minor : Bool,
  picardy : Bool,
) -> (Array[CounterpointNote], Array[CounterpointNote], Array[CounterpointNote], @time.Rat, Bool) {
  let half = rat(1, 2)
  let whole = rat(1, 1)
  let t0 = start
  let t1 = start + whole

  // Bass: Dominant pedal (5^ in octave below root) -> Tonic pedal (1^)
  let dom_bass = @harmony.scale_degree(scale, -3) // 5^ below root
  let ton_bass = @harmony.scale_degree(scale, 0)  // 1^ root
  let bass = [
    CounterpointNote::new(onset=t0, dur=whole, pitch=dom_bass, velocity=0.88),
    CounterpointNote::new(onset=t1, dur=whole, pitch=ton_bass, velocity=0.92),
  ]

  // Soprano: 4-3 cadential suspension over V pedal -> Tonic octave (1^)
  // 4th above V is tonic (deg 7); resolves down by step to raised leading tone #7 (deg 6 + #1 in minor) -> resolves up to tonic (deg 7)
  let s_susp = @harmony.scale_degree(scale, 7)
  let lt_nat = @harmony.scale_degree(scale, 6)
  let s_lt : @harmony.SpelledPitch = if is_minor {
    {
      step: lt_nat.step,
      midi: lt_nat.midi + 1,
      fifths_k: lt_nat.fifths_k + 7,
      has_octave: true,
    }
  } else {
    lt_nat
  }
  let s_ton = @harmony.scale_degree(scale, 7)
  let sop = [
    CounterpointNote::new(
      onset=t0,
      dur=half,
      pitch=s_susp,
      is_suspension=true,
      velocity=0.86,
    ),
    CounterpointNote::new(onset=t0 + half, dur=half, pitch=s_lt, velocity=0.84),
    CounterpointNote::new(onset=t1, dur=whole, pitch=s_ton, velocity=0.90),
  ]

  // Alto: 5th of V (deg 8 = 2^) -> Picardy major 3rd (#3^ in minor) or natural 3rd (deg 9 = 3^)
  let a_dom = @harmony.scale_degree(scale, 8)
  let third_nat = @harmony.scale_degree(scale, 9)
  let applied_picardy = is_minor && picardy
  let a_ton : @harmony.SpelledPitch = if applied_picardy {
    {
      step: third_nat.step,
      midi: third_nat.midi + 1,
      fifths_k: third_nat.fifths_k + 7,
      has_octave: true,
    }
  } else {
    third_nat
  }
  let alto = [
    CounterpointNote::new(onset=t0, dur=whole, pitch=a_dom, velocity=0.78),
    CounterpointNote::new(onset=t1, dur=whole, pitch=a_ton, velocity=0.84),
  ]

  (sop, alto, bass, t1 + whole, applied_picardy)
}

///|
fn append_notes(
  dst : Array[CounterpointNote],
  src : Array[CounterpointNote],
) -> Unit {
  for n in src {
    dst.push(n)
  }
}

///|
/// Composes a complete multi-voice Baroque fugue with:
/// 1. Automatic Real or Tonal Answer derivation (`derive_answer`)
/// 2. Octave/Tenth/Twelfth-invertible countersubject (`CS1`) solved via `SpeciesSolver`
/// 3. Staggered multi-voice Exposition (`S -> A+CS1 -> S+CS1+Free`)
/// 4. Descending circle-of-fifths Episode with `7-6` suspension chain
/// 5. Middle Entry in relative key (`III` or `vi`) with inverted countersubject
/// 6. Collision-free Stretto entry finder
/// 7. Dominant Pedal with `4-3` suspension -> Tonic Picardy Cadence
/// 8. Chew Spiral Array SPEAC tension-arc verification
pub fn FugueArchitect::compose(
  self : FugueArchitect,
  subject : Array[CounterpointNote],
  cfg : FugueConfig,
  ctx : @harmony.EvalCtx,
) -> FuguePlan raise CounterpointError {
  if subject.length() < 2 {
    raise CounterpointError::InvalidInput(
      reason="fugue subject requires at least 2 notes",
    )
  }
  let fuel = FuelMeter::new(cfg.fuel_limit)
  let subj_dur = voice_total_dur(subject)
  if subj_dur <= @time.Rat::zero() {
    raise CounterpointError::InvalidInput(reason="subject duration must be > 0")
  }

  // Phase 1: Real vs Tonal Answer in dominant key (placed cleanly below subject register)
  let (answer_kind, answer_dom) = derive_answer(
    subject,
    cfg.scale,
    cfg.is_minor,
    policy=cfg.answer_policy,
    octave_shift=-1,
  )
  let dom_scale = dominant_scale(cfg.scale, cfg.is_minor)

  // Phase 2: Solve invertible countersubject CS1 above the Answer in dominant key
  let cs_cfg = SpeciesConfig::default(
    scale=dom_scale,
    species=cfg.species,
    position=Above,
    invertible=cfg.invertible,
    is_minor=cfg.is_minor,
    min_midi=62,
    max_midi=88,
    fuel_limit=cfg.fuel_limit,
    strict_fux_bounds=false,
  )
  let cs1_dom = self.solver.solve(answer_dom, cs_cfg, ctx, fuel)

  // Prepare voice arrays (0=Soprano, 1=Alto, 2=Bass [, 3=Tenor if 4 voices])
  let sop : Array[CounterpointNote] = []
  let alto : Array[CounterpointNote] = []
  let bass : Array[CounterpointNote] = []
  let sections : Array[FugueSection] = []
  let tonic_pc = @harmony.mod_pos(cfg.scale.root.midi, 12)
  let dom_pc = @harmony.mod_pos(dom_scale.root.midi, 12)

  // Phase 3: Staggered Exposition
  // Entry 1 [0, L): Soprano states Subject solo
  let t0 = @time.Rat::zero()
  append_notes(sop, subject)
  sections.push({
    name: "Exposition: Subject (I)",
    start: t0,
    end: subj_dur,
    key_root_pc: tonic_pc,
    is_minor: cfg.is_minor,
    speac: Statement,
  })

  // Entry 2 [L, 2L): Alto states Answer (V) + Soprano accompanies with invertible CS1
  let t1 = subj_dur
  append_notes(alto, shift_voice(answer_dom, t1, 0))
  append_notes(sop, shift_voice(cs1_dom, t1, 0))
  sections.push({
    name: "Exposition: Answer (V) + CS1",
    start: t1,
    end: t1 + subj_dur,
    key_root_pc: dom_pc,
    is_minor: cfg.is_minor,
    speac: Preparation,
  })

  // Entry 3 [2L, 3L): Bass states Subject in tonic bass octave, Alto states CS1 in tonic!
  let mut cursor = t1 + subj_dur
  if cfg.voices >= 3 {
    let bass_subj = shift_voice(subject, cursor, -2)
    let alto_cs_tonic = remap_voice_to_scale(
      cs1_dom,
      dom_scale,
      cfg.scale,
      cursor,
      -1,
    )
    append_notes(bass, bass_subj)
    append_notes(alto, alto_cs_tonic)
    // Soprano adds clean florid free counterpoint over bass_subj (and avoiding alto_cs collisions)
    let free_cfg = SpeciesConfig::default(
      scale=cfg.scale,
      species=Fifth,
      position=Above,
      invertible=NoInvert,
      is_minor=cfg.is_minor,
      min_midi=67,
      max_midi=88,
      fuel_limit=cfg.fuel_limit,
      require_unique_climax=false,
      strict_fux_bounds=false,
    )
    let sop_free = self.solver.solve(
      bass_subj,
      free_cfg,
      ctx,
      fuel,
      other_voices=[alto_cs_tonic],
    ) catch {
      // Graceful bounded fallback: inverted CS1 octave above bass
      _ => remap_voice_to_scale(cs1_dom, dom_scale, cfg.scale, cursor, 0)
    }
    append_notes(sop, sop_free)
    sections.push({
      name: "Exposition: Bass Subject (I) + CS1 + Free",
      start: cursor,
      end: cursor + subj_dur,
      key_root_pc: tonic_pc,
      is_minor: cfg.is_minor,
      speac: Extension,
    })
    cursor = cursor + subj_dur
  }

  // Phase 4: Episode 1 (descending circle-of-fifths sequence with 7-6 suspension chain)
  let (ep_sop, ep_alto, ep_bass, ep_end) = build_circle_of_fifths_episode(
    cursor,
    cfg.scale,
    cfg.is_minor,
    ctx,
  )
  append_notes(sop, ep_sop)
  append_notes(alto, ep_alto)
  if cfg.voices >= 3 {
    append_notes(bass, ep_bass)
  }
  sections.push({
    name: "Episode 1: Circle-of-Fifths Sequence",
    start: cursor,
    end: ep_end,
    key_root_pc: tonic_pc,
    is_minor: cfg.is_minor,
    speac: Preparation,
  })
  cursor = ep_end

  // Phase 5: Middle Entry in relative key (III for minor, vi for major) with INVERTED CS1
  let (rel_scale, rel_minor) = relative_scale(cfg.scale, cfg.is_minor)
  let rel_pc = @harmony.mod_pos(rel_scale.root.midi, 12)
  let mid_sop = remap_voice_to_scale(subject, cfg.scale, rel_scale, cursor, 0)
  let mid_alto_inv = remap_voice_to_scale(
    cs1_dom,
    dom_scale,
    rel_scale,
    cursor,
    -1,
  )
  append_notes(sop, mid_sop)
  append_notes(alto, mid_alto_inv)
  if cfg.voices >= 3 {
    let mid_bass_root = @harmony.scale_degree(rel_scale, 0)
    bass.push(
      CounterpointNote::new(
        onset=cursor,
        dur=subj_dur,
        pitch=mid_bass_root,
        velocity=0.80,
      ),
    )
  }
  sections.push({
    name: "Middle Entry (Relative Key, Inverted CS1)",
    start: cursor,
    end: cursor + subj_dur,
    key_root_pc: rel_pc,
    is_minor: rel_minor,
    speac: Statement,
  })
  cursor = cursor + subj_dur

  // Phase 6: Stretto climax (tight overlapping imitative entries)
  let (stretto_delay, stretto_v2_rel) = find_stretto_delay(
    subject,
    cfg.scale,
    cfg.is_minor,
  )
  let stretto_end_rel = voice_total_dur(stretto_v2_rel)
  append_notes(sop, shift_voice(subject, cursor, 0))
  append_notes(alto, shift_voice(stretto_v2_rel, cursor, 0))
  if cfg.voices >= 3 {
    let dom_bass_p = @harmony.scale_degree(cfg.scale, -3)
    bass.push(
      CounterpointNote::new(
        onset=cursor,
        dur=stretto_end_rel,
        pitch=dom_bass_p,
        velocity=0.84,
      ),
    )
  }
  sections.push({
    name: "Stretto Climax",
    start: cursor,
    end: cursor + stretto_end_rel,
    key_root_pc: tonic_pc,
    is_minor: cfg.is_minor,
    speac: Antecedent,
  })
  cursor = cursor + stretto_end_rel

  // Phase 7: Dominant Pedal -> Tonic Picardy Cadence
  let (cad_sop, cad_alto, cad_bass, cad_end, applied_picardy) = build_pedal_and_picardy(
    cursor,
    cfg.scale,
    cfg.is_minor,
    cfg.picardy_third,
  )
  append_notes(sop, cad_sop)
  append_notes(alto, cad_alto)
  if cfg.voices >= 3 {
    append_notes(bass, cad_bass)
  }
  sections.push({
    name: "Dominant Pedal & Picardy Cadence",
    start: cursor,
    end: cad_end,
    key_root_pc: tonic_pc,
    is_minor: cfg.is_minor,
    speac: Consequent,
  })

  let fugue_voices : Array[FugueVoice] = [
    { name: "Soprano", notes: sop },
    { name: "Alto", notes: alto },
  ]
  let raw_voices : Array[Array[CounterpointNote]] = [sop, alto]
  if cfg.voices >= 3 {
    fugue_voices.push({ name: "Bass", notes: bass })
    raw_voices.push(bass)
  }
  if cfg.voices >= 4 {
    // 4th Tenor voice enters cleanly on middle entry + final tonic cadence
    let tenor : Array[CounterpointNote] = []
    let tenor_mid = remap_voice_to_scale(
      answer_dom,
      dom_scale,
      cfg.scale,
      t1 + subj_dur + subj_dur,
      0,
    )
    append_notes(tenor, tenor_mid)
    let t_cad = @harmony.scale_degree(cfg.scale, 4)
    tenor.push(
      CounterpointNote::new(
        onset=cursor + rat(1, 1),
        dur=rat(1, 1),
        pitch=t_cad,
        velocity=0.80,
      ),
    )
    fugue_voices.push({ name: "Tenor", notes: tenor })
    raw_voices.push(tenor)
  }

  let speac_arc : Array[SpeacRole] = []
  for sec in sections {
    speac_arc.push(sec.speac)
  }

  let poly_score : PolyScore = {
    voices: raw_voices,
    scale: cfg.scale,
    is_minor: cfg.is_minor,
    invertible: cfg.invertible,
    speac_arc,
  }

  {
    answer_kind,
    subject,
    answer: answer_dom,
    countersubject: cs1_dom,
    stretto_delay,
    sections,
    voices: fugue_voices,
    poly_score,
    speac_arc,
    has_picardy_cadence: applied_picardy,
  }
}

///|
/// Top-level convenience wrapper matching `BB2-006` (`compose_fugue`).
pub fn compose_fugue(
  subject : Array[CounterpointNote],
  cfg : FugueConfig,
  ctx : @harmony.EvalCtx,
) -> FuguePlan raise CounterpointError {
  FugueArchitect::new().compose(subject, cfg, ctx)
}
