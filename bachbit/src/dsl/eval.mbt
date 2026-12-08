///|
fn unquote_string(raw : String) -> String {
  if raw.length() < 2 {
    return raw
  }
  let first = raw[0].to_int()
  let last = raw[raw.length() - 1].to_int()
  let end_i = if last == first { raw.length() - 1 } else { raw.length() }
  let buf = StringBuilder()
  let mut i = 1
  while i < end_i {
    let c = raw[i].to_int()
    if c == 92 && i + 1 < end_i {
      let next = raw[i + 1].to_int()
      match next {
        110 => buf.write_char('\n')
        116 => buf.write_char('\t')
        114 => buf.write_char('\r')
        34 => buf.write_char('"')
        39 => buf.write_char('\'')
        92 => buf.write_char('\\')
        _ => buf.write_string(raw.unsafe_substring(start=i + 1, end=i + 2))
      }
      i = i + 2
    } else {
      buf.write_string(raw.unsafe_substring(start=i, end=i + 1))
      i = i + 1
    }
  }
  buf.to_string()
}

///|
fn first_token_of_kind(node : CstNode, kind : TokenKind) -> CstToken? {
  for el in node.children {
    match el {
      Tok(t) if t.kind == kind => return Some(t)
      _ => ()
    }
  }
  None
}

///|
fn first_node_of_kind(node : CstNode, kind : NodeKind) -> CstNode? {
  for el in node.children {
    match el {
      Node(nd) if nd.kind == kind => return Some(nd)
      _ => ()
    }
  }
  None
}

///|
fn extract_literal_token(node : CstNode) -> CstToken? {
  for el in node.children {
    match el {
      Tok(t) if !is_trivia(t.kind) => return Some(t)
      Node(child) if child.kind == Literal || child.kind == IdentRef =>
        return extract_literal_token(child)
      _ => ()
    }
  }
  None
}

///|
fn extract_args_from_arglist(
  arg_list : CstNode,
) -> (Array[ControlArg], Array[TextSpan], Array[CstNode]) {
  let args : Array[ControlArg] = []
  let arg_spans : Array[TextSpan] = []
  let raw_nodes : Array[CstNode] = []
  for el in arg_list.children {
    match el {
      Node(arg_node) if arg_node.kind == Arg => {
        raw_nodes.push(arg_node)
        match first_node_of_kind(arg_node, CallExpr) {
          Some(call_nd) =>
            match first_token_of_kind(call_nd, Ident) {
              Some(id_tok) => {
                args.push(Ident(id_tok.text))
                arg_spans.push(call_nd.span)
              }
              None => ()
            }
          None =>
            match extract_literal_token(arg_node) {
              Some(tok) =>
                match tok.kind {
                  Number =>
                    match parse_double_str(tok.text) {
                      Some(v) => {
                        args.push(Num(v))
                        arg_spans.push(tok.span)
                      }
                      None => {
                        args.push(Ident(tok.text))
                        arg_spans.push(tok.span)
                      }
                    }
                  StringLit => {
                    args.push(Str(unquote_string(tok.text)))
                    arg_spans.push(tok.span)
                  }
                  Ident => {
                    args.push(Ident(tok.text))
                    arg_spans.push(tok.span)
                  }
                  _ => ()
                }
              None => ()
            }
        }
      }
      _ => ()
    }
  }
  (args, arg_spans, raw_nodes)
}

