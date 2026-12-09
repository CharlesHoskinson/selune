///|
/// Comprehensive positive & negative control tests for `hoskinson/jenevelle/v4_browser`
/// covering `SWB4-027`..`SWB4-039`, `RouteTable`, `Hydrator`, and N03 `RuntimeEvent`
/// state transitions across `js`, `native`, and `wasm-gc`.

///|
fn mk_key(key : String, shift~ : Bool = false) -> @web.KeyPayload {
  {
    key,
    code: key,
    ctrl: false,
    alt: false,
    shift,
    meta: false,
    repeat: false,
    composing: false,
  }
}

///|
test "SWB4-033 Astral Midnight and Celestial Vellum exact tokens pass WCAG AA contrast and reject raw-hex mutants" {
  let midnight = theme_palette(AstralMidnight)
  assert_eq(midnight.surface, "#070B16")
  assert_eq(midnight.surface_container_lowest, "#050811")
  assert_eq(midnight.surface_container_highest, "#1D2D4F")
  assert_eq(midnight.on_surface, "#F0F5FC")
  assert_eq(midnight.on_surface_variant, "#B8C8DF")
  assert_eq(midnight.primary, "#38E8C6")
  assert_eq(midnight.secondary, "#38BDF8")
  assert_eq(midnight.tertiary, "#B79CFF")
  assert_eq(midnight.warning, "#FBBF24")
  assert_eq(midnight.error, "#FF758F")

  let vellum = theme_palette(CelestialVellum)
  assert_eq(vellum.surface, "#F7F9FC")
  assert_eq(vellum.surface_container_lowest, "#FFFFFF")
  assert_eq(vellum.surface_container_highest, "#D4E0EE")
  assert_eq(vellum.on_surface, "#0B1324")
  assert_eq(vellum.on_surface_variant, "#2E4260")
  assert_eq(vellum.primary, "#08665E")
  assert_eq(vellum.secondary, "#035E91")
  assert_eq(vellum.tertiary, "#6324C9")
  assert_eq(vellum.warning, "#8A3B0B")
  assert_eq(vellum.error, "#AD1237")

  for check in audit_palette_contrast(midnight) {
    assert_true(check.ok)
  }
  for check in audit_palette_contrast(vellum) {
    assert_true(check.ok)
  }

  // Positive control: component CSS binds exclusively to --selune-sys-* / --selune-comp-*
  assert_eq(validate_no_raw_hex_in_component_css(emit_component_css()), Ok(()))

  // Negative control: raw hex in component CSS is rejected
  assert_true(
    validate_no_raw_hex_in_component_css(".btn { color: #ff00aa; }") is Err(_),
  )

  // Negative control: low-contrast mutant fails WCAG 4.5:1 check
  let low_ratio = contrast_ratio_hex("#2A3E63", "#101A30").unwrap_or(0.0)
  assert_true(low_ratio < 4.5)
}

///|
test "SWB4-039 canonical 10-value evidence badges enforce distinct shapes, Trust-Hue Separation, and reject upgrades" {
  let verdicts = all_evidence_verdicts()
  assert_eq(verdicts.length(), 10)
  let seen_shapes : Map[String, Bool] = Map([])
  for v in verdicts {
    let shape = v.shape_name()
    // Every verdict has a unique shape name
    assert_true(seen_shapes.get(shape) is None)
    seen_shapes[shape] = true
    assert_eq(EvidenceVerdict::parse(v.label()), Some(v))
    assert_eq(validate_verdict_rendering(v.label(), v.label(), v.tone_class()), Ok(()))
    // Trust-hue separation: inconclusive & failure never get passed/proved classes
    if v.is_inconclusive() || v.is_failure() {
      assert_true(v.tone_class() != "jv-badge jv-badge-proved")
      assert_true(v.tone_class() != "jv-badge jv-badge-passed")
    }
    let badge_vnode : @web.VNode[Unit] = render_evidence_badge(v)
    let badge_html = @web.render_vnode_to_html(badge_vnode)
    assert_true(badge_html is Ok(_))
  }

  // Negative control: mutant mapping timeout -> passed is detected and rejected
  assert_true(
    validate_verdict_rendering("timeout", "passed", "jv-badge jv-badge-passed")
    is Err(_),
  )
  // Negative control: mutant styling unknown with proved hue is rejected
  assert_true(
    validate_verdict_rendering("unknown", "unknown", "jv-badge jv-badge-proved")
    is Err(_),
  )
}

