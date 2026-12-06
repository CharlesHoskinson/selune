///|
/// Pure MoonBit browser-surface contract validators for `SWB4-029`..`SWB4-037`.
/// Paired in `checks/acceptance/frame-staging-and-render-backends` with live
/// Playwright/Brave browser execution via `tools/jenevelle-v4-browser-qa/run-case.mjs`.

///|
/// `SWB4-029` Semantic first response contract.
#derive(Eq, Debug)
pub(all) struct SemanticFirstResponseContract {
  has_heading : Bool
  has_navigation : Bool
  has_clip_links : Bool
  has_description : Bool
  has_digest : Bool
  has_validation_summary : Bool
  has_static_preview : Bool
  client_only_title_or_digest : Bool
}

///|
pub fn validate_semantic_first_response_contract(
  c : SemanticFirstResponseContract,
) -> Result[Unit, RenderError] {
  if c.client_only_title_or_digest {
    return Err(
      ContractViolation(
        req_id="SWB4-029",
        detail="client-only title or digest missing from script-disabled first response",
      ),
    )
  }
  if !(c.has_heading &&
    c.has_navigation &&
    c.has_clip_links &&
    c.has_description &&
    c.has_digest &&
    c.has_validation_summary &&
    c.has_static_preview) {
    return Err(
      ContractViolation(
        req_id="SWB4-029",
        detail="first HTML response missing required semantic scene content",
      ),
    )
  }
  Ok(())
}

///|
/// `SWB4-030` Progressive GPU startup ordering contract.
#derive(Eq, Debug)
pub(all) enum StartupStageKind {
  FirstHtmlPaint
  ControlsHydrated
  ModuleInstantiated
  GpuContextCreated
  GlbDecoded
  SceneActivated
}

///|
#derive(Eq, Debug)
pub(all) struct StartupMarkPoint {
  stage : StartupStageKind
  elapsed_ms : Double
}

///|
pub fn validate_progressive_gpu_startup(
  marks : Array[StartupMarkPoint],
) -> Result[Unit, RenderError] {
  let mut paint : Double? = None
  let mut hydrated : Double? = None
  let mut wasm_mod : Double? = None
  let mut gpu : Double? = None
  let mut decode : Double? = None
  let mut active : Double? = None
  for i = 0; i < marks.length(); i = i + 1 {
    let m = marks[i]
    if m.elapsed_ms < 0.0 || m.elapsed_ms != m.elapsed_ms {
      return Err(
        ContractViolation(
          req_id="SWB4-030",
          detail="non-finite or negative startup mark timestamp",
        ),
      )
    }
    match m.stage {
      FirstHtmlPaint => paint = Some(m.elapsed_ms)
      ControlsHydrated => hydrated = Some(m.elapsed_ms)
      ModuleInstantiated => wasm_mod = Some(m.elapsed_ms)
      GpuContextCreated => gpu = Some(m.elapsed_ms)
      GlbDecoded => decode = Some(m.elapsed_ms)
      SceneActivated => active = Some(m.elapsed_ms)
    }
  }
  match (paint, hydrated, wasm_mod, gpu, decode, active) {
    (Some(p), Some(h), Some(w), Some(g), Some(d), Some(a)) =>
      if p > h {
        Err(
          ContractViolation(
            req_id="SWB4-030",
            detail="controls hydrated before first HTML paint",
          ),
        )
      } else if w <= p || w <= h {
        Err(
          ContractViolation(
            req_id="SWB4-030",
            detail="WasmGC module instantiated before first paint and control hydration",
          ),
        )
      } else if g < w || d < w || a < g || a < d {
        Err(
          ContractViolation(
            req_id="SWB4-030",
            detail="GPU context, GLB decode, or scene activation violated progressive startup order",
          ),
        )
      } else {
        Ok(())
      }
    _ =>
      Err(
        ContractViolation(
          req_id="SWB4-030",
          detail="incomplete progressive startup mark trace",
        ),
      )
  }
}

///|
/// `SWB4-031` Keyboard parity and modal focus-return contract.
#derive(Eq, Debug)
pub(all) struct KeyboardParityTrace {
  tab_roving_ok : Bool
  arrows_home_end_ok : Bool
  menu_typeahead_escape_ok : Bool
  timeline_space_enter_page_ok : Bool
  dialog_traps_focus : Bool
  dialog_invoker_id : String
  restored_focus_id : String
}

///|
pub fn validate_keyboard_parity(
  trace : KeyboardParityTrace,
) -> Result[Unit, RenderError] {
  if !(trace.tab_roving_ok &&
    trace.arrows_home_end_ok &&
    trace.menu_typeahead_escape_ok &&
    trace.timeline_space_enter_page_ok &&
    trace.dialog_traps_focus) {
    return Err(
      ContractViolation(
        req_id="SWB4-031",
        detail="documented keyboard operation or dialog focus trap failed",
      ),
    )
  }
  if trace.dialog_invoker_id == "" ||
    trace.restored_focus_id != trace.dialog_invoker_id {
    return Err(
      ContractViolation(
        req_id="SWB4-031",
        detail="dialog dismissal failed to return focus to invoker: expected " +
        trace.dialog_invoker_id +
        ", got " +
        trace.restored_focus_id,
      ),
    )
  }
  Ok(())
}