///|
fn eval_master_block(
  node : CstNode,
  cur : MasterConfig,
  fuel : FuelMeter,
  diags : Array[Diagnostic],
) -> MasterConfig raise FuelError {
  fuel.consume(1, node.span)
  let mut ceiling_db = cur.ceiling_db
  let mut drive = cur.drive
  let mut gain = cur.gain
  let mut limiter = cur.limiter
  for el in node.children {
    match el {
      Node(entry) if entry.kind == MasterEntry => {
        fuel.consume(1, entry.span)
        match (first_token_of_kind(entry, Ident), first_node_of_kind(entry, Literal)) {
          (Some(key_tok), Some(lit_nd)) =>
            match extract_literal_token(lit_nd) {
              Some(val_tok) =>
                if key_tok.text == "ceiling" || key_tok.text == "ceiling_db" {
                  match parse_double_str(val_tok.text) {
                    Some(v) if v >= -24.0 && v <= 0.0 => ceiling_db = v
                    Some(v) => {
                      let cl = if v < -24.0 { -24.0 } else { 0.0 }
                      diags.push({
                        code: ControlOutOfRange,
                        severity: Error,
                        message: "Master ceiling " +
                        v.to_string() +
                        " dB must be in [-24.0, 0.0].",
                        primary_span: val_tok.span,
                        secondary_spans: [{ span: key_tok.span, label: "master ceiling" }],
                        notes: [],
                        fixes: [
                          {
                            title: "Clamp ceiling to " + cl.to_string(),
                            applicability: MachineApplicable,
                            edits: [{ span: val_tok.span, replacement: cl.to_string() }],
                          },
                        ],
                      })
                    }
                    None =>
                      diags.push({
                        code: InvalidArgument,
                        severity: Error,
                        message: "Master ceiling expects a numeric dB value.",
                        primary_span: val_tok.span,
                        secondary_spans: [],
                        notes: [],
                        fixes: [],
                      })
                  }
                } else if key_tok.text == "drive" {
                  match parse_double_str(val_tok.text) {
                    Some(v) if v >= 0.0 && v <= 4.0 => drive = v
                    Some(v) => {
                      let cl = if v < 0.0 { 0.0 } else { 4.0 }
                      diags.push({
                        code: ControlOutOfRange,
                        severity: Error,
                        message: "Master drive " +
                        v.to_string() +
                        " must be in [0.0, 4.0].",
                        primary_span: val_tok.span,
                        secondary_spans: [{ span: key_tok.span, label: "master drive" }],
                        notes: [],
                        fixes: [
                          {
                            title: "Clamp drive to " + cl.to_string(),
                            applicability: MachineApplicable,
                            edits: [{ span: val_tok.span, replacement: cl.to_string() }],
                          },
                        ],
                      })
                    }
                    None =>
                      diags.push({
                        code: InvalidArgument,
                        severity: Error,
                        message: "Master drive expects a numeric value.",
                        primary_span: val_tok.span,
                        secondary_spans: [],
                        notes: [],
                        fixes: [],
                      })
                  }
                } else if key_tok.text == "gain" {
                  match parse_double_str(val_tok.text) {
                    Some(v) if v >= 0.0 && v <= 4.0 => gain = v
                    _ =>
                      diags.push({
                        code: ControlOutOfRange,
                        severity: Error,
                        message: "Master gain must be in [0.0, 4.0].",
                        primary_span: val_tok.span,
                        secondary_spans: [],
                        notes: [],
                        fixes: [],
                      })
                  }
                } else if key_tok.text == "limiter" {
                  limiter = if val_tok.kind == StringLit {
                    unquote_string(val_tok.text)
                  } else {
                    val_tok.text
                  }
                } else {
                  diags.push({
                    code: UnknownDirective,
                    severity: Error,
                    message: "Unknown master property '" + key_tok.text + "'.",
                    primary_span: key_tok.span,
                    secondary_spans: [],
                    notes: ["Valid master properties: ceiling, drive, gain, limiter."],
                    fixes: [],
                  })
                }
              None => ()
            }
          _ => ()
        }
      }
      _ => ()
    }
  }
  { ceiling_db, drive, gain, limiter }
}

