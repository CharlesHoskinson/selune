///|
/// Ordered renderer backend fallback (`SWB4-025`), GPU context recovery with
/// TEA playback snapshot preservation & handle retirement (`SWB4-026`, `SWB4-040`),
/// hidden-page suspension (`SWB4-027`), and reduced-motion Step mode (`SWB4-028`).
/// Reuses frozen v3 `@webgl2.BrowserWebGL2Port`, `@webaudio.WebAudioMixer`, and
/// dual-prelude proved `@v4_proofs.v4_backend_select`.

///|
#derive(Eq, Debug)
pub(all) struct BackendAvailability {
  webgpu_available : Bool
  webgpu_reason : String
  webgl2_available : Bool
  webgl2_reason : String
}

///|
pub fn BackendAvailability::all_available() -> BackendAvailability {
  {
    webgpu_available: true,
    webgpu_reason: "ok",
    webgl2_available: true,
    webgl2_reason: "ok",
  }
}

///|
pub fn BackendAvailability::webgl2_only(reason? : String = "webgpu_adapter_unavailable") -> BackendAvailability {
  {
    webgpu_available: false,
    webgpu_reason: reason,
    webgl2_available: true,
    webgl2_reason: "ok",
  }
}

///|
pub fn BackendAvailability::none_available(
  webgpu_reason? : String = "webgpu_adapter_unavailable",
  webgl2_reason? : String = "webgl2_context_unavailable",
) -> BackendAvailability {
  {
    webgpu_available: false,
    webgpu_reason,
    webgl2_available: false,
    webgl2_reason,
  }
}

///|
/// Exported pure predicate (for N04 formal alignment, `SWB4-025`):
/// Ordered selection `1 = WebGPU`, `2 = WebGL2 (BrowserWebGL2Port)`, `3 = StaticStepView`.
/// Delegates directly to dual-prelude proved `@v4_proofs.v4_backend_select`.
pub fn select_render_backend_code(
  webgpu_avail : Bool,
  webgl2_avail : Bool,
) -> Int {
  @v4_proofs.v4_backend_select(
    if webgpu_avail { 1 } else { 0 },
    if webgl2_avail { 1 } else { 0 },
  )
}

///|
/// Selects the first available backend in strict order `WebGPU -> BrowserWebGL2Port -> StaticStepView`
/// and returns `(selected_backend, explicit_reason)`.
pub fn select_render_backend(
  avail : BackendAvailability,
) -> (RenderBackend, String) {
  let code = select_render_backend_code(
    avail.webgpu_available,
    avail.webgl2_available,
  )
  if code == 1 {
    (WebGPU, "preferred_webgpu_active")
  } else if code == 2 {
    (WebGL2, "fallback_webgl2:" + avail.webgpu_reason)
  } else {
    (
      StaticStepView,
      "static_step_fallback:" +
      avail.webgpu_reason +
      ";" +
      avail.webgl2_reason,
    )
  }
}

///|
/// Preserved TEA playback snapshot across context loss, fallback, hidden suspension,
/// and recovery (`SWB4-026`, `SWB4-027`).
#derive(Eq, Debug)
pub(all) struct TeaPlaybackSnapshot {
  scene_revision : Int
  clip_id : String
  timestamp_ms : Int
  frame_index : Int
  selected_object : String
  camera_bookmark : String
  visible_focus : String
}

///|
pub fn TeaPlaybackSnapshot::pinned_default() -> TeaPlaybackSnapshot {
  {
    scene_revision: 1,
    clip_id: "hero_walk_cycle",
    timestamp_ms: 416,
    frame_index: 10,
    selected_object: "bone_spine_02",
    camera_bookmark: "three_quarter_hero",
    visible_focus: "timeline-scrubber",
  }
}

