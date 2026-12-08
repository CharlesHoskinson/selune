///|
pub const MAX_EVENT_CURVE_POINTS : Int = 64

///|
pub const MAX_TRACK_CURVE_POINTS : Int = 1024

///|
fn parse_curve_kind_name(name : String) -> @score.CurveKind {
  match name {
    "hold" => @score.CurveKind::Hold
    "exp" | "exponential" => @score.CurveKind::Exp
    "smooth" | "smoothstep" => @score.CurveKind::Smoothstep
    "cubic" | "hermite" => @score.CurveKind::CubicHermite
    _ => @score.CurveKind::Linear
  }
}

///|
fn extract_named_or_pos_args(
  arg_list : CstNode,
) -> (Array[CstNode], Map[String, CstNode]) {
  let pos : Array[CstNode] = []
  let named : Map[String, CstNode] = Map([])
  for el in arg_list.children {
    match el {
      Node(arg_nd) if arg_nd.kind == Arg =>
        match first_node_of_kind(arg_nd, NamedArg) {
          Some(na) =>
            match first_token_of_kind(na, Ident) {
              Some(k_tok) =>
                for nel in na.children {
                  match nel {
                    Node(val_nd) => {
                      named[k_tok.text] = val_nd
                      break
                    }
                    _ => ()
                  }
                }
              None => ()
            }
          None =>
            for ael in arg_nd.children {
              match ael {
                Node(val_nd) => {
                  pos.push(val_nd)
                  break
                }
                _ => ()
              }
            }
        }
      _ => ()
    }
  }
  (pos, named)
}

///|
fn node_to_double(node : CstNode) -> Double? {
  match extract_literal_token(node) {
    Some(tok) if tok.kind == Number => parse_double_str(tok.text)
    _ => None
  }
}

///|
fn node_to_string(node : CstNode) -> String? {
  match extract_literal_token(node) {
    Some(tok) if tok.kind == StringLit => Some(unquote_string(tok.text))
    Some(tok) if tok.kind == Ident => Some(tok.text)
    _ => None
  }
}

///|
fn signal_wave_from_name(name : String) -> SignalWave? {
  match name {
    "sine" => Some(SigSine)
    "tri" | "triangle" => Some(SigTri)
    "saw" | "sawtooth" => Some(SigSaw)
    "cosine" | "cos" => Some(SigCosine)
    "perlin" => Some(SigPerlin)
    "perlin2" => Some(SigPerlin2)
    "rand" => Some(SigRand)
    _ => None
  }
}