///|
fn eval_header_directive(
  node : CstNode,
  cur : SongHeader,
  fuel : FuelMeter,
  diags : Array[Diagnostic],
) -> SongHeader raise FuelError {
  fuel.consume(1, node.span)
  let mut tempo = cur.tempo
  let mut bars = cur.bars
  let mut scale = cur.scale
  let mut tuning = cur.tuning
  let mut seed = cur.seed
  let mut title = cur.title
  match (first_token_of_kind(node, Ident), first_node_of_kind(node, Literal)) {
    (Some(kw), Some(lit_nd)) =>
      match extract_literal_token(lit_nd) {
        Some(val_tok) =>
          if kw.text == "tempo" || kw.text == "bpm" {
            match parse_double_str(val_tok.text) {
              Some(v) if v >= 20.0 && v <= 999.0 => tempo = v
              Some(v) =>
                diags.push({
                  code: ControlOutOfRange,
                  severity: Error,
                  message: "Tempo " + v.to_string() + " BPM must be in [20, 999].",
                  primary_span: val_tok.span,
                  secondary_spans: [{ span: kw.span, label: "tempo directive" }],
                  notes: [],
                  fixes: [],
                })
              None =>
                diags.push({
                  code: InvalidArgument,
                  severity: Error,
                  message: "Directive 'tempo' expects a numeric BPM value.",
                  primary_span: val_tok.span,
                  secondary_spans: [],
                  notes: [],
                  fixes: [],
                })
            }
          } else if kw.text == "cpm" {
            match parse_double_str(val_tok.text) {
              Some(v) if v >= 5.0 && v <= 250.0 => tempo = v * 4.0
              _ =>
                diags.push({
                  code: ControlOutOfRange,
                  severity: Error,
                  message: "Directive 'cpm' must be in [5, 250].",
                  primary_span: val_tok.span,
                  secondary_spans: [],
                  notes: [],
                  fixes: [],
                })
            }
          } else if kw.text == "bars" {
            match parse_double_str(val_tok.text) {
              Some(v) => {
                let iv = v.to_int()
                if iv.to_double() == v && iv >= 1 && iv <= 1024 {
                  bars = iv
                } else {
                  diags.push({
                    code: ControlOutOfRange,
                    severity: Error,
                    message: "Directive 'bars' expects an integer in [1, 1024].",
                    primary_span: val_tok.span,
                    secondary_spans: [],
                    notes: [],
                    fixes: [],
                  })
                }
              }
              None =>
                diags.push({
                  code: InvalidArgument,
                  severity: Error,
                  message: "Directive 'bars' expects an integer.",
                  primary_span: val_tok.span,
                  secondary_spans: [],
                  notes: [],
                  fixes: [],
                })
            }
          } else if kw.text == "scale" {
            if val_tok.kind == StringLit {
              scale = unquote_string(val_tok.text)
            } else {
              diags.push({
                code: InvalidArgument,
                severity: Error,
                message: "Directive 'scale' expects a quoted string (e.g. \"C minor\").",
                primary_span: val_tok.span,
                secondary_spans: [],
                notes: [],
                fixes: [],
              })
            }
          } else if kw.text == "tuning" {
            if val_tok.kind == StringLit {
              tuning = unquote_string(val_tok.text)
            } else {
              diags.push({
                code: InvalidArgument,
                severity: Error,
                message: "Directive 'tuning' expects a quoted string (e.g. \"12edo\").",
                primary_span: val_tok.span,
                secondary_spans: [],
                notes: [],
                fixes: [],
              })
            }
          } else if kw.text == "seed" {
            match parse_double_str(val_tok.text) {
              Some(v) => seed = v.to_int()
              None =>
                diags.push({
                  code: InvalidArgument,
                  severity: Error,
                  message: "Directive 'seed' expects an integer.",
                  primary_span: val_tok.span,
                  secondary_spans: [],
                  notes: [],
                  fixes: [],
                })
            }
          } else if kw.text == "title" {
            if val_tok.kind == StringLit {
              title = unquote_string(val_tok.text)
            }
          }
        None => ()
      }
    _ => ()
  }
  { tempo, bars, scale, tuning, seed, title, master: cur.master }
}

