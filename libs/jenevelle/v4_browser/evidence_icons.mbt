///|
/// Canonical 10-value Evidence Status Badges (`SWB4-039`) with Trust-Hue Separation,
/// distinct vector shapes, and authored `16x16` (`1.5px` stroke) SVG icons for
/// lunar-phase worktree indicators and Jenevelle browser controls.

///|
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
pub fn EvidenceVerdict::shape_name(self : EvidenceVerdict) -> String {
  match self {
    Proved => "hexagon-check"
    Passed => "circle-check"
    Timeout => "clock-hands"
    Unknown => "diamond-question"
    Unsupported => "octagon-slash"
    Cancelled => "square-stop"
    Failed => "circle-cross"
    Disproved => "shield-slash"
    Counterexample => "triangle-bolt"
    ToolError => "diamond-alert"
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
/// Non-upgradable verdict guard (`SWB4-039` negative control): rejects any UI
/// renderer that upgrades or collapses a raw tool verdict (e.g. `timeout` -> `passed`).
pub fn validate_verdict_rendering(
  raw_verdict : String,
  rendered_label : String,
  rendered_tone_class : String,
) -> Result[Unit, String] {
  match EvidenceVerdict::parse(raw_verdict) {
    None => Err("unknown evidence verdict outside 10-value vocabulary: " + raw_verdict)
    Some(v) => {
      if rendered_label != v.label() {
        return Err(
          "verdict label mismatch or illegal upgrade: raw=" +
          v.label() +
          " rendered=" +
          rendered_label,
        )
      }
      if rendered_tone_class != v.tone_class() {
        return Err(
          "trust-hue violation for " +
          v.label() +
          ": expected=" +
          v.tone_class() +
          " actual=" +
          rendered_tone_class,
        )
      }
      Ok(())
    }
  }
}

///|
fn[Msg] svg_icon_16(
  shape_attr : String,
  children : Array[@web.VNode[Msg]],
) -> @web.VNode[Msg] {
  @web.vel(
    "svg",
    attrs=[
      ("class", "jv-icon"),
      ("viewBox", "0 0 16 16"),
      ("width", "16"),
      ("height", "16"),
      ("fill", "none"),
      ("stroke", "currentColor"),
      ("stroke-width", "1.5"),
      ("stroke-linecap", "round"),
      ("stroke-linejoin", "round"),
      ("aria-hidden", "true"),
      ("data-icon", shape_attr),
    ],
    children~,
  )
}

///|
/// Distinct authored 16x16 (`1.5px` stroke) SVG icon for each of the 10 canonical
/// evidence verdicts so color is never the sole cue (`SWB4-039`).
pub fn[Msg] evidence_verdict_icon(v : EvidenceVerdict) -> @web.VNode[Msg] {
  let shape = v.shape_name()
  match v {
    Proved =>
      svg_icon_16(shape, [
        @web.vel("polygon", attrs=[("points", "8,1.5 13.5,4.7 13.5,11.3 8,14.5 2.5,11.3 2.5,4.7")]),
        @web.vel("path", attrs=[("d", "M5.2 8.1L7.1 10L10.9 6.1")]),
      ])
    Passed =>
      svg_icon_16(shape, [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.8")]),
        @web.vel("path", attrs=[("d", "M5.3 8.1L7.2 10L10.8 6.2")]),
      ])
    Timeout =>
      svg_icon_16(shape, [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.8")]),
        @web.vel("path", attrs=[("d", "M8 4.8V8L10.5 9.6")]),
      ])
    Unknown =>
      svg_icon_16(shape, [
        @web.vel("polygon", attrs=[("points", "8,1.5 14.5,8 8,14.5 1.5,8")]),
        @web.vel("path", attrs=[("d", "M6.7 6.5A1.4 1.4 0 1 1 8.8 7.8C8.2 8.2 8 8.6 8 9.2")]),
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "11.3"), ("r", "0.6"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
    Unsupported =>
      svg_icon_16(shape, [
        @web.vel("polygon", attrs=[("points", "5.2,2 10.8,2 14,5.2 14,10.8 10.8,14 5.2,14 2,10.8 2,5.2")]),
        @web.vel("path", attrs=[("d", "M4.5 11.5L11.5 4.5")]),
      ])
    Cancelled =>
      svg_icon_16(shape, [
        @web.vel("rect", attrs=[("x", "2.5"), ("y", "2.5"), ("width", "11"), ("height", "11"), ("rx", "2")]),
        @web.vel("rect", attrs=[("x", "6"), ("y", "6"), ("width", "4"), ("height", "4"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
    Failed =>
      svg_icon_16(shape, [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.8")]),
        @web.vel("path", attrs=[("d", "M5.6 5.6L10.4 10.4M10.4 5.6L5.6 10.4")]),
      ])
    Disproved =>
      svg_icon_16(shape, [
        @web.vel("path", attrs=[("d", "M8 1.8L13.2 4V8.2C13.2 11.1 10.9 13.3 8 14.3C5.1 13.3 2.8 11.1 2.8 8.2V4L8 1.8Z")]),
        @web.vel("path", attrs=[("d", "M5.5 5.5L10.5 10.5")]),
      ])
    Counterexample =>
      svg_icon_16(shape, [
        @web.vel("polygon", attrs=[("points", "8,2 14.2,13.2 1.8,13.2")]),
        @web.vel("path", attrs=[("d", "M8 6.2V9.5")]),
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "11.5"), ("r", "0.6"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
    ToolError =>
      svg_icon_16(shape, [
        @web.vel("rect", attrs=[("x", "2.5"), ("y", "2.5"), ("width", "11"), ("height", "11"), ("rx", "1.5")]),
        @web.vel("path", attrs=[("d", "M8 5.2V8.8")]),
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "11"), ("r", "0.7"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
  }
}

///|
/// Renders an accessible canonical evidence status badge (`SWB4-039`).
pub fn[Msg] render_evidence_badge(
  v : EvidenceVerdict,
  context_label~ : String = "",
) -> @web.VNode[Msg] {
  let aria_lbl = if context_label.length() > 0 {
    context_label + ": " + v.label()
  } else {
    "Evidence verdict: " + v.label()
  }
  @web.vel(
    "span",
    attrs=[
      ("class", v.tone_class()),
      ("data-verdict", v.label()),
      ("data-shape", v.shape_name()),
      ("role", "status"),
      ("aria-label", aria_lbl),
    ],
    children=[evidence_verdict_icon(v), @web.vel("span", children=[@web.vtext(v.label())])],
  )
}

///|
/// Six Selûne lunar-phase worktree cell indicators matching
/// `docs/brand/DESIGN-LANGUAGE-GUIDE.md` (`16x16`, `1.5px` stroke).
#derive(Eq, Debug)
pub(all) enum LunarCellState {
  Created
  Running
  Submitted
  Abandoned
  Sealed
  Reclaimed
}

///|
pub fn LunarCellState::label(self : LunarCellState) -> String {
  match self {
    Created => "Created"
    Running => "Running"
    Submitted => "Submitted"
    Abandoned => "Abandoned"
    Sealed => "Sealed"
    Reclaimed => "Reclaimed"
  }
}

///|
pub fn[Msg] lunar_cell_icon(state : LunarCellState) -> @web.VNode[Msg] {
  match state {
    Created =>
      svg_icon_16("lunar-created", [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.5")]),
      ])
    Running =>
      svg_icon_16("lunar-running", [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.5"), ("opacity", "0.35")]),
        @web.vel("path", attrs=[("d", "M8 2.5A5.5 5.5 0 0 1 8 13.5A3.8 5.5 0 0 0 8 2.5Z"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
    Submitted =>
      svg_icon_16("lunar-submitted", [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.5"), ("fill", "currentColor")]),
      ])
    Abandoned =>
      svg_icon_16("lunar-abandoned", [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.5")]),
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "2.5"), ("fill", "currentColor"), ("stroke", "none")]),
        @web.vel("path", attrs=[("d", "M4.2 11.8L11.8 4.2")]),
      ])
    Sealed =>
      svg_icon_16("lunar-sealed", [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.5"), ("opacity", "0.35")]),
        @web.vel("path", attrs=[("d", "M8 2.5A5.5 5.5 0 0 0 8 13.5A3.8 5.5 0 0 1 8 2.5Z"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
    Reclaimed =>
      svg_icon_16("lunar-reclaimed", [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "5.5"), ("stroke-dasharray", "2.5 2.5")]),
      ])
  }
}

///|
/// Authored 16x16 (`1.5px` stroke) UI control icons.
#derive(Eq, Debug)
pub(all) enum UiIcon {
  Play
  Pause
  Step
  PrevKeyframe
  NextKeyframe
  Inspector
  ThemeMoon
  ThemeSun
  Menu
  Close
}

///|
pub fn[Msg] render_ui_icon(icon : UiIcon) -> @web.VNode[Msg] {
  match icon {
    Play =>
      svg_icon_16("play", [
        @web.vel("polygon", attrs=[("points", "4.5,3 13,8 4.5,13"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
    Pause =>
      svg_icon_16("pause", [
        @web.vel("rect", attrs=[("x", "4"), ("y", "3"), ("width", "2.8"), ("height", "10"), ("fill", "currentColor"), ("stroke", "none")]),
        @web.vel("rect", attrs=[("x", "9.2"), ("y", "3"), ("width", "2.8"), ("height", "10"), ("fill", "currentColor"), ("stroke", "none")]),
      ])
    Step =>
      svg_icon_16("step", [
        @web.vel("polygon", attrs=[("points", "3.5,3.5 9.5,8 3.5,12.5"), ("fill", "currentColor"), ("stroke", "none")]),
        @web.vel("path", attrs=[("d", "M11.8 3.5V12.5")]),
      ])
    PrevKeyframe =>
      svg_icon_16("prev-keyframe", [
        @web.vel("path", attrs=[("d", "M4 3.5V12.5")]),
        @web.vel("path", attrs=[("d", "M12 3.5L6.5 8L12 12.5")]),
      ])
    NextKeyframe =>
      svg_icon_16("next-keyframe", [
        @web.vel("path", attrs=[("d", "M12 3.5V12.5")]),
        @web.vel("path", attrs=[("d", "M4 3.5L9.5 8L4 12.5")]),
      ])
    Inspector =>
      svg_icon_16("inspector", [
        @web.vel("rect", attrs=[("x", "2"), ("y", "2.5"), ("width", "12"), ("height", "11"), ("rx", "1.5")]),
        @web.vel("path", attrs=[("d", "M9.5 2.5V13.5")]),
      ])
    ThemeMoon =>
      svg_icon_16("theme-midnight", [
        @web.vel("path", attrs=[("d", "M12.2 9.8A5 5 0 0 1 6.2 3.8A5.2 5.2 0 1 0 12.2 9.8Z")]),
      ])
    ThemeSun =>
      svg_icon_16("theme-vellum", [
        @web.vel("circle", attrs=[("cx", "8"), ("cy", "8"), ("r", "3")]),
        @web.vel("path", attrs=[("d", "M8 1.8V3.2M8 12.8V14.2M1.8 8H3.2M12.8 8H14.2M3.6 3.6L4.6 4.6M11.4 11.4L12.4 12.4M12.4 3.6L11.4 4.6M4.6 11.4L3.6 12.4")]),
      ])
    Menu =>
      svg_icon_16("menu", [
        @web.vel("path", attrs=[("d", "M2.5 4.5H13.5M2.5 8H13.5M2.5 11.5H13.5")]),
      ])
    Close =>
      svg_icon_16("close", [
        @web.vel("path", attrs=[("d", "M4 4L12 12M12 4L4 12")]),
      ])
  }
}