///|
pub fn parse_signal_expr(
  node : CstNode,
  default_seed : UInt64,
  diags : Array[Diagnostic],
) -> SignalExpr? {
  // Unwrap single-child Arg if passed directly
  let target = if node.kind == Arg {
    let mut inner = node
    for el in node.children {
      match el {
        Node(ch) => {
          inner = ch
          break
        }
        _ => ()
      }
    }
    inner
  } else {
    node
  }
  if target.kind == Literal {
    match node_to_double(target) {
      Some(v) => return Some(Const(v))
      None => return None
    }
  }
  // Collect head + method chain
  let mut head_name = ""
  let mut head_args : CstNode? = None
  let methods : Array[CstNode] = []
  if target.kind == IdentRef {
    match first_token_of_kind(target, Ident) {
      Some(t) => head_name = t.text
      None => return None
    }
  } else if target.kind == CallExpr {
    match first_token_of_kind(target, Ident) {
      Some(t) => head_name = t.text
      None => return None
    }
    head_args = first_node_of_kind(target, ArgList)
  } else if target.kind == ExprChain {
    let mut got_head = false
    for el in target.children {
      match el {
        Node(ch) if !got_head && ch.kind == IdentRef => {
          match first_token_of_kind(ch, Ident) {
            Some(t) => head_name = t.text
            None => ()
          }
          got_head = true
        }
        Node(ch) if !got_head && ch.kind == CallExpr => {
          match first_token_of_kind(ch, Ident) {
            Some(t) => head_name = t.text
            None => ()
          }
          head_args = first_node_of_kind(ch, ArgList)
          got_head = true
        }
        Node(ch) if ch.kind == MethodCall => methods.push(ch)
        _ => ()
      }
    }
  } else {
    return None
  }
  if head_name == "ramp" {
    let mut from_v = 0.0
    let mut to_v = 1.0
    let mut bars_v = 4.0
    let mut curve_k = @score.CurveKind::Linear
    match head_args {
      Some(al) => {
        let (pos, named) = extract_named_or_pos_args(al)
        if pos.length() >= 1 {
          match node_to_double(pos[0]) {
            Some(v) => from_v = v
            None => ()
          }
        }
        if pos.length() >= 2 {
          match node_to_double(pos[1]) {
            Some(v) => to_v = v
            None => ()
          }
        }
        if pos.length() >= 3 {
          match node_to_double(pos[2]) {
            Some(v) => bars_v = v
            None => ()
          }
        }
        match named.get("from") {
          Some(nd) =>
            match node_to_double(nd) {
              Some(v) => from_v = v
              None => ()
            }
          None => ()
        }
        match named.get("to") {
          Some(nd) =>
            match node_to_double(nd) {
              Some(v) => to_v = v
              None => ()
            }
          None => ()
        }
        match named.get("bars") {
          Some(nd) =>
            match node_to_double(nd) {
              Some(v) => bars_v = v
              None => ()
            }
          None => ()
        }
        match named.get("curve") {
          Some(nd) =>
            match node_to_string(nd) {
              Some(s) => curve_k = parse_curve_kind_name(s)
              None => ()
            }
          None => ()
        }
      }
      None => ()
    }
    if bars_v <= 0.0 || !@score.is_finite(bars_v) {
      diags.push({
        code: InvalidSignalRange,
        severity: Error,
        message: "Signal ramp() requires positive finite bars, got " +
        bars_v.to_string() +
        ".",
        primary_span: target.span,
        secondary_spans: [],
        notes: ["Provide bars > 0, e.g. ramp(280, 620, bars: 8)."],
        fixes: [],
      })
    }
    if curve_k == @score.CurveKind::Exp && (from_v <= 0.0 || to_v <= 0.0) {
      diags.push({
        code: InvalidSignalRange,
        severity: Error,
        message: "Exponential ramp requires strictly positive endpoints (from > 0, to > 0).",
        primary_span: target.span,
        secondary_spans: [],
        notes: ["Use curve: \"linear\" or raise endpoints above 0."],
        fixes: [],
      })
    }
    return Some(
      Ramp(from=from_v, to=to_v, bars=bars_v, curve=curve_k, span=target.span),
    )
  }
  if head_name == "env" {
    let points : Array[(Double, Double)] = []
    let mut curve_k = @score.CurveKind::Linear
    match head_args {
      Some(al) => {
        let (pos, named) = extract_named_or_pos_args(al)
        if pos.length() >= 1 && pos[0].kind == ArrayLit {
          for el in pos[0].children {
            match el {
              Node(pair_nd) if pair_nd.kind == ParenExpr => {
                let nums : Array[Double] = []
                for pel in pair_nd.children {
                  match pel {
                    Node(n_nd) =>
                      match node_to_double(n_nd) {
                        Some(v) => nums.push(v)
                        None => ()
                      }
                    _ => ()
                  }
                }
                if nums.length() >= 2 {
                  points.push((nums[0], nums[1]))
                }
              }
              _ => ()
            }
          }
        }
        match named.get("curve") {
          Some(nd) =>
            match node_to_string(nd) {
              Some(s) => curve_k = parse_curve_kind_name(s)
              None => ()
            }
          None => ()
        }
      }
      None => ()
    }
    if points.length() == 0 {
      diags.push({
        code: InvalidSignalRange,
        severity: Error,
        message: "Signal env() requires at least one (bar, value) breakpoint pair.",
        primary_span: target.span,
        secondary_spans: [],
        notes: ["Example: env([(0, 400), (4, 3200), (8, 800)], curve: \"smooth\")"],
        fixes: [],
      })
    }
    return Some(Env(points~, curve=curve_k, span=target.span))
  }
  let wave_kind = match signal_wave_from_name(head_name) {
    Some(wk) => wk
    None => return None
  }
  let mut rate = 1.0
  let mut lo = 0.0
  let mut hi = 1.0
  let mut is_exp = false
  let mut phase = 0.0
  let mut loop_bars = 4.0
  let mut seed = default_seed
  match head_args {
    Some(al) => {
      let (pos, named) = extract_named_or_pos_args(al)
      if wave_kind == SigPerlin2 && pos.length() >= 1 {
        match node_to_double(pos[0]) {
          Some(v) if v > 0.0 => loop_bars = v
          _ => ()
        }
      }
      match named.get("bars") {
        Some(nd) =>
          match node_to_double(nd) {
            Some(v) if v > 0.0 => loop_bars = v
            _ => ()
          }
        None => ()
      }
      match named.get("seed") {
        Some(nd) =>
          match node_to_double(nd) {
            Some(v) => seed = v.to_int64().reinterpret_as_uint64()
            None => ()
          }
        None => ()
      }
    }
    None => ()
  }
  for m in methods {
    let m_tok = match first_token_of_kind(m, Ident) {
      Some(t) => t
      None => continue
    }
    let (pos, _) = match first_node_of_kind(m, ArgList) {
      Some(al) => extract_named_or_pos_args(al)
      None => ([], Map([]))
    }
    match m_tok.text {
      "slow" =>
        if pos.length() >= 1 {
          match node_to_double(pos[0]) {
            Some(v) if v > 0.0 => rate = rate / v
            _ =>
              diags.push({
                code: InvalidSignalRange,
                severity: Error,
                message: "Signal .slow() requires a positive factor.",
                primary_span: m.span,
                secondary_spans: [],
                notes: [],
                fixes: [],
              })
          }
        }
      "fast" =>
        if pos.length() >= 1 {
          match node_to_double(pos[0]) {
            Some(v) if v > 0.0 => rate = rate * v
            _ =>
              diags.push({
                code: InvalidSignalRange,
                severity: Error,
                message: "Signal .fast() requires a positive factor.",
                primary_span: m.span,
                secondary_spans: [],
                notes: [],
                fixes: [],
              })
          }
        }
      "phase" =>
        if pos.length() >= 1 {
          match node_to_double(pos[0]) {
            Some(v) => phase = v
            None => ()
          }
        }
      "range" =>
        if pos.length() >= 2 {
          match (node_to_double(pos[0]), node_to_double(pos[1])) {
            (Some(a), Some(b)) =>
              if !@score.is_finite(a) || !@score.is_finite(b) {
                diags.push({
                  code: InvalidSignalRange,
                  severity: Error,
                  message: "Signal .range() requires finite bounds.",
                  primary_span: m.span,
                  secondary_spans: [],
                  notes: [],
                  fixes: [],
                })
              } else {
                lo = a
                hi = b
                is_exp = false
              }
            _ =>
              diags.push({
                code: InvalidSignalRange,
                severity: Error,
                message: "Signal .range(lo, hi) expects two numeric bounds.",
                primary_span: m.span,
                secondary_spans: [],
                notes: [],
                fixes: [],
              })
          }
        }
      "rangex" =>
        if pos.length() >= 2 {
          match (node_to_double(pos[0]), node_to_double(pos[1])) {
            (Some(a), Some(b)) =>
              if a <= 0.0 || b <= 0.0 || !@score.is_finite(a) || !@score.is_finite(b) {
                let lo_span = pos[0].span
                diags.push({
                  code: InvalidSignalRange,
                  severity: Error,
                  message: "Signal .rangex(lo, hi) requires strictly positive bounds (lo > 0 and hi > 0), got (" +
                  a.to_string() +
                  ", " +
                  b.to_string() +
                  ").",
                  primary_span: m.span,
                  secondary_spans: [
                    { span: lo_span, label: "non-positive exponential bound" },
                  ],
                  notes: [
                    "Exponential scaling computes lo * (hi / lo)^x and is undefined for lo <= 0.",
                  ],
                  fixes: [
                    {
                      title: "Raise lower bound to 20.0",
                      applicability: MachineApplicable,
                      edits: [{ span: lo_span, replacement: "20.0" }],
                    },
                  ],
                })
              } else {
                lo = a
                hi = b
                is_exp = true
              }
            _ =>
              diags.push({
                code: InvalidSignalRange,
                severity: Error,
                message: "Signal .rangex(lo, hi) expects two positive numbers.",
                primary_span: m.span,
                secondary_spans: [],
                notes: [],
                fixes: [],
              })
          }
        }
      _ => ()
    }
  }
  Some(
    Wave(
      kind=wave_kind,
      rate~,
      lo~,
      hi~,
      is_exp~,
      phase~,
      loop_bars~,
      seed~,
      span=target.span,
    ),
  )
}