///|
fn transform_fast(
  events : Array[ParsedEvent],
  factor : Double,
  bars : Int,
  span : TextSpan,
  fuel : FuelMeter,
) -> Array[ParsedEvent] raise FuelError {
  if factor <= 0.0 || events.length() == 0 {
    return events
  }
  let out : Array[ParsedEvent] = []
  let reps = if factor < 1.0 { 1 } else { factor.to_int() }
  let max_t = bars.to_double()
  for ev in events {
    fuel.consume(1, span)
    let base_bar = ev.bar_start.to_int()
    let rel_s = ev.bar_start - base_bar.to_double()
    let rel_e = ev.bar_end - base_bar.to_double()
    for r = 0; r < reps; r = r + 1 {
      fuel.consume(1, span)
      let ns = base_bar.to_double() + (r.to_double() + rel_s) / factor
      let ne = base_bar.to_double() + (r.to_double() + rel_e) / factor
      if ns < max_t && ne > ns {
        let ce = if ne > max_t { max_t } else { ne }
        out.push({
          bar_start: ns,
          bar_end: ce,
          kind: ev.kind,
          value: ev.value,
          sample_index: ev.sample_index,
          span_id: ev.span_id,
          source_span: ev.source_span,
        })
      }
    }
  }
  out
}

///|
fn transform_slow(
  events : Array[ParsedEvent],
  factor : Double,
  bars : Int,
  span : TextSpan,
  fuel : FuelMeter,
) -> Array[ParsedEvent] raise FuelError {
  if factor <= 0.0 {
    return events
  }
  let out : Array[ParsedEvent] = []
  let max_t = bars.to_double()
  for ev in events {
    fuel.consume(1, span)
    let ns = ev.bar_start * factor
    let ne = ev.bar_end * factor
    if ns < max_t {
      let ce = if ne > max_t { max_t } else { ne }
      out.push({
        bar_start: ns,
        bar_end: ce,
        kind: ev.kind,
        value: ev.value,
        sample_index: ev.sample_index,
        span_id: ev.span_id,
        source_span: ev.source_span,
      })
    }
  }
  out
}

///|
fn transform_rev(
  events : Array[ParsedEvent],
  span : TextSpan,
  fuel : FuelMeter,
) -> Array[ParsedEvent] raise FuelError {
  let out : Array[ParsedEvent] = []
  for ev in events {
    fuel.consume(1, span)
    let b = ev.bar_start.to_int().to_double()
    let rel_s = ev.bar_start - b
    let rel_e = ev.bar_end - b
    let ns = b + (1.0 - rel_e)
    let ne = b + (1.0 - rel_s)
    out.push({
      bar_start: if ns < b { b } else { ns },
      bar_end: if ne > b + 1.0 { b + 1.0 } else { ne },
      kind: ev.kind,
      value: ev.value,
      sample_index: ev.sample_index,
      span_id: ev.span_id,
      source_span: ev.source_span,
    })
  }
  out
}

///|
fn transform_euclid(
  events : Array[ParsedEvent],
  pulses : Int,
  steps : Int,
  rot : Int,
  bars : Int,
  span : TextSpan,
  fuel : FuelMeter,
) -> Array[ParsedEvent] raise FuelError {
  if events.length() == 0 || steps <= 0 {
    return []
  }
  let mask = euclid_hits(pulses, steps, rot)
  let out : Array[ParsedEvent] = []
  let step_dur = 1.0 / steps.to_double()
  let mut ev_idx = 0
  for b = 0; b < bars; b = b + 1 {
    for s = 0; s < steps; s = s + 1 {
      fuel.consume(1, span)
      if mask[s] {
        let proto = events[ev_idx % events.length()]
        ev_idx = ev_idx + 1
        let st = b.to_double() + s.to_double() * step_dur
        out.push({
          bar_start: st,
          bar_end: st + step_dur,
          kind: proto.kind,
          value: proto.value,
          sample_index: proto.sample_index,
          span_id: proto.span_id,
          source_span: proto.source_span,
        })
      }
    }
  }
  out
}

