///|
/// Width-budgeted 1:1 semantic reflow SVG renderer (`render_svg_ex`), injective
/// per-instance SVG ID namespacing (`SF-CAT-20`), scoped standalone `<style>`
/// (`Audit SF-CAT-18`), dual-mode inline/standalone rendering (`inline_mode`),
/// overlay `base_semantic_digest` enforcement (`Audit SF-CAT-20`), and
/// responsive layouts across all 4 diagram families:
///   - `width_budget == 0`      : unconstrained native desktop layout
///   - `width_budget > 420`     : horizontal band-wrapping SMC with paired
///                                continuation chips (`wN ▸` / `▸ wN`) & repeated
///                                state rails; column-banded Commutative;
///                                side-by-side or stacked Functor & Assurance
///   - `0 < width_budget <= 420`: vertical top-to-bottom mobile flow (1:1 scale,
///                                >= 12px text everywhere, zero overlaps/overflow)

///|
fn int_to_hex_lower(n : Int) -> String {
  if n == 0 {
    return "0"
  }
  let mut v = n
  let rev : Array[Char] = []
  while v > 0 {
    rev.push(hex_nibble_lower(v & 0xF))
    v = v >> 4
  }
  let sb = StringBuilder()
  let mut i = rev.length() - 1
  while i >= 0 {
    sb.write_char(rev[i])
    i = i - 1
  }
  sb.to_string()
}

///|
/// Injective SVG ID encoder (`SF-CAT-20`): ASCII `[A-Za-z0-9-]` pass through verbatim,
/// and EVERY other Unicode scalar (including `_`, `/`, `:`, space) is encoded as
/// `_<hex>_`. Since `_` itself encodes as `_5f_`, no two distinct strings ever collide
/// (e.g. `"demo/a"` -> `"demo_2f_a"` vs `"demo_a"` -> `"demo_5f_a"`).
pub fn encode_svg_id_injective(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw {
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' {
      sb.write_char(ch)
    } else {
      sb.write_char('_')
      sb.write_string(int_to_hex_lower(ch.to_int()))
      sb.write_char('_')
    }
  }
  sb.to_string()
}

///|
/// Build a strictly injective length-framed per-figure SVG root ID over the full tuple
/// `(instance_prefix, diagram_id, theme, active_cf_id, inline_mode)` (`SF-CAT-20`, `R2-08`):
/// `sf-p<len>x<enc(prefix)>-d<len>x<enc(diagram_id)>-t<len>x<theme>-c<len>x<enc(cf)>-m<0|1>`.
/// Because every field is preceded by its exact encoded length and delimiter `x`,
/// `("a", "b-c")` (`sf-p1xa-d3xb-c-...`) and `("a-b", "c")` (`sf-p3xa-b-d1xc-...`)
/// can NEVER collide (nor any derived `<defs>`/`marker`/`pattern`/`title`/`desc` IDs!).
pub fn build_svg_root_id(
  diagram_id : String,
  theme : Theme,
  instance_prefix : String,
  active_cf_id : String?,
  inline_mode : Bool,
) -> String {
  let pref_enc = encode_svg_id_injective(instance_prefix)
  let diag_enc = encode_svg_id_injective(diagram_id)
  let theme_s = theme.label()
  let cf_enc = match active_cf_id {
    Some(cid) => encode_svg_id_injective(cid)
    None => ""
  }
  let mode_s = if inline_mode { "1" } else { "0" }
  "sf-p" +
  pref_enc.length().to_string() +
  "x" +
  pref_enc +
  "-d" +
  diag_enc.length().to_string() +
  "x" +
  diag_enc +
  "-t" +
  theme_s.length().to_string() +
  "x" +
  theme_s +
  "-c" +
  cf_enc.length().to_string() +
  "x" +
  cf_enc +
  "-m" +
  mode_s
}

///|
/// Word-wrap `s` into lines of at most `max_chars` characters, breaking long
/// unbroken tokens cleanly so text NEVER overflows its enclosing box or viewport.
fn wrap_text_lines(s : String, max_chars : Int) -> Array[String] {
  let limit = max_int(8, max_chars)
  let chars : Array[Char] = []
  for ch in s {
    chars.push(ch)
  }
  if chars.length() == 0 {
    return []
  }
  // Split into whitespace-delimited tokens first
  let words : Array[String] = []
  let cur_w = StringBuilder()
  let mut cur_len = 0
  for ch in chars {
    if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
      if cur_len > 0 {
        words.push(cur_w.to_string())
        cur_w.reset()
        cur_len = 0
      }
    } else {
      cur_w.write_char(ch)
      cur_len = cur_len + 1
    }
  }
  if cur_len > 0 {
    words.push(cur_w.to_string())
  }
  if words.length() == 0 {
    return []
  }

  let lines : Array[String] = []
  let mut line = ""
  let mut line_len = 0
  for w in words {
    let w_chars : Array[Char] = []
    for ch in w {
      w_chars.push(ch)
    }
    let w_len = w_chars.length()
    if w_len > limit {
      if line_len > 0 {
        lines.push(line)
        line = ""
        line_len = 0
      }
      let mut idx = 0
      while idx < w_len {
        let take = min_int(limit, w_len - idx)
        let chunk = StringBuilder()
        for k = 0; k < take; k = k + 1 {
          chunk.write_char(w_chars[idx + k])
        }
        let chunk_s = chunk.to_string()
        if idx + take < w_len {
          lines.push(chunk_s)
        } else {
          line = chunk_s
          line_len = take
        }
        idx = idx + take
      }
    } else if line_len == 0 {
      line = w
      line_len = w_len
    } else if line_len + 1 + w_len <= limit {
      line = line + " " + w
      line_len = line_len + 1 + w_len
    } else {
      lines.push(line)
      line = w
      line_len = w_len
    }
  }
  if line_len > 0 {
    lines.push(line)
  }
  lines
}

///|
fn abs_int(x : Int) -> Int {
  if x < 0 { -x } else { x }
}

///|
/// Semantic short display label for SMC continuation chips and wire stubs (`V2`):
/// strips redundant `Opaque:` / `Authority:` prefixes and curve suffixes (`:secp256k1`,
/// `:p256`, `:ed25519`) and compacts overly long compound names so distinct wires stay
/// readable without `...` truncation at desktop budgets.
fn short_wire_display_label(raw : String) -> String {
  let mut s = raw
  s = replace_substr(s, "Opaque:", "")
  s = replace_substr(s, "Authority:", "")
  s = replace_substr(s, ":secp256k1", "")
  s = replace_substr(s, ":ed25519", "")
  s = replace_substr(s, ":p256", "")
  s = replace_substr(s, "PendingRecord", "PendingRec")
  s = replace_substr(s, "Fee/Collateral", "Fee/Collat")
  s = replace_substr(s, "LedgerReceipt", "LedgerRes")
  s = replace_substr(s, "UtxowValidated", "UtxowValid")
  math_unicode(s)
}

///|
/// Emit scoped standalone `<style>` rules (`#<svg_id> .sf-...`) so multiple standalone
/// SVGs in one document NEVER bleed Midnight/Vellum rules across figures (`Audit SF-CAT-18`).
/// Error Rose rules are omitted whenever `include_error == false`.
fn emit_scoped_standalone_style(
  sb : StringBuilder,
  svg_id : String,
  pal : ThemePalette,
  include_error : Bool,
) -> Unit {
  let p = "#" + svg_id + " "
  sb.write_string("<style>")
  sb.write_string(p + ".sf-sans{font-family:ui-sans-serif,system-ui,-apple-system,sans-serif}")
  sb.write_string(p + ".sf-math{font-family:\"STIX Two Text\",\"Cambria Math\",\"Latin Modern Math\",Georgia,\"Times New Roman\",serif}")
  sb.write_string(p + ".sf-math-italic{font-family:\"STIX Two Text\",\"Cambria Math\",\"Latin Modern Math\",Georgia,\"Times New Roman\",serif;font-style:italic}")
  sb.write_string(p + ".sf-mono{font-family:ui-monospace,SFMono-Regular,Menlo,monospace}")
  sb.write_string(p + ".sf-bg{fill:" + pal.bg + "}")
  sb.write_string(p + ".sf-surface{fill:" + pal.surface + ";stroke:" + pal.border + "}")
  sb.write_string(p + ".sf-box{fill:" + pal.surface_box + "}")
  sb.write_string(p + ".sf-math-node{fill:none;stroke:none;pointer-events:all}")
  sb.write_string(p + ".sf-fill-bg{fill:" + pal.bg + "}")
  sb.write_string(p + ".sf-stroke-bg{stroke:" + pal.bg + "}")
  sb.write_string(p + ".sf-fill-none{fill:none}")
  sb.write_string(p + ".sf-fill-surface{fill:" + pal.surface + "}")
  sb.write_string(p + ".sf-fill-box{fill:" + pal.surface_box + "}")
  sb.write_string(p + ".sf-fill-text{fill:" + pal.text + "}")
  sb.write_string(p + ".sf-fill-muted{fill:" + pal.muted + "}")
  sb.write_string(p + ".sf-fill-primary{fill:" + pal.primary + "}")
  sb.write_string(p + ".sf-fill-secondary{fill:" + pal.secondary + "}")
  sb.write_string(p + ".sf-fill-tertiary{fill:" + pal.tertiary + "}")
  sb.write_string(p + ".sf-fill-warning{fill:" + pal.warning + "}")
  sb.write_string(p + ".sf-text{fill:" + pal.text + "}")
  sb.write_string(p + ".sf-muted{fill:" + pal.muted + "}")
  sb.write_string(p + ".sf-text-primary{fill:" + pal.primary + "}")
  sb.write_string(p + ".sf-text-secondary{fill:" + pal.secondary + "}")
  sb.write_string(p + ".sf-text-tertiary{fill:" + pal.tertiary + "}")
  sb.write_string(p + ".sf-text-warning{fill:" + pal.warning + "}")
  sb.write_string(p + ".sf-stroke-none{stroke:none}")
  sb.write_string(p + ".sf-stroke-border{stroke:" + pal.border + "}")
  sb.write_string(p + ".sf-stroke-text{stroke:" + pal.text + "}")
  sb.write_string(p + ".sf-stroke-muted{stroke:" + pal.muted + "}")
  sb.write_string(p + ".sf-stroke-primary{stroke:" + pal.primary + "}")
  sb.write_string(p + ".sf-stroke-secondary{stroke:" + pal.secondary + "}")
  sb.write_string(p + ".sf-stroke-tertiary{stroke:" + pal.tertiary + "}")
  sb.write_string(p + ".sf-stroke-warning{stroke:" + pal.warning + "}")
  if include_error {
    sb.write_string(p + ".sf-fill-error{fill:" + pal.error + "}")
    sb.write_string(p + ".sf-text-error{fill:" + pal.error + "}")
    sb.write_string(p + ".sf-stroke-error{stroke:" + pal.error + "}")
  }
  sb.write_string("</style>")
}

///|
/// Emit semantic `<defs>` markers & hatched boundary pattern using CSS classes only
/// (zero inline colors, works identically in inline CSS-var mode and standalone scoped-style mode!).
fn emit_semantic_defs(
  sb : StringBuilder,
  svg_id : String,
  include_error : Bool,
) -> Unit {
  let m_plain = svg_id + "-arr-plain"
  let m_primary = svg_id + "-arr-primary"
  let m_epi = svg_id + "-arr-epi"
  let m_hook = svg_id + "-arr-hook"
  let m_tertiary = svg_id + "-arr-tertiary"
  let m_nat2 = svg_id + "-arr-nat2"
  let m_warn = svg_id + "-arr-warn"
  let m_error = svg_id + "-arr-error"
  let p_hatch = svg_id + "-barred-hatch"
  sb.write_string("<defs>")
  // Classic tikz-cd / Computer Modern barbed arrowheads (V5)
  sb.write_string(
    "<marker id=\"" +
    m_plain +
    "\" viewBox=\"0 0 10 10\" refX=\"8.5\" refY=\"5\" markerWidth=\"8\" markerHeight=\"8\" orient=\"auto-start-reverse\"><path class=\"sf-fill-none sf-stroke-text\" d=\"M 1.5 1.5 Q 5 4.2 8.5 5 Q 5 5.8 1.5 8.5\" stroke-width=\"1.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></marker>",
  )
  sb.write_string(
    "<marker id=\"" +
    m_primary +
    "\" viewBox=\"0 0 10 10\" refX=\"8.5\" refY=\"5\" markerWidth=\"8\" markerHeight=\"8\" orient=\"auto-start-reverse\"><path class=\"sf-fill-none sf-stroke-primary\" d=\"M 1.5 1.5 Q 5 4.2 8.5 5 Q 5 5.8 1.5 8.5\" stroke-width=\"1.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></marker>",
  )
  // Genuine tikz-cd double-headed epimorphism arrowhead (↠)
  sb.write_string(
    "<marker id=\"" +
    m_epi +
    "\" viewBox=\"0 0 16 10\" refX=\"14.5\" refY=\"5\" markerWidth=\"12\" markerHeight=\"8\" orient=\"auto-start-reverse\"><path class=\"sf-fill-none sf-stroke-primary\" d=\"M 1.5 1.5 Q 4.8 4.2 8 5 Q 4.8 5.8 1.5 8.5 M 8 1.5 Q 11.3 4.2 14.5 5 Q 11.3 5.8 8 8.5\" stroke-width=\"1.45\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></marker>",
  )
  // Genuine tikz-cd hooked monomorphism / section tail (↪: half-loop hook above shaft!)
  sb.write_string(
    "<marker id=\"" +
    m_hook +
    "\" viewBox=\"0 0 12 10\" refX=\"6\" refY=\"5\" markerWidth=\"10\" markerHeight=\"9\" orient=\"auto\"><path class=\"sf-fill-none sf-stroke-secondary\" d=\"M 6 1.2 C 1.8 1.2 1.8 5 6 5\" stroke-width=\"1.5\" stroke-linecap=\"round\"/></marker>",
  )
  sb.write_string(
    "<marker id=\"" +
    m_tertiary +
    "\" viewBox=\"0 0 10 10\" refX=\"8.5\" refY=\"5\" markerWidth=\"8\" markerHeight=\"8\" orient=\"auto-start-reverse\"><path class=\"sf-fill-none sf-stroke-tertiary\" d=\"M 1.5 1.5 Q 5 4.2 8.5 5 Q 5 5.8 1.5 8.5\" stroke-width=\"1.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></marker>",
  )
  // Genuine tikz-cd 2-cell double-arrow head for natural transformations (⇒)
  sb.write_string(
    "<marker id=\"" +
    m_nat2 +
    "\" viewBox=\"0 0 12 12\" refX=\"9.5\" refY=\"6\" markerWidth=\"9\" markerHeight=\"9\" orient=\"auto-start-reverse\"><path class=\"sf-fill-none sf-stroke-tertiary\" d=\"M 2 1.5 Q 6 4.5 9.5 6 Q 6 7.5 2 10.5\" stroke-width=\"1.7\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></marker>",
  )
  sb.write_string(
    "<marker id=\"" +
    m_warn +
    "\" viewBox=\"0 0 10 10\" refX=\"8.5\" refY=\"5\" markerWidth=\"8\" markerHeight=\"8\" orient=\"auto-start-reverse\"><path class=\"sf-fill-none sf-stroke-warning\" d=\"M 1.5 1.5 Q 5 4.2 8.5 5 Q 5 5.8 1.5 8.5\" stroke-width=\"1.5\" stroke-linecap=\"round\" stroke-linejoin=\"round\"/></marker>",
  )
  if include_error {
    sb.write_string(
      "<marker id=\"" +
      m_error +
      "\" viewBox=\"0 0 10 10\" refX=\"9\" refY=\"5\" markerWidth=\"7\" markerHeight=\"7\" orient=\"auto-start-reverse\"><path class=\"sf-fill-error\" d=\"M 0 1 L 10 5 L 0 9 z\"/></marker>",
    )
  }
  sb.write_string(
    "<pattern id=\"" +
    p_hatch +
    "\" width=\"8\" height=\"8\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(45)\"><line class=\"sf-stroke-warning\" x1=\"0\" y1=\"0\" x2=\"0\" y2=\"8\" stroke-width=\"2\"/></pattern>",
  )
  sb.write_string("</defs>")
}

///|
fn render_lock_glyph_cls(sb : StringBuilder, x : Int, y : Int) -> Unit {
  sb.write_string(
    "<g data-cat-kind=\"secret-lock\"><path class=\"sf-fill-none sf-stroke-warning\" d=\"M " +
    (x - 3).to_string() +
    " " +
    (y - 2).to_string() +
    " L " +
    (x - 3).to_string() +
    " " +
    (y - 5).to_string() +
    " C " +
    (x - 3).to_string() +
    " " +
    (y - 8).to_string() +
    " " +
    (x + 3).to_string() +
    " " +
    (y - 8).to_string() +
    " " +
    (x + 3).to_string() +
    " " +
    (y - 5).to_string() +
    " L " +
    (x + 3).to_string() +
    " " +
    (y - 2).to_string() +
    "\" stroke-width=\"1.5\"/><rect class=\"sf-fill-warning\" x=\"" +
    (x - 5).to_string() +
    "\" y=\"" +
    (y - 2).to_string() +
    "\" width=\"10\" height=\"7\" rx=\"1\"/></g>",
  )
}

///|
fn rects_overlap_padded(
  ax : Int,
  ay : Int,
  aw : Int,
  ah : Int,
  bx : Int,
  by : Int,
  bw : Int,
  bh : Int,
  pad : Int,
) -> Bool {
  ax - pad < bx + bw &&
  ax + aw + pad > bx &&
  ay - pad < by + bh &&
  ay + ah + pad > by
}

///|
fn find_clear_pill_y(
  cx : Int,
  pref_cy : Int,
  pw : Int,
  ph : Int,
  min_y : Int,
  max_y : Int,
  occupied : Array[(Int, Int, Int, Int)],
) -> Int {
  let px = cx - pw / 2
  let offsets = [0, -24, 24, -48, 48, -72, 72, -96, 96, 120, -120]
  for off in offsets {
    let cand_cy = pref_cy + off
    if cand_cy - ph / 2 >= min_y && cand_cy + ph / 2 <= max_y {
      let py = cand_cy - ph / 2
      let mut hit = false
      for r in occupied {
        if rects_overlap_padded(px, py, pw, ph, r.0, r.1, r.2, r.3, 4) {
          hit = true
          break
        }
      }
      if !hit {
        return cand_cy
      }
    }
  }
  max_int(min_y + ph / 2, min_int(max_y - ph / 2, pref_cy))
}

///|
///|
/// Render XML-escaped math text line with genuine lowered subscript `ℤ` on `⊗ℤ`
/// (keeping `font-size >= 12` so readability gates always pass!).
fn emit_math_line_xml(sb : StringBuilder, line : String, font_size : Int) -> Unit {
  if font_size >= 14 && line.contains("⊗ℤ") {
    let chars : Array[Char] = []
    for ch in line {
      chars.push(ch)
    }
    let buf = StringBuilder()
    let mut i = 0
    while i < chars.length() {
      if i + 1 < chars.length() && chars[i] == '⊗' && chars[i + 1] == 'ℤ' {
        if buf.to_string() != "" {
          sb.write_string(escape_xml_str(buf.to_string()))
          buf.reset()
        }
        sb.write_string("⊗<tspan font-size=\"12\" dy=\"3\">ℤ</tspan><tspan dy=\"-3\">")
        i = i + 2
        let rest = StringBuilder()
        while i < chars.length() {
          if i + 1 < chars.length() && chars[i] == '⊗' && chars[i + 1] == 'ℤ' {
            break
          }
          rest.write_char(chars[i])
          i = i + 1
        }
        sb.write_string(escape_xml_str(rest.to_string()))
        sb.write_string("</tspan>")
      } else {
        buf.write_char(chars[i])
        i = i + 1
      }
    }
    if buf.to_string() != "" {
      sb.write_string(escape_xml_str(buf.to_string()))
    }
  } else {
    sb.write_string(escape_xml_str(line))
  }
}

///|
fn emit_wrapped_text_elem(
  sb : StringBuilder,
  cls : String,
  x : Int,
  first_y : Int,
  lh : Int,
  font_size : Int,
  bold : Bool,
  anchor : String,
  owner_box_id : String,
  lines : Array[String],
) -> Unit {
  if lines.length() == 0 {
    return
  }
  let weight = if bold { " font-weight=\"700\"" } else { "" }
  let anc = if anchor != "" { " text-anchor=\"" + anchor + "\"" } else { "" }
  let in_attr = if owner_box_id != "" {
    " data-sf-in=\"" + escape_xml_str(owner_box_id) + "\""
  } else {
    ""
  }
  sb.write_string(
    "<text class=\"" +
    cls +
    "\" x=\"" +
    x.to_string() +
    "\" y=\"" +
    first_y.to_string() +
    "\"" +
    anc +
    " font-size=\"" +
    font_size.to_string() +
    "\"" +
    weight +
    in_attr +
    ">",
  )
  if lines.length() == 1 {
    emit_math_line_xml(sb, lines[0], font_size)
  } else {
    for i = 0; i < lines.length(); i = i + 1 {
      let dy = if i == 0 { "0" } else { lh.to_string() }
      sb.write_string(
        "<tspan x=\"" +
        x.to_string() +
        "\" dy=\"" +
        dy +
        "\">",
      )
      emit_math_line_xml(sb, lines[i], font_size)
      sb.write_string("</tspan>")
    }
  }
  sb.write_string("</text>")
}

///|
fn emit_label_pill_cls(
  sb : StringBuilder,
  cx : Int,
  cy : Int,
  text : String,
  text_cls : String,
  font_cls : String,
  bold : Bool,
  max_w : Int,
) -> (Int, Int, Int, Int) {
  let lines = if max_w > 40 {
    wrap_text_lines(text, max_int(8, (max_w - 16) / 8))
  } else {
    [text]
  }
  let safe_lines = if lines.length() == 0 { [text] } else { lines }
  let mut max_n = 2
  for ln in safe_lines {
    let n = display_char_len(ln)
    if n > max_n {
      max_n = n
    }
  }
  let lh = 15
  let pw = max_int(32, max_n * 8 + 16)
  let ph = max_int(20, safe_lines.length() * lh + 6)
  let px = cx - pw / 2
  let py = cy - ph / 2
  sb.write_string(
    "<rect class=\"sf-fill-surface sf-stroke-none\" x=\"" +
    px.to_string() +
    "\" y=\"" +
    py.to_string() +
    "\" width=\"" +
    pw.to_string() +
    "\" height=\"" +
    ph.to_string() +
    "\" rx=\"4\"/>",
  )
  let weight = if bold { " font-weight=\"600\"" } else { "" }
  let first_y = if safe_lines.length() == 1 {
    cy + 4
  } else {
    py + 15
  }
  sb.write_string(
    "<text class=\"" +
    font_cls +
    " " +
    text_cls +
    "\" x=\"" +
    cx.to_string() +
    "\" y=\"" +
    first_y.to_string() +
    "\" text-anchor=\"middle\" font-size=\"12\"" +
    weight +
    ">",
  )
  if safe_lines.length() == 1 {
    sb.write_string(escape_xml_str(safe_lines[0]))
  } else {
    for i = 0; i < safe_lines.length(); i = i + 1 {
      let dy = if i == 0 { "0" } else { lh.to_string() }
      sb.write_string(
        "<tspan x=\"" +
        cx.to_string() +
        "\" dy=\"" +
        dy +
        "\">" +
        escape_xml_str(safe_lines[i]) +
        "</tspan>",
      )
    }
  }
  sb.write_string("</text>")
  (px, py, pw, ph)
}

