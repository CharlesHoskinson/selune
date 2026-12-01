///|
/// Deterministic integer-only layout engine, standalone pure-MoonBit SVG exporter
/// (Design Language v2 Midnight & Vellum tokens, embedded `<style>` fallbacks,
/// per-figure namespaced SVG IDs, WAI-ARIA 1.2 `role="img"`, three wire weights
/// `2.5`/`1.75`/`1.25`, lock glyphs on `Secret` ports, four distinct frame borders,
/// ordered State-Rail Lanes, Amethyst `≠` for evidenced non-commutativity, `?` for
/// unknown faces, Rose error strictly for counterfactual overlays, rounded pill
/// backdrops behind wire/arrow labels, auto-sized boxes/frames/headers, non-crossing
/// Functor & Assurance ordering, and crisp Unicode math typography), plus canonical
/// JSON envelope (`silverfire.cat.v1` with `reading_order_outline`) invariant under
/// node/wire table permutation and bit-identical across all 4 targets.

///|
#derive(Eq, Debug)
pub(all) enum Theme {
  Midnight
  Vellum
}

///|
pub fn Theme::label(self : Theme) -> String {
  match self {
    Midnight => "midnight"
    Vellum => "vellum"
  }
}

///|
priv struct ThemePalette {
  bg : String
  surface : String
  surface_box : String
  border : String
  text : String
  muted : String
  primary : String
  secondary : String
  tertiary : String
  warning : String
  error : String
}

///|
fn palette_for(theme : Theme) -> ThemePalette {
  match theme {
    Midnight =>
      {
        bg: "#0B1120",
        surface: "#111A2E",
        surface_box: "#16223A",
        border: "#2D3F5E",
        text: "#F1F5F9",
        muted: "#94A3B8",
        primary: "#38E8C6",
        secondary: "#38BDF8",
        tertiary: "#B79CFF",
        warning: "#FBBF24",
        error: "#FF758F",
      }
    Vellum =>
      {
        bg: "#FAF8F5",
        surface: "#F2EEE7",
        surface_box: "#FFFFFF",
        border: "#CBD5E1",
        text: "#0F172A",
        muted: "#475569",
        primary: "#08665E",
        secondary: "#035E91",
        tertiary: "#6324C9",
        warning: "#8A3B0B",
        error: "#AD1237",
      }
  }
}

///|
#derive(Eq, Debug)
pub(all) struct LayoutBox {
  id : String
  kind : String
  frame_style : String
  label : String
  sublabel : String
  x : Int
  y : Int
  w : Int
  h : Int
}

