///|
/// Readable semantic HTML/SVG evidence surface renderer and auditor (`SWB4-125`).
///
/// Renders scripts-disabled Read-mode reports (`65ch-75ch` column, `32px-48px`
/// heading separation, semantic tables with `<caption>`, `<figure>` + `<figcaption>`,
/// provenance `<dl>`, exact Selûne Midnight/Vellum `ref -> sys -> comp` tokens,
/// and 10-value SVG verdict badges with distinct shapes + labels).

///|
/// Escape untrusted text strictly before HTML/SVG interpolation (zero `innerHTML`, strict CSP).
pub fn escape_html(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&#39;")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn fmt_fixed3(v : Double) -> String {
  if !is_finite(v) {
    return "NaN"
  }
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * 1000.0).round().to_int64()
  let whole = scaled / 1000L
  let frac = scaled % 1000L
  let frac_str = if frac < 10L {
    "00\{frac}"
  } else if frac < 100L {
    "0\{frac}"
  } else {
    "\{frac}"
  }
  if neg && scaled > 0L {
    "-\{whole}.\{frac_str}"
  } else {
    "\{whole}.\{frac_str}"
  }
}

///|
fn fmt_fixed1(v : Double) -> String {
  if !is_finite(v) {
    return "0.0"
  }
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * 10.0).round().to_int64()
  let whole = scaled / 10L
  let frac = scaled % 10L
  if neg && scaled > 0L {
    "-\{whole}.\{frac}"
  } else {
    "\{whole}.\{frac}"
  }
}

///|
fn format_int_list(arr : Array[Int]) -> String {
  if arr.length() == 0 {
    return "none"
  }
  let sb = StringBuilder()
  for i = 0; i < arr.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_string("\{arr[i]}")
  }
  sb.to_string()
}

///|
/// Render an authored 16x16 SVG icon (1.5px stroke) paired with exact verdict text (`SWB4-125`).
pub fn render_verdict_badge_html(verdict : Verdict) -> String {
  let wire = verdict.to_wire_string()
  let shape = verdict.badge_shape()
  let role = verdict.badge_role()
  let glyph = match verdict {
    Proved =>
      "<circle cx=\"8\" cy=\"8\" r=\"6.2\" /><path d=\"M5.2 8.2L7.2 10.2L11 6.2\" />"
    Passed =>
      "<rect x=\"2.2\" y=\"2.2\" width=\"11.6\" height=\"11.6\" rx=\"2\" /><path d=\"M5.2 8.2L7.2 10.2L11 6.2\" />"
    Failed =>
      "<polygon points=\"5.4,1.8 10.6,1.8 14.2,5.4 14.2,10.6 10.6,14.2 5.4,14.2 1.8,10.6 1.8,5.4\" /><path d=\"M5.5 5.5L10.5 10.5M10.5 5.5L5.5 10.5\" />"
    Disproved =>
      "<polygon points=\"8,1.5 14.5,8 8,14.5 1.5,8\" /><path d=\"M5.5 10.5L10.5 5.5\" />"
    Counterexample =>
      "<polygon points=\"8,1.8 14.4,13.6 1.6,13.6\" /><path d=\"M8 5.6V9.2M8 11.4V11.8\" />"
    Timeout =>
      "<circle cx=\"8\" cy=\"8\" r=\"6.2\" /><path d=\"M8 4.4V8.2L10.6 9.8\" />"
    Unknown =>
      "<polygon points=\"4.5,2 11.5,2 14.5,8 11.5,14 4.5,14 1.5,8\" /><path d=\"M6.6 6.2C6.6 5.2 9.4 5.2 9.4 6.5C9.4 7.4 8 7.8 8 9M8 11.2V11.6\" />"
    Unsupported =>
      "<circle cx=\"8\" cy=\"8\" r=\"6.2\" /><path d=\"M3.8 12.2L12.2 3.8\" />"
    Cancelled =>
      "<rect x=\"2.4\" y=\"2.4\" width=\"11.2\" height=\"11.2\" rx=\"1.5\" /><rect x=\"5.5\" y=\"5.5\" width=\"5\" height=\"5\" />"
    ToolError =>
      "<path d=\"M2.5 13.5L7.8 8.2M10.5 2.5A3 3 0 0 0 7.2 6.8L9.2 8.8A3 3 0 0 0 13.5 5.5\" />"
  }
  "<span class=\"selune-verdict-badge selune-role-\{role}\" data-verdict=\"\{wire}\" data-shape=\"\{shape}\">" +
  "<svg width=\"16\" height=\"16\" viewBox=\"0 0 16 16\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\" aria-hidden=\"true\">\{glyph}</svg>" +
  "<span>\{wire}</span></span>"
}

///|
fn theme_palette(
  theme : SurfaceTheme,
) -> (String, String, String, String, String, String, String, String, String, String) {
  // (surface, container_low, container_high, on_surface, on_surface_variant,
  //  moonglow, silverfire, amethyst, amber, umbra)
  match theme {
    AstralMidnight =>
      (
        "#070B16", "#0D1528", "#1D2D4F", "#F0F5FC", "#B8C8DF", "#38E8C6",
        "#38BDF8", "#B79CFF", "#FBBF24", "#FF758F",
      )
    CelestialVellum =>
      (
        "#F7F9FC", "#FFFFFF", "#D4E0EE", "#0B1324", "#2E4260", "#08665E",
        "#035E91", "#6324C9", "#8A3B0B", "#AD1237",
      )
  }
}

///|
fn find_joint_pos(sample : PoseSample, name : String) -> Vec3? {
  for j in sample.joints {
    if j.name == name {
      return Some(j.position)
    }
  }
  None
}

