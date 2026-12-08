///|
#derive(Debug, Eq)
pub(all) struct SpelledPitch {
  step : Int32
  midi : Int32
  fifths_k : Int32
  has_octave : Bool
}

///|
#derive(Debug, Eq)
pub(all) struct Interval {
  steps : Int32
  semitones : Int32
}

///|
#derive(Debug, Eq)
pub(all) struct ScaleDef {
  name : String
  root : SpelledPitch
  intervals : FixedArray[Interval]
}

///|
#derive(Debug, Eq)
pub(all) enum ChordQuality {
  Major
  Minor
  Dominant7
  Major7
  Minor7
  MinorMajor7
  Diminished
  Diminished7
  HalfDiminished7
  Augmented
  Augmented7
  Sus2
  Sus4
  Dominant7Sus4
  Major6
  Minor6
  Power5
  Add9
  MinorAdd9
  Dominant9
  Major9
  Minor9
  Dominant11
  Minor11
  Dominant13
  Altered7
}

///|
#derive(Debug, Eq)
pub(all) struct ChordSymbol {
  root : SpelledPitch
  root_pc : Int32
  quality : ChordQuality
  quality_raw : String
  bass : SpelledPitch?
  bass_pc : Int32?
  tensions : Array[Int32]
  intervals : Array[Int32]
  pitch_classes : Array[Int32]
}

///|
pub suberror HarmonyError {
  InvalidNote(String)
  InvalidScale(String)
  InvalidChord(String)
  InvalidInterval(String)
}

///|
fn letter_to_idx(ch : Char) -> Int32? {
  match ch {
    'c' | 'C' => Some(0)
    'd' | 'D' => Some(1)
    'e' | 'E' => Some(2)
    'f' | 'F' => Some(3)
    'g' | 'G' => Some(4)
    'a' | 'A' => Some(5)
    'b' | 'B' => Some(6)
    _ => None
  }
}

///|
fn natural_semitone(letter_idx : Int32) -> Int32 {
  match letter_idx {
    0 => 0
    1 => 2
    2 => 4
    3 => 5
    4 => 7
    5 => 9
    _ => 11
  }
}

///|
fn natural_fifths_k(letter_idx : Int32) -> Int32 {
  // Line of fifths centered at C = 0: F=-1, C=0, G=1, D=2, A=3, E=4, B=5
  match letter_idx {
    0 => 0
    1 => 2
    2 => 4
    3 => -1
    4 => 1
    5 => 3
    _ => 5
  }
}