///|
fn transform_every(
  events : Array[ParsedEvent],
  period : Int,
  op : String,
  bars : Int,
  span : TextSpan,
  fuel : FuelMeter,
) -> Array[ParsedEvent] raise FuelError {
  if period <= 0 {
    return events
  }
  let out : Array[ParsedEvent] = []
  for ev in events {
    fuel.consume(1, span)
    let b = ev.bar_start.to_int()
    if b % period == 0 {
      if op == "rev" {
        let rev_list = transform_rev([ev], span, fuel)
        for r in rev_list {
          out.push(r)
        }
      } else if op == "fast2" || op == "fast" {
        let fast_list = transform_fast([ev], 2.0, bars, span, fuel)
        for r in fast_list {
          out.push(r)
        }
      } else if op == "slow2" || op == "slow" {
        let slow_list = transform_slow([ev], 2.0, bars, span, fuel)
        for r in slow_list {
          out.push(r)
        }
      } else {
        out.push(ev)
      }
    } else {
      out.push(ev)
    }
  }
  out
}

///|
fn eval_base_call(
  call_nd : CstNode,
  bars : Int,
  track_name : String,
  fuel : FuelMeter,
  spans : Array[LiveSpan],
  diags : Array[Diagnostic],
) -> (Array[ParsedEvent], String, ControlCall?) raise FuelError {
  fuel.consume(1, call_nd.span)
  let name_tok = match first_token_of_kind(call_nd, Ident) {
    Some(t) => t
    None => return ([], "sine", None)
  }
  let arg_list = match first_node_of_kind(call_nd, ArgList) {
    Some(al) => al
    None => return ([], "sine", None)
  }
  let (args, arg_spans, raw_nodes) = extract_args_from_arglist(arg_list)
  if name_tok.text == "stack" {
    let combined : Array[ParsedEvent] = []
    let mut sound_name = "sine"
    for arg_nd in raw_nodes {
      match first_node_of_kind(arg_nd, CallExpr) {
        Some(child_call) => {
          let (evs, snd, _) = eval_base_call(
            child_call,
            bars,
            track_name,
            fuel,
            spans,
            diags,
          )
          if snd != "sine" {
            sound_name = snd
          }
          for e in evs {
            combined.push(e)
          }
        }
        None => ()
      }
    }
    return (combined, sound_name, None)
  }
  let (schema_opt, vdiags) = validate_control_call(
    name_tok.text,
    name_tok.span,
    args,
    arg_spans,
    call_nd.span,
  )
  for d in vdiags {
    diags.push(d)
  }
  match schema_opt {
    None => ([], "sine", None)
    Some(entry) => {
      let cc : ControlCall = {
        name: name_tok.text,
        canonical: entry.canonical,
        args,
        span: call_nd.span,
      }
      if args.length() == 1 {
        match args[0] {
          Str(pat) => {
            let content_start = arg_spans[0].start + 1
            let kind : EventKind = if entry.canonical == "s" {
              Sound
            } else if entry.canonical == "chord" {
              Chord
            } else {
              Note
            }
            let evs = parse_and_expand_mini(
              pat,
              content_start,
              bars,
              kind,
              track_name,
              fuel,
              spans,
              diags,
            )
            let snd = if entry.canonical == "s" { pat } else { "sine" }
            (evs, snd, Some(cc))
          }
          _ => ([], "sine", Some(cc))
        }
      } else {
        ([], "sine", Some(cc))
      }
    }
  }
}

