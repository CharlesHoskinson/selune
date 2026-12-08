///|
#derive(Debug, Eq)
pub(all) enum MotivicOp {
  DiatonicTranspose(Int)
  Sequence(Int, Int)
  Fragment(Int)
  Liquidate
  RhythmicScale(@time.Rat)
  Invert(Int)
  Retrograde
  IntervalExpand(Int)
}

///|
#derive(Debug, Eq)
pub(all) enum PhraseForm {
  Sentence
  Period
  CompoundPeriod
}

///|
#derive(Debug, Eq)
pub(all) struct MotifNote {
  midi : Int
  dur_beats : @time.Rat
  velocity : Double
  is_rest : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct CompiledPhrase {
  form : PhraseForm
  bars : Int
  notes : Array[MotifNote]
  antecedent_cadence : CadenceKind
  consequent_cadence : CadenceKind
  presentation_density : Double
  continuation_density : Double
}

///|
#derive(Debug, Eq)
pub(all) struct MotivicPhraseEngine {}

///|
pub fn MotivicPhraseEngine::new() -> MotivicPhraseEngine {
  MotivicPhraseEngine::{}
}

///|
fn default_scale_pcs(scale_pcs : Array[Int]) -> Array[Int] {
  if scale_pcs.length() == 0 {
    [0, 2, 4, 5, 7, 9, 11]
  } else {
    scale_pcs
  }
}

///|
fn nearest_scale_slot(midi : Int, scale : Array[Int]) -> (Int, Int) {
  let n = scale.length()
  let oct = @harmony.floor_div(midi, 12)
  let pc = @harmony.mod_pos(midi, 12)
  let mut best_idx = 0
  let mut best_dist = 99
  for i in 0..<n {
    let spc = @harmony.mod_pos(scale[i], 12)
    let raw = (pc - spc).abs()
    let dist = if raw > 6 { 12 - raw } else { raw }
    if dist < best_dist {
      best_dist = dist
      best_idx = i
    }
  }
  (oct, best_idx)
}

///|
fn shift_diatonic_midi(midi : Int, steps : Int, scale : Array[Int]) -> Int {
  let n = scale.length()
  let (oct, deg) = nearest_scale_slot(midi, scale)
  let total_deg = oct * n + deg + steps
  let new_oct = @harmony.floor_div(total_deg, n)
  let new_deg = @harmony.mod_pos(total_deg, n)
  let out = new_oct * 12 + @harmony.mod_pos(scale[new_deg], 12)
  clamp_int(out, 24, 108)
}

///|
fn scale_midi_for_degree(
  anchor_midi : Int,
  degree : Int,
  scale : Array[Int],
) -> Int {
  let n = scale.length()
  let oct = @harmony.floor_div(anchor_midi, 12)
  let deg = @harmony.mod_pos(degree, n)
  clamp_int(oct * 12 + @harmony.mod_pos(scale[deg], 12), 24, 108)
}

///|
/// GTTM hypermetric accent weighting: `bar 1 > bar 3 > bar 2, bar 4` (0-indexed: `0 > 2 > 1, 3`).
pub fn hypermetric_weight(bar_in_phrase : Int, beat_in_bar : Double) -> Double {
  let bar_slot = @harmony.mod_pos(bar_in_phrase, 4)
  let bar_w = match bar_slot {
    0 => 1.00
    2 => 0.90
    1 => 0.81
    _ => 0.78
  }
  let beat_frac = beat_in_bar - beat_in_bar.floor()
  let beat_idx = beat_in_bar.floor().to_int() % 4
  let beat_w = if beat_frac > 0.05 {
    0.80
  } else if beat_idx == 0 {
    1.00
  } else if beat_idx == 2 {
    0.92
  } else {
    0.85
  }
  clamp_double(bar_w * beat_w, 0.35, 1.0)
}

///|
fn apply_hypermetric_accents(notes : Array[MotifNote]) -> Array[MotifNote] {
  let out : Array[MotifNote] = []
  let mut beat_cursor = 0.0
  for i in 0..<notes.length() {
    let n = notes[i]
    let bar = (beat_cursor / 4.0).floor().to_int()
    let beat_in_bar = beat_cursor - (bar * 4).to_double()
    let w = hypermetric_weight(bar, beat_in_bar)
    let vel = if n.is_rest {
      0.0
    } else {
      clamp_double(n.velocity * w, 0.20, 1.0)
    }
    out.push({ ..n, velocity: vel })
    beat_cursor = beat_cursor + n.dur_beats.to_double()
  }
  out
}

///|
pub fn apply_motivic_op(
  motif : Array[MotifNote],
  op : MotivicOp,
  scale_pcs : Array[Int],
) -> Array[MotifNote] {
  let scale = default_scale_pcs(scale_pcs)
  let n = motif.length()
  if n == 0 {
    return []
  }
  match op {
    DiatonicTranspose(steps) => {
      let out : Array[MotifNote] = []
      for i in 0..<n {
        let m = motif[i]
        if m.is_rest {
          out.push(m)
        } else {
          out.push({ ..m, midi: shift_diatonic_midi(m.midi, steps, scale) })
        }
      }
      out
    }
    Sequence(step, reps) => {
      let k = clamp_int(reps, 1, 8)
      let out : Array[MotifNote] = []
      for r in 0..<k {
        let shifted = apply_motivic_op(
          motif,
          DiatonicTranspose(step * r),
          scale,
        )
        for j in 0..<shifted.length() {
          out.push(shifted[j])
        }
      }
      out
    }
    Fragment(count) => {
      let take = clamp_int(count, 1, n)
      let out : Array[MotifNote] = []
      for i in 0..<take {
        out.push(motif[i])
      }
      out
    }
    Liquidate => {
      // Smooth leaps to <= 1 diatonic step and regularize rhythm toward cadential drive
      let half = @time.Rat::of_int(1, 2) catch { _ => @time.Rat::one() }
      let out : Array[MotifNote] = []
      let mut prev_midi = motif[0].midi
      for i in 0..<n {
        let m = motif[i]
        if m.is_rest {
          out.push({ ..m, dur_beats: half })
        } else {
          let next_midi = if i == 0 {
            m.midi
          } else if m.midi > prev_midi + 2 {
            shift_diatonic_midi(prev_midi, 1, scale)
          } else if m.midi < prev_midi - 2 {
            shift_diatonic_midi(prev_midi, -1, scale)
          } else {
            m.midi
          }
          prev_midi = next_midi
          let reg_dur = if m.dur_beats.to_double() > 0.5 {
            half
          } else {
            m.dur_beats
          }
          out.push({ ..m, midi: next_midi, dur_beats: reg_dur })
        }
      }
      out
    }
    RhythmicScale(ratio) => {
      let safe_r = if ratio.to_double() > 0.0 {
        ratio
      } else {
        @time.Rat::one()
      }
      let out : Array[MotifNote] = []
      for i in 0..<n {
        let m = motif[i]
        out.push({ ..m, dur_beats: m.dur_beats * safe_r })
      }
      out
    }
    Invert(axis_midi) => {
      let (ax_oct, ax_deg) = nearest_scale_slot(axis_midi, scale)
      let ax_abs = ax_oct * scale.length() + ax_deg
      let out : Array[MotifNote] = []
      for i in 0..<n {
        let m = motif[i]
        if m.is_rest {
          out.push(m)
        } else {
          let (mo, md) = nearest_scale_slot(m.midi, scale)
          let m_abs = mo * scale.length() + md
          let delta = m_abs - ax_abs
          out.push({ ..m, midi: shift_diatonic_midi(axis_midi, -delta, scale) })
        }
      }
      out
    }
    Retrograde => {
      let out : Array[MotifNote] = []
      for i in 0..<n {
        out.push(motif[n - 1 - i])
      }
      out
    }
    IntervalExpand(extra_steps) => {
      let anchor = motif[0].midi
      let (ao, ad) = nearest_scale_slot(anchor, scale)
      let a_abs = ao * scale.length() + ad
      let out : Array[MotifNote] = []
      for i in 0..<n {
        let m = motif[i]
        if m.is_rest || i == 0 {
          out.push(m)
        } else {
          let (mo, md) = nearest_scale_slot(m.midi, scale)
          let delta = mo * scale.length() + md - a_abs
          let expanded = if delta > 0 {
            delta + extra_steps
          } else if delta < 0 {
            delta - extra_steps
          } else {
            0
          }
          out.push({ ..m, midi: shift_diatonic_midi(anchor, expanded, scale) })
        }
      }
      out
    }
  }
}

///|
fn fit_notes_to_beats(
  src : Array[MotifNote],
  target_beats : Double,
) -> Array[MotifNote] {
  let out : Array[MotifNote] = []
  if src.length() == 0 || target_beats <= 0.0 {
    return out
  }
  let mut acc = 0.0
  let mut idx = 0
  let eps = 1.0e-6
  while acc + eps < target_beats && out.length() < 256 {
    let cand = src[idx % src.length()]
    let d = cand.dur_beats.to_double()
    if acc + d <= target_beats + eps {
      out.push(cand)
      acc = acc + d
    } else {
      let rem = target_beats - acc
      let rem_rat = @time.Rat::from_double(rem) catch {
        _ => @time.Rat::of_int(1, 2) catch { _ => @time.Rat::one() }
      }
      out.push({ ..cand, dur_beats: rem_rat })
      acc = target_beats
    }
    idx = idx + 1
  }
  out
}

///|
fn count_non_rest(notes : Array[MotifNote]) -> Int {
  let mut c = 0
  for i in 0..<notes.length() {
    if !notes[i].is_rest {
      c = c + 1
    }
  }
  c
}

///|
fn stamp_cadence_end(
  notes : Array[MotifNote],
  cadence : CadenceKind,
  scale : Array[Int],
) -> Array[MotifNote] {
  let n = notes.length()
  if n == 0 {
    return notes
  }
  let out : Array[MotifNote] = []
  for i in 0..<n {
    out.push(notes[i])
  }
  // Resolve final sounding note onto the cadence's structural scale degree
  let target_deg = match cadence {
    HalfCadence => 4 // Dominant (V)
    ImperfectAuth => 2 // Mediant (3rd of I)
    PerfectAuth => 0 // Tonic root (I)
    Deceptive => 5 // Submediant (vi)
    Plagal => 0 // Tonic (I)
    None => return out
  }
  let mut last_idx = n - 1
  while last_idx > 0 && out[last_idx].is_rest {
    last_idx = last_idx - 1
  }
  let last = out[last_idx]
  if !last.is_rest {
    let resolved = scale_midi_for_degree(last.midi, target_deg, scale)
    out[last_idx] = { ..last, midi: resolved }
  }
  out
}

///|
/// Compiles a Caplin Sentence: Presentation (b.i. + varied repeat) -> Continuation
/// (Fragmentation + Rhythmic Diminution + Sequence + Liquidation) -> Perfect Authentic Cadence.
pub fn MotivicPhraseEngine::compile_sentence(
  basic_idea : Array[MotifNote],
  bars : Int,
  scale_pcs : Array[Int],
) -> CompiledPhrase {
  let scale = default_scale_pcs(scale_pcs)
  let total_bars = if bars < 4 { 4 } else { bars }
  let pres_bars = total_bars / 2
  let cont_bars = total_bars - pres_bars
  let bi_beats = (pres_bars * 2).to_double()
  let cont_beats = (cont_bars * 4).to_double()

  let seed_bi = if basic_idea.length() > 0 {
    basic_idea
  } else {
    [
      { midi: 60, dur_beats: @time.Rat::one(), velocity: 0.85, is_rest: false },
      { midi: 64, dur_beats: @time.Rat::one(), velocity: 0.82, is_rest: false },
      { midi: 67, dur_beats: @time.Rat::one(), velocity: 0.84, is_rest: false },
      { midi: 65, dur_beats: @time.Rat::one(), velocity: 0.80, is_rest: false },
    ]
  }
  let bi1 = fit_notes_to_beats(seed_bi, bi_beats)
  let bi2 = fit_notes_to_beats(
    apply_motivic_op(seed_bi, DiatonicTranspose(1), scale),
    bi_beats,
  )
  let presentation : Array[MotifNote] = []
  for i in 0..<bi1.length() {
    presentation.push(bi1[i])
  }
  for i in 0..<bi2.length() {
    presentation.push(bi2[i])
  }

  // Continuation: Fragment + 2x rhythmic diminution + descending sequence + liquidation -> PAC
  let half = @time.Rat::of_int(1, 2) catch { _ => @time.Rat::one() }
  let frag_count = if seed_bi.length() >= 2 { seed_bi.length() / 2 } else { 1 }
  let frag = apply_motivic_op(seed_bi, Fragment(frag_count), scale)
  let fast_frag = apply_motivic_op(frag, RhythmicScale(half), scale)
  let seq_frag = apply_motivic_op(fast_frag, Sequence(-1, 3), scale)
  let liq = apply_motivic_op(seq_frag, Liquidate, scale)
  let cont_raw = fit_notes_to_beats(liq, cont_beats)
  let continuation = stamp_cadence_end(cont_raw, PerfectAuth, scale)

  let pres_density = count_non_rest(presentation).to_double() /
    pres_bars.to_double()
  let cont_density = count_non_rest(continuation).to_double() /
    cont_bars.to_double()

  let combined : Array[MotifNote] = []
  for i in 0..<presentation.length() {
    combined.push(presentation[i])
  }
  for i in 0..<continuation.length() {
    combined.push(continuation[i])
  }
  {
    form: Sentence,
    bars: total_bars,
    notes: apply_hypermetric_accents(combined),
    antecedent_cadence: None,
    consequent_cadence: PerfectAuth,
    presentation_density: pres_density,
    continuation_density: cont_density,
  }
}

///|
/// Compiles a Caplin Period: Antecedent (b.i. + contrasting idea -> HalfCadence) +
/// Consequent (b.i. confirmation + cadential resolution -> PerfectAuth).
pub fn MotivicPhraseEngine::compile_period(
  basic_idea : Array[MotifNote],
  bars : Int,
  scale_pcs : Array[Int],
) -> CompiledPhrase {
  let scale = default_scale_pcs(scale_pcs)
  let total_bars = if bars < 4 { 4 } else { bars }
  let ant_bars = total_bars / 2
  let cons_bars = total_bars - ant_bars
  let half_ant_beats = (ant_bars * 2).to_double()
  let half_cons_beats = (cons_bars * 2).to_double()

  let seed_bi = if basic_idea.length() > 0 {
    basic_idea
  } else {
    [
      { midi: 60, dur_beats: @time.Rat::one(), velocity: 0.85, is_rest: false },
      { midi: 62, dur_beats: @time.Rat::one(), velocity: 0.82, is_rest: false },
      { midi: 64, dur_beats: @time.Rat::one(), velocity: 0.84, is_rest: false },
      { midi: 67, dur_beats: @time.Rat::one(), velocity: 0.80, is_rest: false },
    ]
  }
  let axis = seed_bi[0].midi
  let ant_bi = fit_notes_to_beats(seed_bi, half_ant_beats)
  let ant_ci = stamp_cadence_end(
    fit_notes_to_beats(apply_motivic_op(seed_bi, Invert(axis), scale), half_ant_beats),
    HalfCadence,
    scale,
  )
  let cons_bi = fit_notes_to_beats(seed_bi, half_cons_beats)
  let cons_ci = stamp_cadence_end(
    fit_notes_to_beats(
      apply_motivic_op(
        apply_motivic_op(seed_bi, DiatonicTranspose(-1), scale),
        Liquidate,
        scale,
      ),
      half_cons_beats,
    ),
    PerfectAuth,
    scale,
  )

  let ant_all : Array[MotifNote] = []
  for i in 0..<ant_bi.length() {
    ant_all.push(ant_bi[i])
  }
  for i in 0..<ant_ci.length() {
    ant_all.push(ant_ci[i])
  }
  let cons_all : Array[MotifNote] = []
  for i in 0..<cons_bi.length() {
    cons_all.push(cons_bi[i])
  }
  for i in 0..<cons_ci.length() {
    cons_all.push(cons_ci[i])
  }
  let combined : Array[MotifNote] = []
  for i in 0..<ant_all.length() {
    combined.push(ant_all[i])
  }
  for i in 0..<cons_all.length() {
    combined.push(cons_all[i])
  }
  {
    form: Period,
    bars: total_bars,
    notes: apply_hypermetric_accents(combined),
    antecedent_cadence: HalfCadence,
    consequent_cadence: PerfectAuth,
    presentation_density: count_non_rest(ant_all).to_double() /
    ant_bars.to_double(),
    continuation_density: count_non_rest(cons_all).to_double() /
    cons_bars.to_double(),
  }
}

///|
pub fn MotivicPhraseEngine::compile_compound_period(
  basic_idea : Array[MotifNote],
  bars : Int,
  scale_pcs : Array[Int],
) -> CompiledPhrase {
  let scale = default_scale_pcs(scale_pcs)
  let total_bars = if bars < 8 { 8 } else { bars }
  let half = total_bars / 2
  let ant = MotivicPhraseEngine::compile_sentence(basic_idea, half, scale)
  let ant_notes = stamp_cadence_end(ant.notes, HalfCadence, scale)
  let cons = MotivicPhraseEngine::compile_sentence(basic_idea, total_bars - half, scale)
  let combined : Array[MotifNote] = []
  for i in 0..<ant_notes.length() {
    combined.push(ant_notes[i])
  }
  for i in 0..<cons.notes.length() {
    combined.push(cons.notes[i])
  }
  {
    form: CompoundPeriod,
    bars: total_bars,
    notes: apply_hypermetric_accents(combined),
    antecedent_cadence: HalfCadence,
    consequent_cadence: PerfectAuth,
    presentation_density: ant.presentation_density,
    continuation_density: cons.continuation_density,
  }
}

///|
/// Bridges compiled symbolic phrase notes directly into `@music.Music[Int]`.
pub fn CompiledPhrase::to_music(self : CompiledPhrase) -> @music.Music[Int] {
  let items : Array[@music.Music[Int]] = []
  for i in 0..<self.notes.length() {
    let n = self.notes[i]
    if n.is_rest {
      items.push(@music.Rest(n.dur_beats))
    } else {
      items.push(@music.Note(n.dur_beats, n.midi))
    }
  }
  @music.line(items)
}
