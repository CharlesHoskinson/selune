///|
fn repeat_hex(ch : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < 64; i = i + 1 {
    buf.write_string(ch)
  }
  buf.to_string()
}

///|
fn sample_deferred_manifest(flavor : @v5_render.V5Flavor) -> DeferredManifest {
  let root_hex = match flavor {
    AppFast => repeat_hex("1")
    AppBaseline => repeat_hex("2")
  }
  let host_path = "/assets/v5/deferred/generation-host." +
    repeat_hex("3") +
    ".mjs"
  let shader_path = "/assets/v5/deferred/shader-wgsl-glsl." +
    repeat_hex("4") +
    ".mjs"
  let recovery_path = "/assets/v5/deferred/recovery-controller." +
    repeat_hex("5") +
    ".mjs"
  {
    schema: V5_DEFERRED_MANIFEST_SCHEMA,
    flavor,
    root_sha256: root_hex,
    entries: [
      {
        path: host_path,
        sha256: repeat_hex("3"),
        feature_profile: flavor.label(),
        kind: GenerationHost,
        size_bytes: 1024,
        dependencies: [],
      },
      {
        path: shader_path,
        sha256: repeat_hex("4"),
        feature_profile: flavor.label(),
        kind: ShaderPayload,
        size_bytes: 2048,
        dependencies: [host_path],
      },
      {
        path: recovery_path,
        sha256: repeat_hex("5"),
        feature_profile: flavor.label(),
        kind: Recovery,
        size_bytes: 1536,
        dependencies: [host_path],
      },
    ],
  }
}

///|
fn sample_shell_state() -> V5ShellState {
  {
    theme: AstralMidnight,
    reduced_motion: false,
    playing: false,
    focused_control_id: "btn-play-toggle",
    backend: @v5_render.StaticCheckpoint,
    active_frame: {
      tree: "8df7c34972fb64e36e3077615f60eacffb264426",
      scene_revision: repeat_hex("a"),
      artifact_sha256: repeat_hex("b"),
      clip: "walk_cycle_01",
      rational_sample: { num: 0, den: 24 },
      scene_ticket: 1,
      renderer_generation: 1,
      profile_sha256: repeat_hex("c"),
    },
    attached_evidence: [],
    last_announcement: None,
  }
}

///|
test "verify_manifest_root and verify_deferred_chunk_admission accept valid digests and reject tampering" {
  let manifest = sample_deferred_manifest(AppFast)
  let stub : EagerStubDescriptor = {
    flavor: AppFast,
    embedded_root_sha256: manifest.root_sha256,
    trigger_event: "controls_hydrated",
    eager_modules: [
      "/assets/v5/v5-loader-app-fast.mjs",
      "/assets/v5/v5-shell-core.mjs",
      "/assets/v5/v5-decode-worker.mjs",
    ],
    brotli_q11_w22_bytes: 12000,
    rc4_baseline_bytes: 16237,
  }
  assert_eq(verify_manifest_root(stub, manifest, manifest.root_sha256), Ok(()))
  assert_true(
    verify_manifest_root(stub, manifest, repeat_hex("f"))
    is Err(RootDigestMismatch(..)),
  )
  assert_true(
    verify_manifest_root(
      stub,
      sample_deferred_manifest(AppBaseline),
      repeat_hex("2"),
    )
    is Err(FlavorMismatch(..)),
  )

  let shader_path = manifest.entries[1].path
  assert_true(
    verify_deferred_chunk_admission(manifest, shader_path, repeat_hex("4"), 2048)
    is Ok(_),
  )
  assert_true(
    verify_deferred_chunk_admission(manifest, shader_path, repeat_hex("e"), 2048)
    is Err(ChunkDigestMismatch(..)),
  )
  assert_true(
    verify_deferred_chunk_admission(manifest, shader_path, repeat_hex("4"), 2049)
    is Err(ChunkSizeMismatch(..)),
  )
  assert_true(
    verify_deferred_chunk_admission(
      manifest,
      "/assets/v5/deferred/unlisted.mjs",
      repeat_hex("4"),
      2048,
    )
    is Err(ChunkNotFound(_)),
  )
}