///|
fn emit_box_card(
  sb : StringBuilder,
  p_hatch : String,
  id : String,
  kind : String,
  frame_style : String,
  stroke_cls : String,
  rx : Int,
  x : Int,
  y : Int,
  w : Int,
  h : Int,
  title_lines : Array[String],
  sub_lines : Array[String],
  title_fs : Int,
) -> Unit {
  let esc_id = escape_xml_str(id)
  sb.write_string(
    "<g class=\"sf-interactive\" data-sf-id=\"" +
    esc_id +
    "\" data-sf-kind=\"" +
    escape_xml_str(kind) +
    "\" data-cat-id=\"" +
    esc_id +
    "\" data-cat-kind=\"" +
    escape_xml_str(kind) +
    "\" data-cat-frame=\"" +
    escape_xml_str(frame_style) +
    "\">",
  )
  if frame_style == "hatched" {
    sb.write_string(
      "<rect data-sf-box=\"" +
      esc_id +
      "\" class=\"" +
      stroke_cls +
      "\" x=\"" +
      x.to_string() +
      "\" y=\"" +
      y.to_string() +
      "\" width=\"" +
      w.to_string() +
      "\" height=\"" +
      h.to_string() +
      "\" rx=\"" +
      rx.to_string() +
      "\" fill=\"url(#" +
      p_hatch +
      ")\" stroke-width=\"1.5\"/>",
    )
    sb.write_string(
      "<rect class=\"sf-box sf-stroke-none\" x=\"" +
      (x + 8).to_string() +
      "\" y=\"" +
      (y + 5).to_string() +
      "\" width=\"" +
      max_int(10, w - 16).to_string() +
      "\" height=\"" +
      max_int(10, h - 10).to_string() +
      "\" rx=\"2\"/>",
    )
  } else if frame_style == "double" {
    sb.write_string(
      "<rect data-sf-box=\"" +
      esc_id +
      "\" class=\"sf-box " +
      stroke_cls +
      "\" x=\"" +
      x.to_string() +
      "\" y=\"" +
      y.to_string() +
      "\" width=\"" +
      w.to_string() +
      "\" height=\"" +
      h.to_string() +
      "\" rx=\"" +
      rx.to_string() +
      "\" stroke-width=\"1.5\"/>",
    )
    sb.write_string(
      "<rect class=\"sf-fill-none " +
      stroke_cls +
      "\" x=\"" +
      (x + 3).to_string() +
      "\" y=\"" +
      (y + 3).to_string() +
      "\" width=\"" +
      max_int(10, w - 6).to_string() +
      "\" height=\"" +
      max_int(10, h - 6).to_string() +
      "\" rx=\"1\" stroke-width=\"1\"/>",
    )
  } else {
    let sw = if frame_style == "dashed-error" { "2" } else { "1.25" }
    let da = if frame_style == "dashed-error" {
      " stroke-dasharray=\"6 3\""
    } else if frame_style == "dashed" {
      " stroke-dasharray=\"5 3\""
    } else {
      ""
    }
    sb.write_string(
      "<rect data-sf-box=\"" +
      esc_id +
      "\" class=\"sf-box " +
      stroke_cls +
      "\" x=\"" +
      x.to_string() +
      "\" y=\"" +
      y.to_string() +
      "\" width=\"" +
      w.to_string() +
      "\" height=\"" +
      h.to_string() +
      "\" rx=\"" +
      rx.to_string() +
      "\" stroke-width=\"" +
      sw +
      "\"" +
      da +
      "/>",
    )
  }

  let pad_x = if frame_style == "hatched" { 16 } else { 12 }
  let text_x = x + pad_x
  let t_lh = title_fs + 5
  let s_lh = 17
  let t_block = title_lines.length() * t_lh
  let gap_ts = if title_lines.length() > 0 && sub_lines.length() > 0 { 4 } else { 0 }
  let s_block = sub_lines.length() * s_lh
  let total_block = t_block + gap_ts + s_block
  let start_top = y + max_int(10, (h - total_block) / 2)
  if title_lines.length() > 0 {
    emit_wrapped_text_elem(
      sb,
      "sf-math sf-text",
      text_x,
      start_top + title_fs,
      t_lh,
      title_fs,
      true,
      "",
      id,
      title_lines,
    )
  }
  if sub_lines.length() > 0 {
    emit_wrapped_text_elem(
      sb,
      "sf-mono sf-muted",
      text_x,
      start_top + t_block + gap_ts + 12,
      s_lh,
      12,
      false,
      "",
      id,
      sub_lines,
    )
  }
  sb.write_string("</g>")
}

///|
/// Display-only MoonBit ADT signature subtitle for textbook universal / commutative /
/// functor objects (`V6`: maps Silverfire MoonBit types directly to bare canvas objects
/// without modifying canonical semantic digests or pinned `R3-B1` statement digests!).
fn adt_object_subtitle(diagram_id : String, obj_id : String, fallback : String) -> String {
  match (diagram_id, obj_id) {
    ("ecdsa-adt-universal", "z_prod") => "SignInputs"
    ("ecdsa-adt-universal", "fn_r") => "r : Fn"
    ("ecdsa-adt-universal", "sig_prod") => "RawSignedSecp256k1 / P256 (LowSScalar*)"
    ("ecdsa-adt-universal", "fn_s") => "s : Fn"
    ("ecdsa-adt-universal", "sig_in") => "Valid (repo: Valid ≅ 1)"
    ("ecdsa-adt-universal", "ver_sum") => "EcdsaVerifyOutcome (1 + EcdsaRejectReason)"
    ("ecdsa-adt-universal", "err_in") => "Invalid(EcdsaRejectReason)"
    ("ecdsa-adt-universal", "t_match") => "match outcome"
    ("ecdsa-adt-universal", "z_cand") => "Candidate (x, y) if y²∘m = (x³+ax+b)∘m"
    ("ecdsa-adt-universal", "e_eq") => "AffinePoint (Fe9Secp256k1 / Fe9P256)"
    ("ecdsa-adt-universal", "fp_pair") => "(Fp, Fp)"
    ("ecdsa-adt-universal", "fp_cod") => "y² vs x³+ax+b"
    ("ecdsa-projective-rcb", "cx_prod") => "(ProjectivePointSecp256k1)²"
    ("ecdsa-projective-rcb", "cx") => "ProjectivePointSecp256k1 (Fe9Secp256k1 / Fe9P256)"
    ("ecdsa-projective-rcb", "e_prod") => "E(𝔽ₚ) × E(𝔽ₚ)"
    ("ecdsa-projective-rcb", "e_grp") => "E(𝔽ₚ) = E_aff(𝔽ₚ) ∪ {𝒪}"
    ("ecdsa-projective-rcb", "fp_prod") => "Fp79 × Fp79"
    ("ecdsa-projective-rcb", "fp") => "Fp79 (mod 79)"
    ("ecdsa-projective-rcb", "fn_prod") => "Fn67 × Fn67"
    ("ecdsa-projective-rcb", "fn") => "Fn67 (mod 67)"
    ("ecdsa-verify-lows", "sig_dom") => "s ≠ 0, Q = [d]G"
    ("ecdsa-verify-lows", "fn2") => "(Fn, Fn)"
    ("ecdsa-verify-lows", "fn") => "Fn"
    ("ecdsa-verify-lows", "x_valid") => "fixed (Q,z,r), odd n≥3, 1≤s<n (RawSigned*)"
    ("ecdsa-verify-lows", "x_quot") => "StrictLowS rep, odd n≥3 (LowSScalarSecp256k1 / P256)"
    ("bls-bilinear-pairing", "hm_g2") => "eval: H(m) ⊗ g₂"
    ("bls-bilinear-pairing", "sig_g2") => "eval: σ ⊗ g₂ = [sk]H(m) ⊗ g₂"
    ("bls-bilinear-pairing", "hm_pk") => "eval: H(m) ⊗ pk"
    ("bls-bilinear-pairing", "gt") => "Target group (schematic GtElem)"
    ("bls-bilinear-pairing", "pop_base") => "eval: H_PoP(pk) ⊗ g₂"
    ("bls-bilinear-pairing", "pop_dom") => "eval: π_PoP ⊗ g₂"
    ("bls-bilinear-pairing", "pop_pk") => "eval: H_PoP(pk) ⊗ pk"
    ("bls-bilinear-pairing", "pop_gt") => "PoP admission check (predicate)"
    ("conway-ratify-functor", "rat_prop") => "struct GovActionState (repo)"
    ("conway-ratify-functor", "rat_pruned") => "GovQueue (schematic)"
    ("conway-ratify-functor", "rat_expired") => "RefundDelta (schematic)"
    ("conway-ratify-functor", "en_state") => "struct EnactState (repo)"
    ("conway-ratify-functor", "en_next") => "struct EnactState (repo)"
    ("conway-ratify-functor", "en_treasury") => "LovelaceDelta (schematic)"
    _ => fallback
  }
}

///|
fn comm_panel_header_suffix(
  diagram_id : String,
  panel_idx : Int,
  u_opt : UniversalClaim?,
) -> String {
  match (diagram_id, panel_idx) {
    ("ecdsa-adt-universal", 0) =>
      "  —  Product: RawSignedSecp256k1 / P256 (LowSScalar*)"
    ("ecdsa-adt-universal", 1) =>
      "  —  Coproduct: EcdsaVerifyOutcome ≅ 1 + EcdsaRejectReason"
    ("ecdsa-adt-universal", 2) =>
      "  —  Equalizer: E_aff(𝔽ₚ) (AffinePoint / Fe9Secp256k1, Fe9P256)"
    ("ecdsa-projective-rcb", 0) =>
      "  —  Projective RCB Refinement (L3: char ≠ 2,3; NoTwoTorsion)"
    ("ecdsa-projective-rcb", 1) =>
      "  —  Two-Field Set-Map Crossing (𝔽₇₉ → 𝔽₆₇)"
    ("ecdsa-verify-lows", 0) =>
      "  —  Verification Square (L1: s ≠ 0, Q = [d]G)"
    ("ecdsa-verify-lows", 1) => "  —  Low-S Section"
    ("bls-bilinear-pairing", 0) => "  —  Bilinearity Square in Mod(ℤ)"
    ("bls-bilinear-pairing", 1) => "  —  PoP(pk) Key-Admission Predicate"
    _ =>
      match u_opt {
        Some(u) => "  —  " + u.kind.label() + ": " + math_unicode(u.label)
        None => ""
      }
  }
}

///|
/// Render an open `tikz-cd`-style mathematical object directly on the canvas (`V5`, `V6`):
/// no heavy UI card border — clean centered serif mathematical expression with a
/// transparent interactive hit-box preserving `data-sf-box` / `data-sf-in` for hover,
/// selection, arrow anchor margins, and `verify-site` geometry gates.
fn emit_open_math_object(
  sb : StringBuilder,
  id : String,
  kind : String,
  x : Int,
  y : Int,
  w : Int,
  h : Int,
  title_lines : Array[String],
  sub_lines : Array[String],
  title_fs : Int,
) -> Unit {
  let esc_id = escape_xml_str(id)
  sb.write_string(
    "<g class=\"sf-interactive\" data-sf-id=\"" +
    esc_id +
    "\" data-sf-kind=\"" +
    escape_xml_str(kind) +
    "\" data-cat-id=\"" +
    esc_id +
    "\" data-cat-kind=\"" +
    escape_xml_str(kind) +
    "\" data-cat-frame=\"open-math\">",
  )
  sb.write_string(
    "<rect data-sf-box=\"" +
    esc_id +
    "\" class=\"sf-math-node\" x=\"" +
    x.to_string() +
    "\" y=\"" +
    y.to_string() +
    "\" width=\"" +
    w.to_string() +
    "\" height=\"" +
    h.to_string() +
    "\" rx=\"6\"/>",
  )
  let cx = x + w / 2
  let t_lh = title_fs + 5
  let s_lh = 16
  let t_block = title_lines.length() * t_lh
  let gap_ts = if title_lines.length() > 0 && sub_lines.length() > 0 { 3 } else { 0 }
  let s_block = sub_lines.length() * s_lh
  let total_block = t_block + gap_ts + s_block
  let start_top = y + max_int(8, (h - total_block) / 2)
  if title_lines.length() > 0 {
    emit_wrapped_text_elem(
      sb,
      "sf-math sf-text",
      cx,
      start_top + title_fs,
      t_lh,
      title_fs,
      true,
      "middle",
      id,
      title_lines,
    )
  }
  if sub_lines.length() > 0 {
    emit_wrapped_text_elem(
      sb,
      "sf-math-italic sf-muted",
      cx,
      start_top + t_block + gap_ts + 12,
      s_lh,
      12,
      false,
      "middle",
      id,
      sub_lines,
    )
  }
  sb.write_string("</g>")
}

///|
fn wire_class_for(kind : String) -> (String, String, String, String) {
  match kind {
    "Linear" => ("sf-stroke-primary", "sf-text-primary", "2.5", "")
    "Affine" => ("sf-stroke-secondary", "sf-text-secondary", "1.75", "")
    "Relevant" => ("sf-stroke-tertiary", "sf-text-tertiary", "1.25", "")
    "Cartesian" => ("sf-stroke-text", "sf-text", "1.25", "")
    "Effect" => ("sf-stroke-warning", "sf-text-warning", "1.75", "6 3 2 3")
    _ => ("sf-stroke-muted", "sf-muted", "1.25", "")
  }
}

///|
fn box_card_height(
  title_lines : Array[String],
  sub_lines : Array[String],
  title_fs : Int,
  min_h : Int,
) -> Int {
  let t_lh = title_fs + 5
  let s_lh = 17
  let gap_ts = if title_lines.length() > 0 && sub_lines.length() > 0 { 4 } else { 0 }
  let h = 24 + title_lines.length() * t_lh + gap_ts + sub_lines.length() * s_lh
  max_int(min_h, h)
}

///|
priv struct RenderedBody {
  width : Int
  height : Int
  body_svg : String
  target_anchor : (Int, Int)?
  cross_band_target : Bool
}

///|
fn render_header_into(
  sb : StringBuilder,
  title_disp : String,
  sub_disp : String,
  width : Int,
) -> Int {
  let title_fs = if width <= 420 { 13 } else { 15 }
  let title_cw = if width <= 420 { 8 } else { 9 }
  let avail = max_int(140, width - 52)
  let t_lines = wrap_text_lines(title_disp, max_int(14, avail / title_cw))
  let s_lines = wrap_text_lines(sub_disp, max_int(14, avail / 8))
  let t_lh = title_fs + 5
  let s_lh = 17
  let mut cur_y = 24
  emit_wrapped_text_elem(
    sb,
    "sf-math sf-text",
    24,
    cur_y + title_fs,
    t_lh,
    title_fs,
    true,
    "",
    "",
    t_lines,
  )
  cur_y = cur_y + t_lines.length() * t_lh + 6
  emit_wrapped_text_elem(
    sb,
    "sf-math-italic sf-muted",
    24,
    cur_y + 12,
    s_lh,
    12,
    false,
    "",
    "",
    s_lines,
  )
  cur_y + s_lines.length() * s_lh + 16
}

///|
/// Render a StringDiagram in vertical mobile layout (`0 < width_budget <= 420`).
fn render_smc_vertical(
  vs : ValidatedStringDiagram,
  svg_id : String,
  width_budget : Int,
  content_top : Int,
  target_elem_id : String?,
) -> RenderedBody {
  let d = vs.diagram()
  let layers = vs.topological_layers()
  let rail_scheds = vs.state_rail_schedules()
  let p_hatch = svg_id + "-barred-hatch"
  let m_plain = svg_id + "-arr-plain"
  let pad_x = 18
  let card_w = max_int(180, width_budget - 2 * pad_x)
  let cx = width_budget / 2
  let sb = StringBuilder()
  let mut cur_y = content_top
  let mut anchor : (Int, Int)? = None

  let cell_map : Map[String, StringCell] = Map([])
  for c in d.cells {
    cell_map.set(c.id, c)
  }

  // Ordered sequence of cells by topological layer
  let ordered_cells : Array[StringCell] = []
  for layer in layers {
    for cid in layer {
      match cell_map.get(cid) {
        Some(c) => ordered_cells.push(c)
        None => ()
      }
    }
  }

  // Boundary inputs summary card
  if d.inputs.length() > 0 {
    let parts : Array[String] = []
    for p in d.inputs {
      let sec = if p.visibility == Secret { " [Secret]" } else { "" }
      parts.push(
        display_badge_unicode(p.discipline.badge()) +
        " " +
        math_unicode(p.name) +
        sec,
      )
    }
    let t_lines = ["Boundary Inputs"]
    let s_lines = wrap_text_lines(join_strs(parts, " · "), max_int(14, (card_w - 28) / 8))
    let h = box_card_height(t_lines, s_lines, 12, 48)
    emit_box_card(
      sb,
      p_hatch,
      "boundary-in",
      "boundary-in",
      "dashed",
      "sf-stroke-secondary",
      6,
      pad_x,
      cur_y,
      card_w,
      h,
      t_lines,
      s_lines,
      12,
    )
    cur_y = cur_y + h + 14
  }

  // Map each cell to its vertical stack index & classify stage-skipping wires into
  // paired continuation chips (`R2-09`: NEVER emit unconditional adjacency arrows!).
  let cell_pos_idx : Map[String, Int] = Map([])
  for i = 0; i < ordered_cells.length(); i = i + 1 {
    cell_pos_idx.set(ordered_cells[i].id, i)
  }
  let skip_out : Map[String, Array[(String, StringWire)]] = Map([])
  let skip_in : Map[String, Array[(String, StringWire)]] = Map([])
  for c in ordered_cells {
    skip_out.set(c.id, [])
    skip_in.set(c.id, [])
  }
  let mut vchip_seq = 1
  for w in d.wires {
    match (w.source, w.sink) {
      (CellOut(u, _), CellIn(v, _)) =>
        match (cell_pos_idx.get(u), cell_pos_idx.get(v)) {
          (Some(ui), Some(vi)) =>
            if vi != ui + 1 {
              let tag = "w" + vchip_seq.to_string()
              vchip_seq = vchip_seq + 1
              match skip_out.get(u) {
                Some(xs) => xs.push((tag, w))
                None => ()
              }
              match skip_in.get(v) {
                Some(xs) => xs.push((tag, w))
                None => ()
              }
            }
          _ => ()
        }
      _ => ()
    }
  }

  // Stage cards stacked vertically — connectors emitted ONLY for actual semantic wires (`R2-09`)
  for i = 0; i < ordered_cells.length(); i = i + 1 {
    let c = ordered_cells[i]

    // Paired continuation entry chips for stage-skipping wires arriving at `c` (wrapped, zero ellipsis!)
    for entry in skip_in.get(c.id).unwrap_or([]) {
      let (tag, w) = entry
      let (w_stroke, w_tcls, _, _) = wire_class_for(w.discipline.label())
      let cid = "cont-in-" + w.id
      let full_txt = "▸ " +
        tag +
        " " +
        display_badge_unicode(w.discipline.badge()) +
        " " +
        short_wire_display_label(w.label)
      let lines = wrap_text_lines(full_txt, max_int(10, (card_w - 28) / 8))
      let ch = max_int(28, lines.length() * 16 + 12)
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(cid) +
        "\" data-sf-kind=\"continuation-chip\" data-cat-id=\"" +
        escape_xml_str(w.id) +
        "\" data-cat-kind=\"continuation-in\"><rect data-sf-box=\"" +
        escape_xml_str(cid) +
        "\" class=\"sf-box " +
        w_stroke +
        "\" x=\"" +
        pad_x.to_string() +
        "\" y=\"" +
        cur_y.to_string() +
        "\" width=\"" +
        card_w.to_string() +
        "\" height=\"" +
        ch.to_string() +
        "\" rx=\"12\" stroke-width=\"1.5\" stroke-dasharray=\"4 2\"/>",
      )
      emit_wrapped_text_elem(
        sb,
        "sf-mono " + w_tcls,
        pad_x + 12,
        cur_y + 18,
        16,
        12,
        true,
        "",
        cid,
        lines,
      )
      sb.write_string("</g>")
      cur_y = cur_y + ch + 6
    }

    let fstyle = match c.kind {
      SubDiagram(_) => "double"
      _ => "single"
    }
    let s_cls = match c.kind {
      CopySpider => "sf-stroke-secondary"
      DiscardSpider => "sf-stroke-warning"
      SubDiagram(_) => "sf-stroke-primary"
      _ => "sf-stroke-border"
    }
    let t_lines = wrap_text_lines(math_unicode(c.label), max_int(12, (card_w - 28) / 8))
    let s_lines = wrap_text_lines(math_unicode(smc_box_sublabel(c)), max_int(12, (card_w - 28) / 8))
    let h = box_card_height(t_lines, s_lines, 12, 56)
    emit_box_card(
      sb,
      p_hatch,
      c.id,
      c.kind.label(),
      fstyle,
      s_cls,
      4,
      pad_x,
      cur_y,
      card_w,
      h,
      t_lines,
      s_lines,
      12,
    )
    // If any input/output port on this cell is Secret, draw compact lock at top-right inside card
    let mut has_secret = false
    for p in c.inputs {
      if p.visibility == Secret {
        has_secret = true
      }
    }
    if has_secret {
      render_lock_glyph_cls(sb, pad_x + card_w - 14, cur_y + 16)
    }
    if target_elem_id == Some(c.id) {
      anchor = Some((cx, cur_y + h))
    }
    cur_y = cur_y + h

    // Paired continuation exit chips for stage-skipping wires leaving `c` (wrapped, zero ellipsis!)
    for ex in skip_out.get(c.id).unwrap_or([]) {
      let (tag, w) = ex
      let (w_stroke, w_tcls, _, _) = wire_class_for(w.discipline.label())
      let cid = "cont-out-" + w.id
      let full_txt = tag +
        " ▸ " +
        display_badge_unicode(w.discipline.badge()) +
        " " +
        short_wire_display_label(w.label)
      let lines = wrap_text_lines(full_txt, max_int(10, (card_w - 28) / 8))
      let ch = max_int(28, lines.length() * 16 + 12)
      cur_y = cur_y + 6
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(cid) +
        "\" data-sf-kind=\"continuation-chip\" data-cat-id=\"" +
        escape_xml_str(w.id) +
        "\" data-cat-kind=\"continuation-out\"><rect data-sf-box=\"" +
        escape_xml_str(cid) +
        "\" class=\"sf-box " +
        w_stroke +
        "\" x=\"" +
        pad_x.to_string() +
        "\" y=\"" +
        cur_y.to_string() +
        "\" width=\"" +
        card_w.to_string() +
        "\" height=\"" +
        ch.to_string() +
        "\" rx=\"12\" stroke-width=\"1.5\" stroke-dasharray=\"4 2\"/>",
      )
      emit_wrapped_text_elem(
        sb,
        "sf-mono " + w_tcls,
        pad_x + 12,
        cur_y + 18,
        16,
        12,
        true,
        "",
        cid,
        lines,
      )
      sb.write_string("</g>")
      cur_y = cur_y + ch
    }

    if i + 1 < ordered_cells.length() {
      let next_c = ordered_cells[i + 1]
      // Collect ONLY actual semantic wires directly connecting `c` -> `next_c` (`R2-09`)
      let w_labels : Array[String] = []
      let mut primary_disc = "Cartesian"
      for w in d.wires {
        let from_c = match w.source {
          CellOut(cid, _) => cid == c.id
          _ => false
        }
        let to_next = match w.sink {
          CellIn(cid, _) => cid == next_c.id
          _ => false
        }
        if from_c && to_next {
          let sec = if w.visibility == Secret { "🔒 " } else { "" }
          w_labels.push(
            display_badge_unicode(w.discipline.badge()) +
            " " +
            sec +
            short_wire_display_label(w.label),
          )
          if w.discipline == Linear {
            primary_disc = "Linear"
          }
          if target_elem_id == Some(w.id) {
            anchor = Some((cx, cur_y + 24))
          }
        }
      }
      if w_labels.length() > 0 {
        let (w_stroke, w_tcls, sw, _) = wire_class_for(primary_disc)
        let joined_lbl = join_strs(w_labels, ", ")
        let pill_max_w = max_int(100, card_w - 12)
        let pill_lines = wrap_text_lines(joined_lbl, max_int(8, (pill_max_w - 16) / 8))
        let pill_h = max_int(20, max_int(1, pill_lines.length()) * 15 + 6)
        let conn_h = max_int(46, pill_h + 22)
        sb.write_string(
          "<line class=\"" +
          w_stroke +
          "\" x1=\"" +
          cx.to_string() +
          "\" y1=\"" +
          cur_y.to_string() +
          "\" x2=\"" +
          cx.to_string() +
          "\" y2=\"" +
          (cur_y + conn_h - 4).to_string() +
          "\" stroke-width=\"" +
          sw +
          "\" marker-end=\"url(#" +
          m_plain +
          ")\"/>",
        )
        let _ = emit_label_pill_cls(
          sb,
          cx,
          cur_y + conn_h / 2 - 2,
          joined_lbl,
          w_tcls,
          "sf-mono",
          false,
          pill_max_w,
        )
        cur_y = cur_y + conn_h
      } else {
        // Independent stages: zero false inter-cell arrow!
        cur_y = cur_y + 14
      }
    } else {
      cur_y = cur_y + 14
    }
  }

  // Boundary outputs summary card
  if d.outputs.length() > 0 {
    let parts : Array[String] = []
    for p in d.outputs {
      let sec = if p.visibility == Secret { " [Secret]" } else { "" }
      parts.push(
        display_badge_unicode(p.discipline.badge()) +
        " " +
        math_unicode(p.name) +
        sec,
      )
    }
    let t_lines = ["Boundary Outputs"]
    let s_lines = wrap_text_lines(join_strs(parts, " · "), max_int(14, (card_w - 28) / 8))
    let h = box_card_height(t_lines, s_lines, 12, 48)
    emit_box_card(
      sb,
      p_hatch,
      "boundary-out",
      "boundary-out",
      "dashed",
      "sf-stroke-primary",
      6,
      pad_x,
      cur_y,
      card_w,
      h,
      t_lines,
      s_lines,
      12,
    )
    cur_y = cur_y + h + 14
  }

  // State-Rail summary cards
  for rs in rail_scheds {
    let rid = "rail:" + rs.rail_name
    let t_lines = wrap_text_lines("RAIL: " + rs.rail_name, max_int(12, (card_w - 28) / 8))
    let s_lines = wrap_text_lines(join_strs(rs.ordered_cell_ids, " → "), max_int(12, (card_w - 28) / 8))
    let h = box_card_height(t_lines, s_lines, 12, 48)
    emit_box_card(
      sb,
      p_hatch,
      rid,
      "state-rail",
      "dashed",
      "sf-stroke-warning",
      4,
      pad_x,
      cur_y,
      card_w,
      h,
      t_lines,
      s_lines,
      12,
    )
    cur_y = cur_y + h + 10
  }

  {
    width: width_budget,
    height: cur_y + 16,
    body_svg: sb.to_string(),
    target_anchor: anchor,
    cross_band_target: ordered_cells.length() > 1,
  }
}

