///|
test "DepthPlane defaults enforce ITDG ordering FG > MG > BG and SubDry zero hall send" {
  let (sub_pd, sub_lpf, sub_send, sub_w) = @score.depth_plane_defaults(
    @score.SubDry,
  )
  let (fg_pd, fg_lpf, fg_send, fg_w) = @score.depth_plane_defaults(
    @score.Foreground,
  )
  let (mg_pd, mg_lpf, mg_send, mg_w) = @score.depth_plane_defaults(
    @score.Midground,
  )
  let (bg_pd, bg_lpf, bg_send, bg_w) = @score.depth_plane_defaults(
    @score.Background,
  )
  // Exact spec defaults
  assert_eq((sub_pd, sub_lpf, sub_send, sub_w), (0.0, 20000.0, 0.0, 0.0))
  assert_eq((fg_pd, fg_lpf, fg_send, fg_w), (38.0, 18000.0, 0.10, 0.65))
  assert_eq((mg_pd, mg_lpf, mg_send, mg_w), (18.0, 8500.0, 0.28, 1.05))
  assert_eq((bg_pd, bg_lpf, bg_send, bg_w), (4.0, 4200.0, 0.65, 1.32))
  // Method alias matches free function
  assert_eq(@score.Foreground.defaults(), (fg_pd, fg_lpf, fg_send, fg_w))
  // Physical psychoacoustic ordering invariants
  assert_true(fg_pd > mg_pd && mg_pd > bg_pd && bg_pd > sub_pd)
  assert_true(fg_lpf > mg_lpf && mg_lpf > bg_lpf)
  assert_true(sub_send == 0.0 && sub_send < fg_send && fg_send < mg_send && mg_send < bg_send)
  assert_true(sub_w == 0.0 && fg_w < mg_w && mg_w < bg_w)
}

///|
test "TempoMap exact constant conversion and Linear/Smooth/Exp ritardando roundtrip + monotonicity" {
  // Constant 120 BPM => 0.5 sec/beat
  let const_map = @score.TempoMap::constant(120.0)
  assert_eq(const_map.bpm_at(0.0), 120.0)
  assert_eq(const_map.bpm_at(16.0), 120.0)
  assert_true((const_map.beat_to_sec(8.0) - 4.0).abs() < 1.0e-12)
  assert_true((const_map.sec_to_beat(4.0) - 8.0).abs() < 1.0e-9)

  // Multi-segment map with Step, Linear ritardando, Smooth accelerando, and Exp final ritardando
  let tm : @score.TempoMap = {
    default_bpm: 120.0,
    segments: [
      {
        start_beat: 4.0,
        end_beat: 8.0,
        start_bpm: 120.0,
        end_bpm: 80.0,
        kind: @score.Linear,
      },
      {
        start_beat: 8.0,
        end_beat: 12.0,
        start_bpm: 80.0,
        end_bpm: 140.0,
        kind: @score.Smooth,
      },
      {
        start_beat: 12.0,
        end_beat: 16.0,
        start_bpm: 140.0,
        end_bpm: 100.0,
        kind: @score.Step,
      },
      {
        start_beat: 16.0,
        end_beat: 24.0,
        start_bpm: 100.0,
        end_bpm: 60.0,
        kind: @score.Exp,
      },
    ],
  }

  // Spot check BPM curve shapes
  assert_true((tm.bpm_at(2.0) - 120.0).abs() < 1.0e-9)
  assert_true((tm.bpm_at(6.0) - 100.0).abs() < 1.0e-9)
  assert_true((tm.bpm_at(10.0) - 110.0).abs() < 1.0e-9) // Smoothstep(0.5) = 0.5
  assert_true((tm.bpm_at(14.0) - 140.0).abs() < 1.0e-9) // Step holds start_bpm inside
  assert_true((tm.bpm_at(20.0) - (100.0 * 60.0).sqrt()).abs() < 1.0e-9) // Exp midpoint = geometric mean
  assert_true((tm.bpm_at(30.0) - 60.0).abs() < 1.0e-9) // Holds terminal BPM after last segment

  // Analytical check on Linear segment [4, 8] from 120 -> 80:
  // Integral_4^8 60 / (120 - 10*(b-4)) db = 60 * 4 / (80 - 120) * ln(80/120) = 6 * ln(1.5)
  let seg_linear_sec = tm.beat_to_sec(8.0) - tm.beat_to_sec(4.0)
  let exact_linear_sec = 6.0 * @math.ln(1.5)
  assert_true((seg_linear_sec - exact_linear_sec).abs() < 1.0e-9)

  // Strict monotonicity and < 1e-6 beat roundtrip inverse across 0..32 beats
  let mut prev_sec = -1.0
  for step in 0..<=128 {
    let beat = step.to_double() * 0.25
    let sec = tm.beat_to_sec(beat)
    assert_true(@score.is_finite(sec))
    assert_true(sec > prev_sec)
    prev_sec = sec
    let recovered = tm.sec_to_beat(sec)
    assert_true((recovered - beat).abs() < 1.0e-6)
  }

  // Negative beat / zero edge cases
  assert_eq(tm.beat_to_sec(0.0), 0.0)
  assert_eq(tm.sec_to_beat(0.0), 0.0)
  let neg_sec = tm.beat_to_sec(-2.0)
  assert_true((neg_sec - -1.0).abs() < 1.0e-9)
  assert_true((tm.sec_to_beat(neg_sec) - -2.0).abs() < 1.0e-6)
}

