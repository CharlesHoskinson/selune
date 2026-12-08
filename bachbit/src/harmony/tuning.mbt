///|
pub const MIDI_0_FREQ : Double = 8.17579891564371

///|
pub const TUNING_TABLE_SIZE : Int32 = 512

///|
pub const TUNING_TABLE_OFFSET : Int32 = 256

///|
#derive(Debug, Eq)
pub(all) enum TuningPitch {
  Ratio(num~ : Int64, den~ : Int64)
  Cents(Double)
}

///|
#derive(Debug, Eq)
pub(all) struct ScalaScale {
  description : String
  tones : FixedArray[TuningPitch]
}

///|
#derive(Debug, Eq)
pub(all) struct KeyboardMapping {
  map_size : Int32
  first_midi : Int32
  last_midi : Int32
  middle_note : Int32
  ref_note : Int32
  ref_freq_hz : Double
  formal_octave : Int32
  keys : FixedArray[Int32]
}

///|
pub suberror TuningError {
  InvalidSclHeader(String)
  InvalidNoteCount(String)
  InvalidPitchLine(line~ : Int32, msg~ : String)
  ZeroOrNegativeRatio(line~ : Int32)
  NegativeCents(line~ : Int32)
  InvalidKbmLine(line~ : Int32, msg~ : String)
  UnmappedReferenceKey(midi~ : Int32)
  InvalidReferenceFreq(Double)
  InvalidMidiRange(first~ : Int32, last~ : Int32)
  EmptyScale
}

///|
pub struct TuningTable {
  priv freq_table : FixedArray[Double]
  priv log2_table : FixedArray[Double]
  priv deg_table : FixedArray[Int32]
  equave_ratio : Double
  ref_note : Int32
  ref_freq_hz : Double
}

///|
pub fn mod_pos(a : Int32, n : Int32) -> Int32 {
  let r = a % n
  if r < 0 {
    r + n
  } else {
    r
  }
}

///|
pub fn floor_div(a : Int32, n : Int32) -> Int32 {
  let q = a / n
  let r = a % n
  if r < 0 {
    q - 1
  } else {
    q
  }
}

///|
pub fn TuningPitch::to_ratio(self : TuningPitch) -> Double {
  match self {
    Ratio(num~, den~) => num.to_double() / den.to_double()
    Cents(c) => @math.pow(2.0, c / 1200.0)
  }
}

///|
pub fn TuningPitch::to_cents(self : TuningPitch) -> Double {
  match self {
    Ratio(num~, den~) => 1200.0 * @math.log2(num.to_double() / den.to_double())
    Cents(c) => c
  }
}

///|
fn trim_ascii(s : StringView) -> StringView {
  s.trim(chars=" \t\r\n")
}

///|
fn first_token(s : StringView) -> StringView {
  let trimmed = trim_ascii(s)
  let len = trimmed.length()
  let mut end_idx = len
  for i = 0; i < len; i = i + 1 {
    let cu = trimmed[i]
    if cu == ' ' || cu == '\t' || cu == '\r' || cu == '\n' {
      end_idx = i
      break
    }
  }
  trimmed[0:end_idx]
}

///|
fn contains_ascii(s : StringView, target : UInt16) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    if s[i] == target {
      return true
    }
  }
  false
}

