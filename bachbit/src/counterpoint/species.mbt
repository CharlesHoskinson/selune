///|
/// Typed errors raised by counterpoint, fugue, and canon solvers.
#derive(Debug, Eq)
pub suberror CounterpointError {
  FuelExhausted(steps~ : Int, limit~ : Int)
  Infeasible(reason~ : String)
  InvalidInput(reason~ : String)
}

///|
/// Fuxian species counterpoint classification (1st through 5th florid species).
#derive(Debug, Eq)
pub(all) enum SpeciesKind {
  First
  Second
  Third
  Fourth
  Fifth
}

///|
/// Invertible (double) counterpoint transposition interval.
#derive(Debug, Eq)
pub(all) enum InvertibleAt {
  NoInvert
  Octave
  Tenth
  Twelfth
}

///|
/// Register placement of a generated counterpoint voice relative to the cantus firmus.
#derive(Debug, Eq)
pub(all) enum VoicePosition {
  Above
  Below
}

///|
/// Single polyphonic voice note with exact rational timing and diatonic spelling.
#derive(Debug, Eq)
pub(all) struct CounterpointNote {
  onset : @time.Rat
  dur : @time.Rat
  pitch : @harmony.SpelledPitch
  midi : Int
  is_suspension : Bool
  velocity : Double
}

///|
/// Constructs a `CounterpointNote` keeping `midi` synchronized with `pitch.midi`.
pub fn CounterpointNote::new(
  onset~ : @time.Rat,
  dur~ : @time.Rat,
  pitch~ : @harmony.SpelledPitch,
  is_suspension? : Bool = false,
  velocity? : Double = 0.8,
) -> CounterpointNote {
  { onset, dur, pitch, midi: pitch.midi, is_suspension, velocity }
}

///|
/// Hard step-budget meter enforcing bounded-time solver termination.
pub struct FuelMeter {
  mut remaining : Int
  limit : Int
  mut used : Int
}

///|
/// Creates a new `FuelMeter` with a hard step ceiling `limit`.
pub fn FuelMeter::new(limit : Int) -> FuelMeter {
  let safe_limit = if limit < 0 { 0 } else { limit }
  { remaining: safe_limit, limit: safe_limit, used: 0 }
}

///|
/// Consumes `cost` search steps or raises `CounterpointError::FuelExhausted`.
pub fn FuelMeter::consume(
  self : FuelMeter,
  cost? : Int = 1,
) -> Unit raise CounterpointError {
  let c = if cost < 1 { 1 } else { cost }
  if self.remaining < c {
    self.used = self.used + self.remaining
    self.remaining = 0
    raise CounterpointError::FuelExhausted(steps=self.used, limit=self.limit)
  }
  self.remaining = self.remaining - c
  self.used = self.used + c
}

///|
/// Returns total steps consumed so far.
pub fn FuelMeter::steps_used(self : FuelMeter) -> Int {
  self.used
}

///|
/// Returns true when no fuel remains.
pub fn FuelMeter::is_exhausted(self : FuelMeter) -> Bool {
  self.remaining <= 0
}

///|
/// Configuration for `SpeciesSolver`.
#derive(Debug, Eq)
pub(all) struct SpeciesConfig {
  species : SpeciesKind
  position : VoicePosition
  invertible : InvertibleAt
  scale : @harmony.ScaleDef
  is_minor : Bool
  min_midi : Int
  max_midi : Int
  fuel_limit : Int
  require_unique_climax : Bool
  strict_fux_bounds : Bool
}

///|
/// Builds a sensible default `SpeciesConfig` for the given scale.
pub fn SpeciesConfig::default(
  scale~ : @harmony.ScaleDef,
  species? : SpeciesKind = First,
  position? : VoicePosition = Above,
  invertible? : InvertibleAt = NoInvert,
  is_minor? : Bool = false,
  min_midi? : Int = 48,
  max_midi? : Int = 84,
  fuel_limit? : Int = 25000,
  require_unique_climax? : Bool = true,
  strict_fux_bounds? : Bool = true,
) -> SpeciesConfig {
  {
    species,
    position,
    invertible,
    scale,
    is_minor,
    min_midi,
    max_midi,
    fuel_limit,
    require_unique_climax,
    strict_fux_bounds,
  }
}

///|
/// Contrapuntal audit report returned by `audit_counterpoint` and `audit_polyscore`.
#derive(Debug, Eq)
pub(all) struct CounterpointAudit {
  passed : Bool
  parallel_perfect_count : Int
  hidden_perfect_count : Int
  cross_relation_count : Int
  voice_crossing_count : Int
  bad_leap_count : Int
  unresolved_dissonance_count : Int
  suspension_count : Int
  resolved_suspension_count : Int
  contrary_motion_ratio : Double
  onset_jaccard_overlap : Double
  invertible_valid : Bool
  invertible_violations : Int
  unique_climax : Bool
  reasons : Array[String]
}

///|
/// Multi-voice polyphonic score container with SPEAC phrase annotations.
#derive(Debug, Eq)
pub(all) struct PolyScore {
  voices : Array[Array[CounterpointNote]]
  scale : @harmony.ScaleDef
  is_minor : Bool
  invertible : InvertibleAt
  speac_arc : Array[SpeacRole]
}

///|
/// Safe helper constructing a rational `n / d` (assumes `d > 0`).
fn rat(n : Int, d : Int) -> @time.Rat {
  @time.Rat::of_int(n, d) catch {
    _ => @time.Rat::zero()
  }
}

///|
fn iabs(x : Int) -> Int {
  if x < 0 {
    -x
  } else {
    x
  }
}

///|
fn isign(x : Int) -> Int {
  if x > 0 {
    1
  } else if x < 0 {
    -1
  } else {
    0
  }
}

///|
/// Projects a 1-based simple diatonic interval `d` under invertible counterpoint at
/// the Octave (`9 - d`), Tenth (`11 - d`), or Twelfth (`13 - d`).
/// Satisfies exact involution `project(project(d, inv), inv) == d`.
pub fn project_invertible_interval(
  simple_num : Int,
  inv : InvertibleAt,
) -> Int {
  match inv {
    NoInvert => simple_num
    Octave => 9 - simple_num
    Tenth => 11 - simple_num
    Twelfth => 13 - simple_num
  }
}

///|
/// Returns the 1-based simple diatonic interval number (1..8) between two spelled pitches.
/// Non-zero octaves return 8; exact unisons return 1.
pub fn diatonic_interval_num(
  a : @harmony.SpelledPitch,
  b : @harmony.SpelledPitch,
) -> Int {
  let d = iabs(b.step - a.step)
  if d == 0 {
    1
  } else {
    let m = d % 7
    if m == 0 {
      8
    } else {
      m + 1
    }
  }
}

