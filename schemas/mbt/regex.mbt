///| Pure MoonBit general regular expression engine (Thompson NFA).
/// Supports anchors (`^`, `$`), wildcard (`.`), character classes (`[...]`, `[^...]`),
/// escapes (`\d`, `\D`, `\w`, `\W`, `\s`, `\S`, `\n`, `\r`, `\t`, escaped literals),
/// groups (`(...)`, `(?:...)`), alternation (`|`), and quantifiers (`*`, `+`, `?`, `{m}`, `{m,}`, `{m,n}`).
/// Guaranteed linear-time O(|text| * |states|) matching with zero catastrophic backtracking.

///|
priv enum ClassAtom {
  Single(Char)
  Range(Char, Char)
  Digit(Bool)
  Word(Bool)
  Space(Bool)
}

///|
priv enum ReNode {
  Empty
  Literal(Char)
  Dot
  CharClass(Bool, Array[ClassAtom])
  StartAnchor
  EndAnchor
  Seq(Array[ReNode])
  Alt(Array[ReNode])
  Repeat(ReNode, Int, Int?)
}

///|
priv enum NfaInst {
  MatchChar(Char)
  MatchDot
  MatchClass(Bool, Array[ClassAtom])
  AssertStart
  AssertEnd
  Jump(Int)
  Split(Int, Int)
  Accept
}

///| Compiled regular expression backed by a Thompson NFA.
pub struct Regex {
  pattern : String
  priv insts : Array[NfaInst]
}

///|
priv struct ReParser {
  chars : Array[Char]
  mut pos : Int
}

///|
fn str_to_chars(s : String) -> Array[Char] {
  let out : Array[Char] = []
  for ch in s {
    out.push(ch)
  }
  out
}

///|
fn ReParser::peek(self : ReParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn ReParser::next(self : ReParser) -> Char? {
  if self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    self.pos = self.pos + 1
    Some(ch)
  } else {
    None
  }
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  let cp = ch.to_int()
  cp >= 48 && cp <= 57
}

///|
fn is_word_char(ch : Char) -> Bool {
  let cp = ch.to_int()
  (cp >= 48 && cp <= 57) ||
  (cp >= 65 && cp <= 90) ||
  (cp >= 97 && cp <= 122) ||
  cp == 95
}

///|
fn is_space_char(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '\u{0b}' || ch == '\u{0c}'
}

///|
fn match_class_atom(atom : ClassAtom, ch : Char) -> Bool {
  match atom {
    Single(c) => ch == c
    Range(lo, hi) => {
      let cp = ch.to_int()
      cp >= lo.to_int() && cp <= hi.to_int()
    }
    Digit(neg) => is_ascii_digit(ch) != neg
    Word(neg) => is_word_char(ch) != neg
    Space(neg) => is_space_char(ch) != neg
  }
}

///|
fn match_char_class(negated : Bool, atoms : Array[ClassAtom], ch : Char) -> Bool {
  let mut matched = false
  for atom in atoms {
    if match_class_atom(atom, ch) {
      matched = true
      break
    }
  }
  if negated {
    !matched
  } else {
    matched
  }
}

///|
fn ReParser::parse_escape_atom(self : ReParser) -> Result[ClassAtom, String] {
  match self.next() {
    None => Err("trailing backslash in regex")
    Some('d') => Ok(Digit(false))
    Some('D') => Ok(Digit(true))
    Some('w') => Ok(Word(false))
    Some('W') => Ok(Word(true))
    Some('s') => Ok(Space(false))
    Some('S') => Ok(Space(true))
    Some('n') => Ok(Single('\n'))
    Some('r') => Ok(Single('\r'))
    Some('t') => Ok(Single('\t'))
    Some('f') => Ok(Single('\u{0c}'))
    Some('v') => Ok(Single('\u{0b}'))
    Some('0') => Ok(Single('\u{00}'))
    Some(ch) => Ok(Single(ch))
  }
}

