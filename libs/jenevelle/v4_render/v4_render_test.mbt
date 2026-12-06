///|
/// Blackbox acceptance + negative-control test suite for `hoskinson/jenevelle/v4_render`
/// covering ALL 20 requirements `SWB4-021`..`SWB4-040`.

///|
fn make_pinned_manifest(
  flavor : @v4_render.WasmFlavor,
  payload : String,
  abi_version? : Int = @v4_render.V4_ABI_VERSION,
  abi_version_string? : String = @v4_render.V4_ABI_VERSION_STRING,
  requested_transport? : @v4_render.TransportMode = @v4_render.TransferBacked,
  loader_bytes? : Int = 8192,
) -> (@v4_render.AbiManifest, @v4_render.PinnedAbiExpectation) {
  let digest = @v4_render.compute_manifest_digest(payload)
  let manifest : @v4_render.AbiManifest = {
    flavor,
    abi_version,
    abi_version_string,
    manifest_payload: payload,
    digest_sha256: digest,
    requested_transport,
    release_loader_brotli_bytes: loader_bytes,
  }
  let expected : @v4_render.PinnedAbiExpectation = {
    flavor,
    expected_abi_version: @v4_render.V4_ABI_VERSION,
    expected_abi_version_string: @v4_render.V4_ABI_VERSION_STRING,
    expected_digest_sha256: digest,
    max_loader_brotli_bytes: @v4_render.PHASE0_RELEASE_LOADER_BROTLI_LIMIT_BYTES,
  }
  (manifest, expected)
}

///|
fn flip_last_hex_char(hex : String) -> String {
  let len = hex.length()
  if len == 0 {
    return "0"
  }
  let prefix = hex[:len - 1].to_owned()
  let last = hex[len - 1]
  let replacement = if last == '0'.to_int().to_uint16() { "1" } else { "0" }
  prefix + replacement
}

///|
test "SWB4-021: generated ABI admission and negative controls" {
  let profile = @v4_render.Phase0Profile::pinned()
  assert_eq(profile.decision_sha256, @v4_render.PHASE0_DECISION_SHA256)
  assert_eq(profile.selected_backend, "moonbit_wasm_gc")
  assert_eq(profile.byte_producer, "wasm_gc_exported_linear_memory_slab")
  assert_eq(profile.host_crossings_per_frame, 1)
  assert_eq(profile.recreate_views_on_memory_grow, true)

  // Acceptance: valid app_fast manifest with default transfer-backed transport.
  let (manifest_fast, exp_fast) = make_pinned_manifest(
    @v4_render.AppFast,
    "{\"flavor\":\"app_fast\",\"abi\":4,\"ops\":[\"writeBuffer\",\"draw\"]}",
  )
  let gate_ok = @v4_render.BootstrapGate::new()
  match
    gate_ok.attempt_startup(
      manifest_fast,
      exp_fast,
      @v4_render.IsolationProfile::default_unisolated(),
    ) {
    Ok(admitted) => {
      assert_eq(admitted.flavor, @v4_render.AppFast)
      assert_eq(admitted.transport_mode, @v4_render.TransferBacked)
      assert_eq(admitted.phase0_decision_sha256, @v4_render.PHASE0_DECISION_SHA256)
      assert_eq(gate_ok.imports_activated(), true)
    }
    Err(_) => fail("expected valid app_fast manifest to be admitted")
  }

  // Acceptance: shared transport succeeds under full COOP+COEP cross-origin isolation.
  let (manifest_shared, exp_shared) = make_pinned_manifest(
    @v4_render.AppBaseline,
    "{\"flavor\":\"app_baseline\",\"abi\":4,\"transport\":\"shared\"}",
    requested_transport=@v4_render.SharedMemory,
  )
  let gate_shared = @v4_render.BootstrapGate::new()
  match
    gate_shared.attempt_startup(
      manifest_shared,
      exp_shared,
      @v4_render.IsolationProfile::isolated(),
    ) {
    Ok(admitted) => {
      assert_eq(admitted.transport_mode, @v4_render.SharedMemory)
      assert_eq(gate_shared.imports_activated(), true)
    }
    Err(_) => fail("expected isolated shared transport manifest to be admitted")
  }

  // Negative control 1: mismatch in final digest word MUST refuse startup with zero imports activated.
  let bad_final_digest = flip_last_hex_char(manifest_fast.digest_sha256)
  let mutated_digest_manifest : @v4_render.AbiManifest = {
    ..manifest_fast,
    digest_sha256: bad_final_digest,
  }
  let gate_bad_digest = @v4_render.BootstrapGate::new()
  match
    gate_bad_digest.attempt_startup(
      mutated_digest_manifest,
      exp_fast,
      @v4_render.IsolationProfile::default_unisolated(),
    ) {
    Err(@v4_render.AbiDigestMismatch(_)) => {
      assert_eq(gate_bad_digest.imports_activated(), false)
      assert_eq(gate_bad_digest.events().length(), 1)
    }
    _ => fail("expected AbiDigestMismatch on final-word flip")
  }

  // Negative control 2: wrong integer ABI version MUST refuse startup.
  let wrong_abi_manifest : @v4_render.AbiManifest = {
    ..manifest_fast,
    abi_version: 3,
  }
  let gate_bad_abi = @v4_render.BootstrapGate::new()
  match
    gate_bad_abi.attempt_startup(
      wrong_abi_manifest,
      exp_fast,
      @v4_render.IsolationProfile::default_unisolated(),
    ) {
    Err(@v4_render.AbiVersionMismatch(expected=4, actual=3)) =>
      assert_eq(gate_bad_abi.imports_activated(), false)
    _ => fail("expected AbiVersionMismatch")
  }

  // Negative control 3: tampered payload with original digest MUST refuse startup.
  let tampered_payload_manifest : @v4_render.AbiManifest = {
    ..manifest_fast,
    manifest_payload: manifest_fast.manifest_payload + " ",
  }
  let gate_tampered = @v4_render.BootstrapGate::new()
  match
    gate_tampered.attempt_startup(
      tampered_payload_manifest,
      exp_fast,
      @v4_render.IsolationProfile::default_unisolated(),
    ) {
    Err(@v4_render.AbiPayloadTampered(_)) =>
      assert_eq(gate_tampered.imports_activated(), false)
    _ => fail("expected AbiPayloadTampered")
  }

  // Negative control 4: shared transport requested without COOP+COEP MUST be refused.
  let gate_unisolated = @v4_render.BootstrapGate::new()
  match
    gate_unisolated.attempt_startup(
      manifest_shared,
      exp_shared,
      @v4_render.IsolationProfile::default_unisolated(),
    ) {
    Err(@v4_render.SharedTransportRequiresIsolation) =>
      assert_eq(gate_unisolated.imports_activated(), false)
    _ => fail("expected SharedTransportRequiresIsolation")
  }
}