///|
/// Returns true when the interval between `a` and `b` is augmented or diminished
/// (detected cleanly on the line of fifths: `|fifths_k(a) - fifths_k(b)| >= 6`).
pub fn is_augmented_or_diminished(
  a : @harmony.SpelledPitch,
  b : @harmony.SpelledPitch,
) -> Bool {
  iabs(b.fifths_k - a.fifths_k) >= 6
}

///|
/// Returns true iff two spelled pitches in different voices form a chromatic cross-relation
/// (same diatonic letter name with conflicting accidental, e.g. C natural vs C#).
pub fn is_cross_relation(
  a : @harmony.SpelledPitch,
  b : @harmony.SpelledPitch,
) -> Bool {
  let la = @harmony.mod_pos(a.step, 7)
  let lb = @harmony.mod_pos(b.step, 7)
  la == lb && a.fifths_k != b.fifths_k
}

///|
/// Returns true for perfect vertical consonances (P1, P5, P8).
pub fn is_perfect_consonance(
  a : @harmony.SpelledPitch,
  b : @harmony.SpelledPitch,
) -> Bool {
  if is_augmented_or_diminished(a, b) {
    return false
  }
  let num = diatonic_interval_num(a, b)
  let semi = iabs(b.midi - a.midi) % 12
  (num == 1 && semi == 0) ||
  (num == 8 && semi == 0) ||
  (num == 5 && semi == 7)
}

///|
/// Returns true for imperfect vertical consonances (m3, M3, m6, M6).
pub fn is_imperfect_consonance(
  a : @harmony.SpelledPitch,
  b : @harmony.SpelledPitch,
) -> Bool {
  if is_augmented_or_diminished(a, b) {
    return false
  }
  let num = diatonic_interval_num(a, b)
  let semi = iabs(b.midi - a.midi) % 12
  (num == 3 && (semi == 3 || semi == 4)) ||
  (num == 6 && (semi == 8 || semi == 9))
}

///|
/// Returns true for any two-voice consonance (perfect or imperfect).
pub fn is_consonant(
  a : @harmony.SpelledPitch,
  b : @harmony.SpelledPitch,
) -> Bool {
  is_perfect_consonance(a, b) || is_imperfect_consonance(a, b)
}

///|
/// Checks whether a consonant vertical interval remains consonant under `inv`.
/// Under Octave (`9 - d`), P5 (`5 -> 4`) is disallowed as an unprepared consonance;
/// under Twelfth (`13 - d`), 6ths (`6 -> 7`) are disallowed as unprepared consonances.
pub fn is_invertible_consonance(
  a : @harmony.SpelledPitch,
  b : @harmony.SpelledPitch,
  inv : InvertibleAt,
) -> Bool {
  if !is_consonant(a, b) {
    return false
  }
  let num = diatonic_interval_num(a, b)
  match inv {
    NoInvert => true
    Octave => {
      let proj = project_invertible_interval(num, Octave)
      // 5 -> 4 is dissonant in strict two-voice double counterpoint at the octave
      num != 5 && proj != 4
    }
    Tenth => true
    Twelfth => {
      let proj = project_invertible_interval(num, Twelfth)
      // 6 -> 7 becomes dissonant seventh under inversion at the twelfth
      num != 6 && proj != 7
    }
  }
}

///|
/// Returns true if a melodic transition `prev -> curr` is illegal in Fuxian counterpoint
/// (augmented/diminished leap, leap > octave, 7th leap, or descending minor 6th).
fn is_bad_melodic_leap(
  prev : @harmony.SpelledPitch,
  curr : @harmony.SpelledPitch,
) -> Bool {
  let dsemi = curr.midi - prev.midi
  let asemi = iabs(dsemi)
  if asemi == 0 {
    return false
  }
  if asemi > 12 {
    return true
  }
  if is_augmented_or_diminished(prev, curr) {
    return true
  }
  // Ban major/minor 7th leaps and descending minor 6th (Schottstaedt BadMelody)
  if asemi == 10 || asemi == 11 || dsemi == -8 || asemi == 9 {
    return true
  }
  false
}

///|
fn is_step_interval(
  prev : @harmony.SpelledPitch,
  curr : @harmony.SpelledPitch,
) -> Bool {
  let dstep = iabs(curr.step - prev.step)
  let asemi = iabs(curr.midi - prev.midi)
  dstep == 1 && (asemi == 1 || asemi == 2)
}

///|
fn is_step_down(
  prev : @harmony.SpelledPitch,
  curr : @harmony.SpelledPitch,
) -> Bool {
  let dstep = curr.step - prev.step
  let dsemi = curr.midi - prev.midi
  dstep == -1 && (dsemi == -1 || dsemi == -2)
}

///|
/// Returns true if the vertical pair `(cf, cp)` forms a legal Fuxian suspension dissonance:
/// Above CF: 7th (resolves 7-6), 4th (resolves 4-3), or 9th/2nd (resolves 9-8).
/// Below CF: 2nd (resolves 2-3).
fn is_valid_suspension_dissonance(
  cf : @harmony.SpelledPitch,
  cp : @harmony.SpelledPitch,
  pos : VoicePosition,
) -> Bool {
  let num = diatonic_interval_num(cf, cp)
  let semi = iabs(cp.midi - cf.midi)
  match pos {
    Above => {
      if cp.midi <= cf.midi {
        return false
      }
      // 7-6, 4-3, or 9-8 (compound 2nd: semi >= 13)
      num == 7 || num == 4 || (num == 2 && semi >= 13)
    }
    Below => {
      if cp.midi >= cf.midi {
        return false
      }
      // Bass suspension: 2-3 (or 9-10)
      num == 2
    }
  }
}

///|
/// Builds a sorted diatonic pitch domain inside `[min_midi, max_midi]`, optionally
/// including the raised harmonic-minor leading tone `#7` for cadential slots.
fn build_diatonic_domain(
  scale : @harmony.ScaleDef,
  is_minor : Bool,
  min_midi : Int,
  max_midi : Int,
  include_raised_lt : Bool,
) -> Array[@harmony.SpelledPitch] {
  let out : Array[@harmony.SpelledPitch] = []
  let mut deg = -21
  while deg <= 35 {
    let p = @harmony.scale_degree(scale, deg)
    if p.midi >= min_midi && p.midi <= max_midi {
      out.push(p)
    }
    if include_raised_lt && is_minor && @harmony.mod_pos(deg, 7) == 6 {
      let raised : @harmony.SpelledPitch = {
        step: p.step,
        midi: p.midi + 1,
        fifths_k: p.fifths_k + 7,
        has_octave: true,
      }
      if raised.midi >= min_midi && raised.midi <= max_midi {
        out.push(raised)
      }
    }
    deg = deg + 1
  }
  out
}

