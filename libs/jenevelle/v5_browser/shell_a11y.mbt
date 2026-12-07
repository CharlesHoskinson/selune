///|
/// Production Jenevelle v5 semantic browser shell accessibility, contrast,
/// hit-target/spacing floors, live-region status transition, SSR first-response
/// verification (`SWB5-123`, `SWB5-125`), and kernel-gated browser evidence
/// attachment (`SWB5-127`, `WD-SF-008` via `@v5_proofs.can_attach_evidence`).

///|
#derive(Eq, Debug)
pub(all) enum ThemeModeV5 {
  AstralMidnight
  CelestialVellum
}

///|
pub fn ThemeModeV5::attr_value(self : ThemeModeV5) -> String {
  match self {
    AstralMidnight => "midnight"
    CelestialVellum => "vellum"
  }
}

///|
pub fn ThemeModeV5::toggle(self : ThemeModeV5) -> ThemeModeV5 {
  match self {
    AstralMidnight => CelestialVellum
    CelestialVellum => AstralMidnight
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ThemeTokensV5 {
  mode : ThemeModeV5
  bg : String
  surface : String
  fg : String
  fg_muted : String
  border : String
  primary_bg : String
  primary_fg : String
  badge_bg : String
  badge_fg : String
}

///|
/// Exact Astral Midnight & Celestial Vellum color tokens matching `selune-v5.css`.
pub fn v5_theme_tokens(mode : ThemeModeV5) -> ThemeTokensV5 {
  match mode {
    AstralMidnight =>
      {
        mode: AstralMidnight,
        bg: "#070b16",
        surface: "#101a30",
        fg: "#f0f5fc",
        fg_muted: "#c2d1e8",
        border: "#748eb5",
        primary_bg: "#1e4d9b",
        primary_fg: "#ffffff",
        badge_bg: "#123326",
        badge_fg: "#9ef0c7",
      }
    CelestialVellum =>
      {
        mode: CelestialVellum,
        bg: "#f6f2e8",
        surface: "#ffffff",
        fg: "#141c2b",
        fg_muted: "#2e3d54",
        border: "#4a5d7a",
        primary_bg: "#163e82",
        primary_fg: "#ffffff",
        badge_bg: "#e1f4ea",
        badge_fg: "#0c4d2e",
      }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ContrastPairAudit {
  pair_name : String
  fg_hex : String
  bg_hex : String
  min_ratio : Double
  measured_ratio : Double
  ok : Bool
}

///|
fn hex_nibble(cu : Int) -> Int? {
  if cu >= 0x30 && cu <= 0x39 {
    Some(cu - 0x30)
  } else if cu >= 0x61 && cu <= 0x66 {
    Some(cu - 0x61 + 10)
  } else if cu >= 0x41 && cu <= 0x46 {
    Some(cu - 0x41 + 10)
  } else {
    None
  }
}

///|
pub fn parse_hex_rgb(hex : String) -> (Int, Int, Int)? {
  if hex.length() != 7 || hex.code_unit_at(0).to_int() != 0x23 {
    return None
  }
  let vals : Array[Int] = []
  for i = 1; i < 7; i = i + 1 {
    match hex_nibble(hex.code_unit_at(i).to_int()) {
      None => return None
      Some(n) => vals.push(n)
    }
  }
  Some((vals[0] * 16 + vals[1], vals[2] * 16 + vals[3], vals[4] * 16 + vals[5]))
}

///|
fn srgb_channel_to_linear(c : Int) -> Double {
  let s = c.to_double() / 255.0
  if s <= 0.04045 {
    s / 12.92
  } else {
    @math.pow((s + 0.055) / 1.055, 2.4)
  }
}

///|
pub fn contrast_ratio_hex(fg_hex : String, bg_hex : String) -> Double? {
  match (parse_hex_rgb(fg_hex), parse_hex_rgb(bg_hex)) {
    (Some((fr, fg, fb)), Some((br, bg, bb))) => {
      let l1 = 0.2126 * srgb_channel_to_linear(fr) +
        0.7152 * srgb_channel_to_linear(fg) +
        0.0722 * srgb_channel_to_linear(fb)
      let l2 = 0.2126 * srgb_channel_to_linear(br) +
        0.7152 * srgb_channel_to_linear(bg) +
        0.0722 * srgb_channel_to_linear(bb)
      let hi = if l1 >= l2 { l1 } else { l2 }
      let lo = if l1 <= l2 { l1 } else { l2 }
      Some((hi + 0.05) / (lo + 0.05))
    }
    _ => None
  }
}

///|
fn check_pair(
  pair_name : String,
  fg_hex : String,
  bg_hex : String,
  min_ratio : Double,
) -> ContrastPairAudit {
  match contrast_ratio_hex(fg_hex, bg_hex) {
    None =>
      {
        pair_name,
        fg_hex,
        bg_hex,
        min_ratio,
        measured_ratio: 0.0,
        ok: false,
      }
    Some(ratio) =>
      {
        pair_name,
        fg_hex,
        bg_hex,
        min_ratio,
        measured_ratio: ratio,
        ok: ratio >= min_ratio,
      }
  }
}

///|
/// Audits WCAG 2.1 AA text (`>= 4.5:1`) and UI boundary (`>= 3.0:1`) contrast
/// for the v5 theme palette (`SWB5-125`).
pub fn audit_v5_theme_contrast(
  tokens : ThemeTokensV5,
) -> Result[Array[ContrastPairAudit], String] {
  let checks : Array[ContrastPairAudit] = [
    check_pair("body_text_on_bg", tokens.fg, tokens.bg, 4.5),
    check_pair("body_text_on_surface", tokens.fg, tokens.surface, 4.5),
    check_pair("muted_text_on_bg", tokens.fg_muted, tokens.bg, 4.5),
    check_pair("muted_text_on_surface", tokens.fg_muted, tokens.surface, 4.5),
    check_pair("primary_button_text", tokens.primary_fg, tokens.primary_bg, 4.5),
    check_pair("evidence_badge_text", tokens.badge_fg, tokens.badge_bg, 4.5),
    check_pair("border_on_bg", tokens.border, tokens.bg, 3.0),
    check_pair("border_on_surface", tokens.border, tokens.surface, 3.0),
  ]
  for i = 0; i < checks.length(); i = i + 1 {
    if !checks[i].ok {
      return Err("contrast_below_floor:" + checks[i].pair_name)
    }
  }
  Ok(checks)
}

///|
#derive(Eq, Debug)
pub(all) struct HitTargetBox {
  id : String
  x : Int
  y : Int
  width : Int
  height : Int
}

///|
/// Enforces the exact `>= 48x48` CSS px target floor and `>= 8` CSS px
/// separation floor (`SWB5-125`), rejecting undersized, tight, or overlapping targets.
pub fn audit_v5_hit_targets(boxes : Array[HitTargetBox]) -> Result[Unit, String] {
  for i = 0; i < boxes.length(); i = i + 1 {
    let b = boxes[i]
    if b.width < 48 || b.height < 48 {
      return Err("hit_target_below_48px:" + b.id)
    }
  }
  for i = 0; i < boxes.length(); i = i + 1 {
    for j = i + 1; j < boxes.length(); j = j + 1 {
      let a = boxes[i]
      let b = boxes[j]
      let dx = if a.x + a.width <= b.x {
        b.x - (a.x + a.width)
      } else if b.x + b.width <= a.x {
        a.x - (b.x + b.width)
      } else {
        -1
      }
      let dy = if a.y + a.height <= b.y {
        b.y - (a.y + a.height)
      } else if b.y + b.height <= a.y {
        a.y - (b.y + b.height)
      } else {
        -1
      }
      if dx < 0 && dy < 0 {
        return Err("hit_target_overlap:" + a.id + ":" + b.id)
      }
      let gap = if dx >= 0 && dy >= 0 {
        if dx >= dy { dx } else { dy }
      } else if dx >= 0 {
        dx
      } else {
        dy
      }
      if gap < 8 {
        return Err("hit_target_spacing_below_8px:" + a.id + ":" + b.id)
      }
    }
  }
  Ok(())
}

///|
#derive(Eq, Debug)
pub(all) enum LivePriorityV5 {
  Polite
  Assertive
}

///|
#derive(Eq, Debug)
pub(all) struct ShellStatusAnnouncement {
  priority : LivePriorityV5
  message : String
  preserved_focus_id : String
  backend : @v5_render.BackendExecutionClass
}

///|
#derive(Eq, Debug)
pub(all) struct V5ShellState {
  theme : ThemeModeV5
  reduced_motion : Bool
  playing : Bool
  focused_control_id : String
  backend : @v5_render.BackendExecutionClass
  active_frame : @v5_render.FrameInput
  attached_evidence : Array[@v5_render.AdmittedEvidenceRecord]
  last_announcement : ShellStatusAnnouncement?
}

///|
/// Updates renderer execution status while preserving keyboard focus and emitting
/// an `Assertive` live-region announcement on fallback/degradation or `Polite`
/// on nominal status changes (`SWB5-125`).
pub fn transition_renderer_status(
  state : V5ShellState,
  next_backend : @v5_render.BackendExecutionClass,
  reason : String,
) -> V5ShellState {
  let priority : LivePriorityV5 = match next_backend {
    HardwareWebGPU => Polite
    SoftwareWebGPU | WebGL2Fallback | StaticCheckpoint | Unknown | Unsupported =>
      Assertive
  }
  let msg = "Renderer " + next_backend.label() + ": " + reason
  {
    ..state,
    backend: next_backend,
    last_announcement: Some({
      priority,
      message: msg,
      preserved_focus_id: state.focused_control_id,
      backend: next_backend,
    }),
  }
}

///|
/// Enforces reduced-motion Step mode (`SWB5-125`): autoplay (`playing = true`)
/// is refused whenever `reduced_motion == true`.
pub fn apply_playback_toggle(
  state : V5ShellState,
  request_autoplay : Bool,
) -> Result[V5ShellState, String] {
  if state.reduced_motion && request_autoplay {
    return Err("autoplay_forbidden_under_reduced_motion")
  }
  Ok({ ..state, playing: request_autoplay })
}

///|
/// Production browser shell evidence-badge attachment gate (`SWB5-127`, `WD-SF-008`).
/// Directly calls `@v5_proofs.can_attach_evidence` on the candidate tree and
/// receipt scope/verdict/tier before rendering any badge in the UI.
pub fn attach_shell_evidence_badge(
  state : V5ShellState,
  req : @v5_render.ReceiptAttachmentRequest,
) -> Result[V5ShellState, @v5_render.EvidenceGateError] {
  let cand_id = if @v5_render.is_valid_git_tree_hex(state.active_frame.tree) {
    1
  } else {
    0
  }
  let rcpt_id = if @v5_render.is_valid_git_tree_hex(req.receipt_tree) &&
    req.receipt_tree == state.active_frame.tree {
    1
  } else {
    2
  }
  let kernel_ok = @v5_proofs.can_attach_evidence(
    cand_id,
    rcpt_id,
    req.expected_scope.code(),
    req.receipt_scope.code(),
    req.observed_verdict.code(),
    req.claimed_verdict.code(),
    req.observed_tier.rank(),
    req.claimed_tier.rank(),
  )
  if !kernel_ok {
    return Err(
      @v5_render.KernelAttachmentRefused(
        requirement_id=req.requirement_id,
        reason="shell_kernel_can_attach_evidence_refused",
      ),
    )
  }
  let bound_req : @v5_render.ReceiptAttachmentRequest = {
    ..req,
    candidate_tree: state.active_frame.tree,
  }
  match @v5_render.admit_evidence_receipt(bound_req) {
    Err(e) => Err(e)
    Ok(admitted) => {
      let next_evidence : Array[@v5_render.AdmittedEvidenceRecord] = []
      for i = 0; i < state.attached_evidence.length(); i = i + 1 {
        next_evidence.push(state.attached_evidence[i])
      }
      next_evidence.push(admitted)
      Ok({ ..state, attached_evidence: next_evidence })
    }
  }
}

///|
/// Validates first-response SSR semantic HTML and strict CSP (`SWB5-123`):
/// requires `<h1>`, playback controls, revision digest, evidence badge with word
/// and shape attribute, static checkpoint image, strict CSP with zero
/// `unsafe-inline`/`unsafe-eval`, and refuses client-only empty shells.
pub fn validate_v5_semantic_first_response(
  html : String,
  csp_header : String,
) -> Result[Unit, String] {
  if !contains_substring(csp_header, "default-src 'self'") ||
    !contains_substring(csp_header, "object-src 'none'") ||
    !contains_substring(csp_header, "frame-ancestors 'none'") {
    return Err("csp_missing_required_directives")
  }
  if contains_substring(csp_header, "unsafe-inline") ||
    contains_substring(csp_header, "'unsafe-eval'") {
    return Err("csp_forbids_unsafe_inline_or_eval")
  }
  if contains_substring(html, "<div id=\"app\"></div>") {
    return Err("client_only_shell_forbidden")
  }
  if !contains_substring(html, "<h1>") {
    return Err("missing_semantic_heading")
  }
  if !contains_substring(html, "id=\"static-checkpoint\"") {
    return Err("missing_static_checkpoint_image")
  }
  if !contains_substring(html, "id=\"v5-revision\"") {
    return Err("missing_revision_digest")
  }
  if !contains_substring(html, "data-verdict=") ||
    !contains_substring(html, "data-shape=") {
    return Err("missing_evidence_badge_word_and_shape")
  }
  if !contains_substring(html, "id=\"btn-play-toggle\"") {
    return Err("missing_semantic_controls")
  }
  if contains_substring(html, "<style>") {
    return Err("inline_style_tag_forbidden")
  }
  Ok(())
}
