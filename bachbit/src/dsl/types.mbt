///|
#derive(Debug, Eq, Compare, Hash)
pub(all) struct TextSpan {
  start : Int
  end : Int
}

///|
pub fn TextSpan::new(start : Int, end : Int) -> TextSpan {
  { start, end }
}

///|
pub fn TextSpan::len(self : TextSpan) -> Int {
  if self.end >= self.start {
    self.end - self.start
  } else {
    0
  }
}

///|
#derive(Debug, Eq)
pub(all) struct TextEdit {
  span : TextSpan
  replacement : String
}

///|
#derive(Debug, Eq)
pub(all) struct LabeledSpan {
  span : TextSpan
  label : String
}

///|
#derive(Debug, Eq)
pub(all) enum Severity {
  Error
  Warning
  Info
}

///|
#derive(Debug, Eq)
pub(all) enum Applicability {
  MachineApplicable
  MaybeIncorrect
  HasPlaceholders
}

///|
#derive(Debug, Eq)
pub(all) enum DiagnosticCode {
  SyntaxError
  UnterminatedString
  UnexpectedToken
  UnknownDirective
  UnknownControl
  ControlOutOfRange
  InvalidArity
  InvalidArgument
  MiniNotationError
  FuelExhausted
  StaleRevision
  EmptySong
  DuplicateTrack
  LensTargetNotFound
  CyclicReference
  UnknownMotif
  UnknownHarmony
  UnknownSection
  InvalidDynamicMark
  InvalidSignalRange
  OrnamentFuelExceeded
  CounterpointConstraintFailed
}

///|
pub fn DiagnosticCode::code_str(self : DiagnosticCode) -> String {
  match self {
    SyntaxError => "W0001"
    UnterminatedString => "W0002"
    UnexpectedToken => "W0003"
    UnknownDirective => "W0004"
    UnknownControl => "W0005"
    ControlOutOfRange => "W0006"
    InvalidArity => "W0007"
    InvalidArgument => "W0008"
    MiniNotationError => "W0009"
    FuelExhausted => "W0010"
    StaleRevision => "W0011"
    EmptySong => "W0012"
    DuplicateTrack => "W0013"
    LensTargetNotFound => "W0014"
    CyclicReference => "W0015"
    UnknownMotif => "W0016"
    UnknownHarmony => "W0017"
    UnknownSection => "W0018"
    InvalidDynamicMark => "W0019"
    InvalidSignalRange => "W0020"
    OrnamentFuelExceeded => "W0021"
    CounterpointConstraintFailed => "W0022"
  }
}

///|
#derive(Debug, Eq)
pub(all) struct SuggestedFix {
  title : String
  applicability : Applicability
  edits : Array[TextEdit]
}

///|
#derive(Debug, Eq)
pub(all) struct Diagnostic {
  code : DiagnosticCode
  severity : Severity
  message : String
  primary_span : TextSpan
  secondary_spans : Array[LabeledSpan]
  notes : Array[String]
  fixes : Array[SuggestedFix]
}

///|
#derive(Debug, Eq)
pub(all) struct MasterConfig {
  ceiling_db : Double
  drive : Double
  gain : Double
  limiter : String
}

///|
pub fn MasterConfig::default() -> MasterConfig {
  { ceiling_db: -1.0, drive: 0.0, gain: 1.0, limiter: "soft" }
}

///|
#derive(Debug, Eq)
pub(all) struct SongHeader {
  tempo : Double
  bars : Int
  scale : String
  tuning : String
  seed : Int
  title : String
  master : MasterConfig
}

///|
pub fn SongHeader::default() -> SongHeader {
  {
    tempo: 120.0,
    bars: 4,
    scale: "C minor",
    tuning: "12edo",
    seed: 1,
    title: "Untitled",
    master: MasterConfig::default(),
  }
}

///|
#derive(Debug, Eq)
pub(all) enum ControlArg {
  Num(Double)
  Str(String)
  Ident(String)
}

///|
#derive(Debug, Eq)
pub(all) struct ControlCall {
  name : String
  canonical : String
  args : Array[ControlArg]
  span : TextSpan
}

///|
#derive(Debug, Eq)
pub(all) enum EventKind {
  Sound
  Note
  Chord
  Rest
}

///|
#derive(Debug, Eq)
pub(all) struct ParsedEvent {
  bar_start : Double
  bar_end : Double
  kind : EventKind
  value : String
  sample_index : Int
  span_id : Int
  source_span : TextSpan
}

///|
#derive(Debug, Eq)
pub(all) struct TrackParams {
  sound : String
  gain : Double
  pan : Double
  lpf : Double
  hpf : Double
  resonance : Double
  ftype : String
  fm : Double
  fmh : Double
  detune : Double
  attack : Double
  decay : Double
  sustain : Double
  release : Double
  room : Double
  rt60 : Double
  delay : Double
  delayfb : Double
  duck : Double
  orbit : Int
  cut : Int
  drive : Double
  voicing : Bool
  during_start : Double
  during_end : Double
  intensity_min : Double
  intensity_max : Double
}

