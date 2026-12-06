///|
/// Core domain types, exact 10-value evidence verdict vocabulary, and typed
/// refusal errors for Jenevelle v4 capture and motion review (`SWB4-121..127`).

///|
/// Exact 10-value verification verdict vocabulary (non-upgradable L0-L3 lattice).
#derive(Eq, Debug)
pub(all) enum Verdict {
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
pub fn Verdict::to_wire_string(self : Verdict) -> String {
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
pub fn Verdict::from_wire_string(s : String) -> Verdict? {
  match s {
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
pub fn Verdict::to_code(self : Verdict) -> Int {
  match self {
    Proved => 0
    Passed => 1
    Failed => 2
    Disproved => 3
    Counterexample => 4
    Timeout => 5
    Unknown => 6
    Unsupported => 7
    Cancelled => 8
    ToolError => 9
  }
}

///|
pub fn Verdict::from_code(code : Int) -> Verdict? {
  match code {
    0 => Some(Proved)
    1 => Some(Passed)
    2 => Some(Failed)
    3 => Some(Disproved)
    4 => Some(Counterexample)
    5 => Some(Timeout)
    6 => Some(Unknown)
    7 => Some(Unsupported)
    8 => Some(Cancelled)
    9 => Some(ToolError)
    _ => None
  }
}

///|
/// True strictly for `Proved` or `Passed`. Never upgrades `Timeout`,
/// `Unknown`, `Unsupported`, `Cancelled`, or `ToolError`.
pub fn Verdict::is_positive_pass(self : Verdict) -> Bool {
  match self {
    Proved | Passed => true
    Failed
    | Disproved
    | Counterexample
    | Timeout
    | Unknown
    | Unsupported
    | Cancelled
    | ToolError => false
  }
}

///|
/// Distinct geometric shape token paired with each verdict for non-color coding.
pub fn Verdict::badge_shape(self : Verdict) -> String {
  match self {
    Proved => "circle-check"
    Passed => "square-check"
    Failed => "octagon-x"
    Disproved => "diamond-slash"
    Counterexample => "triangle-bolt"
    Timeout => "clock"
    Unknown => "hex-question"
    Unsupported => "circle-ban"
    Cancelled => "square-stop"
    ToolError => "wrench-alert"
  }
}

///|
/// Selûne Trust-Hue Separation semantic token role for each verdict.
pub fn Verdict::badge_role(self : Verdict) -> String {
  match self {
    Proved => "moonglow"
    Passed => "silverfire"
    Failed => "umbra"
    Disproved => "umbra"
    Counterexample => "umbra"
    Timeout => "amber"
    Unknown => "amethyst"
    Unsupported => "neutral"
    Cancelled => "neutral"
    ToolError => "amber"
  }
}

///|
/// Authoritative capture source identity (`SWB4-121`).
#derive(Eq, Debug)
pub(all) enum CaptureSource {
  Blender
  WebBrowser
}

///|
pub fn CaptureSource::to_wire_string(self : CaptureSource) -> String {
  match self {
    Blender => "blender"
    WebBrowser => "web-browser"
  }
}

///|
/// Clock discipline for capture requests (`SWB4-121`).
#derive(Eq, Debug)
pub(all) enum ClockMode {
  PinnedRational
  WallClock
}

///|
pub fn ClockMode::to_wire_string(self : ClockMode) -> String {
  match self {
    PinnedRational => "pinned-rational"
    WallClock => "wall-clock"
  }
}

///|
/// Review stage progression states (`SWB4-124`).
#derive(Eq, Debug)
pub(all) enum ReviewStage {
  Draft
  BlockingApproved
  SplineApproved
  PolishApproved
}

///|
pub fn ReviewStage::to_wire_string(self : ReviewStage) -> String {
  match self {
    Draft => "draft"
    BlockingApproved => "blocking-approved"
    SplineApproved => "spline-approved"
    PolishApproved => "polish-approved"
  }
}

///|
/// Actor provenance for approval gates (`SWB4-126`).
#derive(Eq, Debug)
pub(all) enum ActorKind {
  Human
  VisionModel
  AutomatedBot
}

///|
pub fn ActorKind::to_wire_string(self : ActorKind) -> String {
  match self {
    Human => "human"
    VisionModel => "vision-model"
    AutomatedBot => "automated-bot"
  }
}

///|
/// Incumbent Selûne presentation themes (`SWB4-125`).
#derive(Eq, Debug)
pub(all) enum SurfaceTheme {
  AstralMidnight
  CelestialVellum
}

///|
pub fn SurfaceTheme::to_wire_string(self : SurfaceTheme) -> String {
  match self {
    AstralMidnight => "midnight"
    CelestialVellum => "vellum"
  }
}

///|
/// Exact reduced positive rational frame rate `num / den` (frames per second).
#derive(Eq, Debug)
pub(all) struct RationalRate {
  num : Int
  den : Int
}

///|
/// Exact reduced rational time `num / den` (seconds, `den > 0`, `gcd(|num|, den) == 1`).
#derive(Eq, Debug)
pub(all) struct RationalTime {
  num : Int
  den : Int
}

///|
/// Active shot/clip identity context (`SWB4-121`, `SWB4-123`, `SWB4-124`, `SWB4-126`).
#derive(Eq, Debug)
pub(all) struct ReviewContext {
  scene_revision : String
  artifact_digest : String
  clip_id : String
  rate : RationalRate
  frame_count : Int
  criteria_version : String
}

///|
/// 3D point/vector in meters (Y-up glTF convention).
#derive(Eq, Debug)
pub(all) struct Vec3 {
  x : Double
  y : Double
  z : Double
}

///|
/// Single joint world-space sample with explicit ground-contact marker.
#derive(Eq, Debug)
pub(all) struct JointSample {
  name : String
  position : Vec3
  in_contact : Bool
}

///|
/// Single captured pose sample at an exact rational sample timestamp.
#derive(Eq, Debug)
pub(all) struct PoseSample {
  frame_index : Int
  sample_time : RationalTime
  root_position : Vec3
  joints : Array[JointSample]
}

///|
/// Typed refusal reasons across capture, metrics, staleness, progression, surface, and approval.
#derive(Eq, Debug)
pub(all) enum ReviewError {
  InvalidDenominator(Int)
  InvalidNumerator(Int)
  NegativeFrameIndex(Int)
  FrameOutOfRange(Int, Int)
  ArithmeticOverflow(String)
  NonFiniteCoordinate(Int, Int, String)
  MismatchedJointCount(Int, Int, Int)
  NonMonotonicTimestamp(Int)
  TimestampOutOfInterval(Int)
  EmptyCaptureSequence
  WallClockNotPinned
  InvalidSourcePair(String)
  ClockDriftDetected(Int, Int)
  PoseDriftDetected(Int, String)
  StaleSceneRevision(String, String)
  StaleArtifactDigest(String, String)
  StaleClipId(String, String)
  StaleSampleClock(String, String)
  StaleCriteriaVersion(String, String)
  InvalidStageTransition(ReviewStage, ReviewStage)
  MissingStageEvidence(ReviewStage, String)
  MissingHumanApproval(ReviewStage)
  NonHumanApproverRefused(String)
  EmptyApproverId
  EmptyEvidenceDigest(String)
  SemanticSurfaceViolation(String)
}

///|
pub fn ReviewError::to_error_string(self : ReviewError) -> String {
  match self {
    InvalidDenominator(d) => "invalid-denominator:\{d}"
    InvalidNumerator(n) => "invalid-numerator:\{n}"
    NegativeFrameIndex(f) => "negative-frame-index:\{f}"
    FrameOutOfRange(f, count) => "frame-out-of-range:\{f}/\{count}"
    ArithmeticOverflow(op) => "arithmetic-overflow:\{op}"
    NonFiniteCoordinate(frame, joint, field) =>
      "non-finite-coordinate:frame=\{frame},joint=\{joint},field=\{field}"
    MismatchedJointCount(frame, expected, actual) =>
      "mismatched-joint-count:frame=\{frame},expected=\{expected},actual=\{actual}"
    NonMonotonicTimestamp(idx) => "non-monotonic-timestamp:sample=\{idx}"
    TimestampOutOfInterval(idx) => "timestamp-out-of-interval:sample=\{idx}"
    EmptyCaptureSequence => "empty-capture-sequence"
    WallClockNotPinned => "wall-clock-not-pinned"
    InvalidSourcePair(reason) => "invalid-source-pair:\{reason}"
    ClockDriftDetected(expected_frame, actual_frame) =>
      "clock-drift-detected:expected=\{expected_frame},actual=\{actual_frame}"
    PoseDriftDetected(frame, detail) =>
      "pose-drift-detected:frame=\{frame},\{detail}"
    StaleSceneRevision(expected, actual) =>
      "stale-scene-revision:expected=\{expected},actual=\{actual}"
    StaleArtifactDigest(expected, actual) =>
      "stale-artifact-digest:expected=\{expected},actual=\{actual}"
    StaleClipId(expected, actual) =>
      "stale-clip-id:expected=\{expected},actual=\{actual}"
    StaleSampleClock(expected, actual) =>
      "stale-sample-clock:expected=\{expected},actual=\{actual}"
    StaleCriteriaVersion(expected, actual) =>
      "stale-criteria-version:expected=\{expected},actual=\{actual}"
    InvalidStageTransition(from_stage, to_stage) =>
      "invalid-stage-transition:\{from_stage.to_wire_string()}->\{to_stage.to_wire_string()}"
    MissingStageEvidence(stage, detail) =>
      "missing-stage-evidence:\{stage.to_wire_string()}:\{detail}"
    MissingHumanApproval(stage) =>
      "missing-human-approval:\{stage.to_wire_string()}"
    NonHumanApproverRefused(kind) => "non-human-approver-refused:\{kind}"
    EmptyApproverId => "empty-approver-id"
    EmptyEvidenceDigest(field) => "empty-evidence-digest:\{field}"
    SemanticSurfaceViolation(detail) => "semantic-surface-violation:\{detail}"
  }
}