///|
test "SWB4-029 SWB4-037 HTML-first SSR shell renders cleanly without JS and enforces strict CSP" {
  let model = default_pinned_scene_model(surface=Experience, theme=AstralMidnight)
  let doc = match render_ssr_document(model) {
    Ok(s) => s
    Err(_) => abort("SSR failed")
  }
  // Positive controls
  assert_eq(
    validate_semantic_first_response(doc, pinned_scene_revision_sha256),
    Ok(()),
  )
  assert_eq(
    validate_csp_clean(doc, "export function boot() { return document.getElementById('x'); }"),
    Ok(()),
  )

  // Negative control SWB4-029: client-only shell missing heading and digest fails
  let client_only = "<!DOCTYPE html><html><body><div id=\"root\"></div></body></html>"
  assert_true(
    validate_semantic_first_response(client_only, pinned_scene_revision_sha256)
    is Err(_),
  )

  // Negative control SWB4-037: injected inline script, eval, or innerHTML is rejected
  assert_true(
    validate_csp_clean("<html><body><script>alert(1)</script></body></html>", "")
    is Err(_),
  )
  assert_true(
    validate_csp_clean(doc, "const x = eval('1+1');") is Err(_),
  )
  assert_true(
    validate_csp_clean(doc, "el.innerHTML = '<b>bad</b>';") is Err(_),
  )
  assert_true(
    validate_csp_clean(doc, "const f = new Function('return 1');") is Err(_),
  )
}

///|
test "SWB4-036 all four Impeccable surface modes render declared primary actions and reject competing CTA chrome" {
  let modes : Array[SurfaceMode] = [Experience, Operate, Read, Persuade]
  for mode in modes {
    let m = default_pinned_scene_model(surface=mode, theme=CelestialVellum)
    let doc = match render_ssr_document(m) {
      Ok(s) => s
      Err(_) => abort("SSR failed for " + mode.label())
    }
    assert_eq(validate_surface_primary_action(mode, doc), Ok(()))
  }

  // Negative control: Persuade showcase with competing primary CTAs is rejected
  let competing = "<a class=\"jv-btn jv-btn-primary\">Open Scene</a><a class=\"jv-btn jv-btn-primary\">Start Free Trial</a>"
  assert_true(validate_surface_primary_action(Persuade, competing) is Err(_))

  // Negative control: Read page with duplicate <h1> heading banner is rejected
  let dup_banner = "<h1>Report</h1><h1>Report</h1><a>Verify Provenance</a>"
  assert_true(validate_surface_primary_action(Read, dup_banner) is Err(_))
}

///|
test "SWB4-027 SWB4-028 hidden page suspension and reduced-motion Step mode with negative controls" {
  let m0 = default_pinned_scene_model(reduced_motion=false, backend=WebGL2)
  let (m_play, _) = update_shell(m0, TogglePlay)
  assert_true(m_play.playing)
  assert_true(m_play.raf_active)
  assert_true(m_play.audio_active)

  // SWB4-027 positive control: hidden suspends rAF & audio while retaining playback snapshot
  let (m_hidden, _) = update_shell(
    m_play,
    OnRuntimeEvent(HiddenSuspended(hidden=true)),
  )
  assert_true(m_hidden.document_hidden)
  assert_false(m_hidden.raf_active)
  assert_false(m_hidden.audio_active)
  assert_true(m_hidden.playing)

  // Returning visible resumes rAF & audio cleanly
  let (m_vis, _) = update_shell(
    m_hidden,
    OnRuntimeEvent(HiddenSuspended(hidden=false)),
  )
  assert_false(m_vis.document_hidden)
  assert_true(m_vis.raf_active)
  assert_true(m_vis.audio_active)

  // SWB4-028 positive control: reduced motion enters deterministic Step mode with 0ms spatial transitions
  let (m_red, _) = update_shell(
    m_vis,
    OnRuntimeEvent(ReducedMotionChanged(reduced=true)),
  )
  assert_true(m_red.reduced_motion)
  assert_eq(m_red.playback_mode, Step)
  assert_false(m_red.playing)
  assert_false(m_red.raf_active)
  assert_eq(m_red.spatial_transition_ms(), 0)

  // Pressing primary button under Step mode steps exactly +1 frame without starting autoplay
  let (m_stepped, _) = update_shell(m_red, TogglePlay)
  assert_false(m_stepped.playing)
  assert_false(m_stepped.raf_active)
  assert_eq(m_stepped.current_frame, m_red.current_frame + 1)
}