///|
test "verify_eager_closure_gate enforces cap, 147B delta, and zero eager edges even under cap" {
  let manifest = sample_deferred_manifest(AppBaseline)
  let ok_stub : EagerStubDescriptor = {
    flavor: AppBaseline,
    embedded_root_sha256: manifest.root_sha256,
    trigger_event: "controls_hydrated",
    eager_modules: [
      "/assets/v5/v5-loader-app-baseline.mjs",
      "/assets/v5/v5-shell-core.mjs",
    ],
    brotli_q11_w22_bytes: 16300,
    rc4_baseline_bytes: 16237,
  }
  assert_eq(verify_eager_closure_gate(ok_stub, manifest), Ok(63))

  let eager_edge_stub : EagerStubDescriptor = {
    ..ok_stub,
    brotli_q11_w22_bytes: 600,
    eager_modules: [
      "/assets/v5/v5-loader-app-baseline.mjs",
      manifest.entries[1].path,
    ],
  }
  assert_true(
    verify_eager_closure_gate(eager_edge_stub, manifest)
    is Err(EagerEdgeToDeferred(..)),
  )
  assert_true(
    verify_eager_closure_gate(
      { ..ok_stub, brotli_q11_w22_bytes: 16385 },
      manifest,
    )
    is Err(BrotliCapExceeded(actual=16385, cap=16384)),
  )
  assert_true(
    verify_eager_closure_gate(
      { ..ok_stub, rc4_baseline_bytes: 15000, brotli_q11_w22_bytes: 15148 },
      manifest,
    )
    is Err(EagerDeltaExceeded(delta=148, max_allowed_delta=147)),
  )
}

///|
test "validate_v5_startup_order and bind_v5_frame_shell_state enforce progressive startup" {
  let ok_marks : Array[StartupMarkV5] = [
    { stage: FirstSemanticPaint, elapsed_ms: 12.0 },
    { stage: ControlsHydrated, elapsed_ms: 18.5 },
    { stage: DeferredManifestTrigger, elapsed_ms: 21.0 },
    { stage: ModuleInstantiated, elapsed_ms: 35.0 },
    { stage: GpuContextCreated, elapsed_ms: 42.0 },
    { stage: SceneActivated, elapsed_ms: 58.0 },
  ]
  assert_eq(validate_v5_startup_order(ok_marks), Ok(()))

  let early_marks : Array[StartupMarkV5] = [
    { stage: FirstSemanticPaint, elapsed_ms: 12.0 },
    { stage: DeferredManifestTrigger, elapsed_ms: 14.0 },
    { stage: ControlsHydrated, elapsed_ms: 20.0 },
  ]
  assert_true(validate_v5_startup_order(early_marks) is Err(OutOfOrder(..)))

  let manifest = sample_deferred_manifest(AppFast)
  let frame = sample_shell_state().active_frame
  let stub : EagerStubDescriptor = {
    flavor: AppFast,
    embedded_root_sha256: manifest.root_sha256,
    trigger_event: "controls_hydrated",
    eager_modules: ["/assets/v5/v5-loader-app-fast.mjs"],
    brotli_q11_w22_bytes: 12000,
    rc4_baseline_bytes: 16237,
  }
  assert_eq(bind_v5_frame_shell_state(frame, stub), Ok((frame, AppFast)))
  assert_true(
    bind_v5_frame_shell_state({ ..frame, clip: "" }, stub) is Err(_),
  )
}