///|
test "SWB4-022: staged slice bounds, alignment, and wrapping-overflow mutant control" {
  let arena = match @v4_render.FencedStagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => fail("failed to initialize FencedStagingArena")
  }
  assert_eq(arena.capacity(), 65536)

  // Acceptance: live aligned slice ending EXACTLY at arena capacity.
  assert_eq(@v4_render.check_slice_bounds_aligned(65536, 65504, 32, 4), true)
  assert_eq(@v4_render.check_slab_slice_fits(65536, 4096, 61408, 32, 4), true)
  match arena.validate_slice(65504, 32, align=4) {
    Ok(abs_off) => assert_true(abs_off >= 65504)
    Err(_) => fail("expected exact-capacity aligned slice to validate")
  }

  // Negative control 1: wrapping 32-bit machine-integer pair (2147483640 + 16 wraps negative).
  // Prove the naive mutant erroneously accepts it while the real guard rejects it!
  assert_eq(
    @v4_render.naive_wrapping_slice_check_mutant(65536, 2147483640, 16, 4),
    true,
  )
  assert_eq(
    @v4_render.check_slice_bounds_aligned(65536, 2147483640, 16, 4),
    false,
  )
  assert_eq(
    @v4_render.check_slab_slice_fits(65536, 0, 2147483640, 16, 4),
    false,
  )
  match arena.validate_slice(2147483640, 16, align=4) {
    Err(@v4_render.SliceOutOfBounds(_)) => ()
    _ => fail("expected wrapping slice to be rejected with SliceOutOfBounds")
  }

  // Negative control 2: 1-byte over capacity rejected.
  assert_eq(@v4_render.check_slice_bounds_aligned(65536, 65508, 32, 4), false)
  match arena.validate_slice(65508, 32, align=4) {
    Err(@v4_render.SliceOutOfBounds(_)) => ()
    _ => fail("expected 1-byte overflow slice to be rejected")
  }

  // Negative control 3: misaligned slice rejected.
  assert_eq(@v4_render.check_slice_bounds_aligned(65536, 6, 16, 4), false)
  match arena.validate_slice(6, 16, align=4) {
    Err(@v4_render.SliceMisaligned(offset=6, align=4)) => ()
    _ => fail("expected misaligned slice to be rejected")
  }

  arena.dispose()
}

///|
test "SWB4-023: single host upload batch per frame and per-object mutant control" {
  let arena = match @v4_render.FencedStagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let spans : Array[@v4_render.BufferSpan] = []
  for i = 0; i < 8; i = i + 1 {
    spans.push({
      dest_buffer_id: (i % 4) + 1,
      handle_gen: 1,
      arena_offset: i * 64,
      byte_len: 64,
      align: 4,
      dest_offset: (i / 4) * 64,
    })
  }
  let draws : Array[@v4_render.DrawCommand] = [
    {
      pipeline_id: 1,
      vertex_buffer_id: 1,
      index_buffer_id: 2,
      handle_gen: 1,
      element_count: 360,
      instance_count: 8,
    },
  ]
  let env : @v4_render.FrameEnvelope = {
    scene_revision: 1,
    frame_index: 1,
    renderer_gen: 1,
    arena_gen: arena.arena_gen(),
    view_gen: arena.view_gen(),
    spans,
    draw_cmds: draws,
  }

  // Acceptance: ONE host crossing carries all 8 declared destination writes.
  let bridge = @v4_render.RenderBridge::new(initial_renderer_gen=1)
  match bridge.submit_frame(env, arena) {
    Ok(batch) => {
      assert_eq(batch.writes.length(), 8)
      assert_eq(bridge.stats().frames_submitted, 1)
      assert_eq(bridge.stats().host_boundary_crossings, 1)
      assert_eq(bridge.stats().destination_writes, 8)
      assert_eq(bridge.stats().draws_executed, 1)
      assert_eq(@v4_render.check_single_host_batch_bound(bridge.stats()), Ok(()))
    }
    Err(_) => fail("expected valid multi-span envelope to submit as 1 host batch")
  }

  // Negative control 1: per-object dispatch mutant exceeds 1-batch-per-frame bound!
  let mutant_bridge = @v4_render.RenderBridge::new(initial_renderer_gen=1)
  match mutant_bridge.submit_frame_per_object_mutant(env, arena) {
    Ok(_) => {
      assert_eq(mutant_bridge.stats().frames_submitted, 1)
      assert_eq(mutant_bridge.stats().host_boundary_crossings, 8)
      assert_eq(mutant_bridge.stats().destination_writes, 8)
      match @v4_render.check_single_host_batch_bound(mutant_bridge.stats()) {
        Err(@v4_render.HostCrossingBoundExceeded(crossings=8, frames=1)) => ()
        _ => fail("expected check_single_host_batch_bound to catch per-object mutant")
      }
    }
    Err(_) => fail("mutant dispatch should have produced 8 crossings to be caught")
  }

  // Negative control 2: atomic validation rejects entire envelope if any span overflows (0 mutations).
  let bad_spans = spans.copy()
  bad_spans.push({
    dest_buffer_id: 1,
    handle_gen: 1,
    arena_offset: 65536,
    byte_len: 16,
    align: 4,
    dest_offset: 0,
  })
  let bad_env : @v4_render.FrameEnvelope = { ..env, spans: bad_spans }
  let atomic_bridge = @v4_render.RenderBridge::new(initial_renderer_gen=1)
  match atomic_bridge.submit_frame(bad_env, arena) {
    Err(@v4_render.SliceOutOfBounds(_)) => {
      assert_eq(atomic_bridge.stats().device_mutations, 0)
      assert_eq(atomic_bridge.stats().host_boundary_crossings, 0)
      assert_eq(atomic_bridge.stats().batches_refused, 1)
    }
    _ => fail("expected atomic envelope refusal on bad span")
  }

  arena.dispose()
}

