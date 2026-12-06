///|
/// Core types, Phase 0 measured decision profile, exact 10-value evidence badges
/// (`SWB4-039`), and cross-lane runtime events (`V4RuntimeEvent`) for N10 (`v4_browser`).

///|
pub const PHASE0_DECISION_SHA256 : String = "07092fdefbcb638e5963c721807c28f536ad0bae4510b14eccfbd3764701d00d"

///|
pub const PHASE0_SELECTED_BACKEND : String = "moonbit_wasm_gc"

///|
pub const PHASE0_BYTE_PRODUCER : String = "wasm_gc_exported_linear_memory_slab"

///|
pub const PHASE0_TRANSPORT_DEFAULT : String = "transfer-backed"

///|
pub const PHASE0_TRANSPORT_ISOLATED_OPT_IN : String = "shared"

///|
pub const PHASE0_UPLOAD_BATCHING : String = "single_host_frame_envelope_multi_destination_writeBuffer"

///|
pub const PHASE0_HOST_CROSSINGS_PER_FRAME : Int = 1

///|
pub const PHASE0_RELEASE_LOADER_BROTLI_LIMIT_BYTES : Int = 16384

///|
pub const V4_ABI_VERSION : Int = 4

///|
pub const V4_ABI_VERSION_STRING : String = "selune.web.v4/4"

///|
pub const V4_MAX_SPANS_PER_FRAME : Int = 256

///|
pub const V4_MAX_DRAWS_PER_FRAME : Int = 1024

///|
pub const V4_DEFAULT_SPAN_ALIGN : Int = 4

///|
#derive(Eq, Debug)
pub(all) enum WasmFlavor {
  AppFast
  AppBaseline
}