///|
test "SWB5-125 theme contrast, 48px/8px hit targets, live status announcements, and reduced-motion Step mode" {
  // Positive controls: Astral Midnight and Celestial Vellum pass WCAG AA + UI boundary contrast
  assert_true(audit_v5_theme_contrast(v5_theme_tokens(AstralMidnight)) is Ok(_))
  assert_true(audit_v5_theme_contrast(v5_theme_tokens(CelestialVellum)) is Ok(_))

  // Negative control: low-contrast badge fails audit
  let low_contrast : ThemeTokensV5 = {
    ..v5_theme_tokens(AstralMidnight),
    badge_bg: "#101a30",
    badge_fg: "#1f2e4d",
  }
  assert_eq(
    audit_v5_theme_contrast(low_contrast),
    Err("contrast_below_floor:evidence_badge_text"),
  )

  // Hit-target positive & negative controls (>= 48x48 px, >= 8 px separation)
  let ok_boxes : Array[HitTargetBox] = [
    { id: "btn-play-toggle", x: 16, y: 200, width: 96, height: 48 },
    { id: "btn-step-next", x: 124, y: 200, width: 120, height: 48 },
    { id: "btn-theme-toggle", x: 256, y: 200, width: 132, height: 48 },
  ]
  assert_eq(audit_v5_hit_targets(ok_boxes), Ok(()))

  // Negative control: overlapping touch targets
  assert_true(
    audit_v5_hit_targets([
      { id: "a", x: 10, y: 10, width: 48, height: 48 },
      { id: "b", x: 40, y: 10, width: 48, height: 48 },
    ])
    is Err(_),
  )

  // Negative control: undersized target (< 48px)
  assert_true(
    audit_v5_hit_targets([{ id: "tiny", x: 10, y: 10, width: 36, height: 36 }])
    is Err(_),
  )

  // Live-region status transition preserves focus and marks fallback Assertive
  let base = sample_shell_state()
  let switched = transition_renderer_status(
    base,
    @v5_render.WebGL2Fallback,
    "WebGPU unavailable; active WebGL2 fallback",
  )
  assert_eq(switched.focused_control_id, "btn-play-toggle")
  match switched.last_announcement {
    None => fail("expected live announcement on backend fallback")
    Some(ann) => {
      assert_eq(ann.priority, Assertive)
      assert_eq(ann.preserved_focus_id, "btn-play-toggle")
    }
  }

  // Reduced-motion negative control: autoplay refused
  let rm_state : V5ShellState = { ..base, reduced_motion: true }
  assert_eq(
    apply_playback_toggle(rm_state, true),
    Err("autoplay_forbidden_under_reduced_motion"),
  )
  assert_true(apply_playback_toggle(rm_state, false) is Ok(_))
}

///|
test "SWB5-123 SSR semantic validator and SWB5-127 / WD-SF-008 shell evidence attachment via v5_proofs::can_attach_evidence" {
  let good_html = "<!DOCTYPE html><html><body><h1>Jenevelle v5</h1><code id=\"v5-revision\">abc</code><span data-verdict=\"unknown\" data-shape=\"hollow-diamond\">unknown</span><img id=\"static-checkpoint\" src=\"/assets/v5/checkpoint-0.png\"><button id=\"btn-play-toggle\">Play</button></body></html>"
  assert_eq(
    validate_v5_semantic_first_response(good_html, V5_STRICT_CSP_POLICY),
    Ok(()),
  )

  // Negative control: client-only shell rejected
  assert_eq(
    validate_v5_semantic_first_response(
      "<!DOCTYPE html><html><body><div id=\"app\"></div></body></html>",
      V5_STRICT_CSP_POLICY,
    ),
    Err("client_only_shell_forbidden"),
  )
  // Negative control: unsafe-inline CSP rejected
  assert_eq(
    validate_v5_semantic_first_response(
      good_html,
      V5_STRICT_CSP_POLICY + "; style-src 'unsafe-inline'",
    ),
    Err("csp_forbids_unsafe_inline_or_eval"),
  )

  // Production shell evidence-badge attachment directly calling @v5_proofs.can_attach_evidence
  let state = sample_shell_state()
  let ok_req : @v5_render.ReceiptAttachmentRequest = {
    requirement_id: "SWB5-124",
    candidate_tree: state.active_frame.tree,
    receipt_tree: state.active_frame.tree,
    expected_scope: @v5_render.Empirical,
    receipt_scope: @v5_render.Empirical,
    observed_verdict: @v5_render.Passed,
    claimed_verdict: @v5_render.Passed,
    observed_tier: @v5_render.L0,
    claimed_tier: @v5_render.L0,
    receipt_path: "receipts/jenevelle-v5/n10/wave1-receipt.json",
    receipt_sha256: repeat_hex("7"),
  }
  match attach_shell_evidence_badge(state, ok_req) {
    Err(_) => fail("expected valid L0 receipt attachment to shell")
    Ok(next_state) => assert_eq(next_state.attached_evidence.length(), 1)
  }

  // Negative control 1: inflated verdict refused by single authoritative v5_render::admit_evidence_receipt gate
  assert_true(
    attach_shell_evidence_badge(state, {
      ..ok_req,
      observed_verdict: @v5_render.Unknown,
      claimed_verdict: @v5_render.Passed,
    })
    is Err(@v5_render.KernelAttachmentRefused(reason="verdict_inflation_or_mismatch", ..)),
  )

  // Negative control 2 (V5-R1-M01): scope mismatch refused with typed reason
  assert_true(
    attach_shell_evidence_badge(state, {
      ..ok_req,
      expected_scope: @v5_render.Implementation,
      receipt_scope: @v5_render.Model,
    })
    is Err(@v5_render.KernelAttachmentRefused(reason="scope_mismatch", ..)),
  )
}