///|
test "SWB4-024: worker reply identity, bounded queue, and stale/cancelled lease release" {
  let mock_port = @worker.MockWorkerPort::new()
  let cfg : @worker.WorkerModuleConfig = {
    pinned_url: "/assets/v4_worker.js",
    expected_digest: "002fcbb7a6a942644bab3e6c55af0fc9fd4d47d9585aea5f4e43e48f9caef910",
    abi_version: @worker.WORKER_ABI_VERSION,
    schema_version: @worker.WORKER_SCHEMA_VERSION,
  }
  let pool = @worker.WorkerPool::new(mock_port, cfg)
  let _ = pool.start()
  let coord = @v4_render.V4WorkerCoordinator::new(pool, initial_scene_revision=10)

  // Acceptance: bounded queue admits up to 4 tickets (reusing @proofs.v3_worker_admit), rejects 5th.
  let t1 = match coord.submit_ticket("walk", "sha_a", 101, residency=7UL) {
    Ok(t) => t
    Err(_) => fail("t1 failed")
  }
  let t2 = match coord.submit_ticket("run", "sha_b", 102, residency=8UL) {
    Ok(t) => t
    Err(_) => fail("t2 failed")
  }
  let t3 = match coord.submit_ticket("idle", "sha_c", 103, residency=9UL) {
    Ok(t) => t
    Err(_) => fail("t3 failed")
  }
  let _t4 = match coord.submit_ticket("jump", "sha_d", 104, residency=10UL) {
    Ok(t) => t
    Err(_) => fail("t4 failed")
  }
  match coord.submit_ticket("overflow", "sha_e", 105) {
    Err(@v4_render.WorkerQueueSaturated(outstanding=4, limit=4)) => ()
    _ => fail("expected 5th concurrent ticket to be rejected")
  }

  // Acceptance: matching active reply settles cleanly and releases its lease.
  let reply1 : @v4_render.V4WorkerReply = {
    ticket: t1,
    payload: b"packed-frame-1",
    timed_out: false,
    error_msg: None,
  }
  match coord.settle_reply(reply1) {
    @v4_render.Settled(settled_t, payload) => {
      assert_eq(settled_t, t1)
      assert_eq(payload, b"packed-frame-1")
      assert_eq(coord.outstanding_count(), 3)
      assert_true(coord.released_leases().contains(101))
    }
    _ => fail("expected matching reply to settle")
  }

  // Negative control 1: cancelled ticket reply arriving late is discarded & lease released.
  let _ = coord.cancel_ticket(t2.request_gen)
  assert_true(coord.released_leases().contains(102))
  let late_cancelled_reply : @v4_render.V4WorkerReply = {
    ticket: t2,
    payload: b"late-cancelled-bytes",
    timed_out: false,
    error_msg: None,
  }
  match coord.settle_reply(late_cancelled_reply) {
    @v4_render.DiscardedStale(_, _) => assert_eq(coord.settled_payloads().length(), 1)
    _ => fail("expected late reply for cancelled ticket to be discarded")
  }

  // Negative control 2: timed-out ticket terminates via same settlement reducer & releases lease.
  match coord.timeout_ticket(t3.request_gen) {
    Some(@v4_render.TimedOutReleased(timed_t)) => {
      assert_eq(timed_t, t3)
      assert_eq(coord.timed_out_count(), 1)
      assert_true(coord.released_leases().contains(103))
    }
    _ => fail("expected timeout settlement")
  }

  // Negative control 3: world/scene replacement invalidates prior ticket; stale reply leaves active scene untouched.
  let stale_before_replace = match
    coord.submit_ticket("old_clip", "sha_old", 106, residency=11UL) {
    Ok(t) => t
    Err(_) => fail("stale_before_replace submit failed")
  }
  let cancelled_batch = coord.replace_world_and_scene(11)
  assert_true(cancelled_batch.length() >= 1)
  assert_true(coord.released_leases().contains(106))
  let active_after_replace = match
    coord.submit_ticket("new_clip", "sha_new", 201, residency=12UL) {
    Ok(t) => t
    Err(_) => fail("active_after_replace submit failed")
  }
  let stale_reply : @v4_render.V4WorkerReply = {
    ticket: stale_before_replace,
    payload: b"stale-world-data",
    timed_out: false,
    error_msg: None,
  }
  match coord.settle_reply(stale_reply) {
    @v4_render.DiscardedStale(_, _) => {
      assert_eq(coord.active_scene_revision(), 11)
      assert_eq(coord.outstanding_count(), 1)
      assert_eq(coord.settled_payloads().length(), 1)
    }
    _ => fail("expected stale world reply to be discarded")
  }
  // Confirm active replacement request still settles cleanly.
  let active_reply : @v4_render.V4WorkerReply = {
    ticket: active_after_replace,
    payload: b"active-world-data",
    timed_out: false,
    error_msg: None,
  }
  match coord.settle_reply(active_reply) {
    @v4_render.Settled(t, _) => assert_eq(t, active_after_replace)
    _ => fail("expected active replacement ticket to settle")
  }
}