///|
/// Returns the note sounding in `voice` at rational time `t` (half-open `[onset, onset + dur)`).
fn note_at_time(
  voice : Array[CounterpointNote],
  t : @time.Rat,
) -> CounterpointNote? {
  for n in voice {
    let end = n.onset + n.dur
    if n.onset <= t && t < end {
      return Some(n)
    }
  }
  None
}

///|
/// Checks if a voice has a unique highest melodic pitch (Schoenberg phrase climax).
pub fn has_unique_climax(voice : Array[CounterpointNote]) -> Bool {
  if voice.length() <= 2 {
    return true
  }
  let mut max_m = voice[0].midi
  let mut count = 1
  for i = 1; i < voice.length(); i = i + 1 {
    let m = voice[i].midi
    if m > max_m {
      max_m = m
      count = 1
    } else if m == max_m {
      count = count + 1
    }
  }
  count == 1
}

///|
/// Planned rhythmic slot for a single generated counterpoint note.
priv struct RhythmSlot {
  onset : @time.Rat
  dur : @time.Rat
  strong : Bool
  prefer_suspension : Bool
  cf_idx : Int
}

///|
/// Generates complementary rhythmic slots for `species` against `cantus`.
/// In 4th species, syncopates across barlines; in 5th species, alternates Schottstaedt
/// florid cells staggered against cantus onsets so pairwise Jaccard overlap stays `< 0.65`.
fn plan_rhythm_slots(
  cantus : Array[CounterpointNote],
  species : SpeciesKind,
  ctx : @harmony.EvalCtx,
) -> Array[RhythmSlot] {
  let slots : Array[RhythmSlot] = []
  let n = cantus.length()
  if n == 0 {
    return slots
  }
  match species {
    First =>
      for i = 0; i < n; i = i + 1 {
        slots.push({
          onset: cantus[i].onset,
          dur: cantus[i].dur,
          strong: true,
          prefer_suspension: false,
          cf_idx: i,
        })
      }
    Second =>
      for i = 0; i < n; i = i + 1 {
        let c = cantus[i]
        if i == n - 1 {
          slots.push({
            onset: c.onset,
            dur: c.dur,
            strong: true,
            prefer_suspension: false,
            cf_idx: i,
          })
        } else {
          let half = c.dur * rat(1, 2)
          slots.push({
            onset: c.onset,
            dur: half,
            strong: true,
            prefer_suspension: false,
            cf_idx: i,
          })
          slots.push({
            onset: c.onset + half,
            dur: c.dur - half,
            strong: false,
            prefer_suspension: false,
            cf_idx: i,
          })
        }
      }
    Third =>
      for i = 0; i < n; i = i + 1 {
        let c = cantus[i]
        if i == n - 1 {
          slots.push({
            onset: c.onset,
            dur: c.dur,
            strong: true,
            prefer_suspension: false,
            cf_idx: i,
          })
        } else {
          let q = c.dur * rat(1, 4)
          for k = 0; k < 4; k = k + 1 {
            slots.push({
              onset: c.onset + q * @time.Rat::from_int(k),
              dur: q,
              strong: k == 0,
              prefer_suspension: false,
              cf_idx: i,
            })
          }
        }
      }
    Fourth =>
      // Syncopated 4th-species ligature grid: weak-beat preparation -> strong-beat suspension -> weak-beat resolution
      for i = 0; i < n; i = i + 1 {
        let c = cantus[i]
        if i == 0 {
          // Classic Fuxian half-rest entrance on weak half-bar to prepare first suspension
          let half = c.dur * rat(1, 2)
          slots.push({
            onset: c.onset + half,
            dur: c.dur - half,
            strong: false,
            prefer_suspension: false,
            cf_idx: i,
          })
        } else if i == n - 1 {
          slots.push({
            onset: c.onset,
            dur: c.dur,
            strong: true,
            prefer_suspension: false,
            cf_idx: i,
          })
        } else {
          let half = c.dur * rat(1, 2)
          slots.push({
            onset: c.onset,
            dur: half,
            strong: true,
            prefer_suspension: true,
            cf_idx: i,
          })
          slots.push({
            onset: c.onset + half,
            dur: c.dur - half,
            strong: false,
            prefer_suspension: false,
            cf_idx: i,
          })
        }
      }
    Fifth =>
      // Florid 5th species: Schottstaedt rhythmic cells staggered against cantus attacks
      for i = 0; i < n; i = i + 1 {
        let c = cantus[i]
        if i == 0 {
          // Staggered off-beat entry breaks downbeat lockstep immediately
          let half = c.dur * rat(1, 2)
          slots.push({
            onset: c.onset + half,
            dur: c.dur - half,
            strong: false,
            prefer_suspension: false,
            cf_idx: i,
          })
        } else if i == n - 1 {
          slots.push({
            onset: c.onset,
            dur: c.dur,
            strong: true,
            prefer_suspension: false,
            cf_idx: i,
          })
        } else {
          let r = ctx.rand_at(i.to_int64(), 5L, draw=11UL)
          let half = c.dur * rat(1, 2)
          let q = c.dur * rat(1, 4)
          if i % 2 == 1 {
            // Tied suspension on strong beat -> stepwise resolution + florid continuation
            slots.push({
              onset: c.onset,
              dur: half,
              strong: true,
              prefer_suspension: true,
              cf_idx: i,
            })
            slots.push({
              onset: c.onset + half,
              dur: q,
              strong: false,
              prefer_suspension: false,
              cf_idx: i,
            })
            slots.push({
              onset: c.onset + half + q,
              dur: c.dur - half - q,
              strong: false,
              prefer_suspension: false,
              cf_idx: i,
            })
          } else if r < 0.5 {
            // [Q, Q, H] cell (Schottstaedt RhyPat[4])
            slots.push({
              onset: c.onset,
              dur: q,
              strong: true,
              prefer_suspension: false,
              cf_idx: i,
            })
            slots.push({
              onset: c.onset + q,
              dur: q,
              strong: false,
              prefer_suspension: false,
              cf_idx: i,
            })
            slots.push({
              onset: c.onset + half,
              dur: c.dur - half,
              strong: false,
              prefer_suspension: false,
              cf_idx: i,
            })
          } else {
            // [H, Q, Q] cell (Schottstaedt RhyPat[2])
            slots.push({
              onset: c.onset,
              dur: half,
              strong: true,
              prefer_suspension: true,
              cf_idx: i,
            })
            slots.push({
              onset: c.onset + half,
              dur: q,
              strong: false,
              prefer_suspension: false,
              cf_idx: i,
            })
            slots.push({
              onset: c.onset + half + q,
              dur: c.dur - half - q,
              strong: false,
              prefer_suspension: false,
              cf_idx: i,
            })
          }
        }
      }
  }
  slots
}