///|
#derive(Eq, Debug)
pub(all) struct LayoutEdge {
  id : String
  kind : String
  label : String
  x1 : Int
  y1 : Int
  cx : Int
  cy : Int
  x2 : Int
  y2 : Int
  badge : String
  is_secret : Bool
  is_self_loop : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct LayoutStateRail {
  rail_name : String
  y : Int
  x_start : Int
  x_end : Int
  taps : Array[(String, Int, Int)]
}

///|
#derive(Eq, Debug)
pub(all) struct LayoutPanel {
  id : String
  title : String
  stroke_role : String
  x : Int
  y : Int
  w : Int
  h : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ReadingOutlineItem {
  id : String
  kind : String
  label : String
  sentence : String
}

///|
#derive(Eq, Debug)
pub(all) struct DiagramLayout {
  width : Int
  height : Int
  wall_x : Int
  panels : Array[LayoutPanel]
  boxes : Array[LayoutBox]
  edges : Array[LayoutEdge]
  state_rails : Array[LayoutStateRail]
}

///|
fn max_int(a : Int, b : Int) -> Int {
  if a >= b {
    a
  } else {
    b
  }
}

///|
fn min_int(a : Int, b : Int) -> Int {
  if a <= b {
    a
  } else {
    b
  }
}

///|
fn replace_substr(s : String, pat : String, repl : String) -> String {
  let s_chars : Array[Char] = []
  for ch in s {
    s_chars.push(ch)
  }
  let p_chars : Array[Char] = []
  for ch in pat {
    p_chars.push(ch)
  }
  let n = s_chars.length()
  let m = p_chars.length()
  if m == 0 || m > n {
    return s
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < n {
    let mut matched = false
    if i + m <= n {
      matched = true
      for j = 0; j < m; j = j + 1 {
        if s_chars[i + j] != p_chars[j] {
          matched = false
          break
        }
      }
    }
    if matched {
      sb.write_string(repl)
      i = i + m
    } else {
      sb.write_char(s_chars[i])
      i = i + 1
    }
  }
  sb.to_string()
}

///|
/// Format displayed SVG labels with crisp Unicode mathematical typography while
/// keeping canonical JSON IDs, keys, and semantic digests clean ASCII.
fn math_unicode(s : String) -> String {
  let mut out = s
  out = replace_substr(out, "(x)_Z", "⊗ℤ")
  out = replace_substr(out, " (x) ", " ⊗ ")
  out = replace_substr(out, "(x)", "⊗")
  out = replace_substr(out, " x_R ", " ×_R ")
  out = replace_substr(out, " x ", " × ")
  out = replace_substr(out, "->>", "↠")
  out = replace_substr(out, ">->", "↪")
  out = replace_substr(out, "=>", "⇒")
  out = replace_substr(out, "->", "→")
  out = replace_substr(out, "!=", "≠")
  out = replace_substr(out, "~=", "≅")
  out = replace_substr(out, "<=1", "≤1")
  out = replace_substr(out, ">=1", "≥1")
  out = replace_substr(out, "<=", "≤")
  out = replace_substr(out, "exists!", "∃!")
  out = replace_substr(out, "<f, g>", "⟨f, g⟩")
  out = replace_substr(out, "<pi_1, pi_2>", "⟨π₁, π₂⟩")
  out = replace_substr(out, "[h1, h2]", "[h₁, h₂]")
  out = replace_substr(out, "[iota_1, iota_2]", "[ι₁, ι₂]")
  out = replace_substr(out, "iota_1", "ι₁")
  out = replace_substr(out, "iota_2", "ι₂")
  out = replace_substr(out, "Mod(Z)", "Mod(ℤ)")
  out = replace_substr(out, "G1_PoP", "𝔾₁ᴾᵒᴾ")
  out = replace_substr(out, "Delta_R", "Δᴿ")
  out = replace_substr(out, "Delta_c", "Δᶜ")
  out = replace_substr(out, "Delta_r", "Δʳ")
  out = replace_substr(out, "Delta_", "Δ")
  out = replace_substr(out, "Delta", "Δ")
  out = replace_substr(out, "sigma", "σ")
  out = replace_substr(out, "eta_prop", "ηₚᵣₒₚ")
  out = replace_substr(out, "eta_pruned", "ηₚᵣᵤₙₑ")
  out = replace_substr(out, "eta_", "η")
  out = replace_substr(out, "eta:", "η:")
  out = replace_substr(out, "(eta)", "(η)")
  out = replace_substr(out, "pi × pi", "π × π")
  out = replace_substr(out, "pi (projective class)", "π (projective class)")
  out = replace_substr(out, "pi (projectivize)", "π (projectivize)")
  out = replace_substr(out, "pi_PoP", "π_PoP")
  out = replace_substr(out, "pi o ", "π ∘ ")
  out = replace_substr(out, " o ", " ∘ ")
  out = replace_substr(out, "pi_1", "π₁")
  out = replace_substr(out, "pi_2", "π₂")
  out = replace_substr(out, "e~", "ẽ")
  out = replace_substr(out, "RCB_add", "addᴿᶜᴮ")
  out = replace_substr(out, "can_p", "canₚ")
  out = replace_substr(out, "id_(X/C_2)", "id(X/C₂)")
  out = replace_substr(out, "id_oblig", "id")
  out = replace_substr(out, "id_pool", "id")
  out = replace_substr(out, "normalize_low_s", "normₛ")
  out = replace_substr(out, "+_79", "+₇₉")
  out = replace_substr(out, "+_67", "+₆₇")
  out = replace_substr(out, "C*", "𝒞×")
  out = replace_substr(out, " U {O}", " ∪ {𝒪}")
  out = replace_substr(out, "F_p", "𝔽ₚ")
  out = replace_substr(out, "F_n^2", "𝔽ₙ²")
  out = replace_substr(out, "F_n", "𝔽ₙ")
  out = replace_substr(out, "F_q*", "𝔽_q×")
  out = replace_substr(out, "F_79", "𝔽₇₉")
  out = replace_substr(out, "F_67", "𝔽₆₇")
  out = replace_substr(out, "C_2", "C₂")
  out = replace_substr(out, "u1", "u₁")
  out = replace_substr(out, "u2", "u₂")
  out = replace_substr(out, "h1", "h₁")
  out = replace_substr(out, "h2", "h₂")
  out = replace_substr(out, "c1", "c₁")
  out = replace_substr(out, "c2", "c₂")
  out = replace_substr(out, "z1", "z₁")
  out = replace_substr(out, "z2", "z₂")
  out = replace_substr(out, "g_1", "g₁")
  out = replace_substr(out, "g_2", "g₂")
  out = replace_substr(out, ", g2)", ", g₂)")
  out = replace_substr(out, "G_1", "𝔾₁")
  out = replace_substr(out, "G_2", "𝔾₂")
  out = replace_substr(out, "G_T", "𝔾ₜ")
  out = replace_substr(out, "GT", "𝔾ₜ")
  out = replace_substr(out, "G1", "𝔾₁")
  out = replace_substr(out, "G2", "𝔾₂")
  out = replace_substr(out, "^(-1)", "⁻¹")
  out = replace_substr(out, "y^2", "y²")
  out = replace_substr(out, "x^3", "x³")
  out = replace_substr(out, "^2", "²")
  out = replace_substr(out, "d*u₂", "d·u₂")
  out
}

///|
fn display_badge_unicode(badge : String) -> String {
  match badge {
    "<=1" => "≤1"
    ">=1" => "≥1"
    "w" => "ω"
    "->>" => "↠"
    ">->" => "↪"
    "~=" => "≅"
    other => math_unicode(other)
  }
}

///|
fn display_char_len(s : String) -> Int {
  let mut n = 0
  for _ in s {
    n = n + 1
  }
  n
}

///|
fn smc_box_sublabel(cell : StringCell) -> String {
  let cls_tag = match cell.box_class {
    Pure => "Pure"
    Causal => "Causal"
    Effectful(rs) => "Eff:" + join_strs(rs, ",")
  }
  let dec_tag = if cell.declassifies { " [DECLASS]" } else { "" }
  cls_tag + dec_tag
}

///|
fn layout_string_diagram(v : ValidatedStringDiagram) -> DiagramLayout {
  let d = v.diagram()
  let layers = v.topological_layers()
  let rail_scheds = v.state_rail_schedules()
  let num_layers = layers.length()
  let cell_map : Map[String, StringCell] = Map([])
  let cell_layer : Map[String, Int] = Map([])
  for c in d.cells {
    cell_map.set(c.id, c)
  }
  for li = 0; li < num_layers; li = li + 1 {
    for cid in layers[li] {
      cell_layer.set(cid, li)
    }
  }

  // 1. Auto-size each box cleanly from title & subtitle lengths + 36px port pitch
  let cell_size : Map[String, (Int, Int)] = Map([])
  let layer_max_w : Array[Int] = []
  let mut max_row_h = 104
  let mut max_rows = max_int(d.inputs.length(), d.outputs.length())
  for li = 0; li < num_layers; li = li + 1 {
    let layer = layers[li]
    if layer.length() > max_rows {
      max_rows = layer.length()
    }
    let mut mw = 64
    for cid in layer {
      match cell_map.get(cid) {
        Some(cell) => {
          let port_slots = max_int(cell.inputs.length(), cell.outputs.length())
          let lbl_u = math_unicode(cell.label)
          let sub_u = math_unicode(smc_box_sublabel(cell))
          let bw = match cell.kind {
            CopySpider | DiscardSpider => 38
            Swap => 60
            _ =>
              max_int(
                195,
                max_int(
                  display_char_len(lbl_u) * 9 + 40,
                  display_char_len(sub_u) * 8 + 40,
                ),
              )
          }
          let bh = match cell.kind {
            CopySpider | DiscardSpider => 38
            Swap => 54
            _ => max_int(92, port_slots * 36 + 44)
          }
          cell_size.set(cid, (bw, bh))
          if bw > mw {
            mw = bw
          }
          if bh + 28 > max_row_h {
            max_row_h = bh + 28
          }
        }
        None => ()
      }
    }
    layer_max_w.push(mw)
  }
  if max_rows < 1 {
    max_rows = 1
  }

  // 2. Measure max wire label per gap so labels have generous horizontal clearance
  let mut left_gap = 152
  let mut right_gap = 152
  let gap_after : Array[Int] = []
  for li = 0; li < num_layers; li = li + 1 {
    gap_after.push(160)
  }
  for w in d.wires {
    let raw_lbl = if w.label != "" { w.label } else { w.ty.display_label() }
    let wlen = display_char_len(math_unicode(raw_lbl))
    let needed = max_int(160, wlen * 8 + 64)
    match (w.source, w.sink) {
      (BoundaryIn(_), CellIn(vc, _)) => {
        let vl = cell_layer.get(vc).unwrap_or(0)
        if vl == 0 && needed > left_gap {
          left_gap = needed
        }
      }
      (CellOut(uc, _), BoundaryOut(_)) => {
        let ul = cell_layer.get(uc).unwrap_or(max_int(0, num_layers - 1))
        if ul == num_layers - 1 && needed > right_gap {
          right_gap = needed
        }
      }
      (CellOut(uc, _), CellIn(vc, _)) => {
        let ul = cell_layer.get(uc).unwrap_or(0)
        let vl = cell_layer.get(vc).unwrap_or(ul + 1)
        if vl == ul + 1 && ul >= 0 && ul < gap_after.length() {
          if needed > gap_after[ul] {
            gap_after[ul] = needed
          }
        }
      }
      _ => ()
    }
  }

  // 3. Compute exact X coordinates per layer
  let layer_x : Array[Int] = []
  let mut cur_x = 44 + left_gap
  for li = 0; li < num_layers; li = li + 1 {
    layer_x.push(cur_x)
    cur_x = cur_x + layer_max_w[li]
    if li + 1 < num_layers {
      cur_x = cur_x + gap_after[li]
    }
  }
  let right_boundary_x = if num_layers == 0 {
    44 + left_gap + 240
  } else {
    cur_x + right_gap
  }

  let top_y = 92
  let row_step = max_int(128, max_row_h)
  let body_bottom = top_y + max_rows * row_step
  let rail_band_h = if rail_scheds.is_empty() {
    0
  } else {
    48 + rail_scheds.length() * 38
  }

  let title_u = math_unicode(d.binding.title)
  let sub_u = math_unicode(d.binding.domain + " | " + d.binding.subtitle)
  let width = max_int(
    right_boundary_x + 48,
    max_int(
      display_char_len(title_u) * 11 + 80,
      display_char_len(sub_u) * 8 + 80,
    ),
  )
  let height = max_int(360, body_bottom + rail_band_h + 76)

  let boxes : Array[LayoutBox] = []
  let cell_rect : Map[String, (Int, Int, Int, Int)] = Map([])

  for li = 0; li < num_layers; li = li + 1 {
    let layer = layers[li]
    let lx = layer_x[li]
    let lw = layer_max_w[li]
    let layer_total_h = layer.length() * row_step
    let start_y = top_y + (body_bottom - top_y - layer_total_h) / 2
    for ri = 0; ri < layer.length(); ri = ri + 1 {
      let cid = layer[ri]
      match cell_map.get(cid) {
        Some(cell) => {
          let (bw, bh) = cell_size.get(cid).unwrap_or((195, 92))
          let bx = lx + (lw - bw) / 2
          let by = start_y + ri * row_step + (row_step - bh) / 2
          let frame = match cell.kind {
            SubDiagram(_) => "double"
            _ => "hairline"
          }
          boxes.push({
            id: cell.id,
            kind: cell.kind.label(),
            frame_style: frame,
            label: cell.label,
            sublabel: smc_box_sublabel(cell),
            x: bx,
            y: by,
            w: bw,
            h: bh,
          })
          cell_rect.set(cell.id, (bx, by, bw, bh))
        }
        None => ()
      }
    }
  }

  fn anchor_of(end : WireEnd) -> (Int, Int) {
    match end {
      BoundaryIn(i) => {
        let step = (body_bottom - top_y) / max_int(1, d.inputs.length() + 1)
        (44, top_y + (i + 1) * step)
      }
      BoundaryOut(i) => {
        let step = (body_bottom - top_y) / max_int(1, d.outputs.length() + 1)
        (right_boundary_x, top_y + (i + 1) * step)
      }
      CellIn(cid, i) =>
        match (cell_rect.get(cid), cell_map.get(cid)) {
          (Some((x, y, _, h)), Some(c)) => {
            let n = max_int(1, c.inputs.length())
            let span = (n - 1) * 36
            let py = y + h / 2 - span / 2 + i * 36
            (x, py)
          }
          _ => (44, top_y)
        }
      CellOut(cid, i) =>
        match (cell_rect.get(cid), cell_map.get(cid)) {
          (Some((x, y, w, h)), Some(c)) => {
            let n = max_int(1, c.outputs.length())
            let span = (n - 1) * 36
            let py = y + h / 2 - span / 2 + i * 36
            (x + w, py)
          }
          _ => (right_boundary_x, top_y)
        }
    }
  }

  let edges : Array[LayoutEdge] = []
  for w in d.wires {
    let (x1, y1) = anchor_of(w.source)
    let (x2, y2) = anchor_of(w.sink)
    let mx = (x1 + x2) / 2
    let my = (y1 + y2) / 2
    let lbl = if w.label != "" { w.label } else { w.ty.display_label() }
    edges.push({
      id: w.id,
      kind: w.discipline.label(),
      label: lbl,
      x1,
      y1,
      cx: mx,
      cy: my,
      x2,
      y2,
      badge: w.discipline.badge(),
      is_secret: w.visibility == Secret,
      is_self_loop: false,
    })
  }

  let state_rails : Array[LayoutStateRail] = []
  for idx = 0; idx < rail_scheds.length(); idx = idx + 1 {
    let rs = rail_scheds[idx]
    let ry = body_bottom + 42 + idx * 38
    let taps : Array[(String, Int, Int)] = []
    for cid in rs.ordered_cell_ids {
      match cell_rect.get(cid) {
        Some((bx, by, bw, bh)) => taps.push((cid, bx + bw / 2, by + bh))
        None => ()
      }
    }
    state_rails.push({
      rail_name: rs.rail_name,
      y: ry,
      x_start: 44,
      x_end: width - 44,
      taps,
    })
  }

  { width, height, wall_x: 0, panels: [], boxes, edges, state_rails }
}

///|
fn comm_arrow_badge(kind : ArrowKind) -> String {
  match kind {
    BilinearMap => "bilin"
    SetMap => "Set-map"
    Isomorphism => "~="
    Epimorphism => "->>"
    Monomorphism | Section => ">->"
    _ => ""
  }
}

///|
/// Classic category-theory arrow display (`V5`): let the SVG arrowheads (`↠`, `↪`, `⇒`)
/// carry epimorphism / monomorphism / section / natural-transformation semantics without
/// redundant bracketed ASCII tags (`[»]`, `[↪]`, `[≅]`, `[n]`).
fn comm_arrow_full_display(a : CommArrow) -> String {
  let base = math_unicode(a.label)
  match a.kind {
    Isomorphism => base + " ≅"
    SetMap => base + " (Set)"
    _ => base
  }
}

///|
fn layout_commutative_diagram(v : ValidatedCommutativeDiagram) -> DiagramLayout {
  let d = v.diagram()
  let mut max_col = 0
  let mut max_row = 0
  let obj_map : Map[String, CommObject] = Map([])
  for o in d.objects {
    obj_map.set(o.id, o)
    if o.grid_col > max_col {
      max_col = o.grid_col
    }
    if o.grid_row > max_row {
      max_row = o.grid_row
    }
  }

  // 1. Auto-size each column width from its object labels & sublabels
  let col_w : Array[Int] = []
  for c = 0; c <= max_col; c = c + 1 {
    col_w.push(196)
  }
  for o in d.objects {
    let lu = display_char_len(math_unicode(o.label)) * 9 + 36
    let su = display_char_len(math_unicode(o.ty.display_label())) * 8 + 36
    let nw = max_int(196, max_int(lu, su))
    if o.grid_col >= 0 && o.grid_col < col_w.length() && nw > col_w[o.grid_col] {
      col_w[o.grid_col] = nw
    }
  }

  // 2. Measure horizontal arrow label widths per column gap: max(200, max_label * 8 + 56)
  let gap_after_col : Array[Int] = []
  for c = 0; c <= max_col; c = c + 1 {
    gap_after_col.push(200)
  }
  for a in d.arrows {
    match (obj_map.get(a.source_id), obj_map.get(a.target_id)) {
      (Some(so), Some(to)) =>
        if so.grid_col != to.grid_col {
          let left_c = min_int(so.grid_col, to.grid_col)
          let right_c = max_int(so.grid_col, to.grid_col)
          if right_c == left_c + 1 && left_c >= 0 && left_c < gap_after_col.length() {
            let lbl_w = display_char_len(comm_arrow_full_display(a)) * 8 + 56
            let needed = max_int(200, lbl_w)
            if needed > gap_after_col[left_c] {
              gap_after_col[left_c] = needed
            }
          }
        }
      _ => ()
    }
  }

  let col_x : Array[Int] = []
  let mut cur_x = 96
  for c = 0; c <= max_col; c = c + 1 {
    col_x.push(cur_x)
    cur_x = cur_x + col_w[c]
    if c < max_col {
      cur_x = cur_x + gap_after_col[c]
    }
  }
  let layout_right = cur_x + 64

  let node_h = 62
  let row_gap = 148
  let row_step = node_h + row_gap
  let pad_y = 112

  // Compute footer width needed for faces & universals
  let mut max_footer_w = 0
  for f in d.faces {
    let txt = match f.status {
      Commutes(ev) => "[=] " + math_unicode(f.label + " (" + ev.id + ")")
      NonCommuting(w) =>
        "[≠] " + math_unicode(f.label + " — " + w.counterexample_summary)
      Unknown(note) => "[?] " + math_unicode(f.label + " (" + note + ")")
    }
    let fw = display_char_len(txt) * 8 + 64
    if fw > max_footer_w {
      max_footer_w = fw
    }
  }
  for u in d.universals {
    let txt = "[U] " + math_unicode(u.kind.label() + ": " + u.label)
    let fw = display_char_len(txt) * 8 + 64
    if fw > max_footer_w {
      max_footer_w = fw
    }
  }

  let title_u = math_unicode(d.binding.title)
  let sub_u = math_unicode(d.binding.domain + " | " + d.binding.subtitle)
  let width = max_int(
    max_int(layout_right + 48, max_footer_w),
    max_int(
      display_char_len(title_u) * 11 + 80,
      display_char_len(sub_u) * 8 + 80,
    ),
  )
  let graph_bottom = pad_y + max_row * row_step + node_h
  let footer_rows = d.faces.length() + d.universals.length()
  let height = max_int(380, graph_bottom + 84 + footer_rows * 24)

  let boxes : Array[LayoutBox] = []
  let rects : Map[String, (Int, Int, Int, Int)] = Map([])
  for o in d.objects {
    let nw = col_w[o.grid_col]
    let x = col_x[o.grid_col]
    let y = pad_y + o.grid_row * row_step
    boxes.push({
      id: o.id,
      kind: "object",
      frame_style: "hairline",
      label: o.label,
      sublabel: o.ty.display_label(),
      x,
      y,
      w: nw,
      h: node_h,
    })
    rects.set(o.id, (x, y, nw, node_h))
  }

  // Group parallel arrows (same unordered pair) for clean curved offsets
  let pair_counts : Map[String, Int] = Map([])
  for a in d.arrows {
    let key = if a.source_id <= a.target_id {
      a.source_id + "|" + a.target_id
    } else {
      a.target_id + "|" + a.source_id
    }
    pair_counts.set(key, pair_counts.get(key).unwrap_or(0) + 1)
  }
  let pair_seen : Map[String, Int] = Map([])
  let edges : Array[LayoutEdge] = []
  for a in d.arrows {
    let (sx0, sy0, sw, sh) = rects.get(a.source_id).unwrap_or((96, pad_y, 196, node_h))
    let (tx0, ty0, tw, th) = rects.get(a.target_id).unwrap_or((360, pad_y, 196, node_h))
    let sx = sx0 + sw / 2
    let sy = sy0 + sh / 2
    let tx = tx0 + tw / 2
    let ty = ty0 + th / 2

    if a.source_id == a.target_id {
      // Clean bottom self-loop below object node so it never collides with header or arrows
      edges.push({
        id: a.id,
        kind: a.kind.label(),
        label: a.label,
        x1: sx - 26,
        y1: sy0 + sh,
        cx: sx,
        cy: sy0 + sh + 66,
        x2: sx + 26,
        y2: sy0 + sh,
        badge: comm_arrow_badge(a.kind),
        is_secret: false,
        is_self_loop: true,
      })
      continue
    }

    let key = if a.source_id <= a.target_id {
      a.source_id + "|" + a.target_id
    } else {
      a.target_id + "|" + a.source_id
    }
    let total = pair_counts.get(key).unwrap_or(1)
    let idx = pair_seen.get(key).unwrap_or(0)
    pair_seen.set(key, idx + 1)

    let dx = tx - sx
    let dy = ty - sy
    let x1 = if dx > 20 {
      sx0 + sw
    } else if dx < -20 {
      sx0
    } else {
      sx
    }
    let y1 = if dy > 20 {
      sy0 + sh
    } else if dy < -20 {
      sy0
    } else {
      sy
    }
    let x2 = if dx > 20 {
      tx0
    } else if dx < -20 {
      tx0 + tw
    } else {
      tx
    }
    let y2 = if dy > 20 {
      ty0
    } else if dy < -20 {
      ty0 + th
    } else {
      ty
    }

    let offset = if total <= 1 {
      0
    } else if idx % 2 == 0 {
      -42
    } else {
      42
    }
    let mx = (x1 + x2) / 2
    let my = (y1 + y2) / 2
    let (cx, cy) = if dx * dx >= dy * dy {
      (mx, my + offset)
    } else {
      (mx + offset, my)
    }
    edges.push({
      id: a.id,
      kind: a.kind.label(),
      label: a.label,
      x1,
      y1,
      cx,
      cy,
      x2,
      y2,
      badge: comm_arrow_badge(a.kind),
      is_secret: false,
      is_self_loop: false,
    })
  }

  { width, height, wall_x: 0, panels: [], boxes, edges, state_rails: [] }
}

///|
fn sort_objs_by_grid_row(xs : Array[CommObject]) -> Array[CommObject] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].grid_row < out[best].grid_row ||
        (out[j].grid_row == out[best].grid_row && out[j].id < out[best].id) {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
fn layout_functor_diagram(v : ValidatedFunctorDiagram) -> DiagramLayout {
  let d = v.diagram()
  // Order Source column by grid_row, and order Target column to align with mapped Source rows!
  let ordered_src = sort_objs_by_grid_row(d.source_objects)
  let tgt_by_id : Map[String, CommObject] = Map([])
  for o in d.target_objects {
    tgt_by_id.set(o.id, o)
  }
  let map_s_to_t : Map[String, String] = Map([])
  for m in d.object_map {
    map_s_to_t.set(m.source_obj_id, m.target_obj_id)
  }
  let ordered_tgt : Array[CommObject] = []
  let placed_tgt : Map[String, Bool] = Map([])
  for so in ordered_src {
    match map_s_to_t.get(so.id) {
      Some(tid) =>
        if !placed_tgt.contains(tid) {
          match tgt_by_id.get(tid) {
            Some(to) => {
              ordered_tgt.push(to)
              placed_tgt.set(tid, true)
            }
            None => ()
          }
        }
      None => ()
    }
  }
  for to in sort_objs_by_grid_row(d.target_objects) {
    if !placed_tgt.contains(to.id) {
      ordered_tgt.push(to)
      placed_tgt.set(to.id, true)
    }
  }

  let mut max_src_obj_w = 230
  for o in ordered_src {
    let w1 = display_char_len(math_unicode(o.label)) * 9 + 40
    let w2 = display_char_len(math_unicode(o.ty.display_label())) * 8 + 40
    max_src_obj_w = max_int(max_src_obj_w, max_int(w1, w2))
  }
  let mut max_tgt_obj_w = 240
  for o in ordered_tgt {
    let w1 = display_char_len(math_unicode(o.label)) * 9 + 40
    let w2 = display_char_len(math_unicode(o.ty.display_label())) * 8 + 40
    max_tgt_obj_w = max_int(max_tgt_obj_w, max_int(w1, w2))
  }

  let src_header = "Source: " + math_unicode(d.source_category.label())
  let tgt_header = "Target: " + math_unicode(d.target_category.label())
  let src_frame_w = max_int(
    display_char_len(src_header) * 8 + 48,
    max_src_obj_w + 88,
  )
  let tgt_frame_w = max_int(
    display_char_len(tgt_header) * 8 + 48,
    max_tgt_obj_w + 116,
  )

  let src_frame_x = 36
  let mid_gap = max_int(210, display_char_len(math_unicode(d.functor_name)) * 9 + 110)
  let tgt_frame_x = src_frame_x + src_frame_w + mid_gap
  let rows = max_int(ordered_src.length(), ordered_tgt.length())
  let row_step = 118
  let first_y = 118
  let node_h = 58
  let frame_h = max_int(220, rows * row_step + 44)

  let title_u = math_unicode(d.binding.title)
  let sub_u = math_unicode(d.binding.domain + " | " + d.binding.subtitle)
  let layout_right = tgt_frame_x + tgt_frame_w + 56
  let width = max_int(
    layout_right + 48,
    max_int(
      display_char_len(title_u) * 11 + 80,
      display_char_len(sub_u) * 8 + 80,
    ),
  )
  let height = max_int(420, first_y + rows * row_step + 76)

  let panels : Array[LayoutPanel] = [
    {
      id: "panel-source-category",
      title: src_header,
      stroke_role: "secondary",
      x: src_frame_x,
      y: 74,
      w: src_frame_w,
      h: frame_h,
    },
    {
      id: "panel-target-category",
      title: tgt_header,
      stroke_role: "primary",
      x: tgt_frame_x,
      y: 74,
      w: tgt_frame_w,
      h: frame_h,
    },
  ]

  let boxes : Array[LayoutBox] = []
  let rects : Map[String, (Int, Int, Int, Int)] = Map([])

  let src_obj_x = src_frame_x + (src_frame_w - max_src_obj_w) / 2
  for i = 0; i < ordered_src.length(); i = i + 1 {
    let o = ordered_src[i]
    let y = first_y + i * row_step
    boxes.push({
      id: "src:" + o.id,
      kind: "functor_source_obj",
      frame_style: "double",
      label: o.label,
      sublabel: o.ty.display_label(),
      x: src_obj_x,
      y,
      w: max_src_obj_w,
      h: node_h,
    })
    rects.set("src:" + o.id, (src_obj_x, y, max_src_obj_w, node_h))
  }

  let tgt_obj_x = tgt_frame_x + 36
  for i = 0; i < ordered_tgt.length(); i = i + 1 {
    let o = ordered_tgt[i]
    let y = first_y + i * row_step
    boxes.push({
      id: "tgt:" + o.id,
      kind: "functor_target_obj",
      frame_style: "double",
      label: o.label,
      sublabel: o.ty.display_label(),
      x: tgt_obj_x,
      y,
      w: max_tgt_obj_w,
      h: node_h,
    })
    rects.set("tgt:" + o.id, (tgt_obj_x, y, max_tgt_obj_w, node_h))
  }

  let edges : Array[LayoutEdge] = []
  for a in d.source_arrows {
    let (x1, y1, w1, h1) = rects.get("src:" + a.source_id).unwrap_or((src_obj_x, first_y, max_src_obj_w, node_h))
    let (x2, y2, w2, _) = rects.get("src:" + a.target_id).unwrap_or((src_obj_x, first_y + row_step, max_src_obj_w, node_h))
    let sx = x1 + w1 / 2
    let tx = x2 + w2 / 2
    edges.push({
      id: "sa:" + a.id,
      kind: "source_arrow",
      label: a.label,
      x1: sx,
      y1: y1 + h1,
      cx: sx,
      cy: (y1 + h1 + y2) / 2,
      x2: tx,
      y2,
      badge: "",
      is_secret: false,
      is_self_loop: false,
    })
  }
  for a in d.target_arrows {
    let (x1, y1, w1, h1) = rects.get("tgt:" + a.source_id).unwrap_or((tgt_obj_x, first_y, max_tgt_obj_w, node_h))
    let (x2, y2, w2, h2) = rects.get("tgt:" + a.target_id).unwrap_or((tgt_obj_x, first_y + row_step, max_tgt_obj_w, node_h))
    if a.kind == NaturalTransformation {
      // Curve naturality components gracefully along the right outer edge inside target frame
      let rx = x1 + w1
      let ry1 = y1 + h1 / 2
      let ry2 = y2 + h2 / 2
      let bulge = if ry2 - ry1 > row_step { 96 } else { 58 }
      edges.push({
        id: "ta:" + a.id,
        kind: "target_nat_arrow",
        label: a.label,
        x1: rx,
        y1: ry1,
        cx: rx + bulge,
        cy: (ry1 + ry2) / 2,
        x2: x2 + w2,
        y2: ry2,
        badge: "",
        is_secret: false,
        is_self_loop: false,
      })
    } else {
      let sx = x1 + w1 / 2
      let tx = x2 + w2 / 2
      edges.push({
        id: "ta:" + a.id,
        kind: "target_arrow",
        label: a.label,
        x1: sx,
        y1: y1 + h1,
        cx: sx,
        cy: (y1 + h1 + y2) / 2,
        x2: tx,
        y2,
        badge: "",
        is_secret: false,
        is_self_loop: false,
      })
    }
  }
  for m in d.object_map {
    let (sx0, sy0, sw, sh) = rects.get("src:" + m.source_obj_id).unwrap_or((src_obj_x, first_y, max_src_obj_w, node_h))
    let (tx0, ty0, _, th) = rects.get("tgt:" + m.target_obj_id).unwrap_or((tgt_obj_x, first_y, max_tgt_obj_w, node_h))
    let y1 = sy0 + sh / 2
    let y2 = ty0 + th / 2
    edges.push({
      id: "fmap:" + m.source_obj_id,
      kind: "functor_map",
      label: d.functor_name,
      x1: sx0 + sw,
      y1,
      cx: (sx0 + sw + tx0) / 2,
      cy: (y1 + y2) / 2,
      x2: tx0,
      y2,
      badge: "F",
      is_secret: false,
      is_self_loop: false,
    })
  }

  { width, height, wall_x: 0, panels, boxes, edges, state_rails: [] }
}

///|
fn assurance_row_sublabel(r : AssuranceRow) -> String {
  match r.disposition {
    PrimaryLane(k) =>
      r.target_id + " | " + r.disposition.status().label() + " (" + k.label() + ")"
    NonUpgradableBoundary(reason) =>
      "BARRED NonUpgradable [rank=1]: " + reason
    UnsupportedTarget(reason) => "BARRED Unsupported [rank=0]: " + reason
  }
}

///|
fn layout_assurance_diagram(v : ValidatedAssuranceDiagram) -> DiagramLayout {
  let d = v.diagram()

  // Order non-barred PrimaryLane rows to align vertically with right lanes (`d.lanes` order)
  // so Moonglow assignment arrows run clean non-crossing horizontal lines!
  let ordered_rows : Array[AssuranceRow] = []
  let used_rows : Map[String, Bool] = Map([])
  for lane in d.lanes {
    let lk = lane.0
    for r in d.rows {
      if !used_rows.contains(r.id) {
        match r.disposition {
          PrimaryLane(k) if k == lk => {
            ordered_rows.push(r)
            used_rows.set(r.id, true)
          }
          _ => ()
        }
      }
    }
  }
  for r in d.rows {
    if !used_rows.contains(r.id) {
      match r.disposition {
        NonUpgradableBoundary(_) => {
          ordered_rows.push(r)
          used_rows.set(r.id, true)
        }
        _ => ()
      }
    }
  }
  for r in d.rows {
    if !used_rows.contains(r.id) {
      ordered_rows.push(r)
      used_rows.set(r.id, true)
    }
  }

  // Auto-size left claim boxes from max(480, max_title_or_detail * 8 + 44)
  let mut left_w = 480
  for r in ordered_rows {
    let tl = display_char_len(math_unicode(r.claim_id + ": " + r.label)) * 9 + 48
    let sl = display_char_len(math_unicode(assurance_row_sublabel(r))) * 8 + 48
    left_w = max_int(left_w, max_int(tl, sl))
  }
  let mut right_w = 290
  for lane in d.lanes {
    let tl = display_char_len(math_unicode(lane.1)) * 9 + 44
    let sl = display_char_len("Primary Lane (" + lane.0.label() + ")") * 8 + 44
    right_w = max_int(right_w, max_int(tl, sl))
  }

  let left_x = 36
  let wall_x = left_x + left_w + 116
  let right_x = wall_x + 124
  let row_step = 74
  let first_y = 98
  let row_h = 56

  let rows_n = max_int(ordered_rows.length(), d.lanes.length())
  let title_u = math_unicode(d.binding.title)
  let sub_u = math_unicode(d.binding.domain + " | " + d.binding.subtitle)
  let width = max_int(
    right_x + right_w + 48,
    max_int(
      display_char_len(title_u) * 11 + 80,
      display_char_len(sub_u) * 8 + 80,
    ),
  )
  let height = max_int(460, first_y + max_int(1, rows_n) * row_step + 82)

  let boxes : Array[LayoutBox] = []
  let row_pos : Map[String, (Int, Int)] = Map([])
  let lane_first_y : Map[String, Int] = Map([])
  let lane_pos : Map[String, (Int, Int)] = Map([])

  for i = 0; i < ordered_rows.length(); i = i + 1 {
    let r = ordered_rows[i]
    let y = first_y + i * row_step
    let (kind, frame) = match r.disposition {
      PrimaryLane(k) => {
        if !lane_first_y.contains(k.label()) {
          lane_first_y.set(k.label(), y)
        }
        ("assurance_row_verified", "hairline")
      }
      NonUpgradableBoundary(_) => ("assurance_row_non_upgradable", "hatched")
      UnsupportedTarget(_) => ("assurance_row_unsupported", "hatched")
    }
    boxes.push({
      id: r.id,
      kind,
      frame_style: frame,
      label: r.claim_id + ": " + r.label,
      sublabel: assurance_row_sublabel(r),
      x: left_x,
      y,
      w: left_w,
      h: row_h,
    })
    row_pos.set(r.id, (left_x + left_w, y + row_h / 2))
  }

  let mut next_free_lane_y = first_y
  for i = 0; i < d.lanes.length(); i = i + 1 {
    let (k, lbl) = d.lanes[i]
    let aligned_y = match lane_first_y.get(k.label()) {
      Some(ry) => max_int(ry, next_free_lane_y)
      None => next_free_lane_y
    }
    next_free_lane_y = aligned_y + row_step
    boxes.push({
      id: "lane:" + k.label(),
      kind: "assurance_lane",
      frame_style: "double",
      label: lbl,
      sublabel: "Primary Lane (" + k.label() + ")",
      x: right_x,
      y: aligned_y,
      w: right_w,
      h: row_h,
    })
    lane_pos.set(k.label(), (right_x, aligned_y + row_h / 2))
  }

  let edges : Array[LayoutEdge] = []
  for r in ordered_rows {
    let (rx, ry) = row_pos.get(r.id).unwrap_or((left_x + left_w, first_y + 28))
    match r.disposition {
      PrimaryLane(k) => {
        let (lx, ly) = lane_pos.get(k.label()).unwrap_or((right_x, ry))
        edges.push({
          id: "assign:" + r.id,
          kind: "primary_assignment",
          label: k.label(),
          x1: rx,
          y1: ry,
          cx: (rx + lx) / 2,
          cy: (ry + ly) / 2,
          x2: lx,
          y2: ly,
          badge: r.disposition.status().label(),
          is_secret: false,
          is_self_loop: false,
        })
      }
      NonUpgradableBoundary(_) =>
        edges.push({
          id: "wall:" + r.id,
          kind: "barred_non_upgradable",
          label: "NonUpgradable",
          x1: rx,
          y1: ry,
          cx: (rx + wall_x) / 2,
          cy: ry,
          x2: wall_x,
          y2: ry,
          badge: "BARRED",
          is_secret: false,
          is_self_loop: false,
        })
      UnsupportedTarget(_) =>
        edges.push({
          id: "wall:" + r.id,
          kind: "barred_unsupported",
          label: "Unsupported",
          x1: rx,
          y1: ry,
          cx: (rx + wall_x) / 2,
          cy: ry,
          x2: wall_x,
          y2: ry,
          badge: "UNSUP",
          is_secret: false,
          is_self_loop: false,
        })
    }
  }

  { width, height, wall_x, panels: [], boxes, edges, state_rails: [] }
}

///|
/// Compute deterministic integer-only coordinate layout for any `ValidatedDiagram`.
pub fn layout_diagram(diagram : ValidatedDiagram) -> DiagramLayout {
  match diagram {
    String(v) => layout_string_diagram(v)
    Commutative(v) => layout_commutative_diagram(v)
    Functor(v) => layout_functor_diagram(v)
    Assurance(v) => layout_assurance_diagram(v)
  }
}

///|
/// Partition a commutative diagram's sorted `grid_col` values into arrow-connected
/// horizontal panel groups (e.g., Product / Coproduct / Equalizer in `ecdsa-adt-universal`,
/// L3 Square / Two-Field SetMap in `ecdsa-projective-rcb`, L1 / L2 in `ecdsa-verify-lows`).
fn comm_connected_col_groups(cd : CommutativeDiagram) -> Array[Array[Int]] {
  let col_set : Map[Int, Bool] = Map([])
  let cols : Array[Int] = []
  for o in cd.objects {
    if !col_set.contains(o.grid_col) {
      col_set.set(o.grid_col, true)
      cols.push(o.grid_col)
    }
  }
  for i = 0; i < cols.length(); i = i + 1 {
    for j = i + 1; j < cols.length(); j = j + 1 {
      if cols[j] < cols[i] {
        let tmp = cols[i]
        cols[i] = cols[j]
        cols[j] = tmp
      }
    }
  }
  let num_cols = cols.length()
  if num_cols == 0 {
    return []
  }
  let obj_col : Map[String, Int] = Map([])
  for o in cd.objects {
    obj_col.set(o.id, o.grid_col)
  }
  let col_pos : Map[Int, Int] = Map([])
  for ci = 0; ci < num_cols; ci = ci + 1 {
    col_pos.set(cols[ci], ci)
  }
  let gap_connected : Array[Bool] = Array::make(max_int(1, num_cols), false)
  for a in cd.arrows {
    let p1 = col_pos.get(obj_col.get(a.source_id).unwrap_or(0)).unwrap_or(0)
    let p2 = col_pos.get(obj_col.get(a.target_id).unwrap_or(0)).unwrap_or(0)
    let lo = min_int(p1, p2)
    let hi = max_int(p1, p2)
    for g = lo; g < hi; g = g + 1 {
      gap_connected[g] = true
    }
  }
  let comp_groups : Array[Array[Int]] = []
  let mut cur_grp : Array[Int] = []
  for ci = 0; ci < num_cols; ci = ci + 1 {
    cur_grp.push(cols[ci])
    if ci + 1 == num_cols || !gap_connected[ci] {
      comp_groups.push(cur_grp)
      cur_grp = []
    }
  }
  comp_groups
}

///|
fn comm_object_panel_map(cd : CommutativeDiagram) -> (Array[Array[Int]], Map[String, Int]) {
  let groups = comm_connected_col_groups(cd)
  let col_grp : Map[Int, Int] = Map([])
  for gi = 0; gi < groups.length(); gi = gi + 1 {
    for c in groups[gi] {
      col_grp.set(c, gi)
    }
  }
  let obj_grp : Map[String, Int] = Map([])
  for o in cd.objects {
    obj_grp.set(o.id, col_grp.get(o.grid_col).unwrap_or(0))
  }
  (groups, obj_grp)
}

///|
fn comm_face_panel_index(
  f : CommFace,
  arr_map : Map[String, CommArrow],
  obj_grp : Map[String, Int],
) -> Int {
  let mut best = 999999
  for path in [f.left_path, f.right_path] {
    for aid in path {
      match arr_map.get(aid) {
        Some(a) => {
          let g1 = obj_grp.get(a.source_id).unwrap_or(999999)
          let g2 = obj_grp.get(a.target_id).unwrap_or(999999)
          if g1 < best {
            best = g1
          }
          if g2 < best {
            best = g2
          }
        }
        None => ()
      }
    }
  }
  if best == 999999 { 0 } else { best }
}

///|
/// Build a deterministic plain-English reading-order outline for WAI-ARIA HTML
/// roving-tabindex controls (using `createElementNS`/`textContent`, zero `innerHTML`).
pub fn build_reading_order_outline(
  diagram : ValidatedDiagram,
  overlays? : Array[CounterfactualOverlay] = [],
) -> Array[ReadingOutlineItem] {
  let out : Array[ReadingOutlineItem] = []
  let b = diagram.binding()
  out.push({
    id: b.diagram_id,
    kind: "diagram",
    label: b.title,
    sentence: b.title +
    " (" +
    diagram.kind_label() +
    ", domain " +
    b.domain +
    "): " +
    b.subtitle +
    ".",
  })
  match diagram {
    String(v) => {
      let d = v.diagram()
      for i = 0; i < d.inputs.length(); i = i + 1 {
        let p = d.inputs[i]
        out.push({
          id: "bin:" + i.to_string(),
          kind: "boundary_in",
          label: p.name,
          sentence: "Input port " +
          i.to_string() +
          " (" +
          p.name +
          "): " +
          p.ty.display_label() +
          ", discipline " +
          p.discipline.label() +
          ", visibility " +
          p.visibility.label() +
          ".",
        })
      }
      let cell_map : Map[String, StringCell] = Map([])
      for c in d.cells {
        cell_map.set(c.id, c)
      }
      let layers = v.topological_layers()
      for li = 0; li < layers.length(); li = li + 1 {
        for cid in layers[li] {
          match cell_map.get(cid) {
            Some(c) => {
              let dec = if c.declassifies {
                " Explicitly declassifies Secret to Public."
              } else {
                ""
              }
              out.push({
                id: c.id,
                kind: "cell",
                label: c.label,
                sentence: "Stage " +
                (li + 1).to_string() +
                " cell '" +
                c.label +
                "' (" +
                c.box_class.label() +
                ", " +
                c.kind.label() +
                ") with " +
                c.inputs.length().to_string() +
                " inputs and " +
                c.outputs.length().to_string() +
                " outputs." +
                dec,
              })
            }
            None => ()
          }
        }
      }
      for rs in v.state_rail_schedules() {
        out.push({
          id: "rail:" + rs.rail_name,
          kind: "state_rail",
          label: rs.rail_name,
          sentence: "Ordered effect state rail '" +
          rs.rail_name +
          "' executes strictly in order: " +
          join_strs(rs.ordered_cell_ids, " -> ") +
          ".",
        })
      }
      for i = 0; i < d.outputs.length(); i = i + 1 {
        let p = d.outputs[i]
        out.push({
          id: "bout:" + i.to_string(),
          kind: "boundary_out",
          label: p.name,
          sentence: "Output port " +
          i.to_string() +
          " (" +
          p.name +
          "): " +
          p.ty.display_label() +
          ", discipline " +
          p.discipline.label() +
          ", visibility " +
          p.visibility.label() +
          ".",
        })
      }
    }
    Commutative(v) => {
      let d = v.diagram()
      let (groups, obj_grp) = comm_object_panel_map(d)
      let obj_lbl : Map[String, String] = Map([])
      for o in d.objects {
        obj_lbl.set(o.id, math_unicode(o.label))
      }
      let arr_map : Map[String, CommArrow] = Map([])
      for a in d.arrows {
        arr_map.set(a.id, a)
      }
      let n_panels = max_int(1, groups.length())
      for gi = 0; gi < n_panels; gi = gi + 1 {
        let p_objs : Array[CommObject] = []
        for o in d.objects {
          if obj_grp.get(o.id).unwrap_or(0) == gi {
            p_objs.push(o)
          }
        }
        for i = 0; i < p_objs.length(); i = i + 1 {
          for j = i + 1; j < p_objs.length(); j = j + 1 {
            let a = p_objs[i]
            let b = p_objs[j]
            if b.grid_row < a.grid_row ||
              (b.grid_row == a.grid_row && b.grid_col < a.grid_col) ||
              (b.grid_row == a.grid_row && b.grid_col == a.grid_col && b.id < a.id) {
              p_objs[i] = b
              p_objs[j] = a
            }
          }
        }
        let panel_prefix = if n_panels > 1 {
          "Panel " + (gi + 1).to_string() + "/" + n_panels.to_string() + " — "
        } else {
          ""
        }
        for o in p_objs {
          let lbl_u = math_unicode(o.label)
          let ty_u = math_unicode(o.ty.display_label())
          out.push({
            id: o.id,
            kind: "object",
            label: lbl_u,
            sentence: panel_prefix +
            "Object " +
            lbl_u +
            " (" +
            ty_u +
            ") in " +
            math_unicode(d.category.label()) +
            ".",
          })
        }
        for a in d.arrows {
          if obj_grp.get(a.source_id).unwrap_or(0) == gi {
            let albl_u = math_unicode(a.label)
            let slbl = obj_lbl.get(a.source_id).unwrap_or(a.source_id)
            let tlbl = obj_lbl.get(a.target_id).unwrap_or(a.target_id)
            out.push({
              id: a.id,
              kind: "arrow",
              label: albl_u,
              sentence: panel_prefix +
              a.kind.label() +
              " '" +
              albl_u +
              "': " +
              slbl +
              " → " +
              tlbl +
              ".",
            })
          }
        }
        for f in d.faces {
          if comm_face_panel_index(f, arr_map, obj_grp) == gi {
            let flbl_u = math_unicode(f.label)
            let st_desc = match f.status {
              Commutes(ev) => "Commutes (=) proved by " + ev.id + "."
              NonCommuting(w) =>
                "Evidenced non-commuting (≠): " + math_unicode(w.counterexample_summary) + "."
              Unknown(note) => math_unicode(note) + "."
            }
            out.push({
              id: f.id,
              kind: "face",
              label: flbl_u,
              sentence: panel_prefix + "Equation '" + flbl_u + "': " + st_desc,
            })
          }
        }
        for u in d.universals {
          if obj_grp.get(u.apex_object_id).unwrap_or(0) == gi {
            let ulbl_u = math_unicode(u.label)
            out.push({
              id: u.id,
              kind: "universal",
              label: u.kind.label() + ": " + ulbl_u,
              sentence: panel_prefix +
              "Universal " +
              u.kind.label() +
              ": " +
              ulbl_u +
              ".",
            })
          }
        }
      }
    }
    Functor(v) => {
      let d = v.diagram()
      let src_lbl : Map[String, String] = Map([])
      for o in d.source_objects {
        src_lbl.set(o.id, math_unicode(o.label))
      }
      let tgt_lbl : Map[String, String] = Map([])
      for o in d.target_objects {
        tgt_lbl.set(o.id, math_unicode(o.label))
      }
      for m in d.object_map {
        let sl = src_lbl.get(m.source_obj_id).unwrap_or(m.source_obj_id)
        let tl = tgt_lbl.get(m.target_obj_id).unwrap_or(m.target_obj_id)
        out.push({
          id: "fmap:" + m.source_obj_id,
          kind: "functor_map",
          label: d.functor_name + "(" + sl + ")",
          sentence: "Mapping " +
          d.functor_name +
          " sends " +
          sl +
          " in " +
          d.source_category.label() +
          " to " +
          tl +
          " in " +
          d.target_category.label() +
          ".",
        })
      }
      for nt in d.nat_trans {
        let ntl = math_unicode(nt.label)
        let mut all_commute = nt.squares.length() > 0
        for sq in nt.squares {
          match sq.status {
            Commutes(_) => ()
            _ => all_commute = false
          }
        }
        let sent = if all_commute {
          "Proved naturality square '" +
          ntl +
          "' backed by " +
          nt.evidence.id +
          " (" +
          nt.evidence.summary +
          ")."
        } else {
          "Open naturality square [?] '" +
          ntl +
          "' (Ada & refund accounting backed by Lean 4 lemmas; " +
          nt.evidence.id +
          ": " +
          nt.evidence.summary +
          ")."
        }
        out.push({
          id: nt.id,
          kind: "natural_transformation",
          label: ntl,
          sentence: sent,
        })
      }
    }
    Assurance(v) => {
      let d = v.diagram()
      for r in d.rows {
        out.push({
          id: r.id,
          kind: "assurance_row",
          label: r.claim_id,
          sentence: "Claim " +
          r.claim_id +
          " (" +
          r.label +
          ") on target " +
          r.target_id +
          " has status " +
          r.disposition.status().label() +
          " (" +
          r.disposition.canonical_string() +
          ").",
        })
      }
    }
  }
  for ov in sort_overlays(overlays) {
    match validate_counterfactual_overlay(diagram, ov) {
      Ok(_) =>
        out.push({
          id: ov.id,
          kind: "counterfactual",
          label: ov.label,
          sentence: "Rejected counterfactual '" +
          ov.label +
          "' fails with " +
          ov.error_witness.code() +
          ": " +
          ov.error_witness.message() +
          ".",
        })
      Err(_) => ()
    }
  }
  out
}

///|
/// Render any `ValidatedDiagram` to a standalone accessible WAI-ARIA 1.2 SVG string.
/// Delegates to `render_svg_ex` with `width_budget = 0`, `inline_mode = false`.
pub fn render_svg(
  diagram : ValidatedDiagram,
  theme : Theme,
  overlays? : Array[CounterfactualOverlay] = [],
  show_counterfactual_id? : String? = None,
) -> String {
  render_svg_ex(
    diagram,
    theme,
    overlays~,
    show_counterfactual_id~,
    width_budget=0,
    instance_prefix="",
    inline_mode=false,
  )
}

///|
fn json_str(s : String) -> String {
  "\"" + escape_json_str(s) + "\""
}

///|
fn json_str_array(xs : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_str(xs[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn json_evidence(ev : EvidenceRef) -> String {
  "{\"kind\":" +
  json_str(ev.kind.label()) +
  ",\"id\":" +
  json_str(ev.id) +
  ",\"claim_id\":" +
  json_str(ev.claim_id) +
  ",\"target_id\":" +
  json_str(ev.target_id) +
  ",\"revision_digest\":" +
  json_str(ev.revision_digest.to_hex()) +
  ",\"artifact_digest\":" +
  json_str(ev.artifact_digest.to_hex()) +
  ",\"statement_digest\":" +
  json_str(ev.statement_digest.to_hex()) +
  ",\"receipt_binding_digest\":" +
  json_str(ev.receipt_binding_digest.to_hex()) +
  ",\"source_label\":" +
  json_str(ev.source_label) +
  ",\"summary\":" +
  json_str(ev.summary) +
  "}"
}

///|
fn json_evidence_array(xs : Array[EvidenceRef]) -> String {
  let sorted = sort_evidence_refs(xs)
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < sorted.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_evidence(sorted[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn json_port(p : CatPort) -> String {
  "{\"name\":" +
  json_str(p.name) +
  ",\"type\":" +
  json_str(p.ty.display_label()) +
  ",\"canonical_type\":" +
  json_str(p.ty.canonical_string()) +
  ",\"discipline\":" +
  json_str(p.discipline.label()) +
  ",\"multiplicity\":" +
  json_str(p.multiplicity.label()) +
  ",\"visibility\":" +
  json_str(p.visibility.label()) +
  "}"
}

///|
fn json_port_array(xs : Array[CatPort]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_port(xs[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn json_binding(b : DiagramBinding) -> String {
  "{\"schema_version\":" +
  b.schema_version.to_string() +
  ",\"diagram_id\":" +
  json_str(b.diagram_id) +
  ",\"title\":" +
  json_str(b.title) +
  ",\"subtitle\":" +
  json_str(b.subtitle) +
  ",\"domain\":" +
  json_str(b.domain) +
  ",\"description_digest\":" +
  json_str(b.description_digest.to_hex()) +
  ",\"checked_term_digest\":" +
  json_str(b.checked_term_digest.to_hex()) +
  ",\"profile_digest\":" +
  json_str(b.profile_digest.to_hex()) +
  ",\"registry_digest\":" +
  json_str(b.registry_digest.to_hex()) +
  ",\"revision_digest\":" +
  json_str(b.revision_digest.to_hex()) +
  "}"
}

///|
fn json_layout(lay : DiagramLayout) -> String {
  let sb = StringBuilder()
  sb.write_string(
    "{\"width\":" +
    lay.width.to_string() +
    ",\"height\":" +
    lay.height.to_string() +
    ",\"boxes\":[",
  )
  for i = 0; i < lay.boxes.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let b = lay.boxes[i]
    sb.write_string(
      "{\"id\":" +
      json_str(b.id) +
      ",\"kind\":" +
      json_str(b.kind) +
      ",\"frame_style\":" +
      json_str(b.frame_style) +
      ",\"label\":" +
      json_str(b.label) +
      ",\"x\":" +
      b.x.to_string() +
      ",\"y\":" +
      b.y.to_string() +
      ",\"w\":" +
      b.w.to_string() +
      ",\"h\":" +
      b.h.to_string() +
      "}",
    )
  }
  sb.write_string("],\"edges\":[")
  for i = 0; i < lay.edges.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let e = lay.edges[i]
    sb.write_string(
      "{\"id\":" +
      json_str(e.id) +
      ",\"kind\":" +
      json_str(e.kind) +
      ",\"x1\":" +
      e.x1.to_string() +
      ",\"y1\":" +
      e.y1.to_string() +
      ",\"cx\":" +
      e.cx.to_string() +
      ",\"cy\":" +
      e.cy.to_string() +
      ",\"x2\":" +
      e.x2.to_string() +
      ",\"y2\":" +
      e.y2.to_string() +
      ",\"is_secret\":" +
      (if e.is_secret { "true" } else { "false" }) +
      "}",
    )
  }
  sb.write_string("],\"state_rails\":[")
  for i = 0; i < lay.state_rails.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let r = lay.state_rails[i]
    sb.write_string(
      "{\"rail_name\":" +
      json_str(r.rail_name) +
      ",\"y\":" +
      r.y.to_string() +
      ",\"x_start\":" +
      r.x_start.to_string() +
      ",\"x_end\":" +
      r.x_end.to_string() +
      ",\"taps\":[",
    )
    for j = 0; j < r.taps.length(); j = j + 1 {
      if j > 0 {
        sb.write_char(',')
      }
      sb.write_string(
        "{\"cell_id\":" +
        json_str(r.taps[j].0) +
        ",\"x\":" +
        r.taps[j].1.to_string() +
        ",\"y\":" +
        r.taps[j].2.to_string() +
        "}",
      )
    }
    sb.write_string("]}")
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn json_overlay(ov : CounterfactualOverlay) -> String {
  "{\"id\":" +
  json_str(ov.id) +
  ",\"label\":" +
  json_str(ov.label) +
  ",\"kind\":" +
  json_str(ov.kind.label()) +
  ",\"target_element_id\":" +
  json_str(ov.target_element_id) +
  ",\"description\":" +
  json_str(ov.description) +
  ",\"error_code\":" +
  json_str(ov.error_witness.code()) +
  ",\"error_message\":" +
  json_str(ov.error_witness.message()) +
  ",\"base_semantic_digest\":" +
  json_str(ov.base_semantic_digest.to_hex()) +
  ",\"related_evidence\":" +
  json_evidence_array(ov.related_evidence) +
  "}"
}

///|
fn sort_overlays(
  xs : Array[CounterfactualOverlay],
) -> Array[CounterfactualOverlay] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    let mut best = i
    for j = i + 1; j < n; j = j + 1 {
      if out[j].id < out[best].id {
        best = j
      }
    }
    if best != i {
      let tmp = out[i]
      out[i] = out[best]
      out[best] = tmp
    }
  }
  out
}

///|
/// Encode a validated Silverfire diagram + segregated counterfactual overlays into
/// the canonical deterministic `silverfire.cat.v1` JSON string (including
/// `reading_order_outline` and honest `digest_guarantees`), invariant under
/// node/wire table permutation and identical across all 4 MoonBit targets.
pub fn encode_diagram_json_string(
  diagram : ValidatedDiagram,
  overlays? : Array[CounterfactualOverlay] = [],
) -> String {
  let lay = layout_diagram(diagram)
  let outline = build_reading_order_outline(diagram, overlays~)
  let sb = StringBuilder()
  sb.write_string(
    "{\"schema\":\"silverfire.cat.v1\",\"digest_guarantees\":\"permutation-invariant over node/wire tables; preserves boundary and state-rail order; bit-identical across native, wasm, wasm-gc, and js\",\"kind\":" +
    json_str(diagram.kind_label()) +
    ",\"semantic_digest\":" +
    json_str(diagram.semantic_digest().to_hex()) +
    ",\"binding\":" +
    json_binding(diagram.binding()) +
    ",\"graph\":",
  )
  match diagram {
    String(v) => {
      let d = v.diagram()
      sb.write_string(
        "{\"doctrine\":{\"label\":" +
        json_str(d.doctrine.label) +
        ",\"has_dagger\":" +
        (if d.doctrine.has_dagger { "true" } else { "false" }) +
        ",\"has_feedback\":" +
        (if d.doctrine.has_feedback { "true" } else { "false" }) +
        "},\"inputs\":" +
        json_port_array(d.inputs) +
        ",\"outputs\":" +
        json_port_array(d.outputs) +
        ",\"cells\":[",
      )
      for i = 0; i < d.cells.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let c = d.cells[i]
        sb.write_string(
          "{\"id\":" +
          json_str(c.id) +
          ",\"label\":" +
          json_str(c.label) +
          ",\"kind\":" +
          json_str(c.kind.label()) +
          ",\"box_class\":" +
          json_str(c.box_class.label()) +
          ",\"declassifies\":" +
          (if c.declassifies { "true" } else { "false" }) +
          ",\"inputs\":" +
          json_port_array(c.inputs) +
          ",\"outputs\":" +
          json_port_array(c.outputs) +
          ",\"evidence\":" +
          json_evidence_array(c.evidence) +
          "}",
        )
      }
      sb.write_string("],\"wires\":[")
      for i = 0; i < d.wires.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let w = d.wires[i]
        sb.write_string(
          "{\"id\":" +
          json_str(w.id) +
          ",\"source\":" +
          json_str(w.source.canonical_key()) +
          ",\"sink\":" +
          json_str(w.sink.canonical_key()) +
          ",\"type\":" +
          json_str(w.ty.display_label()) +
          ",\"discipline\":" +
          json_str(w.discipline.label()) +
          ",\"visibility\":" +
          json_str(w.visibility.label()) +
          ",\"label\":" +
          json_str(w.label) +
          "}",
        )
      }
      sb.write_string("],\"state_rail_schedules\":[")
      let scheds = v.state_rail_schedules()
      for i = 0; i < scheds.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        sb.write_string(
          "{\"rail_name\":" +
          json_str(scheds[i].rail_name) +
          ",\"ordered_cell_ids\":" +
          json_str_array(scheds[i].ordered_cell_ids) +
          "}",
        )
      }
      sb.write_string("]}")
    }
    Commutative(v) => {
      let d = v.diagram()
      sb.write_string(
        "{\"category\":" +
        json_str(d.category.label()) +
        ",\"objects\":[",
      )
      for i = 0; i < d.objects.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let o = d.objects[i]
        sb.write_string(
          "{\"id\":" +
          json_str(o.id) +
          ",\"label\":" +
          json_str(o.label) +
          ",\"type\":" +
          json_str(o.ty.display_label()) +
          ",\"grid_col\":" +
          o.grid_col.to_string() +
          ",\"grid_row\":" +
          o.grid_row.to_string() +
          "}",
        )
      }
      sb.write_string("],\"arrows\":[")
      for i = 0; i < d.arrows.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let a = d.arrows[i]
        sb.write_string(
          "{\"id\":" +
          json_str(a.id) +
          ",\"source_id\":" +
          json_str(a.source_id) +
          ",\"target_id\":" +
          json_str(a.target_id) +
          ",\"label\":" +
          json_str(a.label) +
          ",\"kind\":" +
          json_str(a.kind.label()) +
          ",\"evidence\":" +
          json_evidence_array(a.evidence) +
          "}",
        )
      }
      sb.write_string("],\"faces\":[")
      for i = 0; i < d.faces.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let f = d.faces[i]
        sb.write_string(
          "{\"id\":" +
          json_str(f.id) +
          ",\"label\":" +
          json_str(f.label) +
          ",\"left_path\":" +
          json_str_array(f.left_path) +
          ",\"right_path\":" +
          json_str_array(f.right_path) +
          ",\"status_kind\":" +
          json_str(f.status.kind_label()),
        )
        match f.status {
          Commutes(ev) => sb.write_string(",\"evidence\":" + json_evidence(ev))
          NonCommuting(w) =>
            sb.write_string(
              ",\"counterexample_summary\":" +
              json_str(w.counterexample_summary) +
              ",\"evidence\":" +
              json_evidence(w.evidence),
            )
          Unknown(note) => sb.write_string(",\"note\":" + json_str(note))
        }
        sb.write_char('}')
      }
      sb.write_string("],\"universals\":[")
      for i = 0; i < d.universals.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let u = d.universals[i]
        sb.write_string(
          "{\"id\":" +
          json_str(u.id) +
          ",\"kind\":" +
          json_str(u.kind.label()) +
          ",\"apex_object_id\":" +
          json_str(u.apex_object_id) +
          ",\"involved_arrow_ids\":" +
          json_str_array(@pv.sort_strings(u.involved_arrow_ids)) +
          ",\"label\":" +
          json_str(u.label) +
          ",\"evidence\":" +
          json_evidence(u.evidence) +
          "}",
        )
      }
      sb.write_string("]}")
    }
    Functor(v) => {
      let d = v.diagram()
      sb.write_string(
        "{\"functor_name\":" +
        json_str(d.functor_name) +
        ",\"source_category\":" +
        json_str(d.source_category.label()) +
        ",\"target_category\":" +
        json_str(d.target_category.label()) +
        ",\"object_map\":[",
      )
      for i = 0; i < d.object_map.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let m = d.object_map[i]
        sb.write_string(
          "{\"source\":" +
          json_str(m.source_obj_id) +
          ",\"target\":" +
          json_str(m.target_obj_id) +
          "}",
        )
      }
      sb.write_string("],\"arrow_map\":[")
      for i = 0; i < d.arrow_map.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let m = d.arrow_map[i]
        sb.write_string(
          "{\"source\":" +
          json_str(m.source_arrow_id) +
          ",\"target\":" +
          json_str(m.target_arrow_id) +
          "}",
        )
      }
      sb.write_string("],\"nat_trans\":[")
      for i = 0; i < d.nat_trans.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let nt = d.nat_trans[i]
        sb.write_string(
          "{\"id\":" +
          json_str(nt.id) +
          ",\"label\":" +
          json_str(nt.label) +
          ",\"squares\":[",
        )
        for j = 0; j < nt.squares.length(); j = j + 1 {
          if j > 0 {
            sb.write_char(',')
          }
          let sq = nt.squares[j]
          sb.write_string(
            "{\"source_arrow_id\":" +
            json_str(sq.source_arrow_id) +
            ",\"target_f_arrow_id\":" +
            json_str(sq.target_f_arrow_id) +
            ",\"target_g_arrow_id\":" +
            json_str(sq.target_g_arrow_id) +
            ",\"status_kind\":" +
            json_str(sq.status.kind_label()) +
            "}",
          )
        }
        sb.write_string("],\"evidence\":" + json_evidence(nt.evidence) + "}")
      }
      sb.write_string("]}")
    }
    Assurance(v) => {
      let d = v.diagram()
      sb.write_string("{\"lanes\":[")
      for i = 0; i < d.lanes.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        sb.write_string(
          "{\"kind\":" +
          json_str(d.lanes[i].0.label()) +
          ",\"label\":" +
          json_str(d.lanes[i].1) +
          "}",
        )
      }
      sb.write_string("],\"rows\":[")
      for i = 0; i < d.rows.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let r = d.rows[i]
        sb.write_string(
          "{\"id\":" +
          json_str(r.id) +
          ",\"claim_id\":" +
          json_str(r.claim_id) +
          ",\"target_id\":" +
          json_str(r.target_id) +
          ",\"label\":" +
          json_str(r.label) +
          ",\"status\":" +
          json_str(r.disposition.status().label()) +
          ",\"status_rank\":" +
          r.disposition.status().rank().to_string() +
          ",\"disposition\":" +
          json_str(r.disposition.canonical_string()) +
          ",\"barred\":" +
          (if r.disposition.is_barred() { "true" } else { "false" }) +
          ",\"evidence\":" +
          json_evidence_array(r.evidence) +
          "}",
        )
      }
      sb.write_string("],\"dependencies\":[")
      for i = 0; i < d.dependencies.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let dep = d.dependencies[i]
        sb.write_string(
          "{\"id\":" +
          json_str(dep.id) +
          ",\"premises\":" +
          json_str_array(dep.premise_row_ids) +
          ",\"conclusion\":" +
          json_str(dep.conclusion_row_id) +
          ",\"label\":" +
          json_str(dep.label) +
          "}",
        )
      }
      sb.write_string("]}")
    }
  }
  sb.write_string(",\"layout\":" + json_layout(lay) + ",\"reading_order_outline\":[")
  for i = 0; i < outline.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let it = outline[i]
    sb.write_string(
      "{\"id\":" +
      json_str(it.id) +
      ",\"kind\":" +
      json_str(it.kind) +
      ",\"label\":" +
      json_str(it.label) +
      ",\"sentence\":" +
      json_str(it.sentence) +
      "}",
    )
  }
  sb.write_string("],\"counterfactual_overlays\":[")
  let sorted_ovs = sort_overlays(overlays)
  let mut emitted_ov = 0
  for i = 0; i < sorted_ovs.length(); i = i + 1 {
    match validate_counterfactual_overlay(diagram, sorted_ovs[i]) {
      Ok(_) => {
        if emitted_ov > 0 {
          sb.write_char(',')
        }
        sb.write_string(json_overlay(sorted_ovs[i]))
        emitted_ov = emitted_ov + 1
      }
      Err(_) => ()
    }
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// Encode a validated Silverfire diagram + segregated counterfactual overlays as canonical UTF-8 bytes.
pub fn encode_diagram_json(
  diagram : ValidatedDiagram,
  overlays? : Array[CounterfactualOverlay] = [],
) -> Bytes {
  utf8_bytes_of(encode_diagram_json_string(diagram, overlays~))
}