///|
test "SWB4-025: ordered renderer fallback WebGPU -> BrowserWebGL2Port -> StaticStepView" {
  // Verify pure selector ordering.
  assert_eq(@v4_render.select_render_backend_code(true, true), 1)
  assert_eq(@v4_render.select_render_backend_code(false, true), 2)
  assert_eq(@v4_render.select_render_backend_code(false, false), 3)

  // Acceptance: WebGPU unavailable + WebGL2 available -> selects WebGL2 backed by BrowserWebGL2Port.
  let raw_arena = match @arena.StagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => fail("raw arena init failed")
  }
  let browser_gl = @webgl2.BrowserWebGL2Port::new_headless(raw_arena)
  let ctrl_gl = @v4_render.RenderRuntimeController::start(
    @v4_render.BackendAvailability::webgl2_only(),
    @v4_render.TeaPlaybackSnapshot::pinned_default(),
    false,
    webgl2_port=Some(browser_gl),
  )
  assert_eq(ctrl_gl.backend(), @v4_render.WebGL2)
  assert_eq(ctrl_gl.is_device_live(), true)

  // Negative control: both WebGPU and WebGL2 unavailable -> StaticStepView with explicit reason & checkpoint.
  let ctrl_static = @v4_render.RenderRuntimeController::start(
    @v4_render.BackendAvailability::none_available(),
    @v4_render.TeaPlaybackSnapshot::pinned_default(),
    false,
  )
  assert_eq(ctrl_static.backend(), @v4_render.StaticStepView)
  assert_eq(ctrl_static.is_device_live(), false)
  assert_eq(ctrl_static.playback_mode(), @v4_render.Step)
  assert_true(ctrl_static.fallback_reason().length() > 0)
  assert_eq(
    ctrl_static.snapshot(),
    @v4_render.TeaPlaybackSnapshot::pinned_default(),
  )

  raw_arena.dispose()
}

///|
test "SWB4-026: GPU context recovery, TEA snapshot preservation, and mutant detection" {
  let arena = match @v4_render.FencedStagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let initial_snap : @v4_render.TeaPlaybackSnapshot = {
    scene_revision: 7,
    clip_id: "hero_walk_cycle",
    timestamp_ms: 832,
    frame_index: 20,
    selected_object: "bone_wrist_R",
    camera_bookmark: "close_up_rig",
    visible_focus: "timeline-scrubber",
  }
  let ctrl = @v4_render.RenderRuntimeController::start(
    @v4_render.BackendAvailability::all_available(),
    initial_snap,
    false,
  )
  assert_eq(ctrl.backend(), @v4_render.WebGPU)
  let pre_loss_gen = ctrl.renderer_gen()

  // Trigger context loss -> renders static checkpoint, retires old handles, preserves TEA state.
  let gen_during_loss = ctrl.on_context_loss("device_lost_simulated", arena=Some(arena))
  assert_true(gen_during_loss > pre_loss_gen)
  assert_eq(ctrl.backend(), @v4_render.StaticStepView)
  assert_eq(ctrl.is_context_lost(), true)
  assert_eq(ctrl.is_recovery_prompt_visible(), true)
  assert_eq(ctrl.snapshot(), initial_snap)

  // Recovery choice 1: Retry GPU Context -> restores WebGL2 fallback with exact snapshot & focus!
  let restored_backend = ctrl.on_recovery_action(
    @v4_render.RetryGpuContext,
    @v4_render.BackendAvailability::webgl2_only(),
  )
  assert_eq(restored_backend, @v4_render.WebGL2)
  assert_eq(ctrl.is_context_lost(), false)
  assert_eq(ctrl.is_device_live(), true)
  assert_eq(ctrl.snapshot(), initial_snap)
  assert_true(ctrl.renderer_gen() > gen_during_loss)

  // Stale upload with pre-loss handle generation MUST be refused after recovery!
  let late_env : @v4_render.FrameEnvelope = {
    scene_revision: 7,
    frame_index: 21,
    renderer_gen: pre_loss_gen,
    arena_gen: arena.arena_gen(),
    view_gen: arena.view_gen(),
    spans: [
      {
        dest_buffer_id: 1,
        handle_gen: pre_loss_gen,
        arena_offset: 0,
        byte_len: 64,
        align: 4,
        dest_offset: 0,
      },
    ],
    draw_cmds: [],
  }
  let pre_loss_admitted = match ctrl.submit_frame(late_env, arena) {
    Ok(_) => true
    Err(@v4_render.StaleRendererGeneration(_)) => false
    Err(_) => false
  }
  assert_eq(pre_loss_admitted, false)
  assert_eq(
    @v4_render.verify_recovery_integrity(initial_snap, ctrl.snapshot(), false),
    Ok(()),
  )

  // Recovery choice 2: Continue in Step View preserves exact snapshot and enters Step mode.
  let _ = ctrl.on_context_loss("second_loss")
  let step_backend = ctrl.on_recovery_action(
    @v4_render.ContinueInStepView,
    @v4_render.BackendAvailability::none_available(),
  )
  assert_eq(step_backend, @v4_render.StaticStepView)
  assert_eq(ctrl.playback_mode(), @v4_render.Step)
  assert_eq(ctrl.snapshot(), initial_snap)

  // Negative controls: detect mutants that clear state or accept stale handles.
  let cleared_mutant : @v4_render.TeaPlaybackSnapshot = {
    ..initial_snap,
    selected_object: "",
    visible_focus: "",
  }
  match @v4_render.verify_recovery_integrity(initial_snap, cleared_mutant, false) {
    Err(@v4_render.ContractViolation(req_id="SWB4-026", detail=_)) => ()
    _ => fail("expected state-clearing mutant to be caught")
  }
  match @v4_render.verify_recovery_integrity(initial_snap, initial_snap, true) {
    Err(@v4_render.ContractViolation(req_id="SWB4-026", detail=_)) => ()
    _ => fail("expected stale-handle mutant to be caught")
  }

  arena.dispose()
}