///|
fn letter_char(letter_idx : Int32) -> Char {
  match letter_idx {
    0 => 'C'
    1 => 'D'
    2 => 'E'
    3 => 'F'
    4 => 'G'
    5 => 'A'
    _ => 'B'
  }
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn chars_to_string(chars : Array[Char], start : Int32, end : Int32) -> String {
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    if ch >= 'A' && ch <= 'Z' {
      sb.write_char((ch.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
pub fn parse_note(
  name : String,
  default_octave~ : Int32 = 3,
) -> SpelledPitch raise HarmonyError {
  let trimmed = name.trim(chars=" \t\r\n").to_owned()
  let chars = trimmed.to_array()
  let len = chars.length()
  if len == 0 {
    raise HarmonyError::InvalidNote(name)
  }
  guard letter_to_idx(chars[0]) is Some(letter) else {
    raise HarmonyError::InvalidNote(name)
  }
  let mut idx = 1
  let mut alt : Int32 = 0
  while idx < len {
    let ch = chars[idx]
    if ch == '#' || ch == 's' {
      alt = alt + 1
      idx = idx + 1
    } else if ch == 'b' || ch == 'f' {
      alt = alt - 1
      idx = idx + 1
    } else {
      break
    }
  }
  let has_octave = idx < len
  let octave = if has_octave {
    let oct_str = chars_to_string(chars, idx, len)
    let mut j = 0
    if oct_str.length() == 0 {
      raise HarmonyError::InvalidNote(name)
    }
    let oct_chars = oct_str.to_array()
    if oct_chars[0] == '-' {
      if oct_chars.length() == 1 {
        raise HarmonyError::InvalidNote(name)
      }
      j = 1
    }
    while j < oct_chars.length() {
      if !is_ascii_digit(oct_chars[j]) {
        raise HarmonyError::InvalidNote(name)
      }
      j = j + 1
    }
    @string.parse_int(oct_str, radix=10) catch {
      _ => raise HarmonyError::InvalidNote(name)
    }
  } else {
    default_octave
  }
  let step = letter + 7 * octave
  let midi = 12 * (octave + 1) + natural_semitone(letter) + alt
  let fifths_k = natural_fifths_k(letter) + 7 * alt
  { step, midi, fifths_k, has_octave, }
}

///|
pub fn pitch_to_name(p : SpelledPitch) -> String {
  let letter = mod_pos(p.step, 7)
  let octave = floor_div(p.step, 7)
  let nat = 12 * (octave + 1) + natural_semitone(letter)
  let alt = p.midi - nat
  let sb = StringBuilder()
  sb.write_char(letter_char(letter))
  if alt > 0 {
    for _i = 0; _i < alt; _i = _i + 1 {
      sb.write_char('#')
    }
  } else if alt < 0 {
    for _i = 0; _i < -alt; _i = _i + 1 {
      sb.write_char('b')
    }
  }
  if p.has_octave {
    sb.write_string(octave.to_string())
  }
  sb.to_string()
}

///|
pub fn midi_to_note_name(midi : Int32, use_sharps~ : Bool = false) -> String {
  let pc = mod_pos(midi, 12)
  let octave = floor_div(midi, 12) - 1
  let pc_name = if use_sharps {
    match pc {
      0 => "C"
      1 => "C#"
      2 => "D"
      3 => "D#"
      4 => "E"
      5 => "F"
      6 => "F#"
      7 => "G"
      8 => "G#"
      9 => "A"
      10 => "A#"
      _ => "B"
    }
  } else {
    match pc {
      0 => "C"
      1 => "Db"
      2 => "D"
      3 => "Eb"
      4 => "E"
      5 => "F"
      6 => "Gb"
      7 => "G"
      8 => "Ab"
      9 => "A"
      10 => "Bb"
      _ => "B"
    }
  }
  pc_name + octave.to_string()
}

///|
pub fn transpose_pitch(p : SpelledPitch, iv : Interval) -> SpelledPitch {
  let new_step = p.step + iv.steps
  let new_midi = p.midi + iv.semitones
  let letter = mod_pos(new_step, 7)
  let oct = floor_div(new_step, 7)
  let nat = 12 * (oct + 1) + natural_semitone(letter)
  let alt = new_midi - nat
  let fifths_k = natural_fifths_k(letter) + 7 * alt
  { step: new_step, midi: new_midi, fifths_k, has_octave: p.has_octave, }
}

///|
/// Parses a standard interval string such as "3m", "5P", "-2M", "4A", "8P".
pub fn parse_interval(name : String) -> Interval raise HarmonyError {
  let trimmed = name.trim(chars=" \t\r\n").to_owned()
  let chars = trimmed.to_array()
  let len = chars.length()
  if len < 2 {
    raise HarmonyError::InvalidInterval(name)
  }
  let mut idx = 0
  let negative = if chars[0] == '-' {
    idx = 1
    true
  } else {
    false
  }
  let num_start = idx
  while idx < len && is_ascii_digit(chars[idx]) {
    idx = idx + 1
  }
  if idx == num_start || idx == len {
    raise HarmonyError::InvalidInterval(name)
  }
  let num_str = chars_to_string(chars, num_start, idx)
  let number = @string.parse_int(num_str, radix=10) catch {
    _ => raise HarmonyError::InvalidInterval(name)
  }
  if number < 1 {
    raise HarmonyError::InvalidInterval(name)
  }
  let qual = chars_to_string(chars, idx, len)
  let simple = (number - 1) % 7
  let octaves = (number - 1) / 7
  let is_perfect = simple == 0 || simple == 3 || simple == 4
  let offset = match qual {
    "P" =>
      if is_perfect {
        0
      } else {
        raise HarmonyError::InvalidInterval(name)
      }
    "M" =>
      if !is_perfect {
        0
      } else {
        raise HarmonyError::InvalidInterval(name)
      }
    "m" =>
      if !is_perfect {
        -1
      } else {
        raise HarmonyError::InvalidInterval(name)
      }
    "A" => 1
    "AA" => 2
    "d" => if is_perfect { -1 } else { -2 }
    "dd" => if is_perfect { -2 } else { -3 }
    _ => raise HarmonyError::InvalidInterval(name)
  }
  let steps = simple + 7 * octaves
  let semitones = natural_semitone(simple) + 12 * octaves + offset
  if negative {
    { steps: -steps, semitones: -semitones, }
  } else {
    { steps, semitones, }
  }
}

///|
fn iv(steps : Int32, semitones : Int32) -> Interval {
  { steps, semitones, }
}

///|
fn lookup_scale_intervals(canonical : String) -> FixedArray[Interval]? {
  match canonical {
    "major" | "ionian" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 4),
        iv(3, 5),
        iv(4, 7),
        iv(5, 9),
        iv(6, 11),
      ])
    "minor" | "aeolian" | "natural_minor" | "natural minor" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 3),
        iv(3, 5),
        iv(4, 7),
        iv(5, 8),
        iv(6, 10),
      ])
    "dorian" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 3),
        iv(3, 5),
        iv(4, 7),
        iv(5, 9),
        iv(6, 10),
      ])
    "phrygian" =>
      Some([
        iv(0, 0),
        iv(1, 1),
        iv(2, 3),
        iv(3, 5),
        iv(4, 7),
        iv(5, 8),
        iv(6, 10),
      ])
    "lydian" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 4),
        iv(3, 6),
        iv(4, 7),
        iv(5, 9),
        iv(6, 11),
      ])
    "mixolydian" | "dominant" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 4),
        iv(3, 5),
        iv(4, 7),
        iv(5, 9),
        iv(6, 10),
      ])
    "locrian" =>
      Some([
        iv(0, 0),
        iv(1, 1),
        iv(2, 3),
        iv(3, 5),
        iv(4, 6),
        iv(5, 8),
        iv(6, 10),
      ])
    "harmonic_minor" | "harmonic minor" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 3),
        iv(3, 5),
        iv(4, 7),
        iv(5, 8),
        iv(6, 11),
      ])
    "melodic_minor" | "melodic minor" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 3),
        iv(3, 5),
        iv(4, 7),
        iv(5, 9),
        iv(6, 11),
      ])
    "harmonic_major" | "harmonic major" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 4),
        iv(3, 5),
        iv(4, 7),
        iv(5, 8),
        iv(6, 11),
      ])
    "double_harmonic" | "double harmonic" | "byzantine" | "gypsy" =>
      Some([
        iv(0, 0),
        iv(1, 1),
        iv(2, 4),
        iv(3, 5),
        iv(4, 7),
        iv(5, 8),
        iv(6, 11),
      ])
    "pentatonic" | "major_pentatonic" | "major pentatonic" =>
      Some([iv(0, 0), iv(1, 2), iv(2, 4), iv(4, 7), iv(5, 9)])
    "minor_pentatonic" | "minor pentatonic" =>
      Some([iv(0, 0), iv(2, 3), iv(3, 5), iv(4, 7), iv(6, 10)])
    "blues" | "minor_blues" | "minor blues" =>
      Some([iv(0, 0), iv(2, 3), iv(3, 5), iv(4, 6), iv(4, 7), iv(6, 10)])
    "major_blues" | "major blues" =>
      Some([iv(0, 0), iv(1, 2), iv(2, 3), iv(2, 4), iv(4, 7), iv(5, 9)])
    "whole_tone" | "whole tone" =>
      Some([iv(0, 0), iv(1, 2), iv(2, 4), iv(3, 6), iv(4, 8), iv(5, 10)])
    "diminished" | "whole_half_diminished" | "whole-half diminished" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 3),
        iv(3, 5),
        iv(4, 6),
        iv(5, 8),
        iv(5, 9),
        iv(6, 11),
      ])
    "half_whole_diminished" | "half-whole diminished" | "dominant_diminished" =>
      Some([
        iv(0, 0),
        iv(1, 1),
        iv(2, 3),
        iv(2, 4),
        iv(3, 6),
        iv(4, 7),
        iv(5, 9),
        iv(6, 10),
      ])
    "augmented" =>
      Some([iv(0, 0), iv(1, 3), iv(2, 4), iv(4, 7), iv(4, 8), iv(6, 11)])
    "altered" | "super_locrian" | "super locrian" =>
      Some([
        iv(0, 0),
        iv(1, 1),
        iv(1, 3),
        iv(2, 4),
        iv(3, 6),
        iv(5, 8),
        iv(6, 10),
      ])
    "lydian_dominant" | "lydian dominant" | "overtone" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 4),
        iv(3, 6),
        iv(4, 7),
        iv(5, 9),
        iv(6, 10),
      ])
    "phrygian_dominant" | "phrygian dominant" | "freygish" | "spanish" =>
      Some([
        iv(0, 0),
        iv(1, 1),
        iv(2, 4),
        iv(3, 5),
        iv(4, 7),
        iv(5, 8),
        iv(6, 10),
      ])
    "hirajoshi" => Some([iv(0, 0), iv(1, 2), iv(2, 3), iv(4, 7), iv(5, 8)])
    "in_sen" | "in-sen" | "insen" =>
      Some([iv(0, 0), iv(1, 1), iv(3, 5), iv(4, 7), iv(6, 10)])
    "iwato" => Some([iv(0, 0), iv(1, 1), iv(3, 5), iv(4, 6), iv(6, 10)])
    "pelog" => Some([iv(0, 0), iv(1, 1), iv(2, 3), iv(4, 7), iv(5, 8)])
    "hungarian_minor" | "hungarian minor" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 3),
        iv(3, 6),
        iv(4, 7),
        iv(5, 8),
        iv(6, 11),
      ])
    "bebop" | "bebop_dominant" =>
      Some([
        iv(0, 0),
        iv(1, 2),
        iv(2, 4),
        iv(3, 5),
        iv(4, 7),
        iv(5, 9),
        iv(6, 10),
        iv(6, 11),
      ])
    "chromatic" =>
      Some([
        iv(0, 0),
        iv(1, 1),
        iv(1, 2),
        iv(2, 3),
        iv(2, 4),
        iv(3, 5),
        iv(4, 6),
        iv(4, 7),
        iv(5, 8),
        iv(5, 9),
        iv(6, 10),
        iv(6, 11),
      ])
    _ => None
  }
}

