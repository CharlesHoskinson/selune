// BachBit Musicality v2 cross-layer formal state machine.
// Covers:
//   (1) inv_wundt_climax: macro-form energy climax > build > intro with mandatory negative-space breath before climax (BB2-007),
//   (2) inv_sub_dry_itdg: SubDry zero wet reverb send & strictly decreasing ITDG pre-delay FG > MG > BG > 0 (BB2-014),
//   (3) inv_counterpoint_clean: zero parallel perfect 5ths/octaves & bounded FuelMeter (BB2-006, BB2-015),
//   (4) inv_rubato_positivity: KTH rubato stretch factor x > -1/2 (stretch_pct > -50) yields strictly positive gapless durations (BB2-010).
// Out of scope: continuous IEEE-754 filter/FFT arithmetic (verified via dual-prelude moon prove & verify_qa).
module bachbit_v2 {
  pure val MAX_FUEL: int = 16
  pure val INTRO_E: int = 2
  pure val BUILD_E: int = 5
  pure val CLIMAX_E: int = 9

  // (1) Macro-form Wundt climax & negative-space breath
  // form_stage: 0=Intro, 1=Build, 2=Breath, 3=Climax, 4=Outro
  var form_stage: int
  var intro_energy: int
  var build_energy: int
  var climax_energy: int
  var breath_taken: bool

  // (2) 3D depth-plane spatialization (SubDry wet send & ITDG pre-delay in ms)
  var sub_wet_send: int
  var itdg_fg_ms: int
  var itdg_mg_ms: int
  var itdg_bg_ms: int
  var stage_updated: bool

  // (3) Species counterpoint hygiene & FuelMeter bound
  var parallel_p5_p8: int
  var fuel_used: int
  var voice_steps: int

  // (4) KTH phrase-arch rubato positivity (stretch_pct = round(100 * x), x > -1/2 <=> stretch_pct > -50)
  var stretch_pct: int
  var rubato_dur_ms: int
  var gap_ms: int
  var rubato_applied: bool

  action init = all {
    form_stage' = 0,
    intro_energy' = INTRO_E,
    build_energy' = 0,
    climax_energy' = 0,
    breath_taken' = false,
    sub_wet_send' = 0,
    itdg_fg_ms' = 25,
    itdg_mg_ms' = 12,
    itdg_bg_ms' = 4,
    stage_updated' = false,
    parallel_p5_p8' = 0,
    fuel_used' = 0,
    voice_steps' = 0,
    stretch_pct' = 0,
    rubato_dur_ms' = 100,
    gap_ms' = 0,
    rubato_applied' = false,
  }

  action enter_build = all {
    form_stage == 0,
    form_stage' = 1,
    intro_energy' = intro_energy,
    build_energy' = BUILD_E,
    climax_energy' = climax_energy,
    breath_taken' = breath_taken,
    sub_wet_send' = sub_wet_send,
    itdg_fg_ms' = itdg_fg_ms,
    itdg_mg_ms' = itdg_mg_ms,
    itdg_bg_ms' = itdg_bg_ms,
    stage_updated' = stage_updated,
    parallel_p5_p8' = parallel_p5_p8,
    fuel_used' = fuel_used,
    voice_steps' = voice_steps,
    stretch_pct' = stretch_pct,
    rubato_dur_ms' = rubato_dur_ms,
    gap_ms' = gap_ms,
    rubato_applied' = rubato_applied,
  }

  action enter_breath = all {
    form_stage == 1,
    form_stage' = 2,
    intro_energy' = intro_energy,
    build_energy' = build_energy,
    climax_energy' = climax_energy,
    breath_taken' = true,
    sub_wet_send' = sub_wet_send,
    itdg_fg_ms' = itdg_fg_ms,
    itdg_mg_ms' = itdg_mg_ms,
    itdg_bg_ms' = itdg_bg_ms,
    stage_updated' = stage_updated,
    parallel_p5_p8' = parallel_p5_p8,
    fuel_used' = fuel_used,
    voice_steps' = voice_steps,
    stretch_pct' = stretch_pct,
    rubato_dur_ms' = rubato_dur_ms,
    gap_ms' = gap_ms,
    rubato_applied' = rubato_applied,
  }

  action enter_climax = all {
    form_stage == 2,
    breath_taken,
    form_stage' = 3,
    intro_energy' = intro_energy,
    build_energy' = build_energy,
    climax_energy' = CLIMAX_E,
    breath_taken' = breath_taken,
    sub_wet_send' = sub_wet_send,
    itdg_fg_ms' = itdg_fg_ms,
    itdg_mg_ms' = itdg_mg_ms,
    itdg_bg_ms' = itdg_bg_ms,
    stage_updated' = stage_updated,
    parallel_p5_p8' = parallel_p5_p8,
    fuel_used' = fuel_used,
    voice_steps' = voice_steps,
    stretch_pct' = stretch_pct,
    rubato_dur_ms' = rubato_dur_ms,
    gap_ms' = gap_ms,
    rubato_applied' = rubato_applied,
  }