///|
test "SWB4-027: hidden page suspension pauses rAF and WebAudioMixer and catches mutant" {
  let audio_port = @webaudio.MockWebAudioPort::new()
  let mixer = @webaudio.WebAudioMixer::new(audio_port)
  mixer.unlock_with_gesture(true, fn(_r) { () })
  assert_eq(mixer.phase(), @webaudio.Running)

  let snap = @v4_render.TeaPlaybackSnapshot::pinned_default()
  let ctrl = @v4_render.RenderRuntimeController::start(
    @v4_render.BackendAvailability::all_available(),
    snap,
    false,
  )
  assert_eq(ctrl.is_raf_scheduled(), true)
  assert_eq(ctrl.is_audio_active(), true)
  assert_eq(ctrl.tick_animation_frame(16), true)
  let snap_before_hide = ctrl.snapshot()

  // Acceptance: hiding page suspends both rAF and WebAudioMixer, retaining snapshot.
  ctrl.on_visibility_change(true, mixer)
  assert_eq(ctrl.is_document_hidden(), true)
  assert_eq(ctrl.is_raf_scheduled(), false)
  assert_eq(ctrl.is_audio_active(), false)
  assert_eq(mixer.phase(), @webaudio.Suspended)
  assert_eq(ctrl.tick_animation_frame(16), false)
  assert_eq(ctrl.snapshot(), snap_before_hide)
  assert_eq(
    @v4_render.verify_hidden_suspension(
      ctrl.is_document_hidden(),
      ctrl.is_raf_scheduled(),
      ctrl.is_audio_active(),
      ctrl.frames_advanced_while_hidden(),
    ),
    Ok(()),
  )

  // Acceptance: becoming visible again resumes both cleanly.
  ctrl.on_visibility_change(false, mixer)
  assert_eq(ctrl.is_document_hidden(), false)
  assert_eq(ctrl.is_raf_scheduled(), true)
  assert_eq(ctrl.is_audio_active(), true)
  assert_eq(mixer.phase(), @webaudio.Running)

  // Negative control: visibility mutant leaving rAF scheduler alive while hidden is caught.
  match @v4_render.verify_hidden_suspension(true, true, false, 1) {
    Err(@v4_render.ContractViolation(req_id="SWB4-027", detail=_)) => ()
    _ => fail("expected hidden-scheduler mutant to be detected")
  }
}

///|
test "SWB4-028: reduced motion deterministic Step mode and autoplay/spring mutant control" {
  let snap = @v4_render.TeaPlaybackSnapshot::pinned_default()

  // Acceptance 1: reduced motion enabled BEFORE startup prevents autoplay & locks Step mode.
  let ctrl_rm = @v4_render.RenderRuntimeController::start(
    @v4_render.BackendAvailability::all_available(),
    snap,
    true,
    autoplay_requested=true,
  )
  assert_eq(ctrl_rm.playback_mode(), @v4_render.Step)
  assert_eq(ctrl_rm.spatial_transition_ms(), 0)
  assert_eq(ctrl_rm.is_playing(), false)
  assert_eq(ctrl_rm.is_raf_scheduled(), false)
  assert_eq(ctrl_rm.tick_animation_frame(16), false)
  assert_eq(ctrl_rm.snapshot(), snap)
  assert_eq(
    @v4_render.verify_reduced_motion_contract(
      ctrl_rm.is_reduced_motion(),
      ctrl_rm.playback_mode(),
      ctrl_rm.spatial_transition_ms(),
      ctrl_rm.frames_advanced_under_reduced_motion(),
      false,
    ),
    Ok(()),
  )
  // Explicit user step still works deterministically in Step mode.
  let stepped = ctrl_rm.step_frame_explicit(1)
  assert_eq(stepped.frame_index, snap.frame_index + 1)

  // Acceptance 2: toggling reduced motion during a running clip immediately stops autoplay.
  let ctrl_live = @v4_render.RenderRuntimeController::start(
    @v4_render.BackendAvailability::all_available(),
    snap,
    false,
    autoplay_requested=true,
  )
  assert_eq(ctrl_live.is_playing(), true)
  ctrl_live.set_reduced_motion(true)
  assert_eq(ctrl_live.playback_mode(), @v4_render.Step)
  assert_eq(ctrl_live.spatial_transition_ms(), 0)
  assert_eq(ctrl_live.is_playing(), false)
  assert_eq(ctrl_live.tick_animation_frame(16), false)

  // Negative controls: catch autoplay clock-advance mutant AND non-zero spring-transition mutant.
  match
    @v4_render.verify_reduced_motion_contract(
      true,
      @v4_render.Step,
      0,
      1,
      false,
    ) {
    Err(@v4_render.ContractViolation(req_id="SWB4-028", detail=_)) => ()
    _ => fail("expected autoplay mutant under reduced motion to be caught")
  }
  match
    @v4_render.verify_reduced_motion_contract(
      true,
      @v4_render.Step,
      180,
      0,
      false,
    ) {
    Err(@v4_render.ContractViolation(req_id="SWB4-028", detail=_)) => ()
    _ => fail("expected spring-transition mutant under reduced motion to be caught")
  }
}

///|
test "SWB4-029: semantic first response contract and client-only mutant" {
  let ok_resp : @v4_render.SemanticFirstResponseContract = {
    has_heading: true,
    has_navigation: true,
    has_clip_links: true,
    has_description: true,
    has_digest: true,
    has_validation_summary: true,
    has_static_preview: true,
    client_only_title_or_digest: false,
  }
  assert_eq(@v4_render.validate_semantic_first_response_contract(ok_resp), Ok(()))

  let mutant : @v4_render.SemanticFirstResponseContract = {
    ..ok_resp,
    has_digest: false,
    client_only_title_or_digest: true,
  }
  match @v4_render.validate_semantic_first_response_contract(mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-029", detail=_)) => ()
    _ => fail("expected client-only digest mutant to be rejected")
  }
}

///|
test "SWB4-030: progressive GPU startup ordering and early-WasmGC mutant" {
  let ok_marks : Array[@v4_render.StartupMarkPoint] = [
    { stage: @v4_render.FirstHtmlPaint, elapsed_ms: 14.0 },
    { stage: @v4_render.ControlsHydrated, elapsed_ms: 21.0 },
    { stage: @v4_render.ModuleInstantiated, elapsed_ms: 35.0 },
    { stage: @v4_render.GpuContextCreated, elapsed_ms: 42.0 },
    { stage: @v4_render.GlbDecoded, elapsed_ms: 58.0 },
    { stage: @v4_render.SceneActivated, elapsed_ms: 63.0 },
  ]
  assert_eq(@v4_render.validate_progressive_gpu_startup(ok_marks), Ok(()))

  // Negative control: WasmGC instantiated during shell load before first paint.
  let early_wasm_mutant : Array[@v4_render.StartupMarkPoint] = [
    { stage: @v4_render.ModuleInstantiated, elapsed_ms: 4.0 },
    { stage: @v4_render.FirstHtmlPaint, elapsed_ms: 14.0 },
    { stage: @v4_render.ControlsHydrated, elapsed_ms: 21.0 },
    { stage: @v4_render.GpuContextCreated, elapsed_ms: 42.0 },
    { stage: @v4_render.GlbDecoded, elapsed_ms: 58.0 },
    { stage: @v4_render.SceneActivated, elapsed_ms: 63.0 },
  ]
  match @v4_render.validate_progressive_gpu_startup(early_wasm_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-030", detail=_)) => ()
    _ => fail("expected early WasmGC instantiation mutant to be rejected")
  }
}