///|
test "eval_auto_curve and make_auto_curve edge cases" {
  // Empty curve returns 0.0 safely
  let empty = @score.make_auto_curve("cutoff_hz", [])
  assert_eq(@score.eval_auto_curve(empty, 0.0), 0.0)
  assert_eq(@score.eval_auto_curve(empty, 10.0), 0.0)

  // Single-point curve clamps everywhere
  let single = @score.make_auto_curve("gain", [(2.0, 0.75)])
  assert_eq(@score.eval_auto_curve(single, -5.0), 0.75)
  assert_eq(@score.eval_auto_curve(single, 2.0), 0.75)
  assert_eq(@score.eval_auto_curve(single, 99.0), 0.75)

  // Mixed interpolation modes: Linear -> Exp -> Smoothstep -> Hold (Step)
  let mixed = @score.make_auto_curve_typed("lpf", [
    (0.0, 200.0, @score.Linear),
    (2.0, 1000.0, @score.Exp),
    (4.0, 5000.0, @score.Smoothstep),
    (6.0, 1000.0, @score.Hold),
    (8.0, 400.0, @score.Hold),
  ])
  // Out-of-range clamps safely
  assert_eq(@score.eval_auto_curve(mixed, -1.0), 200.0)
  assert_eq(@score.eval_auto_curve(mixed, 12.0), 400.0)
  // Non-finite pos returns safe finite fallback
  assert_eq(@score.eval_auto_curve(mixed, 0.0 / 0.0), 200.0)
  // Linear midpoint: (200 + 1000)/2 = 600
  assert_true((@score.eval_auto_curve(mixed, 1.0) - 600.0).abs() < 1.0e-9)
  // Exp midpoint (u=0.5 => u^2 = 0.25): 1000 + 4000*0.25 = 2000
  assert_true((@score.eval_auto_curve(mixed, 3.0) - 2000.0).abs() < 1.0e-9)
  // Smoothstep midpoint (u=0.5 => s=0.5): 5000 + (1000-5000)*0.5 = 3000
  assert_true((@score.eval_auto_curve(mixed, 5.0) - 3000.0).abs() < 1.0e-9)
  // Hold stays at 1000 until t=8.0
  assert_eq(@score.eval_auto_curve(mixed, 7.99), 1000.0)
  assert_eq(@score.eval_auto_curve(mixed, 8.0), 400.0)
}

///|
test "SectionArc and ExpressiveMeta lookup and validation" {
  let intro = @score.SectionArc::default(name="intro", start_bar=0, end_bar=16)
  let climax : @score.SectionArc = {
    name: "climax",
    start_bar: 48,
    end_bar: 64,
    target_lufs: -11.5,
    target_tension: 0.95,
    target_novelty: 0.42,
    width_start: 1.0,
    width_end: 1.35,
    pre_breath_beats: 1.0,
    is_climax: true,
  }
  assert_true((climax.width_at(48.0) - 1.0).abs() < 1.0e-9)
  assert_true((climax.width_at(56.0) - 1.175).abs() < 1.0e-9)
  assert_true((climax.width_at(64.0) - 1.35).abs() < 1.0e-9)

  let macro_lpf = @score.make_auto_curve(
    "cutoff_hz",
    [(0.0, 500.0), (16.0, 4000.0)],
    curve=@score.Smoothstep,
  )
  let meta : @score.ExpressiveMeta = {
    tempo_map: Some(@score.TempoMap::constant(112.0)),
    section_arcs: [intro, climax],
    track_planes: [(0, @score.SubDry), (1, @score.Foreground), (3, @score.Background)],
    track_macros: [(1, [macro_lpf])],
  }
  @score.validate_expressive_meta(meta)
  assert_eq(meta.plane_for_track(0), @score.SubDry)
  assert_eq(meta.plane_for_track(1), @score.Foreground)
  assert_eq(meta.plane_for_track(2), @score.Midground) // default fallback
  assert_eq(meta.plane_for_track(3), @score.Background)
  assert_eq(meta.macros_for_track(1).length(), 1)
  assert_eq(meta.macros_for_track(9).length(), 0)
  match meta.section_at_bar(52) {
    Some(s) => {
      assert_eq(s.name, "climax")
      assert_eq(s.is_climax, true)
    }
    None => panic()
  }
  assert_eq(meta.section_at_bar(24), None)

  // Negative control: reversed TempoSegment timestamps rejected
  let bad_meta : @score.ExpressiveMeta = {
    ..@score.ExpressiveMeta::empty(),
    tempo_map: Some({
      default_bpm: 120.0,
      segments: [
        {
          start_beat: 8.0,
          end_beat: 4.0,
          start_bpm: 120.0,
          end_bpm: 90.0,
          kind: @score.Linear,
        },
      ],
    }),
  }
  let res : Result[Unit, @score.ScoreValidationError] = Ok(
    @score.validate_expressive_meta(bad_meta),
  ) catch {
    e => Err(e)
  }
  assert_true(res is Err(@score.NonMonotonicAutomation(_)))
}