///|
/// Render a StringDiagram in unconstrained desktop (`width_budget == 0`) or
/// width-budgeted horizontal band-wrapping mode (`width_budget > 420`) with
/// paired continuation chips (`wN ▸` / `▸ wN`) and repeated state rails.
fn render_smc_banded(
  vs : ValidatedStringDiagram,
  svg_id : String,
  width_budget : Int,
  content_top : Int,
  target_elem_id : String?,
  target_err_code : String?,
) -> RenderedBody {
  let d = vs.diagram()
  let layers = vs.topological_layers()
  let rail_scheds = vs.state_rail_schedules()
  let p_hatch = svg_id + "-barred-hatch"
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

  let sb = StringBuilder()
  let mut anchor : (Int, Int)? = None

  // Degenerate zero-cell wire-only diagram
  if num_layers == 0 {
    let w = if width_budget > 0 { width_budget } else { 520 }
    let mut cy = content_top + 28
    for wi = 0; wi < d.wires.length(); wi = wi + 1 {
      let wr = d.wires[wi]
      let (s_cls, t_cls, sw, dash) = wire_class_for(wr.discipline.label())
      let da = if dash != "" { " stroke-dasharray=\"" + dash + "\"" } else { "" }
      let x1 = 36
      let x2 = w - 36
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(wr.id) +
        "\" data-sf-kind=\"wire\" data-cat-id=\"" +
        escape_xml_str(wr.id) +
        "\" data-cat-kind=\"wire\" data-cat-discipline=\"" +
        wr.discipline.label() +
        "\">",
      )
      sb.write_string(
        "<line class=\"" +
        s_cls +
        "\" x1=\"" +
        x1.to_string() +
        "\" y1=\"" +
        cy.to_string() +
        "\" x2=\"" +
        x2.to_string() +
        "\" y2=\"" +
        cy.to_string() +
        "\" stroke-width=\"" +
        sw +
        "\"" +
        da +
        "/>",
      )
      let _ = emit_label_pill_cls(
        sb,
        w / 2,
        cy,
        display_badge_unicode(wr.discipline.badge()) +
        " " +
        math_unicode(wr.label),
        t_cls,
        "sf-mono",
        false,
        w - 110,
      )
      if wr.visibility == Secret {
        render_lock_glyph_cls(sb, x1 + 14, cy - 12)
      }
      sb.write_string("</g>")
      cy = cy + 44
    }
    return {
      width: w,
      height: max_int(content_top + 80, cy + 16),
      body_svg: sb.to_string(),
      target_anchor: anchor,
      cross_band_target: false,
    }
  }

  // Step 1: Compute per-layer column width and wrapped text per cell
  let box_cap_w = if width_budget == 0 {
    420
  } else if width_budget >= 960 {
    224
  } else {
    196
  }
  let gap_w = if width_budget == 0 {
    let mut max_wlbl = 8
    for w in d.wires {
      let n = display_char_len(short_wire_display_label(w.label))
      if n > max_wlbl {
        max_wlbl = n
      }
    }
    max_int(176, max_wlbl * 8 + 72)
  } else if width_budget >= 960 {
    144
  } else {
    112
  }

  let col_w : Array[Int] = []
  let port_pitch = 42

  for li = 0; li < num_layers; li = li + 1 {
    let mut lw = 112
    for cid in layers[li] {
      match cell_map.get(cid) {
        Some(c) => {
          let is_spider = match c.kind {
            CopySpider | DiscardSpider => true
            _ => false
          }
          if is_spider {
            let lbl_w = display_char_len(math_unicode(c.label)) * 8 + 28
            lw = max_int(lw, max_int(76, lbl_w))
          } else {
            let title_u = math_unicode(c.label)
            let sub_u = math_unicode(smc_box_sublabel(c))
            let nat_bw = max_int(
              184,
              max_int(display_char_len(title_u) * 9 + 32, display_char_len(sub_u) * 8 + 32),
            )
            let bw = if width_budget > 0 { min_int(nat_bw, box_cap_w) } else { nat_bw }
            lw = max_int(lw, bw)
          }
        }
        None => ()
      }
    }
    col_w.push(lw)
  }

  // Step 2: Partition layers into horizontal bands fitting `width_budget`
  let bands : Array[Array[Int]] = []
  let chip_w = if width_budget == 0 || width_budget >= 960 {
    180
  } else if width_budget >= 640 {
    132
  } else {
    114
  }
  let chip_gap = 28
  let b_stub_w = if width_budget == 0 || width_budget >= 960 { 164 } else { 136 }

  if width_budget == 0 {
    let single : Array[Int] = []
    for li = 0; li < num_layers; li = li + 1 {
      single.push(li)
    }
    bands.push(single)
  } else {
    // Check if everything fits in 1 band cleanly without continuation chips
    let b_in_res = if d.inputs.length() > 0 { b_stub_w } else { 48 }
    let b_out_res = if d.outputs.length() > 0 { b_stub_w } else { 48 }
    let mut sum_all = b_in_res + b_out_res
    for li = 0; li < num_layers; li = li + 1 {
      sum_all = sum_all + col_w[li]
      if li + 1 < num_layers {
        sum_all = sum_all + gap_w
      }
    }
    if sum_all <= width_budget {
      let single : Array[Int] = []
      for li = 0; li < num_layers; li = li + 1 {
        single.push(li)
      }
      bands.push(single)
    } else {
      // Multi-band packing reserving boundary & continuation chip gutters cleanly
      let mut cur_band : Array[Int] = []
      let mut cur_w = 0
      for li = 0; li < num_layers; li = li + 1 {
        let is_first_band = bands.length() == 0
        let left_res = if is_first_band {
          if d.inputs.length() > 0 { b_stub_w } else { 48 }
        } else {
          24 + chip_w + chip_gap
        }
        let right_res = 24 + chip_w + chip_gap
        let avail_for_cols = max_int(180, width_budget - left_res - right_res)
        let add_w = if cur_band.length() == 0 { col_w[li] } else { gap_w + col_w[li] }
        if cur_band.length() > 0 && cur_w + add_w > avail_for_cols {
          bands.push(cur_band)
          cur_band = [li]
          cur_w = col_w[li]
        } else {
          cur_band.push(li)
          cur_w = cur_w + add_w
        }
      }
      if cur_band.length() > 0 {
        bands.push(cur_band)
      }
    }
  }

  let num_bands = bands.length()
  let layer_band : Map[Int, Int] = Map([])
  for bi = 0; bi < num_bands; bi = bi + 1 {
    for li in bands[bi] {
      layer_band.set(li, bi)
    }
  }

  // Step 3: Classify wires into intra-band vs cross-band continuation chips
  let wire_band_src : Map[String, Int] = Map([])
  let wire_band_dst : Map[String, Int] = Map([])
  let wire_chip_tag : Map[String, String] = Map([])
  let band_out_wires : Array[Array[StringWire]] = []
  let band_in_wires : Array[Array[StringWire]] = []
  for _bi = 0; _bi < num_bands; _bi = _bi + 1 {
    band_out_wires.push([])
    band_in_wires.push([])
  }

  let mut chip_counter = 1
  for w in d.wires {
    let sb_idx = match w.source {
      BoundaryIn(_) => 0
      CellOut(cid, _) =>
        match cell_layer.get(cid) {
          Some(li) => layer_band.get(li).unwrap_or(0)
          None => 0
        }
      _ => 0
    }
    let db_idx = match w.sink {
      BoundaryOut(_) => num_bands - 1
      CellIn(cid, _) =>
        match cell_layer.get(cid) {
          Some(li) => layer_band.get(li).unwrap_or(num_bands - 1)
          None => num_bands - 1
        }
      _ => num_bands - 1
    }
    wire_band_src.set(w.id, sb_idx)
    wire_band_dst.set(w.id, db_idx)
    if sb_idx != db_idx {
      let tag = "w" + chip_counter.to_string()
      chip_counter = chip_counter + 1
      wire_chip_tag.set(w.id, tag)
      band_out_wires[sb_idx].push(w)
      band_in_wires[db_idx].push(w)
    }
  }

  // Compute final canvas width
  let mut max_band_w = 560
  if width_budget > 0 {
    max_band_w = width_budget
  } else {
    let b_in_w = if d.inputs.length() > 0 { b_stub_w } else { 56 }
    let b_out_w = if d.outputs.length() > 0 { b_stub_w } else { 56 }
    let mut sum_w = b_in_w + b_out_w
    for li = 0; li < num_layers; li = li + 1 {
      sum_w = sum_w + col_w[li]
      if li + 1 < num_layers {
        sum_w = sum_w + gap_w
      }
    }
    max_band_w = max_int(560, sum_w)
  }

  // Step 4: Render each band vertically stacked
  let mut cur_y = content_top
  for bi = 0; bi < num_bands; bi = bi + 1 {
    let blayers = bands[bi]
    let in_ws = band_in_wires[bi].copy()
    let out_ws = band_out_wires[bi].copy()
    // Sort entry chips by destination (layer, port_idx, wire_id) and exit chips by source (layer, port_idx, wire_id)
    // so leads into multi-input cells (e.g. H_FS(R, m), respond(r+cx)) NEVER cross ambiguously!
    let wire_dst_key = fn(w : StringWire) -> (Int, Int, String) {
      match w.sink {
        CellIn(cid, pi) => (cell_layer.get(cid).unwrap_or(999), pi, w.id)
        BoundaryOut(pi) => (9999, pi, w.id)
        _ => (9999, 0, w.id)
      }
    }
    let wire_src_key = fn(w : StringWire) -> (Int, Int, String) {
      match w.source {
        CellOut(cid, pi) => (cell_layer.get(cid).unwrap_or(999), pi, w.id)
        BoundaryIn(pi) => (-1, pi, w.id)
        _ => (9999, 0, w.id)
      }
    }
    for i = 0; i < in_ws.length(); i = i + 1 {
      for j = i + 1; j < in_ws.length(); j = j + 1 {
        let ka = wire_dst_key(in_ws[i])
        let kb = wire_dst_key(in_ws[j])
        if kb.0 < ka.0 || (kb.0 == ka.0 && kb.1 < ka.1) || (kb.0 == ka.0 && kb.1 == ka.1 && kb.2 < ka.2) {
          let tmp = in_ws[i]
          in_ws[i] = in_ws[j]
          in_ws[j] = tmp
        }
      }
    }
    for i = 0; i < out_ws.length(); i = i + 1 {
      for j = i + 1; j < out_ws.length(); j = j + 1 {
        let ka = wire_src_key(out_ws[i])
        let kb = wire_src_key(out_ws[j])
        if kb.0 < ka.0 || (kb.0 == ka.0 && kb.1 < ka.1) || (kb.0 == ka.0 && kb.1 == ka.1 && kb.2 < ka.2) {
          let tmp = out_ws[i]
          out_ws[i] = out_ws[j]
          out_ws[j] = tmp
        }
      }
    }
    let has_in_chips = in_ws.length() > 0
    let has_out_chips = out_ws.length() > 0

    // Identify whether any cell in this band is the active counterfactual target (V1)
    let mut band_has_cf_target = false
    if num_bands > 1 {
      match (target_elem_id, target_err_code) {
        (Some(tid), Some(_)) =>
          for li in blayers {
            for cid in layers[li] {
              if cid == tid {
                band_has_cf_target = true
              }
            }
          }
        _ => ()
      }
    }

    // Count Band-0 BoundaryIn wires that pass across Band 0 along the top bypass corridor
    // (either cross-band to a later band, OR idx == 0 skipping Column 0 to enter a later column's port 0!)
    let top_pass_in_indices : Array[Int] = []
    if bi == 0 {
      for w in d.wires {
        let sb_idx = wire_band_src.get(w.id).unwrap_or(0)
        let db_idx = wire_band_dst.get(w.id).unwrap_or(0)
        if sb_idx == 0 {
          match w.source {
            BoundaryIn(idx) =>
              if db_idx != 0 {
                top_pass_in_indices.push(idx)
              } else if idx == 0 {
                match w.sink {
                  CellIn(tcid, 0) =>
                    if blayers.length() > 0 && cell_layer.get(tcid).unwrap_or(0) != blayers[0] {
                      top_pass_in_indices.push(idx)
                    }
                  _ => ()
                }
              }
            _ => ()
          }
        }
      }
    }

    if num_bands > 1 {
      if bi > 0 {
        sb.write_string(
          "<line class=\"sf-stroke-border\" x1=\"20\" y1=\"" +
          (cur_y - 6).to_string() +
          "\" x2=\"" +
          (max_band_w - 20).to_string() +
          "\" y2=\"" +
          (cur_y - 6).to_string() +
          "\" stroke-width=\"1\" stroke-dasharray=\"4 4\"/>",
        )
      }
      sb.write_string(
        "<text class=\"sf-mono sf-muted\" x=\"24\" y=\"" +
        (cur_y + 12).to_string() +
        "\" font-size=\"12\" font-weight=\"600\">BAND " +
        (bi + 1).to_string() +
        " / " +
        num_bands.to_string() +
        "</text>",
      )
      cur_y = cur_y + 24
    }

    let band_top = cur_y
    let left_x = if has_in_chips {
      24 + chip_w + chip_gap
    } else if bi == 0 && d.inputs.length() > 0 {
      b_stub_w
    } else {
      44
    }
    let right_limit = if has_out_chips {
      max_band_w - 24 - chip_w - chip_gap
    } else if bi == num_bands - 1 && d.outputs.length() > 0 {
      max_band_w - b_stub_w
    } else {
      max_band_w - 44
    }

    // Distribute columns cleanly inside [left_x .. right_limit]
    let mut sum_cw = 0
    for li in blayers {
      sum_cw = sum_cw + col_w[li]
    }
    let avail_span = max_int(sum_cw, right_limit - left_x)
    let eff_gap = if blayers.length() <= 1 {
      0
    } else if width_budget == 0 {
      gap_w
    } else {
      max_int(76, (avail_span - sum_cw) / (blayers.length() - 1))
    }

    // If a single wide band slightly exceeds right_limit, scale box width safely to fit!
    let eff_col_w : Map[Int, Int] = Map([])
    let total_needed = sum_cw + eff_gap * max_int(0, blayers.length() - 1)
    if width_budget > 0 && total_needed > right_limit - left_x {
      let avail_for_boxes = max_int(
        120,
        right_limit - left_x - eff_gap * max_int(0, blayers.length() - 1),
      )
      let per_box = max_int(110, avail_for_boxes / max_int(1, blayers.length()))
      for li in blayers {
        eff_col_w.set(li, min_int(col_w[li], per_box))
      }
    } else {
      for li in blayers {
        eff_col_w.set(li, col_w[li])
      }
    }

    // Center columns if there is extra slack in a 1-column band
    let mut cx_col = if blayers.length() == 1 && width_budget > 0 {
      left_x + max_int(0, (right_limit - left_x - eff_col_w.get(blayers[0]).unwrap_or(180)) / 2)
    } else {
      left_x
    }

    let occupied : Array[(Int, Int, Int, Int)] = []

    // Pre-place wrapped multi-line continuation entry & exit chips (ZERO ellipsis truncation!)
    let in_chip_anchor : Map[String, (Int, Int)] = Map([])
    let in_chip_geom : Array[(Int, Int, Array[String])] = []
    let mut in_chip_y = band_top + 12
    for ci = 0; ci < in_ws.length(); ci = ci + 1 {
      let w = in_ws[ci]
      let tag = wire_chip_tag.get(w.id).unwrap_or("w")
      let full_txt = "▸ " +
        tag +
        " " +
        display_badge_unicode(w.discipline.badge()) +
        " " +
        short_wire_display_label(w.label)
      let max_c = max_int(8, (chip_w - (if w.visibility == Secret { 30 } else { 16 })) / 8)
      let lines = wrap_text_lines(full_txt, max_c)
      let ch = max_int(32, lines.length() * 16 + 14)
      let x_c = 20
      in_chip_geom.push((in_chip_y, ch, lines))
      in_chip_anchor.set(w.id, (x_c + chip_w, in_chip_y + ch / 2))
      occupied.push((x_c, in_chip_y, chip_w, ch))
      in_chip_y = in_chip_y + ch + 8
    }

    let out_chip_anchor : Map[String, (Int, Int)] = Map([])
    let out_chip_geom : Array[(Int, Int, Array[String])] = []
    let mut out_chip_y = band_top + 12
    for ci = 0; ci < out_ws.length(); ci = ci + 1 {
      let w = out_ws[ci]
      let tag = wire_chip_tag.get(w.id).unwrap_or("w")
      let full_txt = tag +
        " ▸ " +
        display_badge_unicode(w.discipline.badge()) +
        " " +
        short_wire_display_label(w.label)
      let max_c = max_int(8, (chip_w - (if w.visibility == Secret { 30 } else { 16 })) / 8)
      let lines = wrap_text_lines(full_txt, max_c)
      let ch = max_int(32, lines.length() * 16 + 14)
      let x_c = max_band_w - 20 - chip_w
      out_chip_geom.push((out_chip_y, ch, lines))
      out_chip_anchor.set(w.id, (x_c, out_chip_y + ch / 2))
      occupied.push((x_c, out_chip_y, chip_w, ch))
      out_chip_y = out_chip_y + ch + 8
    }

    // Top offset for cell cards: reserve clean top corridor for pass-through BoundaryIn wires (V3)
    // and inline counterfactual badge if target cell sits in this band (V1)
    let top_bypass_pad = if top_pass_in_indices.length() > 0 {
      top_pass_in_indices.length() * 34 + 12
    } else {
      0
    }
    let cf_top_pad = if band_has_cf_target { 28 } else { 0 }
    let cells_start_y = band_top + 12 + top_bypass_pad + cf_top_pad

    let box_rect : Map[String, (Int, Int, Int, Int)] = Map([])
    let cell_in_pos : Map[String, Array[(Int, Int)]] = Map([])
    let cell_out_pos : Map[String, Array[(Int, Int)]] = Map([])
    let cell_band_col : Map[String, Int] = Map([])
    let mut max_col_bot = cells_start_y + 84

    for k = 0; k < blayers.length(); k = k + 1 {
      let li = blayers[k]
      let cw = eff_col_w.get(li).unwrap_or(180)
      let mut cy_cell = cells_start_y
      for cid in layers[li] {
        cell_band_col.set(cid, k)
        match cell_map.get(cid) {
          Some(c) => {
            let is_spider = match c.kind {
              CopySpider | DiscardSpider => true
              _ => false
            }
            if is_spider {
              // V3: Align spider dot directly to the actual Y of its incoming port-0 wire!
              let mut desired_sy = cy_cell + 26
              for w in d.wires {
                if w.sink == CellIn(c.id, 0) {
                  let sb_w = wire_band_src.get(w.id).unwrap_or(0)
                  if sb_w == bi {
                    match w.source {
                      CellOut(scid, sidx) =>
                        match cell_out_pos.get(scid) {
                          Some(arr) =>
                            if sidx < arr.length() {
                              desired_sy = arr[sidx].1
                            }
                          None => ()
                        }
                      BoundaryIn(idx) => desired_sy = cells_start_y + 24 + idx * port_pitch
                      _ => ()
                    }
                  } else {
                    match in_chip_anchor.get(w.id) {
                      Some((_, ay)) => desired_sy = ay
                      None => ()
                    }
                  }
                  break
                }
              }
              let bh = 52
              let sy = max_int(cy_cell + bh / 2, desired_sy)
              let by = sy - bh / 2
              let sx = cx_col + cw / 2
              box_rect.set(cid, (cx_col, by, cw, bh))
              // Reserve spider dot + its label area above (sx, sy - 16) in occupied
              occupied.push((sx - 30, sy - 32, 60, 44))
              let ins : Array[(Int, Int)] = []
              for _pi = 0; _pi < c.inputs.length(); _pi = _pi + 1 {
                ins.push((sx, sy))
              }
              cell_in_pos.set(cid, ins)
              let outs : Array[(Int, Int)] = []
              for _po = 0; _po < c.outputs.length(); _po = _po + 1 {
                outs.push((sx, sy))
              }
              cell_out_pos.set(cid, outs)
              cy_cell = by + bh + 24
              if cy_cell > max_col_bot {
                max_col_bot = cy_cell
              }
            } else {
              let tl = wrap_text_lines(math_unicode(c.label), max_int(10, (cw - 24) / 9))
              let sl = wrap_text_lines(math_unicode(smc_box_sublabel(c)), max_int(10, (cw - 24) / 8))
              let max_p = max_int(c.inputs.length(), c.outputs.length())
              let bh = box_card_height(tl, sl, 13, max_int(86, max_p * port_pitch + 36))
              box_rect.set(cid, (cx_col, cy_cell, cw, bh))
              occupied.push((cx_col, cy_cell, cw, bh))

              let ins : Array[(Int, Int)] = []
              let n_in = c.inputs.length()
              for pi = 0; pi < n_in; pi = pi + 1 {
                let py = cy_cell + (pi + 1) * bh / (n_in + 1)
                ins.push((cx_col, py))
              }
              cell_in_pos.set(cid, ins)

              let outs : Array[(Int, Int)] = []
              let n_out = c.outputs.length()
              for po = 0; po < n_out; po = po + 1 {
                let py = cy_cell + (po + 1) * bh / (n_out + 1)
                outs.push((cx_col + cw, py))
              }
              cell_out_pos.set(cid, outs)

              cy_cell = cy_cell + bh + 28
              if cy_cell > max_col_bot {
                max_col_bot = cy_cell
              }
            }
          }
          None => ()
        }
      }
      cx_col = cx_col + cw + eff_gap
    }

    // Compute clean BoundaryIn port Y positions for Band 0 (V3: top bypass for exit-chip wires,
    // aligned with Column-0 port when targeting Column 0, bottom corridor when skipping Column 0!)
    let bin_pos_y : Map[Int, Int] = Map([])
    let mut extra_bot_y = max_col_bot
    if bi == 0 && d.inputs.length() > 0 {
      let mut top_slot = 0
      let mut bot_slot = 0
      let used_ys : Array[Int] = []
      for idx = 0; idx < d.inputs.length(); idx = idx + 1 {
        let mut chosen_y = cells_start_y + 24 + idx * port_pitch
        for w in d.wires {
          if w.source == BoundaryIn(idx) {
            let db_w = wire_band_dst.get(w.id).unwrap_or(0)
            if db_w != 0 {
              // Cross-band BoundaryIn wire (e.g. x): route cleanly in top bypass corridor!
              chosen_y = band_top + 22 + top_slot * 34
              top_slot = top_slot + 1
            } else {
              match w.sink {
                CellIn(tcid, tpi) => {
                  let col_k = cell_band_col.get(tcid).unwrap_or(0)
                  if col_k == 0 {
                    match cell_in_pos.get(tcid) {
                      Some(arr) => if tpi < arr.length() { chosen_y = arr[tpi].1 }
                      None => ()
                    }
                  } else if idx == 0 && tpi == 0 {
                    // Top boundary input skipping Column 0 into a later port 0 (e.g. x -> respond_z[0]): top bypass corridor!
                    chosen_y = band_top + 22 + top_slot * 34
                    top_slot = top_slot + 1
                  } else {
                    // Lower boundary input skipping Column 0 (e.g. m -> H_FS[1]): route along bottom corridor!
                    chosen_y = max_col_bot + 10 + bot_slot * 32
                    bot_slot = bot_slot + 1
                    if chosen_y + 22 > extra_bot_y {
                      extra_bot_y = chosen_y + 22
                    }
                  }
                }
                _ => ()
              }
            }
            break
          }
        }
        // Avoid vertical collision between adjacent boundary input labels
        let mut sep_ok = false
        while !sep_ok {
          sep_ok = true
          for uy in used_ys {
            if abs_int(chosen_y - uy) < 30 {
              chosen_y = uy + 32
              sep_ok = false
            }
          }
        }
        used_ys.push(chosen_y)
        bin_pos_y.set(idx, chosen_y)
        if chosen_y + 20 > extra_bot_y {
          extra_bot_y = chosen_y + 20
        }
      }
    }

    // Align BoundaryOut ports on the last band to their feeding cell output port Y
    let bout_pos_y : Map[Int, Int] = Map([])
    if bi == num_bands - 1 && d.outputs.length() > 0 {
      let used_out_ys : Array[Int] = []
      for idx = 0; idx < d.outputs.length(); idx = idx + 1 {
        let mut chosen_y = cells_start_y + 24 + idx * port_pitch
        for w in d.wires {
          if w.sink == BoundaryOut(idx) {
            let sb_w = wire_band_src.get(w.id).unwrap_or(0)
            if sb_w == bi {
              match w.source {
                CellOut(scid, spi) =>
                  match cell_out_pos.get(scid) {
                    Some(arr) => if spi < arr.length() { chosen_y = arr[spi].1 }
                    None => ()
                  }
                _ => ()
              }
            } else {
              match in_chip_anchor.get(w.id) {
                Some((_, ay)) => chosen_y = ay
                None => ()
              }
            }
            break
          }
        }
        let mut sep_ok = false
        while !sep_ok {
          sep_ok = true
          for uy in used_out_ys {
            if abs_int(chosen_y - uy) < 30 {
              chosen_y = uy + 32
              sep_ok = false
            }
          }
        }
        used_out_ys.push(chosen_y)
        bout_pos_y.set(idx, chosen_y)
        if chosen_y + 20 > extra_bot_y {
          extra_bot_y = chosen_y + 20
        }
      }
    }

    // Reserve height for wrapped continuation chips if taller than column height
    let mut band_cells_bot = max_int(extra_bot_y, max_int(in_chip_y + 8, out_chip_y + 8))

    // Active state rails for this band (drawn BEFORE wires/boxes so vertical taps sit cleanly behind boxes!)
    let band_cell_ids : Map[String, Bool] = Map([])
    for li in blayers {
      for cid in layers[li] {
        band_cell_ids.set(cid, true)
      }
    }
    let active_rails : Array[StateRailSchedule] = []
    for rs in rail_scheds {
      let mut touches = false
      for cid in rs.ordered_cell_ids {
        if band_cell_ids.contains(cid) {
          touches = true
          break
        }
      }
      if touches {
        active_rails.push(rs)
      }
    }

    let mut rail_y = band_cells_bot + 26
    for rs in active_rails {
      let rid = "rail:" + rs.rail_name
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(rid) +
        "\" data-sf-kind=\"state-rail\" data-cat-id=\"" +
        escape_xml_str(rid) +
        "\" data-cat-kind=\"state-rail\">",
      )
      for cid in rs.ordered_cell_ids {
        match box_rect.get(cid) {
          Some((bx, by, bw, bh)) => {
            let tx = bx + bw / 2
            let ty = by + bh
            sb.write_string(
              "<line class=\"sf-stroke-warning\" x1=\"" +
              tx.to_string() +
              "\" y1=\"" +
              ty.to_string() +
              "\" x2=\"" +
              tx.to_string() +
              "\" y2=\"" +
              rail_y.to_string() +
              "\" stroke-width=\"1.25\" stroke-dasharray=\"4 3\" data-cat-tap=\"" +
              escape_xml_str(cid) +
              "\"/>",
            )
            sb.write_string(
              "<circle class=\"sf-fill-warning\" cx=\"" +
              tx.to_string() +
              "\" cy=\"" +
              rail_y.to_string() +
              "\" r=\"4\"/>",
            )
          }
          None => ()
        }
      }
      sb.write_string(
        "<line class=\"sf-stroke-warning\" x1=\"24\" y1=\"" +
        rail_y.to_string() +
        "\" x2=\"" +
        (max_band_w - 24).to_string() +
        "\" y2=\"" +
        rail_y.to_string() +
        "\" stroke-width=\"1.75\" stroke-dasharray=\"6 3 2 3\"/>",
      )
      let rail_txt = "RAIL: " + rs.rail_name
      let rail_pw = min_int(max_band_w - 56, display_char_len(rail_txt) * 8 + 14)
      sb.write_string(
        "<rect class=\"sf-fill-surface sf-stroke-none\" x=\"22\" y=\"" +
        (rail_y - 20).to_string() +
        "\" width=\"" +
        rail_pw.to_string() +
        "\" height=\"18\" rx=\"3\"/>",
      )
      sb.write_string(
        "<text class=\"sf-mono sf-text-warning\" x=\"26\" y=\"" +
        (rail_y - 7).to_string() +
        "\" font-size=\"12\" font-weight=\"700\">" +
        escape_xml_str(rail_txt) +
        "</text>",
      )
      sb.write_string("</g>")
      rail_y = rail_y + 36
    }

    // Draw wires touching band `bi` (intra-band, boundary-in/out in band, and chip stubs!)
    // V3: Route wires around any non-incident intermediate box or spider dot, and label
    // EVERY Band-0 BoundaryIn stub cleanly on the left edge!
    for wi = 0; wi < d.wires.length(); wi = wi + 1 {
      let w = d.wires[wi]
      let sb_idx = wire_band_src.get(w.id).unwrap_or(0)
      let db_idx = wire_band_dst.get(w.id).unwrap_or(0)
      if sb_idx != bi && db_idx != bi {
        continue
      }
      let (s_cls, t_cls, sw, dash) = wire_class_for(w.discipline.label())
      let da = if dash != "" { " stroke-dasharray=\"" + dash + "\"" } else { "" }

      let src_cid_opt : String? = if sb_idx == bi {
        match w.source {
          CellOut(cid, _) => Some(cid)
          _ => None
        }
      } else {
        None
      }
      let dst_cid_opt : String? = if db_idx == bi {
        match w.sink {
          CellIn(cid, _) => Some(cid)
          _ => None
        }
      } else {
        None
      }

      let p1_opt : (Int, Int)? = if sb_idx == bi {
        match w.source {
          BoundaryIn(idx) => {
            let py = bin_pos_y.get(idx).unwrap_or(band_top + 32 + idx * port_pitch)
            Some((24, py))
          }
          CellOut(cid, idx) =>
            match cell_out_pos.get(cid) {
              Some(arr) => if idx < arr.length() { Some(arr[idx]) } else { None }
              None => None
            }
          _ => None
        }
      } else {
        in_chip_anchor.get(w.id)
      }

      let p2_opt : (Int, Int)? = if db_idx == bi {
        match w.sink {
          BoundaryOut(idx) => {
            let py = bout_pos_y.get(idx).unwrap_or(band_top + 32 + idx * port_pitch)
            Some((max_band_w - 24, py))
          }
          CellIn(cid, idx) =>
            match cell_in_pos.get(cid) {
              Some(arr) => if idx < arr.length() { Some(arr[idx]) } else { None }
              None => None
            }
          _ => None
        }
      } else {
        out_chip_anchor.get(w.id)
      }

      match (p1_opt, p2_opt) {
        (Some((x1, y1)), Some((x2, y2))) => {
          let mid_x = (x1 + x2) / 2
          let mid_y = (y1 + y2) / 2

          // Check whether the horizontal span [x1..x2] crosses any non-incident cell or spider!
          let mut hit_obstacle = false
          let mut obs_min_y = 999999
          let mut obs_max_y = -999999
          let seg_min_y = min_int(y1, y2)
          let seg_max_y = max_int(y1, y2)
          for li in blayers {
            for cid in layers[li] {
              if src_cid_opt == Some(cid) || dst_cid_opt == Some(cid) {
                continue
              }
              match box_rect.get(cid) {
                Some((bx, by, bw, bh)) =>
                  if bx + bw > x1 + 10 && bx < x2 - 10 {
                    if seg_max_y >= by - 14 && seg_min_y <= by + bh + 14 {
                      hit_obstacle = true
                      if by < obs_min_y {
                        obs_min_y = by
                      }
                      if by + bh > obs_max_y {
                        obs_max_y = by + bh
                      }
                    }
                  }
                None => ()
              }
            }
          }

          let path_d = if hit_obstacle {
            let obs_mid = (obs_min_y + obs_max_y) / 2
            let route_y = if mid_y <= obs_mid && obs_min_y - 18 >= band_top + 6 {
              obs_min_y - 16
            } else {
              let ry = obs_max_y + 18
              if ry + 14 > band_cells_bot {
                band_cells_bot = ry + 14
              }
              ry
            }
            let c1x = min_int(x2 - 20, x1 + max_int(32, (x2 - x1) / 5))
            let c2x = max_int(x1 + 20, x2 - max_int(32, (x2 - x1) / 5))
            "M " +
            x1.to_string() +
            " " +
            y1.to_string() +
            " C " +
            c1x.to_string() +
            " " +
            y1.to_string() +
            " " +
            c1x.to_string() +
            " " +
            route_y.to_string() +
            " " +
            mid_x.to_string() +
            " " +
            route_y.to_string() +
            " C " +
            c2x.to_string() +
            " " +
            route_y.to_string() +
            " " +
            c2x.to_string() +
            " " +
            y2.to_string() +
            " " +
            x2.to_string() +
            " " +
            y2.to_string()
          } else {
            "M " +
            x1.to_string() +
            " " +
            y1.to_string() +
            " C " +
            mid_x.to_string() +
            " " +
            y1.to_string() +
            " " +
            mid_x.to_string() +
            " " +
            y2.to_string() +
            " " +
            x2.to_string() +
            " " +
            y2.to_string()
          }

          sb.write_string(
            "<g class=\"sf-interactive\" data-sf-id=\"" +
            escape_xml_str(w.id) +
            "\" data-sf-kind=\"wire\" data-cat-id=\"" +
            escape_xml_str(w.id) +
            "\" data-cat-kind=\"wire\" data-cat-discipline=\"" +
            w.discipline.label() +
            "\">",
          )
          sb.write_string(
            "<path class=\"sf-fill-none " +
            s_cls +
            "\" d=\"" +
            path_d +
            "\" stroke-width=\"" +
            sw +
            "\"" +
            da +
            "/>",
          )
          // Boundary circles
          let mut is_band0_bin = false
          if sb_idx == bi {
            match w.source {
              BoundaryIn(_) => {
                is_band0_bin = true
                sb.write_string(
                  "<circle class=\"sf-fill-surface " +
                  s_cls +
                  "\" cx=\"" +
                  x1.to_string() +
                  "\" cy=\"" +
                  y1.to_string() +
                  "\" r=\"4\" stroke-width=\"2\"/>",
                )
              }
              _ => ()
            }
          }
          if db_idx == bi {
            match w.sink {
              BoundaryOut(_) =>
                sb.write_string(
                  "<circle class=\"sf-fill-surface " +
                  s_cls +
                  "\" cx=\"" +
                  x2.to_string() +
                  "\" cy=\"" +
                  y2.to_string() +
                  "\" r=\"4\" stroke-width=\"2\"/>",
                )
              _ => ()
            }
          }
          // Draw integrated badge + short label pill for intra-band wires AND for
          // cross-band Band-0 BoundaryIn wires so EVERY left boundary input is clearly labeled (V2 + V3)!
          if sb_idx == db_idx || is_band0_bin {
            let stub_cx = if is_band0_bin && (sb_idx != db_idx || hit_obstacle) {
              (24 + left_x) / 2
            } else {
              mid_x
            }
            let stub_cy = if is_band0_bin && (sb_idx != db_idx || hit_obstacle) {
              y1
            } else {
              mid_y
            }
            let gap_span = if is_band0_bin && (sb_idx != db_idx || hit_obstacle) {
              max_int(54, left_x - 32)
            } else {
              max_int(44, x2 - x1 - 12)
            }
            let b_str = display_badge_unicode(w.discipline.badge())
            let full_lbl = b_str + " " + short_wire_display_label(w.label)
            let p_lines = wrap_text_lines(full_lbl, max_int(8, (gap_span - 16) / 8))
            let mut p_max_n = 2
            for pl in p_lines {
              let n = display_char_len(pl)
              if n > p_max_n {
                p_max_n = n
              }
            }
            let pw = max_int(32, p_max_n * 8 + 16)
            let ph = max_int(20, max_int(1, p_lines.length()) * 15 + 6)
            let pill_y = find_clear_pill_y(
              stub_cx,
              stub_cy,
              pw,
              ph,
              band_top + 4,
              band_cells_bot - 4,
              occupied,
            )
            let rect_p = emit_label_pill_cls(
              sb,
              stub_cx,
              pill_y,
              full_lbl,
              t_cls,
              "sf-mono",
              false,
              gap_span,
            )
            occupied.push(rect_p)
            if w.visibility == Secret {
              let lock_x = max_int(x1 + 10, rect_p.0 - 8)
              render_lock_glyph_cls(sb, lock_x, pill_y + 1)
              occupied.push((lock_x - 6, pill_y - 9, 12, 18))
            }
            if target_elem_id == Some(w.id) {
              anchor = Some((stub_cx, pill_y))
            }
          } else if target_elem_id == Some(w.id) {
            anchor = Some((mid_x, mid_y))
          }
          sb.write_string("</g>")
        }
        _ => ()
      }
    }

    // Draw wrapped multi-line continuation entry & exit chips (ZERO ellipsis truncation!)
    for ci = 0; ci < in_ws.length(); ci = ci + 1 {
      let w = in_ws[ci]
      let (s_cls, t_cls, _, _) = wire_class_for(w.discipline.label())
      let (cy_c, ch, lines) = in_chip_geom[ci]
      let x_c = 20
      let cid = "cont-in-" + w.id
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(cid) +
        "\" data-sf-kind=\"continuation-chip\" data-cat-id=\"" +
        escape_xml_str(w.id) +
        "\" data-cat-kind=\"continuation-in\">",
      )
      sb.write_string(
        "<rect data-sf-box=\"" +
        escape_xml_str(cid) +
        "\" class=\"sf-box " +
        s_cls +
        "\" x=\"" +
        x_c.to_string() +
        "\" y=\"" +
        cy_c.to_string() +
        "\" width=\"" +
        chip_w.to_string() +
        "\" height=\"" +
        ch.to_string() +
        "\" rx=\"14\" stroke-width=\"1.5\" stroke-dasharray=\"4 2\"/>",
      )
      emit_wrapped_text_elem(
        sb,
        "sf-mono " + t_cls,
        x_c + 10,
        cy_c + 20,
        16,
        12,
        true,
        "",
        cid,
        lines,
      )
      if w.visibility == Secret {
        render_lock_glyph_cls(sb, x_c + chip_w - 12, cy_c + ch / 2)
      }
      sb.write_string("</g>")
    }

    for ci = 0; ci < out_ws.length(); ci = ci + 1 {
      let w = out_ws[ci]
      let (s_cls, t_cls, _, _) = wire_class_for(w.discipline.label())
      let (cy_c, ch, lines) = out_chip_geom[ci]
      let x_c = max_band_w - 20 - chip_w
      let cid = "cont-out-" + w.id
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(cid) +
        "\" data-sf-kind=\"continuation-chip\" data-cat-id=\"" +
        escape_xml_str(w.id) +
        "\" data-cat-kind=\"continuation-out\">",
      )
      sb.write_string(
        "<rect data-sf-box=\"" +
        escape_xml_str(cid) +
        "\" class=\"sf-box " +
        s_cls +
        "\" x=\"" +
        x_c.to_string() +
        "\" y=\"" +
        cy_c.to_string() +
        "\" width=\"" +
        chip_w.to_string() +
        "\" height=\"" +
        ch.to_string() +
        "\" rx=\"14\" stroke-width=\"1.5\" stroke-dasharray=\"4 2\"/>",
      )
      emit_wrapped_text_elem(
        sb,
        "sf-mono " + t_cls,
        x_c + 10,
        cy_c + 20,
        16,
        12,
        true,
        "",
        cid,
        lines,
      )
      if w.visibility == Secret {
        render_lock_glyph_cls(sb, x_c + chip_w - 12, cy_c + ch / 2)
      }
      sb.write_string("</g>")
    }

    // Draw cells in band `bi` on top of wires
    for li in blayers {
      for cid in layers[li] {
        match (cell_map.get(cid), box_rect.get(cid)) {
          (Some(c), Some((bx, by, bw, bh))) => {
            if c.kind == CopySpider {
              let sx = bx + bw / 2
              let sy = by + bh / 2
              let lbl_u = math_unicode(c.label)
              let lpw = max_int(28, display_char_len(lbl_u) * 8 + 12)
              sb.write_string(
                "<g class=\"sf-interactive\" data-sf-id=\"" +
                escape_xml_str(c.id) +
                "\" data-sf-kind=\"CopySpider\" data-cat-id=\"" +
                escape_xml_str(c.id) +
                "\" data-cat-kind=\"CopySpider\" data-cat-frame=\"single\">",
              )
              sb.write_string(
                "<rect class=\"sf-fill-surface sf-stroke-none\" x=\"" +
                (sx - lpw / 2).to_string() +
                "\" y=\"" +
                (sy - 29).to_string() +
                "\" width=\"" +
                lpw.to_string() +
                "\" height=\"18\" rx=\"4\"/>",
              )
              sb.write_string(
                "<circle class=\"sf-fill-secondary sf-stroke-text\" cx=\"" +
                sx.to_string() +
                "\" cy=\"" +
                sy.to_string() +
                "\" r=\"6\" stroke-width=\"1.5\"/>",
              )
              sb.write_string(
                "<text class=\"sf-math sf-text\" x=\"" +
                sx.to_string() +
                "\" y=\"" +
                (sy - 15).to_string() +
                "\" text-anchor=\"middle\" font-size=\"13\" font-weight=\"700\">" +
                escape_xml_str(lbl_u) +
                "</text></g>",
              )
            } else if c.kind == DiscardSpider {
              let sx = bx + bw / 2
              let sy = by + bh / 2
              sb.write_string(
                "<g class=\"sf-interactive\" data-sf-id=\"" +
                escape_xml_str(c.id) +
                "\" data-sf-kind=\"DiscardSpider\" data-cat-id=\"" +
                escape_xml_str(c.id) +
                "\" data-cat-kind=\"DiscardSpider\" data-cat-frame=\"single\">",
              )
              sb.write_string(
                "<line class=\"sf-stroke-warning\" x1=\"" +
                sx.to_string() +
                "\" y1=\"" +
                (sy - 10).to_string() +
                "\" x2=\"" +
                sx.to_string() +
                "\" y2=\"" +
                (sy + 10).to_string() +
                "\" stroke-width=\"2.5\"/>",
              )
              sb.write_string(
                "<text class=\"sf-math sf-text-warning\" x=\"" +
                (sx + 10).to_string() +
                "\" y=\"" +
                (sy + 4).to_string() +
                "\" font-size=\"13\" font-weight=\"700\">!</text></g>",
              )
            } else {
              let fstyle = match c.kind {
                SubDiagram(_) => "double"
                _ => "single"
              }
              let s_cls = match c.kind {
                SubDiagram(_) => "sf-stroke-primary"
                _ => "sf-stroke-border"
              }
              let tl = wrap_text_lines(math_unicode(c.label), max_int(10, (bw - 24) / 9))
              let sl = wrap_text_lines(math_unicode(smc_box_sublabel(c)), max_int(10, (bw - 24) / 8))
              emit_box_card(
                sb,
                p_hatch,
                c.id,
                c.kind.label(),
                fstyle,
                s_cls,
                4,
                bx,
                by,
                bw,
                bh,
                tl,
                sl,
                13,
              )
            }
            if target_elem_id == Some(c.id) {
              anchor = Some((bx + bw / 2, by + bh))
              // V1: In multi-band reflow mode, highlight target cell in-band with crisp rose dashed halo + badge!
              if num_bands > 1 {
                match target_err_code {
                  Some(ec) => {
                    sb.write_string(
                      "<rect class=\"sf-fill-none sf-stroke-error\" x=\"" +
                      (bx - 4).to_string() +
                      "\" y=\"" +
                      (by - 4).to_string() +
                      "\" width=\"" +
                      (bw + 8).to_string() +
                      "\" height=\"" +
                      (bh + 8).to_string() +
                      "\" rx=\"7\" stroke-width=\"2.25\" stroke-dasharray=\"6 3\"/>",
                    )
                    let badge_txt = "REJECTED: " + ec
                    let bpw = min_int(max_band_w - 48, display_char_len(badge_txt) * 8 + 18)
                    let bcx = max_int(24 + bpw / 2, min_int(max_band_w - 24 - bpw / 2, bx + bw / 2))
                    let bcy = max_int(band_top + 12, by - 16)
                    sb.write_string(
                      "<rect class=\"sf-box sf-stroke-error\" x=\"" +
                      (bcx - bpw / 2).to_string() +
                      "\" y=\"" +
                      (bcy - 10).to_string() +
                      "\" width=\"" +
                      bpw.to_string() +
                      "\" height=\"20\" rx=\"10\" stroke-width=\"1.5\" stroke-dasharray=\"4 2\"/>",
                    )
                    sb.write_string(
                      "<text class=\"sf-mono sf-text-error\" x=\"" +
                      bcx.to_string() +
                      "\" y=\"" +
                      (bcy + 4).to_string() +
                      "\" text-anchor=\"middle\" font-size=\"12\" font-weight=\"700\">" +
                      escape_xml_str(badge_txt) +
                      "</text>",
                    )
                  }
                  None => ()
                }
              }
            }
          }
          _ => ()
        }
      }
    }

    cur_y = if active_rails.length() > 0 { rail_y + 10 } else { band_cells_bot + 24 }
  }

  {
    width: max_band_w,
    height: cur_y + 12,
    body_svg: sb.to_string(),
    target_anchor: anchor,
    cross_band_target: num_bands > 1,
  }
}

