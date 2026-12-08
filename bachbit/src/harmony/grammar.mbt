///|
#derive(Debug, Eq)
pub(all) enum HarmFunc {
  Tonic
  Predominant
  Dominant
  Tonicize
  Bridge
}

///|
#derive(Debug, Eq)
pub(all) enum CadenceKind {
  CadHalf
  CadAuth
  CadDeceptive
  CadPlagal
  CadNone
}

///|
#derive(Debug, Eq)
pub(all) enum HarmonicStyle {
  Baroque
  Classical
  Jazz
  RomanticFilm
  ModalAmbient
}

///|
#derive(Debug, Eq)
pub(all) struct MusicParam {
  dur : @time.Rat
  onset : @time.Rat
  total : @time.Rat
  key_pc : Int32
  mode : String
  tension : Double
  is_phrase_final : Bool
}

///|
#derive(Debug, Eq)
pub(all) enum PtggTerm {
  Nt(
    func~ : HarmFunc,
    degree~ : Int32,
    cadence~ : CadenceKind,
    param~ : MusicParam,
  )
  Let(id~ : Int32, binding~ : Array[PtggTerm], body~ : Array[PtggTerm])
  Var(id~ : Int32)
}

///|
#derive(Debug, Eq)
pub(all) struct HarmonicSpan {
  onset : @time.Rat
  dur : @time.Rat
  symbol : String
  chord : ChordSymbol
  root_pc : Int32
  quality : ChordQuality
  pitch_classes : Array[Int32]
  key_pc : Int32
  mode : String
  func : HarmFunc
  cadence : CadenceKind
  tension : Double
  let_group : Int32?
  is_secondary_dom : Bool
  is_tonnetz_bridge : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct HarmonyAudit {
  passed : Bool
  verdict : String
  has_cadential_asymmetry : Bool
  secondary_dom_count : Int32
  tonnetz_bridge_count : Int32
  distinct_chords : Int32
  tonal_connection_score : Double
  is_static_loop : Bool
  reasons : Array[String]
}

///|
fn rat_frac(n : Int32, d : Int32) -> @time.Rat {
  @time.Rat::of_int(n, d) catch {
    _ => @time.Rat::zero()
  }
}

///|
fn rat_half(r : @time.Rat) -> @time.Rat {
  r * rat_frac(1, 2)
}

///|
fn rat_quarter(r : @time.Rat) -> @time.Rat {
  r * rat_frac(1, 4)
}

///|
pub fn MusicParam::new(
  dur : @time.Rat,
  onset : @time.Rat,
  total : @time.Rat,
  key_pc : Int32,
  mode : String,
  tension : Double,
  is_phrase_final~ : Bool = false,
) -> MusicParam {
  {
    dur,
    onset,
    total,
    key_pc: mod_pos(key_pc, 12),
    mode,
    tension,
    is_phrase_final,
  }
}

///|
fn is_minor_mode(mode : String) -> Bool {
  let m = ascii_lower(mode)
  m == "minor" ||
  m == "aeolian" ||
  m == "dorian" ||
  m == "phrygian" ||
  m == "harmonic_minor" ||
  m == "melodic_minor" ||
  m == "locrian"
}

///|
fn mode_scale_offsets(mode : String) -> FixedArray[Int32] {
  match ascii_lower(mode) {
    "minor" | "aeolian" => [0, 2, 3, 5, 7, 8, 10]
    "dorian" => [0, 2, 3, 5, 7, 9, 10]
    "phrygian" => [0, 1, 3, 5, 7, 8, 10]
    "lydian" => [0, 2, 4, 6, 7, 9, 11]
    "mixolydian" => [0, 2, 4, 5, 7, 9, 10]
    "harmonic_minor" => [0, 2, 3, 5, 7, 8, 11]
    _ => [0, 2, 4, 5, 7, 9, 11]
  }
}

///|
fn pc_to_root_name(pc : Int32, prefer_flats : Bool) -> String {
  let p = mod_pos(pc, 12)
  if prefer_flats {
    match p {
      0 => "C"
      1 => "Db"
      2 => "D"
      3 => "Eb"
      4 => "E"
      5 => "F"
      6 => "Gb"
      7 => "G"
      8 => "Ab"
      9 => "A"
      10 => "Bb"
      _ => "B"
    }
  } else {
    match p {
      0 => "C"
      1 => "C#"
      2 => "D"
      3 => "D#"
      4 => "E"
      5 => "F"
      6 => "F#"
      7 => "G"
      8 => "G#"
      9 => "A"
      10 => "A#"
      _ => "B"
    }
  }
}

///|
fn prefer_flats_for_key(key_pc : Int32, minor : Bool) -> Bool {
  let k = mod_pos(key_pc, 12)
  if minor {
    k == 0 || k == 2 || k == 5 || k == 7 || k == 10 || k == 3 || k == 8
  } else {
    k == 5 || k == 10 || k == 3 || k == 8 || k == 1 || k == 6
  }
}

///|
fn diatonic_quality_for_degree(
  degree : Int32,
  minor : Bool,
  func : HarmFunc,
  tension : Double,
  style : HarmonicStyle,
) -> String {
  let d = mod_pos(degree, 7)
  let use_7th = match style {
    Jazz => true
    Baroque | Classical => func == Dominant || tension >= 0.45
    RomanticFilm | ModalAmbient => tension >= 0.35
  }
  let use_9th = match style {
    Jazz => tension >= 0.55
    RomanticFilm | ModalAmbient => tension >= 0.65
    Baroque | Classical => false
  }
  if func == Dominant || func == Tonicize {
    if use_9th {
      "9"
    } else if use_7th {
      "7"
    } else {
      ""
    }
  } else if minor {
    match d {
      0 => if use_9th { "m9" } else if use_7th { "m7" } else { "m" }
      1 => "m7b5"
      2 => if use_9th { "maj9" } else if use_7th { "maj7" } else { "" }
      3 => if use_9th { "m9" } else if use_7th { "m7" } else { "m" }
      4 => if use_7th { "7" } else { "" }
      5 => if use_9th { "maj9" } else if use_7th { "maj7" } else { "" }
      _ => if use_7th { "7" } else { "" }
    }
  } else {
    match d {
      0 => if use_9th { "maj9" } else if use_7th { "maj7" } else { "" }
      1 => if use_9th { "m9" } else if use_7th { "m7" } else { "m" }
      2 => if use_7th { "m7" } else { "m" }
      3 => if use_9th { "maj9" } else if use_7th { "maj7" } else { "" }
      4 => if use_9th { "9" } else if use_7th { "7" } else { "" }
      5 => if use_9th { "m9" } else if use_7th { "m7" } else { "m" }
      _ => "m7b5"
    }
  }
}

///|
fn sample_tension(
  curve : Array[Double],
  frac : Double,
  fallback : Double,
) -> Double {
  if curve.length() == 0 {
    return fallback
  }
  let f = if frac < 0.0 { 0.0 } else if frac > 1.0 { 1.0 } else { frac }
  let raw_idx = (f * (curve.length() - 1).to_double()).to_int()
  let idx = if raw_idx < 0 {
    0
  } else if raw_idx >= curve.length() {
    curve.length() - 1
  } else {
    raw_idx
  }
  curve[idx]
}

///|
fn fallback_chord_symbol(root_pc : Int32, is_minor : Bool) -> ChordSymbol {
  let name = pc_to_root_name(root_pc, true) + (if is_minor { "m" } else { "" })
  parse_chord_symbol(name) catch {
    _ =>
      {
        root: {
          step: 21,
          midi: 48 + mod_pos(root_pc, 12),
          fifths_k: 0,
          has_octave: true,
        },
        root_pc: mod_pos(root_pc, 12),
        quality: if is_minor {
          Minor
        } else {
          Major
        },
        quality_raw: if is_minor {
          "m"
        } else {
          ""
        },
        bass: None,
        bass_pc: None,
        tensions: [],
        intervals: if is_minor {
          [0, 3, 7]
        } else {
          [0, 4, 7]
        },
        pitch_classes: if is_minor {
          [
            mod_pos(root_pc, 12),
            mod_pos(root_pc + 3, 12),
            mod_pos(root_pc + 7, 12),
          ]
        } else {
          [
            mod_pos(root_pc, 12),
            mod_pos(root_pc + 4, 12),
            mod_pos(root_pc + 7, 12),
          ]
        },
      }
  }
}

///|
fn build_span_from_symbol(
  onset : @time.Rat,
  dur : @time.Rat,
  sym_str : String,
  key_pc : Int32,
  mode : String,
  func : HarmFunc,
  cadence : CadenceKind,
  tension : Double,
  let_group : Int32?,
  is_secondary_dom : Bool,
  is_tonnetz_bridge : Bool,
) -> HarmonicSpan {
  let chord = parse_chord_symbol(sym_str) catch {
    _ => fallback_chord_symbol(key_pc, is_minor_mode(mode))
  }
  {
    onset,
    dur,
    symbol: sym_str,
    chord,
    root_pc: chord.root_pc,
    quality: chord.quality,
    pitch_classes: chord.pitch_classes,
    key_pc: mod_pos(key_pc, 12),
    mode,
    func,
    cadence,
    tension,
    let_group,
    is_secondary_dom,
    is_tonnetz_bridge,
  }
}

///|
/// Builds an asymmetric multi-section Kulitta PTGG seed (A -> A' -> B -> A'' for >=16 bars,
/// or Antecedent -> Consequent for shorter forms) with Let-bound thematic memory.
pub fn make_period_seed(
  bars : Int32,
  key_pc : Int32,
  mode : String,
  use_tonnetz_bridge~ : Bool = true,
  use_lets~ : Bool = true,
) -> Array[PtggTerm] {
  let safe_bars = if bars < 4 { 4 } else { bars }
  let total = @time.Rat::from_int(safe_bars)
  let zero = @time.Rat::zero()
  let k = mod_pos(key_pc, 12)
  if safe_bars >= 16 {
    let sec_len = safe_bars / 4
    let rem_len = safe_bars - 3 * sec_len
    let d_sec = @time.Rat::from_int(sec_len)
    let d_rem = @time.Rat::from_int(rem_len)
    let d_half_sec = rat_half(d_sec)
    let d_q_sec = rat_quarter(d_sec)
    // Shared thematic Let binding (first half of A, A', A'')
    let theme_binding : Array[PtggTerm] = [
      Nt(
        func=Tonic,
        degree=0,
        cadence=CadNone,
        param=MusicParam::new(d_q_sec, zero, total, k, mode, 0.25),
      ),
      Nt(
        func=Predominant,
        degree=5,
        cadence=CadNone,
        param=MusicParam::new(d_q_sec, d_q_sec, total, k, mode, 0.40),
      ),
    ]
    // Antecedent tail -> Half Cadence (or Deceptive Cadence during rewrite)
    let ant_tail : Array[PtggTerm] = [
      Nt(
        func=Predominant,
        degree=3,
        cadence=CadNone,
        param=MusicParam::new(d_q_sec, d_half_sec, total, k, mode, 0.52),
      ),
      Nt(
        func=Dominant,
        degree=4,
        cadence=CadHalf,
        param=MusicParam::new(
          d_q_sec,
          d_half_sec + d_q_sec,
          total,
          k,
          mode,
          0.68,
          is_phrase_final=true,
        ),
      ),
    ]
    // Consequent tail -> Authentic Cadence
    let cons_tail : Array[PtggTerm] = [
      Nt(
        func=Predominant,
        degree=1,
        cadence=CadNone,
        param=MusicParam::new(d_q_sec, d_sec + d_half_sec, total, k, mode, 0.60),
      ),
      Nt(
        func=Dominant,
        degree=4,
        cadence=CadNone,
        param=MusicParam::new(
          rat_half(d_q_sec),
          d_sec + d_half_sec + d_q_sec,
          total,
          k,
          mode,
          0.74,
        ),
      ),
      Nt(
        func=Tonic,
        degree=0,
        cadence=CadAuth,
        param=MusicParam::new(
          rat_half(d_q_sec),
          d_sec + d_half_sec + d_q_sec + rat_half(d_q_sec),
          total,
          k,
          mode,
          0.22,
          is_phrase_final=true,
        ),
      ),
    ]
    // B-section: Neo-Riemannian Tonnetz Bridge or recursive tonicization leading to dominant retransition
    let b_func = if use_tonnetz_bridge { Bridge } else { Tonicize }
    let b_section : Array[PtggTerm] = [
      Nt(
        func=b_func,
        degree=2,
        cadence=CadNone,
        param=MusicParam::new(
          d_half_sec + d_q_sec,
          d_sec + d_sec,
          total,
          k,
          mode,
          0.82,
        ),
      ),
      Nt(
        func=Dominant,
        degree=4,
        cadence=CadHalf,
        param=MusicParam::new(
          d_q_sec,
          d_sec + d_sec + d_half_sec + d_q_sec,
          total,
          k,
          mode,
          0.88,
          is_phrase_final=true,
        ),
      ),
    ]
    // Final A'' climax consequent -> Authentic Cadence
    let final_tail_dur = d_rem - d_half_sec
    let d_f1 = rat_half(final_tail_dur)
    let d_f2 = rat_quarter(final_tail_dur)
    let d_f3 = final_tail_dur - d_f1 - d_f2
    let start_a3 = d_sec + d_sec + d_sec
    let final_tail : Array[PtggTerm] = [
      Nt(
        func=Tonicize,
        degree=4,
        cadence=CadNone,
        param=MusicParam::new(d_f1, start_a3 + d_half_sec, total, k, mode, 0.78),
      ),
      Nt(
        func=Dominant,
        degree=4,
        cadence=CadNone,
        param=MusicParam::new(
          d_f2,
          start_a3 + d_half_sec + d_f1,
          total,
          k,
          mode,
          0.85,
        ),
      ),
      Nt(
        func=Tonic,
        degree=0,
        cadence=CadAuth,
        param=MusicParam::new(
          d_f3,
          start_a3 + d_half_sec + d_f1 + d_f2,
          total,
          k,
          mode,
          0.18,
          is_phrase_final=true,
        ),
      ),
    ]
    let body : Array[PtggTerm] = []
    if use_lets {
      body.push(Var(id=1))
    } else {
      for t in theme_binding {
        body.push(t)
      }
    }
    for t in ant_tail {
      body.push(t)
    }
    if use_lets {
      body.push(Var(id=1))
    } else {
      for t in theme_binding {
        body.push(t)
      }
    }
    for t in cons_tail {
      body.push(t)
    }
    for t in b_section {
      body.push(t)
    }
    if use_lets {
      body.push(Var(id=1))
    } else {
      for t in theme_binding {
        body.push(t)
      }
    }
    for t in final_tail {
      body.push(t)
    }
    if use_lets {
      [Let(id=1, binding=theme_binding, body~)]
    } else {
      body
    }
  } else {
    // 4..15 bars: Antecedent (CadHalf) -> Consequent (CadAuth) with Let-bound opening
    let ant_bars = safe_bars / 2
    let cons_bars = safe_bars - ant_bars
    let d_ant = @time.Rat::from_int(ant_bars)
    let d_cons = @time.Rat::from_int(cons_bars)
    let d_head = rat_half(d_ant)
    let d_tail_ant = d_ant - d_head
    let d_tail_cons = d_cons - d_head
    let d_tc1 = rat_half(d_tail_cons)
    let d_tc2 = d_tail_cons - d_tc1
    let binding : Array[PtggTerm] = [
      Nt(
        func=Tonic,
        degree=0,
        cadence=CadNone,
        param=MusicParam::new(d_head, zero, total, k, mode, 0.28),
      ),
    ]
    let ant_tail = Nt(
      func=Dominant,
      degree=4,
      cadence=CadHalf,
      param=MusicParam::new(
        d_tail_ant,
        d_head,
        total,
        k,
        mode,
        0.66,
        is_phrase_final=true,
      ),
    )
    let cons_dom = Nt(
      func=if use_tonnetz_bridge { Bridge } else { Tonicize },
      degree=4,
      cadence=CadNone,
      param=MusicParam::new(d_tc1, d_ant + d_head, total, k, mode, 0.75),
    )
    let cons_res = Nt(
      func=Tonic,
      degree=0,
      cadence=CadAuth,
      param=MusicParam::new(
        d_tc2,
        d_ant + d_head + d_tc1,
        total,
        k,
        mode,
        0.20,
        is_phrase_final=true,
      ),
    )
    if use_lets {
      [
        Let(id=1, binding~, body=[
          Var(id=1),
          ant_tail,
          Var(id=1),
          cons_dom,
          cons_res,
        ]),
      ]
    } else {
      [binding[0], ant_tail, binding[0], cons_dom, cons_res]
    }
  }
}

///|
fn rewrite_single_nt(
  func : HarmFunc,
  degree : Int32,
  cadence : CadenceKind,
  param : MusicParam,
  min_dur : @time.Rat,
  step_seed : UInt64,
  step_idx : Int64,
) -> Array[PtggTerm] {
  let half_d = rat_half(param.dur)
  if half_d < min_dur {
    return [Nt(func~, degree~, cadence~, param~)]
  }
  let r = hash_rational(step_seed, step_idx, 17L)
  let p1 = { ..param, dur: half_d, is_phrase_final: false, }
  let p2 = { ..param, dur: half_d, onset: param.onset + half_d, }
  match func {
    Tonic =>
      if cadence == CadAuth {
        // Protect final authentic resolution while optionally adding a pre-cadential dominant pickup
        if param.dur >= @time.Rat::from_int(2) {
          [
            Nt(func=Dominant, degree=4, cadence=CadNone, param={
              ..p1,
              tension: 0.72,
            }),
            Nt(func=Tonic, degree=0, cadence=CadAuth, param=p2),
          ]
        } else {
          [Nt(func~, degree~, cadence~, param~)]
        }
      } else if r < 0.45 {
        // Tonic prolongation: T -> T PD
        let pd_deg = if is_minor_mode(param.mode) { 5 } else { 3 }
        [
          Nt(func=Tonic, degree=0, cadence=CadNone, param=p1),
          Nt(func=Predominant, degree=pd_deg, cadence=CadNone, param={
            ..p2,
            tension: param.tension + 0.12,
          }),
        ]
      } else if r < 0.80 {
        // Recursive tonicization of vi or iv: T -> T Tonicize(vi/iv)
        let target_deg = if is_minor_mode(param.mode) { 3 } else { 5 }
        [
          Nt(func=Tonic, degree=0, cadence=CadNone, param=p1),
          Nt(func=Tonicize, degree=target_deg, cadence=CadNone, param={
            ..p2,
            tension: param.tension + 0.18,
          }),
        ]
      } else {
        // Circle-of-fifths dip: T -> I -> vi
        [
          Nt(func=Tonic, degree=0, cadence=CadNone, param=p1),
          Nt(func=Tonic, degree=5, cadence=CadNone, param=p2),
        ]
      }
    Predominant =>
      if r < 0.55 {
        // PD preparation via secondary dominant V/PD -> PD
        [
          Nt(func=Tonicize, degree~, cadence=CadNone, param={
            ..p1,
            tension: param.tension + 0.16,
          }),
          Nt(func=Predominant, degree~, cadence~, param=p2),
        ]
      } else {
        // Two-chord predominant chain: IV -> ii
        let next_pd = if degree == 3 { 1 } else { 3 }
        [
          Nt(func=Predominant, degree~, cadence=CadNone, param=p1),
          Nt(func=Predominant, degree=next_pd, cadence~, param=p2),
        ]
      }
    Dominant =>
      if cadence == CadHalf {
        // Antecedent cadential motion: PD/V/V -> V (CadHalf) or V -> vi (CadDeceptive)
        if r < 0.32 {
          [
            Nt(func=Dominant, degree=4, cadence=CadNone, param={
              ..p1,
              tension: 0.78,
            }),
            Nt(func=Tonic, degree=5, cadence=CadDeceptive, param={
              ..p2,
              tension: 0.52,
            }),
          ]
        } else {
          [
            Nt(func=Tonicize, degree=4, cadence=CadNone, param={
              ..p1,
              tension: 0.76,
            }),
            Nt(func=Dominant, degree=4, cadence=CadHalf, param=p2),
          ]
        }
      } else if r < 0.65 {
        // ii -> V preparation (classic jazz/baroque descending fifths)
        [
          Nt(func=Predominant, degree=1, cadence=CadNone, param={
            ..p1,
            tension: param.tension - 0.08,
          }),
          Nt(func=Dominant, degree=4, cadence~, param=p2),
        ]
      } else {
        // Secondary dominant V/V -> V
        [
          Nt(func=Tonicize, degree=4, cadence=CadNone, param={
            ..p1,
            tension: param.tension + 0.10,
          }),
          Nt(func=Dominant, degree=4, cadence~, param=p2),
        ]
      }
    Tonicize =>
      // Local tonicization: secondary V/degree -> target degree
      [
        Nt(func=Tonicize, degree~, cadence=CadNone, param={
          ..p1,
          tension: param.tension + 0.10,
        }),
        Nt(func=Predominant, degree~, cadence~, param=p2),
      ]
    Bridge =>
      // Subdivide B-section Tonnetz excursion into multi-step Neo-Riemannian chain
      [
        Nt(func=Bridge, degree=0, cadence=CadNone, param=p1),
        Nt(func=Bridge, degree=1, cadence~, param=p2),
      ]
  }
}

///|
fn rewrite_terms_pass(
  terms : Array[PtggTerm],
  min_dur : @time.Rat,
  seed : UInt64,
  pass_no : Int32,
) -> Array[PtggTerm] {
  let out : Array[PtggTerm] = []
  let mut idx : Int64 = pass_no.to_int64() * 1009L
  for term in terms {
    idx = idx + 1L
    match term {
      Nt(func~, degree~, cadence~, param~) => {
        let rewritten = rewrite_single_nt(
          func, degree, cadence, param, min_dur, seed, idx,
        )
        for child in rewritten {
          out.push(child)
        }
      }
      Let(id~, binding~, body~) => {
        // Kulitta core insight: rewrite binding BEFORE Var substitution so shared motifs evolve coherently!
        let new_binding = rewrite_terms_pass(
          binding,
          min_dur,
          seed ^ (id.to_uint64() * 0x9e3779b9UL),
          pass_no,
        )
        let new_body = rewrite_terms_pass(body, min_dur, seed, pass_no + 7)
        out.push(Let(id~, binding=new_binding, body=new_body))
      }
      Var(id~) => out.push(Var(id~))
    }
  }
  out
}

///|
priv struct FlattenedNt {
  func : HarmFunc
  degree : Int32
  cadence : CadenceKind
  param : MusicParam
  let_group : Int32?
}

///|
fn lookup_env(
  env : Array[(Int32, Array[FlattenedNt])],
  id : Int32,
) -> Array[FlattenedNt]? {
  for i = env.length() - 1; i >= 0; i = i - 1 {
    if env[i].0 == id {
      return Some(env[i].1)
    }
  }
  None
}

///|
fn flatten_ptgg(
  terms : Array[PtggTerm],
  env : Array[(Int32, Array[FlattenedNt])],
  cur_let : Int32?,
) -> Array[FlattenedNt] {
  let out : Array[FlattenedNt] = []
  for term in terms {
    match term {
      Nt(func~, degree~, cadence~, param~) =>
        out.push({ func, degree, cadence, param, let_group: cur_let, })
      Let(id~, binding~, body~) => {
        let expanded_binding = flatten_ptgg(binding, env, Some(id))
        let next_env : Array[(Int32, Array[FlattenedNt])] = []
        for entry in env {
          next_env.push(entry)
        }
        next_env.push((id, expanded_binding))
        let expanded_body = flatten_ptgg(body, next_env, cur_let)
        for item in expanded_body {
          out.push(item)
        }
      }
      Var(id~) =>
        match lookup_env(env, id) {
          Some(bound) =>
            for item in bound {
              out.push({ ..item, let_group: Some(id), })
            }
          None => ()
        }
    }
  }
  out
}

///|
/// Expands a Kulitta PTGG term tree into a contiguous, exact-rational HarmonicSpan timeline
/// using Rohrmeier functional syntax, Let/Var thematic memory, recursive tonicization,
/// and Neo-Riemannian Tonnetz B-section bridges.
pub fn expand_ptgg(
  terms : Array[PtggTerm],
  depth : Int32,
  seed : UInt64,
  style~ : HarmonicStyle = Baroque,
  tension_curve~ : Array[Double] = [],
) -> Array[HarmonicSpan] {
  let min_dur = rat_frac(1, 2)
  let mut current = terms
  let safe_depth = if depth < 0 { 0 } else if depth > 4 { 4 } else { depth }
  for d = 0; d < safe_depth; d = d + 1 {
    current = rewrite_terms_pass(current, min_dur, seed, d)
  }
  let flat = flatten_ptgg(current, [], None)
  let spans : Array[HarmonicSpan] = []
  let mut cursor = @time.Rat::zero()
  let mut total_dur = @time.Rat::zero()
  for item in flat {
    total_dur = total_dur + item.param.dur
  }
  let total_dbl = if total_dur.to_double() > 0.0 {
    total_dur.to_double()
  } else {
    1.0
  }
  // Track Tonnetz walk state across Bridge spans
  let mut bridge_step : Int32 = 0
  let mut bridge_triad : Triad? = None
  for idx = 0; idx < flat.length(); idx = idx + 1 {
    let item = flat[idx]
    let frac = cursor.to_double() / total_dbl
    let tension = sample_tension(tension_curve, frac, item.param.tension)
    let minor = is_minor_mode(item.param.mode)
    let flats = prefer_flats_for_key(item.param.key_pc, minor)
    let scale_offs = mode_scale_offsets(item.param.mode)
    let deg_idx = mod_pos(item.degree, 7)
    let (sym_str, is_sec_dom, is_bridge) = match item.func {
      Tonicize => {
        // Applied secondary dominant V7 / target_degree (root is P5 above target)
        let target_pc = mod_pos(item.param.key_pc + scale_offs[deg_idx], 12)
        let sec_dom_pc = mod_pos(target_pc + 7, 12)
        let qual = if tension >= 0.72 && style == Jazz { "9" } else { "7" }
        (pc_to_root_name(sec_dom_pc, flats) + qual, true, false)
      }
      Bridge => {
        // Non-looping Neo-Riemannian Tonnetz chromatic mediant excursion (P, L, R, H, S)
        let start_t = match bridge_triad {
          Some(prev_t) => prev_t
          None => Triad::new(item.param.key_pc, minor)
        }
        let op : NroOp = match mod_pos(bridge_step, 4) {
          0 => L // chromatic/leading-tone mediant
          1 => P // parallel flip -> chromatic mediant (LP / PL!)
          2 => R // relative shift
          _ => H // hexatonic pole / dramatic color lift
        }
        let nxt_t = apply_nro(start_t, op)
        bridge_triad = Some(nxt_t)
        bridge_step = bridge_step + 1
        let qual = if nxt_t.is_minor {
          if tension >= 0.55 {
            "m7"
          } else {
            "m"
          }
        } else if tension >= 0.55 {
          "maj7"
        } else {
          ""
        }
        (pc_to_root_name(nxt_t.root, true) + qual, false, true)
      }
      _ => {
        bridge_triad = None
        let root_pc = mod_pos(item.param.key_pc + scale_offs[deg_idx], 12)
        let qual = diatonic_quality_for_degree(
          deg_idx,
          minor,
          item.func,
          tension,
          style,
        )
        (pc_to_root_name(root_pc, flats) + qual, false, false)
      }
    }
    let span = build_span_from_symbol(
      cursor,
      item.param.dur,
      sym_str,
      item.param.key_pc,
      item.param.mode,
      item.func,
      item.cadence,
      tension,
      item.let_group,
      is_sec_dom,
      is_bridge,
    )
    spans.push(span)
    cursor = cursor + item.param.dur
  }
  spans
}

///|
/// High-level Kulitta + Rohrmeier harmonic tree generator returning a shared HarmonicSpan spine.
pub fn generate_harmonic_tree(
  bars : Int32,
  key_pc : Int32,
  mode : String,
  style~ : HarmonicStyle = Baroque,
  tension_curve~ : Array[Double] = [],
  use_tonnetz_bridge~ : Bool = true,
  use_lets~ : Bool = true,
  seed~ : UInt64 = 42UL,
) -> Array[HarmonicSpan] {
  let seed_terms = make_period_seed(
    bars,
    key_pc,
    mode,
    use_tonnetz_bridge~,
    use_lets~,
  )
  let depth = if bars >= 16 { 2 } else { 1 }
  expand_ptgg(seed_terms, depth, seed, style~, tension_curve~)
}

///|
/// Tension-scaled jazz & modern reharmonization pass:
/// tritone substitution (bII7#11), backdoor dominant (bVII9), modal mixture (iv7 / bVImaj7),
/// Picardy third on Baroque minor closes, and upper-structure extensions.
pub fn reharmonize_spans(
  spans : Array[HarmonicSpan],
  style : HarmonicStyle,
  seed : UInt64,
) -> Array[HarmonicSpan] {
  let out : Array[HarmonicSpan] = []
  let n = spans.length()
  for i = 0; i < n; i = i + 1 {
    let sp = spans[i]
    let r = hash_rational(seed ^ 0x517cc1b727220a95UL, i.to_int64() + 1L, 19L)
    let minor = is_minor_mode(sp.mode)
    let flats = prefer_flats_for_key(sp.key_pc, minor)
    // Preserve Let-group consistency for repeating opening motifs so thematic identity stays clear
    if sp.let_group is Some(_) && sp.tension < 0.72 {
      out.push(sp)
      continue
    }
    let mut new_sym = sp.symbol
    let mut new_sec = sp.is_secondary_dom
    // 1. Tritone substitution on high-tension Dominant (V7 -> bII7#11) in Jazz/RomanticFilm
    if sp.func == Dominant &&
      sp.cadence != CadHalf &&
      (style == Jazz || style == RomanticFilm) &&
      sp.tension >= 0.55 &&
      r < 0.48 {
      let sub_root = mod_pos(sp.root_pc + 6, 12)
      new_sym = pc_to_root_name(sub_root, true) + "7#11"
      new_sec = true
    } else if sp.func == Dominant &&
      style == Jazz &&
      sp.tension >= 0.70 &&
      r >= 0.48 &&
      r < 0.72 {
      // 2. Backdoor dominant (bVII9 -> I)
      let b7_root = mod_pos(sp.key_pc + 10, 12)
      new_sym = pc_to_root_name(b7_root, true) + "9"
      new_sec = true
    } else if sp.func == Predominant &&
      !minor &&
      (style == Jazz || style == RomanticFilm || style == ModalAmbient) &&
      sp.tension >= 0.48 &&
      r < 0.42 {
      // 3. Modal interchange (borrowed iv7 or bVImaj7 in major)
      if r < 0.22 {
        let iv_root = mod_pos(sp.key_pc + 5, 12)
        new_sym = pc_to_root_name(iv_root, true) + "m7"
      } else {
        let b6_root = mod_pos(sp.key_pc + 8, 12)
        new_sym = pc_to_root_name(b6_root, true) + "maj7"
      }
    } else if sp.func == Dominant && style == Jazz && sp.tension >= 0.78 {
      // 4. Altered upper-structure dominant
      new_sym = pc_to_root_name(sp.root_pc, flats) + "7alt"
    } else if i == n - 1 && sp.cadence == CadAuth && minor && style == Baroque {
      // 5. Baroque Picardy third resolution (minor tonic -> radiant major I)
      new_sym = pc_to_root_name(sp.key_pc, flats)
    }
    if new_sym == sp.symbol {
      out.push(sp)
    } else {
      out.push(
        build_span_from_symbol(
          sp.onset,
          sp.dur,
          new_sym,
          sp.key_pc,
          sp.mode,
          sp.func,
          sp.cadence,
          sp.tension,
          sp.let_group,
          new_sec,
          sp.is_tonnetz_bridge,
        ),
      )
    }
  }
  out
}

///|
/// Audits a HarmonicSpan progression for cadential asymmetry, tonal connection
/// (Xu, Hall & Rohrmeier 2026), secondary dominants / Tonnetz excursions, and static 4-chord loops.
pub fn audit_harmonic_progression(spans : Array[HarmonicSpan]) -> HarmonyAudit {
  let reasons : Array[String] = []
  let n = spans.length()
  if n == 0 {
    return {
      passed: false,
      verdict: "failed",
      has_cadential_asymmetry: false,
      secondary_dom_count: 0,
      tonnetz_bridge_count: 0,
      distinct_chords: 0,
      tonal_connection_score: 0.0,
      is_static_loop: true,
      reasons: ["empty progression"],
    }
  }
  let mut has_open_cad = false
  let mut has_auth_cad = false
  let mut sec_doms : Int32 = 0
  let mut bridges : Int32 = 0
  let seen_syms : Array[String] = []
  let mut fifth_links : Int32 = 0
  let mut third_links : Int32 = 0
  for i = 0; i < n; i = i + 1 {
    let sp = spans[i]
    if sp.cadence == CadHalf || sp.cadence == CadDeceptive {
      has_open_cad = true
    }
    if sp.cadence == CadAuth {
      has_auth_cad = true
    }
    if sp.is_secondary_dom || sp.func == Tonicize {
      sec_doms = sec_doms + 1
    }
    if sp.is_tonnetz_bridge || sp.func == Bridge {
      bridges = bridges + 1
    }
    if !seen_syms.contains(sp.symbol) {
      seen_syms.push(sp.symbol)
    }
    if i > 0 {
      let step = mod_pos(sp.root_pc - spans[i - 1].root_pc, 12)
      if step == 5 || step == 7 {
        fifth_links = fifth_links + 1
      } else if step == 3 || step == 4 || step == 8 || step == 9 {
        third_links = third_links + 1
      }
    }
  }
  let has_cadential_asymmetry = has_open_cad && has_auth_cad
  // Detect verbatim 4-chord periodic loop
  let is_static_loop = if n >= 8 && n % 4 == 0 {
    let mut all_match = true
    for i = 4; i < n; i = i + 1 {
      if spans[i].symbol != spans[i % 4].symbol {
        all_match = false
        break
      }
    }
    all_match && !has_cadential_asymmetry && sec_doms == 0 && bridges == 0
  } else {
    seen_syms.length() <= 4 &&
    !has_cadential_asymmetry &&
    sec_doms == 0 &&
    bridges == 0
  }
  // Tonal Connection score: combines structured fifth/third Tonnetz traversal + tonicization + variety
  let transitions = if n > 1 { (n - 1).to_double() } else { 1.0 }
  let path_ratio = (fifth_links.to_double() + 0.85 * third_links.to_double()) /
    transitions
  let explore_bonus = 0.25 * sec_doms.to_double() +
    0.30 * bridges.to_double() +
    0.08 * seen_syms.length().to_double()
  let loop_penalty = if is_static_loop { 0.65 } else { 0.0 }
  let raw_conn = path_ratio + explore_bonus - loop_penalty
  let tonal_connection_score = if raw_conn < 0.0 { 0.0 } else { raw_conn }
  if !has_cadential_asymmetry {
    reasons.push("missing antecedent-consequent cadential asymmetry")
  }
  if is_static_loop {
    reasons.push("static repeating 4-chord loop detected")
  }
  if sec_doms == 0 && bridges == 0 {
    reasons.push("zero secondary dominants and zero Tonnetz bridges")
  }
  let passed = has_cadential_asymmetry &&
    !is_static_loop &&
    (sec_doms > 0 || bridges > 0)
  {
    passed,
    verdict: if passed {
      "passed"
    } else {
      "failed"
    },
    has_cadential_asymmetry,
    secondary_dom_count: sec_doms,
    tonnetz_bridge_count: bridges,
    distinct_chords: seen_syms.length(),
    tonal_connection_score,
    is_static_loop,
    reasons,
  }
}