///|
fn parse_scl_pitch_token(
  tok : StringView,
  line_no : Int32,
) -> TuningPitch raise TuningError {
  if tok.length() == 0 {
    raise TuningError::InvalidPitchLine(line=line_no, msg="empty pitch token")
  }
  if contains_ascii(tok, '.') {
    let cents = @string.parse_double(tok) catch {
      _ =>
        raise TuningError::InvalidPitchLine(
          line=line_no,
          msg="invalid cents value",
        )
    }
    if cents.is_nan() || cents.is_inf() {
      raise TuningError::InvalidPitchLine(
        line=line_no,
        msg="non-finite cents value",
      )
    }
    if cents < 0.0 {
      raise TuningError::NegativeCents(line=line_no)
    }
    return Cents(cents)
  }
  if contains_ascii(tok, '/') {
    let mut slash_pos = -1
    let mut slash_count = 0
    for i = 0; i < tok.length(); i = i + 1 {
      if tok[i] == '/' {
        slash_pos = i
        slash_count = slash_count + 1
      }
    }
    if slash_count != 1 || slash_pos <= 0 || slash_pos >= tok.length() - 1 {
      raise TuningError::InvalidPitchLine(
        line=line_no,
        msg="malformed ratio syntax",
      )
    }
    let num_view = tok[0:slash_pos]
    let den_view = tok[slash_pos + 1:tok.length()]
    let num = @string.parse_int64(num_view, radix=10) catch {
      _ =>
        raise TuningError::InvalidPitchLine(
          line=line_no,
          msg="invalid ratio numerator",
        )
    }
    let den = @string.parse_int64(den_view, radix=10) catch {
      _ =>
        raise TuningError::InvalidPitchLine(
          line=line_no,
          msg="invalid ratio denominator",
        )
    }
    if num <= 0L || den <= 0L {
      raise TuningError::ZeroOrNegativeRatio(line=line_no)
    }
    return Ratio(num~, den~)
  }
  let n = @string.parse_int64(tok, radix=10) catch {
    _ =>
      raise TuningError::InvalidPitchLine(
        line=line_no,
        msg="invalid integer ratio",
      )
  }
  if n <= 0L {
    raise TuningError::ZeroOrNegativeRatio(line=line_no)
  }
  Ratio(num=n, den=1L)
}

///|
pub fn parse_scl(input : String) -> ScalaScale raise TuningError {
  let raw_lines = input.split("\n").collect()
  let mut line_no : Int32 = 0
  let mut have_desc = false
  let mut desc = ""
  let mut have_count = false
  let mut declared_count : Int32 = 0
  let parsed_tones : Array[TuningPitch] = []
  for raw in raw_lines {
    line_no = line_no + 1
    let trimmed = trim_ascii(raw)
    if trimmed.length() > 0 && trimmed[0] == '!' {
      continue
    }
    if !have_desc {
      have_desc = true
      desc = trimmed.to_owned()
      continue
    }
    if !have_count {
      if trimmed.length() == 0 {
        raise TuningError::InvalidNoteCount("empty note count line")
      }
      let tok = first_token(trimmed)
      let cnt = @string.parse_int(tok, radix=10) catch {
        _ =>
          raise TuningError::InvalidNoteCount(
            "non-integer note count: " + tok.to_owned(),
          )
      }
      if cnt <= 0 || cnt > 4096 {
        raise TuningError::InvalidNoteCount(
          "note count out of range: " + cnt.to_string(),
        )
      }
      declared_count = cnt
      have_count = true
      continue
    }
    if trimmed.length() == 0 {
      continue
    }
    let tok = first_token(trimmed)
    let pitch = parse_scl_pitch_token(tok, line_no)
    parsed_tones.push(pitch)
  }
  if !have_desc || !have_count {
    raise TuningError::InvalidSclHeader(
      "missing Scala description or note count header",
    )
  }
  if parsed_tones.length() != declared_count {
    raise TuningError::InvalidNoteCount(
      "declared " +
      declared_count.to_string() +
      " notes, found " +
      parsed_tones.length().to_string(),
    )
  }
  let equave = parsed_tones[parsed_tones.length() - 1].to_ratio()
  if equave.is_nan() || equave.is_inf() || equave <= 0.0 {
    raise TuningError::InvalidPitchLine(
      line=line_no,
      msg="non-positive formal octave ratio",
    )
  }
  let tones = FixedArray::makei(parsed_tones.length(), i => parsed_tones[i])
  { description: desc, tones, }
}