///|
fn eval_track(
  track_nd : CstNode,
  bars : Int,
  fuel : FuelMeter,
  spans : Array[LiveSpan],
  diags : Array[Diagnostic],
) -> CompiledTrack? raise FuelError {
  fuel.consume(1, track_nd.span)
  let label_tok = match first_token_of_kind(track_nd, Ident) {
    Some(t) => t
    None => return None
  }
  let chain_nd = match first_node_of_kind(track_nd, ExprChain) {
    Some(c) => c
    None => return None
  }
  let mut events : Array[ParsedEvent] = []
  let controls : Array[ControlCall] = []
  let mut params = TrackParams::default(bars)
  // Evaluate head of chain
  for el in chain_nd.children {
    match el {
      Node(nd) if nd.kind == CallExpr => {
        let (evs, snd, cc_opt) = eval_base_call(
          nd,
          bars,
          label_tok.text,
          fuel,
          spans,
          diags,
        )
        events = evs
        params = { ..params, sound: snd }
        match cc_opt {
          Some(cc) => controls.push(cc)
          None => ()
        }
      }
      Node(nd) if nd.kind == IdentRef =>
        match first_token_of_kind(nd, Ident) {
          Some(t) if t.text == "silence" => events = []
          _ => ()
        }
      Node(nd) if nd.kind == MethodCall => {
        fuel.consume(1, nd.span)
        let m_tok = match first_token_of_kind(nd, Ident) {
          Some(t) => t
          None => continue
        }
        let (args, arg_spans) = match first_node_of_kind(nd, ArgList) {
          Some(al) => {
            let (a, sp, _) = extract_args_from_arglist(al)
            (a, sp)
          }
          None => ([], [])
        }
        let (schema_opt, vdiags) = validate_control_call(
          m_tok.text,
          m_tok.span,
          args,
          arg_spans,
          nd.span,
        )
        for d in vdiags {
          diags.push(d)
        }
        match schema_opt {
          None => ()
          Some(entry) => {
            controls.push({
              name: m_tok.text,
              canonical: entry.canonical,
              args,
              span: nd.span,
            })
            if vdiags.length() == 0 {
              match entry.canonical {
                "s" =>
                  match args[0] {
                    Str(v) => {
                      params = { ..params, sound: v }
                      if events.length() == 0 {
                        events = parse_and_expand_mini(
                          v,
                          arg_spans[0].start + 1,
                          bars,
                          Sound,
                          label_tok.text,
                          fuel,
                          spans,
                          diags,
                        )
                      }
                    }
                    _ => ()
                  }
                "note" =>
                  match args[0] {
                    Str(v) =>
                      events = parse_and_expand_mini(
                        v,
                        arg_spans[0].start + 1,
                        bars,
                        Note,
                        label_tok.text,
                        fuel,
                        spans,
                        diags,
                      )
                    _ => ()
                  }
                "chord" =>
                  match args[0] {
                    Str(v) =>
                      events = parse_and_expand_mini(
                        v,
                        arg_spans[0].start + 1,
                        bars,
                        Chord,
                        label_tok.text,
                        fuel,
                        spans,
                        diags,
                      )
                    _ => ()
                  }
                "voicing" => params = { ..params, voicing: true }
                "fast" =>
                  match args[0] {
                    Num(k) => events = transform_fast(events, k, bars, nd.span, fuel)
                    _ => ()
                  }
                "slow" =>
                  match args[0] {
                    Num(k) => events = transform_slow(events, k, bars, nd.span, fuel)
                    _ => ()
                  }
                "rev" => events = transform_rev(events, nd.span, fuel)
                "euclid" =>
                  match (args[0], args[1]) {
                    (Num(p), Num(s)) => {
                      let r = if args.length() == 3 {
                        match args[2] {
                          Num(rv) => rv.to_int()
                          _ => 0
                        }
                      } else {
                        0
                      }
                      events = transform_euclid(
                        events,
                        p.to_int(),
                        s.to_int(),
                        r,
                        bars,
                        nd.span,
                        fuel,
                      )
                    }
                    _ => ()
                  }
                "every" =>
                  match (args[0], args[1]) {
                    (Num(n), Ident(op)) =>
                      events = transform_every(events, n.to_int(), op, bars, nd.span, fuel)
                    (Num(n), Str(op)) =>
                      events = transform_every(events, n.to_int(), op, bars, nd.span, fuel)
                    _ => ()
                  }
                "lpf" =>
                  match args[0] {
                    Num(v) => params = { ..params, lpf: v }
                    _ => ()
                  }
                "hpf" =>
                  match args[0] {
                    Num(v) => params = { ..params, hpf: v }
                    _ => ()
                  }
                "resonance" =>
                  match args[0] {
                    Num(v) => params = { ..params, resonance: v }
                    _ => ()
                  }
                "ftype" =>
                  match args[0] {
                    Str(v) => params = { ..params, ftype: v }
                    _ => ()
                  }
                "fm" =>
                  match args[0] {
                    Num(v) => params = { ..params, fm: v }
                    _ => ()
                  }
                "fmh" =>
                  match args[0] {
                    Num(v) => params = { ..params, fmh: v }
                    _ => ()
                  }
                "detune" =>
                  match args[0] {
                    Num(v) => params = { ..params, detune: v }
                    _ => ()
                  }
                "gain" =>
                  match args[0] {
                    Num(v) => params = { ..params, gain: v }
                    _ => ()
                  }
                "pan" =>
                  match args[0] {
                    Num(v) => params = { ..params, pan: v }
                    _ => ()
                  }
                "attack" =>
                  match args[0] {
                    Num(v) => params = { ..params, attack: v }
                    _ => ()
                  }
                "decay" =>
                  match args[0] {
                    Num(v) => params = { ..params, decay: v }
                    _ => ()
                  }
                "sustain" =>
                  match args[0] {
                    Num(v) => params = { ..params, sustain: v }
                    _ => ()
                  }
                "release" =>
                  match args[0] {
                    Num(v) => params = { ..params, release: v }
                    _ => ()
                  }
                "room" =>
                  match args[0] {
                    Num(v) => params = { ..params, room: v }
                    _ => ()
                  }
                "rt60" =>
                  match args[0] {
                    Num(v) => params = { ..params, rt60: v }
                    _ => ()
                  }
                "delay" =>
                  match args[0] {
                    Num(v) => params = { ..params, delay: v }
                    _ => ()
                  }
                "delayfb" =>
                  match args[0] {
                    Num(v) => params = { ..params, delayfb: v }
                    _ => ()
                  }
                "duck" =>
                  match args[0] {
                    Num(v) => params = { ..params, duck: v }
                    _ => ()
                  }
                "orbit" =>
                  match args[0] {
                    Num(v) => params = { ..params, orbit: v.to_int() }
                    _ => ()
                  }
                "cut" =>
                  match args[0] {
                    Num(v) => params = { ..params, cut: v.to_int() }
                    _ => ()
                  }
                "drive" =>
                  match args[0] {
                    Num(v) => params = { ..params, drive: v }
                    _ => ()
                  }
                "during" =>
                  match (args[0], args[1]) {
                    (Num(s_bar), Num(e_bar)) => {
                      params = { ..params, during_start: s_bar, during_end: e_bar }
                      let gated : Array[ParsedEvent] = []
                      for ev in events {
                        fuel.consume(1, nd.span)
                        if ev.bar_start >= s_bar && ev.bar_start < e_bar {
                          gated.push(ev)
                        }
                      }
                      events = gated
                    }
                    _ => ()
                  }
                "intensity" =>
                  match args[0] {
                    Num(lo) => {
                      let hi = if args.length() == 2 {
                        match args[1] {
                          Num(hv) => hv
                          _ => 1.0
                        }
                      } else {
                        1.0
                      }
                      params = { ..params, intensity_min: lo, intensity_max: hi }
                    }
                    _ => ()
                  }
                _ => ()
              }
            }
          }
        }
      }
      _ => ()
    }
  }
  Some({
    name: label_tok.text,
    label_span: label_tok.span,
    chain_span: chain_nd.span,
    params,
    controls,
    events,
  })
}