///|
/// Pure runtime controller coordinating backend selection (`SWB4-025`), context
/// loss & recovery (`SWB4-026`, `SWB4-040`), hidden-page suspension (`SWB4-027`),
/// reduced-motion Step mode (`SWB4-028`), and typed `V4RuntimeEvent` emission for N10.
pub struct RenderRuntimeController {
  mut backend : RenderBackend
  mut fallback_reason : String
  mut renderer_gen : Int
  mut device_live : Bool
  mut context_lost : Bool
  mut recovery_prompt_visible : Bool
  mut snapshot : TeaPlaybackSnapshot
  mut reduced_motion : Bool
  mut playback_mode : PlaybackMode
  mut spatial_transition_ms : Int
  mut playing : Bool
  mut document_hidden : Bool
  mut raf_scheduled : Bool
  mut audio_active : Bool
  frames_advanced_while_hidden : Int
  frames_advanced_under_reduced_motion : Int
  webgl2_port : @webgl2.BrowserWebGL2Port?
  bridge : RenderBridge
  events : Array[V4RuntimeEvent]
}

///|
/// Starts the runtime controller, reading `prefers-reduced-motion: reduce` BEFORE
/// starting any render loop (`SWB4-028`) and selecting the ordered backend (`SWB4-025`).
/// When `webgl2_port` is supplied, WebGL2 fallback integrates with frozen v3 `BrowserWebGL2Port`.
pub fn RenderRuntimeController::start(
  avail : BackendAvailability,
  initial_snapshot : TeaPlaybackSnapshot,
  reduced_motion : Bool,
  autoplay_requested? : Bool = true,
  webgl2_port? : @webgl2.BrowserWebGL2Port? = None,
) -> RenderRuntimeController {
  let effective_avail : BackendAvailability = match webgl2_port {
    Some(port) =>
      if avail.webgl2_available && @webgl2.WebGL2Port::is_context_lost(port) {
        {
          webgpu_available: avail.webgpu_available,
          webgpu_reason: avail.webgpu_reason,
          webgl2_available: false,
          webgl2_reason: "browser_webgl2_port_context_lost",
        }
      } else {
        avail
      }
    None => avail
  }
  let (backend, reason) = select_render_backend(effective_avail)
  let device_live = match backend {
    WebGPU | WebGL2 => true
    StaticStepView => false
  }
  // SWB4-028: obey reduced motion BEFORE starting the render loop.
  let playback_mode : PlaybackMode = if reduced_motion || !device_live {
    Step
  } else {
    Continuous
  }
  let spatial_transition_ms = if reduced_motion { 0 } else { 180 }
  let playing = if reduced_motion || !device_live {
    false
  } else {
    autoplay_requested
  }
  let raf_scheduled = playing && device_live && !reduced_motion
  let events : Array[V4RuntimeEvent] = [
    BackendSelected(backend~, reason~),
  ]
  if reduced_motion {
    events.push(
      ReducedMotionChanged(reduced=true, step_mode=true, transition_ms=0),
    )
  }
  {
    backend,
    fallback_reason: reason,
    renderer_gen: 1,
    device_live,
    context_lost: false,
    recovery_prompt_visible: false,
    snapshot: initial_snapshot,
    reduced_motion,
    playback_mode,
    spatial_transition_ms,
    playing,
    document_hidden: false,
    raf_scheduled,
    audio_active: playing,
    frames_advanced_while_hidden: 0,
    frames_advanced_under_reduced_motion: 0,
    webgl2_port,
    bridge: RenderBridge::new(initial_renderer_gen=1),
    events,
  }
}

///|
pub fn RenderRuntimeController::backend(
  self : RenderRuntimeController,
) -> RenderBackend {
  self.backend
}

///|
pub fn RenderRuntimeController::fallback_reason(
  self : RenderRuntimeController,
) -> String {
  self.fallback_reason
}

///|
pub fn RenderRuntimeController::renderer_gen(
  self : RenderRuntimeController,
) -> Int {
  self.renderer_gen
}

///|
pub fn RenderRuntimeController::is_device_live(
  self : RenderRuntimeController,
) -> Bool {
  self.device_live
}

///|
pub fn RenderRuntimeController::is_context_lost(
  self : RenderRuntimeController,
) -> Bool {
  self.context_lost
}

///|
pub fn RenderRuntimeController::is_recovery_prompt_visible(
  self : RenderRuntimeController,
) -> Bool {
  self.recovery_prompt_visible
}

///|
pub fn RenderRuntimeController::snapshot(
  self : RenderRuntimeController,
) -> TeaPlaybackSnapshot {
  self.snapshot
}

