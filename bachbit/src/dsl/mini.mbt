///|
pub suberror FuelError {
  OutOfFuel(span~ : TextSpan)
}

///|
pub struct FuelMeter {
  mut remaining : Int
  limit : Int
}

///|
pub fn FuelMeter::new(limit : Int) -> FuelMeter {
  let safe_limit = if limit < 0 { 0 } else { limit }
  { remaining: safe_limit, limit: safe_limit }
}

///|
pub fn FuelMeter::used(self : FuelMeter) -> Int {
  self.limit - self.remaining
}

///|
pub fn FuelMeter::consume(
  self : FuelMeter,
  cost : Int,
  span : TextSpan,
) -> Unit raise FuelError {
  let c = if cost <= 0 { 1 } else { cost }
  if self.remaining < c {
    self.remaining = 0
    raise OutOfFuel(span~)
  }
  self.remaining = self.remaining - c
}

///|
priv enum MiniAst {
  Atom(String, Int, TextSpan)
  Rest(TextSpan)
  Seq(Array[MiniAst], TextSpan)
  Stack(Array[MiniAst], TextSpan)
  Alt(Array[MiniAst], TextSpan)
  Repeat(MiniAst, Int, TextSpan)
  Slow(MiniAst, Double, TextSpan)
  Weight(MiniAst, Double, TextSpan)
  Euclid(MiniAst, Int, Int, Int, TextSpan)
}

///|
fn mini_span(node : MiniAst) -> TextSpan {
  match node {
    Atom(_, _, sp)
    | Rest(sp)
    | Seq(_, sp)
    | Stack(_, sp)
    | Alt(_, sp)
    | Repeat(_, _, sp)
    | Slow(_, _, sp)
    | Weight(_, _, sp)
    | Euclid(_, _, _, _, sp) => sp
  }
}

///|
priv struct MiniParser {
  src : String
  base_byte : Int
  mut cu_pos : Int
  mut byte_pos : Int
  fuel : FuelMeter
  diags : Array[Diagnostic]
  depth : Int
}

///|
fn MiniParser::eof(self : MiniParser) -> Bool {
  self.cu_pos >= self.src.length()
}

///|
fn MiniParser::peek_cu(self : MiniParser) -> Int {
  if self.cu_pos < self.src.length() {
    self.src[self.cu_pos].to_int()
  } else {
    -1
  }
}

///|
fn MiniParser::advance(self : MiniParser) -> Unit {
  if self.cu_pos < self.src.length() {
    let (step, blen) = cu_utf8_len(self.src, self.cu_pos)
    self.cu_pos = self.cu_pos + step
    self.byte_pos = self.byte_pos + blen
  }
}

///|
fn MiniParser::skip_ws(self : MiniParser) -> Unit {
  while !self.eof() {
    let c = self.peek_cu()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      self.advance()
    } else {
      break
    }
  }
}

///|
fn parse_positive_int_local(s : String) -> Int? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    if acc > 100000000 {
      return Some(100000000)
    }
    acc = acc * 10 + (c - 48)
  }
  Some(acc)
}

///|
fn parse_signed_int_local(s : String) -> Int? {
  if s.length() == 0 {
    return None
  }
  if s[0].to_int() == 45 {
    match parse_positive_int_local(s.unsafe_substring(start=1, end=s.length())) {
      Some(v) => Some(-v)
      None => None
    }
  } else {
    parse_positive_int_local(s)
  }
}

///|
pub fn parse_double_str(s : String) -> Double? {
  let n = s.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if s[i].to_int() == 45 {
    neg = true
    i = i + 1
  } else if s[i].to_int() == 43 {
    i = i + 1
  }
  if i >= n {
    return None
  }
  let mut int_part = 0.0
  let mut has_digits = false
  while i < n {
    let c = s[i].to_int()
    if c >= 48 && c <= 57 {
      int_part = int_part * 10.0 + (c - 48).to_double()
      has_digits = true
      i = i + 1
    } else {
      break
    }
  }
  let mut frac_part = 0.0
  let mut frac_div = 1.0
  if i < n && s[i].to_int() == 46 {
    i = i + 1
    while i < n {
      let c = s[i].to_int()
      if c >= 48 && c <= 57 {
        frac_part = frac_part * 10.0 + (c - 48).to_double()
        frac_div = frac_div * 10.0
        has_digits = true
        i = i + 1
      } else {
        break
      }
    }
  }
  if !has_digits || i != n {
    return None
  }
  let val = int_part + frac_part / frac_div
  Some(if neg { -val } else { val })
}

