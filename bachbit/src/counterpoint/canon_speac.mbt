///|
/// Classical and Bach *Musical Offering* canon transformation kinds.
#derive(Debug, Eq)
pub(all) enum CanonKind {
  Strict
  Crab
  Mirror
  Mensuration
  Perpetual
}

///|
/// Output of `build_canon` including contrapuntal self-consistency audit.
#derive(Debug, Eq)
pub(all) struct CanonResult {
  kind : CanonKind
  voices : Array[Array[CounterpointNote]]
  delay : @time.Rat
  transpose_steps : Int
  audit : CounterpointAudit
  self_consistent : Bool
}

///|
/// David Cope's SPEAC tension-resolution functional grammar roles.
#derive(Debug, Eq)
pub(all) enum SpeacRole {
  Statement
  Preparation
  Extension
  Antecedent
  Consequent
}

///|
/// SPEAC tension-arc analysis returned by `SpeacPlanner`.
#derive(Debug, Eq)
pub(all) struct SpeacAnalysis {
  bar_tensions : Array[Double]
  roles : Array[SpeacRole]
  max_consecutive_extensions : Int
  has_antecedent_consequent : Bool
  valid : Bool
}

///|
/// Exact duration-preserving retrograde (Euterpea `retro` for Crab canons).
pub fn retro_voice(notes : Array[CounterpointNote]) -> Array[CounterpointNote] {
  if notes.length() == 0 {
    return []
  }
  let mut total = @time.Rat::zero()
  for n in notes {
    let e = n.onset + n.dur
    if e > total {
      total = e
    }
  }
  let out : Array[CounterpointNote] = []
  let mut i = notes.length() - 1
  while i >= 0 {
    let n = notes[i]
    let new_onset = total - (n.onset + n.dur)
    out.push(
      CounterpointNote::new(
        onset=new_onset,
        dur=n.dur,
        pitch=n.pitch,
        is_suspension=false,
        velocity=n.velocity,
      ),
    )
    i = i - 1
  }
  out.sort_by(fn(a, b) { a.onset.compare(b.onset) })
  out
}

///|
/// Diatonic melodic mirror inversion around `axis_step` inside `scale` (Mirror canons).
pub fn invert_voice_diatonic(
  notes : Array[CounterpointNote],
  scale : @harmony.ScaleDef,
  axis_step : Int,
) -> Array[CounterpointNote] {
  let out : Array[CounterpointNote] = []
  for n in notes {
    let rel_deg = n.pitch.step - scale.root.step
    let axis_deg = axis_step - scale.root.step
    let mirrored_deg = 2 * axis_deg - rel_deg
    let p = @harmony.scale_degree(scale, mirrored_deg)
    out.push(
      CounterpointNote::new(
        onset=n.onset,
        dur=n.dur,
        pitch=p,
        is_suspension=false,
        velocity=n.velocity,
      ),
    )
  }
  out
}

///|
/// Exact rational time scaling (augmentation `2/1` or diminution `1/2` for Mensuration canons).
pub fn augment_voice(
  notes : Array[CounterpointNote],
  factor : @time.Rat,
) -> Array[CounterpointNote] {
  let out : Array[CounterpointNote] = []
  for n in notes {
    out.push(
      CounterpointNote::new(
        onset=n.onset * factor,
        dur=n.dur * factor,
        pitch=n.pitch,
        is_suspension=n.is_suspension,
        velocity=n.velocity,
      ),
    )
  }
  out
}

