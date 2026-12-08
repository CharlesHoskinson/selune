///|
/// Dual-Domain BachBit Musicality QA v2 Gate (`BB2-016`):
/// Combines Technical QA v1 safety checks with Mini-IDyOM, Bar SSM + Foote Novelty,
/// LZ76 + Adjacent-Phrase NCD, Chew Spiral Array Tension Arc, Counterpoint Hygiene,
/// Longuet-Higgins & Lee Syncopation, and EBU R128 LRA + Spectral Flux + Dynamic Arc.

///|
/// Declared musical style profile controlling genre-specific counterpoint and groove bounds.
#derive(Debug, Eq)
pub(all) enum MusicalityProfile {
  ClassicalContrapuntal
  ElectronicGroove
  AmbientEvolving
}

///|
/// Complete dual-domain Musicality QA v2 report (`BB2-016`).
/// `verdict` uses only the exact Selune 10-value evidence vocabulary (`"passed"` or `"failed"`).
#derive(Debug, Eq)
pub(all) struct MusicalityReport {
  verdict : String
  score : Double
  technical_qa : AudioQaReport
  idyom_lz : IdyomLzMetrics
  ssm_form : SsmFormMetrics
  tonal_groove : TonalGrooveMetrics
  acoustic_evo : AcousticEvoMetrics
  defects : Array[String]
  advisories : Array[String]
}

///|
/// Converts an `Array[Double]` to `FixedArray[Double]` for zero-overhead DSP kernels.
fn array_to_fixed(xs : Array[Double]) -> FixedArray[Double] {
  let n = xs.length()
  let out = FixedArray::make(n, 0.0)
  for i = 0; i < n; i = i + 1 {
    out[i] = xs[i]
  }
  out
}

///|
/// Scores a value `x` on a smooth Wundt sweet-spot plateau `[lo, hi]` with soft falloff margins.
fn band_score(x : Double, lo : Double, hi : Double, margin : Double) -> Double {
  if x >= lo && x <= hi {
    1.0
  } else if x < lo {
    let d = (lo - x) / margin
    if d >= 1.0 { 0.0 } else { 1.0 - d }
  } else {
    let d = (x - hi) / margin
    if d >= 1.0 { 0.0 } else { 1.0 - d }
  }
}