///|
pub fn RenderRuntimeController::is_reduced_motion(
  self : RenderRuntimeController,
) -> Bool {
  self.reduced_motion
}

///|
pub fn RenderRuntimeController::playback_mode(
  self : RenderRuntimeController,
) -> PlaybackMode {
  self.playback_mode
}

///|
pub fn RenderRuntimeController::spatial_transition_ms(
  self : RenderRuntimeController,
) -> Int {
  self.spatial_transition_ms
}

///|
pub fn RenderRuntimeController::is_playing(
  self : RenderRuntimeController,
) -> Bool {
  self.playing
}

///|
pub fn RenderRuntimeController::is_document_hidden(
  self : RenderRuntimeController,
) -> Bool {
  self.document_hidden
}

///|
pub fn RenderRuntimeController::is_raf_scheduled(
  self : RenderRuntimeController,
) -> Bool {
  self.raf_scheduled
}

///|
pub fn RenderRuntimeController::is_audio_active(
  self : RenderRuntimeController,
) -> Bool {
  self.audio_active
}

///|
pub fn RenderRuntimeController::bridge(
  self : RenderRuntimeController,
) -> RenderBridge {
  self.bridge
}

///|
pub fn RenderRuntimeController::events(
  self : RenderRuntimeController,
) -> Array[V4RuntimeEvent] {
  self.events
}

///|
pub fn RenderRuntimeController::frames_advanced_while_hidden(
  self : RenderRuntimeController,
) -> Int {
  self.frames_advanced_while_hidden
}

///|
pub fn RenderRuntimeController::frames_advanced_under_reduced_motion(
  self : RenderRuntimeController,
) -> Int {
  self.frames_advanced_under_reduced_motion
}

///|
/// Handles GPU device/context loss (`SWB4-026`, `SWB4-040`):
/// - Switches display to static checkpoint (`StaticStepView`)
/// - Retires ALL previous renderer generation handles by advancing `renderer_gen`
/// - Preserves full TEA snapshot `(scene_revision, clip_id, timestamp_ms, frame_index, selected_object, camera_bookmark, visible_focus)`
/// - Exposes recovery choices (`Retry GPU Context` / `Continue in Step View`)
/// - Emits typed `V4RuntimeEvent::ContextLost`
pub fn RenderRuntimeController::on_context_loss(
  self : RenderRuntimeController,
  reason : String,
  arena? : FencedStagingArena? = None,
) -> Int {
  let lost_backend = self.backend
  let retired_gen = self.renderer_gen
  match self.webgl2_port {
    Some(port) => port.on_context_lost()
    None => ()
  }
  match arena {
    Some(a) => {
      let _ = a.on_context_loss()
    }
    None => ()
  }
  let next_gen = self.bridge.retire_on_context_loss()
  self.renderer_gen = next_gen
  self.device_live = false
  self.context_lost = true
  self.recovery_prompt_visible = true
  self.backend = StaticStepView
  self.fallback_reason = "context_lost:" + reason
  self.raf_scheduled = false
  self.events.push(
    ContextLost(backend=lost_backend, reason~, retired_gen~),
  )
  next_gen
}

