///|
/// Typed diagnostic errors returned by the bounded mini-notation parser,
/// carrying exact UTF-8 byte offsets.
#derive(Debug, Eq)
pub suberror MiniError {
  UnexpectedToken(offset~ : Int32, expected~ : String, found~ : String)
  UnexpectedEof(offset~ : Int32, expected~ : String)
  MaxDepthExceeded(offset~ : Int32, depth~ : Int32, limit~ : Int32)
  MaxRepExceeded(offset~ : Int32, rep~ : Int32, limit~ : Int32)
  NonPositiveWeight(offset~ : Int32, weight~ : String)
  InvalidNumber(offset~ : Int32, text~ : String)
  InvalidEuclid(offset~ : Int32, message~ : String)
  InvalidBounds(offset~ : Int32, message~ : String)
}

///|
/// Returns the offending UTF-8 byte offset for any `MiniError`.
pub fn MiniError::offset(self : MiniError) -> Int32 {
  match self {
    UnexpectedToken(offset~, ..) => offset
    UnexpectedEof(offset~, ..) => offset
    MaxDepthExceeded(offset~, ..) => offset
    MaxRepExceeded(offset~, ..) => offset
    NonPositiveWeight(offset~, ..) => offset
    InvalidNumber(offset~, ..) => offset
    InvalidEuclid(offset~, ..) => offset
    InvalidBounds(offset~, ..) => offset
  }
}

///|
priv struct MiniStep {
  pat : Pat[String]
  mut reps : Int32
  mut weight : Rat
}

///|
priv struct MiniParser {
  bytes : Bytes
  len : Int32
  mut pos : Int32
  mut depth : Int32
  max_depth : Int32
  max_rep : Int32
  mut seed : UInt64
}

///|
fn is_ws(b : Byte) -> Bool {
  b == b' ' || b == b'\t' || b == b'\n' || b == b'\r'
}

///|
fn is_closer(b : Byte) -> Bool {
  b == b',' || b == b']' || b == b'>' || b == b')'
}

///|
fn is_boundary_opt(opt : Byte?) -> Bool {
  match opt {
    None => true
    Some(b) => is_ws(b) || is_closer(b) || b == b'[' || b == b'<'
  }
}

///|
fn is_modifier_start(b : Byte) -> Bool {
  b == b'*' || b == b'/' || b == b'@' || b == b'!' || b == b'?' || b == b'('
}

///|
fn is_atom_byte(b : Byte) -> Bool {
  if b >= 0x80 {
    return true
  }
  !is_ws(b) &&
  !is_closer(b) &&
  !is_modifier_start(b) &&
  b != b'[' &&
  b != b'<' &&
  b != b'~'
}

///|
fn is_digit(b : Byte) -> Bool {
  b >= b'0' && b <= b'9'
}

///|
fn MiniParser::peek(self : MiniParser) -> Byte? {
  if self.pos < self.len {
    Some(self.bytes[self.pos])
  } else {
    None
  }
}

///|
fn MiniParser::peek_at(self : MiniParser, delta : Int32) -> Byte? {
  let idx = self.pos + delta
  if idx >= 0 && idx < self.len {
    Some(self.bytes[idx])
  } else {
    None
  }
}

///|
fn MiniParser::skip_ws(self : MiniParser) -> Unit {
  while self.pos < self.len && is_ws(self.bytes[self.pos]) {
    self.pos = self.pos + 1
  }
}

///|
fn MiniParser::slice_string(
  self : MiniParser,
  start : Int32,
  end : Int32,
) -> String raise MiniError {
  @utf8.decode(self.bytes[start:end]) catch {
    _ =>
      raise UnexpectedToken(
        offset=start,
        expected="valid UTF-8 token",
        found="<malformed utf8>",
      )
  }
}

///|
fn MiniParser::peek_char_string(
  self : MiniParser,
  at : Int32,
) -> String raise MiniError {
  let mut end = at + 1
  while end < self.len && (self.bytes[end].to_int() & 0xC0) == 0x80 {
    end = end + 1
  }
  self.slice_string(at, end)
}

///|
fn MiniParser::expect_byte(
  self : MiniParser,
  target : Byte,
  label : String,
) -> Unit raise MiniError {
  self.skip_ws()
  match self.peek() {
    None => raise UnexpectedEof(offset=self.pos, expected=label)
    Some(b) =>
      if b == target {
        self.pos = self.pos + 1
      } else {
        let found = self.peek_char_string(self.pos)
        raise UnexpectedToken(offset=self.pos, expected=label, found~)
      }
  }
}