///|
fn find_joint_contact(sample : PoseSample, name : String) -> Bool {
  for j in sample.joints {
    if j.name == name {
      return j.in_contact
    }
  }
  false
}

///|
fn has_frame_in(arr : Array[Int], f : Int) -> Bool {
  for x in arr {
    if x == f {
      return true
    }
  }
  false
}

///|
fn collect_all_trigger_frames(report : MotionMetricReport) -> Array[Int] {
  let out : Array[Int] = []
  for f in report.findings {
    for fr in f.triggering_frames {
      push_unique_int(out, fr)
    }
  }
  out
}

///|
/// Render a deterministic multi-frame SVG contact sheet (`SWB4-122`, `SWB4-125`).
/// Pure SVG with accessible `<title>` and `<desc>` (works with scripts disabled).
pub fn render_contact_sheet_svg(
  ctx : ReviewContext,
  samples : Array[PoseSample],
  report : MotionMetricReport,
  theme : SurfaceTheme,
) -> String {
  let (
    surface,
    container_low,
    container_high,
    on_surface,
    on_variant,
    moonglow,
    silverfire,
    _amethyst,
    _amber,
    umbra,
  ) = theme_palette(theme)
  let cols = 4
  let max_panels = 8
  let n = samples.length()
  let panel_indices : Array[Int] = []
  if n <= max_panels {
    for i = 0; i < n; i = i + 1 {
      panel_indices.push(i)
    }
  } else {
    for p = 0; p < max_panels; p = p + 1 {
      let idx = p * (n - 1) / (max_panels - 1)
      panel_indices.push(idx)
    }
  }
  let rows = (panel_indices.length() + cols - 1) / cols
  let tile_w = 170
  let tile_h = 152
  let gap = 12
  let pad = 16
  let svg_w = pad * 2 + cols * tile_w + (cols - 1) * gap
  let svg_h = pad * 2 + 28 + rows * tile_h + (if rows > 0 { (rows - 1) * gap } else { 0 })
  let flagged = collect_all_trigger_frames(report)

  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{svg_w} \{svg_h}\" width=\"\{svg_w}\" height=\"\{svg_h}\" role=\"img\" aria-label=\"Motion review contact sheet for \{escape_html(ctx.clip_id)}\">",
  )
  sb.write_string(
    "<title>Contact Sheet: \{escape_html(ctx.clip_id)} (\{escape_html(ctx.scene_revision)})</title>",
  )
  sb.write_string(
    "<desc>Sampled skeleton poses at \{ctx.rate.num}/\{ctx.rate.den} fps across \{n} captured frames. Verdict: \{report.overall_verdict.to_wire_string()}.</desc>",
  )
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"\{svg_w}\" height=\"\{svg_h}\" fill=\"\{surface}\" rx=\"8\" />",
  )
  sb.write_string(
    "<text x=\"\{pad}\" y=\"26\" fill=\"\{on_surface}\" font-family=\"Space Grotesk, system-ui, sans-serif\" font-size=\"13\" font-weight=\"600\">Contact Sheet — \{escape_html(ctx.clip_id)} (\{escape_html(ctx.scene_revision)}, \{ctx.rate.num}/\{ctx.rate.den} fps)</text>",
  )

  for idx_pos = 0; idx_pos < panel_indices.length(); idx_pos = idx_pos + 1 {
    let s = samples[panel_indices[idx_pos]]
    let col = idx_pos % cols
    let row = idx_pos / cols
    let ox = pad + col * (tile_w + gap)
    let oy = pad + 28 + row * (tile_h + gap)
    let is_flagged = has_frame_in(flagged, s.frame_index)
    let border_color = if is_flagged { umbra } else { container_high }

    sb.write_string("<g transform=\"translate(\{ox},\{oy})\">")
    sb.write_string(
      "<rect x=\"0\" y=\"0\" width=\"\{tile_w}\" height=\"\{tile_h}\" rx=\"6\" fill=\"\{container_low}\" stroke=\"\{border_color}\" stroke-width=\"1.5\" />",
    )

    // Side-view projection (Z -> horizontal, Y -> vertical) with ground line at y=118.
    let ground_px = 118.0
    let scale = 46.0
    let cx = 85.0
    sb.write_string(
      "<line x1=\"12\" y1=\"\{fmt_fixed1(ground_px)}\" x2=\"158\" y2=\"\{fmt_fixed1(ground_px)}\" stroke=\"\{container_high}\" stroke-width=\"1\" stroke-dasharray=\"3 3\" />",
    )

    let proj_x = fn(v : Vec3) -> String { fmt_fixed1(cx + (v.z + v.x * 0.4) * scale) }
    let proj_y = fn(v : Vec3) -> String { fmt_fixed1(ground_px - v.y * scale) }

    let draw_bone = fn(a_opt : Vec3?, b_opt : Vec3?, color : String) -> Unit {
      match (a_opt, b_opt) {
        (Some(a), Some(b)) =>
          sb.write_string(
            "<line x1=\"\{proj_x(a)}\" y1=\"\{proj_y(a)}\" x2=\"\{proj_x(b)}\" y2=\"\{proj_y(b)}\" stroke=\"\{color}\" stroke-width=\"2\" stroke-linecap=\"round\" />",
          )
        _ => ()
      }
    }

    let pelvis = find_joint_pos(s, "pelvis")
    let chest = find_joint_pos(s, "chest")
    let head = find_joint_pos(s, "head")
    let lfoot = find_joint_pos(s, "left_foot")
    let rfoot = find_joint_pos(s, "right_foot")
    let lhand = find_joint_pos(s, "left_hand")
    let rhand = find_joint_pos(s, "right_hand")

    draw_bone(pelvis, chest, on_surface)
    draw_bone(chest, head, on_surface)
    draw_bone(pelvis, lfoot, moonglow)
    draw_bone(pelvis, rfoot, silverfire)
    draw_bone(chest, lhand, moonglow)
    draw_bone(chest, rhand, silverfire)

    match head {
      Some(h) =>
        sb.write_string(
          "<circle cx=\"\{proj_x(h)}\" cy=\"\{proj_y(h)}\" r=\"4.5\" fill=\"none\" stroke=\"\{on_surface}\" stroke-width=\"1.5\" />",
        )
      None => ()
    }
    match lfoot {
      Some(lf) => {
        let col_lf = if lf.y < 0.0 { umbra } else if find_joint_contact(s, "left_foot") { moonglow } else { on_variant }
        sb.write_string(
          "<circle cx=\"\{proj_x(lf)}\" cy=\"\{proj_y(lf)}\" r=\"3.5\" fill=\"\{col_lf}\" />",
        )
      }
      None => ()
    }
    match rfoot {
      Some(rf) => {
        let col_rf = if rf.y < 0.0 { umbra } else if find_joint_contact(s, "right_foot") { silverfire } else { on_variant }
        sb.write_string(
          "<circle cx=\"\{proj_x(rf)}\" cy=\"\{proj_y(rf)}\" r=\"3.5\" fill=\"\{col_rf}\" />",
        )
      }
      None => ()
    }

    let badge_txt = if is_flagged { "FLAG" } else { "OK" }
    let badge_col = if is_flagged { umbra } else { moonglow }
    sb.write_string(
      "<text x=\"10\" y=\"136\" fill=\"\{on_surface}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10.5\">f\{s.frame_index} · \{s.sample_time.to_canonical_string()}s</text>",
    )
    sb.write_string(
      "<text x=\"160\" y=\"136\" text-anchor=\"end\" fill=\"\{badge_col}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10\" font-weight=\"600\">\{badge_txt}</text>",
    )
    sb.write_string("</g>")
  }
  sb.write_string("</svg>")
  sb.to_string()
}