///|
pub fn scale_names() -> Array[String] {
  [
    "major", "minor", "dorian", "phrygian", "lydian", "mixolydian", "locrian", "harmonic_minor",
    "melodic_minor", "harmonic_major", "double_harmonic", "major_pentatonic", "minor_pentatonic",
    "minor_blues", "major_blues", "whole_tone", "diminished", "half_whole_diminished",
    "augmented", "altered", "lydian_dominant", "phrygian_dominant", "hirajoshi",
    "in_sen", "iwato", "pelog", "hungarian_minor", "bebop", "chromatic",
  ]
}

///|
fn split_words_colon_space(s : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  let mut has_chars = false
  for ch in s {
    if ch == ':' || ch == ' ' || ch == '\t' {
      if has_chars {
        out.push(sb.to_string())
        sb.reset()
        has_chars = false
      }
    } else {
      sb.write_char(ch)
      has_chars = true
    }
  }
  if has_chars {
    out.push(sb.to_string())
  }
  out
}

///|
pub fn get_scale(name : String) -> ScaleDef raise HarmonyError {
  let words = split_words_colon_space(name)
  if words.length() == 0 {
    raise HarmonyError::InvalidScale(name)
  }
  let (root, start_idx) = try {
    let p = parse_note(words[0])
    ({ ..p, has_octave: true, }, 1)
  } catch {
    _ => (parse_note("C3"), 0)
  }
  if start_idx >= words.length() {
    raise HarmonyError::InvalidScale(name)
  }
  let sb = StringBuilder()
  for i = start_idx; i < words.length(); i = i + 1 {
    if i > start_idx {
      sb.write_char(' ')
    }
    sb.write_string(ascii_lower(words[i]))
  }
  let key = sb.to_string()
  guard lookup_scale_intervals(key) is Some(intervals) else {
    raise HarmonyError::InvalidScale(name)
  }
  { name, root, intervals, }
}