///|
/// Partial beam-search state for `SpeciesSolver`.
priv struct BeamState {
  notes : Array[CounterpointNote]
  cost : Int
  max_midi : Int
  max_count : Int
  pending_susp_res : Bool
  pending_pass_dir : Int // 0 = none, +1 = must step up, -1 = must step down
}

///|
fn clone_notes_push(
  arr : Array[CounterpointNote],
  item : CounterpointNote,
) -> Array[CounterpointNote] {
  let out : Array[CounterpointNote] = []
  for x in arr {
    out.push(x)
  }
  out.push(item)
  out
}

///|
/// Evaluates hard constraints and Schottstaedt Fibonacci soft penalties for placing
/// candidate pitch `cand` at slot `slot_idx`. Returns `Some((cost, is_susp, next_susp_res, next_pass_dir))`
/// or `None` if any hard Fux/Ebcioglu/invertibility rule is violated.
fn eval_candidate(
  state : BeamState,
  cand : @harmony.SpelledPitch,
  slot : RhythmSlot,
  slot_idx : Int,
  total_slots : Int,
  cantus : Array[CounterpointNote],
  cfg : SpeciesConfig,
  other_voices : Array[Array[CounterpointNote]],
  ctx : @harmony.EvalCtx,
) -> (Int, Bool, Bool, Int)? {
  let cf_curr = cantus[slot.cf_idx]
  let is_first = slot_idx == 0
  let is_last = slot_idx == total_slots - 1
  let is_penult = slot_idx == total_slots - 2

  // 1. Voice crossing guard against cantus
  match cfg.position {
    Above => {
      if is_first || is_last {
        if cand.midi < cf_curr.midi {
          return None
        }
      } else if cand.midi <= cf_curr.midi {
        return None
      }
    }
    Below => {
      if is_first || is_last {
        if cand.midi > cf_curr.midi {
          return None
        }
      } else if cand.midi >= cf_curr.midi {
        return None
      }
    }
  }

  // Max spacing (2 octaves + 3rd)
  if iabs(cand.midi - cf_curr.midi) > 28 {
    return None
  }

  // 2. Simultaneous cross-relation check against cantus & all extra voices
  if is_cross_relation(cf_curr.pitch, cand) {
    return None
  }
  for ov in other_voices {
    match note_at_time(ov, slot.onset) {
      Some(onote) => {
        if is_cross_relation(onote.pitch, cand) {
          return None
        }
        // Avoid dissonant clashes against extra fixed voices on strong beats
        if slot.strong && !is_consonant(onote.pitch, cand) {
          return None
        }
      }
      None => ()
    }
  }

  // 3. First and last note cadence requirements
  if is_first {
    if !is_invertible_consonance(cf_curr.pitch, cand, cfg.invertible) {
      return None
    }
    if cfg.strict_fux_bounds {
      if !is_perfect_consonance(cf_curr.pitch, cand) {
        return None
      }
      let cf_deg = @harmony.mod_pos(cf_curr.pitch.step - cfg.scale.root.step, 7)
      let deg = @harmony.mod_pos(cand.step - cfg.scale.root.step, 7)
      if cf_deg == 0 && deg != 0 && deg != 4 {
        return None
      }
    }
    return Some((0, false, false, 0))
  }

  let prev_cp = state.notes[state.notes.length() - 1]
  let prev_cf = match note_at_time(cantus, prev_cp.onset) {
    Some(n) => n
    None => cf_curr
  }

  // Consecutive cross-relation check against previous cantus note
  if is_cross_relation(prev_cf.pitch, cand) {
    return None
  }

  // 4. Hard melodic leap filter
  if is_bad_melodic_leap(prev_cp.pitch, cand) {
    return None
  }

  // 5. Pending suspension resolution enforcement (MUST step down to consonance!)
  if state.pending_susp_res {
    if !is_step_down(prev_cp.pitch, cand) {
      return None
    }
    if !is_invertible_consonance(cf_curr.pitch, cand, cfg.invertible) {
      return None
    }
    // Never double a bass/cantus resolution note in unison on interior beat
    if !is_last && cand.midi == cf_curr.midi {
      return None
    }
  }

  // 6. Pending passing-tone continuation enforcement (MUST continue by step in same direction to consonance!)
  if state.pending_pass_dir != 0 {
    let dir = isign(cand.step - prev_cp.pitch.step)
    if !is_step_interval(prev_cp.pitch, cand) || dir != state.pending_pass_dir {
      return None
    }
    if !is_invertible_consonance(cf_curr.pitch, cand, cfg.invertible) {
      return None
    }
  }

  // 7. Vertical consonance, suspension, and passing-tone rules
  let cons_ok = is_invertible_consonance(cf_curr.pitch, cand, cfg.invertible)
  let mut is_susp = false
  let mut next_susp_res = false
  let mut next_pass_dir = 0
  let mut cost = 0

  if is_last {
    if cfg.strict_fux_bounds {
      // Strict Fuxian species ends on P1 or P8 (never P5), approached by step if possible
      let num = diatonic_interval_num(cf_curr.pitch, cand)
      if !(num == 1 || num == 8) || is_augmented_or_diminished(cf_curr.pitch, cand) {
        return None
      }
    } else if !cons_ok {
      return None
    }
    if !is_step_interval(prev_cp.pitch, cand) {
      cost = cost + 13 // Schottstaedt LeapAtCadencePenalty
    }
  } else if slot.strong {
    if !cons_ok {
      // Strong-beat dissonance allowed ONLY as a prepared 4th/5th-species suspension!
      let allow_susp = (cfg.species == Fourth || cfg.species == Fifth) &&
        slot.prefer_suspension &&
        cand.midi == prev_cp.midi &&
        cand.step == prev_cp.pitch.step &&
        !prev_cp.is_suspension &&
        is_invertible_consonance(prev_cf.pitch, prev_cp.pitch, cfg.invertible) &&
        is_valid_suspension_dissonance(cf_curr.pitch, cand, cfg.position)
      if !allow_susp {
        return None
      }
      is_susp = true
      next_susp_res = true
      cost = cost - 8 // Reward genuine prepared suspension!
    } else if slot.prefer_suspension && cand.midi == prev_cp.midi && cand.step == prev_cp.pitch.step {
      // Consonant syncopated tie (4th/5th species)
      is_susp = true
      cost = cost - 2
    }
  } else {
    // Weak beat
    if !cons_ok {
      // Passing tone allowed in 2nd, 3rd, 5th species if approached by step from consonance
      let allow_passing = (
          cfg.species == Second || cfg.species == Third || cfg.species == Fifth
        ) &&
        !is_penult &&
        !state.pending_susp_res &&
        is_step_interval(prev_cp.pitch, cand) &&
        is_invertible_consonance(prev_cf.pitch, prev_cp.pitch, cfg.invertible)
      if !allow_passing {
        return None
      }
      next_pass_dir = isign(cand.step - prev_cp.pitch.step)
      cost = cost + 1
    }
  }

  // 8. Hard ban on parallel/antiparallel P5/P8 & hidden P5/P8 against cantus
  let cf_move = isign(cf_curr.midi - prev_cf.midi)
  let cp_move = isign(cand.midi - prev_cp.midi)
  let prev_perf = is_perfect_consonance(prev_cf.pitch, prev_cp.pitch)
  let curr_perf = is_perfect_consonance(cf_curr.pitch, cand)
  let prev_num = diatonic_interval_num(prev_cf.pitch, prev_cp.pitch)
  let curr_num = diatonic_interval_num(cf_curr.pitch, cand)

  if curr_perf && (cf_move != 0 || cp_move != 0) {
    // Parallel or antiparallel P5 -> P5 or P8/P1 -> P8/P1
    let prev_p5 = prev_perf && prev_num == 5
    let curr_p5 = curr_num == 5
    let prev_p8 = prev_perf && (prev_num == 1 || prev_num == 8)
    let curr_p8 = curr_num == 1 || curr_num == 8
    if (prev_p5 && curr_p5) || (prev_p8 && curr_p8) {
      return None
    }
    // Hidden (direct) P5/P8: direct motion into perfect consonance
    if cf_move != 0 && cp_move == cf_move {
      return None
    }
  }

  // Also prevent downbeat-to-downbeat parallel P5/P8 (after-beat fifths/octaves in 2nd-5th species!)
  if slot.strong && slot_idx >= 2 {
    let mut k = state.notes.length() - 1
    while k >= 0 {
      if state.notes[k].onset < slot.onset {
        let prev_sb = state.notes[k]
        match note_at_time(cantus, prev_sb.onset) {
          Some(cf_sb) =>
            if cf_sb.onset < cf_curr.onset {
              let sb_perf = is_perfect_consonance(cf_sb.pitch, prev_sb.pitch)
              let sb_num = diatonic_interval_num(cf_sb.pitch, prev_sb.pitch)
              if curr_perf && sb_perf {
                let same_p5 = sb_num == 5 && curr_num == 5
                let same_p8 = (sb_num == 1 || sb_num == 8) &&
                  (curr_num == 1 || curr_num == 8)
                if (same_p5 || same_p8) &&
                  (prev_sb.midi != cand.midi || cf_sb.midi != cf_curr.midi) {
                  return None
                }
              }
              break
            }
          None => ()
        }
      }
      k = k - 1
    }
  }

  // 9. Invertible-at-the-tenth ban on parallel 3rds and parallel 6ths (which invert to parallel 8ves/5ths!)
  if cfg.invertible == Tenth && cf_move != 0 && cp_move == cf_move {
    if (prev_num == 3 && curr_num == 3) || (prev_num == 6 && curr_num == 6) {
      return None
    }
  }

  // Also check parallels against extra voices in multi-voice solving
  for ov in other_voices {
    match (note_at_time(ov, prev_cp.onset), note_at_time(ov, slot.onset)) {
      (Some(o_prev), Some(o_curr)) => {
        let o_move = isign(o_curr.midi - o_prev.midi)
        if is_perfect_consonance(o_curr.pitch, cand) &&
          is_perfect_consonance(o_prev.pitch, prev_cp.pitch) &&
          (o_move != 0 || cp_move != 0) {
          let on1 = diatonic_interval_num(o_prev.pitch, prev_cp.pitch)
          let on2 = diatonic_interval_num(o_curr.pitch, cand)
          if (on1 == 5 && on2 == 5) ||
            ((on1 == 1 || on1 == 8) && (on2 == 1 || on2 == 8)) {
            return None
          }
        }
      }
      _ => ()
    }
  }

  // 10. Schottstaedt Fibonacci soft weights (1, 2, 3, 5, 8, 13, 21, 34)
  if cf_move != 0 && cp_move != 0 {
    if cf_move == -cp_move {
      cost = cost - 3 // Reward contrary motion
    } else {
      cost = cost + 2 // Penalize direct motion
    }
  }
  if curr_perf && !is_last {
    cost = cost + 3 // Prefer imperfect consonances (3rds/6ths) on interior beats
  }
  let mel_semi = iabs(cand.midi - prev_cp.midi)
  if mel_semi == 0 && !is_susp {
    cost = cost + 5 // Discourage stagnant repeated notes unless tied suspension
  } else if mel_semi <= 2 {
    cost = cost - 2 // Prefer conjunct stepwise motion
  } else if mel_semi >= 5 {
    cost = cost + 5 // Penalize larger leaps
    if mel_semi == 12 {
      cost = cost + 5
    }
  }

  // Penalize uncompensated consecutive skips in same direction
  if state.notes.length() >= 2 {
    let pp = state.notes[state.notes.length() - 2]
    let d1 = prev_cp.midi - pp.midi
    let d2 = cand.midi - prev_cp.midi
    if iabs(d1) > 2 && iabs(d2) > 2 && isign(d1) == isign(d2) {
      cost = cost + 8
    }
    if iabs(d1) >= 5 && isign(d1) == isign(d2) {
      cost = cost + 13
    }
    // Ebcioglu merged-melodic constraint: avoid outlining a 7th or 9th in 3 notes
    let span3 = iabs(cand.midi - pp.midi)
    if (span3 == 10 || span3 == 11 || span3 == 13 || span3 == 14) &&
      isign(d1) == isign(d2) {
      return None
    }
  }

  // Prefer leading tone at penultimate cadence slot
  if is_penult {
    let deg = @harmony.mod_pos(cand.step - cfg.scale.root.step, 7)
    if deg == 6 {
      cost = cost - 6
    }
  }

  // Deterministic jitter tie-breaker via EvalCtx (0..1)
  let tie = if ctx.rand_at(slot_idx.to_int64(), cand.midi.to_int64(), draw=7UL) >
    0.5 {
    1
  } else {
    0
  }
  Some((cost + tie, is_susp, next_susp_res, next_pass_dir))
}