///|
fn MiniParser::read_decimal_token(self : MiniParser) -> (Int32, String)? {
  let start = self.pos
  let mut cur = start
  if cur < self.len && self.bytes[cur] == b'-' {
    cur = cur + 1
  }
  let mut saw_digit = false
  let mut saw_dot = false
  while cur < self.len {
    let b = self.bytes[cur]
    if is_digit(b) {
      saw_digit = true
      cur = cur + 1
    } else if b == b'.' && !saw_dot {
      saw_dot = true
      cur = cur + 1
    } else {
      break
    }
  }
  if !saw_digit {
    return None
  }
  self.pos = cur
  let text = @utf8.decode(self.bytes[start:cur]) catch { _ => "" }
  Some((start, text))
}

///|
fn MiniParser::read_positive_rat(
  self : MiniParser,
  op_offset : Int32,
) -> Rat raise MiniError {
  match self.read_decimal_token() {
    None => raise InvalidNumber(offset=op_offset, text="")
    Some((tok_pos, text)) => {
      let r = Rat::parse(text) catch {
        _ => raise InvalidNumber(offset=tok_pos, text~)
      }
      if r <= Rat::zero() {
        raise NonPositiveWeight(offset=tok_pos, weight=text)
      }
      r
    }
  }
}

///|
fn MiniParser::read_int32_bounded(
  self : MiniParser,
  max_abs : Int32,
) -> (Int32, Int32) raise MiniError {
  self.skip_ws()
  let start = self.pos
  let mut neg = false
  if self.pos < self.len && self.bytes[self.pos] == b'-' {
    neg = true
    self.pos = self.pos + 1
  }
  let digit_start = self.pos
  let mut acc : Int64 = 0L
  let limit64 = max_abs.to_int64()
  let mut overflowed = false
  while self.pos < self.len && is_digit(self.bytes[self.pos]) {
    let d = (self.bytes[self.pos].to_int() - b'0'.to_int()).to_int64()
    if !overflowed {
      acc = acc * 10L + d
      if acc > limit64 {
        overflowed = true
      }
    }
    self.pos = self.pos + 1
  }
  guard self.pos > digit_start else {
    let found = if self.pos < self.len {
      self.slice_string(self.pos, self.pos + 1)
    } else {
      "<eof>"
    }
    raise InvalidNumber(offset=start, text=found)
  }
  if overflowed {
    let text = self.slice_string(start, self.pos)
    raise InvalidNumber(offset=start, text~)
  }
  let val = if neg { -acc.to_int() } else { acc.to_int() }
  (start, val)
}

///|
fn MiniParser::read_rep_int(
  self : MiniParser,
  bang_pos : Int32,
) -> Int32? raise MiniError {
  let start = self.pos
  let mut neg = false
  if self.pos < self.len && self.bytes[self.pos] == b'-' {
    neg = true
    self.pos = self.pos + 1
  }
  let digit_start = self.pos
  if digit_start >= self.len || !is_digit(self.bytes[digit_start]) {
    self.pos = start
    return None
  }
  let mut acc : Int64 = 0L
  let cap = self.max_rep.to_int64()
  let mut exceeded = false
  while self.pos < self.len && is_digit(self.bytes[self.pos]) {
    let d = (self.bytes[self.pos].to_int() - b'0'.to_int()).to_int64()
    if !exceeded {
      acc = acc * 10L + d
      if acc > cap {
        exceeded = true
      }
    }
    self.pos = self.pos + 1
  }
  if neg || acc < 1L {
    let text = self.slice_string(start, self.pos)
    raise NonPositiveWeight(offset=bang_pos, weight=text)
  }
  if exceeded {
    let reported = if acc > 2147483647L { 2147483647 } else { acc.to_int() }
    raise MaxRepExceeded(offset=bang_pos, rep=reported, limit=self.max_rep)
  }
  Some(acc.to_int())
}

///|
fn MiniParser::parse_expr(self : MiniParser) -> Pat[String] raise MiniError {
  let layers : Array[Pat[String]] = [self.parse_sequence()]
  while true {
    self.skip_ws()
    match self.peek() {
      Some(b',') => {
        self.pos = self.pos + 1
        layers.push(self.parse_sequence())
      }
      _ => break
    }
  }
  Pat::stack(layers)
}

///|
fn MiniParser::parse_layers(
  self : MiniParser,
) -> Array[Pat[String]] raise MiniError {
  let layers : Array[Pat[String]] = [self.parse_sequence()]
  while true {
    self.skip_ws()
    match self.peek() {
      Some(b',') => {
        self.pos = self.pos + 1
        layers.push(self.parse_sequence())
      }
      _ => break
    }
  }
  layers
}