///|
pub fn scale_degree(scale : ScaleDef, degree : Int32) -> SpelledPitch {
  let n = scale.intervals.length()
  let oct = floor_div(degree, n)
  let idx = mod_pos(degree, n)
  let base = transpose_pitch(scale.root, scale.intervals[idx])
  let step = base.step + 7 * oct
  let midi = base.midi + 12 * oct
  { step, midi, fifths_k: base.fifths_k, has_octave: true, }
}

///|
pub fn scale_midi_notes(
  scale : ScaleDef,
  degrees : Array[Int32],
) -> Array[Int32] {
  let out : Array[Int32] = []
  for d in degrees {
    out.push(scale_degree(scale, d).midi)
  }
  out
}

///|
fn quality_to_intervals(q : ChordQuality) -> Array[Int32] {
  match q {
    Major => [0, 4, 7]
    Minor => [0, 3, 7]
    Dominant7 => [0, 4, 7, 10]
    Major7 => [0, 4, 7, 11]
    Minor7 => [0, 3, 7, 10]
    MinorMajor7 => [0, 3, 7, 11]
    Diminished => [0, 3, 6]
    Diminished7 => [0, 3, 6, 9]
    HalfDiminished7 => [0, 3, 6, 10]
    Augmented => [0, 4, 8]
    Augmented7 => [0, 4, 8, 10]
    Sus2 => [0, 2, 7]
    Sus4 => [0, 5, 7]
    Dominant7Sus4 => [0, 5, 7, 10]
    Major6 => [0, 4, 7, 9]
    Minor6 => [0, 3, 7, 9]
    Power5 => [0, 7]
    Add9 => [0, 4, 7, 14]
    MinorAdd9 => [0, 3, 7, 14]
    Dominant9 => [0, 4, 7, 10, 14]
    Major9 => [0, 4, 7, 11, 14]
    Minor9 => [0, 3, 7, 10, 14]
    Dominant11 => [0, 5, 7, 10, 14]
    Minor11 => [0, 3, 7, 10, 14, 17]
    Dominant13 => [0, 4, 7, 10, 14, 21]
    Altered7 => [0, 4, 10, 15, 20]
  }
}