///|
fn comm_arrow_classes(
  kind : ArrowKind,
  svg_id : String,
) -> (String, String, String, String, String) {
  let m_plain = "url(#" + svg_id + "-arr-plain)"
  let m_primary = "url(#" + svg_id + "-arr-primary)"
  let m_epi = "url(#" + svg_id + "-arr-epi)"
  let m_hook = "url(#" + svg_id + "-arr-hook)"
  let m_tertiary = "url(#" + svg_id + "-arr-tertiary)"
  let m_warn = "url(#" + svg_id + "-arr-warn)"
  match kind {
    Epimorphism => ("sf-stroke-primary", "sf-text-primary", m_epi, "", "")
    Monomorphism | Section =>
      ("sf-stroke-secondary", "sf-text-secondary", m_plain, m_hook, "")
    BilinearMap => ("sf-stroke-tertiary", "sf-text-tertiary", m_tertiary, "", "")
    SetMap => ("sf-stroke-warning", "sf-text-warning", m_warn, "", "5 3")
    Isomorphism => ("sf-stroke-primary", "sf-text-primary", m_primary, "", "")
    NaturalTransformation =>
      ("sf-stroke-tertiary", "sf-text-tertiary", m_tertiary, "", "4 3")
    _ => ("sf-stroke-text", "sf-text", m_plain, "", "")
  }
}