///|
/// Render a deterministic SVG motion trail overlay for root, left_foot, and right_foot
/// trajectories with ground line and flagged frame markers (`SWB4-122`, `SWB4-125`).
pub fn render_trail_overlay_svg(
  ctx : ReviewContext,
  samples : Array[PoseSample],
  report : MotionMetricReport,
  theme : SurfaceTheme,
) -> String {
  let (
    surface,
    container_low,
    container_high,
    on_surface,
    on_variant,
    moonglow,
    silverfire,
    amethyst,
    _amber,
    umbra,
  ) = theme_palette(theme)
  let svg_w = 720
  let svg_h = 260
  let plot_x = 56.0
  let plot_y = 38.0
  let plot_w = 636.0
  let plot_h = 180.0
  let y_min = -0.15
  let y_max = 1.25
  let n = samples.length()
  let flagged = collect_all_trigger_frames(report)

  let map_x = fn(i : Int) -> String {
    let frac = if n <= 1 {
      0.0
    } else {
      i.to_double() / (n - 1).to_double()
    }
    fmt_fixed1(plot_x + frac * plot_w)
  }
  let map_y = fn(y_val : Double) -> String {
    let clamped = if y_val < y_min {
      y_min
    } else if y_val > y_max {
      y_max
    } else {
      y_val
    }
    let frac = (clamped - y_min) / (y_max - y_min)
    fmt_fixed1(plot_y + plot_h - frac * plot_h)
  }

  let build_poly = fn(extract : (PoseSample) -> Double) -> String {
    let ps = StringBuilder()
    for i = 0; i < n; i = i + 1 {
      if i > 0 {
        ps.write_char(' ')
      }
      ps.write_string("\{map_x(i)},\{map_y(extract(samples[i]))}")
    }
    ps.to_string()
  }

  let root_pts = build_poly(fn(s) { s.root_position.y })
  let lf_pts = build_poly(fn(s) {
    match find_joint_pos(s, "left_foot") {
      Some(v) => v.y
      None => 0.0
    }
  })
  let rf_pts = build_poly(fn(s) {
    match find_joint_pos(s, "right_foot") {
      Some(v) => v.y
      None => 0.0
    }
  })
  let ground_y_px = map_y(0.0)

  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{svg_w} \{svg_h}\" width=\"\{svg_w}\" height=\"\{svg_h}\" role=\"img\" aria-label=\"Motion trail overlay for \{escape_html(ctx.clip_id)}\">",
  )
  sb.write_string(
    "<title>Motion Trail Overlay: \{escape_html(ctx.clip_id)} (\{escape_html(ctx.scene_revision)})</title>",
  )
  sb.write_string(
    "<desc>Vertical height trajectories of root, left foot, and right foot over ground plane y=0.0m.</desc>",
  )
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"\{svg_w}\" height=\"\{svg_h}\" rx=\"8\" fill=\"\{surface}\" />",
  )
  sb.write_string(
    "<rect x=\"\{fmt_fixed1(plot_x)}\" y=\"\{fmt_fixed1(plot_y)}\" width=\"\{fmt_fixed1(plot_w)}\" height=\"\{fmt_fixed1(plot_h)}\" fill=\"\{container_low}\" stroke=\"\{container_high}\" stroke-width=\"1\" />",
  )
  sb.write_string(
    "<text x=\"\{fmt_fixed1(plot_x)}\" y=\"24\" fill=\"\{on_surface}\" font-family=\"Space Grotesk, system-ui, sans-serif\" font-size=\"13\" font-weight=\"600\">Trail Overlay (Y height vs Frame) — Root / Left Foot / Right Foot</text>",
  )
  sb.write_string(
    "<line x1=\"\{fmt_fixed1(plot_x)}\" y1=\"\{ground_y_px}\" x2=\"\{fmt_fixed1(plot_x + plot_w)}\" y2=\"\{ground_y_px}\" stroke=\"\{on_variant}\" stroke-width=\"1\" stroke-dasharray=\"4 3\" />",
  )
  sb.write_string(
    "<text x=\"\{fmt_fixed1(plot_x - 6.0)}\" y=\"\{ground_y_px}\" text-anchor=\"end\" fill=\"\{on_variant}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10\">0.0m</text>",
  )
  sb.write_string(
    "<polyline fill=\"none\" stroke=\"\{amethyst}\" stroke-width=\"2\" points=\"\{root_pts}\" />",
  )
  sb.write_string(
    "<polyline fill=\"none\" stroke=\"\{moonglow}\" stroke-width=\"2\" points=\"\{lf_pts}\" />",
  )
  sb.write_string(
    "<polyline fill=\"none\" stroke=\"\{silverfire}\" stroke-width=\"2\" points=\"\{rf_pts}\" />",
  )

  for i = 0; i < n; i = i + 1 {
    let f = samples[i].frame_index
    if has_frame_in(flagged, f) {
      let fx = map_x(i)
      sb.write_string(
        "<line x1=\"\{fx}\" y1=\"\{fmt_fixed1(plot_y)}\" x2=\"\{fx}\" y2=\"\{fmt_fixed1(plot_y + plot_h)}\" stroke=\"\{umbra}\" stroke-width=\"1.2\" stroke-dasharray=\"2 2\" />",
      )
      sb.write_string(
        "<circle cx=\"\{fx}\" cy=\"\{ground_y_px}\" r=\"4\" fill=\"\{umbra}\" />",
      )
    }
  }

  sb.write_string(
    "<text x=\"\{fmt_fixed1(plot_x)}\" y=\"242\" fill=\"\{amethyst}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10.5\">■ root.y</text>",
  )
  sb.write_string(
    "<text x=\"\{fmt_fixed1(plot_x + 90.0)}\" y=\"242\" fill=\"\{moonglow}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10.5\">■ left_foot.y</text>",
  )
  sb.write_string(
    "<text x=\"\{fmt_fixed1(plot_x + 210.0)}\" y=\"242\" fill=\"\{silverfire}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10.5\">■ right_foot.y</text>",
  )
  sb.write_string(
    "<text x=\"\{fmt_fixed1(plot_x + 345.0)}\" y=\"242\" fill=\"\{umbra}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10.5\">● flagged frames (\{format_int_list(flagged)})</text>",
  )
  sb.write_string("</svg>")
  sb.to_string()
}