///|
fn ReParser::parse_char_class(self : ReParser) -> Result[ReNode, String] {
  let mut negated = false
  match self.peek() {
    Some('^') => {
      negated = true
      self.pos = self.pos + 1
    }
    _ => ()
  }
  let atoms : Array[ClassAtom] = []
  while true {
    match self.peek() {
      None => return Err("unterminated character class '['")
      Some(']') => {
        self.pos = self.pos + 1
        return Ok(CharClass(negated, atoms))
      }
      Some(_) => {
        let first = match self.next() {
          Some('\\') =>
            match self.parse_escape_atom() {
              Ok(a) => a
              Err(e) => return Err(e)
            }
          Some(c) => Single(c)
          None => return Err("unterminated character class '['")
        }
        // Check for range `a-z` when next is '-' followed by something other than ']'
        let is_range = match first {
          Single(_) =>
            self.pos + 1 < self.chars.length() &&
            self.chars[self.pos] == '-' &&
            self.chars[self.pos + 1] != ']'
          _ => false
        }
        if is_range {
          self.pos = self.pos + 1 // consume '-'
          let second = match self.next() {
            Some('\\') =>
              match self.parse_escape_atom() {
                Ok(a) => a
                Err(e) => return Err(e)
              }
            Some(c) => Single(c)
            None => return Err("unterminated character class '['")
          }
          match (first, second) {
            (Single(lo), Single(hi)) => {
              if lo.to_int() > hi.to_int() {
                return Err("character range out of order in character class")
              }
              atoms.push(Range(lo, hi))
            }
            _ => return Err("invalid character class range")
          }
        } else {
          atoms.push(first)
        }
      }
    }
  }
  Err("unterminated character class '['")
}

///|
fn ReParser::try_parse_brace_quantifier(
  self : ReParser,
) -> Result[(Int, Int?)?, String] {
  let saved = self.pos
  match self.peek() {
    Some('{') => self.pos = self.pos + 1
    _ => return Ok(None)
  }
  let mut min_val = 0
  let mut has_min = false
  while self.pos < self.chars.length() && is_ascii_digit(self.chars[self.pos]) {
    has_min = true
    min_val = min_val * 10 + (self.chars[self.pos].to_int() - 48)
    if min_val > 10000 {
      return Err("regex quantifier bound exceeds limit")
    }
    self.pos = self.pos + 1
  }
  if !has_min {
    self.pos = saved
    return Ok(None)
  }
  match self.peek() {
    Some('}') => {
      self.pos = self.pos + 1
      Ok(Some((min_val, Some(min_val))))
    }
    Some(',') => {
      self.pos = self.pos + 1
      match self.peek() {
        Some('}') => {
          self.pos = self.pos + 1
          Ok(Some((min_val, None)))
        }
        _ => {
          let mut max_val = 0
          let mut has_max = false
          while self.pos < self.chars.length() &&
                is_ascii_digit(self.chars[self.pos]) {
            has_max = true
            max_val = max_val * 10 + (self.chars[self.pos].to_int() - 48)
            if max_val > 10000 {
              return Err("regex quantifier bound exceeds limit")
            }
            self.pos = self.pos + 1
          }
          if !has_max {
            self.pos = saved
            return Ok(None)
          }
          match self.peek() {
            Some('}') => {
              self.pos = self.pos + 1
              if min_val > max_val {
                return Err("regex quantifier min > max")
              }
              Ok(Some((min_val, Some(max_val))))
            }
            _ => {
              self.pos = saved
              Ok(None)
            }
          }
        }
      }
    }
    _ => {
      self.pos = saved
      Ok(None)
    }
  }
}