///|
/// `SWB4-032` Accessible scene state and live announcement hygiene contract.
#derive(Eq, Debug)
pub(all) enum LiveRegionPriority {
  Polite
  Assertive
}

///|
#derive(Eq, Debug)
pub(all) struct AccessibleAnnouncement {
  priority : LiveRegionPriority
  message : String
  is_per_frame_counter : Bool
  is_refusal_or_context_loss : Bool
}

///|
pub fn validate_accessible_scene_state(
  announcements : Array[AccessibleAnnouncement],
  has_semantic_labels : Bool,
  has_slider_valuetext : Bool,
) -> Result[Unit, RenderError] {
  if !has_semantic_labels || !has_slider_valuetext {
    return Err(
      ContractViolation(
        req_id="SWB4-032",
        detail="missing accessible labels or timeline slider aria-valuetext",
      ),
    )
  }
  if announcements.length() == 0 {
    return Err(
      ContractViolation(
        req_id="SWB4-032",
        detail="no discrete scene state announcements recorded",
      ),
    )
  }
  for i = 0; i < announcements.length(); i = i + 1 {
    let ann = announcements[i]
    if ann.is_per_frame_counter {
      return Err(
        ContractViolation(
          req_id="SWB4-032",
          detail="prohibited per-frame counter announcement in live region: " +
          ann.message,
        ),
      )
    }
    if ann.is_refusal_or_context_loss && ann.priority != Assertive {
      return Err(
        ContractViolation(
          req_id="SWB4-032",
          detail="refusal or context-loss announcement must use assertive priority",
        ),
      )
    }
  }
  Ok(())
}

///|
/// `SWB4-033` Theme token, interaction state, focus ring, and WCAG contrast contract.
#derive(Eq, Debug)
pub(all) struct ThemeStateAudit {
  theme_name : String
  uses_semantic_tokens_only : Bool
  raw_hex_count_in_components : Int
  focus_ring_px : Int
  focus_ring_offset_px : Int
  focus_ring_clipped : Bool
  text_contrast_ratio : Double
  control_contrast_ratio : Double
  disabled_contrast_ratio : Double
  all_nine_states_covered : Bool
}

///|
pub fn validate_theme_and_interaction_states(
  audit : ThemeStateAudit,
) -> Result[Unit, RenderError] {
  if !audit.uses_semantic_tokens_only || audit.raw_hex_count_in_components > 0 {
    return Err(
      ContractViolation(
        req_id="SWB4-033",
        detail="raw color literal detected in component styling for theme " +
        audit.theme_name,
      ),
    )
  }
  if audit.focus_ring_clipped ||
    audit.focus_ring_px < 2 ||
    audit.focus_ring_offset_px < 2 {
    return Err(
      ContractViolation(
        req_id="SWB4-033",
        detail="focus-visible ring clipped or below 2px width / 2px offset",
      ),
    )
  }
  if audit.text_contrast_ratio < 4.5 {
    return Err(
      ContractViolation(
        req_id="SWB4-033",
        detail="body/label text contrast below 4.5:1 floor",
      ),
    )
  }
  if audit.control_contrast_ratio < 3.0 || audit.disabled_contrast_ratio < 3.0 {
    return Err(
      ContractViolation(
        req_id="SWB4-033",
        detail="control or disabled contrast below 3.0:1 floor",
      ),
    )
  }
  if !audit.all_nine_states_covered {
    return Err(
      ContractViolation(
        req_id="SWB4-033",
        detail="not all 9 interaction states covered",
      ),
    )
  }
  Ok(())
}

///|
/// `SWB4-034` Touch hit area (`>= 48x48` CSS px) and separation (`>= 8` CSS px) contract.
#derive(Eq, Debug)
pub(all) struct TouchTargetRect {
  id : String
  x : Int
  y : Int
  width : Int
  height : Int
}

///|
fn rect_separation_px(a : TouchTargetRect, b : TouchTargetRect) -> Int {
  let ax2 = a.x + a.width
  let ay2 = a.y + a.height
  let bx2 = b.x + b.width
  let by2 = b.y + b.height
  let dx = if ax2 <= b.x {
    b.x - ax2
  } else if bx2 <= a.x {
    a.x - bx2
  } else {
    -1
  }
  let dy = if ay2 <= b.y {
    b.y - ay2
  } else if by2 <= a.y {
    a.y - by2
  } else {
    -1
  }
  if dx < 0 && dy < 0 {
    // Overlapping boxes
    -1
  } else if dx < 0 {
    dy
  } else if dy < 0 {
    dx
  } else if dx > dy {
    dx
  } else {
    dy
  }
}