///|
/// Render deterministic SVG metric plots for all 7 motion metrics with threshold
/// reference lines and exact peak annotations (`SWB4-122`, `SWB4-125`).
pub fn render_metric_plots_svg(
  report : MotionMetricReport,
  theme : SurfaceTheme,
) -> String {
  let (
    surface,
    container_low,
    container_high,
    on_surface,
    on_variant,
    moonglow,
    silverfire,
    _amethyst,
    amber,
    umbra,
  ) = theme_palette(theme)
  let count = report.findings.length()
  let row_h = 68
  let pad = 16
  let svg_w = 720
  let svg_h = pad * 2 + 26 + count * row_h

  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{svg_w} \{svg_h}\" width=\"\{svg_w}\" height=\"\{svg_h}\" role=\"img\" aria-label=\"Motion metric plots for \{escape_html(report.context.clip_id)}\">",
  )
  sb.write_string(
    "<title>Motion Metric Plots: \{escape_html(report.context.clip_id)}</title>",
  )
  sb.write_string(
    "<desc>Per-frame traces and threshold limits for velocity, acceleration, jerk, foot slide, ground penetration, root drift, and discontinuity.</desc>",
  )
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"\{svg_w}\" height=\"\{svg_h}\" rx=\"8\" fill=\"\{surface}\" />",
  )
  sb.write_string(
    "<text x=\"\{pad}\" y=\"26\" fill=\"\{on_surface}\" font-family=\"Space Grotesk, system-ui, sans-serif\" font-size=\"13\" font-weight=\"600\">Motion Metric Traces — Interval f\{report.sample_interval_start}..f\{report.sample_interval_end} (\{report.context.rate.num}/\{report.context.rate.den} fps)</text>",
  )

  for idx = 0; idx < count; idx = idx + 1 {
    let f = report.findings[idx]
    let oy = pad + 26 + idx * row_h
    let plot_x = 220.0
    let plot_y = (oy + 10).to_double()
    let plot_w = 472.0
    let plot_h = 44.0
    let line_color = if f.verdict.is_positive_pass() {
      silverfire
    } else {
      umbra
    }
    let scale_max = double_max(
      double_max(f.measured_peak, f.threshold) * 1.15,
      0.001,
    )

    sb.write_string(
      "<rect x=\"\{pad}\" y=\"\{oy + 4}\" width=\"\{svg_w - pad * 2}\" height=\"\{row_h - 8}\" rx=\"6\" fill=\"\{container_low}\" stroke=\"\{container_high}\" stroke-width=\"1\" />",
    )
    sb.write_string(
      "<text x=\"\{pad + 10}\" y=\"\{oy + 24}\" fill=\"\{on_surface}\" font-family=\"Inter, system-ui, sans-serif\" font-size=\"11.5\" font-weight=\"600\">\{escape_html(f.label)}</text>",
    )
    let status_col = if f.verdict.is_positive_pass() { moonglow } else { umbra }
    sb.write_string(
      "<text x=\"\{pad + 10}\" y=\"\{oy + 42}\" fill=\"\{on_variant}\" font-family=\"JetBrains Mono, monospace\" font-size=\"10\">peak \{fmt_fixed3(f.measured_peak)} / \{fmt_fixed3(f.threshold)} \{escape_html(f.unit)}</text>",
    )
    sb.write_string(
      "<text x=\"\{pad + 10}\" y=\"\{oy + 55}\" fill=\"\{status_col}\" font-family=\"JetBrains Mono, monospace\" font-size=\"9.5\">\{f.verdict.to_wire_string()} (frames: \{format_int_list(f.triggering_frames)})</text>",
    )

    let thresh_y = plot_y + plot_h - f.threshold / scale_max * plot_h
    sb.write_string(
      "<line x1=\"\{fmt_fixed1(plot_x)}\" y1=\"\{fmt_fixed1(thresh_y)}\" x2=\"\{fmt_fixed1(plot_x + plot_w)}\" y2=\"\{fmt_fixed1(thresh_y)}\" stroke=\"\{amber}\" stroke-width=\"1\" stroke-dasharray=\"4 3\" />",
    )

    let m = f.per_frame_values.length()
    if m > 0 {
      let pts = StringBuilder()
      for k = 0; k < m; k = k + 1 {
        if k > 0 {
          pts.write_char(' ')
        }
        let frac = if m <= 1 {
          0.0
        } else {
          k.to_double() / (m - 1).to_double()
        }
        let px = plot_x + frac * plot_w
        let py = plot_y + plot_h - f.per_frame_values[k] / scale_max * plot_h
        pts.write_string("\{fmt_fixed1(px)},\{fmt_fixed1(py)}")
      }
      sb.write_string(
        "<polyline fill=\"none\" stroke=\"\{line_color}\" stroke-width=\"1.8\" points=\"\{pts.to_string()}\" />",
      )
    }
  }
  sb.write_string("</svg>")
  sb.to_string()
}