///|
test "SWB4-031: keyboard parity and dialog focus-return mutant" {
  let ok_trace : @v4_render.KeyboardParityTrace = {
    tab_roving_ok: true,
    arrows_home_end_ok: true,
    menu_typeahead_escape_ok: true,
    timeline_space_enter_page_ok: true,
    dialog_traps_focus: true,
    dialog_invoker_id: "btn-open-recovery",
    restored_focus_id: "btn-open-recovery",
  }
  assert_eq(@v4_render.validate_keyboard_parity(ok_trace), Ok(()))

  let lost_focus_mutant : @v4_render.KeyboardParityTrace = {
    ..ok_trace,
    restored_focus_id: "body",
  }
  match @v4_render.validate_keyboard_parity(lost_focus_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-031", detail=_)) => ()
    _ => fail("expected lost-invoker-focus mutant to be rejected")
  }
}

///|
test "SWB4-032: accessible scene state and prohibited per-frame chatter mutant" {
  let ok_anns : Array[@v4_render.AccessibleAnnouncement] = [
    {
      priority: @v4_render.Polite,
      message: "Checkpoint 2: Mid-stride contact",
      is_per_frame_counter: false,
      is_refusal_or_context_loss: false,
    },
    {
      priority: @v4_render.Assertive,
      message: "GPU context lost; switched to Static Step View",
      is_per_frame_counter: false,
      is_refusal_or_context_loss: true,
    },
  ]
  assert_eq(
    @v4_render.validate_accessible_scene_state(ok_anns, true, true),
    Ok(()),
  )

  let chatter_mutant : Array[@v4_render.AccessibleAnnouncement] = [
    {
      priority: @v4_render.Polite,
      message: "Frame 41 / 60",
      is_per_frame_counter: true,
      is_refusal_or_context_loss: false,
    },
  ]
  match @v4_render.validate_accessible_scene_state(chatter_mutant, true, true) {
    Err(@v4_render.ContractViolation(req_id="SWB4-032", detail=_)) => ()
    _ => fail("expected per-frame announcement mutant to be rejected")
  }
}

///|
test "SWB4-033: theme token contrast matrix and clipped-ring/raw-hex mutants" {
  let ok_midnight : @v4_render.ThemeStateAudit = {
    theme_name: "midnight",
    uses_semantic_tokens_only: true,
    raw_hex_count_in_components: 0,
    focus_ring_px: 2,
    focus_ring_offset_px: 2,
    focus_ring_clipped: false,
    text_contrast_ratio: 13.8,
    control_contrast_ratio: 6.2,
    disabled_contrast_ratio: 3.4,
    all_nine_states_covered: true,
  }
  assert_eq(@v4_render.validate_theme_and_interaction_states(ok_midnight), Ok(()))

  let clipped_mutant : @v4_render.ThemeStateAudit = {
    ..ok_midnight,
    focus_ring_clipped: true,
  }
  match @v4_render.validate_theme_and_interaction_states(clipped_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-033", detail=_)) => ()
    _ => fail("expected clipped focus ring mutant to be caught")
  }

  let raw_hex_mutant : @v4_render.ThemeStateAudit = {
    ..ok_midnight,
    uses_semantic_tokens_only: false,
    raw_hex_count_in_components: 1,
  }
  match @v4_render.validate_theme_and_interaction_states(raw_hex_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-033", detail=_)) => ()
    _ => fail("expected raw color mutant to be caught")
  }
}

///|
test "SWB4-034: touch hit areas >=48x48 and >=8px separation with overlap mutant" {
  let ok_targets : Array[@v4_render.TouchTargetRect] = [
    { id: "btn-play", x: 16, y: 640, width: 48, height: 48 },
    { id: "btn-prev", x: 72, y: 640, width: 48, height: 48 },
    { id: "btn-next", x: 128, y: 640, width: 48, height: 48 },
    { id: "scrubber-thumb", x: 184, y: 640, width: 48, height: 48 },
  ]
  assert_eq(@v4_render.validate_touch_hit_areas(ok_targets), Ok(()))

  // Negative control: overlapping / <8px separated compact controls.
  let overlap_mutant : Array[@v4_render.TouchTargetRect] = [
    { id: "btn-play", x: 16, y: 640, width: 48, height: 48 },
    { id: "btn-prev", x: 60, y: 640, width: 48, height: 48 },
  ]
  match @v4_render.validate_touch_hit_areas(overlap_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-034", detail=_)) => ()
    _ => fail("expected overlapping touch targets to be caught")
  }
}

///|
test "SWB4-035: responsive reading order and landscape overflow mutant" {
  let ok_phone : @v4_render.ResponsiveLayoutAudit = {
    viewport_width: 844,
    viewport_height: 390,
    horizontal_overflow_px: 0,
    dom_reading_order_ok: true,
    focus_preserved_on_resize: true,
    controls_clipped: false,
  }
  assert_eq(@v4_render.validate_responsive_reading_order(ok_phone), Ok(()))

  let overflow_mutant : @v4_render.ResponsiveLayoutAudit = {
    ..ok_phone,
    horizontal_overflow_px: 24,
  }
  match @v4_render.validate_responsive_reading_order(overflow_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-035", detail=_)) => ()
    _ => fail("expected horizontal overflow mutant to be caught")
  }
}