///|
fn build_wave_pat(
  kind : SignalWave,
  rate : Double,
  lo : Double,
  hi : Double,
  is_exp : Bool,
  phase : Double,
  loop_bars : Double,
  seed : UInt64,
) -> @time.Pat[Double] {
  let base : @time.Pat[Double] = match kind {
    SigSine => @music.sig_sine()
    SigTri => @music.sig_tri()
    SigSaw => @music.sig_saw()
    SigCosine => @music.sig_cosine()
    SigPerlin => @music.sig_perlin(seed~)
    SigPerlin2 => @music.sig_perlin2_loop(loop_bars, seed~)
    SigRand => @music.sig_rand(seed~)
  }
  let rate_rat = @time.Rat::from_double(rate) catch { _ => @time.Rat::one() }
  let phase_rat = @time.Rat::from_double(phase) catch { _ => @time.Rat::zero() }
  let timed = base.fast(rate_rat).early(phase_rat)
  if is_exp && lo > 0.0 && hi > 0.0 {
    @music.rangex(timed, lo, hi) catch {
      _ => @music.range(timed, lo, hi)
    }
  } else {
    @music.range(timed, lo, hi)
  }
}

///|
pub fn eval_signal_at_bar(expr : SignalExpr, bar_pos : Double) -> Double {
  match expr {
    Const(v) => v
    Ramp(from~, to~, bars~, curve~, ..) => {
      let dur = if bars > 0.0 { bars } else { 1.0 }
      let t = if bar_pos <= 0.0 {
        0.0
      } else if bar_pos >= dur {
        1.0
      } else {
        bar_pos / dur
      }
      let ac = @score.make_auto_curve("tmp", [(0.0, from), (1.0, to)], curve~)
      @score.eval_auto_curve(ac, t)
    }
    Env(points~, curve~, ..) =>
      if points.length() == 0 {
        0.0
      } else {
        let ac = @score.make_auto_curve("tmp", points, curve~)
        @score.eval_auto_curve(ac, bar_pos)
      }
    Wave(kind~, rate~, lo~, hi~, is_exp~, phase~, loop_bars~, seed~, ..) => {
      let pat = build_wave_pat(
        kind, rate, lo, hi, is_exp, phase, loop_bars, seed,
      )
      let t0 = @time.Rat::from_double(bar_pos) catch { _ => @time.Rat::zero() }
      let dt = @time.Rat::of_int(1, 64) catch { _ => @time.Rat::one() }
      let haps = pat.query(@time.Span::new(t0, t0 + dt))
      if haps.length() > 0 {
        haps[0].value
      } else {
        (lo + hi) * 0.5
      }
    }
  }
}