///|
/// Render a complete, scripts-disabled Read-mode semantic HTML evidence report (`SWB4-125`).
/// Preserves Selûne `ref -> sys -> comp` tokens (`--selune-sys-*`), `72ch` column,
/// `32px-48px` heading separation, semantic tables with `<caption>`, `<figure>` +
/// `<figcaption>`, provenance `<dl>`, and 10-value SVG verdict badges. Zero `<script>`,
/// zero `<canvas>`, zero inline handlers.
pub fn render_review_report_html(
  ctrl : ReviewController,
  samples : Array[PoseSample],
  report : MotionMetricReport,
  theme : SurfaceTheme,
) -> String {
  let (
    surface,
    container_low,
    container_high,
    on_surface,
    on_variant,
    moonglow,
    silverfire,
    amethyst,
    amber,
    umbra,
  ) = theme_palette(theme)
  let ctx = ctrl.context
  let contact_svg = render_contact_sheet_svg(ctx, samples, report, theme)
  let trail_svg = render_trail_overlay_svg(ctx, samples, report, theme)
  let plots_svg = render_metric_plots_svg(report, theme)

  let (blender_digest, browser_digest, checklist_id, report_digest) = match
    ctrl.attached_evidence {
    Some(ev) =>
      (
        ev.blender_capture_digest,
        ev.browser_capture_digest,
        ev.checklist_id,
        ev.metric_report_digest,
      )
    None => ("unattached", "unattached", "none", "unattached")
  }
  let approval_summary = match ctrl.polish_approval {
    Some(rec) =>
      "Approved by \{rec.actor_id} at \{rec.timestamp_utc} (interventions: \{rec.intervention_count}, criteria: \{rec.criteria_version})"
    None => "Pending explicit human final polish approval"
  }

  let sb = StringBuilder()
  sb.write_string("<!DOCTYPE html>\n<html lang=\"en\" data-theme=\"\{theme.to_wire_string()}\">\n<head>\n")
  sb.write_string("<meta charset=\"utf-8\" />\n")
  sb.write_string("<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />\n")
  sb.write_string("<title>Jenevelle v4 Motion Review — \{escape_html(ctx.clip_id)} (\{escape_html(ctx.scene_revision)})</title>\n")
  sb.write_string("<style>\n")
  sb.write_string(":root {\n")
  sb.write_string("  --selune-ref-surface: \{surface};\n")
  sb.write_string("  --selune-ref-container-low: \{container_low};\n")
  sb.write_string("  --selune-ref-container-high: \{container_high};\n")
  sb.write_string("  --selune-ref-on-surface: \{on_surface};\n")
  sb.write_string("  --selune-ref-on-surface-variant: \{on_variant};\n")
  sb.write_string("  --selune-ref-moonglow: \{moonglow};\n")
  sb.write_string("  --selune-ref-silverfire: \{silverfire};\n")
  sb.write_string("  --selune-ref-amethyst: \{amethyst};\n")
  sb.write_string("  --selune-ref-amber: \{amber};\n")
  sb.write_string("  --selune-ref-umbra: \{umbra};\n")
  sb.write_string("  --selune-sys-surface: var(--selune-ref-surface);\n")
  sb.write_string("  --selune-sys-surface-container-low: var(--selune-ref-container-low);\n")
  sb.write_string("  --selune-sys-surface-container-high: var(--selune-ref-container-high);\n")
  sb.write_string("  --selune-sys-on-surface: var(--selune-ref-on-surface);\n")
  sb.write_string("  --selune-sys-on-surface-variant: var(--selune-ref-on-surface-variant);\n")
  sb.write_string("  --selune-sys-primary: var(--selune-ref-moonglow);\n")
  sb.write_string("  --selune-sys-secondary: var(--selune-ref-silverfire);\n")
  sb.write_string("  --selune-sys-tertiary: var(--selune-ref-amethyst);\n")
  sb.write_string("  --selune-sys-warning: var(--selune-ref-amber);\n")
  sb.write_string("  --selune-sys-error: var(--selune-ref-umbra);\n")
  sb.write_string("  --selune-comp-read-measure: 72ch;\n")
  sb.write_string("}\n")
  sb.write_string("body { margin: 0; background: var(--selune-sys-surface); color: var(--selune-sys-on-surface); font-family: 'Inter', system-ui, sans-serif; line-height: 1.6; }\n")
  sb.write_string("main.selune-read-surface { max-width: var(--selune-comp-read-measure); margin: 0 auto; padding: 2rem 1.25rem 4rem; }\n")
  sb.write_string("h1, h2 { font-family: 'Space Grotesk', system-ui, sans-serif; text-wrap: balance; margin-block-start: 2.5rem; margin-block-end: 0.75rem; }\n")
  sb.write_string("h1 { margin-block-start: 0; font-size: 1.75rem; }\n")
  sb.write_string(".mono { font-family: 'JetBrains Mono', ui-monospace, monospace; font-variant-numeric: tabular-nums slashed-zero; }\n")
  sb.write_string("dl.provenance-list { display: grid; grid-template-columns: max-content 1fr; gap: 0.4rem 1rem; padding: 1rem; background: var(--selune-sys-surface-container-low); border: 1px solid var(--selune-sys-surface-container-high); border-radius: 6px; }\n")
  sb.write_string("dl.provenance-list dt { color: var(--selune-sys-on-surface-variant); font-weight: 600; }\n")
  sb.write_string("dl.provenance-list dd { margin: 0; overflow-wrap: anywhere; }\n")
  sb.write_string("table { width: 100%; border-collapse: collapse; margin-block: 1rem; background: var(--selune-sys-surface-container-low); border: 1px solid var(--selune-sys-surface-container-high); }\n")
  sb.write_string("caption { text-align: left; font-weight: 600; color: var(--selune-sys-on-surface-variant); margin-block-end: 0.5rem; }\n")
  sb.write_string("th, td { padding: 0.55rem 0.65rem; border-bottom: 1px solid var(--selune-sys-surface-container-high); text-align: left; vertical-align: top; }\n")
  sb.write_string("figure { margin: 1.5rem 0; padding: 0.75rem; background: var(--selune-sys-surface-container-low); border: 1px solid var(--selune-sys-surface-container-high); border-radius: 6px; }\n")
  sb.write_string("figure svg { max-width: 100%; height: auto; display: block; }\n")
  sb.write_string("figcaption { margin-top: 0.6rem; font-size: 0.9rem; color: var(--selune-sys-on-surface-variant); }\n")
  sb.write_string(".selune-verdict-badge { display: inline-flex; align-items: center; gap: 0.35rem; padding: 0.15rem 0.5rem; border-radius: 4px; border: 1px solid currentColor; font-family: 'JetBrains Mono', monospace; font-size: 0.8rem; font-weight: 600; }\n")
  sb.write_string(".selune-role-moonglow { color: var(--selune-sys-primary); }\n")
  sb.write_string(".selune-role-silverfire { color: var(--selune-sys-secondary); }\n")
  sb.write_string(".selune-role-amethyst { color: var(--selune-sys-tertiary); }\n")
  sb.write_string(".selune-role-amber { color: var(--selune-sys-warning); }\n")
  sb.write_string(".selune-role-umbra { color: var(--selune-sys-error); }\n")
  sb.write_string(".selune-role-neutral { color: var(--selune-sys-on-surface-variant); }\n")
  sb.write_string("</style>\n</head>\n<body>\n")
  sb.write_string("<main class=\"selune-read-surface\" data-surface-mode=\"read\" data-theme=\"\{theme.to_wire_string()}\">\n")
  sb.write_string("<header>\n")
  sb.write_string("<h1>Motion Review Evidence — \{escape_html(ctx.clip_id)}</h1>\n")
  sb.write_string("<p>Overall Technical Verdict: \{render_verdict_badge_html(report.overall_verdict)} · Stage: <strong class=\"mono\">\{ctrl.stage.to_wire_string()}</strong></p>\n")
  sb.write_string("</header>\n")

  // 1. Provenance section
  sb.write_string("<section data-section=\"provenance\" aria-labelledby=\"h-provenance\">\n")
  sb.write_string("<h2 id=\"h-provenance\">Revision and Capture Provenance</h2>\n")
  sb.write_string("<dl class=\"provenance-list\">\n")
  sb.write_string("<dt>Scene Revision</dt><dd class=\"mono\">\{escape_html(ctx.scene_revision)}</dd>\n")
  sb.write_string("<dt>Artifact Digest</dt><dd class=\"mono\">\{escape_html(ctx.artifact_digest)}</dd>\n")
  sb.write_string("<dt>Clip Identity</dt><dd class=\"mono\">\{escape_html(ctx.clip_id)}</dd>\n")
  sb.write_string("<dt>Sample Clock</dt><dd class=\"mono\">\{ctx.rate.num}/\{ctx.rate.den} fps (frames \{report.sample_interval_start}..\{report.sample_interval_end}, count \{report.sample_count})</dd>\n")
  sb.write_string("<dt>Criteria Version</dt><dd class=\"mono\">\{escape_html(ctx.criteria_version)}</dd>\n")
  sb.write_string("<dt>Blender Capture Digest</dt><dd class=\"mono\">\{escape_html(blender_digest)}</dd>\n")
  sb.write_string("<dt>Browser Capture Digest</dt><dd class=\"mono\">\{escape_html(browser_digest)}</dd>\n")
  sb.write_string("<dt>Checklist &amp; Report Digest</dt><dd class=\"mono\">\{escape_html(checklist_id)} · \{escape_html(report_digest)}</dd>\n")
  sb.write_string("</dl>\n</section>\n")

  // 2. Semantic Motion Metrics Table
  sb.write_string("<section data-section=\"metrics\" aria-labelledby=\"h-metrics\">\n")
  sb.write_string("<h2 id=\"h-metrics\">Motion Metrics and Threshold Findings</h2>\n")
  sb.write_string("<table>\n")
  sb.write_string("<caption>Deterministic motion metrics evaluated over frames \{report.sample_interval_start}..\{report.sample_interval_end} at \{ctx.rate.num}/\{ctx.rate.den} fps.</caption>\n")
  sb.write_string("<thead><tr><th scope=\"col\">Metric</th><th scope=\"col\">Peak</th><th scope=\"col\">Threshold</th><th scope=\"col\">Unit</th><th scope=\"col\">Triggering Frames</th><th scope=\"col\">Verdict</th></tr></thead>\n")
  sb.write_string("<tbody>\n")
  for f in report.findings {
    sb.write_string("<tr>")
    sb.write_string("<td>\{escape_html(f.label)}</td>")
    sb.write_string("<td class=\"mono\">\{fmt_fixed3(f.measured_peak)}</td>")
    sb.write_string("<td class=\"mono\">\{fmt_fixed3(f.threshold)}</td>")
    sb.write_string("<td class=\"mono\">\{escape_html(f.unit)}</td>")
    sb.write_string("<td class=\"mono\">\{escape_html(format_int_list(f.triggering_frames))}</td>")
    sb.write_string("<td>\{render_verdict_badge_html(f.verdict)}</td>")
    sb.write_string("</tr>\n")
  }
  sb.write_string("</tbody>\n</table>\n</section>\n")

  // 3. Captioned Contact Sheet Figure
  sb.write_string("<section data-section=\"contact-sheet\" aria-labelledby=\"h-contact-sheet\">\n")
  sb.write_string("<h2 id=\"h-contact-sheet\">Contact Sheet</h2>\n")
  sb.write_string("<figure data-figure=\"contact-sheet\">\n")
  sb.write_string(contact_svg)
  sb.write_string("\n<figcaption>Pinned rational keyframe contact sheet for \{escape_html(ctx.clip_id)} (\{escape_html(ctx.scene_revision)}) at \{ctx.rate.num}/\{ctx.rate.den} fps with contact indicators and flagged-frame borders.</figcaption>\n")
  sb.write_string("</figure>\n</section>\n")

  // 4. Captioned Trail Overlay Figure
  sb.write_string("<section data-section=\"trail-overlay\" aria-labelledby=\"h-trail-overlay\">\n")
  sb.write_string("<h2 id=\"h-trail-overlay\">Motion Trail Overlay</h2>\n")
  sb.write_string("<figure data-figure=\"trail-overlay\">\n")
  sb.write_string(trail_svg)
  sb.write_string("\n<figcaption>Root and bilateral foot elevation trajectories over the y=0.0m ground plane across frames \{report.sample_interval_start}..\{report.sample_interval_end}.</figcaption>\n")
  sb.write_string("</figure>\n</section>\n")

  // 5. Captioned Metric Plots Figure
  sb.write_string("<section data-section=\"metric-plots\" aria-labelledby=\"h-metric-plots\">\n")
  sb.write_string("<h2 id=\"h-metric-plots\">Per-Frame Metric Plots</h2>\n")
  sb.write_string("<figure data-figure=\"metric-plots\">\n")
  sb.write_string(plots_svg)
  sb.write_string("\n<figcaption>Per-frame velocity, acceleration, jerk, foot-slide, penetration, root-drift, and discontinuity traces against declared thresholds.</figcaption>\n")
  sb.write_string("</figure>\n</section>\n")

  // 6. Review Stage Progression & Human Final Approval Record
  sb.write_string("<section data-section=\"approval\" aria-labelledby=\"h-approval\">\n")
  sb.write_string("<h2 id=\"h-approval\">Review Stage Progression and Human Approval</h2>\n")
  sb.write_string("<p>\{escape_html(approval_summary)}</p>\n")
  sb.write_string("<p class=\"mono\">Recorded manual interventions: \{ctrl.interventions.length()}</p>\n")
  sb.write_string("<table>\n")
  sb.write_string("<caption>Stage transition audit log for \{escape_html(ctx.clip_id)}.</caption>\n")
  sb.write_string("<thead><tr><th scope=\"col\">From</th><th scope=\"col\">To</th><th scope=\"col\">Revision</th><th scope=\"col\">Checklist</th><th scope=\"col\">Actor</th><th scope=\"col\">Reason</th></tr></thead>\n")
  sb.write_string("<tbody>\n")
  if ctrl.history.length() == 0 {
    sb.write_string("<tr><td colspan=\"6\">No stage transitions recorded yet (Draft).</td></tr>\n")
  } else {
    for h in ctrl.history {
      sb.write_string("<tr>")
      sb.write_string("<td class=\"mono\">\{h.from_stage.to_wire_string()}</td>")
      sb.write_string("<td class=\"mono\">\{h.to_stage.to_wire_string()}</td>")
      sb.write_string("<td class=\"mono\">\{escape_html(h.scene_revision)}</td>")
      sb.write_string("<td class=\"mono\">\{escape_html(h.checklist_id)}</td>")
      sb.write_string("<td class=\"mono\">\{escape_html(h.approval_actor_id)}</td>")
      sb.write_string("<td>\{escape_html(h.reason)}</td>")
      sb.write_string("</tr>\n")
    }
  }
  sb.write_string("</tbody>\n</table>\n</section>\n")
  sb.write_string("</main>\n</body>\n</html>\n")
  sb.to_string()
}