///|
/// Beam-search multi-voice Fux/Schottstaedt/Ebcioglu species counterpoint solver.
pub struct SpeciesSolver {
  beam_width : Int
}

///|
/// Creates a `SpeciesSolver` with configurable beam width (default 24).
pub fn SpeciesSolver::new(beam_width? : Int = 24) -> SpeciesSolver {
  let w = if beam_width < 4 { 4 } else { beam_width }
  { beam_width: w }
}

///|
/// Solves a counterpoint voice against `cantus` (and optional extra fixed voices)
/// under `cfg`, enforcing `fuel` as a hard step budget.
pub fn SpeciesSolver::solve(
  self : SpeciesSolver,
  cantus : Array[CounterpointNote],
  cfg : SpeciesConfig,
  ctx : @harmony.EvalCtx,
  fuel : FuelMeter,
  other_voices? : Array[Array[CounterpointNote]] = [],
) -> Array[CounterpointNote] raise CounterpointError {
  if cantus.length() == 0 {
    raise CounterpointError::InvalidInput(reason="empty cantus firmus")
  }
  let slots = plan_rhythm_slots(cantus, cfg.species, ctx)
  let total_slots = slots.length()
  let diatonic_normal = build_diatonic_domain(
    cfg.scale,
    cfg.is_minor,
    cfg.min_midi,
    cfg.max_midi,
    false,
  )
  let diatonic_cadential = build_diatonic_domain(
    cfg.scale,
    cfg.is_minor,
    cfg.min_midi,
    cfg.max_midi,
    true,
  )
  if diatonic_normal.length() == 0 {
    raise CounterpointError::Infeasible(reason="empty diatonic pitch domain")
  }

  let mut beam : Array[BeamState] = [
    {
      notes: [],
      cost: 0,
      max_midi: -1,
      max_count: 0,
      pending_susp_res: false,
      pending_pass_dir: 0,
    },
  ]

  for si = 0; si < total_slots; si = si + 1 {
    let slot = slots[si]
    let is_penult = si == total_slots - 2
    let domain = if is_penult && cfg.is_minor {
      diatonic_cadential
    } else {
      diatonic_normal
    }
    let next_beam : Array[BeamState] = []

    for st in beam {
      for cand in domain {
        fuel.consume(cost=1)
        match eval_candidate(
          st,
          cand,
          slot,
          si,
          total_slots,
          cantus,
          cfg,
          other_voices,
          ctx,
        ) {
          Some((delta_cost, is_susp, next_susp_res, next_pass_dir)) => {
            let new_max = if cand.midi > st.max_midi {
              cand.midi
            } else {
              st.max_midi
            }
            let new_max_cnt = if cand.midi > st.max_midi {
              1
            } else if cand.midi == st.max_midi {
              st.max_count + 1
            } else {
              st.max_count
            }
            let climax_adj = if cfg.require_unique_climax &&
              si == total_slots - 1 {
              if new_max_cnt == 1 {
                -13
              } else {
                21
              }
            } else {
              0
            }
            let vel = if slot.strong { 0.85 } else { 0.72 }
            let note = CounterpointNote::new(
              onset=slot.onset,
              dur=slot.dur,
              pitch=cand,
              is_suspension=is_susp,
              velocity=vel,
            )
            next_beam.push({
              notes: clone_notes_push(st.notes, note),
              cost: st.cost + delta_cost + climax_adj,
              max_midi: new_max,
              max_count: new_max_cnt,
              pending_susp_res: next_susp_res,
              pending_pass_dir: next_pass_dir,
            })
          }
          None => ()
        }
      }
    }

    if next_beam.length() == 0 {
      raise CounterpointError::Infeasible(
        reason="no legal counterpoint continuation at slot " + si.to_string(),
      )
    }

    // Sort ascending by cost and prune to beam_width
    next_beam.sort_by(fn(a, b) { a.cost.compare(b.cost) })
    let pruned : Array[BeamState] = []
    let cap = if next_beam.length() < self.beam_width {
      next_beam.length()
    } else {
      self.beam_width
    }
    for k = 0; k < cap; k = k + 1 {
      pruned.push(next_beam[k])
    }
    beam = pruned
  }

  // Pick best final solution preferring unique climax when required
  let mut best = beam[0]
  if cfg.require_unique_climax {
    for st in beam {
      if st.max_count == 1 {
        best = st
        break
      }
    }
  }
  best.notes
}