///|
test "SWB4-036: surface primary actions and competing-CTA/duplicate-heading mutant" {
  let ok_persuade : @v4_render.SurfaceActionAudit = {
    surface_mode: "Persuade",
    h1_count: 1,
    primary_action_count: 1,
    primary_action_label: "Open Scene",
    competing_primary_actions: false,
    duplicate_heading_banner: false,
  }
  assert_eq(@v4_render.validate_surface_primary_actions(ok_persuade), Ok(()))

  let competing_mutant : @v4_render.SurfaceActionAudit = {
    ..ok_persuade,
    primary_action_count: 2,
    competing_primary_actions: true,
  }
  match @v4_render.validate_surface_primary_actions(competing_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-036", detail=_)) => ()
    _ => fail("expected competing primary action mutant to be caught")
  }
}

///|
test "SWB4-037: production shell strict CSP, loader budget, and handwritten-renderer mutant" {
  let ok_fast : @v4_render.ProductionShellAudit = {
    flavor: @v4_render.AppFast,
    abi_admitted: true,
    strict_csp_present: true,
    has_eval_or_new_function: false,
    has_inline_script: false,
    has_inner_html: false,
    has_handwritten_renderer_js: false,
    loader_brotli_bytes: 11200,
  }
  assert_eq(@v4_render.validate_production_shell_compat(ok_fast), Ok(()))

  let handwritten_mutant : @v4_render.ProductionShellAudit = {
    ..ok_fast,
    has_handwritten_renderer_js: true,
  }
  match @v4_render.validate_production_shell_compat(handwritten_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-037", detail=_)) => ()
    _ => fail("expected handwritten renderer JS mutant to be rejected")
  }

  let inline_script_mutant : @v4_render.ProductionShellAudit = {
    ..ok_fast,
    has_inline_script: true,
  }
  match @v4_render.validate_production_shell_compat(inline_script_mutant) {
    Err(@v4_render.ContractViolation(req_id="SWB4-037", detail=_)) => ()
    _ => fail("expected inline script mutant to be rejected")
  }
}

///|
test "SWB4-038: arena ownership fencing, immutability, double-retire, and memory.grow invalidation" {
  let arena = match @v4_render.FencedStagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let view_v1 = arena.current_view()

  // Step 1: Producer leases writable slice and writes packed frame payload.
  let lease = match arena.lease_writable(0, 16, align=4) {
    Ok(l) => l
    Err(_) => fail("lease_writable failed")
  }
  assert_eq(arena.lease_state(lease.lease_id), @v4_render.ProducerWriting)
  let payload = b"0123456789abcdef"
  match arena.write_lease(lease, payload) {
    Ok(_) => ()
    Err(_) => fail("write_lease failed")
  }

  // Step 2: Publish makes slice immutable (`PublishedToConsumer`).
  let published = match arena.publish_lease(lease) {
    Ok(l) => l
    Err(_) => fail("publish_lease failed")
  }
  assert_eq(
    arena.lease_state(published.lease_id),
    @v4_render.PublishedToConsumer,
  )

  // Negative control 1: producer cannot overwrite after publish OR re-lease same range before ack.
  match arena.write_lease(published, b"fedcba9876543210") {
    Err(@v4_render.LeaseStateViolation(_)) => ()
    _ => fail("expected write-after-publish to be rejected")
  }
  match arena.lease_writable(0, 16, align=4) {
    Err(@v4_render.LeaseOverlap(_)) => ()
    _ => fail("expected overlapping lease before consumer ack to be rejected")
  }

  // Step 3: Consumer reads immutable bytes and retires lease.
  match arena.consume_and_retire(published, view_v1) {
    Ok(readback) => assert_eq(readback, payload)
    Err(_) => fail("consume_and_retire failed")
  }
  assert_eq(arena.lease_state(published.lease_id), @v4_render.Free)

  // Negative control 2: double-retire MUST be rejected!
  match arena.consume_and_retire(published, view_v1) {
    Err(@v4_render.LeaseStateViolation(_)) => ()
    _ => fail("expected double-retire to be rejected")
  }

  // Negative control 3: memory.grow MUST invalidate pre-growth views and leases!
  let lease2 = match arena.lease_writable(0, 16, align=4) {
    Ok(l) => l
    Err(_) => fail("re-lease after retire should succeed")
  }
  let _ = arena.write_lease(lease2, payload)
  let pub2 = match arena.publish_lease(lease2) {
    Ok(l) => l
    Err(_) => fail("publish lease2 failed")
  }
  let view_after_grow = arena.on_memory_grow(131072)
  assert_true(view_after_grow.view_gen > view_v1.view_gen)
  match arena.consume_and_retire(pub2, view_v1) {
    Err(@v4_render.StaleViewGeneration(_)) => ()
    _ => fail("expected stale pre-memory.grow view to be rejected")
  }
  match arena.consume_and_retire(pub2, view_after_grow) {
    Err(@v4_render.StaleViewGeneration(_)) => ()
    _ => fail("expected stale pre-memory.grow lease to be rejected")
  }

  arena.dispose()
}

///|
test "SWB4-039: exact 10-value evidence badges and timeout->passed upgrade mutant" {
  let all = @v4_render.all_evidence_verdicts()
  assert_eq(all.length(), 10)
  let shapes : Array[String] = []
  let labels : Array[String] = []
  for i = 0; i < all.length(); i = i + 1 {
    let v = all[i]
    let badge = v.canonical_badge()
    assert_eq(@v4_render.EvidenceVerdict::parse(badge.label), Some(v))
    assert_eq(
      @v4_render.validate_evidence_badge_mapping(
        badge.label,
        badge.label,
        badge.shape,
      ),
      Ok(badge),
    )
    assert_eq(shapes.contains(badge.shape), false)
    assert_eq(labels.contains(badge.label), false)
    shapes.push(badge.shape)
    labels.push(badge.label)
  }

  // Inconclusive values MUST never be pass-like.
  assert_eq(@v4_render.Timeout.is_pass_like(), false)
  assert_eq(@v4_render.Unknown.is_pass_like(), false)
  assert_eq(@v4_render.Unsupported.is_pass_like(), false)
  assert_eq(@v4_render.Cancelled.is_pass_like(), false)

  // Negative control 1: mutant upgrading "timeout" -> "passed" MUST be rejected!
  match
    @v4_render.validate_evidence_badge_mapping(
      "timeout",
      "passed",
      @v4_render.Passed.shape_name(),
    ) {
    Err(@v4_render.VerdictBadgeMismatch(expected="timeout", actual="passed")) => ()
    _ => fail("expected timeout->passed upgrade mutant to be rejected")
  }

  // Negative control 2: non-canonical verdict strings MUST be rejected!
  for bad in ["ok", "PASS", "green", "skipped", "pass"] {
    assert_eq(@v4_render.EvidenceVerdict::parse(bad), None)
    match @v4_render.validate_evidence_badge_mapping(bad, bad, "check-circle") {
      Err(@v4_render.NonCanonicalVerdict(_)) => ()
      _ => fail("expected non-canonical verdict string to be rejected")
    }
  }
}