///|
test "SWB4-030 progressive GPU startup ordering accepts post-paint boot and rejects early WasmGC mutant" {
  let good : Array[StartupMark] = [
    { stage: FirstHtmlPaint, elapsed_ms: 14.0 },
    { stage: ControlsHydrated, elapsed_ms: 19.5 },
    { stage: ModuleInstantiated, elapsed_ms: 34.0 },
    { stage: GpuContextCreated, elapsed_ms: 48.0 },
    { stage: GlbDecoded, elapsed_ms: 72.0 },
    { stage: SceneActivated, elapsed_ms: 85.0 },
  ]
  assert_eq(validate_startup_order(good), Ok(()))

  // Negative control: mutant instantiating WasmGC before first paint fails
  let early_wasm : Array[StartupMark] = [
    { stage: ModuleInstantiated, elapsed_ms: 5.0 },
    { stage: FirstHtmlPaint, elapsed_ms: 20.0 },
    { stage: ControlsHydrated, elapsed_ms: 25.0 },
  ]
  assert_true(validate_startup_order(early_wasm) is Err(_))
}

///|
test "SWB4-031 SWB4-032 keyboard parity, FocusTrap focus return, and live announcement chatter guard" {
  let m0 = default_pinned_scene_model()

  // Tabs roving tabindex: ArrowRight -> End -> Home
  let (m1, _) = update_shell(m0, TabKey(mk_key("ArrowRight")))
  assert_eq(m1.tabs.selected_index, 1)
  assert_eq(m1.focused_control_id, "tab-evidence")
  let (m2, _) = update_shell(m1, TabKey(mk_key("End")))
  assert_eq(m2.tabs.selected_index, 3)
  let (m3, _) = update_shell(m2, TabKey(mk_key("Home")))
  assert_eq(m3.tabs.selected_index, 0)

  // Dialog FocusTrap + Escape focus return to exact invoker
  let (m_open, _) = update_shell(m3, OpenRecoveryDialog("btn-open-recovery"))
  assert_true(m_open.dialog.is_open())
  assert_true(m_open.focus_trap.is_active())
  assert_eq(m_open.focused_control_id, "btn-dialog-close")
  let (m_tab, _) = update_shell(m_open, DialogKey(mk_key("Tab")))
  assert_eq(m_tab.focused_control_id, "btn-dialog-retry-gpu")
  let (m_closed, _) = update_shell(m_tab, DialogKey(mk_key("Escape")))
  assert_false(m_closed.dialog.is_open())
  assert_false(m_closed.focus_trap.is_active())
  assert_eq(m_closed.focused_control_id, "btn-open-recovery")

  // Menu popover open -> Escape dismisses & restores trigger focus
  let (m_pop, _) = update_shell(m_closed, ToggleMenuPopover)
  assert_true(m_pop.popover.is_open())
  let (m_esc, _) = update_shell(m_pop, MenuKey(mk_key("Escape")))
  assert_false(m_esc.popover.is_open())
  assert_eq(m_esc.focused_control_id, "btn-scene-actions")

  // Timeline keyframe stepping emits polite announcement, never per-frame FPS spam
  let (m_cp, _) = update_shell(m_esc, NextKeyframe)
  assert_eq(m_cp.current_frame, 6)
  assert_eq(m_cp.polite_live.priority, Polite)
  assert_eq(validate_live_announcement(m_cp.polite_live), Ok(()))

  // SWB4-032 negative control: per-frame FPS announcement is rejected
  assert_true(
    validate_live_announcement({
      priority: Polite,
      message: "60.0 FPS · 142 draw calls",
      seq: 99,
    })
    is Err(_),
  )
}