///|
/// Top-level convenience entrypoint solving species counterpoint and wrapping into a `PolyScore`.
pub fn solve_species(
  cantus : Array[CounterpointNote],
  cfg : SpeciesConfig,
  ctx : @harmony.EvalCtx,
  fuel : FuelMeter,
) -> PolyScore raise CounterpointError {
  let solver = SpeciesSolver::new()
  let cp = solver.solve(cantus, cfg, ctx, fuel)
  let voices = match cfg.position {
    Above => [cp, cantus]
    Below => [cantus, cp]
  }
  {
    voices,
    scale: cfg.scale,
    is_minor: cfg.is_minor,
    invertible: cfg.invertible,
    speac_arc: [],
  }
}

///|
/// Merges sorted unique rational boundary timestamps from two voices.
fn collect_slice_times(
  v1 : Array[CounterpointNote],
  v2 : Array[CounterpointNote],
) -> Array[@time.Rat] {
  let raw : Array[@time.Rat] = []
  for n in v1 {
    raw.push(n.onset)
    raw.push(n.onset + n.dur)
  }
  for n in v2 {
    raw.push(n.onset)
    raw.push(n.onset + n.dur)
  }
  raw.sort()
  let uniq : Array[@time.Rat] = []
  for t in raw {
    if uniq.length() == 0 || uniq[uniq.length() - 1] != t {
      uniq.push(t)
    }
  }
  uniq
}

///|
/// Computes pairwise onset Jaccard similarity `|onsets(v1) ∩ onsets(v2)| / |onsets(v1) ∪ onsets(v2)|`
/// over the overlapping time window of `v1` and `v2`.
pub fn onset_jaccard(
  v1 : Array[CounterpointNote],
  v2 : Array[CounterpointNote],
) -> Double {
  if v1.length() == 0 || v2.length() == 0 {
    return 0.0
  }
  let start1 = v1[0].onset
  let end1 = v1[v1.length() - 1].onset + v1[v1.length() - 1].dur
  let start2 = v2[0].onset
  let end2 = v2[v2.length() - 1].onset + v2[v2.length() - 1].dur
  let ov_start = if start1 > start2 { start1 } else { start2 }
  let ov_end = if end1 < end2 { end1 } else { end2 }
  if ov_start >= ov_end {
    return 0.0
  }
  let o1 : Array[@time.Rat] = []
  for n in v1 {
    if n.onset >= ov_start && n.onset < ov_end {
      o1.push(n.onset)
    }
  }
  let o2 : Array[@time.Rat] = []
  for n in v2 {
    if n.onset >= ov_start && n.onset < ov_end {
      o2.push(n.onset)
    }
  }
  let mut inter = 0
  for t1 in o1 {
    let mut found = false
    for t2 in o2 {
      if t1 == t2 {
        found = true
        break
      }
    }
    if found {
      inter = inter + 1
    }
  }
  let union = o1.length() + o2.length() - inter
  if union <= 0 {
    0.0
  } else {
    inter.to_double() / union.to_double()
  }
}