///|
pub fn parse_kbm(input : String) -> KeyboardMapping raise TuningError {
  let raw_lines = input.split("\n").collect()
  let non_comment : Array[(Int32, StringView)] = []
  let mut line_no : Int32 = 0
  for raw in raw_lines {
    line_no = line_no + 1
    let trimmed = trim_ascii(raw)
    if trimmed.length() == 0 {
      continue
    }
    if trimmed[0] == '!' {
      continue
    }
    non_comment.push((line_no, trimmed))
  }
  if non_comment.length() < 7 {
    raise TuningError::InvalidKbmLine(
      line=0,
      msg="KBM requires at least 7 header lines",
    )
  }
  fn parse_i32_entry(idx : Int32) -> Int32 raise TuningError {
    let (ln, view) = non_comment[idx]
    let tok = first_token(view)
    @string.parse_int(tok, radix=10) catch {
      _ =>
        raise TuningError::InvalidKbmLine(
          line=ln,
          msg="expected integer in KBM header",
        )
    }
  }

  let map_size = parse_i32_entry(0)
  let first_midi = parse_i32_entry(1)
  let last_midi = parse_i32_entry(2)
  let middle_note = parse_i32_entry(3)
  let ref_note = parse_i32_entry(4)
  let (freq_ln, freq_view) = non_comment[5]
  let freq_tok = first_token(freq_view)
  let ref_freq_hz = @string.parse_double(freq_tok) catch {
    _ =>
      raise TuningError::InvalidKbmLine(
        line=freq_ln,
        msg="expected floating-point reference frequency",
      )
  }
  let formal_octave = parse_i32_entry(6)
  if map_size < 0 || map_size > 128 {
    raise TuningError::InvalidKbmLine(
      line=non_comment[0].0,
      msg="KBM map size out of range",
    )
  }
  if first_midi > last_midi {
    raise TuningError::InvalidMidiRange(first=first_midi, last=last_midi)
  }
  if ref_freq_hz.is_nan() || ref_freq_hz.is_inf() || ref_freq_hz <= 0.0 {
    raise TuningError::InvalidReferenceFreq(ref_freq_hz)
  }
  let key_entries : Array[Int32] = []
  for i = 7; i < non_comment.length(); i = i + 1 {
    let (ln, view) = non_comment[i]
    let tok = first_token(view)
    if tok == "x" || tok == "X" {
      key_entries.push(-1)
    } else {
      let deg = @string.parse_int(tok, radix=10) catch {
        _ =>
          raise TuningError::InvalidKbmLine(
            line=ln,
            msg="expected scale degree integer or 'x'",
          )
      }
      key_entries.push(deg)
    }
  }
  let keys = if map_size == 0 {
    FixedArray::make(0, 0)
  } else {
    FixedArray::makei(map_size, i => {
      if i < key_entries.length() {
        key_entries[i]
      } else {
        -1
      }
    })
  }
  {
    map_size,
    first_midi,
    last_midi,
    middle_note,
    ref_note,
    ref_freq_hz,
    formal_octave,
    keys,
  }
}

///|
pub fn default_kbm(
  ref_note~ : Int32 = 69,
  ref_freq_hz~ : Double = 440.0,
  middle_note~ : Int32 = 60,
) -> KeyboardMapping {
  {
    map_size: 0,
    first_midi: 0,
    last_midi: 127,
    middle_note,
    ref_note,
    ref_freq_hz,
    formal_octave: 0,
    keys: FixedArray::make(0, 0),
  }
}

///|
pub fn edo_scale(
  divisions : Int32,
  equave_num~ : Int64 = 2L,
  equave_den~ : Int64 = 1L,
) -> ScalaScale raise TuningError {
  if divisions <= 0 || divisions > 4096 {
    raise TuningError::InvalidNoteCount("invalid EDO divisions")
  }
  if equave_num <= 0L || equave_den <= 0L {
    raise TuningError::ZeroOrNegativeRatio(line=1)
  }
  let equave_cents = 1200.0 *
    @math.log2(equave_num.to_double() / equave_den.to_double())
  let step_cents = equave_cents / divisions.to_double()
  let tones = FixedArray::makei(divisions, i => {
    if i == divisions - 1 {
      Ratio(num=equave_num, den=equave_den)
    } else {
      Cents(step_cents * (i + 1).to_double())
    }
  })
  {
    description: divisions.to_string() +
    "-EDO (" +
    equave_num.to_string() +
    "/" +
    equave_den.to_string() +
    ")",
    tones,
  }
}

///|
pub fn scale_12_edo() -> ScalaScale {
  let tones = FixedArray::makei(12, i => {
    if i == 11 {
      Ratio(num=2L, den=1L)
    } else {
      Cents(100.0 * (i + 1).to_double())
    }
  })
  { description: "12-EDO Standard Equal Temperament", tones, }
}

///|
pub fn scale_19_edo() -> ScalaScale {
  let step = 1200.0 / 19.0
  let tones = FixedArray::makei(19, i => {
    if i == 18 {
      Ratio(num=2L, den=1L)
    } else {
      Cents(step * (i + 1).to_double())
    }
  })
  { description: "19-EDO Meantone Equal Temperament", tones, }
}