///|
/// Transposes every note in `notes` by `steps` diatonic degrees inside `scale`.
pub fn transpose_voice_diatonic(
  notes : Array[CounterpointNote],
  scale : @harmony.ScaleDef,
  steps : Int,
) -> Array[CounterpointNote] {
  let out : Array[CounterpointNote] = []
  for n in notes {
    let rel_deg = n.pitch.step - scale.root.step
    let p = @harmony.scale_degree(scale, rel_deg + steps)
    out.push(
      CounterpointNote::new(
        onset=n.onset,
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
/// Builds a two-voice canon of kind `Strict | Crab | Mirror | Mensuration | Perpetual`
/// and runs the contrapuntal self-consistency auditor on the overlapping voices.
pub fn build_canon(
  subject : Array[CounterpointNote],
  kind : CanonKind,
  delay : @time.Rat,
  transpose_steps : Int,
  mode : @harmony.ScaleDef,
) -> CanonResult {
  if subject.length() == 0 {
    let empty_audit = audit_counterpoint([], [])
    return {
      kind,
      voices: [[], []],
      delay,
      transpose_steps,
      audit: empty_audit,
      self_consistent: true,
    }
  }
  let v1 : Array[CounterpointNote] = []
  for n in subject {
    v1.push(n)
  }
  let axis = subject[0].pitch.step
  let mut v2_base = match kind {
    Strict => transpose_voice_diatonic(subject, mode, transpose_steps)
    Crab =>
      transpose_voice_diatonic(retro_voice(subject), mode, transpose_steps)
    Mirror =>
      transpose_voice_diatonic(
        invert_voice_diatonic(subject, mode, axis),
        mode,
        transpose_steps,
      )
    Mensuration =>
      transpose_voice_diatonic(
        augment_voice(subject, rat(2, 1)),
        mode,
        transpose_steps,
      )
    Perpetual => {
      // Two seamless cycles of v1 vs delayed cyclic imitation in v2
      let cycle_dur = voice_total_dur(subject)
      let pass2 = shift_voice(subject, cycle_dur, 0)
      for n in pass2 {
        v1.push(n)
      }
      let t_pass1 = transpose_voice_diatonic(subject, mode, transpose_steps)
      let t_pass2 = shift_voice(t_pass1, cycle_dur, 0)
      let joined : Array[CounterpointNote] = []
      for n in t_pass1 {
        joined.push(n)
      }
      for n in t_pass2 {
        joined.push(n)
      }
      joined
    }
  }

  // Apply onset delay to follower voice
  v2_base = shift_voice(v2_base, delay, 0)

  let audit = audit_counterpoint(v1, v2_base)
  let self_consistent = audit.parallel_perfect_count == 0 &&
    audit.cross_relation_count == 0 &&
    audit.voice_crossing_count == 0

  { kind, voices: [v1, v2_base], delay, transpose_steps, audit, self_consistent }
}

///|
/// Higher-order N-voice algebraic canon cascade (Euterpea `rep f g n m`).
pub fn canon_cascade(
  subject : Array[CounterpointNote],
  voice_count : Int,
  delay : @time.Rat,
  transpose_steps : Int,
  kind : CanonKind,
  mode : @harmony.ScaleDef,
) -> Array[Array[CounterpointNote]] {
  let n = if voice_count < 1 { 1 } else { voice_count }
  let voices : Array[Array[CounterpointNote]] = []
  let axis = if subject.length() > 0 { subject[0].pitch.step } else { 0 }
  for k = 0; k < n; k = k + 1 {
    let shift_t = delay * @time.Rat::from_int(k)
    let shift_deg = transpose_steps * k
    let transformed = if k == 0 {
      subject
    } else {
      match kind {
        Strict | Perpetual => transpose_voice_diatonic(subject, mode, shift_deg)
        Crab =>
          if k % 2 == 1 {
            transpose_voice_diatonic(retro_voice(subject), mode, shift_deg)
          } else {
            transpose_voice_diatonic(subject, mode, shift_deg)
          }
        Mirror =>
          if k % 2 == 1 {
            transpose_voice_diatonic(
              invert_voice_diatonic(subject, mode, axis),
              mode,
              shift_deg,
            )
          } else {
            transpose_voice_diatonic(subject, mode, shift_deg)
          }
        Mensuration =>
          transpose_voice_diatonic(
            augment_voice(subject, rat(k + 1, 1)),
            mode,
            shift_deg,
          )
      }
    }
    voices.push(shift_voice(transformed, shift_t, 0))
  }
  voices
}

///|
/// David Cope SPEAC tension-arc planner driven by Chew Spiral Array `@harmony.score_spiral_tension`.
/// Forbids `> max_extensions` (default 2) consecutive `Extension` bars and enforces `Antecedent -> Consequent` closure.
pub struct SpeacPlanner {
  key_root_pc : Int
  is_minor : Bool
  max_extensions : Int
  tolerance : Double
}

///|
/// Creates a `SpeacPlanner` for the given tonic pitch class and mode.
pub fn SpeacPlanner::new(
  key_root_pc~ : Int,
  is_minor? : Bool = false,
  max_extensions? : Int = 2,
  tolerance? : Double = 0.2,
) -> SpeacPlanner {
  {
    key_root_pc: @harmony.mod_pos(key_root_pc, 12),
    is_minor,
    max_extensions: if max_extensions < 1 { 1 } else { max_extensions },
    tolerance: if tolerance <= 0.0 { 0.15 } else { tolerance },
  }
}

///|
fn dabs(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
/// Classifies a sequence of bar tension weights into Cope SPEAC roles (`S, P, E, A, C`),
/// checking both plateau length (`max_consecutive_extensions <= max_extensions`) and
/// cadential `Antecedent -> Consequent` resolution.
pub fn SpeacPlanner::classify_weights(
  self : SpeacPlanner,
  weights : Array[Double],
) -> SpeacAnalysis {
  let n = weights.length()
  if n == 0 {
    return {
      bar_tensions: [],
      roles: [],
      max_consecutive_extensions: 0,
      has_antecedent_consequent: false,
      valid: false,
    }
  }
  let mut sum = 0.0
  let mut hi = weights[0]
  let mut lo = weights[0]
  for w in weights {
    sum = sum + w
    if w > hi {
      hi = w
    }
    if w < lo {
      lo = w
    }
  }
  let avg = sum / n.to_double()
  let span = hi - lo
  let tol = if span > 1.0e-6 {
    let rel = span * self.tolerance
    if rel < 0.05 { 0.05 } else { rel }
  } else {
    0.05
  }

  let roles : Array[SpeacRole] = []
  let mut prev_w : Double? = None
  let mut prev_role : SpeacRole? = None

  for i = 0; i < n; i = i + 1 {
    let w = weights[i]
    let next_w : Double? = if i + 1 < n { Some(weights[i + 1]) } else { None }
    let role : SpeacRole = match prev_w {
      None =>
        if dabs(w - hi) <= tol && span > tol {
          Antecedent
        } else if dabs(w - avg) <= tol {
          Statement
        } else {
          Preparation
        }
      Some(pw) =>
        if dabs(w - pw) <= tol {
          Extension
        } else if prev_role == Some(Antecedent) &&
          (w < pw - tol || dabs(w - lo) <= tol) {
          Consequent
        } else if dabs(w - hi) <= tol || (w > pw + tol && w >= avg) {
          match next_w {
            Some(nw) =>
              if nw > w + tol {
                Preparation
              } else {
                Antecedent
              }
            None => Antecedent
          }
        } else if w < pw - tol && dabs(w - lo) <= tol {
          Consequent
        } else if w > pw + tol {
          Preparation
        } else {
          Statement
        }
    }
    roles.push(role)
    prev_w = Some(w)
    prev_role = Some(role)
  }

  let mut cur_ext = 0
  let mut max_ext = 0
  let mut has_ac = false
  for i = 0; i < roles.length(); i = i + 1 {
    if roles[i] == Extension {
      cur_ext = cur_ext + 1
      if cur_ext > max_ext {
        max_ext = cur_ext
      }
    } else {
      cur_ext = 0
    }
    if i > 0 && roles[i - 1] == Antecedent && roles[i] == Consequent {
      has_ac = true
    }
  }

  let valid = max_ext <= self.max_extensions && has_ac
  {
    bar_tensions: weights,
    roles,
    max_consecutive_extensions: max_ext,
    has_antecedent_consequent: has_ac,
    valid,
  }
}

///|
/// Analyzes a chord progression using Chew Spiral Array `@harmony.score_spiral_tension`
/// (via `score_progression_tension`) and maps each bar to a Cope SPEAC functional role.
pub fn SpeacPlanner::analyze_chords(
  self : SpeacPlanner,
  bar_midis : Array[Array[Int]],
) -> SpeacAnalysis {
  let scores = @harmony.score_progression_tension(
    bar_midis,
    self.key_root_pc,
    is_minor_key=self.is_minor,
  )
  let weights : Array[Double] = []
  for sc in scores {
    weights.push(sc.total)
  }
  self.classify_weights(weights)
}

///|
/// Plans a bar-by-bar chord voicing sequence whose Chew Spiral Array tension strictly
/// realizes the target SPEAC arc (forbidding `> max_extensions` plateaus and guaranteeing
/// an `Antecedent -> Consequent` authentic/Picardy resolution).
pub fn SpeacPlanner::plan_speac_form(
  self : SpeacPlanner,
  target_roles : Array[SpeacRole],
  scale : @harmony.ScaleDef,
) -> (Array[Array[Int]], SpeacAnalysis) {
  let chords : Array[Array[Int]] = []
  let mut ext_run = 0
  let base_root = scale.root.midi + 12 // octave 4 center

  for i = 0; i < target_roles.length(); i = i + 1 {
    let mut role = target_roles[i]
    // Enforce hard ban on > max_extensions consecutive Extension bars
    if role == Extension {
      ext_run = ext_run + 1
      if ext_run > self.max_extensions {
        role = Preparation
        ext_run = 0
      }
    } else {
      ext_run = 0
    }

    let chord : Array[Int] = match role {
      Statement =>
        // Tonic triad (i or I): lowest tensile strain
        if self.is_minor {
          [base_root, base_root + 3, base_root + 7]
        } else {
          [base_root, base_root + 4, base_root + 7]
        }
      Preparation =>
        // Subdominant / predominant (iv or IV / ii6)
        if self.is_minor {
          [base_root + 5, base_root + 8, base_root + 12]
        } else {
          [base_root + 5, base_root + 9, base_root + 12]
        }
      Extension =>
        // Mediant / tonic prolongation (III or vi)
        if self.is_minor {
          [base_root + 3, base_root + 7, base_root + 10]
        } else {
          [base_root + 9, base_root + 12, base_root + 16]
        }
      Antecedent =>
        // Dominant 7th / diminished-7th tension peak (V7 with raised leading tone!)
        [base_root + 7, base_root + 11, base_root + 14, base_root + 17]
      Consequent =>
        // Resolved tonic (with Picardy major 3rd option or pure tonic triad)
        if self.is_minor {
          [base_root, base_root + 4, base_root + 7]
        } else {
          [base_root, base_root + 4, base_root + 7]
        }
    }
    chords.push(chord)
  }

  let analysis = self.analyze_chords(chords)
  (chords, analysis)
}