///|
pub fn sample_signal_to_auto_curve(
  target_param : String,
  expr : SignalExpr,
  total_bars : Int,
  fuel : FuelMeter,
  points_per_bar? : Int = 8,
  max_points? : Int = MAX_TRACK_CURVE_POINTS,
) -> @score.AutoCurve raise FuelError {
  let bars = if total_bars < 1 { 1 } else { total_bars }
  let cap = if max_points < 2 {
    2
  } else if max_points > @score.MAX_BREAKPOINTS {
    @score.MAX_BREAKPOINTS
  } else {
    max_points
  }
  match expr {
    Const(v) => {
      fuel.consume(1, TextSpan::new(0, 0))
      @score.make_auto_curve(target_param, [(0.0, v), (bars.to_double(), v)])
    }
    Ramp(from~, to~, bars=rbars, curve~, span~) => {
      fuel.consume(2, span)
      let end_b = if rbars > 0.0 { rbars } else { bars.to_double() }
      let pts : Array[(Double, Double)] = [(0.0, from), (end_b, to)]
      if end_b < bars.to_double() {
        pts.push((bars.to_double(), to))
      }
      @score.make_auto_curve(target_param, pts, curve~)
    }
    Env(points~, curve~, span~) => {
      let clean : Array[(Double, Double)] = []
      let mut prev_t = -1.0
      for pt in points {
        fuel.consume(1, span)
        if clean.length() >= cap {
          break
        }
        let t = if pt.0 < 0.0 { 0.0 } else { pt.0 }
        let mono_t = if t <= prev_t { prev_t + 0.001 } else { t }
        clean.push((mono_t, pt.1))
        prev_t = mono_t
      }
      if clean.length() == 0 {
        clean.push((0.0, 0.0))
      }
      @score.make_auto_curve(target_param, clean, curve~)
    }
    Wave(kind~, rate~, lo~, hi~, is_exp~, phase~, loop_bars~, seed~, span~) => {
      let pat = build_wave_pat(
        kind, rate, lo, hi, is_exp, phase, loop_bars, seed,
      )
      let raw_n = bars * (if points_per_bar < 1 { 1 } else { points_per_bar })
      let n = if raw_n + 1 > cap { cap - 1 } else if raw_n < 2 { 2 } else { raw_n }
      let total_d = bars.to_double()
      let pts : Array[(Double, Double)] = []
      let dt = @time.Rat::of_int(1, 256) catch { _ => @time.Rat::one() }
      for i = 0; i <= n; i = i + 1 {
        fuel.consume(1, span)
        let t_bar = total_d * i.to_double() / n.to_double()
        let t_rat = @time.Rat::from_double(t_bar) catch { _ => @time.Rat::zero() }
        let haps = pat.query(@time.Span::new(t_rat, t_rat + dt))
        let val = if haps.length() > 0 { haps[0].value } else { (lo + hi) * 0.5 }
        pts.push((t_bar, val))
      }
      @score.make_auto_curve(target_param, pts, curve=@score.CurveKind::Linear)
    }
  }
}

///|
pub fn sample_signal_for_event(
  target_param : String,
  expr : SignalExpr,
  bar_start : Double,
  bar_end : Double,
  fuel : FuelMeter,
) -> @score.AutoCurve raise FuelError {
  let dur = if bar_end > bar_start { bar_end - bar_start } else { 0.25 }
  let steps = 8
  let pts : Array[(Double, Double)] = []
  let sp = match expr {
    Const(_) => TextSpan::new(0, 0)
    Wave(span~, ..) | Ramp(span~, ..) | Env(span~, ..) => span
  }
  for i = 0; i <= steps && i < MAX_EVENT_CURVE_POINTS; i = i + 1 {
    fuel.consume(1, sp)
    let t = bar_start + dur * i.to_double() / steps.to_double()
    pts.push((t, eval_signal_at_bar(expr, t)))
  }
  @score.make_auto_curve(target_param, pts, curve=@score.Linear)
}