  action enter_outro = all {
    form_stage == 3,
    form_stage' = 4,
    intro_energy' = intro_energy,
    build_energy' = build_energy,
    climax_energy' = climax_energy,
    breath_taken' = breath_taken,
    sub_wet_send' = sub_wet_send,
    itdg_fg_ms' = itdg_fg_ms,
    itdg_mg_ms' = itdg_mg_ms,
    itdg_bg_ms' = itdg_bg_ms,
    stage_updated' = stage_updated,
    parallel_p5_p8' = parallel_p5_p8,
    fuel_used' = fuel_used,
    voice_steps' = voice_steps,
    stretch_pct' = stretch_pct,
    rubato_dur_ms' = rubato_dur_ms,
    gap_ms' = gap_ms,
    rubato_applied' = rubato_applied,
  }

  action update_depth_stage = all {
    form_stage' = form_stage,
    intro_energy' = intro_energy,
    build_energy' = build_energy,
    climax_energy' = climax_energy,
    breath_taken' = breath_taken,
    sub_wet_send' = 0,
    itdg_fg_ms' = 28,
    itdg_mg_ms' = 14,
    itdg_bg_ms' = 5,
    stage_updated' = true,
    parallel_p5_p8' = parallel_p5_p8,
    fuel_used' = fuel_used,
    voice_steps' = voice_steps,
    stretch_pct' = stretch_pct,
    rubato_dur_ms' = rubato_dur_ms,
    gap_ms' = gap_ms,
    rubato_applied' = rubato_applied,
  }

  action emit_clean_voice_step = all {
    fuel_used < MAX_FUEL,
    form_stage' = form_stage,
    intro_energy' = intro_energy,
    build_energy' = build_energy,
    climax_energy' = climax_energy,
    breath_taken' = breath_taken,
    sub_wet_send' = sub_wet_send,
    itdg_fg_ms' = itdg_fg_ms,
    itdg_mg_ms' = itdg_mg_ms,
    itdg_bg_ms' = itdg_bg_ms,
    stage_updated' = stage_updated,
    parallel_p5_p8' = 0,
    fuel_used' = fuel_used + 1,
    voice_steps' = voice_steps + 1,
    stretch_pct' = stretch_pct,
    rubato_dur_ms' = rubato_dur_ms,
    gap_ms' = gap_ms,
    rubato_applied' = rubato_applied,
  }

  action reject_parallel_fifth = all {
    fuel_used < MAX_FUEL,
    form_stage' = form_stage,
    intro_energy' = intro_energy,
    build_energy' = build_energy,
    climax_energy' = climax_energy,
    breath_taken' = breath_taken,
    sub_wet_send' = sub_wet_send,
    itdg_fg_ms' = itdg_fg_ms,
    itdg_mg_ms' = itdg_mg_ms,
    itdg_bg_ms' = itdg_bg_ms,
    stage_updated' = stage_updated,
    parallel_p5_p8' = 0,
    fuel_used' = fuel_used + 1,
    voice_steps' = voice_steps,
    stretch_pct' = stretch_pct,
    rubato_dur_ms' = rubato_dur_ms,
    gap_ms' = gap_ms,
    rubato_applied' = rubato_applied,
  }

  action apply_phrase_rubato = {
    nondet next_x = oneOf(Set(-40, -25, 0, 20, 40))
    all {
      next_x > -50,
      form_stage' = form_stage,
      intro_energy' = intro_energy,
      build_energy' = build_energy,
      climax_energy' = climax_energy,
      breath_taken' = breath_taken,
      sub_wet_send' = sub_wet_send,
      itdg_fg_ms' = itdg_fg_ms,
      itdg_mg_ms' = itdg_mg_ms,
      itdg_bg_ms' = itdg_bg_ms,
      stage_updated' = stage_updated,
      parallel_p5_p8' = parallel_p5_p8,
      fuel_used' = fuel_used,
      voice_steps' = voice_steps,
      stretch_pct' = next_x,
      rubato_dur_ms' = 100 + 2 * next_x,
      gap_ms' = 0,
      rubato_applied' = true,
    }
  }

  action step = any {
    enter_build,
    enter_breath,
    enter_climax,
    enter_outro,
    update_depth_stage,
    emit_clean_voice_step,
    reject_parallel_fifth,
    apply_phrase_rubato,
  }

  val inv_wundt_climax =
    (form_stage >= 1 implies build_energy > intro_energy) and
    (form_stage >= 3 implies (breath_taken and climax_energy > build_energy and build_energy > intro_energy))

  val inv_sub_dry_itdg =
    sub_wet_send == 0 and
    itdg_fg_ms > itdg_mg_ms and
    itdg_mg_ms > itdg_bg_ms and
    itdg_bg_ms > 0

  val inv_counterpoint_clean =
    parallel_p5_p8 == 0 and
    fuel_used >= 0 and
    fuel_used <= MAX_FUEL

  val inv_rubato_positivity =
    stretch_pct > -50 and
    rubato_dur_ms > 0 and
    gap_ms == 0

  val inv_all =
    inv_wundt_climax and
    inv_sub_dry_itdg and
    inv_counterpoint_clean and
    inv_rubato_positivity

  val wit_musical_arc =
    form_stage == 4 and
    breath_taken and
    stage_updated and
    voice_steps >= 1 and
    rubato_applied and
    inv_all

  run musicalArcTest =
    init
      .then(enter_build)
      .then(enter_breath)
      .then(enter_climax)
      .then(enter_outro)
      .then(update_depth_stage)
      .then(emit_clean_voice_step)
      .then(apply_phrase_rubato)
      .expect(wit_musical_arc)
}