///|
/// Summary emitted by the semantic Read-surface auditor (`SWB4-125`).
#derive(Eq, Debug)
pub(all) struct SemanticAuditSummary {
  has_read_surface : Bool
  table_count : Int
  table_caption_count : Int
  figure_count : Int
  figcaption_count : Int
  has_provenance : Bool
  has_read_measure : Bool
  reading_order_valid : Bool
  verdict : Verdict
}

///|
fn count_occurrences(haystack : String, needle : String) -> Int {
  if needle.length() == 0 {
    return 0
  }
  let mut count = 0
  let mut start = 0
  let hlen = haystack.length()
  let nlen = needle.length()
  while start + nlen <= hlen {
    match haystack[start:].find(needle) {
      Some(rel) => {
        count = count + 1
        start = start + rel + nlen
      }
      None => break
    }
  }
  count
}

///|
/// Audit a rendered Read-surface HTML document for `SWB4-125` compliance:
/// zero `<script>`, zero `<canvas>`, semantic `<main>`, `<table>` with `<caption>`,
/// every `<figure>` paired with `<figcaption>`, provenance metadata, Read-mode
/// 65-75ch column, verdict badges, and strictly ordered reading sections.
pub fn audit_readable_surface(
  html : String,
) -> Result[SemanticAuditSummary, ReviewError] {
  if html.contains("<script") || html.contains("<SCRIPT") {
    return Err(SemanticSurfaceViolation("forbidden-script-tag"))
  }
  if html.contains("<canvas") || html.contains("<CANVAS") {
    return Err(SemanticSurfaceViolation("forbidden-canvas-only-evidence"))
  }
  if !html.contains("<main") || !html.contains("data-surface-mode=\"read\"") {
    return Err(SemanticSurfaceViolation("missing-read-main-landmark"))
  }
  if !html.contains("<h1>") && !html.contains("<h1 ") {
    return Err(SemanticSurfaceViolation("missing-h1-heading"))
  }
  let has_read_measure = html.contains("72ch") ||
    html.contains("70ch") ||
    html.contains("68ch") ||
    html.contains("65ch") ||
    html.contains("75ch")
  if !has_read_measure {
    return Err(SemanticSurfaceViolation("missing-65-75ch-read-measure"))
  }
  let table_count = count_occurrences(html, "<table")
  let table_caption_count = count_occurrences(html, "<caption")
  if table_count <= 0 {
    return Err(SemanticSurfaceViolation("missing-semantic-table"))
  }
  if table_caption_count < table_count {
    return Err(SemanticSurfaceViolation("missing-table-caption"))
  }
  let figure_count = count_occurrences(html, "<figure")
  let figcaption_count = count_occurrences(html, "<figcaption>")
  if figure_count <= 0 {
    return Err(SemanticSurfaceViolation("missing-semantic-figure"))
  }
  if figcaption_count < figure_count {
    return Err(SemanticSurfaceViolation("missing-figcaption"))
  }
  if html.contains("<figcaption></figcaption>") {
    return Err(SemanticSurfaceViolation("empty-figcaption"))
  }
  let has_provenance = html.contains("data-section=\"provenance\"") &&
    html.contains("Scene Revision") &&
    html.contains("Artifact Digest")
  if !has_provenance {
    return Err(SemanticSurfaceViolation("missing-provenance-section"))
  }
  if !html.contains("data-verdict=\"") {
    return Err(SemanticSurfaceViolation("missing-verdict-badge"))
  }
  let idx_h1 = html.find("<h1")
  let idx_prov = html.find("data-section=\"provenance\"")
  let idx_metrics = html.find("data-section=\"metrics\"")
  let idx_contact = html.find("data-section=\"contact-sheet\"")
  let idx_approval = html.find("data-section=\"approval\"")
  let reading_order_valid = match
    (idx_h1, idx_prov, idx_metrics, idx_contact, idx_approval) {
    (Some(a), Some(b), Some(c), Some(d), Some(e)) =>
      a < b && b < c && c < d && d < e
    _ => false
  }
  if !reading_order_valid {
    return Err(SemanticSurfaceViolation("invalid-reading-order"))
  }
  Ok({
    has_read_surface: true,
    table_count,
    table_caption_count,
    figure_count,
    figcaption_count,
    has_provenance,
    has_read_measure,
    reading_order_valid,
    verdict: Passed,
  })
}

