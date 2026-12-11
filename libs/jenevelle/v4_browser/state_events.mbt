///|
/// Jenevelle v4 Browser Shell state machine, TEA messages, keyboard parity,
/// reduced-motion Step mode, hidden-page suspension, progressive startup ordering,
/// live announcement guards, and cross-lane N03 `RuntimeEvent` adapter
/// (`SWB4-025`..`SWB4-036`, `SWB4-039`).

///|
#derive(Eq, Debug)
pub(all) enum BackendKind {
  WebGPU
  WebGL2
  StaticFallback
}

///|
pub fn BackendKind::label(self : BackendKind) -> String {
  match self {
    WebGPU => "WebGPU"
    WebGL2 => "WebGL2"
    StaticFallback => "Static Fallback"
  }
}

///|
pub fn BackendKind::attr_value(self : BackendKind) -> String {
  match self {
    WebGPU => "webgpu"
    WebGL2 => "webgl2"
    StaticFallback => "static-fallback"
  }
}

///|
pub fn BackendKind::parse(raw : String) -> BackendKind {
  match raw {
    "webgpu" | "WebGPU" => WebGPU
    "webgl2" | "WebGL2" => WebGL2
    _ => StaticFallback
  }
}

///|
#derive(Eq, Debug)
pub(all) enum PlaybackMode {
  Continuous
  Step
}