///|
fn compile_steps(steps : Array[MiniStep]) -> Pat[String] {
  if steps.length() == 0 {
    return Silence
  }
  let mut all_unit = true
  let weighted : Array[(Rat, Pat[String])] = []
  for step in steps {
    let total_w = Rat::from_int(step.reps - 1) + step.weight
    let each_w = div_pos_rat(total_w, Rat::from_int(step.reps))
    if each_w != Rat::one() {
      all_unit = false
    }
    for _i in 0..<step.reps {
      weighted.push((each_w, step.pat))
    }
  }
  if weighted.length() == 0 {
    Silence
  } else if weighted.length() == 1 {
    weighted[0].1
  } else if all_unit {
    Pat::seq(weighted.map(pair => pair.1))
  } else {
    Pat::timecat(weighted)
  }
}

///|
fn MiniParser::parse_sequence(self : MiniParser) -> Pat[String] raise MiniError {
  let steps : Array[MiniStep] = []
  let mut total_expanded : Int32 = 0
  while true {
    self.skip_ws()
    match self.peek() {
      None => break
      Some(b) => {
        if is_closer(b) {
          break
        }
        let start = self.pos
        if b == b'_' && is_boundary_opt(self.peek_at(1)) {
          self.pos = self.pos + 1
          guard steps.length() > 0 else {
            raise UnexpectedToken(
              offset=start,
              expected="step before '_'",
              found="_",
            )
          }
          let last = steps[steps.length() - 1]
          last.weight = last.weight + Rat::one()
          continue
        }
        if b == b'!' && is_boundary_opt(self.peek_at(1)) {
          self.pos = self.pos + 1
          guard steps.length() > 0 else {
            raise UnexpectedToken(
              offset=start,
              expected="step before '!'",
              found="!",
            )
          }
          let last = steps[steps.length() - 1]
          last.reps = last.reps + 1
          if last.reps > self.max_rep {
            raise MaxRepExceeded(
              offset=start,
              rep=last.reps,
              limit=self.max_rep,
            )
          }
          last.weight = Rat::one()
          total_expanded = total_expanded + 1
          if total_expanded > self.max_rep * 16 {
            raise MaxRepExceeded(
              offset=start,
              rep=total_expanded,
              limit=self.max_rep * 16,
            )
          }
          continue
        }
        let term = self.parse_term()
        let step = self.parse_modifiers(term)
        total_expanded = total_expanded + step.reps
        if total_expanded > self.max_rep * 16 {
          raise MaxRepExceeded(
            offset=start,
            rep=total_expanded,
            limit=self.max_rep * 16,
          )
        }
        steps.push(step)
      }
    }
  }
  compile_steps(steps)
}

///|
fn MiniParser::parse_modifiers(
  self : MiniParser,
  initial : Pat[String],
) -> MiniStep raise MiniError {
  let mut pat = initial
  let mut reps : Int32 = 1
  let mut weight = Rat::one()
  while true {
    match self.peek() {
      None => break
      Some(b'*') => {
        let op_pos = self.pos
        self.pos = self.pos + 1
        let factor = self.read_positive_rat(op_pos)
        pat = pat.fast(factor)
      }
      Some(b'/') => {
        let op_pos = self.pos
        self.pos = self.pos + 1
        let factor = self.read_positive_rat(op_pos)
        pat = pat.slow(factor)
      }
      Some(b'@') => {
        let op_pos = self.pos
        self.pos = self.pos + 1
        weight = self.read_positive_rat(op_pos)
      }
      Some(b'!') => {
        let bang_pos = self.pos
        self.pos = self.pos + 1
        match self.read_rep_int(bang_pos) {
          Some(n) => reps = n
          None => {
            reps = reps + 1
            if reps > self.max_rep {
              raise MaxRepExceeded(offset=bang_pos, rep=reps, limit=self.max_rep)
            }
          }
        }
        weight = Rat::one()
      }
      Some(b'?') => {
        let q_pos = self.pos
        self.pos = self.pos + 1
        let prob = match self.read_decimal_token() {
          None => 0.5
          Some((tok_pos, text)) => {
            let p = @string.parse_double(text) catch {
              _ => raise InvalidNumber(offset=tok_pos, text~)
            }
            if p < 0.0 || p > 1.0 || p.is_nan() {
              raise InvalidNumber(offset=tok_pos, text~)
            }
            p
          }
        }
        let s = self.seed
        self.seed = self.seed + 1UL
        pat = pat.degrade(prob, seed=s)
        let _ = q_pos
      }
      Some(b'(') => {
        let open_pos = self.pos
        self.pos = self.pos + 1
        let (_, k) = self.read_int32_bounded(1048576)
        self.expect_byte(b',', ",")
        let (n_pos, n) = self.read_int32_bounded(1048576)
        guard n > 0 else {
          raise InvalidEuclid(
            offset=n_pos,
            message="euclidean steps must be positive",
          )
        }
        self.skip_ws()
        let rot = match self.peek() {
          Some(b',') => {
            self.pos = self.pos + 1
            let (_, r) = self.read_int32_bounded(1048576)
            r
          }
          _ => 0
        }
        self.expect_byte(b')', ")")
        let _ = open_pos
        pat = pat.euclid(k, n, rot~)
      }
      _ => break
    }
  }
  { pat, reps, weight }
}