///|
/// Fast symbolic-only Musicality QA scorer (`< 5 ms` on 32-bar scores, MorpheuS fitness loop).
pub fn evaluate_symbolic_musicality(
  score : @score.ScoreV3,
  profile : MusicalityProfile,
) -> (Double, Array[String]) {
  let idyom = evaluate_idyom_and_lz(score)
  let ssm = evaluate_ssm_form(score)
  let tg = evaluate_tonal_and_groove(score)
  let defects : Array[String] = []
  let mut pts = 0.0

  // 1. Mini-IDyOM Wundt Information Dynamics (25 pts symbolic).
  if idyom.mean_ic_bits < 1.3 || idyom.ic_std_bits < 0.55 {
    defects.push("flat_information_contour")
  }
  if idyom.mean_ic_bits > 4.2 || idyom.mean_entropy_bits > 3.6 {
    defects.push("chaotic_surprisal")
  }
  let ic_s = band_score(idyom.mean_ic_bits, 1.3, 4.2, 1.0)
  let std_s = band_score(idyom.ic_std_bits, 0.55, 2.5, 0.4)
  pts = pts + 25.0 * (0.5 * ic_s + 0.5 * std_s)

  // 2. Bar SSM Anti-Loop & Foote Novelty Macro Form (25 pts symbolic).
  if ssm.bar_count >= 4 && ssm.max_lag_1_2_4 > 0.88 {
    defects.push("loop_trap_detected")
  }
  if ssm.bar_count >= 16 && ssm.foote_section_peaks < 2 {
    defects.push("missing_macro_form")
  }
  let lag_s = band_score(ssm.max_lag_1_2_4, 0.0, 0.88, 0.12)
  let peak_s = if ssm.bar_count < 16 || ssm.foote_section_peaks >= 2 {
    1.0
  } else if ssm.foote_section_peaks == 1 {
    0.5
  } else {
    0.0
  }
  pts = pts + 25.0 * (0.55 * lag_s + 0.45 * peak_s)

  // 3. LZ76 Complexity & Adjacent-Phrase NCD (20 pts symbolic).
  if idyom.lz76_norm < 0.28 {
    defects.push("monotonous_lz_complexity")
  } else if idyom.lz76_norm > 0.75 {
    defects.push("chaotic_lz_complexity")
  }
  if ssm.bar_count >= 8 {
    if idyom.mean_phrase_ncd < 0.20 {
      defects.push("repetitive_adjacent_phrases")
    } else if idyom.mean_phrase_ncd > 0.78 {
      defects.push("incoherent_phrase_discontinuity")
    }
  }
  let lz_s = band_score(idyom.lz76_norm, 0.28, 0.75, 0.20)
  let ncd_s = if ssm.bar_count >= 8 {
    band_score(idyom.mean_phrase_ncd, 0.20, 0.78, 0.20)
  } else {
    1.0
  }
  pts = pts + 20.0 * (0.5 * lz_s + 0.5 * ncd_s)

  // 4. Spiral Array Tension Arc & Counterpoint Hygiene (20 pts symbolic).
  if tg.tensile_strain_range < 0.30 || tg.mean_cloud_momentum < 0.15 {
    defects.push("flat_tension_arc")
  }
  match profile {
    ClassicalContrapuntal => {
      if tg.parallel_p5_p8_rate > 0.05 {
        defects.push("excessive_parallel_fifths")
      }
      if tg.contrary_motion_ratio < 0.35 {
        defects.push("low_contrary_motion")
      }
    }
    _ => ()
  }
  let t_s = band_score(tg.tensile_strain_range, 0.30, 3.0, 0.25)
  let m_s = band_score(tg.mean_cloud_momentum, 0.15, 2.5, 0.15)
  let cp_s = band_score(tg.parallel_p5_p8_rate, 0.0, 0.05, 0.15)
  pts = pts + 20.0 * (0.35 * t_s + 0.35 * m_s + 0.30 * cp_s)

  // 5. Groove Syncopation & Expressive Velocity (10 pts symbolic).
  if tg.velocity_std < 0.04 {
    defects.push("flat_midi_velocity")
  }
  match profile {
    ElectronicGroove =>
      if tg.syncopation_index < 0.12 {
        defects.push("robotic_zero_syncopation")
      }
    _ => ()
  }
  let vel_s = band_score(tg.velocity_std, 0.04, 0.45, 0.04)
  pts = pts + 10.0 * vel_s
  (pts, defects)
}