///|
pub fn validate_touch_hit_areas(
  targets : Array[TouchTargetRect],
) -> Result[Unit, RenderError] {
  if targets.length() == 0 {
    return Err(
      ContractViolation(req_id="SWB4-034", detail="empty touch target list"),
    )
  }
  for i = 0; i < targets.length(); i = i + 1 {
    let t = targets[i]
    if t.width < 48 || t.height < 48 {
      return Err(
        ContractViolation(
          req_id="SWB4-034",
          detail="touch target " + t.id + " below 48x48 CSS px floor",
        ),
      )
    }
    for j = i + 1; j < targets.length(); j = j + 1 {
      let sep = rect_separation_px(t, targets[j])
      if sep < 8 {
        return Err(
          ContractViolation(
            req_id="SWB4-034",
            detail="touch targets " +
            t.id +
            " and " +
            targets[j].id +
            " overlap or violate 8px separation",
          ),
        )
      }
    }
  }
  Ok(())
}

///|
/// `SWB4-035` Responsive reading order and zero horizontal overflow contract.
#derive(Eq, Debug)
pub(all) struct ResponsiveLayoutAudit {
  viewport_width : Int
  viewport_height : Int
  horizontal_overflow_px : Int
  dom_reading_order_ok : Bool
  focus_preserved_on_resize : Bool
  controls_clipped : Bool
}

///|
pub fn validate_responsive_reading_order(
  audit : ResponsiveLayoutAudit,
) -> Result[Unit, RenderError] {
  if audit.horizontal_overflow_px > 0 {
    return Err(
      ContractViolation(
        req_id="SWB4-035",
        detail="horizontal overflow detected (" +
        audit.horizontal_overflow_px.to_string() +
        "px)",
      ),
    )
  }
  if audit.controls_clipped {
    return Err(
      ContractViolation(
        req_id="SWB4-035",
        detail="interactive control clipped at responsive viewport",
      ),
    )
  }
  if !audit.dom_reading_order_ok || !audit.focus_preserved_on_resize {
    return Err(
      ContractViolation(
        req_id="SWB4-035",
        detail="DOM reading order or focus continuity broken across resize/theme change",
      ),
    )
  }
  Ok(())
}

///|
/// `SWB4-036` Surface primary actions contract (Experience, Operate, Read, Persuade).
#derive(Eq, Debug)
pub(all) struct SurfaceActionAudit {
  surface_mode : String
  h1_count : Int
  primary_action_count : Int
  primary_action_label : String
  competing_primary_actions : Bool
  duplicate_heading_banner : Bool
}

///|
pub fn validate_surface_primary_actions(
  audit : SurfaceActionAudit,
) -> Result[Unit, RenderError] {
  if audit.h1_count != 1 || audit.duplicate_heading_banner {
    return Err(
      ContractViolation(
        req_id="SWB4-036",
        detail="surface must have exactly 1 <h1> and no duplicate heading banner",
      ),
    )
  }
  if audit.competing_primary_actions ||
    audit.primary_action_count != 1 ||
    audit.primary_action_label == "" {
    return Err(
      ContractViolation(
        req_id="SWB4-036",
        detail="surface must expose exactly one declared primary action without competing CTAs",
      ),
    )
  }
  Ok(())
}

///|
/// `SWB4-037` Production shell v3 strict CSP, loader budget, and generated-bridge contract.
#derive(Eq, Debug)
pub(all) struct ProductionShellAudit {
  flavor : WasmFlavor
  abi_admitted : Bool
  strict_csp_present : Bool
  has_eval_or_new_function : Bool
  has_inline_script : Bool
  has_inner_html : Bool
  has_handwritten_renderer_js : Bool
  loader_brotli_bytes : Int
}

///|
pub fn validate_production_shell_compat(
  audit : ProductionShellAudit,
) -> Result[Unit, RenderError] {
  if !audit.abi_admitted {
    return Err(
      ContractViolation(
        req_id="SWB4-037",
        detail="production shell flavor " +
        audit.flavor.label() +
        " missing admitted ABI manifest",
      ),
    )
  }
  if !audit.strict_csp_present ||
    audit.has_eval_or_new_function ||
    audit.has_inline_script ||
    audit.has_inner_html {
    return Err(
      ContractViolation(
        req_id="SWB4-037",
        detail="strict CSP violation (eval/new Function/inline script/innerHTML)",
      ),
    )
  }
  if audit.has_handwritten_renderer_js {
    return Err(
      ContractViolation(
        req_id="SWB4-037",
        detail="handwritten renderer JS module detected inside production entry closure",
      ),
    )
  }
  if audit.loader_brotli_bytes < 0 ||
    audit.loader_brotli_bytes > PHASE0_RELEASE_LOADER_BROTLI_LIMIT_BYTES {
    return Err(
      LoaderBudgetExceeded(
        actual=audit.loader_brotli_bytes,
        limit=PHASE0_RELEASE_LOADER_BROTLI_LIMIT_BYTES,
      ),
    )
  }
  Ok(())
}