///|
fn comm_face_role_badge(note : String) -> (String, String, String, Bool) {
  if note.has_prefix("Beta law") {
    ("sf-math sf-text-secondary", "face-universal", "(β)  ", true)
  } else if note.has_prefix("Eta law") {
    ("sf-math sf-text-secondary", "face-universal", "(η)  ", true)
  } else if note.has_prefix("Equalizer condition") {
    ("sf-math sf-text-secondary", "face-universal", "(Eq)  ", true)
  } else if note.has_prefix("Universal factorization") {
    ("sf-math sf-text-secondary", "face-universal", "(Univ)  ", true)
  } else if note.has_prefix("Definitional universal property") {
    ("sf-math sf-text-secondary", "face-universal", "(Univ)  ", true)
  } else {
    ("sf-math sf-muted", "face-unknown", "(?)  ", false)
  }
}

///|
fn emit_comm_face_row(
  sb : StringBuilder,
  f : CommFace,
  width : Int,
  start_y : Int,
) -> Int {
  let avail_chars = max_int(18, (width - 56) / 8)
  let (cls, kind_attr, txt) = match f.status {
    Commutes(ev) =>
      (
        "sf-math sf-text-primary",
        "face-commutes",
        "(=)  " + math_unicode(f.label) + "  [" + ev.id + "]",
      )
    NonCommuting(w) =>
      (
        "sf-math sf-text-tertiary",
        "face-noncommuting",
        "(≠)  " + math_unicode(f.label + " — " + w.counterexample_summary),
      )
    Unknown(note) => {
      let (c, ka, badge, _) = comm_face_role_badge(note)
      (c, ka, badge + math_unicode(f.label + " — " + note))
    }
  }
  let lines = wrap_text_lines(txt, avail_chars)
  sb.write_string(
    "<g class=\"sf-interactive\" data-sf-id=\"" +
    escape_xml_str(f.id) +
    "\" data-sf-kind=\"" +
    kind_attr +
    "\" data-cat-id=\"" +
    escape_xml_str(f.id) +
    "\" data-cat-kind=\"" +
    kind_attr +
    "\">",
  )
  emit_wrapped_text_elem(
    sb,
    cls,
    24,
    start_y + 12,
    18,
    12,
    true,
    "",
    "",
    lines,
  )
  sb.write_string("</g>")
  start_y + lines.length() * 18 + 8
}

///|
fn emit_comm_universal_row(
  sb : StringBuilder,
  diagram_id : String,
  u : UniversalClaim,
  width : Int,
  start_y : Int,
) -> Int {
  let mut cur_y = start_y
  let avail_chars = max_int(18, (width - 56) / 8)
  if diagram_id == "ecdsa-adt-universal" {
    let eta_txt_opt : String? = match u.kind {
      UniversalKind::Product => Some("(η)  ⟨π₁, π₂⟩ = id_(𝔽ₙ × 𝔽ₙ) — Eta uniqueness law for pairing ⟨f, g⟩")
      UniversalKind::Coproduct => Some("(η)  [ι₁, ι₂] = id_(Sig + Err) — Eta uniqueness law for case match [h₁, h₂]")
      _ => None
    }
    match eta_txt_opt {
      Some(eta_txt) => {
        let elines = wrap_text_lines(eta_txt, avail_chars)
        sb.write_string(
          "<g class=\"sf-interactive\" data-sf-id=\"" +
          escape_xml_str(u.id + "_eta") +
          "\" data-sf-kind=\"face-universal\" data-cat-id=\"" +
          escape_xml_str(u.id + "_eta") +
          "\" data-cat-kind=\"face-universal\">",
        )
        emit_wrapped_text_elem(sb, "sf-math sf-text-secondary", 24, cur_y + 12, 18, 12, true, "", "", elines)
        sb.write_string("</g>")
        cur_y = cur_y + elines.length() * 18 + 8
      }
      None => ()
    }
  }
  let txt = "[U] " + math_unicode(u.kind.label() + ": " + u.label)
  let lines = wrap_text_lines(txt, avail_chars)
  sb.write_string(
    "<g class=\"sf-interactive\" data-sf-id=\"" +
    escape_xml_str(u.id) +
    "\" data-sf-kind=\"universal\" data-cat-id=\"" +
    escape_xml_str(u.id) +
    "\" data-cat-kind=\"universal\">",
  )
  emit_wrapped_text_elem(
    sb,
    "sf-mono sf-text-secondary",
    24,
    cur_y + 12,
    18,
    12,
    true,
    "",
    "",
    lines,
  )
  sb.write_string("</g>")
  cur_y + lines.length() * 18 + 8
}

///|
fn render_comm_faces_footer(
  sb : StringBuilder,
  cd : CommutativeDiagram,
  width : Int,
  start_y : Int,
) -> Int {
  let mut cur_y = start_y
  let (groups, obj_grp) = comm_object_panel_map(cd)
  let arr_map : Map[String, CommArrow] = Map([])
  for a in cd.arrows {
    arr_map.set(a.id, a)
  }
  let n_panels = max_int(1, groups.length())
  for gi = 0; gi < n_panels; gi = gi + 1 {
    for f in cd.faces {
      if comm_face_panel_index(f, arr_map, obj_grp) == gi {
        cur_y = emit_comm_face_row(sb, f, width, cur_y)
      }
    }
    for u in cd.universals {
      if obj_grp.get(u.apex_object_id).unwrap_or(0) == gi {
        cur_y = emit_comm_universal_row(sb, cd.binding.diagram_id, u, width, cur_y)
      }
    }
  }
  cur_y
}