///|
pub fn TrackParams::default(bars : Int) -> TrackParams {
  {
    sound: "sine",
    gain: 0.8,
    pan: 0.5,
    lpf: 20000.0,
    hpf: 20.0,
    resonance: 1.0,
    ftype: "svf",
    fm: 0.0,
    fmh: 1.0,
    detune: 0.0,
    attack: 0.005,
    decay: 0.1,
    sustain: 0.8,
    release: 0.1,
    room: 0.0,
    rt60: 1.5,
    delay: 0.0,
    delayfb: 0.3,
    duck: 0.0,
    orbit: 0,
    cut: 0,
    drive: 0.0,
    voicing: false,
    during_start: 0.0,
    during_end: bars.to_double(),
    intensity_min: 0.0,
    intensity_max: 1.0,
  }
}

///|
#derive(Debug, Eq)
pub(all) struct CompiledTrack {
  name : String
  label_span : TextSpan
  chain_span : TextSpan
  params : TrackParams
  controls : Array[ControlCall]
  events : Array[ParsedEvent]
}

///|
#derive(Debug, Eq)
pub(all) struct LiveSpan {
  id : Int
  span : TextSpan
  track : String
  valid : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct LiveSpanTable {
  spans : Array[LiveSpan]
}

///|
#derive(Debug, Eq)
pub(all) struct CompiledProgram {
  header : SongHeader
  tracks : Array[CompiledTrack]
  span_table : LiveSpanTable
  doc_rev : String
  total_events : Int
}

///|
#derive(Debug, Eq)
pub(all) struct CompileOutput {
  ok : Bool
  program : CompiledProgram?
  diagnostics : Array[Diagnostic]
  fuel_used : Int
  fuel_limit : Int
  doc_rev : String
}

///|
fn cu_utf8_len(s : String, cu_idx : Int) -> (Int, Int) {
  let cu = s[cu_idx].to_int()
  if cu < 0x80 {
    (1, 1)
  } else if cu < 0x800 {
    (1, 2)
  } else if cu >= 0xD800 && cu <= 0xDBFF && cu_idx + 1 < s.length() {
    let next_cu = s[cu_idx + 1].to_int()
    if next_cu >= 0xDC00 && next_cu <= 0xDFFF {
      (2, 4)
    } else {
      (1, 3)
    }
  } else {
    (1, 3)
  }
}

///|
pub fn utf8_byte_len(s : String) -> Int {
  let n = s.length()
  let mut i = 0
  let mut bytes = 0
  while i < n {
    let (step, blen) = cu_utf8_len(s, i)
    i = i + step
    bytes = bytes + blen
  }
  bytes
}

///|
pub fn byte_offset_to_cu(s : String, byte_off : Int) -> Int {
  if byte_off <= 0 {
    return 0
  }
  let n = s.length()
  let mut i = 0
  let mut bytes = 0
  while i < n && bytes < byte_off {
    let (step, blen) = cu_utf8_len(s, i)
    if bytes + blen > byte_off {
      break
    }
    i = i + step
    bytes = bytes + blen
  }
  i
}

///|
pub fn slice_span(s : String, span : TextSpan) -> String {
  let total_bytes = utf8_byte_len(s)
  let st = if span.start < 0 {
    0
  } else if span.start > total_bytes {
    total_bytes
  } else {
    span.start
  }
  let en = if span.end < st {
    st
  } else if span.end > total_bytes {
    total_bytes
  } else {
    span.end
  }
  let cu_start = byte_offset_to_cu(s, st)
  let cu_end = byte_offset_to_cu(s, en)
  s.unsafe_substring(start=cu_start, end=cu_end)
}

///|
pub fn apply_text_edit(source : String, edit : TextEdit) -> String {
  let total_bytes = utf8_byte_len(source)
  let st = if edit.span.start < 0 {
    0
  } else if edit.span.start > total_bytes {
    total_bytes
  } else {
    edit.span.start
  }
  let en = if edit.span.end < st {
    st
  } else if edit.span.end > total_bytes {
    total_bytes
  } else {
    edit.span.end
  }
  let cu_start = byte_offset_to_cu(source, st)
  let cu_end = byte_offset_to_cu(source, en)
  let buf = StringBuilder()
  buf.write_string(source.unsafe_substring(start=0, end=cu_start))
  buf.write_string(edit.replacement)
  buf.write_string(source.unsafe_substring(start=cu_end, end=source.length()))
  buf.to_string()
}

///|
pub fn apply_text_edits(source : String, edits : Array[TextEdit]) -> String {
  if edits.length() == 0 {
    return source
  }
  let sorted : Array[TextEdit] = []
  for e in edits {
    sorted.push(e)
  }
  // Sort descending by start offset so earlier offsets stay valid as we apply edits.
  let len = sorted.length()
  for i = 0; i < len; i = i + 1 {
    for j = i + 1; j < len; j = j + 1 {
      let a = sorted[i]
      let b = sorted[j]
      if b.span.start > a.span.start ||
        (b.span.start == a.span.start && b.span.end > a.span.end) {
        sorted[i] = b
        sorted[j] = a
      }
    }
  }
  let mut cur = source
  for e in sorted {
    cur = apply_text_edit(cur, e)
  }
  cur
}

///|
fn hex_nibble(n : Int) -> Char {
  match n & 0xF {
    0 => '0'
    1 => '1'
    2 => '2'
    3 => '3'
    4 => '4'
    5 => '5'
    6 => '6'
    7 => '7'
    8 => '8'
    9 => '9'
    10 => 'a'
    11 => 'b'
    12 => 'c'
    13 => 'd'
    14 => 'e'
    _ => 'f'
  }
}

///|
fn write_u64_hex(buf : StringBuilder, v : UInt64) -> Unit {
  for shift = 60; shift >= 0; shift = shift - 4 {
    let nib = ((v >> shift) & 0xFUL).to_int()
    buf.write_char(hex_nibble(nib))
  }
}

///|
fn mix_byte(h1 : UInt64, h2 : UInt64, b : Int) -> (UInt64, UInt64) {
  let bu = b.to_uint64() & 0xFFUL
  let next1 = (h1 ^ bu) * 1099511628211UL
  let next2 = (h2 ^ (bu ^ 0x5AUL)) * 6364136223846793005UL + 1442695040888963407UL
  (next1, next2)
}

///|
pub fn compute_doc_rev(source : String) -> String {
  let mut h1 : UInt64 = 14695981039346656037UL
  let mut h2 : UInt64 = 0x9E3779B97F4A7C15UL
  let n = source.length()
  let mut i = 0
  while i < n {
    let cu = source[i].to_int()
    if cu < 0x80 {
      let (n1, n2) = mix_byte(h1, h2, cu)
      h1 = n1
      h2 = n2
      i = i + 1
    } else if cu < 0x800 {
      let (a1, a2) = mix_byte(h1, h2, 0xC0 | (cu >> 6))
      let (b1, b2) = mix_byte(a1, a2, 0x80 | (cu & 0x3F))
      h1 = b1
      h2 = b2
      i = i + 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < n {
      let lo = source[i + 1].to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
        let (a1, a2) = mix_byte(h1, h2, 0xF0 | (cp >> 18))
        let (b1, b2) = mix_byte(a1, a2, 0x80 | ((cp >> 12) & 0x3F))
        let (c1, c2) = mix_byte(b1, b2, 0x80 | ((cp >> 6) & 0x3F))
        let (d1, d2) = mix_byte(c1, c2, 0x80 | (cp & 0x3F))
        h1 = d1
        h2 = d2
        i = i + 2
      } else {
        let (a1, a2) = mix_byte(h1, h2, 0xE0 | (cu >> 12))
        let (b1, b2) = mix_byte(a1, a2, 0x80 | ((cu >> 6) & 0x3F))
        let (c1, c2) = mix_byte(b1, b2, 0x80 | (cu & 0x3F))
        h1 = c1
        h2 = c2
        i = i + 1
      }
    } else {
      let (a1, a2) = mix_byte(h1, h2, 0xE0 | (cu >> 12))
      let (b1, b2) = mix_byte(a1, a2, 0x80 | ((cu >> 6) & 0x3F))
      let (c1, c2) = mix_byte(b1, b2, 0x80 | (cu & 0x3F))
      h1 = c1
      h2 = c2
      i = i + 1
    }
  }
  let buf = StringBuilder()
  buf.write_string("rev-")
  write_u64_hex(buf, h1)
  write_u64_hex(buf, h2)
  buf.to_string()
}

///|
pub fn remap_live_spans(table : LiveSpanTable, edit : TextEdit) -> LiveSpanTable {
  let e_start = edit.span.start
  let e_end = edit.span.end
  let rep_len = utf8_byte_len(edit.replacement)
  let delta = rep_len - (e_end - e_start)
  let out : Array[LiveSpan] = []
  for ls in table.spans {
    if !ls.valid {
      out.push(ls)
    } else if ls.span.end <= e_start {
      // Completely before edit: untouched.
      out.push(ls)
    } else if ls.span.start >= e_end {
      // Completely after edit: shift monotonically.
      out.push({
        id: ls.id,
        span: { start: ls.span.start + delta, end: ls.span.end + delta },
        track: ls.track,
        valid: true,
      })
    } else {
      // Edit intersects this span: invalidate.
      out.push({ id: ls.id, span: ls.span, track: ls.track, valid: false })
    }
  }
  { spans: out }
}