///|
test "SWB4-034 SWB4-035 touch target 48x48 floor, 8px spacing, breakpoints, and focus preservation" {
  let valid_boxes : Array[HitBox] = [
    { id: "btn-play-toggle", x: 16, y: 500, width: 112, height: 48 },
    { id: "btn-prev-keyframe", x: 138, y: 500, width: 144, height: 48 },
    { id: "btn-next-keyframe", x: 292, y: 500, width: 144, height: 48 },
  ]
  assert_eq(validate_touch_targets(valid_boxes), Ok(()))

  // Negative control: control below 48x48 fails
  assert_true(
    validate_touch_targets([{ id: "tiny", x: 0, y: 0, width: 36, height: 36 }])
    is Err(_),
  )

  // Negative control: adjacent controls with 4px (<8px) gap or overlap fail
  assert_true(
    validate_touch_targets([
      { id: "a", x: 0, y: 0, width: 48, height: 48 },
      { id: "b", x: 52, y: 0, width: 48, height: 48 },
    ])
    is Err(_),
  )
  assert_true(
    validate_touch_targets([
      { id: "a", x: 0, y: 0, width: 48, height: 48 },
      { id: "b", x: 40, y: 0, width: 48, height: 48 },
    ])
    is Err(_),
  )

  // Window size classes
  assert_eq(classify_window_width(390), Compact)
  assert_eq(classify_window_width(720), Medium)
  assert_eq(classify_window_width(844), Expanded)
  assert_eq(classify_window_width(1280), Large)
  assert_eq(classify_window_width(1920), ExtraLarge)

  // Focus persists across theme toggle and inspector toggle
  let m0 = { ..default_pinned_scene_model(), focused_control_id: "btn-next-keyframe" }
  let (m1, _) = update_shell(m0, ToggleTheme)
  assert_eq(m1.theme, CelestialVellum)
  assert_eq(m1.focused_control_id, "btn-next-keyframe")
  let (m2, _) = update_shell(m1, ToggleInspector)
  assert_false(m2.inspector_open)
  assert_eq(m2.focused_control_id, "btn-next-keyframe")
}

///|
test "N03 RuntimeEvent adapter preserves scene snapshot across context loss/restoration and blocks D5 refusal" {
  let m0 = default_pinned_scene_model(clip_id="walk_cycle_01_step", checkpoint_idx=2)
  let (m1, _) = update_shell(m0, SelectBone("arm_right_asym"))
  let m2 = { ..m1, focused_control_id: "timeline-scrubber" }

  // Context loss transitions to StaticFallback with assertive announcement while preserving snapshot
  let ev_loss = parse_runtime_event(
    "context_lost",
    "webgl2",
    "WEBGL_lose_context injected",
    "",
  ).unwrap()
  let (m_lost, _) = update_shell(m2, OnRuntimeEvent(ev_loss))
  assert_eq(m_lost.backend, StaticFallback)
  assert_true(m_lost.context_lost)
  assert_eq(m_lost.active_clip().id, "walk_cycle_01_step")
  assert_eq(m_lost.current_frame, 12)
  assert_eq(m_lost.selected_bone, "arm_right_asym")
  assert_eq(m_lost.focused_control_id, "timeline-scrubber")
  assert_eq(m_lost.assertive_live.priority, Assertive)

  // Context restoration recovers WebGL2 with identical snapshot & focus
  let ev_rest = parse_runtime_event("context_restored", "webgl2", "", "").unwrap()
  let (m_rest, _) = update_shell(m_lost, OnRuntimeEvent(ev_rest))
  assert_eq(m_rest.backend, WebGL2)
  assert_false(m_rest.context_lost)
  assert_eq(m_rest.active_clip().id, "walk_cycle_01_step")
  assert_eq(m_rest.current_frame, 12)
  assert_eq(m_rest.selected_bone, "arm_right_asym")
  assert_eq(m_rest.focused_control_id, "timeline-scrubber")

  // D5 refusal stops activation and records canonical failure/counterexample badge
  let ev_ref = parse_runtime_event(
    "refusal_recorded",
    "MALFORMED_REQUIRED_EXT",
    "Unknown required glTF extension KHR_invalid_v4",
    "counterexample",
  ).unwrap()
  let (m_ref, _) = update_shell(m_rest, OnRuntimeEvent(ev_ref))
  match m_ref.refusal {
    Some(r) => {
      assert_eq(r.code, "MALFORMED_REQUIRED_EXT")
      assert_eq(r.verdict, Counterexample)
      assert_eq(m_ref.revision_sha256, pinned_scene_revision_sha256)
    }
    None => abort("expected refusal to be recorded")
  }
  let html = render_ssr_document(m_ref).unwrap()
  assert_true(contains_ascii_ci(html, "MALFORMED_REQUIRED_EXT"))
  assert_true(contains_ascii_ci(html, "counterexample"))
  // Honest evidence provenance guard (R1-H04): Read surface never claims SWB4-022 as L3 kernel proved
  let read_html = render_ssr_document(default_pinned_scene_model(surface=Read)).unwrap()
  assert_false(contains_ascii_ci(read_html, "L3 kernel"))
}