///|
/// Audits two polyphonic voices for parallel/hidden P5/P8, cross-relations, voice crossings,
/// bad leaps, suspension resolution, contrary motion ratio, rhythmic independence, and
/// invertible-counterpoint projection validity.
pub fn audit_counterpoint(
  v1 : Array[CounterpointNote],
  v2 : Array[CounterpointNote],
  invertible? : InvertibleAt = NoInvert,
  check_rhythmic_independence? : Bool = false,
) -> CounterpointAudit {
  let reasons : Array[String] = []
  let mut parallel_perfect = 0
  let mut hidden_perfect = 0
  let mut cross_rel = 0
  let mut crossings = 0
  let mut bad_leaps = 0
  let mut unresolved_diss = 0
  let mut susp_total = 0
  let mut susp_resolved = 0
  let mut inv_violations = 0
  let mut moving_steps = 0
  let mut contrary_steps = 0

  // Melodic leap audits on both voices
  for i = 1; i < v1.length(); i = i + 1 {
    if is_bad_melodic_leap(v1[i - 1].pitch, v1[i].pitch) {
      bad_leaps = bad_leaps + 1
    }
  }
  for i = 1; i < v2.length(); i = i + 1 {
    if is_bad_melodic_leap(v2[i - 1].pitch, v2[i].pitch) {
      bad_leaps = bad_leaps + 1
    }
  }

  let times = collect_slice_times(v1, v2)
  let mut prev_pair : (CounterpointNote, CounterpointNote)? = None
  let mut expected_order : Int = 0 // +1 => v1 >= v2, -1 => v2 >= v1
  let mut prev_diss_note : (Int, CounterpointNote)? = None // (voice_id 1|2, note)

  for i = 0; i + 1 < times.length(); i = i + 1 {
    let t = times[i]
    match (note_at_time(v1, t), note_at_time(v2, t)) {
      (Some(n1), Some(n2)) => {
        // Voice crossing tracking
        let ord = isign(n1.midi - n2.midi)
        if expected_order == 0 && ord != 0 {
          expected_order = ord
        } else if expected_order != 0 && ord != 0 && ord != expected_order {
          crossings = crossings + 1
        }

        // Simultaneous chromatic cross-relation
        if is_cross_relation(n1.pitch, n2.pitch) {
          cross_rel = cross_rel + 1
        }

        // Check resolution of any prior dissonant suspension/passing tone
        match prev_diss_note {
          Some((vid, dn)) => {
            let cur_n = if vid == 1 { n1 } else { n2 }
            let oth_n = if vid == 1 { n2 } else { n1 }
            if cur_n.onset != dn.onset {
              if dn.is_suspension {
                if is_step_down(dn.pitch, cur_n.pitch) &&
                  is_consonant(cur_n.pitch, oth_n.pitch) {
                  susp_resolved = susp_resolved + 1
                } else {
                  unresolved_diss = unresolved_diss + 1
                }
              } else if !is_step_interval(dn.pitch, cur_n.pitch) ||
                !is_consonant(cur_n.pitch, oth_n.pitch) {
                unresolved_diss = unresolved_diss + 1
              }
              prev_diss_note = None
            }
          }
          None => ()
        }

        // Check current slice consonance & invertible projection
        let curr_cons = is_consonant(n1.pitch, n2.pitch)
        let curr_num = diatonic_interval_num(n1.pitch, n2.pitch)
        let is_weak_step_pass = match prev_pair {
          Some((p1, p2)) => {
            let m1 = n1.onset != p1.onset
            let m2 = n2.onset != p2.onset
            (m1 && !m2 && is_step_interval(p1.pitch, n1.pitch)) ||
            (m2 && !m1 && is_step_interval(p2.pitch, n2.pitch))
          }
          None => false
        }
        if curr_cons {
          if !is_invertible_consonance(n1.pitch, n2.pitch, invertible) {
            // Unprepared/structural P5 (Octave) or 6th (Twelfth) is an invertible violation;
            // tied suspensions (4-3 -> 5-6) and weak stepwise passing tones (4 -> 5) are legal.
            if !n1.is_suspension && !n2.is_suspension && !is_weak_step_pass {
              inv_violations = inv_violations + 1
            }
          }
        } else {
          // Dissonance: check if marked suspension or stepwise passing/neighbor
          if n1.is_suspension {
            susp_total = susp_total + 1
            prev_diss_note = Some((1, n1))
          } else if n2.is_suspension {
            susp_total = susp_total + 1
            prev_diss_note = Some((2, n2))
          } else {
            // Must be approached by step from previous note of the moving voice
            match prev_pair {
              Some((p1, p2)) => {
                let m1 = n1.onset != p1.onset
                let m2 = n2.onset != p2.onset
                if m1 && !m2 && is_step_interval(p1.pitch, n1.pitch) {
                  prev_diss_note = Some((1, n1))
                } else if m2 && !m1 && is_step_interval(p2.pitch, n2.pitch) {
                  prev_diss_note = Some((2, n2))
                } else {
                  unresolved_diss = unresolved_diss + 1
                }
              }
              None => unresolved_diss = unresolved_diss + 1
            }
          }
        }

        // Motion, parallel P5/P8, hidden P5/P8, consecutive cross-relation, Tenth parallels
        match prev_pair {
          Some((p1, p2)) => {
            let dm1 = isign(n1.midi - p1.midi)
            let dm2 = isign(n2.midi - p2.midi)
            if dm1 != 0 && dm2 != 0 {
              moving_steps = moving_steps + 1
              if dm1 == -dm2 {
                contrary_steps = contrary_steps + 1
              }
            }
            // Consecutive cross-voice cross-relation (skip if same note held)
            if n1.onset != p1.onset &&
              n2.onset != p2.onset &&
              (
                is_cross_relation(p1.pitch, n2.pitch) ||
                is_cross_relation(p2.pitch, n1.pitch)
              ) {
              cross_rel = cross_rel + 1
            }
            let prev_perf = is_perfect_consonance(p1.pitch, p2.pitch)
            let curr_perf = is_perfect_consonance(n1.pitch, n2.pitch)
            let prev_num = diatonic_interval_num(p1.pitch, p2.pitch)
            if curr_perf && (dm1 != 0 || dm2 != 0) {
              if prev_perf &&
                (
                  (prev_num == 5 && curr_num == 5) ||
                  (
                    (prev_num == 1 || prev_num == 8) &&
                    (curr_num == 1 || curr_num == 8)
                  )
                ) {
                parallel_perfect = parallel_perfect + 1
              } else if dm1 != 0 && dm1 == dm2 {
                // Direct motion to P5/P8 in outer voices with upper-voice leap
                let hi_leap = if n1.midi >= n2.midi {
                  iabs(n1.midi - p1.midi) > 2
                } else {
                  iabs(n2.midi - p2.midi) > 2
                }
                if hi_leap {
                  hidden_perfect = hidden_perfect + 1
                }
              }
            }
            if invertible == Tenth && dm1 != 0 && dm1 == dm2 {
              if (prev_num == 3 && curr_num == 3) ||
                (prev_num == 6 && curr_num == 6) {
                inv_violations = inv_violations + 1
              }
            }
          }
          None => ()
        }
        prev_pair = Some((n1, n2))
      }
      _ => prev_pair = None
    }
  }

  // Trailing unresolved dissonance at end of piece
  match prev_diss_note {
    Some(_) => unresolved_diss = unresolved_diss + 1
    None => ()
  }

  let contrary_ratio = if moving_steps == 0 {
    1.0
  } else {
    contrary_steps.to_double() / moving_steps.to_double()
  }
  let jaccard = onset_jaccard(v1, v2)
  let uniq_climax = has_unique_climax(v1) || has_unique_climax(v2)

  if parallel_perfect > 0 {
    reasons.push("parallel_perfect:" + parallel_perfect.to_string())
  }
  if hidden_perfect > 0 {
    reasons.push("hidden_perfect:" + hidden_perfect.to_string())
  }
  if cross_rel > 0 {
    reasons.push("cross_relation:" + cross_rel.to_string())
  }
  if crossings > 0 {
    reasons.push("voice_crossing:" + crossings.to_string())
  }
  if bad_leaps > 0 {
    reasons.push("bad_leap:" + bad_leaps.to_string())
  }
  if unresolved_diss > 0 {
    reasons.push("unresolved_dissonance:" + unresolved_diss.to_string())
  }
  if inv_violations > 0 {
    reasons.push("invertible_violation:" + inv_violations.to_string())
  }
  if check_rhythmic_independence && jaccard >= 0.65 {
    reasons.push("rhythmic_lockstep_jaccard_ge_0.65")
  }

  let inv_ok = inv_violations == 0
  let passed = reasons.length() == 0
  {
    passed,
    parallel_perfect_count: parallel_perfect,
    hidden_perfect_count: hidden_perfect,
    cross_relation_count: cross_rel,
    voice_crossing_count: crossings,
    bad_leap_count: bad_leaps,
    unresolved_dissonance_count: unresolved_diss,
    suspension_count: susp_total,
    resolved_suspension_count: susp_resolved,
    contrary_motion_ratio: contrary_ratio,
    onset_jaccard_overlap: jaccard,
    invertible_valid: inv_ok,
    invertible_violations: inv_violations,
    unique_climax: uniq_climax,
    reasons,
  }
}