///|
/// Render CommutativeDiagram in vertical mobile mode (`0 < width_budget <= 420`),
/// grouped by connected-component panel (`Product`, `Coproduct`, `Equalizer`, etc.)
/// with each panel's equations directly underneath so repeated object names (`Z`)
/// NEVER lose panel context!
fn render_comm_vertical(
  vc : ValidatedCommutativeDiagram,
  svg_id : String,
  width_budget : Int,
  content_top : Int,
  target_elem_id : String?,
) -> RenderedBody {
  let cd = vc.diagram()
  let p_hatch = svg_id + "-barred-hatch"
  let pad_x = 18
  let card_w = max_int(180, width_budget - 2 * pad_x)
  let sb = StringBuilder()
  let mut cur_y = content_top
  let mut anchor : (Int, Int)? = None

  let (groups, obj_grp) = comm_object_panel_map(cd)
  let obj_lbl : Map[String, String] = Map([])
  for o in cd.objects {
    obj_lbl.set(o.id, math_unicode(o.label))
  }
  let arr_map : Map[String, CommArrow] = Map([])
  for a in cd.arrows {
    arr_map.set(a.id, a)
  }
  let n_panels = max_int(1, groups.length())

  for gi = 0; gi < n_panels; gi = gi + 1 {
    if gi > 0 {
      sb.write_string(
        "<line class=\"sf-stroke-border\" x1=\"18\" y1=\"" +
        (cur_y - 4).to_string() +
        "\" x2=\"" +
        (width_budget - 18).to_string() +
        "\" y2=\"" +
        (cur_y - 4).to_string() +
        "\" stroke-width=\"1\" stroke-dasharray=\"4 4\"/>",
      )
      cur_y = cur_y + 8
    }
    let mut panel_u : UniversalClaim? = None
    for u in cd.universals {
      if obj_grp.get(u.apex_object_id).unwrap_or(-1) == gi {
        panel_u = Some(u)
        break
      }
    }
    let hdr_txt = if n_panels > 1 {
      "PANEL " +
      (gi + 1).to_string() +
      " / " +
      n_panels.to_string() +
      comm_panel_header_suffix(cd.binding.diagram_id, gi, panel_u)
    } else {
      "OBJECTS (" + math_unicode(cd.category.label()) + ")"
    }
    let hdr_lines = wrap_text_lines(hdr_txt, max_int(14, (card_w - 8) / 8))
    emit_wrapped_text_elem(
      sb,
      "sf-mono sf-muted",
      pad_x,
      cur_y + 12,
      17,
      12,
      true,
      "",
      "",
      hdr_lines,
    )
    cur_y = cur_y + hdr_lines.length() * 17 + 8

    // Panel objects ordered top-to-bottom, left-to-right
    let p_objs : Array[CommObject] = []
    for o in cd.objects {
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

    for o in p_objs {
      let tl = wrap_text_lines(math_unicode(o.label), max_int(12, (card_w - 28) / 8))
      let sub_s = adt_object_subtitle(cd.binding.diagram_id, o.id, math_unicode(o.ty.display_label()))
      let sl = wrap_text_lines(sub_s, max_int(12, (card_w - 28) / 8))
      let h = box_card_height(tl, sl, 13, 50)
      emit_box_card(
        sb,
        p_hatch,
        o.id,
        "object",
        "single",
        "sf-stroke-secondary",
        8,
        pad_x,
        cur_y,
        card_w,
        h,
        tl,
        sl,
        13,
      )
      if target_elem_id == Some(o.id) {
        anchor = Some((pad_x + card_w / 2, cur_y + h))
      }
      cur_y = cur_y + h + 8
    }

    // Panel morphisms
    let p_arrows : Array[CommArrow] = []
    for a in cd.arrows {
      if obj_grp.get(a.source_id).unwrap_or(0) == gi {
        p_arrows.push(a)
      }
    }
    if p_arrows.length() > 0 {
      cur_y = cur_y + 2
      sb.write_string(
        "<text class=\"sf-mono sf-muted\" x=\"" +
        pad_x.to_string() +
        "\" y=\"" +
        (cur_y + 12).to_string() +
        "\" font-size=\"12\" font-weight=\"700\">MORPHISMS</text>",
      )
      cur_y = cur_y + 20
      for a in p_arrows {
        let (s_cls, _, _, _, dash) = comm_arrow_classes(a.kind, svg_id)
        let src_l = obj_lbl.get(a.source_id).unwrap_or(a.source_id)
        let tgt_l = obj_lbl.get(a.target_id).unwrap_or(a.target_id)
        let tl = wrap_text_lines(
          comm_arrow_full_display(a),
          max_int(12, (card_w - 28) / 8),
        )
        let sl = wrap_text_lines(
          src_l + " → " + tgt_l + " (" + a.kind.label() + ")",
          max_int(12, (card_w - 28) / 8),
        )
        let fstyle = if dash != "" { "dashed" } else { "single" }
        let h = box_card_height(tl, sl, 12, 48)
        emit_box_card(
          sb,
          p_hatch,
          a.id,
          "arrow",
          fstyle,
          s_cls,
          4,
          pad_x,
          cur_y,
          card_w,
          h,
          tl,
          sl,
          12,
        )
        if target_elem_id == Some(a.id) {
          anchor = Some((pad_x + card_w / 2, cur_y + h))
        }
        cur_y = cur_y + h + 8
      }
    }

    // Panel equations & universal property directly underneath this panel!
    cur_y = cur_y + 4
    for f in cd.faces {
      if comm_face_panel_index(f, arr_map, obj_grp) == gi {
        cur_y = emit_comm_face_row(sb, f, width_budget, cur_y)
      }
    }
    for u in cd.universals {
      if obj_grp.get(u.apex_object_id).unwrap_or(0) == gi {
        cur_y = emit_comm_universal_row(sb, cd.binding.diagram_id, u, width_budget, cur_y)
      }
    }
    cur_y = cur_y + 6
  }

  {
    width: width_budget,
    height: cur_y + 10,
    body_svg: sb.to_string(),
    target_anchor: anchor,
    cross_band_target: cd.objects.length() > 2,
  }
}

///|
/// Render CommutativeDiagram in desktop/tablet grid mode (column-banded when `width_budget > 420`
/// and natural width exceeds `width_budget`).
fn render_comm_grid(
  vc : ValidatedCommutativeDiagram,
  svg_id : String,
  width_budget : Int,
  content_top : Int,
  target_elem_id : String?,
) -> RenderedBody {
  let cd = vc.diagram()
  let sb = StringBuilder()
  let mut anchor : (Int, Int)? = None

  // Collect sorted distinct grid columns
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

  // Natural box width & horizontal gap (measures ADT subtitle up to 256px so single-token types never break mid-word!)
  let mut nat_bw = 186
  for o in cd.objects {
    let w1 = display_char_len(math_unicode(o.label)) * 9 + 30
    let sub_disp = adt_object_subtitle(cd.binding.diagram_id, o.id, math_unicode(o.ty.display_label()))
    let w2 = min_int(256, display_char_len(sub_disp) * 8 + 28)
    nat_bw = max_int(nat_bw, max_int(w1, w2))
  }
  let mut max_albl = 10
  for a in cd.arrows {
    let n = display_char_len(comm_arrow_full_display(a))
    if n > max_albl {
      max_albl = n
    }
  }
  let nat_gap = max_int(156, min_int(240, max_albl * 8 + 44))

  // Split columns into connected components first (e.g. Product / Coproduct / Equalizer panels
  // in `ecdsa-adt-universal`, or L3 Square vs F_p->F_n in `ecdsa-projective-rcb`), then fit each
  // component cleanly within `width_budget` (`V6`).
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

  let col_bands : Array[Array[Int]] = []
  for grp in comp_groups {
    if width_budget == 0 {
      col_bands.push(grp)
    } else {
      let max_per_band = if width_budget >= 860 && grp.length() <= 3 {
        3
      } else if width_budget >= 640 {
        2
      } else {
        1
      }
      let mut i = 0
      while i < grp.length() {
        let b : Array[Int] = []
        let end = min_int(grp.length(), i + max_per_band)
        for k = i; k < end; k = k + 1 {
          b.push(grp[k])
        }
        col_bands.push(b)
        i = end
      }
    }
  }

  let mut max_band_cols = 1
  for b in col_bands {
    if b.length() > max_band_cols {
      max_band_cols = b.length()
    }
  }
  let nat_panel_w = 88 + max_band_cols * nat_bw + max_int(0, max_band_cols - 1) * nat_gap
  let final_w = if width_budget > 0 { width_budget } else { max_int(720, min_int(1160, nat_panel_w)) }
  let obj_band : Map[String, Int] = Map([])
  let col_band_idx : Map[Int, Int] = Map([])
  for bi = 0; bi < col_bands.length(); bi = bi + 1 {
    for c in col_bands[bi] {
      col_band_idx.set(c, bi)
    }
  }
  for o in cd.objects {
    obj_band.set(o.id, col_band_idx.get(o.grid_col).unwrap_or(0))
  }

  // Classify cross-band arrows
  let arrow_chip_tag : Map[String, String] = Map([])
  let band_out_arrows : Array[Array[CommArrow]] = []
  let band_in_arrows : Array[Array[CommArrow]] = []
  for _bi = 0; _bi < col_bands.length(); _bi = _bi + 1 {
    band_out_arrows.push([])
    band_in_arrows.push([])
  }
  let mut ac_num = 1
  for a in cd.arrows {
    let b1 = obj_band.get(a.source_id).unwrap_or(0)
    let b2 = obj_band.get(a.target_id).unwrap_or(0)
    if b1 != b2 {
      arrow_chip_tag.set(a.id, "a" + ac_num.to_string())
      ac_num = ac_num + 1
      band_out_arrows[b1].push(a)
      band_in_arrows[b2].push(a)
    }
  }

  let mut cur_y = content_top
  for bi = 0; bi < col_bands.length(); bi = bi + 1 {
    let bcols = col_bands[bi]
    let n_bc = bcols.length()
    if col_bands.length() > 1 {
      if bi > 0 {
        sb.write_string(
          "<line class=\"sf-stroke-border\" x1=\"20\" y1=\"" +
          (cur_y - 6).to_string() +
          "\" x2=\"" +
          (final_w - 20).to_string() +
          "\" y2=\"" +
          (cur_y - 6).to_string() +
          "\" stroke-width=\"1\" stroke-dasharray=\"4 4\"/>",
        )
      }
      let mut panel_u : UniversalClaim? = None
      for u in cd.universals {
        if obj_band.get(u.apex_object_id).unwrap_or(-1) == bi {
          panel_u = Some(u)
          break
        }
      }
      let phdr_full = "PANEL " +
        (bi + 1).to_string() +
        " / " +
        col_bands.length().to_string() +
        comm_panel_header_suffix(cd.binding.diagram_id, bi, panel_u)
      let phdr_lines = wrap_text_lines(phdr_full, max_int(14, (final_w - 52) / 8))
      emit_wrapped_text_elem(
        sb,
        "sf-mono sf-muted",
        24,
        cur_y + 12,
        17,
        12,
        true,
        "",
        "",
        phdr_lines,
      )
      cur_y = cur_y + phdr_lines.length() * 17 + 8
    }

    let band_top = cur_y
    let in_as = band_in_arrows[bi]
    let out_as = band_out_arrows[bi]
    let chip_w = 124
    let left_x = if in_as.length() > 0 { 24 + chip_w + 26 } else { 36 }
    let right_x = if out_as.length() > 0 {
      final_w - 24 - chip_w - 26
    } else {
      final_w - 36
    }
    let span = max_int(220, right_x - left_x)
    let bw = if width_budget == 0 {
      nat_bw
    } else if n_bc == 1 {
      min_int(nat_bw, min_int(260, span))
    } else {
      let gap_target = max_int(116, min_int(nat_gap, span / (n_bc + 1)))
      min_int(nat_bw, max_int(138, (span - (n_bc - 1) * gap_target) / n_bc))
    }
    let gap_x = if n_bc <= 1 {
      0
    } else if width_budget == 0 {
      nat_gap
    } else {
      max_int(96, (span - n_bc * bw) / (n_bc - 1))
    }

    // Collect distinct sorted rows in this band
    let row_set : Map[Int, Bool] = Map([])
    let rows : Array[Int] = []
    for o in cd.objects {
      if obj_band.get(o.id).unwrap_or(-1) == bi && !row_set.contains(o.grid_row) {
        row_set.set(o.grid_row, true)
        rows.push(o.grid_row)
      }
    }
    for i = 0; i < rows.length(); i = i + 1 {
      for j = i + 1; j < rows.length(); j = j + 1 {
        if rows[j] < rows[i] {
          let tmp = rows[i]
          rows[i] = rows[j]
          rows[j] = tmp
        }
      }
    }

    // Check if any self-loop sits on top row (reserve 56px overhead!)
    let mut has_top_loop = false
    let mut has_bot_loop = false
    for a in cd.arrows {
      if a.source_id == a.target_id && obj_band.get(a.source_id).unwrap_or(-1) == bi {
        for o in cd.objects {
          if o.id == a.source_id {
            if rows.length() > 0 && o.grid_row == rows[0] {
              has_top_loop = true
            } else {
              has_bot_loop = true
            }
          }
        }
      }
    }

    let top_pad = if has_top_loop { 62 } else { 14 }
    let row_gap = 104
    let obj_pos : Map[String, (Int, Int, Int, Int)] = Map([])
    let occupied : Array[(Int, Int, Int, Int)] = []
    let mut cur_row_y = band_top + top_pad
    let mut max_row_bot = cur_row_y + 72

    for ri = 0; ri < rows.length(); ri = ri + 1 {
      let rval = rows[ri]
      let mut row_h = 68
      for o in cd.objects {
        if obj_band.get(o.id).unwrap_or(-1) == bi && o.grid_row == rval {
          let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (bw - 16) / 9))
          let ty_disp = adt_object_subtitle(cd.binding.diagram_id, o.id, math_unicode(o.ty.display_label()))
          let sl = if ty_disp == math_unicode(o.label) {
            []
          } else {
            wrap_text_lines(ty_disp, max_int(10, (bw - 16) / 8))
          }
          row_h = max_int(row_h, box_card_height(tl, sl, 15, 68))
        }
      }
      for ci = 0; ci < n_bc; ci = ci + 1 {
        let cval = bcols[ci]
        let bx = if n_bc == 1 {
          left_x + max_int(0, (span - bw) / 2)
        } else {
          left_x + ci * (bw + gap_x)
        }
        for o in cd.objects {
          if o.grid_col == cval && o.grid_row == rval {
            obj_pos.set(o.id, (bx, cur_row_y, bw, row_h))
            occupied.push((bx, cur_row_y, bw, row_h))
          }
        }
      }
      cur_row_y = cur_row_y + row_h + row_gap
      max_row_bot = cur_row_y - row_gap
    }

    let band_bot = max_row_bot + (if has_bot_loop { 64 } else { 22 })

    // Place wrapped multi-line cross-band arrow continuation chips (ZERO ellipsis!)
    let in_chip_pt : Map[String, (Int, Int)] = Map([])
    let in_c_geom : Array[(Int, Int, Array[String])] = []
    let mut in_cy = band_top + top_pad
    for i = 0; i < in_as.length(); i = i + 1 {
      let a = in_as[i]
      let tag = arrow_chip_tag.get(a.id).unwrap_or("a")
      let lines = wrap_text_lines("▸ " + tag + " " + math_unicode(a.label), max_int(8, (chip_w - 16) / 8))
      let ch = max_int(32, lines.length() * 16 + 14)
      in_c_geom.push((in_cy, ch, lines))
      in_chip_pt.set(a.id, (20 + chip_w, in_cy + ch / 2))
      occupied.push((20, in_cy, chip_w, ch))
      in_cy = in_cy + ch + 8
    }
    let out_chip_pt : Map[String, (Int, Int)] = Map([])
    let out_c_geom : Array[(Int, Int, Array[String])] = []
    let mut out_cy = band_top + top_pad
    for i = 0; i < out_as.length(); i = i + 1 {
      let a = out_as[i]
      let tag = arrow_chip_tag.get(a.id).unwrap_or("a")
      let lines = wrap_text_lines(tag + " ▸ " + math_unicode(a.label), max_int(8, (chip_w - 16) / 8))
      let ch = max_int(32, lines.length() * 16 + 14)
      out_c_geom.push((out_cy, ch, lines))
      out_chip_pt.set(a.id, (final_w - 20 - chip_w, out_cy + ch / 2))
      occupied.push((final_w - 20 - chip_w, out_cy, chip_w, ch))
      out_cy = out_cy + ch + 8
    }
    let band_bot = max_int(band_bot, max_int(in_cy + 10, out_cy + 10))

    // Count parallel/antiparallel intra-band arrow pairs
    let pair_counts : Map[String, Int] = Map([])
    for a in cd.arrows {
      if obj_band.get(a.source_id).unwrap_or(-1) == bi &&
        obj_band.get(a.target_id).unwrap_or(-1) == bi {
        let key = if a.source_id <= a.target_id {
          a.source_id + "|" + a.target_id
        } else {
          a.target_id + "|" + a.source_id
        }
        pair_counts.set(key, pair_counts.get(key).unwrap_or(0) + 1)
      }
    }
    let pair_seen : Map[String, Int] = Map([])

    // Draw arrows in band `bi`
    for a in cd.arrows {
      let b1 = obj_band.get(a.source_id).unwrap_or(-1)
      let b2 = obj_band.get(a.target_id).unwrap_or(-1)
      if b1 != bi && b2 != bi {
        continue
      }
      let (base_s_cls, base_t_cls, base_m_end, m_start, base_dash) = comm_arrow_classes(a.kind, svg_id)
      // V6: Unique universal mediating morphisms (`exists! ...` / `∃! ...`) render as crisp dashed arrows!
      let is_mediating = a.label.has_prefix("exists!") || a.label.has_prefix("∃!")
      let s_cls = if is_mediating { "sf-stroke-primary" } else { base_s_cls }
      let t_cls = if is_mediating { "sf-text-primary" } else { base_t_cls }
      let m_end = if is_mediating { "url(#" + svg_id + "-arr-primary)" } else { base_m_end }
      let dash = if is_mediating { "5 4" } else { base_dash }
      let ms_attr = if m_start != "" { " marker-start=\"" + m_start + "\"" } else { "" }
      let da_attr = if dash != "" { " stroke-dasharray=\"" + dash + "\"" } else { "" }
      let full_lbl = comm_arrow_full_display(a)

      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(a.id) +
        "\" data-sf-kind=\"arrow\" data-cat-id=\"" +
        escape_xml_str(a.id) +
        "\" data-cat-kind=\"arrow\" data-cat-arrow-kind=\"" +
        a.kind.label() +
        "\">",
      )

      if b1 == bi && b2 == bi {
        match (obj_pos.get(a.source_id), obj_pos.get(a.target_id)) {
          (Some((sx, sy, sw, sh)), Some((tx, ty, tw, th))) => {
            if a.source_id == a.target_id {
              let x1 = sx + sw / 2 - 22
              let x2 = sx + sw / 2 + 22
              let is_top = rows.length() == 0 || sy == band_top + top_pad
              let y_edge = if is_top { sy } else { sy + sh }
              let cy_loop = if is_top { sy - 44 } else { sy + sh + 44 }
              sb.write_string(
                "<path class=\"sf-fill-none " +
                s_cls +
                "\" d=\"M " +
                x1.to_string() +
                " " +
                y_edge.to_string() +
                " C " +
                (x1 - 20).to_string() +
                " " +
                cy_loop.to_string() +
                " " +
                (x2 + 20).to_string() +
                " " +
                cy_loop.to_string() +
                " " +
                x2.to_string() +
                " " +
                y_edge.to_string() +
                "\" stroke-width=\"2\" marker-end=\"" +
                m_end +
                "\"" +
                ms_attr +
                da_attr +
                "/>",
              )
              let lx = sx + sw / 2
              let ly = if is_top { cy_loop - 4 } else { cy_loop + 4 }
              let rp = emit_label_pill_cls(sb, lx, ly, full_lbl, t_cls, "sf-math-italic", true, bw + 40)
              occupied.push(rp)
              if target_elem_id == Some(a.id) {
                anchor = Some((lx, ly))
              }
            } else {
              let key = if a.source_id <= a.target_id {
                a.source_id + "|" + a.target_id
              } else {
                a.target_id + "|" + a.source_id
              }
              let total = pair_counts.get(key).unwrap_or(1)
              let seen = pair_seen.get(key).unwrap_or(0)
              pair_seen.set(key, seen + 1)
              let bend = if total > 1 {
                if seen % 2 == 0 { -46 } else { 46 }
              } else {
                0
              }
              let scx = sx + sw / 2
              let scy = sy + sh / 2
              let (x1, y1, x2, y2, cx_q, cy_q) = if sy == ty {
                let (xa, xb) = if sx < tx { (sx + sw, tx) } else { (sx, tx + tw) }
                let ya = scy + (if bend < 0 { -10 } else if bend > 0 { 10 } else { 0 })
                (xa, ya, xb, ya, (xa + xb) / 2, ya + bend)
              } else if sx == tx {
                let (ya, yb) = if sy < ty { (sy + sh, ty) } else { (sy, ty + th) }
                let xa = scx + (if bend < 0 { -12 } else if bend > 0 { 12 } else { 0 })
                (xa, ya, xa, yb, xa + bend, (ya + yb) / 2)
              } else if sy < ty {
                // Clean diagonal triangle edge from top object bottom edge to lower object top edge (V6)!
                let xa = if sx > tx { sx + sw / 4 } else { sx + sw * 3 / 4 }
                let xb = if sx > tx { tx + tw * 3 / 4 } else { tx + tw / 4 }
                let ya = sy + sh - 2
                let yb = ty + 2
                (xa, ya, xb, yb, (xa + xb) / 2, (ya + yb) / 2 + bend)
              } else {
                let xa = if sx > tx { sx + sw / 4 } else { sx + sw * 3 / 4 }
                let xb = if sx > tx { tx + tw * 3 / 4 } else { tx + tw / 4 }
                let ya = sy + 2
                let yb = ty + th - 2
                (xa, ya, xb, yb, (xa + xb) / 2, (ya + yb) / 2 + bend)
              }
              sb.write_string(
                "<path class=\"sf-fill-none " +
                s_cls +
                "\" d=\"M " +
                x1.to_string() +
                " " +
                y1.to_string() +
                " Q " +
                cx_q.to_string() +
                " " +
                cy_q.to_string() +
                " " +
                x2.to_string() +
                " " +
                y2.to_string() +
                "\" stroke-width=\"1.5\" marker-end=\"" +
                m_end +
                "\"" +
                ms_attr +
                da_attr +
                "/>",
              )
              let mx = (x1 + 2 * cx_q + x2) / 4
              let my = (y1 + 2 * cy_q + y2) / 4
              let max_pw = if sy == ty {
                max_int(76, gap_x + 28)
              } else {
                min_int(final_w - 48, max_int(196, bw + 48))
              }
              let a_lines = wrap_text_lines(full_lbl, max_int(8, (max_pw - 16) / 8))
              let mut a_max_n = 2
              for al in a_lines {
                let n = display_char_len(al)
                if n > a_max_n {
                  a_max_n = n
                }
              }
              let pw = max_int(32, a_max_n * 8 + 16)
              let ph = max_int(20, max_int(1, a_lines.length()) * 15 + 6)
              let clamped_mx = max_int(24 + pw / 2, min_int(final_w - 24 - pw / 2, mx))
              let py_c = find_clear_pill_y(
                clamped_mx,
                my,
                pw,
                ph,
                band_top + 4,
                band_bot - 4,
                occupied,
              )
              let rp = emit_label_pill_cls(sb, clamped_mx, py_c, full_lbl, t_cls, "sf-math-italic", true, max_pw)
              occupied.push(rp)
              if target_elem_id == Some(a.id) {
                anchor = Some((clamped_mx, py_c))
              }
            }
          }
          _ => ()
        }
      } else if b1 == bi {
        // Outgoing cross-band stub to exit chip
        match (obj_pos.get(a.source_id), out_chip_pt.get(a.id)) {
          (Some((sx, sy, sw, sh)), Some((cx2, cy2))) => {
            let x1 = sx + sw
            let y1 = sy + sh / 2
            let mx = (x1 + cx2) / 2
            sb.write_string(
              "<path class=\"sf-fill-none " +
              s_cls +
              "\" d=\"M " +
              x1.to_string() +
              " " +
              y1.to_string() +
              " C " +
              mx.to_string() +
              " " +
              y1.to_string() +
              " " +
              mx.to_string() +
              " " +
              cy2.to_string() +
              " " +
              cx2.to_string() +
              " " +
              cy2.to_string() +
              "\" stroke-width=\"2\" marker-end=\"" +
              m_end +
              "\"" +
              da_attr +
              "/>",
            )
            if target_elem_id == Some(a.id) {
              anchor = Some((mx, (y1 + cy2) / 2))
            }
          }
          _ => ()
        }
      } else if b2 == bi {
        // Incoming cross-band stub from entry chip
        match (in_chip_pt.get(a.id), obj_pos.get(a.target_id)) {
          (Some((cx1, cy1)), Some((tx, ty, _, th))) => {
            let x2 = tx
            let y2 = ty + th / 2
            let mx = (cx1 + x2) / 2
            sb.write_string(
              "<path class=\"sf-fill-none " +
              s_cls +
              "\" d=\"M " +
              cx1.to_string() +
              " " +
              cy1.to_string() +
              " C " +
              mx.to_string() +
              " " +
              cy1.to_string() +
              " " +
              mx.to_string() +
              " " +
              y2.to_string() +
              " " +
              x2.to_string() +
              " " +
              y2.to_string() +
              "\" stroke-width=\"2\" marker-end=\"" +
              m_end +
              "\"" +
              da_attr +
              "/>",
            )
          }
          _ => ()
        }
      }
      sb.write_string("</g>")
    }

    // Draw wrapped multi-line cross-band arrow continuation chips (ZERO ellipsis!)
    for i = 0; i < in_as.length(); i = i + 1 {
      let a = in_as[i]
      let (s_cls, t_cls, _, _, _) = comm_arrow_classes(a.kind, svg_id)
      let (cy_c, ch, lines) = in_c_geom[i]
      let cid = "cont-in-" + a.id
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(cid) +
        "\" data-sf-kind=\"continuation-chip\"><rect data-sf-box=\"" +
        escape_xml_str(cid) +
        "\" class=\"sf-box " +
        s_cls +
        "\" x=\"20\" y=\"" +
        cy_c.to_string() +
        "\" width=\"" +
        chip_w.to_string() +
        "\" height=\"" +
        ch.to_string() +
        "\" rx=\"14\" stroke-width=\"1.5\" stroke-dasharray=\"4 2\"/>",
      )
      emit_wrapped_text_elem(sb, "sf-mono " + t_cls, 30, cy_c + 20, 16, 12, true, "", cid, lines)
      sb.write_string("</g>")
    }
    for i = 0; i < out_as.length(); i = i + 1 {
      let a = out_as[i]
      let (s_cls, t_cls, _, _, _) = comm_arrow_classes(a.kind, svg_id)
      let (cy_c, ch, lines) = out_c_geom[i]
      let x_c = final_w - 20 - chip_w
      let cid = "cont-out-" + a.id
      sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(cid) +
        "\" data-sf-kind=\"continuation-chip\"><rect data-sf-box=\"" +
        escape_xml_str(cid) +
        "\" class=\"sf-box " +
        s_cls +
        "\" x=\"" +
        x_c.to_string() +
        "\" y=\"" +
        cy_c.to_string() +
        "\" width=\"" +
        chip_w.to_string() +
        "\" height=\"" +
        ch.to_string() +
        "\" rx=\"14\" stroke-width=\"1.5\" stroke-dasharray=\"4 2\"/>",
      )
      emit_wrapped_text_elem(sb, "sf-mono " + t_cls, x_c + 10, cy_c + 20, 16, 12, true, "", cid, lines)
      sb.write_string("</g>")
    }

    // Draw objects in band `bi` directly on open tikz-cd canvas (V5 + V6: bare serif math + MoonBit ADT subtitle!)
    for o in cd.objects {
      match obj_pos.get(o.id) {
        Some((bx, by, obw, obh)) => {
          let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (obw - 16) / 9))
          let ty_disp = adt_object_subtitle(cd.binding.diagram_id, o.id, math_unicode(o.ty.display_label()))
          let sl = if ty_disp == math_unicode(o.label) {
            []
          } else {
            wrap_text_lines(ty_disp, max_int(10, (obw - 16) / 8))
          }
          emit_open_math_object(
            sb,
            o.id,
            "object",
            bx,
            by,
            obw,
            obh,
            tl,
            sl,
            15,
          )
          if target_elem_id == Some(o.id) {
            anchor = Some((bx + obw / 2, by + obh))
          }
        }
        None => ()
      }
    }

    // V6: Classic tikz-cd pullback right-angle corner symbol (`⌟`) beside any Pullback apex in band `bi`!
    for u in cd.universals {
      if u.kind == Pullback {
        match obj_pos.get(u.apex_object_id) {
          Some((bx, by, obw, obh)) => {
            let px = bx + obw + 10
            let py = by + obh + 10
            sb.write_string(
              "<path class=\"sf-fill-none sf-stroke-primary\" d=\"M " +
              (px + 12).to_string() +
              " " +
              py.to_string() +
              " L " +
              (px + 12).to_string() +
              " " +
              (py + 12).to_string() +
              " L " +
              px.to_string() +
              " " +
              (py + 12).to_string() +
              "\" stroke-width=\"1.4\"/>",
            )
          }
          None => ()
        }
      }
    }

    // V5 + V6: Draw classic centered 2-cell face symbols (=, ≠, ?) inside open commuting/non-commuting squares & triangles!
    let arr_lookup : Map[String, CommArrow] = Map([])
    for a in cd.arrows {
      arr_lookup.set(a.id, a)
    }
    for f in cd.faces {
      let seen_o : Map[String, Bool] = Map([])
      let face_pts : Array[(Int, Int)] = []
      let mut all_in_band = true
      let collect_path = fn(path : Array[String]) {
        for aid in path {
          match arr_lookup.get(aid) {
            Some(a) => {
              for oid in [a.source_id, a.target_id] {
                if !seen_o.contains(oid) {
                  seen_o.set(oid, true)
                  match obj_pos.get(oid) {
                    Some((ox, oy, ow, oh)) => face_pts.push((ox + ow / 2, oy + oh / 2))
                    None => all_in_band = false
                  }
                }
              }
            }
            None => all_in_band = false
          }
        }
      }
      collect_path(f.left_path)
      collect_path(f.right_path)
      if all_in_band && face_pts.length() >= 3 {
        let mut sx_sum = 0
        let mut sy_sum = 0
        for pt in face_pts {
          sx_sum = sx_sum + pt.0
          sy_sum = sy_sum + pt.1
        }
        let fcx = sx_sum / face_pts.length()
        let fcy_pref = sy_sum / face_pts.length()
        let fcy = find_clear_pill_y(fcx, fcy_pref, 30, 26, band_top + 10, band_bot - 10, occupied)
        // Only place 2-cell glyph if it stayed near the interior of the square/triangle (zero overlap!)
        if abs_int(fcy - fcy_pref) <= 44 {
          let (sym, cls) = match f.status {
            Commutes(_) => ("=", "sf-math sf-text-primary")
            NonCommuting(_) => ("≠", "sf-math sf-text-tertiary")
            Unknown(note) =>
              if comm_face_role_badge(note).3 {
                ("=", "sf-math sf-text-secondary")
              } else {
                ("?", "sf-math sf-muted")
              }
          }
          sb.write_string(
            "<text class=\"" +
            cls +
            "\" x=\"" +
            fcx.to_string() +
            "\" y=\"" +
            (fcy + 6).to_string() +
            "\" text-anchor=\"middle\" font-size=\"18\" font-weight=\"700\">" +
            sym +
            "</text>",
          )
          occupied.push((fcx - 15, fcy - 13, 30, 26))
        }
      }
    }

    cur_y = band_bot + 16
  }

  cur_y = render_comm_faces_footer(sb, cd, final_w, cur_y + 4)
  {
    width: final_w,
    height: cur_y + 14,
    body_svg: sb.to_string(),
    target_anchor: anchor,
    cross_band_target: col_bands.length() > 1,
  }
}