///|
fn has_errors(diags : Array[Diagnostic]) -> Bool {
  for d in diags {
    if d.severity == Error {
      return true
    }
  }
  false
}

///|
pub fn compile_wzr(source : String, fuel_limit? : Int = 100000) -> CompileOutput {
  let doc_rev = compute_doc_rev(source)
  let parsed = parse_cst(source)
  let diags : Array[Diagnostic] = []
  for d in parsed.diagnostics {
    diags.push(d)
  }
  let fuel = FuelMeter::new(fuel_limit)
  let mut header = SongHeader::default()
  let tracks : Array[CompiledTrack] = []
  let spans : Array[LiveSpan] = []
  let seen_tracks : Map[String, TextSpan] = Map([])
  try {
    // Pass 1: evaluate header directives and master blocks first so `bars` is known for all tracks.
    for el in parsed.root.children {
      match el {
        Node(nd) if nd.kind == HeaderDirective =>
          header = eval_header_directive(nd, header, fuel, diags)
        Node(nd) if nd.kind == MasterBlock => {
          let m = eval_master_block(nd, header.master, fuel, diags)
          header = { ..header, master: m }
        }
        _ => ()
      }
    }
    // Pass 2: evaluate labeled tracks.
    for el in parsed.root.children {
      match el {
        Node(nd) if nd.kind == TrackDecl =>
          match eval_track(nd, header.bars, fuel, spans, diags) {
            Some(tr) => {
              match seen_tracks.get(tr.name) {
                Some(prev_span) =>
                  diags.push({
                    code: DuplicateTrack,
                    severity: Warning,
                    message: "Track '" + tr.name + "' is defined more than once; later declaration overrides.",
                    primary_span: tr.label_span,
                    secondary_spans: [
                      { span: prev_span, label: "previous declaration here" },
                    ],
                    notes: [],
                    fixes: [],
                  })
                None => ()
              }
              seen_tracks[tr.name] = tr.label_span
              tracks.push(tr)
            }
            None => ()
          }
        _ => ()
      }
    }
  } catch {
    OutOfFuel(span~) => {
      diags.push({
        code: FuelExhausted,
        severity: Error,
        message: "Evaluation exceeded deterministic fuel budget (" +
        fuel.limit.to_string() +
        " steps).",
        primary_span: span,
        secondary_spans: [],
        notes: [
          "Reduce repetition factors (*N, .fast, .euclid) or increase fuel_limit.",
        ],
        fixes: [],
      })
      return {
        ok: false,
        program: None,
        diagnostics: diags,
        fuel_used: fuel.used(),
        fuel_limit: fuel.limit,
        doc_rev,
      }
    }
  }
  if tracks.length() == 0 && !has_errors(diags) {
    diags.push({
      code: EmptySong,
      severity: Warning,
      message: "Song contains no labeled tracks.",
      primary_span: TextSpan::new(0, 0),
      secondary_spans: [],
      notes: ["Add a track such as: kick: s(\"bd*4\").gain(0.9)"],
      fixes: [],
    })
  }
  if has_errors(diags) {
    {
      ok: false,
      program: None,
      diagnostics: diags,
      fuel_used: fuel.used(),
      fuel_limit: fuel.limit,
      doc_rev,
    }
  } else {
    let mut total_events = 0
    for tr in tracks {
      total_events = total_events + tr.events.length()
    }
    let prog : CompiledProgram = {
      header,
      tracks,
      span_table: { spans, },
      doc_rev,
      total_events,
    }
    {
      ok: true,
      program: Some(prog),
      diagnostics: diags,
      fuel_used: fuel.used(),
      fuel_limit: fuel.limit,
      doc_rev,
    }
  }
}