///|
/// Handles the user's explicit recovery choice (`SWB4-026`):
/// - `RetryGpuContext`: re-probes backend availability, restores on a fresh
///   `renderer_gen`, keeps prior TEA snapshot verbatim, and restores focus.
/// - `ContinueInStepView`: stays on static keyframe Step view with prior snapshot
///   and visible focus intact.
pub fn RenderRuntimeController::on_recovery_action(
  self : RenderRuntimeController,
  action : RecoveryAction,
  avail : BackendAvailability,
) -> RenderBackend {
  self.events.push(RecoveryActionSelected(action~))
  match action {
    ContinueInStepView => {
      self.backend = StaticStepView
      self.playback_mode = Step
      self.playing = false
      self.raf_scheduled = false
      self.device_live = false
      self.context_lost = false
      self.recovery_prompt_visible = false
      self.fallback_reason = "user_selected_step_view"
      self.events.push(
        BackendSelected(
          backend=StaticStepView,
          reason="user_selected_step_view",
        ),
      )
      self.events.push(FocusRestored(control_id=self.snapshot.visible_focus))
      StaticStepView
    }
    RetryGpuContext => {
      let (selected, reason) = select_render_backend(avail)
      match selected {
        WebGPU | WebGL2 => {
          match self.webgl2_port {
            Some(port) => {
              let _ = port.on_context_restored()
            }
            None => ()
          }
          let restored_gen = self.bridge.restore_device()
          self.renderer_gen = restored_gen
          self.backend = selected
          self.fallback_reason = reason
          self.device_live = true
          self.context_lost = false
          self.recovery_prompt_visible = false
          self.raf_scheduled = self.playing &&
            !self.document_hidden &&
            !self.reduced_motion
          self.events.push(
            ContextRestored(backend=selected, active_gen=restored_gen),
          )
          self.events.push(FocusRestored(control_id=self.snapshot.visible_focus))
          selected
        }
        StaticStepView => {
          self.backend = StaticStepView
          self.fallback_reason = reason
          self.device_live = false
          self.context_lost = true
          self.recovery_prompt_visible = true
          self.raf_scheduled = false
          self.events.push(BackendSelected(backend=StaticStepView, reason~))
          StaticStepView
        }
      }
    }
  }
}

///|
/// Handles `document.visibilitychange` (`SWB4-027`):
/// Pauses `requestAnimationFrame` scheduling AND suspends frozen v3 `@webaudio.WebAudioMixer`
/// whenever the document becomes hidden, retaining the playback snapshot verbatim.
/// Resumes cleanly when visible again.
pub fn[P : @webaudio.WebAudioPort] RenderRuntimeController::on_visibility_change(
  self : RenderRuntimeController,
  hidden : Bool,
  mixer : @webaudio.WebAudioMixer[P],
) -> Unit {
  self.document_hidden = hidden
  if hidden {
    self.raf_scheduled = false
    self.audio_active = false
    mixer.suspend(fn(_res) { () })
    self.events.push(
      HiddenSuspended(hidden=true, raf_paused=true, audio_suspended=true),
    )
  } else {
    let can_run = self.playing && self.device_live && !self.reduced_motion
    self.raf_scheduled = can_run
    if can_run {
      mixer.unlock_with_gesture(true, fn(res) {
        match res {
          Ok(@webaudio.Running) => self.audio_active = true
          _ => ()
        }
      })
    }
    self.events.push(
      HiddenSuspended(
        hidden=false,
        raf_paused=!self.raf_scheduled,
        audio_suspended=!self.audio_active,
      ),
    )
  }
}

///|
/// Dynamically updates `prefers-reduced-motion: reduce` (`SWB4-028`).
/// Immediately enforces Step mode, 0ms spatial transitions, and stops autoplay/drift.
pub fn RenderRuntimeController::set_reduced_motion(
  self : RenderRuntimeController,
  reduced : Bool,
) -> Unit {
  self.reduced_motion = reduced
  if reduced {
    self.playback_mode = Step
    self.spatial_transition_ms = 0
    self.playing = false
    self.raf_scheduled = false
    self.events.push(
      ReducedMotionChanged(reduced=true, step_mode=true, transition_ms=0),
    )
  } else {
    self.spatial_transition_ms = 180
    if self.device_live {
      self.playback_mode = Continuous
    }
    self.events.push(
      ReducedMotionChanged(
        reduced=false,
        step_mode=self.playback_mode == Step,
        transition_ms=180,
      ),
    )
  }
}

///|
/// Advances one continuous playback tick ONLY when visible, live, playing, and
/// NOT in reduced-motion Step mode (`SWB4-027`, `SWB4-028`).
pub fn RenderRuntimeController::tick_animation_frame(
  self : RenderRuntimeController,
  dt_ms : Int,
) -> Bool {
  if self.document_hidden ||
    self.reduced_motion ||
    self.playback_mode == Step ||
    !self.playing ||
    !self.raf_scheduled ||
    !self.device_live ||
    dt_ms <= 0 {
    return false
  }
  self.snapshot = {
    scene_revision: self.snapshot.scene_revision,
    clip_id: self.snapshot.clip_id,
    timestamp_ms: self.snapshot.timestamp_ms + dt_ms,
    frame_index: self.snapshot.frame_index + 1,
    selected_object: self.snapshot.selected_object,
    camera_bookmark: self.snapshot.camera_bookmark,
    visible_focus: self.snapshot.visible_focus,
  }
  true
}