///|
fn parse_quality_core(
  q : String,
) -> (ChordQuality, Array[Int32]) raise HarmonyError {
  match q {
    "" | "M" | "maj" | "major" => (Major, [])
    "m" | "min" | "minor" | "-" => (Minor, [])
    "5" => (Power5, [])
    "6" => (Major6, [])
    "m6" | "min6" | "-6" => (Minor6, [])
    "69" => (Major6, [14])
    "7" => (Dominant7, [])
    "maj7" | "M7" | "^7" | "^" => (Major7, [])
    "m7" | "min7" | "-7" => (Minor7, [])
    "mM7" | "m^7" | "-^7" | "minmaj7" => (MinorMajor7, [])
    "dim" | "o" => (Diminished, [])
    "dim7" | "o7" => (Diminished7, [])
    "m7b5" | "-7b5" | "h7" | "h" => (HalfDiminished7, [])
    "aug" | "+" => (Augmented, [])
    "aug7" | "+7" | "7#5" => (Augmented7, [])
    "sus2" | "2" => (Sus2, [])
    "sus4" | "sus" => (Sus4, [])
    "7sus4" | "7sus" => (Dominant7Sus4, [])
    "add9" | "add2" => (Add9, [14])
    "madd9" | "-add9" => (MinorAdd9, [14])
    "9" => (Dominant9, [14])
    "maj9" | "M9" | "^9" => (Major9, [14])
    "m9" | "min9" | "-9" => (Minor9, [14])
    "11" | "9sus" | "9sus4" => (Dominant11, [14])
    "m11" | "-11" => (Minor11, [14, 17])
    "13" => (Dominant13, [14, 21])
    "maj13" | "M13" | "^13" => (Major9, [14, 21])
    "7alt" | "alt" => (Altered7, [15, 20])
    "7b9" => (Dominant7, [13])
    "7#9" => (Dominant7, [15])
    "7#11" => (Dominant7, [18])
    "7b13" => (Dominant7, [20])
    "7b5" => (Dominant7, [6])
    "maj7#11" | "^7#11" => (Major7, [18])
    _ => raise HarmonyError::InvalidChord("unknown chord quality: " + q)
  }
}

///|
fn parse_tension_token(tok : String) -> Int32 raise HarmonyError {
  match tok {
    "b9" => 13
    "9" | "add9" => 14
    "#9" => 15
    "11" | "add11" => 17
    "#11" => 18
    "b13" => 20
    "13" => 21
    "b5" => 6
    "#5" => 8
    _ => raise HarmonyError::InvalidChord("unknown tension: " + tok)
  }
}

///|
fn dedupe_sorted_pcs(root_pc : Int32, intervals : Array[Int32]) -> Array[Int32] {
  let seen = FixedArray::make(12, false)
  let pcs : Array[Int32] = []
  for iv_st in intervals {
    let pc = mod_pos(root_pc + iv_st, 12)
    if !seen[pc] {
      seen[pc] = true
      pcs.push(pc)
    }
  }
  pcs
}