///|
pub fn PlaybackMode::label(self : PlaybackMode) -> String {
  match self {
    Continuous => "Continuous"
    Step => "Step"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum SurfaceMode {
  Experience
  Operate
  Read
  Persuade
}

///|
pub fn SurfaceMode::label(self : SurfaceMode) -> String {
  match self {
    Experience => "Experience"
    Operate => "Operate"
    Read => "Read"
    Persuade => "Persuade"
  }
}

///|
pub fn SurfaceMode::route_path(self : SurfaceMode) -> String {
  match self {
    Experience => "/"
    Operate => "/operate"
    Read => "/read"
    Persuade => "/entry"
  }
}

///|
pub fn SurfaceMode::primary_action_label(self : SurfaceMode) -> String {
  match self {
    Experience => "Play Clip"
    Operate => "Validate GLB"
    Read => "Verify Provenance"
    Persuade => "Open Scene"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum StartupStage {
  FirstHtmlPaint
  ControlsHydrated
  ModuleInstantiated
  GpuContextCreated
  GlbDecoded
  SceneActivated
}

///|
pub fn StartupStage::label(self : StartupStage) -> String {
  match self {
    FirstHtmlPaint => "first_html_paint"
    ControlsHydrated => "controls_hydrated"
    ModuleInstantiated => "module_instantiated"
    GpuContextCreated => "gpu_context_created"
    GlbDecoded => "glb_decoded"
    SceneActivated => "scene_activated"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct StartupMark {
  stage : StartupStage
  elapsed_ms : Double
}

///|
/// Enforces progressive startup ordering (`SWB4-030`): heavy WasmGC, GPU, and GLB
/// work MUST begin only after `FirstHtmlPaint` and `ControlsHydrated`.
pub fn validate_startup_order(marks : Array[StartupMark]) -> Result[Unit, String] {
  let mut paint_ms : Double? = None
  let mut hydrate_ms : Double? = None
  let mut module_ms : Double? = None
  let mut gpu_ms : Double? = None
  let mut decode_ms : Double? = None
  let mut active_ms : Double? = None
  for m in marks {
    match m.stage {
      FirstHtmlPaint => paint_ms = Some(m.elapsed_ms)
      ControlsHydrated => hydrate_ms = Some(m.elapsed_ms)
      ModuleInstantiated => module_ms = Some(m.elapsed_ms)
      GpuContextCreated => gpu_ms = Some(m.elapsed_ms)
      GlbDecoded => decode_ms = Some(m.elapsed_ms)
      SceneActivated => active_ms = Some(m.elapsed_ms)
    }
  }
  let p = match paint_ms {
    Some(v) => v
    None => return Err("missing first_html_paint mark")
  }
  let h = match hydrate_ms {
    Some(v) => v
    None => return Err("missing controls_hydrated mark")
  }
  if h < p {
    return Err("controls_hydrated occurred before first_html_paint")
  }
  match module_ms {
    Some(v) =>
      if v < p || v < h {
        return Err("module_instantiated began before first_html_paint and controls_hydrated")
      }
    None => ()
  }
  match gpu_ms {
    Some(v) =>
      if v < p || v < h {
        return Err("gpu_context_created began before first_html_paint and controls_hydrated")
      }
    None => ()
  }
  match decode_ms {
    Some(v) =>
      if v < p || v < h {
        return Err("glb_decoded began before first_html_paint and controls_hydrated")
      }
    None => ()
  }
  match active_ms {
    Some(v) =>
      if v < p || v < h {
        return Err("scene_activated began before first_html_paint and controls_hydrated")
      }
    None => ()
  }
  Ok(())
}

///|
#derive(Eq, Debug)
pub(all) enum LivePriority {
  Polite
  Assertive
}

///|
#derive(Eq, Debug)
pub(all) struct LiveAnnouncement {
  priority : LivePriority
  message : String
  seq : Int
}

///|
fn contains_ascii_ci(haystack : String, needle : String) -> Bool {
  let hn = haystack.length()
  let nn = needle.length()
  if nn == 0 || nn > hn {
    return false
  }
  for i = 0; i <= hn - nn; i = i + 1 {
    let mut matched = true
    for j = 0; j < nn; j = j + 1 {
      let mut hc = haystack.code_unit_at(i + j).to_int()
      if hc >= 65 && hc <= 90 {
        hc = hc + 32
      }
      let mut nc = needle.code_unit_at(j).to_int()
      if nc >= 65 && nc <= 90 {
        nc = nc + 32
      }
      if hc != nc {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
/// Detects prohibited high-frequency per-frame telemetry inside `aria-live`
/// regions (`SWB4-032` negative control).
pub fn is_prohibited_live_chatter(message : String) -> Bool {
  contains_ascii_ci(message, "fps") ||
  contains_ascii_ci(message, "draw calls") ||
  contains_ascii_ci(message, "frame_ms=") ||
  contains_ascii_ci(message, "dt=")
}

///|
pub fn validate_live_announcement(ann : LiveAnnouncement) -> Result[Unit, String] {
  if is_prohibited_live_chatter(ann.message) {
    return Err("prohibited per-frame counter chatter in live region: " + ann.message)
  }
  Ok(())
}

///|
/// Clean cross-lane state-event adapter interface accepting N03 backend,
/// recovery, refusal, and visibility suspension events (`SWB4-025`..`SWB4-028`, `D4`, `D5`).
#derive(Eq, Debug)
pub(all) enum RuntimeEvent {
  BackendSelected(backend~ : BackendKind, reason~ : String)
  ContextLost(backend~ : BackendKind, reason~ : String)
  ContextRestored(backend~ : BackendKind)
  HiddenSuspended(hidden~ : Bool)
  RefusalRecorded(
    code~ : String,
    reason~ : String,
    verdict~ : EvidenceVerdict,
    revision_sha256~ : String,
  )
  ReducedMotionChanged(reduced~ : Bool)
  StartupMarkRecorded(stage~ : StartupStage, elapsed_ms~ : Double)
}

///|
/// Parses a normalized cross-lane runtime event record emitted by N03/JS bridges.
pub fn parse_runtime_event(
  kind : String,
  arg1 : String,
  arg2 : String,
  arg3 : String,
) -> RuntimeEvent? {
  match kind {
    "backend_selected" =>
      Some(BackendSelected(backend=BackendKind::parse(arg1), reason=arg2))
    "context_lost" =>
      Some(ContextLost(backend=BackendKind::parse(arg1), reason=arg2))
    "context_restored" =>
      Some(ContextRestored(backend=BackendKind::parse(arg1)))
    "hidden_suspended" =>
      Some(HiddenSuspended(hidden=arg1 == "true" || arg1 == "1"))
    "refusal_recorded" => {
      let v = match EvidenceVerdict::parse(arg3) {
        Some(ev) => ev
        None => Failed
      }
      Some(
        RefusalRecorded(
          code=arg1,
          reason=arg2,
          verdict=v,
          revision_sha256="stale-unverified",
        ),
      )
    }
    "reduced_motion_changed" =>
      Some(ReducedMotionChanged(reduced=arg1 == "true" || arg1 == "1"))
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct Checkpoint {
  index : Int
  frame : Int
  time_ms : Int
  label : String
  preview_url : String
  description : String
}

///|
#derive(Eq, Debug)
pub(all) struct ClipInfo {
  id : String
  label : String
  duration_ms : Int
  total_frames : Int
  route_href : String
}

///|
#derive(Eq, Debug)
pub(all) struct EvidenceRecord {
  id : String
  requirement_id : String
  verdict : EvidenceVerdict
  scope : String
}

///|
#derive(Eq, Debug)
pub(all) struct AssetRow {
  id : String
  label : String
  kind : String
  cell_state : LunarCellState
  verdict : EvidenceVerdict
}

///|
#derive(Eq, Debug)
pub(all) struct RefusalState {
  code : String
  reason : String
  verdict : EvidenceVerdict
  rejected_revision_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct CameraBookmark {
  name : String
  yaw_deg : Int
  pitch_deg : Int
  distance_cm : Int
}

///|
pub struct ShellModel {
  scene_id : String
  scene_title : String
  scene_description : String
  revision_sha256 : String
  fixture_scope : String
  surface : SurfaceMode
  theme : ThemeMode
  backend : BackendKind
  fallback_reason : String
  context_lost : Bool
  reduced_motion : Bool
  playback_mode : PlaybackMode
  playing : Bool
  raf_active : Bool
  audio_active : Bool
  document_hidden : Bool
  clips : Array[ClipInfo]
  active_clip_index : Int
  checkpoints : Array[Checkpoint]
  current_frame : Int
  current_time_ms : Int
  selected_bone : String
  bones : Array[String]
  camera_bookmark : CameraBookmark
  inspector_open : Bool
  focused_control_id : String
  tabs : @kit.TabsState
  menu : @kit.MenuState
  popover : @kit.PopoverState
  dialog : @kit.DialogState
  focus_trap : @kit.FocusTrapState
  validation_form : @kit.FormState
  asset_list : @kit.VirtualListState
  toasts : @kit.ToastQueue
  evidence : Array[EvidenceRecord]
  assets : Array[AssetRow]
  refusal : RefusalState?
  polite_live : LiveAnnouncement
  assertive_live : LiveAnnouncement
  live_seq : Int
  startup_marks : Array[StartupMark]
}

///|
pub fn ShellModel::active_clip(self : ShellModel) -> ClipInfo {
  if self.active_clip_index >= 0 && self.active_clip_index < self.clips.length() {
    self.clips[self.active_clip_index]
  } else {
    self.clips[0]
  }
}

///|
pub fn ShellModel::active_checkpoint(self : ShellModel) -> Checkpoint {
  let mut best = self.checkpoints[0]
  for cp in self.checkpoints {
    if cp.frame <= self.current_frame {
      best = cp
    }
  }
  best
}

///|
pub fn format_time_ms(ms : Int) -> String {
  let safe = if ms < 0 { 0 } else { ms }
  let total_sec = safe / 1000
  let mins = total_sec / 60
  let secs = total_sec % 60
  let millis = safe % 1000
  let mm = if mins < 10 { "0" + mins.to_string() } else { mins.to_string() }
  let ss = if secs < 10 { "0" + secs.to_string() } else { secs.to_string() }
  let mmm = if millis < 10 {
    "00" + millis.to_string()
  } else if millis < 100 {
    "0" + millis.to_string()
  } else {
    millis.to_string()
  }
  mm + ":" + ss + "." + mmm
}

///|
pub fn ShellModel::scrubber_valuetext(self : ShellModel) -> String {
  let clip = self.active_clip()
  let cp = self.active_checkpoint()
  "Frame " +
  self.current_frame.to_string() +
  " of " +
  clip.total_frames.to_string() +
  " · " +
  format_time_ms(self.current_time_ms) +
  " · " +
  cp.label
}

///|
pub fn ShellModel::spatial_transition_ms(self : ShellModel) -> Int {
  if self.reduced_motion {
    0
  } else {
    180
  }
}

///|
#derive(Eq, Debug)
pub(all) enum ShellMsg {
  TogglePlay
  StepForward
  StepBackward
  PrevKeyframe
  NextKeyframe
  ScrubFrame(Int)
  SelectClip(String)
  SelectBone(String)
  ToggleTheme
  ToggleInspector
  FocusControl(String)
  TabKey(@web.KeyPayload)
  SelectTab(Int)
  ToggleMenuPopover
  MenuKey(@web.KeyPayload)
  OpenRecoveryDialog(String)
  CloseRecoveryDialog
  DialogKey(@web.KeyPayload)
  RetryGpuContext
  ContinueStepView
  ValidateRevisionInput(String)
  SubmitValidationForm
  ScrollAssetList(Int)
  OnRuntimeEvent(RuntimeEvent)
  ClearRefusal
}

///|
fn next_polite(
  model : ShellModel,
  msg : String,
) -> (LiveAnnouncement, Int) {
  let next_seq = model.live_seq + 1
  if is_prohibited_live_chatter(msg) {
    (model.polite_live, model.live_seq)
  } else {
    ({ priority: Polite, message: msg, seq: next_seq }, next_seq)
  }
}

///|
fn next_assertive(
  model : ShellModel,
  msg : String,
) -> (LiveAnnouncement, Int) {
  let next_seq = model.live_seq + 1
  if is_prohibited_live_chatter(msg) {
    (model.assertive_live, model.live_seq)
  } else {
    ({ priority: Assertive, message: msg, seq: next_seq }, next_seq)
  }
}

///|
fn frame_to_time_ms(clip : ClipInfo, frame : Int) -> Int {
  if clip.total_frames <= 0 {
    0
  } else {
    frame * clip.duration_ms / clip.total_frames
  }
}

///|
fn clamp_frame(clip : ClipInfo, frame : Int) -> Int {
  if frame < 0 {
    0
  } else if frame > clip.total_frames {
    clip.total_frames
  } else {
    frame
  }
}

///|
fn jump_checkpoint(model : ShellModel, delta : Int) -> ShellModel {
  let cur_cp = model.active_checkpoint()
  let mut target_idx = cur_cp.index + delta
  if target_idx < 0 {
    target_idx = 0
  }
  if target_idx >= model.checkpoints.length() {
    target_idx = model.checkpoints.length() - 1
  }
  let cp = model.checkpoints[target_idx]
  let (polite, seq) = next_polite(
    model,
    "Checkpoint " + cp.label + " at frame " + cp.frame.to_string(),
  )
  {
    ..model,
    current_frame: cp.frame,
    current_time_ms: cp.time_ms,
    polite_live: polite,
    live_seq: seq,
  }
}

///|
/// Applies a cross-lane N03 `RuntimeEvent` to the shell state without dropping
/// active clip, timestamp, selected bone, camera bookmark, or focused control.
pub fn apply_runtime_event(model : ShellModel, ev : RuntimeEvent) -> ShellModel {
  match ev {
    BackendSelected(backend~, reason~) => {
      let (polite, seq) = next_polite(
        model,
        "Graphics backend switched to " + backend.label() + ": " + reason,
      )
      let is_static = backend == StaticFallback
      {
        ..model,
        backend,
        fallback_reason: if is_static { reason } else { "" },
        context_lost: false,
        playing: if is_static { false } else { model.playing },
        raf_active: if is_static || model.reduced_motion || model.document_hidden {
          false
        } else {
          model.playing
        },
        polite_live: polite,
        live_seq: seq,
      }
    }
    ContextLost(backend~, reason~) => {
      let msg = "GPU context lost (" +
        backend.label() +
        "): " +
        reason +
        ". Preserving snapshot in Static Fallback."
      let (assertive, seq) = next_assertive(model, msg)
      let _ = model.toasts.push(msg, severity=@kit.ToastSeverity::Warning)
      {
        ..model,
        backend: StaticFallback,
        fallback_reason: reason,
        context_lost: true,
        playing: false,
        raf_active: false,
        audio_active: false,
        assertive_live: assertive,
        live_seq: seq,
      }
    }
    ContextRestored(backend~) => {
      let msg = "GPU context restored on " +
        backend.label() +
        " at clip " +
        model.active_clip().label +
        ", frame " +
        model.current_frame.to_string()
      let (polite, seq) = next_polite(model, msg)
      let _ = model.toasts.push(msg, severity=@kit.ToastSeverity::Success)
      {
        ..model,
        backend,
        fallback_reason: "",
        context_lost: false,
        polite_live: polite,
        live_seq: seq,
      }
    }
    HiddenSuspended(hidden~) => {
      if hidden {
        {
          ..model,
          document_hidden: true,
          raf_active: false,
          audio_active: false,
        }
      } else {
        let resume_live = model.playing &&
          !model.reduced_motion &&
          !model.context_lost &&
          model.backend != StaticFallback
        {
          ..model,
          document_hidden: false,
          raf_active: resume_live,
          audio_active: resume_live,
        }
      }
    }
    RefusalRecorded(code~, reason~, verdict~, revision_sha256~) => {
      let canonical_verdict = if verdict.is_failure() {
        verdict
      } else {
        Failed
      }
      let msg = "Asset refused [" +
        canonical_verdict.label() +
        "] " +
        code +
        ": " +
        reason
      let (assertive, seq) = next_assertive(model, msg)
      let _ = model.toasts.push(msg, severity=@kit.ToastSeverity::Error)
      // Keep active scene revision intact; do NOT activate refused revision.
      {
        ..model,
        playing: false,
        raf_active: false,
        audio_active: false,
        refusal: Some({
          code,
          reason,
          verdict: canonical_verdict,
          rejected_revision_sha256: revision_sha256,
        }),
        assertive_live: assertive,
        live_seq: seq,
      }
    }
    ReducedMotionChanged(reduced~) => {
      if reduced {
        let (polite, seq) = next_polite(
          model,
          "Reduced motion active: deterministic Step mode enabled",
        )
        {
          ..model,
          reduced_motion: true,
          playback_mode: Step,
          playing: false,
          raf_active: false,
          audio_active: false,
          polite_live: polite,
          live_seq: seq,
        }
      } else {
        let (polite, seq) = next_polite(
          model,
          "Standard motion active: Continuous playback available",
        )
        {
          ..model,
          reduced_motion: false,
          playback_mode: Continuous,
          polite_live: polite,
          live_seq: seq,
        }
      }
    }
    StartupMarkRecorded(stage~, elapsed_ms~) => {
      let next_marks = model.startup_marks.copy()
      next_marks.push({ stage, elapsed_ms })
      { ..model, startup_marks: next_marks }
    }
  }
}

///|
/// Pure TEA update function driving the Jenevelle v4 Browser Shell.
pub fn update_shell(
  model : ShellModel,
  msg : ShellMsg,
) -> (ShellModel, Array[@web.Command[ShellMsg]]) {
  match msg {
    TogglePlay =>
      if model.reduced_motion || model.playback_mode == Step {
        // Under reduced motion / Step mode, primary button advances one deterministic step.
        update_shell(model, StepForward)
      } else if model.refusal is Some(_) || model.backend == StaticFallback {
        (model, [])
      } else {
        let next_playing = !model.playing
        let active_now = next_playing && !model.document_hidden
        let (polite, seq) = next_polite(
          model,
          if next_playing {
            "Playback started on " + model.active_clip().label
          } else {
            "Playback paused at frame " + model.current_frame.to_string()
          },
        )
        (
          {
            ..model,
            playing: next_playing,
            raf_active: active_now,
            audio_active: active_now,
            polite_live: polite,
            live_seq: seq,
          },
          [],
        )
      }
    StepForward => {
      let clip = model.active_clip()
      let prev_cp = model.active_checkpoint()
      let nf = clamp_frame(clip, model.current_frame + 1)
      let nt = frame_to_time_ms(clip, nf)
      let next_m = { ..model, current_frame: nf, current_time_ms: nt }
      let next_cp = next_m.active_checkpoint()
      if next_cp.index != prev_cp.index {
        let (polite, seq) = next_polite(
          next_m,
          "Checkpoint " + next_cp.label + " at frame " + next_cp.frame.to_string(),
        )
        ({ ..next_m, polite_live: polite, live_seq: seq }, [])
      } else {
        (next_m, [])
      }
    }
    StepBackward => {
      let clip = model.active_clip()
      let prev_cp = model.active_checkpoint()
      let nf = clamp_frame(clip, model.current_frame - 1)
      let nt = frame_to_time_ms(clip, nf)
      let next_m = { ..model, current_frame: nf, current_time_ms: nt }
      let next_cp = next_m.active_checkpoint()
      if next_cp.index != prev_cp.index {
        let (polite, seq) = next_polite(
          next_m,
          "Checkpoint " + next_cp.label + " at frame " + next_cp.frame.to_string(),
        )
        ({ ..next_m, polite_live: polite, live_seq: seq }, [])
      } else {
        (next_m, [])
      }
    }
    PrevKeyframe => (jump_checkpoint(model, -1), [])
    NextKeyframe => (jump_checkpoint(model, 1), [])
    ScrubFrame(target_frame) => {
      let clip = model.active_clip()
      let prev_cp = model.active_checkpoint()
      let nf = clamp_frame(clip, target_frame)
      let nt = frame_to_time_ms(clip, nf)
      let next_m = { ..model, current_frame: nf, current_time_ms: nt }
      let next_cp = next_m.active_checkpoint()
      if next_cp.index != prev_cp.index {
        let (polite, seq) = next_polite(
          next_m,
          "Checkpoint " + next_cp.label + " at frame " + next_cp.frame.to_string(),
        )
        ({ ..next_m, polite_live: polite, live_seq: seq }, [])
      } else {
        (next_m, [])
      }
    }
    SelectClip(clip_id) => {
      let mut found = model.active_clip_index
      for i = 0; i < model.clips.length(); i = i + 1 {
        if model.clips[i].id == clip_id {
          found = i
          break
        }
      }
      let clip = model.clips[found]
      let (polite, seq) = next_polite(model, "Active clip changed to " + clip.label)
      (
        {
          ..model,
          active_clip_index: found,
          current_frame: 0,
          current_time_ms: 0,
          polite_live: polite,
          live_seq: seq,
        },
        [],
      )
    }
    SelectBone(bone) => {
      let (polite, seq) = next_polite(model, "Selected rig bone " + bone)
      ({ ..model, selected_bone: bone, polite_live: polite, live_seq: seq }, [])
    }
    ToggleTheme => {
      let next_theme = model.theme.toggle()
      let (polite, seq) = next_polite(
        model,
        "Theme changed to " + next_theme.display_label(),
      )
      // Preserve focused_control_id across theme changes (`SWB4-035`)
      ({ ..model, theme: next_theme, polite_live: polite, live_seq: seq }, [])
    }
    ToggleInspector => {
      // Preserve focused_control_id across inspector collapse/expand (`SWB4-035`)
      ({ ..model, inspector_open: !model.inspector_open }, [])
    }
    FocusControl(id) => ({ ..model, focused_control_id: id }, [])
    TabKey(kp) => {
      let tr = model.tabs.handle_key(kp)
      let next_focus = match tr.focus_tab_id {
        Some(id) => id
        None => model.focused_control_id
      }
      ({ ..model, tabs: tr.state, focused_control_id: next_focus }, [tr.focus_command()])
    }
    SelectTab(idx) => {
      let tr = model.tabs.select(idx)
      let next_focus = match tr.focus_tab_id {
        Some(id) => id
        None => model.focused_control_id
      }
      ({ ..model, tabs: tr.state, focused_control_id: next_focus }, [tr.focus_command()])
    }
    ToggleMenuPopover => {
      let next_pop = model.popover.toggle()
      let next_menu = @kit.MenuState::new(
        model.menu.id,
        model.menu.items,
        open=next_pop.is_open(),
      )
      ({ ..model, popover: next_pop, menu: next_menu }, [])
    }
    MenuKey(kp) => {
      let (next_menu, outcome) = model.menu.handle_key(kp)
      match outcome {
        @kit.MenuOutcome::Dismissed => {
          let next_pop = model.popover.close_popover()
          (
            {
              ..model,
              popover: next_pop,
              menu: next_menu,
              focused_control_id: model.popover.trigger_id,
            },
            [@web.Command::Focus(model.popover.trigger_id)],
          )
        }
        @kit.MenuOutcome::Activated(item_id~, ..) => {
          let next_pop = model.popover.close_popover()
          let closed_m = {
            ..model,
            popover: next_pop,
            menu: @kit.MenuState::new(model.menu.id, model.menu.items, open=false),
            focused_control_id: model.popover.trigger_id,
          }
          match item_id {
            "menu-switch-webgl2" =>
              (
                apply_runtime_event(
                  closed_m,
                  BackendSelected(
                    backend=WebGL2,
                    reason="User selected WebGL2 fallback",
                  ),
                ),
                [],
              )
            "menu-toggle-step" =>
              (
                apply_runtime_event(
                  closed_m,
                  ReducedMotionChanged(reduced=!closed_m.reduced_motion),
                ),
                [],
              )
            "menu-sim-loss" =>
              (
                apply_runtime_event(
                  closed_m,
                  ContextLost(
                    backend=closed_m.backend,
                    reason="Simulated GPU context loss",
                  ),
                ),
                [],
              )
            "menu-open-dialog" =>
              update_shell(closed_m, OpenRecoveryDialog(closed_m.popover.trigger_id))
            _ => (closed_m, [])
          }
        }
        _ => ({ ..model, menu: next_menu }, [])
      }
    }
    OpenRecoveryDialog(opener_id) => {
      let dtr = model.dialog.open_dialog(opener_ref=Some(opener_id))
      let ftr = model.focus_trap.activate(previous_focus_id=Some(opener_id))
      let next_focus = match dtr.focus_target {
        Some(id) => id
        None =>
          match ftr.next_focus_id {
            Some(id) => id
            None => opener_id
          }
      }
      (
        {
          ..model,
          dialog: dtr.state,
          focus_trap: ftr.state,
          focused_control_id: next_focus,
        },
        [dtr.focus_command()],
      )
    }
    CloseRecoveryDialog => {
      let dtr = model.dialog.close_dialog()
      let ftr = model.focus_trap.deactivate()
      let restore_id = match dtr.focus_target {
        Some(id) => id
        None =>
          match ftr.next_focus_id {
            Some(id) => id
            None => model.focused_control_id
          }
      }
      (
        {
          ..model,
          dialog: dtr.state,
          focus_trap: ftr.state,
          focused_control_id: restore_id,
        },
        [@web.Command::Focus(restore_id)],
      )
    }
    DialogKey(kp) => {
      if kp.key == "Escape" {
        update_shell(model, CloseRecoveryDialog)
      } else {
        let ftr = model.focus_trap.handle_key(
          kp,
          active_element_id=Some(model.focused_control_id),
        )
        let next_focus = match ftr.next_focus_id {
          Some(id) => id
          None => model.focused_control_id
        }
        (
          { ..model, focus_trap: ftr.state, focused_control_id: next_focus },
          [ftr.focus_command()],
        )
      }
    }
    RetryGpuContext =>
      (apply_runtime_event(model, ContextRestored(backend=WebGL2)), [])
    ContinueStepView => {
      let m1 = apply_runtime_event(model, ReducedMotionChanged(reduced=true))
      (m1, [])
    }
    ValidateRevisionInput(val) => {
      let _ = model.validation_form.set_value("revision_digest", val)
      let _ = model.validation_form.set_touched("revision_digest")
      (model, [])
    }
    SubmitValidationForm => {
      let validators : Map[String, (String) -> @kit.FormFieldError?] = Map([])
      validators["revision_digest"] = fn(v : String) {
        if v.length() != 64 {
          Some(
            @kit.FormFieldError::new(
              "revision_digest",
              "invalid_sha256_len",
              "Revision digest must be a 64-character lowercase SHA-256 hex string.",
            ),
          )
        } else if v != model.revision_sha256 {
          Some(
            @kit.FormFieldError::new(
              "revision_digest",
              "stale_revision",
              "Digest does not match active pinned scene revision; hot reload refused.",
            ),
          )
        } else {
          None
        }
      }
      let outcome = model.validation_form.submit(validators)
      if !outcome.valid {
        let reason = if outcome.errors.length() > 0 {
          outcome.errors[0].message
        } else {
          "Validation refused"
        }
        let m_ref = apply_runtime_event(
          model,
          RefusalRecorded(
            code="STALE_OR_MALFORMED_REVISION",
            reason~,
            verdict=Counterexample,
            revision_sha256=model.validation_form.value("revision_digest"),
          ),
        )
        (m_ref, [outcome.focus_command()])
      } else {
        let (polite, seq) = next_polite(
          model,
          "Revision digest verified against active pinned fixture",
        )
        ({ ..model, refusal: None, polite_live: polite, live_seq: seq }, [])
      }
    }
    ScrollAssetList(offset_px) => {
      let next_vl = model.asset_list.scroll_to_offset(offset_px)
      ({ ..model, asset_list: next_vl }, [])
    }
    OnRuntimeEvent(ev) => (apply_runtime_event(model, ev), [])
    ClearRefusal => ({ ..model, refusal: None }, [])
  }
}