///|
fn is_mini_stop(c : Int) -> Bool {
  c == -1 ||
  c == 32 ||
  c == 9 ||
  c == 10 ||
  c == 13 ||
  c == 91 || // [
  c == 93 || // ]
  c == 60 || // <
  c == 62 || // >
  c == 44 || // ,
  c == 42 || // *
  c == 47 || // /
  c == 33 || // !
  c == 64 || // @
  c == 40 || // (
  c == 41 // )
}

///|
fn MiniParser::read_num_token(self : MiniParser) -> String {
  let start = self.cu_pos
  if !self.eof() && self.peek_cu() == 45 {
    self.advance()
  }
  while !self.eof() {
    let c = self.peek_cu()
    if (c >= 48 && c <= 57) || c == 46 {
      self.advance()
    } else {
      break
    }
  }
  self.src.unsafe_substring(start~, end=self.cu_pos)
}

///|
fn MiniParser::parse_layers(
  self : MiniParser,
  stop_cu : Int,
) -> MiniAst raise FuelError {
  let start_b = self.base_byte + self.byte_pos
  let layers : Array[MiniAst] = []
  layers.push(self.parse_seq(stop_cu))
  while !self.eof() && self.peek_cu() == 44 {
    self.fuel.consume(1, TextSpan::new(self.base_byte + self.byte_pos, self.base_byte + self.byte_pos + 1))
    self.advance()
    self.skip_ws()
    layers.push(self.parse_seq(stop_cu))
  }
  let end_b = self.base_byte + self.byte_pos
  if layers.length() == 1 {
    layers[0]
  } else {
    Stack(layers, TextSpan::new(start_b, end_b))
  }
}

///|
fn MiniParser::parse_seq(
  self : MiniParser,
  stop_cu : Int,
) -> MiniAst raise FuelError {
  self.skip_ws()
  let start_b = self.base_byte + self.byte_pos
  let items : Array[MiniAst] = []
  while !self.eof() {
    self.skip_ws()
    let c = self.peek_cu()
    if c == -1 || c == stop_cu || c == 44 {
      break
    }
    self.fuel.consume(1, TextSpan::new(self.base_byte + self.byte_pos, self.base_byte + self.byte_pos + 1))
    let item = self.parse_element()
    items.push(item)
  }
  let end_b = self.base_byte + self.byte_pos
  if items.length() == 0 {
    Rest(TextSpan::new(start_b, end_b))
  } else if items.length() == 1 {
    items[0]
  } else {
    Seq(items, TextSpan::new(start_b, end_b))
  }
}