///|
/// Render FunctorDiagram cleanly across mobile (`<=420`), tablet (`421..859`), and desktop (`>=860` or `0`).
fn render_functor_responsive(
  vf : ValidatedFunctorDiagram,
  svg_id : String,
  width_budget : Int,
  content_top : Int,
  target_elem_id : String?,
) -> RenderedBody {
  let fd = vf.diagram()
  let p_hatch = svg_id + "-barred-hatch"
  let m_plain = "url(#" + svg_id + "-arr-plain)"
  let m_primary = "url(#" + svg_id + "-arr-primary)"
  let m_tertiary = "url(#" + svg_id + "-arr-tertiary)"
  let m_nat2 = "url(#" + svg_id + "-arr-nat2)"
  let sb = StringBuilder()
  let mut anchor : (Int, Int)? = None

  let src_objs = sort_objs_by_grid_row(fd.source_objects)
  let tgt_objs = sort_objs_by_grid_row(fd.target_objects)
  let src_lbl : Map[String, String] = Map([])
  for o in src_objs {
    src_lbl.set(o.id, math_unicode(o.label))
  }
  let tgt_lbl : Map[String, String] = Map([])
  for o in tgt_objs {
    tgt_lbl.set(o.id, math_unicode(o.label))
  }

  // Stacked vertical/tablet layout whenever `0 < width_budget < 860`
  if width_budget > 0 && width_budget < 860 {
    let pad_x = 18
    let card_w = max_int(180, width_budget - 2 * pad_x)
    let mut cur_y = content_top

    // Source category panel
    let src_title = "Source: " + math_unicode(fd.source_category.label())
    let src_t_lines = wrap_text_lines(src_title, max_int(14, (card_w - 28) / 8))
    let src_pan_top = cur_y
    let inner_x = pad_x + 12
    let inner_w = card_w - 24
    let mut sy = src_pan_top + 14 + src_t_lines.length() * 17 + 8
    let src_boxes_sb = StringBuilder()
    for o in src_objs {
      let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (inner_w - 24) / 8))
      let sl = wrap_text_lines(math_unicode(o.ty.display_label()), max_int(10, (inner_w - 24) / 8))
      let h = box_card_height(tl, sl, 12, 48)
      let oid = "src:" + o.id
      emit_box_card(src_boxes_sb, p_hatch, oid, "functor_source_obj", "single", "sf-stroke-secondary", 4, inner_x, sy, inner_w, h, tl, sl, 12)
      if target_elem_id == Some(oid) {
        anchor = Some((inner_x + inner_w / 2, sy + h))
      }
      sy = sy + h + 8
    }
    for a in fd.source_arrows {
      let s_l = src_lbl.get(a.source_id).unwrap_or(a.source_id)
      let t_l = src_lbl.get(a.target_id).unwrap_or(a.target_id)
      let lines = wrap_text_lines(
        math_unicode(a.label) + ": " + s_l + " → " + t_l,
        max_int(12, (inner_w - 8) / 8),
      )
      emit_wrapped_text_elem(src_boxes_sb, "sf-mono sf-text-secondary", inner_x + 4, sy + 12, 17, 12, false, "", "", lines)
      sy = sy + lines.length() * 17 + 6
    }
    let src_pan_h = sy - src_pan_top + 10
    sb.write_string(
      "<g data-sf-id=\"panel-source\" data-sf-kind=\"functor-panel\" data-cat-id=\"panel-source\" data-cat-kind=\"functor-panel\" data-cat-frame=\"double\">",
    )
    sb.write_string(
      "<rect class=\"sf-fill-none sf-stroke-secondary\" x=\"" +
      pad_x.to_string() +
      "\" y=\"" +
      src_pan_top.to_string() +
      "\" width=\"" +
      card_w.to_string() +
      "\" height=\"" +
      src_pan_h.to_string() +
      "\" rx=\"6\" stroke-width=\"1.25\"/><rect class=\"sf-fill-none sf-stroke-secondary\" x=\"" +
      (pad_x + 4).to_string() +
      "\" y=\"" +
      (src_pan_top + 4).to_string() +
      "\" width=\"" +
      (card_w - 8).to_string() +
      "\" height=\"" +
      (src_pan_h - 8).to_string() +
      "\" rx=\"4\" stroke-width=\"1\"/>",
    )
    emit_wrapped_text_elem(sb, "sf-mono sf-text-secondary", pad_x + 12, src_pan_top + 24, 17, 12, true, "", "", src_t_lines)
    sb.write_string(src_boxes_sb.to_string())
    sb.write_string("</g>")
    cur_y = src_pan_top + src_pan_h + 14

    // Functor bridge card
    let map_lines : Array[String] = []
    for m in fd.object_map {
      let s_l = src_lbl.get(m.source_obj_id).unwrap_or(m.source_obj_id)
      let t_l = tgt_lbl.get(m.target_obj_id).unwrap_or(m.target_obj_id)
      for l in wrap_text_lines(fd.functor_name + "(" + s_l + ") = " + t_l, max_int(12, (card_w - 28) / 8)) {
        map_lines.push(l)
      }
    }
    let ft_lines = wrap_text_lines("Functor " + fd.functor_name, max_int(12, (card_w - 28) / 8))
    let fh = box_card_height(ft_lines, map_lines, 12, 54)
    emit_box_card(sb, p_hatch, "functor-map", "functor_map", "dashed", "sf-stroke-tertiary", 6, pad_x, cur_y, card_w, fh, ft_lines, map_lines, 12)
    cur_y = cur_y + fh + 14

    // Target category panel
    let tgt_title = "Target: " + math_unicode(fd.target_category.label())
    let tgt_t_lines = wrap_text_lines(tgt_title, max_int(14, (card_w - 28) / 8))
    let tgt_pan_top = cur_y
    let mut ty = tgt_pan_top + 14 + tgt_t_lines.length() * 17 + 8
    let tgt_boxes_sb = StringBuilder()
    for o in tgt_objs {
      let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (inner_w - 24) / 8))
      let sl = wrap_text_lines(math_unicode(o.ty.display_label()), max_int(10, (inner_w - 24) / 8))
      let h = box_card_height(tl, sl, 12, 48)
      let oid = "tgt:" + o.id
      emit_box_card(tgt_boxes_sb, p_hatch, oid, "functor_target_obj", "single", "sf-stroke-primary", 4, inner_x, ty, inner_w, h, tl, sl, 12)
      if target_elem_id == Some(oid) {
        anchor = Some((inner_x + inner_w / 2, ty + h))
      }
      ty = ty + h + 8
    }
    for a in fd.target_arrows {
      let s_l = tgt_lbl.get(a.source_id).unwrap_or(a.source_id)
      let t_l = tgt_lbl.get(a.target_id).unwrap_or(a.target_id)
      let lines = wrap_text_lines(
        math_unicode(a.label) + ": " + s_l + " → " + t_l,
        max_int(12, (inner_w - 8) / 8),
      )
      let cls = if a.kind == NaturalTransformation {
        "sf-mono sf-text-tertiary"
      } else {
        "sf-mono sf-text-primary"
      }
      emit_wrapped_text_elem(tgt_boxes_sb, cls, inner_x + 4, ty + 12, 17, 12, false, "", "", lines)
      ty = ty + lines.length() * 17 + 6
    }
    let tgt_pan_h = ty - tgt_pan_top + 10
    sb.write_string(
      "<g data-sf-id=\"panel-target\" data-sf-kind=\"functor-panel\" data-cat-id=\"panel-target\" data-cat-kind=\"functor-panel\" data-cat-frame=\"double\">",
    )
    sb.write_string(
      "<rect class=\"sf-fill-none sf-stroke-primary\" x=\"" +
      pad_x.to_string() +
      "\" y=\"" +
      tgt_pan_top.to_string() +
      "\" width=\"" +
      card_w.to_string() +
      "\" height=\"" +
      tgt_pan_h.to_string() +
      "\" rx=\"6\" stroke-width=\"1.25\"/><rect class=\"sf-fill-none sf-stroke-primary\" x=\"" +
      (pad_x + 4).to_string() +
      "\" y=\"" +
      (tgt_pan_top + 4).to_string() +
      "\" width=\"" +
      (card_w - 8).to_string() +
      "\" height=\"" +
      (tgt_pan_h - 8).to_string() +
      "\" rx=\"4\" stroke-width=\"1\"/>",
    )
    emit_wrapped_text_elem(sb, "sf-mono sf-text-primary", pad_x + 12, tgt_pan_top + 24, 17, 12, true, "", "", tgt_t_lines)
    sb.write_string(tgt_boxes_sb.to_string())
    sb.write_string("</g>")
    cur_y = tgt_pan_top + tgt_pan_h + 14

    // Natural transformations / accounting squares (honestly reports proved vs open [?])
    for nt in fd.nat_trans {
      let mut proved_n = 0
      let mut open_n = 0
      for sq in nt.squares {
        match sq.status {
          Commutes(_) => proved_n = proved_n + 1
          _ => open_n = open_n + 1
        }
      }
      let tl = wrap_text_lines(math_unicode(nt.label), max_int(12, (card_w - 28) / 8))
      let sl_txt = if open_n > 0 && proved_n == 0 {
        "Squares: " + open_n.to_string() + " open [?] (Lean 4 proves Ada conservation & refund partition)"
      } else {
        "Squares: " + proved_n.to_string() + " proved, " + open_n.to_string() + " open"
      }
      let sl = wrap_text_lines(sl_txt, max_int(12, (card_w - 28) / 8))
      let h = box_card_height(tl, sl, 12, 48)
      emit_box_card(sb, p_hatch, nt.id, "nat_trans", "dashed", "sf-stroke-tertiary", 4, pad_x, cur_y, card_w, h, tl, sl, 12)
      cur_y = cur_y + h + 10
    }
    return {
      width: width_budget,
      height: cur_y + 14,
      body_svg: sb.to_string(),
      target_anchor: anchor,
      cross_band_target: true,
    }
  }

  // Side-by-side desktop layout (`width_budget == 0` or `width_budget >= 860`)
  let final_w = if width_budget > 0 { width_budget } else { 1120 }
  let margin_x = 24
  let mid_gap = max_int(124, min_int(160, final_w / 7))
  let pan_w = (final_w - 2 * margin_x - mid_gap) / 2
  let src_pan_x = margin_x
  let tgt_pan_x = margin_x + pan_w + mid_gap
  let bw = min_int(214, max_int(178, pan_w - 168))
  let mut bh = 72
  for o in src_objs {
    let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (bw - 16) / 9))
    let sl = wrap_text_lines(adt_object_subtitle(fd.binding.diagram_id, o.id, math_unicode(o.ty.display_label())), max_int(10, (bw - 16) / 8))
    bh = max_int(bh, box_card_height(tl, sl, 14, 72))
  }
  for o in tgt_objs {
    let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (bw - 16) / 9))
    let sl = wrap_text_lines(adt_object_subtitle(fd.binding.diagram_id, o.id, math_unicode(o.ty.display_label())), max_int(10, (bw - 16) / 8))
    bh = max_int(bh, box_card_height(tl, sl, 14, 72))
  }
  let row_step = bh + 50

  let src_bx = src_pan_x + 20
  let tgt_bx = tgt_pan_x + 16
  let max_rows = max_int(src_objs.length(), tgt_objs.length())
  let pan_y = content_top + 4
  let src_hdr = "Source: " + math_unicode(fd.source_category.label())
  let tgt_hdr = "Target: " + math_unicode(fd.target_category.label())
  let src_hdr_lines = wrap_text_lines(src_hdr, max_int(12, (pan_w - 28) / 8))
  let tgt_hdr_lines = wrap_text_lines(tgt_hdr, max_int(12, (pan_w - 28) / 8))
  let hdr_pad = max_int(38, max_int(src_hdr_lines.length(), tgt_hdr_lines.length()) * 17 + 16)
  let pan_h = max_int(220, max_rows * row_step + hdr_pad + 12)
  let occupied : Array[(Int, Int, Int, Int)] = []

  // Double-framed panels with wrapped headers (ZERO ellipsis!)
  sb.write_string(
    "<g data-sf-id=\"panel-source\" data-sf-kind=\"functor-panel\" data-cat-id=\"panel-source\" data-cat-kind=\"functor-panel\" data-cat-frame=\"double\"><rect class=\"sf-fill-none sf-stroke-secondary\" x=\"" +
    src_pan_x.to_string() +
    "\" y=\"" +
    pan_y.to_string() +
    "\" width=\"" +
    pan_w.to_string() +
    "\" height=\"" +
    pan_h.to_string() +
    "\" rx=\"6\" stroke-width=\"1.25\"/><rect class=\"sf-fill-none sf-stroke-secondary\" x=\"" +
    (src_pan_x + 4).to_string() +
    "\" y=\"" +
    (pan_y + 4).to_string() +
    "\" width=\"" +
    (pan_w - 8).to_string() +
    "\" height=\"" +
    (pan_h - 8).to_string() +
    "\" rx=\"4\" stroke-width=\"1\"/>",
  )
  emit_wrapped_text_elem(sb, "sf-mono sf-text-secondary", src_pan_x + 14, pan_y + 24, 17, 12, true, "", "", src_hdr_lines)
  sb.write_string("</g>")
  sb.write_string(
    "<g data-sf-id=\"panel-target\" data-sf-kind=\"functor-panel\" data-cat-id=\"panel-target\" data-cat-kind=\"functor-panel\" data-cat-frame=\"double\"><rect class=\"sf-fill-none sf-stroke-primary\" x=\"" +
    tgt_pan_x.to_string() +
    "\" y=\"" +
    pan_y.to_string() +
    "\" width=\"" +
    pan_w.to_string() +
    "\" height=\"" +
    pan_h.to_string() +
    "\" rx=\"6\" stroke-width=\"1.25\"/><rect class=\"sf-fill-none sf-stroke-primary\" x=\"" +
    (tgt_pan_x + 4).to_string() +
    "\" y=\"" +
    (pan_y + 4).to_string() +
    "\" width=\"" +
    (pan_w - 8).to_string() +
    "\" height=\"" +
    (pan_h - 8).to_string() +
    "\" rx=\"4\" stroke-width=\"1\"/>",
  )
  emit_wrapped_text_elem(sb, "sf-mono sf-text-primary", tgt_pan_x + 14, pan_y + 24, 17, 12, true, "", "", tgt_hdr_lines)
  sb.write_string("</g>")

  let src_pos : Map[String, (Int, Int)] = Map([])
  for i = 0; i < src_objs.length(); i = i + 1 {
    let o = src_objs[i]
    let by = pan_y + hdr_pad + i * row_step
    src_pos.set(o.id, (src_bx, by))
    occupied.push((src_bx, by, bw, bh))
  }
  let tgt_pos : Map[String, (Int, Int)] = Map([])
  for i = 0; i < tgt_objs.length(); i = i + 1 {
    let o = tgt_objs[i]
    let by = pan_y + hdr_pad + i * row_step
    tgt_pos.set(o.id, (tgt_bx, by))
    occupied.push((tgt_bx, by, bw, bh))
  }

  // Source arrows (to the right of source boxes inside source panel)
  for a in fd.source_arrows {
    match (src_pos.get(a.source_id), src_pos.get(a.target_id)) {
      (Some((sx, sy)), Some((_, ty))) => {
        let ax = sx + bw / 2
        let y1 = sy + bh
        let y2 = ty
        sb.write_string(
          "<g class=\"sf-interactive\" data-sf-id=\"src:" +
          escape_xml_str(a.id) +
          "\" data-sf-kind=\"source_arrow\" data-cat-id=\"src:" +
          escape_xml_str(a.id) +
          "\" data-cat-kind=\"source_arrow\"><path class=\"sf-fill-none sf-stroke-secondary\" d=\"M " +
          ax.to_string() +
          " " +
          y1.to_string() +
          " L " +
          ax.to_string() +
          " " +
          y2.to_string() +
          "\" stroke-width=\"2\" marker-end=\"" +
          m_plain +
          "\"/>",
        )
        let py_c = find_clear_pill_y(ax, (y1 + y2) / 2, 128, 20, pan_y + hdr_pad - 6, pan_y + pan_h - 10, occupied)
        let rp = emit_label_pill_cls(sb, ax, py_c, math_unicode(a.label), "sf-text-secondary", "sf-math-italic", true, bw)
        occupied.push(rp)
        sb.write_string("</g>")
      }
      _ => ()
    }
  }

  // Target arrows: regular vertical arrows, non-crossing nested lanes for purple conservation arcs
  // (outer lane for longer span row 0 -> row 2; inner lane for shorter span row 1 -> row 2!),
  // and compact identity loop below both incoming endpoints.
  for a in fd.target_arrows {
    match (tgt_pos.get(a.source_id), tgt_pos.get(a.target_id)) {
      (Some((sx, sy)), Some((_, ty))) => {
        if a.source_id == a.target_id {
          // Small identity loop on lower-right side of target object (strictly below incoming purple arcs!)
          let x1 = sx + bw
          let y1 = sy + 44
          let y2 = sy + bh - 4
          let cx_l = min_int(tgt_pan_x + pan_w - 14, x1 + 42)
          sb.write_string(
            "<g class=\"sf-interactive\" data-sf-id=\"tgt:" +
            escape_xml_str(a.id) +
            "\" data-sf-kind=\"target_arrow\"><path class=\"sf-fill-none sf-stroke-primary\" d=\"M " +
            x1.to_string() +
            " " +
            y1.to_string() +
            " C " +
            cx_l.to_string() +
            " " +
            (y1 - 8).to_string() +
            " " +
            cx_l.to_string() +
            " " +
            (y2 + 10).to_string() +
            " " +
            x1.to_string() +
            " " +
            y2.to_string() +
            "\" stroke-width=\"1.75\" marker-end=\"" +
            m_primary +
            "\"/>",
          )
          let lx = min_int(tgt_pan_x + pan_w - 34, x1 + 48)
          let ly = (y1 + y2) / 2
          let rp = emit_label_pill_cls(sb, lx, ly, math_unicode(a.label), "sf-text-primary", "sf-math-italic", true, 72)
          occupied.push(rp)
          sb.write_string("</g>")
        } else if a.kind == NaturalTransformation {
          // Nested non-crossing lanes: longer vertical span routes on OUTER lane (landing lower at ty+32);
          // shorter vertical span routes on INNER lane (landing higher at ty+14) -> topologically 0 crossings!
          let x1 = sx + bw
          let y1 = sy + bh / 2
          let is_outer = abs_int(ty - sy) > row_step
          let right_room = max_int(118, tgt_pan_x + pan_w - x1 - 12)
          let y2 = if is_outer { ty + 32 } else { ty + 14 }
          let bow_x = if is_outer {
            tgt_pan_x + pan_w - 14
          } else {
            min_int(tgt_pan_x + pan_w - 54, x1 + max_int(66, right_room / 2 + 6))
          }
          let quad_d = "M " +
            x1.to_string() +
            " " +
            y1.to_string() +
            " Q " +
            bow_x.to_string() +
            " " +
            ((y1 + y2) / 2).to_string() +
            " " +
            x1.to_string() +
            " " +
            y2.to_string()
          sb.write_string(
            "<g class=\"sf-interactive\" data-sf-id=\"tgt:" +
            escape_xml_str(a.id) +
            "\" data-sf-kind=\"target_nat_arrow\"><path class=\"sf-fill-none sf-stroke-tertiary\" d=\"" +
            quad_d +
            "\" stroke-width=\"4.5\"/><path class=\"sf-fill-none sf-stroke-bg\" d=\"" +
            quad_d +
            "\" stroke-width=\"2\"/><path class=\"sf-fill-none sf-stroke-none\" d=\"" +
            quad_d +
            "\" stroke-width=\"1.5\" marker-end=\"" +
            m_nat2 +
            "\"/>",
          )
          let lbl_u = math_unicode(a.label)
          let est_pw = min_int(right_room, max_int(76, display_char_len(lbl_u) * 8 + 16))
          let pref_x = if is_outer {
            min_int(tgt_pan_x + pan_w - est_pw / 2 - 8, (x1 + bow_x) / 2 + 24)
          } else {
            max_int(x1 + est_pw / 2 + 4, (x1 + bow_x) / 2 + 4)
          }
          let pref_y = if is_outer {
            sy + row_step / 2 + 8
          } else {
            (y1 + y2) / 2 + 6
          }
          let ly = find_clear_pill_y(pref_x, pref_y, est_pw, 20, pan_y + hdr_pad - 6, pan_y + pan_h - 10, occupied)
          let rp = emit_label_pill_cls(sb, pref_x, ly, lbl_u, "sf-text-tertiary", "sf-math-italic", true, right_room)
          occupied.push(rp)
          sb.write_string("</g>")
        } else {
          let ax = sx + bw / 2
          let y1 = sy + bh
          let y2 = ty
          sb.write_string(
            "<g class=\"sf-interactive\" data-sf-id=\"tgt:" +
            escape_xml_str(a.id) +
            "\" data-sf-kind=\"target_arrow\"><path class=\"sf-fill-none sf-stroke-primary\" d=\"M " +
            ax.to_string() +
            " " +
            y1.to_string() +
            " L " +
            ax.to_string() +
            " " +
            y2.to_string() +
            "\" stroke-width=\"2\" marker-end=\"" +
            m_primary +
            "\"/>",
          )
          let py_c = find_clear_pill_y(ax, (y1 + y2) / 2, 130, 20, pan_y + 30, pan_y + pan_h - 10, occupied)
          let rp = emit_label_pill_cls(sb, ax, py_c, math_unicode(a.label), "sf-text-primary", "sf-math-italic", true, bw)
          occupied.push(rp)
          sb.write_string("</g>")
        }
      }
      _ => ()
    }
  }

  // Functor mapping arrows across middle gap
  for m in fd.object_map {
    match (src_pos.get(m.source_obj_id), tgt_pos.get(m.target_obj_id)) {
      (Some((sx, sy)), Some((tx, ty))) => {
        let x1 = sx + bw
        let y1 = sy + bh / 2
        let x2 = tx
        let y2 = ty + bh / 2
        let mx = (src_pan_x + pan_w + tgt_pan_x) / 2
        sb.write_string(
          "<g class=\"sf-interactive\" data-sf-id=\"fmap:" +
          escape_xml_str(m.source_obj_id) +
          "\" data-sf-kind=\"functor_map\"><path class=\"sf-fill-none sf-stroke-tertiary\" d=\"M " +
          x1.to_string() +
          " " +
          y1.to_string() +
          " C " +
          mx.to_string() +
          " " +
          y1.to_string() +
          " " +
          mx.to_string() +
          " " +
          y2.to_string() +
          " " +
          x2.to_string() +
          " " +
          y2.to_string() +
          "\" stroke-width=\"2\" stroke-dasharray=\"6 4\" marker-end=\"" +
          m_tertiary +
          "\"/>",
        )
        let py_c = find_clear_pill_y(mx, (y1 + y2) / 2, 86, 20, pan_y + 20, pan_y + pan_h - 10, occupied)
        let rp = emit_label_pill_cls(sb, mx, py_c, fd.functor_name, "sf-text-tertiary", "sf-math-italic", true, mid_gap - 16)
        occupied.push(rp)
        sb.write_string("</g>")
      }
      _ => ()
    }
  }

  // Draw open tikz-cd source & target objects cleanly inside double-bordered category frames (V5 + V6)
  for o in src_objs {
    match src_pos.get(o.id) {
      Some((bx, by)) => {
        let oid = "src:" + o.id
        let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (bw - 16) / 9))
        let sl = wrap_text_lines(adt_object_subtitle(fd.binding.diagram_id, o.id, math_unicode(o.ty.display_label())), max_int(10, (bw - 16) / 8))
        emit_open_math_object(sb, oid, "functor_source_obj", bx, by, bw, bh, tl, sl, 14)
        if target_elem_id == Some(oid) {
          anchor = Some((bx + bw / 2, by + bh))
        }
      }
      None => ()
    }
  }
  for o in tgt_objs {
    match tgt_pos.get(o.id) {
      Some((bx, by)) => {
        let oid = "tgt:" + o.id
        let tl = wrap_text_lines(math_unicode(o.label), max_int(10, (bw - 16) / 9))
        let sl = wrap_text_lines(adt_object_subtitle(fd.binding.diagram_id, o.id, math_unicode(o.ty.display_label())), max_int(10, (bw - 16) / 8))
        emit_open_math_object(sb, oid, "functor_target_obj", bx, by, bw, bh, tl, sl, 14)
        if target_elem_id == Some(oid) {
          anchor = Some((bx + bw / 2, by + bh))
        }
      }
      None => ()
    }
  }

  // Naturality / conservation footer (honestly reports Commutes vs Unknown per square!)
  let mut cur_y = pan_y + pan_h + 18
  for nt in fd.nat_trans {
    let mut proved_n = 0
    let mut open_n = 0
    for sq in nt.squares {
      match sq.status {
        Commutes(_) => proved_n = proved_n + 1
        _ => open_n = open_n + 1
      }
    }
    let badge = if open_n > 0 && proved_n == 0 { "(?) " } else if open_n > 0 { "(=/?) " } else { "(=) " }
    let status_cls = if open_n > 0 && proved_n == 0 { "sf-math sf-muted" } else { "sf-math sf-text-tertiary" }
    let sq_summary = if open_n > 0 && proved_n == 0 {
      " (" + open_n.to_string() + " square(s) open [?]; Lean 4 proves conway_epoch_refund_conserved & forest_prune_single_refund)"
    } else {
      " (" + proved_n.to_string() + " proved, " + open_n.to_string() + " open)"
    }
    let txt = badge + math_unicode(nt.label) + sq_summary
    let lines = wrap_text_lines(txt, max_int(20, (final_w - 56) / 8))
    emit_wrapped_text_elem(sb, status_cls, 24, cur_y + 12, 18, 12, true, "", "", lines)
    cur_y = cur_y + lines.length() * 18 + 8
  }

  {
    width: final_w,
    height: cur_y + 12,
    body_svg: sb.to_string(),
    target_anchor: anchor,
    cross_band_target: false,
  }
}