///|
/// Negative-control mutant (`SWB4-125`): canvas-only contact sheet that hides
/// evidence when scripts are disabled. MUST fail `audit_readable_surface`.
pub fn render_canvas_only_mutant_html(ctx : ReviewContext) -> String {
  "<!DOCTYPE html><html lang=\"en\"><body><main data-surface-mode=\"read\"><h1>\{escape_html(ctx.clip_id)}</h1><canvas id=\"contact-sheet\" width=\"640\" height=\"360\"></canvas></main></body></html>"
}

///|
/// Negative-control mutant (`SWB4-125`): report figure with missing `<figcaption>`.
/// MUST fail `audit_readable_surface`.
pub fn render_missing_caption_mutant_html(
  ctrl : ReviewController,
  samples : Array[PoseSample],
  report : MotionMetricReport,
) -> String {
  let valid = render_review_report_html(ctrl, samples, report, AstralMidnight)
  // Strip all `<figcaption>` tags to simulate a missing caption defect.
  let sb = StringBuilder()
  let mut cursor = 0
  let total = valid.length()
  while cursor < total {
    match valid[cursor:].find("<figcaption>") {
      Some(rel_start) => {
        sb.write_string(valid[cursor:cursor + rel_start].to_owned())
        let after_open = cursor + rel_start + 12
        match valid[after_open:].find("</figcaption>") {
          Some(rel_end) => cursor = after_open + rel_end + 13
          None => break
        }
      }
      None => {
        sb.write_string(valid[cursor:].to_owned())
        break
      }
    }
  }
  sb.to_string()
}