///|
test "RouteTable and Hydrator adopt SSR shell cleanly on TestHost" {
  let table = build_v4_route_table()
  let (r_exp, ok1) = table.match_path("/scene/asymmetric_rig/clip/walk_cycle_01_step")
  assert_true(ok1)
  assert_eq(
    r_exp,
    ExperienceScene(
      scene_id="asymmetric_rig",
      clip_id="walk_cycle_01_step",
      checkpoint=0,
    ),
  )
  let (r_op, ok2) = table.match_path("/operate")
  assert_true(ok2)
  assert_eq(r_op, OperateWorkbench)
  let (r_rd, ok3) = table.match_path("/read")
  assert_true(ok3)
  assert_eq(r_rd, ReadReport)
  let (r_en, ok4) = table.match_path("/entry")
  assert_true(ok4)
  assert_eq(r_en, PersuadeEntry)

  // Hydrate rendered VNode into Jenevelle's TestHost using Hydrator
  let model = default_pinned_scene_model(surface=Persuade, theme=AstralMidnight)
  let host = @web.TestHost::new()
  let root = match @web.Host::create_element(host, "div") {
    Ok(id) => id
    Err(_) => abort("create_element failed")
  }
  let child = match @web.mount_vnode(host, render_shell_vnode(model)) {
    Ok(id) => id
    Err(_) => abort("mount_vnode failed")
  }
  assert_true(@web.Host::append_child(host, root, child) is Ok(_))
  let hydrator = @web.Hydrator::new()
  let hydrated = hydrator.hydrate(
    host,
    root,
    model,
    update_shell,
    render_shell_vnode,
  )
  assert_true(hydrated is Ok(_))
}

///|
test "R2-M01 unverified SSR defaults every candidate evidence and workbench row to unknown" {
  // Negative control: calling render_route_document with no receipt JSON MUST NOT emit passed/proved
  let read_unverified = render_route_document("/read", "midnight", "").unwrap()
  assert_true(contains_ascii_ci(read_unverified, "data-verdict=\"unknown\""))
  assert_false(contains_ascii_ci(read_unverified, "data-verdict=\"passed\""))
  assert_false(contains_ascii_ci(read_unverified, "data-verdict=\"proved\""))
  assert_false(contains_ascii_ci(read_unverified, "data-verdict=\"failed\""))

  let operate_unverified = render_route_document("/operate", "midnight", "").unwrap()
  // Note: operate includes compact inspector (no evidence tab badges rendered on panel 0)
  // Every table row in #operate-candidate-table must be unknown when unverified
  assert_true(contains_ascii_ci(operate_unverified, "id=\"operate-candidate-table\""))
  let op_model = default_pinned_scene_model(surface=Operate)
  for a in op_model.assets {
    assert_eq(a.verdict, Unknown)
  }
  for ev in op_model.evidence {
    assert_eq(ev.verdict, Unknown)
  }

  // Positive control: injecting digest-verified receipt JSON populates exact verified rows
  let verified_json = "{\"evidence\":[{\"id\":\"EV-1\",\"requirement_id\":\"SWB4-001\",\"verdict\":\"proved\",\"scope\":\"L3 Lean4/Veil2 · spec/jenevelle_v4/receipt.json · verified\"},{\"id\":\"EV-2\",\"requirement_id\":\"SWB4-022\",\"verdict\":\"bogus_verdict\",\"scope\":\"unverified\"}],\"assets\":[{\"id\":\"asset-1\",\"label\":\"asymmetric_rig.glb\",\"kind\":\"skinned-glb\",\"cell_state\":\"Sealed\",\"verdict\":\"passed\"}]}"
  let read_verified = render_route_document_with_evidence(
    "/read",
    "midnight",
    "",
    verified_json,
  ).unwrap()
  assert_true(contains_ascii_ci(read_verified, "data-verdict=\"proved\""))
  // Unrecognized verdict string ("bogus_verdict") MUST stay unknown
  assert_true(contains_ascii_ci(read_verified, "data-verdict=\"unknown\""))
}