///|
fn MiniParser::parse_term(self : MiniParser) -> Pat[String] raise MiniError {
  self.skip_ws()
  let start = self.pos
  match self.peek() {
    None => raise UnexpectedEof(offset=start, expected="pattern term")
    Some(b'[') => {
      let next_depth = self.depth + 1
      if next_depth > self.max_depth {
        raise MaxDepthExceeded(
          offset=start,
          depth=next_depth,
          limit=self.max_depth,
        )
      }
      self.pos = self.pos + 1
      self.depth = next_depth
      let inner = self.parse_expr()
      self.depth = next_depth - 1
      self.expect_byte(b']', "]")
      inner
    }
    Some(b'<') => {
      let next_depth = self.depth + 1
      if next_depth > self.max_depth {
        raise MaxDepthExceeded(
          offset=start,
          depth=next_depth,
          limit=self.max_depth,
        )
      }
      self.pos = self.pos + 1
      self.depth = next_depth
      let layers = self.parse_layers()
      self.depth = next_depth - 1
      self.expect_byte(b'>', ">")
      let alts = layers.map(layer => {
        match layer {
          Seq(ps) => Pat::slowcat(ps)
          TimeCat(items) => {
            let mut total = Rat::zero()
            for pair in items {
              total = total + pair.0
            }
            Pat::timecat(items).slow(total)
          }
          _ => layer
        }
      })
      Pat::stack(alts)
    }
    Some(b'~') => {
      self.pos = self.pos + 1
      Silence
    }
    Some(b'-') => {
      let is_standalone_rest = match self.peek_at(1) {
        None => true
        Some(nb) =>
          is_ws(nb) ||
          is_closer(nb) ||
          nb == b'[' ||
          nb == b'<' ||
          is_modifier_start(nb)
      }
      if is_standalone_rest {
        self.pos = self.pos + 1
        Silence
      } else {
        self.parse_atom()
      }
    }
    Some(b) =>
      if is_atom_byte(b) {
        self.parse_atom()
      } else {
        let found = self.peek_char_string(start)
        raise UnexpectedToken(offset=start, expected="pattern term", found~)
      }
  }
}

///|
fn MiniParser::parse_atom(self : MiniParser) -> Pat[String] raise MiniError {
  let start = self.pos
  while self.pos < self.len {
    let b = self.bytes[self.pos]
    if b == b'/' && self.pos > start {
      // Allow slash chords like D/F# while keeping a/2 as Slow modifier.
      match self.peek_at(1) {
        Some(nb) =>
          if nb >= b'A' && nb <= b'G' {
            self.pos = self.pos + 1
            continue
          }
        None => ()
      }
      break
    }
    if !is_atom_byte(b) {
      break
    }
    self.pos = self.pos + 1
  }
  let end = self.pos
  let text = self.slice_string(start, end)
  Pure(text).with_loc({ start, end })
}

///|
/// Parses a bounded mini-notation string into a defunctionalized `Pat[String]`.
///
/// Enforces `max_depth` (bracket/angle nesting) and `max_rep` (`!n` replication)
/// BEFORE allocating pattern structures, raising typed `MiniError` diagnostics
/// carrying exact UTF-8 byte offsets.
pub fn parse_mini(
  input : String,
  max_depth? : Int32 = 16,
  max_rep? : Int32 = 64,
) -> Pat[String] raise MiniError {
  guard max_depth >= 0 else {
    raise InvalidBounds(offset=0, message="max_depth must be non-negative")
  }
  guard max_rep >= 1 else {
    raise InvalidBounds(offset=0, message="max_rep must be at least 1")
  }
  let bytes = @utf8.encode(input)
  let parser : MiniParser = {
    bytes,
    len: bytes.length(),
    pos: 0,
    depth: 0,
    max_depth,
    max_rep,
    seed: 0UL,
  }
  let pat = parser.parse_expr()
  parser.skip_ws()
  if parser.pos < parser.len {
    let found = parser.peek_char_string(parser.pos)
    raise UnexpectedToken(
      offset=parser.pos,
      expected="end of mini-notation",
      found~,
    )
  }
  pat.optimize()
}