///|
pub fn scale_31_edo() -> ScalaScale {
  let step = 1200.0 / 31.0
  let tones = FixedArray::makei(31, i => {
    if i == 30 {
      Ratio(num=2L, den=1L)
    } else {
      Cents(step * (i + 1).to_double())
    }
  })
  { description: "31-EDO Quarter-Comma Meantone Approximation", tones, }
}

///|
pub fn scale_5_limit_ji() -> ScalaScale {
  let tones : FixedArray[TuningPitch] = [
    Ratio(num=16L, den=15L),
    Ratio(num=9L, den=8L),
    Ratio(num=6L, den=5L),
    Ratio(num=5L, den=4L),
    Ratio(num=4L, den=3L),
    Ratio(num=45L, den=32L),
    Ratio(num=3L, den=2L),
    Ratio(num=8L, den=5L),
    Ratio(num=5L, den=3L),
    Ratio(num=9L, den=5L),
    Ratio(num=15L, den=8L),
    Ratio(num=2L, den=1L),
  ]
  { description: "12-tone 5-limit Just Intonation", tones, }
}

///|
pub fn scale_bohlen_pierce() -> ScalaScale {
  let tritave_cents = 1200.0 * @math.log2(3.0)
  let step = tritave_cents / 13.0
  let tones = FixedArray::makei(13, i => {
    if i == 12 {
      Ratio(num=3L, den=1L)
    } else {
      Cents(step * (i + 1).to_double())
    }
  })
  { description: "Bohlen-Pierce 13-ED3 Equal Temperament", tones, }
}

///|
fn degree_ratio(scale : ScalaScale, degree : Int32) -> Double {
  let n = scale.tones.length()
  let equave = scale.tones[n - 1].to_ratio()
  let oct = floor_div(degree, n)
  let rem = mod_pos(degree, n)
  let in_oct = if rem == 0 { 1.0 } else { scale.tones[rem - 1].to_ratio() }
  @math.pow(equave, oct.to_double()) * in_oct
}

///|
fn mapped_logical_degree(
  kbm : KeyboardMapping,
  scale_len : Int32,
  midi : Int32,
) -> Int32? {
  if kbm.map_size == 0 {
    return Some(midi - kbm.middle_note)
  }
  let formal_oct = if kbm.formal_octave == 0 {
    scale_len
  } else {
    kbm.formal_octave
  }
  let delta = midi - kbm.middle_note
  let oct = floor_div(delta, kbm.map_size)
  let slot = mod_pos(delta, kbm.map_size)
  if slot >= kbm.keys.length() {
    return None
  }
  let deg_in_map = kbm.keys[slot]
  if deg_in_map < 0 {
    return None
  }
  Some(oct * formal_oct + deg_in_map)
}