///|
test "SWB4-040: hidden GPU resource generation enforcement and post-loss handle mutant" {
  let arena = match @v4_render.FencedStagingArena::init(capacity_bytes=65536) {
    Ok(a) => a
    Err(_) => fail("arena init failed")
  }
  let bridge = @v4_render.RenderBridge::new(initial_renderer_gen=1)

  // Acceptance 1: current-generation handle & draw command execute cleanly.
  let live_env : @v4_render.FrameEnvelope = {
    scene_revision: 3,
    frame_index: 1,
    renderer_gen: 1,
    arena_gen: arena.arena_gen(),
    view_gen: arena.view_gen(),
    spans: [
      {
        dest_buffer_id: 1,
        handle_gen: 1,
        arena_offset: 0,
        byte_len: 128,
        align: 4,
        dest_offset: 0,
      },
    ],
    draw_cmds: [
      {
        pipeline_id: 1,
        vertex_buffer_id: 1,
        index_buffer_id: 2,
        handle_gen: 1,
        element_count: 120,
        instance_count: 1,
      },
    ],
  }
  match bridge.submit_frame(live_env, arena) {
    Ok(_) => assert_eq(bridge.stats().draws_executed, 1)
    Err(_) => fail("expected current-gen draw batch to execute")
  }

  // Simulate context loss + restoration -> replacement device has higher renderer_gen.
  let _ = bridge.retire_on_context_loss()
  let new_gen = bridge.restore_device()
  assert_true(new_gen > 1)
  let mutations_before_stale = bridge.stats().device_mutations

  // Negative control 1: pre-loss draw handle submitted after restoration causes ZERO device mutations.
  let stale_draw_env : @v4_render.FrameEnvelope = {
    scene_revision: 3,
    frame_index: 2,
    renderer_gen: new_gen,
    arena_gen: arena.arena_gen(),
    view_gen: arena.view_gen(),
    spans: [],
    draw_cmds: [
      {
        pipeline_id: 1,
        vertex_buffer_id: 1,
        index_buffer_id: 2,
        handle_gen: 1,
        element_count: 120,
        instance_count: 1,
      },
    ],
  }
  match bridge.submit_frame(stale_draw_env, arena) {
    Err(@v4_render.StaleRendererGeneration(expected=_, actual=1)) => {
      assert_eq(bridge.stats().device_mutations, mutations_before_stale)
      assert_eq(bridge.stats().stale_handle_refusals, 1)
    }
    _ => fail("expected stale draw handle to be refused with zero device mutation")
  }

  // Acceptance 2 + Negative control 2: frozen v3 MockWebGL2 integration via submit_webgl2_draw_checked.
  let gl = @webgl2.MockWebGL2::new()
  let _ = @webgl2.WebGL2Port::open_context(
    gl,
    @webgl2.ContextProfile::selunecraft_v3(),
  )
  let prog_v1 = match @webgl2.WebGL2Port::create_program(gl, "vs", "fs", []) {
    Ok(h) => h
    Err(_) => fail("create_program failed")
  }
  let vao_v1 = match @webgl2.WebGL2Port::create_vao(gl) {
    Ok(h) => h
    Err(_) => fail("create_vao failed")
  }
  assert_eq(@v4_render.submit_webgl2_draw_checked(gl, prog_v1, vao_v1, 36, 1), Ok(()))

  // Lose and restore context -> old prog_v1 / vao_v1 MUST be refused before mutating WebGL2!
  gl.simulate_context_loss()
  let _ = gl.simulate_context_restore()
  let ops_before = gl.recorded_ops().length()
  match @v4_render.submit_webgl2_draw_checked(gl, prog_v1, vao_v1, 36, 1) {
    Err(@v4_render.StaleRendererGeneration(_)) =>
      assert_eq(gl.recorded_ops().length(), ops_before)
    _ => fail("expected pre-loss WebGL2 handle to be refused without mutating replacement context")
  }

  arena.dispose()
}

///|
test "V4RuntimeEvent: wire encoding matches N10 v4_browser parse_runtime_event contract" {
  let ev1 = @v4_render.BackendSelected(
    backend=@v4_render.WebGL2,
    reason="fallback_webgl2:webgpu_unavailable",
  )
  assert_eq(
    ev1.to_wire_tuple(),
    ("backend_selected", "webgl2", "fallback_webgl2:webgpu_unavailable", ""),
  )
  let ev2 = @v4_render.ContextLost(
    backend=@v4_render.WebGPU,
    reason="gpu_lost",
    retired_gen=1,
  )
  assert_eq(ev2.to_wire_tuple(), ("context_lost", "webgpu", "gpu_lost", "1"))
  let ev3 = @v4_render.HiddenSuspended(
    hidden=true,
    raf_paused=true,
    audio_suspended=true,
  )
  assert_eq(
    ev3.to_wire_tuple(),
    ("hidden_suspended", "true", "raf_paused", "audio_suspended"),
  )
  let ev4 = @v4_render.ReducedMotionChanged(
    reduced=true,
    step_mode=true,
    transition_ms=0,
  )
  assert_eq(
    ev4.to_wire_tuple(),
    ("reduced_motion_changed", "true", "Step", "0"),
  )
  let ev5 = @v4_render.RefusalRecorded(
    code="ABI_DIGEST_MISMATCH",
    reason="mismatch",
    verdict=@v4_render.Counterexample,
    revision_sha256="deadbeef",
  )
  assert_eq(
    ev5.to_wire_tuple(),
    ("refusal_recorded", "ABI_DIGEST_MISMATCH", "mismatch [deadbeef]", "counterexample"),
  )
}