///|
fn MiniParser::parse_element(self : MiniParser) -> MiniAst raise FuelError {
  self.skip_ws()
  let start_b = self.base_byte + self.byte_pos
  if self.depth > 32 {
    let sp = TextSpan::new(start_b, start_b + 1)
    self.diags.push({
      code: MiniNotationError,
      severity: Error,
      message: "Mini-notation nesting depth exceeds 32 levels.",
      primary_span: sp,
      secondary_spans: [],
      notes: [],
      fixes: [],
    })
    self.advance()
    return Rest(sp)
  }
  let c = self.peek_cu()
  let mut node : MiniAst = if c == 91 {
    // [ ... ]
    self.advance()
    let sub : MiniParser = {
      src: self.src,
      base_byte: self.base_byte,
      cu_pos: self.cu_pos,
      byte_pos: self.byte_pos,
      fuel: self.fuel,
      diags: self.diags,
      depth: self.depth + 1,
    }
    let inner = sub.parse_layers(93)
    self.cu_pos = sub.cu_pos
    self.byte_pos = sub.byte_pos
    if !self.eof() && self.peek_cu() == 93 {
      self.advance()
    } else {
      let sp = TextSpan::new(start_b, self.base_byte + self.byte_pos)
      self.diags.push({
        code: MiniNotationError,
        severity: Error,
        message: "Unclosed '[' in mini-notation pattern.",
        primary_span: sp,
        secondary_spans: [],
        notes: ["Close subdivision brackets with ']'."],
        fixes: [
          {
            title: "Insert ']'",
            applicability: MachineApplicable,
            edits: [
              {
                span: TextSpan::new(self.base_byte + self.byte_pos, self.base_byte + self.byte_pos),
                replacement: "]",
              },
            ],
          },
        ],
      })
    }
    inner
  } else if c == 60 {
    // < ... >
    self.advance()
    let alt_items : Array[MiniAst] = []
    let sub : MiniParser = {
      src: self.src,
      base_byte: self.base_byte,
      cu_pos: self.cu_pos,
      byte_pos: self.byte_pos,
      fuel: self.fuel,
      diags: self.diags,
      depth: self.depth + 1,
    }
    while !sub.eof() {
      sub.skip_ws()
      let sc = sub.peek_cu()
      if sc == -1 || sc == 62 {
        break
      }
      sub.fuel.consume(1, TextSpan::new(sub.base_byte + sub.byte_pos, sub.base_byte + sub.byte_pos + 1))
      alt_items.push(sub.parse_element())
    }
    self.cu_pos = sub.cu_pos
    self.byte_pos = sub.byte_pos
    if !self.eof() && self.peek_cu() == 62 {
      self.advance()
    } else {
      let sp = TextSpan::new(start_b, self.base_byte + self.byte_pos)
      self.diags.push({
        code: MiniNotationError,
        severity: Error,
        message: "Unclosed '<' in mini-notation alternation.",
        primary_span: sp,
        secondary_spans: [],
        notes: ["Close angle alternations with '>'."],
        fixes: [
          {
            title: "Insert '>'",
            applicability: MachineApplicable,
            edits: [
              {
                span: TextSpan::new(self.base_byte + self.byte_pos, self.base_byte + self.byte_pos),
                replacement: ">",
              },
            ],
          },
        ],
      })
    }
    Alt(alt_items, TextSpan::new(start_b, self.base_byte + self.byte_pos))
  } else if c == 126 {
    // ~ rest
    self.advance()
    Rest(TextSpan::new(start_b, self.base_byte + self.byte_pos))
  } else {
    let atom_cu = self.cu_pos
    while !is_mini_stop(self.peek_cu()) {
      self.advance()
    }
    if self.cu_pos == atom_cu {
      // Unexpected delimiter in mini-notation
      let sp = TextSpan::new(start_b, start_b + 1)
      let bad = if !self.eof() {
        self.src.unsafe_substring(start=self.cu_pos, end=self.cu_pos + 1)
      } else {
        ""
      }
      self.diags.push({
        code: MiniNotationError,
        severity: Error,
        message: "Unexpected token '" + bad + "' in mini-notation.",
        primary_span: sp,
        secondary_spans: [],
        notes: [],
        fixes: [],
      })
      self.advance()
      Rest(sp)
    } else {
      let raw = self.src.unsafe_substring(start=atom_cu, end=self.cu_pos)
      let sp = TextSpan::new(start_b, self.base_byte + self.byte_pos)
      // Split optional sample index `atom:N`
      let mut colon_idx = -1
      for k = 0; k < raw.length(); k = k + 1 {
        if raw[k].to_int() == 58 {
          colon_idx = k
          break
        }
      }
      if colon_idx > 0 && colon_idx + 1 < raw.length() {
        let head = raw.unsafe_substring(start=0, end=colon_idx)
        let tail = raw.unsafe_substring(start=colon_idx + 1, end=raw.length())
        match parse_positive_int_local(tail) {
          Some(idx) => Atom(head, idx, sp)
          None => Atom(raw, 0, sp)
        }
      } else {
        Atom(raw, 0, sp)
      }
    }
  }
  // Parse postfix operators: *N, /N, !N, @N, (p, s[, rot])
  while !self.eof() {
    let op = self.peek_cu()
    if op == 42 || op == 33 {
      // *N (repeat inside slot) or !N (replicate)
      self.fuel.consume(1, TextSpan::new(start_b, self.base_byte + self.byte_pos + 1))
      self.advance()
      let num_str = self.read_num_token()
      let sp = TextSpan::new(start_b, self.base_byte + self.byte_pos)
      match parse_positive_int_local(num_str) {
        Some(k) if k >= 1 => node = Repeat(node, k, sp)
        _ =>
          self.diags.push({
            code: MiniNotationError,
            severity: Error,
            message: "Expected positive integer after repeat operator.",
            primary_span: sp,
            secondary_spans: [],
            notes: [],
            fixes: [],
          })
      }
    } else if op == 47 {
      // /N (slow)
      self.fuel.consume(1, TextSpan::new(start_b, self.base_byte + self.byte_pos + 1))
      self.advance()
      let num_str = self.read_num_token()
      let sp = TextSpan::new(start_b, self.base_byte + self.byte_pos)
      match parse_double_str(num_str) {
        Some(d) if d > 0.0 => node = Slow(node, d, sp)
        _ =>
          self.diags.push({
            code: MiniNotationError,
            severity: Error,
            message: "Expected positive number after '/' in mini-notation.",
            primary_span: sp,
            secondary_spans: [],
            notes: [],
            fixes: [],
          })
      }
    } else if op == 64 {
      // @N (weight)
      self.fuel.consume(1, TextSpan::new(start_b, self.base_byte + self.byte_pos + 1))
      self.advance()
      let num_str = self.read_num_token()
      let sp = TextSpan::new(start_b, self.base_byte + self.byte_pos)
      match parse_double_str(num_str) {
        Some(w) if w > 0.0 => node = Weight(node, w, sp)
        _ =>
          self.diags.push({
            code: MiniNotationError,
            severity: Error,
            message: "Expected positive weight after '@' in mini-notation.",
            primary_span: sp,
            secondary_spans: [],
            notes: [],
            fixes: [],
          })
      }
    } else if op == 40 {
      // (pulses, steps[, rot])
      self.fuel.consume(1, TextSpan::new(start_b, self.base_byte + self.byte_pos + 1))
      self.advance()
      self.skip_ws()
      let p_str = self.read_num_token()
      self.skip_ws()
      let mut s_str = ""
      let mut r_str = "0"
      if !self.eof() && self.peek_cu() == 44 {
        self.advance()
        self.skip_ws()
        s_str = self.read_num_token()
        self.skip_ws()
      }
      if !self.eof() && self.peek_cu() == 44 {
        self.advance()
        self.skip_ws()
        r_str = self.read_num_token()
        self.skip_ws()
      }
      if !self.eof() && self.peek_cu() == 41 {
        self.advance()
      }
      let sp = TextSpan::new(start_b, self.base_byte + self.byte_pos)
      match
        (
          parse_positive_int_local(p_str),
          parse_positive_int_local(s_str),
          parse_signed_int_local(r_str),
        ) {
        (Some(p), Some(s), Some(r)) if s >= 1 =>
          node = Euclid(node, p, s, r, sp)
        _ =>
          self.diags.push({
            code: MiniNotationError,
            severity: Error,
            message: "Invalid Euclidean rhythm specifier '(pulses, steps[, rot])'.",
            primary_span: sp,
            secondary_spans: [],
            notes: [],
            fixes: [],
          })
      }
    } else {
      break
    }
  }
  node
}