///|
pub fn parse_chord_symbol(symbol : String) -> ChordSymbol raise HarmonyError {
  let trimmed = symbol.trim(chars=" \t\r\n").to_owned()
  if trimmed.length() == 0 {
    raise HarmonyError::InvalidChord(symbol)
  }
  // Split optional slash bass: e.g. "D/F#" or "C3:m7/G"
  let slash_parts = trimmed.split("/").collect()
  if slash_parts.length() > 2 {
    raise HarmonyError::InvalidChord(symbol)
  }
  let main_str = slash_parts[0].to_owned()
  let bass : SpelledPitch? = if slash_parts.length() == 2 {
    let b = parse_note(slash_parts[1].to_owned())
    Some(b)
  } else {
    None
  }
  // Support optional colon syntax "C3:m7"
  let colon_parts = main_str.split(":").collect()
  let (root, qual_with_parens) = if colon_parts.length() == 2 {
    let r = parse_note(colon_parts[0].to_owned())
    (r, colon_parts[1].to_owned())
  } else if colon_parts.length() == 1 {
    let chars = main_str.to_array()
    let len = chars.length()
    if len == 0 {
      raise HarmonyError::InvalidChord(symbol)
    }
    guard letter_to_idx(chars[0]) is Some(_) else {
      raise HarmonyError::InvalidChord(symbol)
    }
    let mut idx = 1
    while idx < len && (chars[idx] == '#' || chars[idx] == 'b') {
      idx = idx + 1
    }
    let root_str = chars_to_string(chars, 0, idx)
    let r = parse_note(root_str)
    let rest = chars_to_string(chars, idx, len)
    (r, rest)
  } else {
    raise HarmonyError::InvalidChord(symbol)
  }
  // Extract optional parenthesized tensions e.g. "7(b9,#11)"
  let extra_tensions : Array[Int32] = []
  let qual_chars = qual_with_parens.to_array()
  let mut lparen = -1
  let mut rparen = -1
  for i = 0; i < qual_chars.length(); i = i + 1 {
    if qual_chars[i] == '(' {
      lparen = i
    } else if qual_chars[i] == ')' {
      rparen = i
    }
  }
  let base_qual = if lparen >= 0 && rparen > lparen {
    let inner = chars_to_string(qual_chars, lparen + 1, rparen)
    for part in inner.split(",") {
      let tok = part.trim(chars=" \t").to_owned()
      if tok.length() > 0 {
        extra_tensions.push(parse_tension_token(tok))
      }
    }
    chars_to_string(qual_chars, 0, lparen) +
    chars_to_string(qual_chars, rparen + 1, qual_chars.length())
  } else if lparen >= 0 || rparen >= 0 {
    raise HarmonyError::InvalidChord(symbol)
  } else {
    qual_with_parens
  }
  let (quality, core_tensions) = parse_quality_core(base_qual)
  let tensions : Array[Int32] = []
  for t in core_tensions {
    tensions.push(t)
  }
  for t in extra_tensions {
    tensions.push(t)
  }
  let intervals = quality_to_intervals(quality)
  for t in extra_tensions {
    if t == 6 || t == 8 {
      // Replace natural fifth (7) if present
      let mut replaced = false
      for i = 0; i < intervals.length(); i = i + 1 {
        if intervals[i] == 7 {
          intervals[i] = t
          replaced = true
        }
      }
      if !replaced {
        intervals.push(t)
      }
    } else {
      let mut exists = false
      for iv_st in intervals {
        if iv_st == t {
          exists = true
        }
      }
      if !exists {
        intervals.push(t)
      }
    }
  }
  intervals.sort_by((a, b) => a - b)
  let root_pc = mod_pos(root.midi, 12)
  let bass_pc = match bass {
    Some(b) => Some(mod_pos(b.midi, 12))
    None => None
  }
  let pitch_classes = dedupe_sorted_pcs(root_pc, intervals)
  {
    root,
    root_pc,
    quality,
    quality_raw: qual_with_parens,
    bass,
    bass_pc,
    tensions,
    intervals,
    pitch_classes,
  }
}

///|
pub fn chord_root_midi_notes(
  chord : ChordSymbol,
  octave~ : Int32 = 3,
) -> Array[Int32] {
  let root_midi = if chord.root.has_octave {
    chord.root.midi
  } else {
    12 * (octave + 1) + chord.root_pc
  }
  let out : Array[Int32] = []
  match chord.bass_pc {
    Some(bpc) => {
      let bass_midi = root_midi - 1 - mod_pos(root_midi - 1 - bpc, 12)
      out.push(bass_midi)
    }
    None => ()
  }
  for iv_st in chord.intervals {
    out.push(root_midi + iv_st)
  }
  out
}