///|
pub fn TuningTable::compile(
  scale : ScalaScale,
  kbm~ : KeyboardMapping = default_kbm(),
) -> TuningTable raise TuningError {
  let n = scale.tones.length()
  if n == 0 {
    raise TuningError::EmptyScale
  }
  if kbm.ref_freq_hz.is_nan() ||
    kbm.ref_freq_hz.is_inf() ||
    kbm.ref_freq_hz <= 0.0 {
    raise TuningError::InvalidReferenceFreq(kbm.ref_freq_hz)
  }
  if kbm.first_midi > kbm.last_midi {
    raise TuningError::InvalidMidiRange(
      first=kbm.first_midi,
      last=kbm.last_midi,
    )
  }
  let equave = scale.tones[n - 1].to_ratio()
  if equave.is_nan() || equave.is_inf() || equave <= 0.0 {
    raise TuningError::InvalidPitchLine(line=n, msg="non-positive equave ratio")
  }
  guard mapped_logical_degree(kbm, n, kbm.ref_note) is Some(ref_deg) else {
    raise TuningError::UnmappedReferenceKey(midi=kbm.ref_note)
  }
  let ref_ratio = degree_ratio(scale, ref_deg)
  let base_deg0_hz = kbm.ref_freq_hz / ref_ratio
  let freq_table = FixedArray::make(TUNING_TABLE_SIZE, 440.0)
  let log2_table = FixedArray::make(TUNING_TABLE_SIZE, 0.0)
  let deg_table = FixedArray::make(TUNING_TABLE_SIZE, -1)
  for idx = 0; idx < TUNING_TABLE_SIZE; idx = idx + 1 {
    let midi = idx - TUNING_TABLE_OFFSET
    match mapped_logical_degree(kbm, n, midi) {
      Some(deg) => {
        let hz = base_deg0_hz * degree_ratio(scale, deg)
        freq_table[idx] = hz
        log2_table[idx] = @math.log2(hz / MIDI_0_FREQ)
        deg_table[idx] = mod_pos(deg, n)
      }
      None => {
        // Unmapped key ('x'): mark deg_table = -1 and assign safe positive 12-TET fallback
        // before geometric interpolation pass below.
        let hz = 440.0 * @math.pow(2.0, (midi - 69).to_double() / 12.0)
        freq_table[idx] = hz
        log2_table[idx] = @math.log2(hz / MIDI_0_FREQ)
        deg_table[idx] = -1
      }
    }
  }
  // Interpolate unmapped ('x') slots smoothly in log-frequency space between nearest mapped keys
  for idx = 0; idx < TUNING_TABLE_SIZE; idx = idx + 1 {
    if deg_table[idx] < 0 {
      let mut lo = idx - 1
      while lo >= 0 && deg_table[lo] < 0 {
        lo = lo - 1
      }
      let mut hi = idx + 1
      while hi < TUNING_TABLE_SIZE && deg_table[hi] < 0 {
        hi = hi + 1
      }
      if lo >= 0 && hi < TUNING_TABLE_SIZE {
        let frac = (idx - lo).to_double() / (hi - lo).to_double()
        let lp = log2_table[lo] + frac * (log2_table[hi] - log2_table[lo])
        log2_table[idx] = lp
        freq_table[idx] = MIDI_0_FREQ * @math.pow(2.0, lp)
      }
    }
  }
  {
    freq_table,
    log2_table,
    deg_table,
    equave_ratio: equave,
    ref_note: kbm.ref_note,
    ref_freq_hz: kbm.ref_freq_hz,
  }
}

///|
pub fn TuningTable::from_scl_kbm(
  scl_text : String,
  kbm_text? : String,
) -> TuningTable raise TuningError {
  let scale = parse_scl(scl_text)
  let kbm = match kbm_text {
    Some(txt) => parse_kbm(txt)
    None => default_kbm()
  }
  TuningTable::compile(scale, kbm~)
}

///|
pub fn TuningTable::try_update(
  _existing : TuningTable,
  scl_text : String,
  kbm_text? : String,
) -> TuningTable raise TuningError {
  TuningTable::from_scl_kbm(scl_text, kbm_text?)
}

///|
pub fn TuningTable::freq_hz(self : TuningTable, midi : Int32) -> Double {
  let idx = midi + TUNING_TABLE_OFFSET
  if idx >= 0 && idx < TUNING_TABLE_SIZE {
    self.freq_table[idx]
  } else {
    let clamped = if idx < 0 { 0 } else { TUNING_TABLE_SIZE - 1 }
    let shift = idx - clamped
    self.freq_table[clamped] * @math.pow(2.0, shift.to_double() / 12.0)
  }
}

///|
pub fn TuningTable::log2_scaled(self : TuningTable, midi : Int32) -> Double {
  let idx = midi + TUNING_TABLE_OFFSET
  if idx >= 0 && idx < TUNING_TABLE_SIZE {
    self.log2_table[idx]
  } else {
    @math.log2(self.freq_hz(midi) / MIDI_0_FREQ)
  }
}

///|
pub fn TuningTable::scale_degree(self : TuningTable, midi : Int32) -> Int32 {
  let idx = midi + TUNING_TABLE_OFFSET
  if idx >= 0 && idx < TUNING_TABLE_SIZE {
    self.deg_table[idx]
  } else {
    -1
  }
}

///|
pub fn TuningTable::is_mapped(self : TuningTable, midi : Int32) -> Bool {
  self.scale_degree(midi) >= 0
}

///|
pub fn TuningTable::retune_cents(self : TuningTable, midi : Int32) -> Double {
  let eq_hz = 440.0 * @math.pow(2.0, (midi - 69).to_double() / 12.0)
  1200.0 * @math.log2(self.freq_hz(midi) / eq_hz)
}