///|
pub fn euclid_hits(pulses : Int, steps : Int, rotation : Int) -> Array[Bool] {
  let out : Array[Bool] = []
  if steps <= 0 {
    return out
  }
  let p = if pulses < 0 { 0 } else if pulses > steps { steps } else { pulses }
  let raw : Array[Bool] = []
  for i = 0; i < steps; i = i + 1 {
    let hit = if p == 0 {
      false
    } else {
      ((i * p) % steps) < p
    }
    raw.push(hit)
  }
  let rot = ((rotation % steps) + steps) % steps
  for i = 0; i < steps; i = i + 1 {
    out.push(raw[(i + rot) % steps])
  }
  out
}

///|
fn node_weight(node : MiniAst) -> Double {
  match node {
    Weight(_, w, _) => w
    _ => 1.0
  }
}

///|
fn expand_mini_node(
  node : MiniAst,
  start_t : Double,
  end_t : Double,
  cycle : Int,
  kind : EventKind,
  track_name : String,
  fuel : FuelMeter,
  spans : Array[LiveSpan],
  out : Array[ParsedEvent],
) -> Unit raise FuelError {
  fuel.consume(1, mini_span(node))
  if end_t <= start_t {
    return
  }
  match node {
    Rest(_) => ()
    Atom(val, idx, sp) => {
      let id = spans.length()
      spans.push({ id, span: sp, track: track_name, valid: true })
      out.push({
        bar_start: start_t,
        bar_end: end_t,
        kind,
        value: val,
        sample_index: idx,
        span_id: id,
        source_span: sp,
      })
    }
    Weight(inner, _, _) =>
      expand_mini_node(
        inner,
        start_t,
        end_t,
        cycle,
        kind,
        track_name,
        fuel,
        spans,
        out,
      )
    Seq(items, _) => {
      if items.length() == 0 {
        return
      }
      let mut total_w = 0.0
      for it in items {
        total_w = total_w + node_weight(it)
      }
      if total_w <= 0.0 {
        return
      }
      let dur = end_t - start_t
      let mut cur = start_t
      for it in items {
        let seg = dur * (node_weight(it) / total_w)
        expand_mini_node(
          it,
          cur,
          cur + seg,
          cycle,
          kind,
          track_name,
          fuel,
          spans,
          out,
        )
        cur = cur + seg
      }
    }
    Stack(layers, _) =>
      for layer in layers {
        expand_mini_node(
          layer,
          start_t,
          end_t,
          cycle,
          kind,
          track_name,
          fuel,
          spans,
          out,
        )
      }
    Alt(items, _) =>
      if items.length() > 0 {
        let chosen = items[cycle % items.length()]
        expand_mini_node(
          chosen,
          start_t,
          end_t,
          cycle,
          kind,
          track_name,
          fuel,
          spans,
          out,
        )
      }
    Repeat(inner, count, sp) => {
      let dur = (end_t - start_t) / count.to_double()
      for k = 0; k < count; k = k + 1 {
        fuel.consume(1, sp)
        let s = start_t + k.to_double() * dur
        expand_mini_node(
          inner,
          s,
          s + dur,
          cycle,
          kind,
          track_name,
          fuel,
          spans,
          out,
        )
      }
    }
    Slow(inner, factor, _) => {
      let period = factor.to_int()
      if period <= 1 || cycle % period == 0 {
        expand_mini_node(
          inner,
          start_t,
          end_t,
          cycle / (if period <= 1 { 1 } else { period }),
          kind,
          track_name,
          fuel,
          spans,
          out,
        )
      }
    }
    Euclid(inner, pulses, steps, rot, sp) => {
      let mask = euclid_hits(pulses, steps, rot)
      let step_dur = (end_t - start_t) / steps.to_double()
      for i = 0; i < steps; i = i + 1 {
        fuel.consume(1, sp)
        if mask[i] {
          let s = start_t + i.to_double() * step_dur
          expand_mini_node(
            inner,
            s,
            s + step_dur,
            cycle,
            kind,
            track_name,
            fuel,
            spans,
            out,
          )
        }
      }
    }
  }
}

///|
pub fn parse_and_expand_mini(
  text : String,
  content_byte_start : Int,
  bars : Int,
  kind : EventKind,
  track_name : String,
  fuel : FuelMeter,
  spans : Array[LiveSpan],
  diags : Array[Diagnostic],
) -> Array[ParsedEvent] raise FuelError {
  let parser : MiniParser = {
    src: text,
    base_byte: content_byte_start,
    cu_pos: 0,
    byte_pos: 0,
    fuel,
    diags,
    depth: 0,
  }
  let ast = parser.parse_layers(-1)
  let out : Array[ParsedEvent] = []
  let total_bars = if bars < 1 { 1 } else { bars }
  for c = 0; c < total_bars; c = c + 1 {
    fuel.consume(1, mini_span(ast))
    expand_mini_node(
      ast,
      c.to_double(),
      (c + 1).to_double(),
      c,
      kind,
      track_name,
      fuel,
      spans,
      out,
    )
  }
  out
}