///|
/// Core dual-domain Musicality QA v2 evaluator over `ScoreV3` + 48 kHz stereo `FixedArray[Double]`.
fn evaluate_musicality_fixed(
  score : @score.ScoreV3,
  left : FixedArray[Double],
  right : FixedArray[Double],
  sample_rate : Double,
  profile : MusicalityProfile,
) -> MusicalityReport {
  let tech = evaluate_stereo_qa(left, right, sample_rate, SHOWCASE_CEILING_DBFS)
  let idyom = evaluate_idyom_and_lz(score)
  let ssm = evaluate_ssm_form(score)
  let tg = evaluate_tonal_and_groove(score)
  let evo = evaluate_acoustic_evolution(
    left,
    right,
    sample_rate,
    ssm.bar_count,
    tech.sample_peak,
    tech.rms_dbfs,
    tech.true_peak_dbtp,
  )
  let defects : Array[String] = []
  let advisories : Array[String] = []

  // Gate 0: Technical QA v1 safety floor.
  if tech.verdict != "passed" {
    defects.push("technical_qa_failed")
    for i = 0; i < tech.defects.length(); i = i + 1 {
      defects.push(tech.defects[i])
    }
  }

  // Gate 1: Mini-IDyOM Wundt Information Dynamics (20%).
  if idyom.mean_ic_bits < 1.3 || idyom.ic_std_bits < 0.55 {
    defects.push("flat_information_contour")
  }
  if idyom.mean_ic_bits > 4.2 || idyom.mean_entropy_bits > 3.6 {
    defects.push("chaotic_surprisal")
  }
  let p1 = 20.0 *
    (
      0.5 * band_score(idyom.mean_ic_bits, 1.3, 4.2, 1.0) +
      0.5 * band_score(idyom.ic_std_bits, 0.55, 2.5, 0.4)
    )

  // Gate 2: Bar SSM Anti-Loop & Foote Novelty (20%).
  if ssm.bar_count >= 4 && ssm.max_lag_1_2_4 > 0.88 {
    defects.push("loop_trap_detected")
  }
  if ssm.bar_count >= 16 && ssm.foote_section_peaks < 2 {
    defects.push("missing_macro_form")
  }
  let p2 = 20.0 *
    (
      0.55 * band_score(ssm.max_lag_1_2_4, 0.0, 0.88, 0.12) +
      0.45 *
      (if ssm.bar_count < 16 || ssm.foote_section_peaks >= 2 {
        1.0
      } else if ssm.foote_section_peaks == 1 {
        0.5
      } else {
        0.0
      })
    )

  // Gate 3: LZ76 Complexity & Adjacent-Phrase NCD (15%).
  if idyom.lz76_norm < 0.28 {
    defects.push("monotonous_lz_complexity")
  } else if idyom.lz76_norm > 0.75 {
    defects.push("chaotic_lz_complexity")
  }
  if ssm.bar_count >= 8 {
    if idyom.mean_phrase_ncd < 0.20 {
      defects.push("repetitive_adjacent_phrases")
    } else if idyom.mean_phrase_ncd > 0.78 {
      defects.push("incoherent_phrase_discontinuity")
    }
  }
  let p3 = 15.0 *
    (
      0.5 * band_score(idyom.lz76_norm, 0.28, 0.75, 0.20) +
      0.5 *
      (if ssm.bar_count >= 8 {
        band_score(idyom.mean_phrase_ncd, 0.20, 0.78, 0.20)
      } else {
        1.0
      })
    )

  // Gate 4: Chew Spiral Array Tension Arc & Counterpoint Hygiene (20%).
  if tg.tensile_strain_range < 0.30 || tg.mean_cloud_momentum < 0.15 {
    defects.push("flat_tension_arc")
  }
  if tg.cadential_release_ratio > 0.70 {
    match profile {
      ClassicalContrapuntal => advisories.push("high_cadential_tension_at_end")
      _ => advisories.push("open_ending_tension")
    }
  }
  match profile {
    ClassicalContrapuntal => {
      if tg.parallel_p5_p8_rate > 0.05 {
        defects.push("excessive_parallel_fifths")
      }
      if tg.contrary_motion_ratio < 0.35 {
        defects.push("low_contrary_motion")
      }
    }
    _ => {
      if tg.parallel_p5_p8_rate > 0.05 {
        advisories.push("parallel_fifths_present")
      }
    }
  }
  let p4 = 20.0 *
    (
      0.35 * band_score(tg.tensile_strain_range, 0.30, 3.0, 0.25) +
      0.30 * band_score(tg.mean_cloud_momentum, 0.15, 2.5, 0.15) +
      0.20 * band_score(tg.parallel_p5_p8_rate, 0.0, 0.05, 0.15) +
      0.15 * band_score(tg.contrary_motion_ratio, 0.35, 1.0, 0.25)
    )

  // Gate 5: Rhythmic Syncopation & Velocity Humanization (10%).
  if tg.velocity_std < 0.04 {
    defects.push("flat_midi_velocity")
  }
  match profile {
    ElectronicGroove =>
      if tg.syncopation_index < 0.12 {
        defects.push("robotic_zero_syncopation")
      } else if tg.syncopation_index > 0.65 {
        advisories.push("extreme_syncopation_meter_ambiguity")
      }
    ClassicalContrapuntal =>
      if tg.syncopation_index > 0.55 {
        advisories.push("high_syncopation_for_classical")
      }
    AmbientEvolving => ()
  }
  let p5 = 10.0 *
    (
      0.65 * band_score(tg.velocity_std, 0.04, 0.45, 0.04) +
      0.35 * band_score(tg.dur_ratio_std, 0.05, 1.5, 0.05)
    )

  // Gate 6: Acoustic Evolution — EBU R128 LRA, Timbral CoV, Crest, Negative Space, Outro Drop (15%).
  let min_lra = match profile {
    ClassicalContrapuntal => 3.0
    ElectronicGroove => 3.0
    AmbientEvolving => 3.5
  }
  if evo.lra_lu < min_lra {
    defects.push("flat_dynamic_lra")
  } else if ssm.bar_count >= 32 && evo.lra_lu < 7.0 {
    advisories.push("showcase_lra_below_7lu_target")
  }
  let min_cov = match profile {
    AmbientEvolving => 0.14
    _ => 0.10
  }
  if evo.centroid_bar_cov < min_cov {
    defects.push("static_timbral_centroid")
  }
  if evo.crest_factor_db < 8.0 || evo.crest_factor_db > 22.0 {
    defects.push("abnormal_crest_factor")
  }
  if evo.plr_lu < 7.0 {
    advisories.push("low_plr_headroom")
  }
  if evo.negative_space_ratio < 0.03 {
    defects.push("missing_negative_space")
  }
  if ssm.bar_count >= 16 && evo.outro_drop_db < 3.0 {
    defects.push("flat_outro_contrast")
  }
  let p6 = 15.0 *
    (
      0.30 * band_score(evo.lra_lu, min_lra, 18.0, 2.5) +
      0.25 * band_score(evo.centroid_bar_cov, min_cov, 0.85, 0.08) +
      0.20 * band_score(evo.crest_factor_db, 8.0, 22.0, 4.0) +
      0.15 * band_score(evo.negative_space_ratio, 0.03, 0.45, 0.03) +
      0.10 * band_score(evo.outro_drop_db, 3.0, 20.0, 3.0)
    )

  let raw_score = p1 + p2 + p3 + p4 + p5 + p6
  let final_score = if tech.verdict != "passed" {
    if raw_score > 49.0 { 49.0 } else { raw_score }
  } else {
    raw_score
  }
  let verdict = if defects.length() == 0 && final_score >= 70.0 {
    "passed"
  } else {
    "failed"
  }
  {
    verdict,
    score: final_score,
    technical_qa: tech,
    idyom_lz: idyom,
    ssm_form: ssm,
    tonal_groove: tg,
    acoustic_evo: evo,
    defects,
    advisories,
  }
}

///|
/// Canonical Musicality QA v2 entrypoint accepting `ScoreV3`, stereo `Array[Double]` PCM,
/// `sample_rate`, and `MusicalityProfile` (`BB2-016`).
pub fn evaluate_musicality_v2(
  score : @score.ScoreV3,
  left : Array[Double],
  right : Array[Double],
  sample_rate : Double,
  profile : MusicalityProfile,
) -> MusicalityReport {
  evaluate_musicality_fixed(
    score,
    array_to_fixed(left),
    array_to_fixed(right),
    sample_rate,
    profile,
  )
}

///|
/// Convenience Musicality QA v2 entrypoint accepting `FixedArray[Double]` buffers
/// and reading sample rate from `score.sample_rate` (`BB2-016`).
pub fn evaluate_musicality_qa(
  score : @score.ScoreV3,
  left : FixedArray[Double],
  right : FixedArray[Double],
  profile : MusicalityProfile,
) -> MusicalityReport {
  evaluate_musicality_fixed(score, left, right, score.sample_rate, profile)
}