///|
pub fn WasmFlavor::label(self : WasmFlavor) -> String {
  match self {
    AppFast => "app_fast"
    AppBaseline => "app_baseline"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum TransportMode {
  TransferBacked
  SharedMemory
}

///|
pub fn TransportMode::label(self : TransportMode) -> String {
  match self {
    TransferBacked => "transfer-backed"
    SharedMemory => "shared"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct IsolationProfile {
  cross_origin_isolated : Bool
  coop_same_origin : Bool
  coep_require_corp : Bool
}

///|
pub fn IsolationProfile::isolated() -> IsolationProfile {
  {
    cross_origin_isolated: true,
    coop_same_origin: true,
    coep_require_corp: true,
  }
}

///|
pub fn IsolationProfile::default_unisolated() -> IsolationProfile {
  {
    cross_origin_isolated: false,
    coop_same_origin: false,
    coep_require_corp: false,
  }
}

///|
/// Phase 0 contract (`phase0-decision.json`): `shared` transport is admitted
/// ONLY when `crossOriginIsolated && COOP: same-origin && COEP: require-corp`.
pub fn IsolationProfile::allows_shared_transport(
  self : IsolationProfile,
) -> Bool {
  self.cross_origin_isolated &&
  self.coop_same_origin &&
  self.coep_require_corp
}

///|
#derive(Eq, Debug)
pub(all) struct Phase0Profile {
  decision_sha256 : String
  selected_backend : String
  byte_producer : String
  transport_default : TransportMode
  transport_isolated_opt_in : TransportMode
  host_crossings_per_frame : Int
  recreate_views_on_memory_grow : Bool
  release_loader_brotli_limit_bytes : Int
}

///|
pub fn Phase0Profile::pinned() -> Phase0Profile {
  {
    decision_sha256: PHASE0_DECISION_SHA256,
    selected_backend: PHASE0_SELECTED_BACKEND,
    byte_producer: PHASE0_BYTE_PRODUCER,
    transport_default: TransferBacked,
    transport_isolated_opt_in: SharedMemory,
    host_crossings_per_frame: PHASE0_HOST_CROSSINGS_PER_FRAME,
    recreate_views_on_memory_grow: true,
    release_loader_brotli_limit_bytes: PHASE0_RELEASE_LOADER_BROTLI_LIMIT_BYTES,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum RenderBackend {
  WebGPU
  WebGL2
  StaticStepView
}

///|
pub fn RenderBackend::attr_value(self : RenderBackend) -> String {
  match self {
    WebGPU => "webgpu"
    WebGL2 => "webgl2"
    StaticStepView => "static-fallback"
  }
}

///|
pub fn RenderBackend::label(self : RenderBackend) -> String {
  match self {
    WebGPU => "WebGPU"
    WebGL2 => "WebGL2"
    StaticStepView => "Static Step View"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum PlaybackMode {
  Continuous
  Step
}

///|
#derive(Eq, Debug)
pub(all) enum RecoveryAction {
  RetryGpuContext
  ContinueInStepView
}

///|
pub fn RecoveryAction::label(self : RecoveryAction) -> String {
  match self {
    RetryGpuContext => "Retry GPU Context"
    ContinueInStepView => "Continue in Step View"
  }
}

///|
/// Exact 10-value non-upgradable evidence vocabulary (`SWB4-039`).
#derive(Eq, Debug)
pub(all) enum EvidenceVerdict {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
pub fn all_evidence_verdicts() -> Array[EvidenceVerdict] {
  [
    Proved,
    Passed,
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
}

///|
pub fn EvidenceVerdict::label(self : EvidenceVerdict) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
pub fn EvidenceVerdict::parse(raw : String) -> EvidenceVerdict? {
  match raw {
    "proved" => Some(Proved)
    "passed" => Some(Passed)
    "failed" => Some(Failed)
    "disproved" => Some(Disproved)
    "counterexample" => Some(Counterexample)
    "timeout" => Some(Timeout)
    "unknown" => Some(Unknown)
    "unsupported" => Some(Unsupported)
    "cancelled" => Some(Cancelled)
    "tool-error" => Some(ToolError)
    _ => None
  }
}

///|
pub fn EvidenceVerdict::is_pass_like(self : EvidenceVerdict) -> Bool {
  match self {
    Proved | Passed => true
    _ => false
  }
}

///|
pub fn EvidenceVerdict::is_inconclusive(self : EvidenceVerdict) -> Bool {
  match self {
    Timeout | Unknown | Unsupported | Cancelled => true
    _ => false
  }
}

///|
pub fn EvidenceVerdict::is_failure(self : EvidenceVerdict) -> Bool {
  match self {
    Failed | Disproved | Counterexample | ToolError => true
    _ => false
  }
}

///|
/// Distinct graphic shape per exact verdict (`SWB4-039`) so each of the 10
/// values is distinguishable without relying on color alone.
pub fn EvidenceVerdict::shape_name(self : EvidenceVerdict) -> String {
  match self {
    Proved => "double-check-seal"
    Passed => "check-circle"
    Failed => "cross-octagon"
    Disproved => "slash-shield"
    Counterexample => "triangle-alert"
    Timeout => "clock-pause"
    Unknown => "question-diamond"
    Unsupported => "ban-hexagon"
    Cancelled => "stop-square"
    ToolError => "wrench-alert"
  }
}

///|
/// Canonical semantic role tone class for Trust-Hue Separation.
pub fn EvidenceVerdict::tone_class(self : EvidenceVerdict) -> String {
  match self {
    Proved => "jv-badge jv-badge-proved"
    Passed => "jv-badge jv-badge-passed"
    Timeout | Unknown | Unsupported | Cancelled =>
      "jv-badge jv-badge-inconclusive"
    Failed | Disproved | Counterexample | ToolError =>
      "jv-badge jv-badge-failure"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct EvidenceBadge {
  verdict : EvidenceVerdict
  label : String
  shape : String
  tone_class : String
  accessible_name : String
  is_pass_like : Bool
  is_inconclusive : Bool
  is_failure : Bool
}

///|
pub fn EvidenceVerdict::canonical_badge(self : EvidenceVerdict) -> EvidenceBadge {
  let lbl = self.label()
  {
    verdict: self,
    label: lbl,
    shape: self.shape_name(),
    tone_class: self.tone_class(),
    accessible_name: "Evidence verdict: " + lbl,
    is_pass_like: self.is_pass_like(),
    is_inconclusive: self.is_inconclusive(),
    is_failure: self.is_failure(),
  }
}

///|
/// Typed error hierarchy covering all `v4_render` refusal and validation gates.
#derive(Eq, Debug)
pub(all) enum RenderError {
  AbiVersionMismatch(expected~ : Int, actual~ : Int)
  AbiVersionStringMismatch(expected~ : String, actual~ : String)
  AbiFlavorMismatch(expected~ : String, actual~ : String)
  AbiDigestInvalidFormat(String)
  AbiDigestMismatch(expected~ : String, actual~ : String)
  AbiPayloadTampered(declared~ : String, computed~ : String)
  LoaderBudgetExceeded(actual~ : Int, limit~ : Int)
  SharedTransportRequiresIsolation
  SliceOutOfBounds(offset~ : Int, byte_len~ : Int, capacity~ : Int)
  SliceMisaligned(offset~ : Int, align~ : Int)
  ArenaError(@arena.ArenaError)
  LeaseOverlap(offset~ : Int, byte_len~ : Int)
  LeaseStateViolation(lease_id~ : Int, detail~ : String)
  StaleArenaGeneration(expected~ : Int, actual~ : Int)
  StaleViewGeneration(expected~ : Int, actual~ : Int)
  DeviceNotLive
  StaleRendererGeneration(expected~ : Int, actual~ : Int)
  EnvelopeLimitExceeded(kind~ : String, count~ : Int, limit~ : Int)
  InvalidDrawCommand(String)
  HostCrossingBoundExceeded(crossings~ : Int, frames~ : Int)
  WorkerQueueSaturated(outstanding~ : Int, limit~ : Int)
  WorkerPoolError(@worker.WorkerError)
  WebGL2Error(@webgl2.GlError)
  NonCanonicalVerdict(String)
  VerdictBadgeMismatch(expected~ : String, actual~ : String)
  ContractViolation(req_id~ : String, detail~ : String)
}

///|
/// Validates that a rendered badge faithfully reflects an exact 10-value verdict
/// without non-canonical strings or prohibited upgrades (`timeout` -> `passed`).
pub fn validate_evidence_badge_mapping(
  raw_verdict : String,
  rendered_label : String,
  rendered_shape : String,
) -> Result[EvidenceBadge, RenderError] {
  match EvidenceVerdict::parse(raw_verdict) {
    None => Err(NonCanonicalVerdict(raw_verdict))
    Some(v) => {
      let badge = v.canonical_badge()
      if rendered_label != badge.label {
        Err(VerdictBadgeMismatch(expected=badge.label, actual=rendered_label))
      } else if rendered_shape != badge.shape {
        Err(VerdictBadgeMismatch(expected=badge.shape, actual=rendered_shape))
      } else {
        Ok(badge)
      }
    }
  }
}

///|
/// Cross-lane typed runtime events exported by N03 (`v4_render`) and consumed by
/// N10 (`v4_browser`) for semantic status, focus, refusal, recovery, and suspension.
#derive(Eq, Debug)
pub(all) enum V4RuntimeEvent {
  BackendSelected(backend~ : RenderBackend, reason~ : String)
  ContextLost(backend~ : RenderBackend, reason~ : String, retired_gen~ : Int)
  ContextRestored(backend~ : RenderBackend, active_gen~ : Int)
  HiddenSuspended(hidden~ : Bool, raf_paused~ : Bool, audio_suspended~ : Bool)
  ReducedMotionChanged(reduced~ : Bool, step_mode~ : Bool, transition_ms~ : Int)
  RefusalRecorded(
    code~ : String,
    reason~ : String,
    verdict~ : EvidenceVerdict,
    revision_sha256~ : String,
  )
  FocusRestored(control_id~ : String)
  RecoveryActionSelected(action~ : RecoveryAction)
  StartupMarkRecorded(stage~ : String, elapsed_ms~ : Double)
}

///|
/// Encodes a `V4RuntimeEvent` into the normalized 4-string tuple `(kind, arg1, arg2, arg3)`
/// accepted directly by `hoskinson/jenevelle/v4_browser::parse_runtime_event`.
pub fn V4RuntimeEvent::to_wire_tuple(
  self : V4RuntimeEvent,
) -> (String, String, String, String) {
  match self {
    BackendSelected(backend~, reason~) =>
      ("backend_selected", backend.attr_value(), reason, "")
    ContextLost(backend~, reason~, retired_gen~) =>
      ("context_lost", backend.attr_value(), reason, retired_gen.to_string())
    ContextRestored(backend~, active_gen~) =>
      ("context_restored", backend.attr_value(), active_gen.to_string(), "")
    HiddenSuspended(hidden~, raf_paused~, audio_suspended~) =>
      (
        "hidden_suspended",
        if hidden { "true" } else { "false" },
        if raf_paused { "raf_paused" } else { "raf_live" },
        if audio_suspended { "audio_suspended" } else { "audio_live" },
      )
    ReducedMotionChanged(reduced~, step_mode~, transition_ms~) =>
      (
        "reduced_motion_changed",
        if reduced { "true" } else { "false" },
        if step_mode { "Step" } else { "Continuous" },
        transition_ms.to_string(),
      )
    RefusalRecorded(code~, reason~, verdict~, revision_sha256~) =>
      ("refusal_recorded", code, reason + " [" + revision_sha256 + "]", verdict.label())
    FocusRestored(control_id~) => ("focus_restored", control_id, "", "")
    RecoveryActionSelected(action~) =>
      ("recovery_action", action.label(), "", "")
    StartupMarkRecorded(stage~, elapsed_ms~) =>
      ("startup_mark", stage, elapsed_ms.to_string(), "")
  }
}