///|
/// Audits all voice pairs of a multi-voice `PolyScore`.
pub fn audit_polyscore(
  score : PolyScore,
  check_rhythmic_independence? : Bool = true,
) -> CounterpointAudit {
  let nv = score.voices.length()
  if nv < 2 {
    return {
      passed: true,
      parallel_perfect_count: 0,
      hidden_perfect_count: 0,
      cross_relation_count: 0,
      voice_crossing_count: 0,
      bad_leap_count: 0,
      unresolved_dissonance_count: 0,
      suspension_count: 0,
      resolved_suspension_count: 0,
      contrary_motion_ratio: 1.0,
      onset_jaccard_overlap: 0.0,
      invertible_valid: true,
      invertible_violations: 0,
      unique_climax: true,
      reasons: [],
    }
  }
  let mut parallel_perfect = 0
  let mut hidden_perfect = 0
  let mut cross_rel = 0
  let mut crossings = 0
  let mut bad_leaps = 0
  let mut unresolved_diss = 0
  let mut susp_total = 0
  let mut susp_resolved = 0
  let mut inv_violations = 0
  let mut contrary_sum = 0.0
  let mut max_jaccard = 0.0
  let mut pair_count = 0
  let mut uniq_any = false
  let reasons : Array[String] = []

  for i = 0; i < nv; i = i + 1 {
    for j = i + 1; j < nv; j = j + 1 {
      let a = audit_counterpoint(
        score.voices[i],
        score.voices[j],
        invertible=score.invertible,
        check_rhythmic_independence~,
      )
      parallel_perfect = parallel_perfect + a.parallel_perfect_count
      // Hidden perfects strictly checked on outer voices (0 and nv-1)
      if i == 0 && j == nv - 1 {
        hidden_perfect = hidden_perfect + a.hidden_perfect_count
      }
      cross_rel = cross_rel + a.cross_relation_count
      crossings = crossings + a.voice_crossing_count
      bad_leaps = bad_leaps + a.bad_leap_count
      unresolved_diss = unresolved_diss + a.unresolved_dissonance_count
      susp_total = susp_total + a.suspension_count
      susp_resolved = susp_resolved + a.resolved_suspension_count
      inv_violations = inv_violations + a.invertible_violations
      contrary_sum = contrary_sum + a.contrary_motion_ratio
      if a.onset_jaccard_overlap > max_jaccard {
        max_jaccard = a.onset_jaccard_overlap
      }
      if a.unique_climax {
        uniq_any = true
      }
      for r in a.reasons {
        reasons.push("v" + i.to_string() + "-v" + j.to_string() + ":" + r)
      }
      pair_count = pair_count + 1
    }
  }
  let avg_contrary = if pair_count > 0 {
    contrary_sum / pair_count.to_double()
  } else {
    1.0
  }
  {
    passed: reasons.length() == 0,
    parallel_perfect_count: parallel_perfect,
    hidden_perfect_count: hidden_perfect,
    cross_relation_count: cross_rel,
    voice_crossing_count: crossings,
    bad_leap_count: bad_leaps,
    unresolved_dissonance_count: unresolved_diss,
    suspension_count: susp_total,
    resolved_suspension_count: susp_resolved,
    contrary_motion_ratio: avg_contrary,
    onset_jaccard_overlap: max_jaccard,
    invertible_valid: inv_violations == 0,
    invertible_violations: inv_violations,
    unique_climax: uniq_any,
    reasons,
  }
}