///|
/// Explicit user step action allowed in deterministic Step mode (`SWB4-028`).
pub fn RenderRuntimeController::step_frame_explicit(
  self : RenderRuntimeController,
  delta_frames : Int,
  frame_step_ms? : Int = 16,
) -> TeaPlaybackSnapshot {
  let next_frame = if self.snapshot.frame_index + delta_frames < 0 {
    0
  } else {
    self.snapshot.frame_index + delta_frames
  }
  let next_ms = next_frame * frame_step_ms
  self.snapshot = {
    scene_revision: self.snapshot.scene_revision,
    clip_id: self.snapshot.clip_id,
    timestamp_ms: next_ms,
    frame_index: next_frame,
    selected_object: self.snapshot.selected_object,
    camera_bookmark: self.snapshot.camera_bookmark,
    visible_focus: self.snapshot.visible_focus,
  }
  self.snapshot
}

///|
/// Submits a frame envelope through the controller's generation-checked `RenderBridge`
/// (`SWB4-023`, `SWB4-040`).
pub fn RenderRuntimeController::submit_frame(
  self : RenderRuntimeController,
  envelope : FrameEnvelope,
  arena : FencedStagingArena,
) -> Result[HostUploadBatch, RenderError] {
  self.bridge.submit_frame(envelope, arena)
}

///|
/// Negative-control verifier (`SWB4-026`): detects a context-loss mutant that
/// clears TEA snapshot fields or accepts a pre-loss GPU handle.
pub fn verify_recovery_integrity(
  before : TeaPlaybackSnapshot,
  after : TeaPlaybackSnapshot,
  pre_loss_handle_admitted : Bool,
) -> Result[Unit, RenderError] {
  if before != after {
    return Err(
      ContractViolation(
        req_id="SWB4-026",
        detail="context loss mutated or cleared TEA playback snapshot",
      ),
    )
  }
  if pre_loss_handle_admitted {
    return Err(
      ContractViolation(
        req_id="SWB4-026",
        detail="stale pre-loss GPU handle was erroneously admitted after context loss",
      ),
    )
  }
  Ok(())
}

///|
/// Negative-control verifier (`SWB4-027`): detects a hidden-page listener mutant
/// that leaves either rAF scheduling or audio active while `document_hidden == true`.
pub fn verify_hidden_suspension(
  document_hidden : Bool,
  raf_scheduled : Bool,
  audio_active : Bool,
  work_ticks_while_hidden : Int,
) -> Result[Unit, RenderError] {
  if document_hidden && (raf_scheduled || audio_active || work_ticks_while_hidden > 0) {
    return Err(
      ContractViolation(
        req_id="SWB4-027",
        detail="scheduler or audio activity continued while document was hidden",
      ),
    )
  }
  Ok(())
}

///|
/// Negative-control verifier (`SWB4-028`): detects an autoplay or non-zero spatial
/// spring-transition mutant under `prefers-reduced-motion: reduce`.
pub fn verify_reduced_motion_contract(
  reduced_motion : Bool,
  mode : PlaybackMode,
  spatial_transition_ms : Int,
  auto_clock_advances : Int,
  idle_drift_detected : Bool,
) -> Result[Unit, RenderError] {
  if reduced_motion {
    if mode != Step {
      return Err(
        ContractViolation(
          req_id="SWB4-028",
          detail="reduced motion did not lock playback to Step mode",
        ),
      )
    }
    if spatial_transition_ms != 0 {
      return Err(
        ContractViolation(
          req_id="SWB4-028",
          detail="spatial transition duration non-zero under reduced motion",
        ),
      )
    }
    if auto_clock_advances > 0 || idle_drift_detected {
      return Err(
        ContractViolation(
          req_id="SWB4-028",
          detail="autoplay clock advance or idle drift detected under reduced motion",
        ),
      )
    }
  }
  Ok(())
}