///|
fn ReParser::parse_atom(self : ReParser) -> Result[ReNode, String] {
  match self.next() {
    None => Err("unexpected end of regex")
    Some('^') => Ok(StartAnchor)
    Some('$') => Ok(EndAnchor)
    Some('.') => Ok(Dot)
    Some('[') => self.parse_char_class()
    Some('(') => {
      // Optional non-capturing prefix (?:...)
      if self.pos + 1 < self.chars.length() &&
         self.chars[self.pos] == '?' &&
         self.chars[self.pos + 1] == ':' {
        self.pos = self.pos + 2
      }
      let inner = match self.parse_alt() {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      match self.next() {
        Some(')') => Ok(inner)
        _ => Err("unterminated group '(' in regex")
      }
    }
    Some('\\') =>
      match self.parse_escape_atom() {
        Ok(Single(c)) => Ok(Literal(c))
        Ok(other) => Ok(CharClass(false, [other]))
        Err(e) => Err(e)
      }
    Some('*') | Some('+') | Some('?') => Err("nothing to repeat in regex")
    Some(')') => Err("unmatched ')' in regex")
    Some(ch) => Ok(Literal(ch))
  }
}

///|
fn ReParser::parse_quantified(self : ReParser) -> Result[ReNode, String] {
  let atom = match self.parse_atom() {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let mut node = atom
  match self.peek() {
    Some('*') => {
      self.pos = self.pos + 1
      match self.peek() {
        Some('?') => self.pos = self.pos + 1
        _ => ()
      }
      node = Repeat(node, 0, None)
    }
    Some('+') => {
      self.pos = self.pos + 1
      match self.peek() {
        Some('?') => self.pos = self.pos + 1
        _ => ()
      }
      node = Repeat(node, 1, None)
    }
    Some('?') => {
      self.pos = self.pos + 1
      match self.peek() {
        Some('?') => self.pos = self.pos + 1
        _ => ()
      }
      node = Repeat(node, 0, Some(1))
    }
    Some('{') =>
      match self.try_parse_brace_quantifier() {
        Err(e) => return Err(e)
        Ok(Some((min_v, max_v))) => {
          match self.peek() {
            Some('?') => self.pos = self.pos + 1
            _ => ()
          }
          node = Repeat(node, min_v, max_v)
        }
        Ok(None) => ()
      }
    _ => ()
  }
  Ok(node)
}

///|
fn ReParser::parse_seq(self : ReParser) -> Result[ReNode, String] {
  let parts : Array[ReNode] = []
  while true {
    match self.peek() {
      None | Some('|') | Some(')') => break
      Some(_) =>
        match self.parse_quantified() {
          Ok(n) => parts.push(n)
          Err(e) => return Err(e)
        }
    }
  }
  if parts.length() == 0 {
    Ok(Empty)
  } else if parts.length() == 1 {
    Ok(parts[0])
  } else {
    Ok(Seq(parts))
  }
}

///|
fn ReParser::parse_alt(self : ReParser) -> Result[ReNode, String] {
  let branches : Array[ReNode] = []
  match self.parse_seq() {
    Ok(first) => branches.push(first)
    Err(e) => return Err(e)
  }
  while true {
    match self.peek() {
      Some('|') => {
        self.pos = self.pos + 1
        match self.parse_seq() {
          Ok(next_b) => branches.push(next_b)
          Err(e) => return Err(e)
        }
      }
      _ => break
    }
  }
  if branches.length() == 1 {
    Ok(branches[0])
  } else {
    Ok(Alt(branches))
  }
}

///|
fn compile_node(node : ReNode, insts : Array[NfaInst]) -> Result[Unit, String] {
  if insts.length() > 65536 {
    return Err("compiled regex NFA exceeds size limit")
  }
  match node {
    Empty => Ok(())
    Literal(ch) => {
      insts.push(MatchChar(ch))
      Ok(())
    }
    Dot => {
      insts.push(MatchDot)
      Ok(())
    }
    CharClass(neg, atoms) => {
      insts.push(MatchClass(neg, atoms))
      Ok(())
    }
    StartAnchor => {
      insts.push(AssertStart)
      Ok(())
    }
    EndAnchor => {
      insts.push(AssertEnd)
      Ok(())
    }
    Seq(items) => {
      for item in items {
        match compile_node(item, insts) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      Ok(())
    }
    Alt(branches) => {
      if branches.length() == 0 {
        return Ok(())
      }
      if branches.length() == 1 {
        return compile_node(branches[0], insts)
      }
      let jump_patches : Array[Int] = []
      let mut prev_split = -1
      for i = 0; i < branches.length(); i = i + 1 {
        let is_last = i + 1 == branches.length()
        if !is_last {
          let split_pos = insts.length()
          if prev_split >= 0 {
            match insts[prev_split] {
              Split(a, _) => insts[prev_split] = Split(a, split_pos)
              _ => ()
            }
          }
          insts.push(Split(split_pos + 1, 0))
          prev_split = split_pos
        } else if prev_split >= 0 {
          let target = insts.length()
          match insts[prev_split] {
            Split(a, _) => insts[prev_split] = Split(a, target)
            _ => ()
          }
        }
        match compile_node(branches[i], insts) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        if !is_last {
          jump_patches.push(insts.length())
          insts.push(Jump(0))
        }
      }
      let end_pos = insts.length()
      for jp in jump_patches {
        insts[jp] = Jump(end_pos)
      }
      Ok(())
    }
    Repeat(inner, min_v, max_opt) => {
      if min_v > 1024 {
        return Err("regex repeat min bound too large")
      }
      for _i = 0; _i < min_v; _i = _i + 1 {
        match compile_node(inner, insts) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      match max_opt {
        None => {
          let split_pos = insts.length()
          insts.push(Split(0, 0))
          let body_start = insts.length()
          match compile_node(inner, insts) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
          insts.push(Jump(split_pos))
          let after = insts.length()
          insts[split_pos] = Split(body_start, after)
          Ok(())
        }
        Some(max_v) => {
          if max_v > 1024 {
            return Err("regex repeat max bound too large")
          }
          let extra = max_v - min_v
          for _i = 0; _i < extra; _i = _i + 1 {
            let split_pos = insts.length()
            insts.push(Split(0, 0))
            let body_start = insts.length()
            match compile_node(inner, insts) {
              Ok(_) => ()
              Err(e) => return Err(e)
            }
            let after = insts.length()
            insts[split_pos] = Split(body_start, after)
          }
          Ok(())
        }
      }
    }
  }
}

///| Compile a regular expression string into a Thompson NFA.
pub fn compile_regex(pattern : String) -> Result[Regex, String] {
  let parser : ReParser = { chars: str_to_chars(pattern), pos: 0 }
  let ast = match parser.parse_alt() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  if parser.pos != parser.chars.length() {
    return Err("unexpected character in regex at index " + parser.pos.to_string())
  }
  let insts : Array[NfaInst] = []
  match compile_node(ast, insts) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  insts.push(Accept)
  Ok({ pattern, insts })
}

///|
fn add_nfa_state(
  insts : Array[NfaInst],
  states : Array[Int],
  visited : Array[Int],
  gen : Int,
  start_pc : Int,
  pos : Int,
  len : Int,
) -> Bool {
  let work : Array[Int] = [start_pc]
  let mut accepted = false
  while work.length() > 0 {
    let pc = work.pop().unwrap()
    if pc < 0 || pc >= insts.length() {
      continue
    }
    if visited[pc] == gen {
      continue
    }
    visited[pc] = gen
    match insts[pc] {
      Accept => accepted = true
      Jump(t) => work.push(t)
      Split(t1, t2) => {
        work.push(t2)
        work.push(t1)
      }
      AssertStart => if pos == 0 { work.push(pc + 1) }
      AssertEnd => if pos == len { work.push(pc + 1) }
      MatchChar(_) | MatchDot | MatchClass(_, _) => states.push(pc)
    }
  }
  accepted
}

///| Test whether the compiled regular expression matches anywhere in `text` (ECMA-262 unanchored semantics).
pub fn Regex::is_match(self : Regex, text : String) -> Bool {
  let chars = str_to_chars(text)
  let len = chars.length()
  let n = self.insts.length()
  let visited = Array::make(n, 0)
  let mut gen = 1
  let mut curr : Array[Int] = []
  let mut next : Array[Int] = []

  if add_nfa_state(self.insts, curr, visited, gen, 0, 0, len) {
    return true
  }

  for pos = 0; pos < len; pos = pos + 1 {
    let ch = chars[pos]
    gen = gen + 1
    next.clear()
    for pc in curr {
      let matched = match self.insts[pc] {
        MatchChar(c) => ch == c
        MatchDot => ch != '\n' && ch != '\r'
        MatchClass(neg, atoms) => match_char_class(neg, atoms, ch)
        _ => false
      }
      if matched {
        if add_nfa_state(self.insts, next, visited, gen, pc + 1, pos + 1, len) {
          return true
        }
      }
    }
    // Allow unanchored match starting at pos + 1
    if add_nfa_state(self.insts, next, visited, gen, 0, pos + 1, len) {
      return true
    }
    let tmp = curr
    curr = next
    next = tmp
  }
  false
}

///| Convenience helper compiling `pattern` and matching against `text`.
pub fn regex_is_match(pattern : String, text : String) -> Result[Bool, String] {
  match compile_regex(pattern) {
    Ok(re) => Ok(re.is_match(text))
    Err(e) => Err(e)
  }
}