///|
/// Render AssuranceDiagram cleanly across mobile (`<=420`), tablet (`421..959`), and desktop (`>=960` or `0`).
fn render_assurance_responsive(
  va : ValidatedAssuranceDiagram,
  svg_id : String,
  width_budget : Int,
  content_top : Int,
  target_elem_id : String?,
) -> RenderedBody {
  let ad = va.diagram()
  let p_hatch = svg_id + "-barred-hatch"
  let m_primary = "url(#" + svg_id + "-arr-primary)"
  let sb = StringBuilder()
  let mut anchor : (Int, Int)? = None

  // Sort rows: primary lanes first, barred rows at bottom (matches non-crossing ordering!)
  let sorted_rows : Array[AssuranceRow] = []
  let lane_rank : Map[String, Int] = Map([])
  for i = 0; i < ad.lanes.length(); i = i + 1 {
    lane_rank.set(ad.lanes[i].0.label(), i)
  }
  for r in ad.rows {
    sorted_rows.push(r)
  }
  for i = 0; i < sorted_rows.length(); i = i + 1 {
    for j = i + 1; j < sorted_rows.length(); j = j + 1 {
      let ki = match sorted_rows[i].disposition {
        PrimaryLane(k) => lane_rank.get(k.label()).unwrap_or(50)
        NonUpgradableBoundary(_) => 100
        UnsupportedTarget(_) => 101
      }
      let kj = match sorted_rows[j].disposition {
        PrimaryLane(k) => lane_rank.get(k.label()).unwrap_or(50)
        NonUpgradableBoundary(_) => 100
        UnsupportedTarget(_) => 101
      }
      if kj < ki || (kj == ki && sorted_rows[j].id < sorted_rows[i].id) {
        let tmp = sorted_rows[i]
        sorted_rows[i] = sorted_rows[j]
        sorted_rows[j] = tmp
      }
    }
  }

  // Stacked layout for mobile & tablet (`0 < width_budget < 960`)
  if width_budget > 0 && width_budget < 960 {
    let pad_x = 18
    let card_w = max_int(180, width_budget - 2 * pad_x)
    let mut cur_y = content_top

    sb.write_string(
      "<text class=\"sf-mono sf-muted\" x=\"" +
      pad_x.to_string() +
      "\" y=\"" +
      (cur_y + 12).to_string() +
      "\" font-size=\"12\" font-weight=\"700\">CLAIMS &amp; DISPOSITIONS</text>",
    )
    cur_y = cur_y + 22

    for r in sorted_rows {
      let (kind, fstyle, s_cls) = match r.disposition {
        PrimaryLane(_) => ("assurance_row_primary", "single", "sf-stroke-border")
        NonUpgradableBoundary(_) => ("assurance_row_non_upgradable", "hatched", "sf-stroke-warning")
        UnsupportedTarget(_) => ("assurance_row_unsupported", "hatched", "sf-stroke-warning")
      }
      let inner_pad = if fstyle == "hatched" { 36 } else { 28 }
      let tl = wrap_text_lines(
        math_unicode(r.claim_id + ": " + r.label),
        max_int(12, (card_w - inner_pad) / 8),
      )
      let sl = wrap_text_lines(
        math_unicode(assurance_row_sublabel(r)),
        max_int(12, (card_w - inner_pad) / 8),
      )
      let h = box_card_height(tl, sl, 12, 54)
      emit_box_card(sb, p_hatch, r.id, kind, fstyle, s_cls, 4, pad_x, cur_y, card_w, h, tl, sl, 12)
      if target_elem_id == Some(r.id) {
        anchor = Some((pad_x + card_w / 2, cur_y + h))
      }
      cur_y = cur_y + h + 10
    }

    // Horizontal hatched EVIDENCE WALL divider with opaque pill caption
    cur_y = cur_y + 6
    sb.write_string(
      "<g class=\"sf-interactive\" data-sf-id=\"evidence-boundary-wall\" data-sf-kind=\"boundary-wall\" data-cat-id=\"evidence-boundary-wall\" data-cat-kind=\"boundary-wall\">",
    )
    sb.write_string(
      "<rect class=\"sf-stroke-warning\" x=\"" +
      pad_x.to_string() +
      "\" y=\"" +
      cur_y.to_string() +
      "\" width=\"" +
      card_w.to_string() +
      "\" height=\"26\" rx=\"4\" fill=\"url(#" +
      p_hatch +
      ")\" stroke-width=\"1.5\"/>",
    )
    let _ = emit_label_pill_cls(sb, width_budget / 2, cur_y + 13, "EVIDENCE WALL", "sf-text-warning", "sf-mono", true, card_w - 16)
    sb.write_string("</g>")
    cur_y = cur_y + 42

    sb.write_string(
      "<text class=\"sf-mono sf-muted\" x=\"" +
      pad_x.to_string() +
      "\" y=\"" +
      (cur_y + 12).to_string() +
      "\" font-size=\"12\" font-weight=\"700\">VERIFICATION LANES</text>",
    )
    cur_y = cur_y + 22

    for ln in ad.lanes {
      let lid = "lane:" + ln.0.label()
      let tl = wrap_text_lines(ln.0.label(), max_int(12, (card_w - 28) / 8))
      let sl = wrap_text_lines(math_unicode(ln.1), max_int(12, (card_w - 28) / 8))
      let h = box_card_height(tl, sl, 12, 50)
      emit_box_card(sb, p_hatch, lid, "assurance_lane", "single", "sf-stroke-primary", 4, pad_x, cur_y, card_w, h, tl, sl, 12)
      cur_y = cur_y + h + 10
    }

    for dep in ad.dependencies {
      let lines = wrap_text_lines(
        "Monotonicity: " + math_unicode(dep.label),
        max_int(14, (card_w - 8) / 8),
      )
      emit_wrapped_text_elem(sb, "sf-mono sf-muted", pad_x, cur_y + 12, 17, 12, false, "", "", lines)
      cur_y = cur_y + lines.length() * 17 + 8
    }

    return {
      width: width_budget,
      height: cur_y + 14,
      body_svg: sb.to_string(),
      target_anchor: anchor,
      cross_band_target: true,
    }
  }

  // Side-by-side desktop layout (`width_budget == 0` or `width_budget >= 960`)
  let final_w = if width_budget > 0 { width_budget } else { 1120 }
  let margin_x = 24
  let wall_gap = 160
  let left_w = (final_w - 2 * margin_x - wall_gap) * 56 / 100
  let right_w = final_w - 2 * margin_x - wall_gap - left_w
  let left_x = margin_x
  let wall_x = left_x + left_w + wall_gap / 2
  let right_x = left_x + left_w + wall_gap

  let mut ly = content_top + 24
  let row_pos : Map[String, (Int, Int, Int, Int)] = Map([])
  for r in sorted_rows {
    let fstyle = match r.disposition {
      PrimaryLane(_) => "single"
      _ => "hatched"
    }
    let pad = if fstyle == "hatched" { 36 } else { 28 }
    let tl = wrap_text_lines(math_unicode(r.claim_id + ": " + r.label), max_int(14, (left_w - pad) / 9))
    let sl = wrap_text_lines(math_unicode(assurance_row_sublabel(r)), max_int(14, (left_w - pad) / 8))
    let h = box_card_height(tl, sl, 13, 62)
    row_pos.set(r.id, (left_x, ly, left_w, h))
    ly = ly + h + 14
  }

  let mut ry = content_top + 24
  let lane_pos : Map[String, (Int, Int, Int, Int)] = Map([])
  for ln in ad.lanes {
    let tl = wrap_text_lines(ln.0.label(), max_int(12, (right_w - 28) / 9))
    let sl = wrap_text_lines(math_unicode(ln.1), max_int(12, (right_w - 28) / 8))
    let h = box_card_height(tl, sl, 13, 62)
    lane_pos.set(ln.0.label(), (right_x, ry, right_w, h))
    ry = ry + h + 16
  }

  let wall_top = content_top + 24
  let wall_bot = max_int(ly, ry) - 10

  // Vertical hatched EVIDENCE WALL
  sb.write_string(
    "<rect class=\"sf-stroke-warning sf-interactive\" data-sf-id=\"evidence-boundary-wall\" data-sf-kind=\"boundary-wall\" data-cat-id=\"evidence-boundary-wall\" data-cat-kind=\"boundary-wall\" x=\"" +
    (wall_x - 6).to_string() +
    "\" y=\"" +
    wall_top.to_string() +
    "\" width=\"12\" height=\"" +
    max_int(100, wall_bot - wall_top).to_string() +
    "\" fill=\"url(#" +
    p_hatch +
    ")\" stroke-width=\"1.5\"/>",
  )
  let _ = emit_label_pill_cls(sb, wall_x, content_top + 10, "EVIDENCE WALL", "sf-text-warning", "sf-mono", true, 148)

  // Edges from rows to lanes (or stopping at wall for barred rows)
  for r in sorted_rows {
    match row_pos.get(r.id) {
      Some((rx_b, ry_b, rw_b, rh_b)) => {
        let x1 = rx_b + rw_b
        let y1 = ry_b + rh_b / 2
        match r.disposition {
          PrimaryLane(k) =>
            match lane_pos.get(k.label()) {
              Some((lx_b, ly_b, _, lh_b)) => {
                let x2 = lx_b
                let y2 = ly_b + lh_b / 2
                sb.write_string(
                  "<g data-sf-id=\"assign:" +
                  escape_xml_str(r.id) +
                  "\" data-sf-kind=\"primary_assignment\"><line class=\"sf-stroke-primary\" x1=\"" +
                  x1.to_string() +
                  "\" y1=\"" +
                  y1.to_string() +
                  "\" x2=\"" +
                  x2.to_string() +
                  "\" y2=\"" +
                  y2.to_string() +
                  "\" stroke-width=\"2\" stroke-dasharray=\"5 3\" marker-end=\"" +
                  m_primary +
                  "\"/></g>",
                )
              }
              None => ()
            }
          NonUpgradableBoundary(_) | UnsupportedTarget(_) => {
            let x2 = wall_x - 10
            sb.write_string(
              "<g data-sf-id=\"barred:" +
              escape_xml_str(r.id) +
              "\" data-sf-kind=\"barred_boundary\"><line class=\"sf-stroke-warning\" x1=\"" +
              x1.to_string() +
              "\" y1=\"" +
              y1.to_string() +
              "\" x2=\"" +
              x2.to_string() +
              "\" y2=\"" +
              y1.to_string() +
              "\" stroke-width=\"2\" stroke-dasharray=\"4 3\"/><line class=\"sf-stroke-warning\" x1=\"" +
              x2.to_string() +
              "\" y1=\"" +
              (y1 - 12).to_string() +
              "\" x2=\"" +
              x2.to_string() +
              "\" y2=\"" +
              (y1 + 12).to_string() +
              "\" stroke-width=\"3\"/></g>",
            )
          }
        }
      }
      None => ()
    }
  }

  // Draw claim row cards
  for r in sorted_rows {
    match row_pos.get(r.id) {
      Some((bx, by, bw, bh)) => {
        let (kind, fstyle, s_cls) = match r.disposition {
          PrimaryLane(_) => ("assurance_row_primary", "single", "sf-stroke-border")
          NonUpgradableBoundary(_) => ("assurance_row_non_upgradable", "hatched", "sf-stroke-warning")
          UnsupportedTarget(_) => ("assurance_row_unsupported", "hatched", "sf-stroke-warning")
        }
        let pad = if fstyle == "hatched" { 36 } else { 28 }
        let tl = wrap_text_lines(math_unicode(r.claim_id + ": " + r.label), max_int(14, (bw - pad) / 9))
        let sl = wrap_text_lines(math_unicode(assurance_row_sublabel(r)), max_int(14, (bw - pad) / 8))
        emit_box_card(sb, p_hatch, r.id, kind, fstyle, s_cls, 4, bx, by, bw, bh, tl, sl, 13)
        if target_elem_id == Some(r.id) {
          anchor = Some((bx + bw / 2, by + bh))
        }
      }
      None => ()
    }
  }

  // Draw lane cards
  for ln in ad.lanes {
    match lane_pos.get(ln.0.label()) {
      Some((bx, by, bw, bh)) => {
        let lid = "lane:" + ln.0.label()
        let tl = wrap_text_lines(ln.0.label(), max_int(12, (bw - 28) / 9))
        let sl = wrap_text_lines(math_unicode(ln.1), max_int(12, (bw - 28) / 8))
        emit_box_card(sb, p_hatch, lid, "assurance_lane", "single", "sf-stroke-primary", 4, bx, by, bw, bh, tl, sl, 13)
      }
      None => ()
    }
  }

  let mut cur_y = wall_bot + 16
  for dep in ad.dependencies {
    let lines = wrap_text_lines(
      "Poset Monotonicity: " + math_unicode(dep.label),
      max_int(20, (final_w - 56) / 8),
    )
    emit_wrapped_text_elem(sb, "sf-mono sf-muted", 24, cur_y + 12, 18, 12, false, "", "", lines)
    cur_y = cur_y + lines.length() * 18 + 8
  }

  {
    width: final_w,
    height: cur_y + 12,
    body_svg: sb.to_string(),
    target_anchor: anchor,
    cross_band_target: false,
  }
}

///|
/// Width-budgeted dual-mode Silverfire SVG renderer:
/// - `width_budget = 0`: unconstrained native desktop layout
/// - `width_budget > 420`: horizontal band wrapping with continuation chips & repeated state rails
/// - `0 < width_budget <= 420`: vertical top-to-bottom mobile flow (1:1 scale, `>= 12px` text)
/// - `instance_prefix`: explicit caller-provided per-mount prefix combined injectively with `diagram_id`
/// - `inline_mode = true`: zero `<style>`, zero `style=`, CSS-variable styled `.sf-*` classes, `data-sf-reflow="1"`
/// - `inline_mode = false`: self-contained standalone `.svg` with `#<svg_id>` scoped Midnight/Vellum `<style>`
pub fn render_svg_ex(
  diagram : ValidatedDiagram,
  theme : Theme,
  overlays? : Array[CounterfactualOverlay] = [],
  show_counterfactual_id? : String? = None,
  width_budget? : Int = 0,
  instance_prefix? : String = "",
  inline_mode? : Bool = false,
) -> String {
  let pal = palette_for(theme)
  let binding = diagram.binding()
  let active_ov = find_overlay_verified(diagram, overlays, show_counterfactual_id)
  let active_cf_id : String? = match active_ov {
    Some(ov) => Some(ov.id)
    None => None
  }
  let svg_id = build_svg_root_id(
    binding.diagram_id,
    theme,
    instance_prefix,
    active_cf_id,
    inline_mode,
  )
  let title_id = svg_id + "-title"
  let desc_id = svg_id + "-desc"
  let m_error = svg_id + "-arr-error"

  let title_disp = math_unicode(binding.title)
  let sub_disp = math_unicode(binding.domain + " | " + binding.subtitle)
  let target_elem_id : String? = match active_ov {
    Some(ov) => Some(ov.target_element_id)
    None => None
  }
  let target_err_code : String? = match active_ov {
    Some(ov) => Some(ov.error_witness.code())
    None => None
  }

  // Preliminary width estimate for header wrapping when `width_budget == 0`
  let probe_w = if width_budget > 0 {
    width_budget
  } else {
    let base_lay = layout_diagram(diagram)
    max_int(base_lay.width, 640)
  }
  let hdr_sb = StringBuilder()
  let content_top = render_header_into(hdr_sb, title_disp, sub_disp, probe_w)

  let body : RenderedBody = match diagram {
    String(vs) =>
      if width_budget > 0 && width_budget <= 420 {
        render_smc_vertical(vs, svg_id, width_budget, content_top, target_elem_id)
      } else {
        render_smc_banded(vs, svg_id, width_budget, content_top, target_elem_id, target_err_code)
      }
    Commutative(vc) =>
      if width_budget > 0 && width_budget <= 420 {
        render_comm_vertical(vc, svg_id, width_budget, content_top, target_elem_id)
      } else {
        render_comm_grid(vc, svg_id, width_budget, content_top, target_elem_id)
      }
    Functor(vf) =>
      render_functor_responsive(vf, svg_id, width_budget, content_top, target_elem_id)
    Assurance(va) =>
      render_assurance_responsive(va, svg_id, width_budget, content_top, target_elem_id)
  }

  // Re-render header if unconstrained final width differs from probe_w so it never clips
  let final_w = if width_budget > 0 {
    width_budget
  } else {
    max_int(probe_w, body.width)
  }
  let final_hdr_sb = StringBuilder()
  let _ = render_header_into(final_hdr_sb, title_disp, sub_disp, final_w)

  // Counterfactual rejection card (wrapped strictly inside `final_w - 40` at >= 12px)
  let cf_sb = StringBuilder()
  let mut final_h = body.height
  match active_ov {
    Some(ov) => {
      let card_x = 20
      let card_w = max_int(180, final_w - 40)
      let target_prefix = if body.cross_band_target {
        "Target: " + ov.target_element_id + " — "
      } else {
        ""
      }
      let hdr_txt = target_prefix +
        "REJECTED COUNTERFACTUAL [" +
        ov.error_witness.code() +
        "]: " +
        math_unicode(ov.label)
      let det_txt = math_unicode(ov.error_witness.message())
      let h_lines = wrap_text_lines(hdr_txt, max_int(14, (card_w - 28) / 8))
      let d_lines = wrap_text_lines(det_txt, max_int(14, (card_w - 28) / 8))
      let card_h = 22 + h_lines.length() * 17 + 8 + d_lines.length() * 17 + 10
      let card_y = body.height + (if body.cross_band_target { 16 } else { 24 })
      let (tx, ty) = match body.target_anchor {
        Some(pt) => pt
        None => (final_w / 2, max_int(content_top, body.height - 20))
      }
      cf_sb.write_string(
        "<g class=\"sf-interactive\" data-sf-id=\"" +
        escape_xml_str(ov.id) +
        "\" data-sf-kind=\"counterfactual\" data-cat-id=\"" +
        escape_xml_str(ov.id) +
        "\" data-cat-kind=\"counterfactual\" data-cat-frame=\"dashed-error\" data-cat-error=\"" +
        escape_xml_str(ov.error_witness.code()) +
        "\">",
      )
      // V1: Suppress diagonal connector across multi-band/multi-stage reflow layouts
      // so no dashed line ever slashes across unrelated bands or boxes!
      if !body.cross_band_target {
        cf_sb.write_string(
          "<path class=\"sf-fill-none sf-stroke-error\" d=\"M " +
          tx.to_string() +
          " " +
          ty.to_string() +
          " L " +
          (card_x + card_w / 2).to_string() +
          " " +
          card_y.to_string() +
          "\" stroke-width=\"2.5\" stroke-dasharray=\"6 4\" marker-end=\"url(#" +
          m_error +
          ")\"/>",
        )
      }
      cf_sb.write_string(
        "<rect data-sf-box=\"" +
        escape_xml_str(ov.id) +
        "\" class=\"sf-box sf-stroke-error\" x=\"" +
        card_x.to_string() +
        "\" y=\"" +
        card_y.to_string() +
        "\" width=\"" +
        card_w.to_string() +
        "\" height=\"" +
        card_h.to_string() +
        "\" rx=\"6\" stroke-width=\"2\" stroke-dasharray=\"6 3\"/>",
      )
      emit_wrapped_text_elem(
        cf_sb,
        "sf-mono sf-text-error",
        card_x + 14,
        card_y + 22,
        17,
        12,
        true,
        "",
        ov.id,
        h_lines,
      )
      emit_wrapped_text_elem(
        cf_sb,
        "sf-sans sf-text",
        card_x + 14,
        card_y + 22 + h_lines.length() * 17 + 8,
        17,
        12,
        false,
        "",
        ov.id,
        d_lines,
      )
      cf_sb.write_string("</g>")
      final_h = card_y + card_h + 20
    }
    None => ()
  }

  let has_err = match active_ov {
    Some(_) => true
    None => false
  }
  let reflow_attr = if inline_mode { " data-sf-reflow=\"1\"" } else { "" }

  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" id=\"" +
    svg_id +
    "\" role=\"img\" viewBox=\"0 0 " +
    final_w.to_string() +
    " " +
    final_h.to_string() +
    "\" width=\"" +
    final_w.to_string() +
    "\" height=\"" +
    final_h.to_string() +
    "\" aria-labelledby=\"" +
    title_id +
    "\" aria-describedby=\"" +
    desc_id +
    "\" data-cat-schema=\"silverfire.cat.v1\" data-cat-id=\"" +
    escape_xml_str(binding.diagram_id) +
    "\" data-cat-kind=\"" +
    diagram.kind_label() +
    "\" data-cat-theme=\"" +
    theme.label() +
    "\" data-cat-digest=\"" +
    diagram.semantic_digest().to_hex() +
    "\" data-sf-budget=\"" +
    width_budget.to_string() +
    "\"" +
    reflow_attr +
    ">",
  )
  sb.write_string(
    "<title id=\"" + title_id + "\">" + escape_xml_str(title_disp) + "</title>",
  )
  sb.write_string(
    "<desc id=\"" +
    desc_id +
    "\">" +
    escape_xml_str(
      sub_disp + " | Digest: " + diagram.semantic_digest().to_hex(),
    ) +
    "</desc>",
  )

  if !inline_mode {
    emit_scoped_standalone_style(sb, svg_id, pal, has_err)
  }
  emit_semantic_defs(sb, svg_id, has_err)

  // Background surface card
  sb.write_string(
    "<rect class=\"sf-bg\" x=\"0\" y=\"0\" width=\"" +
    final_w.to_string() +
    "\" height=\"" +
    final_h.to_string() +
    "\" rx=\"12\"/>",
  )
  sb.write_string(
    "<rect class=\"sf-surface\" x=\"8\" y=\"8\" width=\"" +
    (final_w - 16).to_string() +
    "\" height=\"" +
    (final_h - 16).to_string() +
    "\" rx=\"10\" stroke-width=\"1\"/>",
  )

  sb.write_string(final_hdr_sb.to_string())
  sb.write_string(body.body_svg)
  sb.write_string(cf_sb.to_string())
  sb.write_string("</svg>")
  sb.to_string()
}

///|
/// Find a counterfactual overlay by ID AND verify its `base_semantic_digest`
/// matches `diagram.semantic_digest()` (`Audit SF-CAT-20`). Foreign overlays are ignored!
fn find_overlay_verified(
  diagram : ValidatedDiagram,
  overlays : Array[CounterfactualOverlay],
  target_id : String?,
) -> CounterfactualOverlay? {
  match target_id {
    None => None
    Some(id) => {
      if id == "" {
        return None
      }
      for ov in overlays {
        if ov.id == id {
          match validate_counterfactual_overlay(diagram, ov) {
            Ok(_) => return Some(ov)
            Err(_) => return None
          }
        }
      }
      None
    }
  }
}
