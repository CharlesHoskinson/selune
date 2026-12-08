///|
pub const DEFAULT_V2_FUEL_LIMIT : Int = 100000

///|
fn clamp_d(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn dynamic_mark_velocity(mark : String) -> Double? {
  match mark {
    "ppp" => Some(0.31)
    "pp" => Some(0.39)
    "p" => Some(0.47)
    "mp" => Some(0.55)
    "mf" => Some(0.71)
    "f" => Some(0.79)
    "ff" => Some(0.87)
    "fff" => Some(0.95)
    "sfz" => Some(0.98)
    _ =>
      if mark.length() > 1 && mark[0].to_int() == 118 {
        match parse_double_str(mark.unsafe_substring(start=1, end=mark.length())) {
          Some(v) if v >= 0.0 && v <= 1.0 => Some(v)
          _ => None
        }
      } else {
        None
      }
  }
}

///|
fn stage_plane_from_str(name : String) -> @score.DepthPlane {
  match name {
    "sub" | "subdry" => @score.SubDry
    "fg" | "foreground" => @score.Foreground
    "bg" | "background" => @score.Background
    _ => @score.Midground
  }
}

///|
fn voicing_idiom_from_str(name : String) -> @harmony.VoicingIdiom {
  match name {
    "jazz" | "jazz_a" => @harmony.JazzRootlessA
    "jazz_b" => @harmony.JazzRootlessB
    "quartal" => @harmony.QuartalSoWhat
    "open" | "drop2" => @harmony.Drop2Open
    "upper" => @harmony.UpperStructure
    _ => @harmony.SatbChorale
  }
}

///|
fn groove_style_from_str(name : String) -> @perf.GrooveStyle {
  match name {
    "jazz" | "swing" => @perf.JazzSwing
    "funk" => @perf.FunkPocket
    "dilla" | "jdilla" => @perf.JDilla
    "samba" => @perf.SambaMsml
    "afrocuban" => @perf.AfroCubanSfl
    _ => @perf.Straight
  }
}

///|
fn kth_config_from_str(name : String) -> @perf.KthConfig? {
  match name {
    "literal" => Some(@perf.KthConfig::literal())
    "baroque" => Some(@perf.KthConfig::baroque())
    "jazz" => Some(@perf.KthConfig::jazz())
    "orchestral" => Some(@perf.KthConfig::orchestral())
    _ => None
  }
}

///|
fn resolve_scale_header(
  scale_str : String,
) -> (@harmony.ScaleDef, Int, Bool, @music.KeyMode, String) {
  let trimmed = scale_str.trim().to_owned()
  let mut root_str = "C"
  let mut mode_str = "minor"
  let mut sep = -1
  for i = 0; i < trimmed.length(); i = i + 1 {
    let c = trimmed[i].to_int()
    if c == 32 || c == 58 {
      sep = i
      break
    }
  }
  if sep > 0 && sep + 1 < trimmed.length() {
    root_str = trimmed.unsafe_substring(start=0, end=sep)
    mode_str = trimmed.unsafe_substring(start=sep + 1, end=trimmed.length()).trim().to_owned()
  }
  let is_minor = mode_str == "minor" || mode_str == "dorian" || mode_str == "phrygian" || mode_str == "locrian"
  let key_mode : @music.KeyMode = match mode_str {
    "major" | "ionian" => @music.Major
    "dorian" => @music.Dorian
    "phrygian" => @music.Phrygian
    "lydian" => @music.Lydian
    "mixolydian" => @music.Mixolydian
    "locrian" => @music.Locrian
    _ => @music.Minor
  }
  let root_sp = @harmony.parse_note(root_str, default_octave=4) catch {
    _ => { step: 0, midi: 60, fifths_k: 0, has_octave: true }
  }
  let key_pc = @harmony.mod_pos(root_sp.midi, 12)
  let colon_key = root_str + ":" + mode_str
  let scale_def : @harmony.ScaleDef = @harmony.get_scale(colon_key) catch {
    _ =>
      @harmony.get_scale(trimmed) catch {
        _ =>
          @harmony.get_scale("C:minor") catch {
            _ =>
              {
                name: "C:minor",
                root: root_sp,
                intervals: [
                  { steps: 0, semitones: 0 },
                  { steps: 1, semitones: 2 },
                  { steps: 2, semitones: 3 },
                  { steps: 3, semitones: 5 },
                  { steps: 4, semitones: 7 },
                  { steps: 5, semitones: 8 },
                  { steps: 6, semitones: 10 },
                ],
              }
          }
      }
  }
  (scale_def, key_pc, is_minor, key_mode, mode_str)
}

///|
fn scale_pcs_of(scale_def : @harmony.ScaleDef) -> Array[Int] {
  let root_pc = @harmony.mod_pos(scale_def.root.midi, 12)
  let pcs : Array[Int] = []
  for iv in scale_def.intervals {
    pcs.push(@harmony.mod_pos(root_pc + iv.semitones, 12))
  }
  if pcs.length() == 0 {
    [0, 2, 3, 5, 7, 8, 10]
  } else {
    pcs
  }
}

///|
fn track_decl_ident(track_nd : CstNode) -> CstToken? {
  let mut saw_track_kw = false
  for el in track_nd.children {
    match el {
      Tok(t) if t.kind == Ident =>
        if !saw_track_kw && t.text == "track" {
          saw_track_kw = true
        } else {
          return Some(t)
        }
      _ => ()
    }
  }
  None
}

///|
fn block_name_ident(block_nd : CstNode) -> CstToken? {
  let mut saw_kw = false
  for el in block_nd.children {
    match el {
      Tok(t) if t.kind == Ident =>
        if !saw_kw {
          saw_kw = true
        } else {
          return Some(t)
        }
      _ => ()
    }
  }
  None
}

///|
fn binding_name_ident(decl_nd : CstNode) -> CstToken? {
  block_name_ident(decl_nd)
}

///|
fn block_kv_map(block_nd : CstNode) -> Map[String, CstNode] {
  let out : Map[String, CstNode] = Map([])
  for el in block_nd.children {
    match el {
      Node(entry) if entry.kind == BlockEntry =>
        match first_token_of_kind(entry, Ident) {
          Some(k_tok) =>
            for eel in entry.children {
              match eel {
                Node(val_nd) => {
                  out[k_tok.text] = val_nd
                  break
                }
                _ => ()
              }
            }
          None => ()
        }
      _ => ()
    }
  }
  out
}

///|
fn cst_has_v2_constructs(node : CstNode) -> Bool {
  match node.kind {
    TempoMapBlock
    | HarmonyBlock
    | MotifDecl
    | LetDecl
    | FugueBlock
    | CanonBlock
    | SectionBlock
    | ArrangeStmt
    | StageBlock
    | NamedArg
    | BinaryExpr
    | ParenExpr
    | ArrayLit
    | BlockEntry => return true
    HeaderDirective =>
      match first_token_of_kind(node, Ident) {
        Some(t) if t.text == "groove" || t.text == "kth" => return true
        _ => ()
      }
    TrackDecl =>
      match first_token_of_kind(node, Ident) {
        Some(t) if t.text == "track" => return true
        _ => ()
      }
    IdentRef =>
      match first_token_of_kind(node, Ident) {
        Some(t) =>
          if t.text == "sine" ||
            t.text == "tri" ||
            t.text == "saw" ||
            t.text == "cosine" ||
            t.text == "perlin" ||
            t.text == "rand" {
            return true
          }
        None => ()
      }
    MethodCall =>
      match first_token_of_kind(node, Ident) {
        Some(t) =>
          if t.text == "stage" ||
            t.text == "body" ||
            t.text == "exciter" ||
            t.text == "coupled" ||
            t.text == "mod" ||
            t.text == "vintage" ||
            t.text == "chorus" ||
            t.text == "rit" ||
            t.text == "humanize" ||
            t.text == "breath" ||
            t.text == "dyn" ||
            t.text == "cresc" ||
            t.text == "dim" ||
            t.text == "wt" ||
            t.text == "transpose" ||
            t.text == "diatonic" ||
            t.text == "invert" ||
            t.text == "retro" ||
            t.text == "canon" ||
            t.text == "whenmod" ||
            t.text == "chunk" ||
            t.text == "off" ||
            t.text == "jux" ||
            t.text == "over" ||
            t.text == "vel" ||
            t.text == "art" ||
            t.text == "range" ||
            t.text == "rangex" {
            return true
          }
        None => ()
      }
    CallExpr =>
      match first_token_of_kind(node, Ident) {
        Some(t) =>
          if t.text == "arp" ||
            t.text == "bass_root" ||
            t.text == "chords" ||
            t.text == "counterpoint" ||
            t.text == "pink_melody" ||
            t.text == "lsys" ||
            t.text == "oracle" ||
            t.text == "sieve" ||
            t.text == "tonnetz_arch" ||
            t.text == "ramp" ||
            t.text == "env" ||
            t.text == "perlin2" ||
            t.text == "perlin" ||
            t.text == "phrase" {
            return true
          }
        None => ()
      }
    Literal =>
      match extract_literal_token(node) {
        Some(t) if t.kind == StringLit => {
          let inner = unquote_string(t.text)
          if inner.contains("<{") ||
            inner.contains(">{") ||
            inner.contains(":pp") ||
            inner.contains(":mp") ||
            inner.contains(":mf") ||
            inner.contains(":ff") ||
            inner.contains(":f") ||
            inner.contains(":p") ||
            inner.contains(":tr") ||
            inner.contains(":mord") ||
            inner.contains(":turn") ||
            inner.contains(":grace") ||
            inner.contains("^") ||
            inner.contains(".") ||
            inner.contains("-") {
            // Check whether it's an expressive note string (avoid flagging plain decimal strings or filenames)
            if inner.contains("<{") ||
              inner.contains(">{") ||
              inner.contains(":pp") ||
              inner.contains(":mp") ||
              inner.contains(":mf") ||
              inner.contains(":ff") ||
              inner.contains(":tr") ||
              inner.contains(":mord") ||
              inner.contains(":turn") ||
              inner.contains(":grace") ||
              inner.contains("^") {
              return true
            }
          }
        }
        _ => ()
      }
    _ => ()
  }
  for el in node.children {
    match el {
      Node(ch) =>
        if cst_has_v2_constructs(ch) {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
fn parse_tempo_map_block(
  node : CstNode,
  default_bpm : Double,
  total_bars : Int,
) -> @score.TempoMap {
  let raw_pts : Array[(Double, Double, Double, @score.TempoCurveKind)] = []
  for el in node.children {
    match el {
      Node(entry) if entry.kind == BlockEntry => {
        let mut bar_v = 0.0
        let mut got_bar = false
        let nums : Array[Double] = []
        let mut curve_k = @score.TempoCurveKind::Step
        let mut has_arrow = false
        for eel in entry.children {
          match eel {
            Tok(t) if t.kind == Number && !got_bar =>
              match parse_double_str(t.text) {
                Some(b) => {
                  bar_v = b
                  got_bar = true
                }
                None => ()
              }
            Tok(t) if t.kind == Arrow => has_arrow = true
            Node(ch) if ch.kind == Literal =>
              match node_to_double(ch) {
                Some(v) => nums.push(v)
                None => ()
              }
            Node(ch) if ch.kind == ParenExpr =>
              for pel in ch.children {
                match pel {
                  Node(pnd) =>
                    match node_to_string(pnd) {
                      Some(cs) =>
                        curve_k = match cs {
                          "linear" | "lin" => @score.TempoCurveKind::Linear
                          "smooth" => @score.TempoCurveKind::Smooth
                          "exp" | "exponential" => @score.TempoCurveKind::Exp
                          _ => @score.TempoCurveKind::Step
                        }
                      None => ()
                    }
                  _ => ()
                }
              }
            _ => ()
          }
        }
        if got_bar && nums.length() >= 1 {
          let sb = clamp_d(nums[0], 20.0, 999.0)
          let eb = if has_arrow && nums.length() >= 2 {
            clamp_d(nums[1], 20.0, 999.0)
          } else {
            sb
          }
          let ck = if has_arrow && curve_k == @score.TempoCurveKind::Step {
            @score.TempoCurveKind::Linear
          } else {
            curve_k
          }
          raw_pts.push((bar_v, sb, eb, ck))
        }
      }
      _ => ()
    }
  }
  if raw_pts.length() == 0 {
    return @score.TempoMap::constant(default_bpm)
  }
  // Sort by bar index ascending
  let n = raw_pts.length()
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      if raw_pts[j].0 < raw_pts[i].0 {
        let tmp = raw_pts[i]
        raw_pts[i] = raw_pts[j]
        raw_pts[j] = tmp
      }
    }
  }
  let segments : Array[@score.TempoSegment] = []
  let max_beats = (if total_bars < 1 { 4 } else { total_bars }).to_double() * 4.0
  for i = 0; i < n; i = i + 1 {
    let (bar_s, sb, eb, ck) = raw_pts[i]
    let start_beat = bar_s * 4.0
    let end_beat = if i + 1 < n {
      raw_pts[i + 1].0 * 4.0
    } else if max_beats > start_beat {
      max_beats
    } else {
      start_beat + 8.0
    }
    let final_eb = if eb != sb {
      eb
    } else if i + 1 < n && (ck == @score.TempoCurveKind::Smooth || ck == @score.TempoCurveKind::Linear || ck == @score.TempoCurveKind::Exp) {
      raw_pts[i + 1].1
    } else {
      sb
    }
    if end_beat > start_beat {
      segments.push({
        start_beat,
        end_beat,
        start_bpm: sb,
        end_bpm: final_eb,
        kind: ck,
      })
    }
  }
  { segments, default_bpm: raw_pts[0].1 }
}

///|
fn parse_stage_block(node : CstNode) -> StageConfig {
  let kv = block_kv_map(node)
  let mut cfg = StageConfig::default()
  match kv.get("tape") {
    Some(nd) =>
      match node_to_double(nd) {
        Some(v) => cfg = { ..cfg, tape_amount: clamp_d(v, 0.0, 1.0) }
        None => ()
      }
    None => ()
  }
  match kv.get("sympathetic_db") {
    Some(nd) =>
      match node_to_double(nd) {
        Some(v) => cfg = { ..cfg, sympathetic_db: clamp_d(v, -60.0, 0.0) }
        None => ()
      }
    None => ()
  }
  match kv.get("room_preset") {
    Some(nd) =>
      match node_to_string(nd) {
        Some(s) => cfg = { ..cfg, room_preset: s }
        None => ()
      }
    None => ()
  }
  cfg
}

///|
fn split_chord_tokens(raw : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for i = 0; i < raw.length(); i = i + 1 {
    let c = raw[i].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 || c == 60 || c == 62 || c == 124 || c == 91 || c == 93 || c == 44 {
      let s = buf.to_string()
      if s.length() > 0 && s != "~" {
        out.push(s)
      }
      buf.reset()
    } else {
      buf.write_string(raw.unsafe_substring(start=i, end=i + 1))
    }
  }
  let tail = buf.to_string()
  if tail.length() > 0 && tail != "~" {
    out.push(tail)
  }
  out
}

///|
fn spans_from_chord_list(
  chords : Array[String],
  key_pc : Int,
  mode_str : String,
) -> Array[@harmony.HarmonicSpan] {
  let spans : Array[@harmony.HarmonicSpan] = []
  for i = 0; i < chords.length(); i = i + 1 {
    let sym_str = chords[i]
    let cs = @harmony.parse_chord_symbol(sym_str) catch {
      _ =>
        @harmony.parse_chord_symbol("Cm") catch {
          _ => continue
        }
    }
    let onset = @time.Rat::from_int(i)
    let dur = @time.Rat::one()
    let is_last = i + 1 == chords.length()
    spans.push({
      onset,
      dur,
      symbol: sym_str,
      chord: cs,
      root_pc: cs.root_pc,
      quality: cs.quality,
      pitch_classes: cs.pitch_classes,
      key_pc,
      mode: mode_str,
      func: if is_last { @harmony.Dominant } else { @harmony.Tonic },
      cadence: if is_last { @harmony.CadAuth } else { @harmony.CadNone },
      tension: if is_last { 0.7 } else { 0.35 },
      let_group: None,
      is_secondary_dom: false,
      is_tonnetz_bridge: false,
    })
  }
  spans
}

///|
fn build_soprano_arc(n : Int, base_midi : Int) -> Array[Int] {
  let out : Array[Int] = []
  let denom = if n <= 1 { 1.0 } else { (n - 1).to_double() }
  for i = 0; i < n; i = i + 1 {
    let x = i.to_double() / denom
    // Arch peaking near golden ratio 0.618
    let arch = if x <= 0.62 {
      x / 0.62
    } else {
      (1.0 - x) / 0.38
    }
    out.push(base_midi + (arch * 7.0).round().to_int())
  }
  out
}

///|
fn parse_harmony_block(
  node : CstNode,
  default_bars : Int,
  key_pc : Int,
  mode_str : String,
  seed : UInt64,
) -> HarmonySpec? {
  let name = match block_name_ident(node) {
    Some(t) => t.text
    None => return None
  }
  let kv = block_kv_map(node)
  let idiom = match kv.get("voicing") {
    Some(nd) =>
      match node_to_string(nd) {
        Some(s) => voicing_idiom_from_str(s)
        None => @harmony.SatbChorale
      }
    None => @harmony.SatbChorale
  }
  let grammar = match kv.get("grammar") {
    Some(nd) => node_to_string(nd)
    None => None
  }
  let spans : Array[@harmony.HarmonicSpan] = match kv.get("prog") {
    Some(nd) =>
      match node_to_string(nd) {
        Some(pstr) => spans_from_chord_list(split_chord_tokens(pstr), key_pc, mode_str)
        None => []
      }
    None => []
  }
  let final_spans : Array[@harmony.HarmonicSpan] = if spans.length() > 0 {
    spans
  } else {
    let g_name = match grammar {
      Some(g) => g
      None => "period"
    }
    let style : @harmony.HarmonicStyle = match g_name {
      "jazz" => @harmony.Jazz
      "tonnetz" => @harmony.RomanticFilm
      "rohm" | "ptgg" => @harmony.Classical
      _ => @harmony.Baroque
    }
    let n_bars = if default_bars >= 4 { default_bars } else { 8 }
    @harmony.generate_harmonic_tree(
      n_bars,
      key_pc,
      mode_str,
      style~,
      use_tonnetz_bridge=g_name == "tonnetz",
      use_lets=true,
      seed~,
    )
  }
  let cadence_spans : Array[@harmony.HarmonicSpan] = match kv.get("cadence") {
    Some(nd) =>
      match node_to_string(nd) {
        Some(cstr) => spans_from_chord_list(split_chord_tokens(cstr), key_pc, mode_str)
        None => []
      }
    None => []
  }
  let sop_arc = build_soprano_arc(final_spans.length(), 67)
  let voicings = if final_spans.length() > 0 {
    @harmony.voice_spans_with_lets(
      final_spans,
      sop_arc,
      idiom~,
      min_midi=48,
      max_midi=79,
    )
  } else {
    []
  }
  let cad_voicings = if cadence_spans.length() > 0 {
    @harmony.voice_spans_with_lets(
      cadence_spans,
      build_soprano_arc(cadence_spans.length(), 67),
      idiom~,
      min_midi=48,
      max_midi=79,
    )
  } else {
    voicings
  }
  Some({
    name,
    spans: final_spans,
    cadence_spans: if cadence_spans.length() > 0 { cadence_spans } else { final_spans },
    voicings,
    cadence_voicings: cad_voicings,
    idiom,
  })
}

///|
priv enum OmnMiniAst {
  OAtom(String, TextSpan)
  ORest(TextSpan)
  OSeq(Array[OmnMiniAst], TextSpan)
  OStack(Array[OmnMiniAst], TextSpan)
  OAlt(Array[OmnMiniAst], TextSpan)
  ORepeat(OmnMiniAst, Int, TextSpan)
  OSlow(OmnMiniAst, Double, TextSpan)
  OSlur(Array[OmnMiniAst], TextSpan)
  OHairpin(Int, Array[OmnMiniAst], TextSpan) // +1 cresc, -1 dim
}

///|
priv struct OmnParser {
  src : String
  base_byte : Int
  mut pos : Int
  fuel : FuelMeter
  diags : Array[Diagnostic]
  depth : Int
}

///|
fn OmnParser::eof(self : OmnParser) -> Bool {
  self.pos >= self.src.length()
}

///|
fn OmnParser::peek(self : OmnParser) -> Int {
  if self.pos < self.src.length() {
    self.src[self.pos].to_int()
  } else {
    -1
  }
}

///|
fn OmnParser::peek_at(self : OmnParser, delta : Int) -> Int {
  let idx = self.pos + delta
  if idx >= 0 && idx < self.src.length() {
    self.src[idx].to_int()
  } else {
    -1
  }
}

///|
fn OmnParser::skip_ws(self : OmnParser) -> Unit {
  while !self.eof() {
    let c = self.peek()
    if c == 32 || c == 9 || c == 10 || c == 13 || c == 124 {
      self.pos = self.pos + 1
    } else {
      break
    }
  }
}

///|
fn OmnParser::parse_layers(
  self : OmnParser,
  stop_cu : Int,
) -> OmnMiniAst raise FuelError {
  let st = self.base_byte + self.pos
  let layers : Array[OmnMiniAst] = []
  layers.push(self.parse_seq(stop_cu))
  while !self.eof() && self.peek() == 44 {
    self.fuel.consume(1, TextSpan::new(self.base_byte + self.pos, self.base_byte + self.pos + 1))
    self.pos = self.pos + 1
    self.skip_ws()
    layers.push(self.parse_seq(stop_cu))
  }
  let en = self.base_byte + self.pos
  if layers.length() == 1 {
    layers[0]
  } else {
    OStack(layers, TextSpan::new(st, en))
  }
}

///|
fn OmnParser::parse_seq(
  self : OmnParser,
  stop_cu : Int,
) -> OmnMiniAst raise FuelError {
  self.skip_ws()
  let st = self.base_byte + self.pos
  let items : Array[OmnMiniAst] = []
  while !self.eof() {
    self.skip_ws()
    let c = self.peek()
    if c == -1 || c == stop_cu || c == 44 {
      break
    }
    // Check hairpin closers `}>` or `}<`
    if c == 125 && (self.peek_at(1) == 62 || self.peek_at(1) == 60) {
      break
    }
    self.fuel.consume(1, TextSpan::new(self.base_byte + self.pos, self.base_byte + self.pos + 1))
    items.push(self.parse_elem())
  }
  let en = self.base_byte + self.pos
  if items.length() == 0 {
    ORest(TextSpan::new(st, en))
  } else if items.length() == 1 {
    items[0]
  } else {
    OSeq(items, TextSpan::new(st, en))
  }
}

///|
fn OmnParser::read_int_digits(self : OmnParser) -> Int? {
  let st = self.pos
  while !self.eof() && self.peek() >= 48 && self.peek() <= 57 {
    self.pos = self.pos + 1
  }
  if self.pos == st {
    None
  } else {
    parse_positive_int_local(self.src.unsafe_substring(start=st, end=self.pos))
  }
}

///|
fn OmnParser::parse_elem(self : OmnParser) -> OmnMiniAst raise FuelError {
  self.skip_ws()
  let st = self.base_byte + self.pos
  if self.depth > 32 {
    self.pos = self.pos + 1
    return ORest(TextSpan::new(st, st + 1))
  }
  let c = self.peek()
  let mut node : OmnMiniAst = if c == 60 && self.peek_at(1) == 123 {
    // Crescendo hairpin `<{ ... }>`
    self.pos = self.pos + 2
    let items : Array[OmnMiniAst] = []
    let sub : OmnParser = {
      src: self.src,
      base_byte: self.base_byte,
      pos: self.pos,
      fuel: self.fuel,
      diags: self.diags,
      depth: self.depth + 1,
    }
    while !sub.eof() {
      sub.skip_ws()
      if sub.eof() || (sub.peek() == 125 && sub.peek_at(1) == 62) {
        break
      }
      sub.fuel.consume(1, TextSpan::new(sub.base_byte + sub.pos, sub.base_byte + sub.pos + 1))
      items.push(sub.parse_elem())
    }
    self.pos = sub.pos
    if self.peek() == 125 && self.peek_at(1) == 62 {
      self.pos = self.pos + 2
    }
    OHairpin(1, items, TextSpan::new(st, self.base_byte + self.pos))
  } else if c == 62 && self.peek_at(1) == 123 {
    // Diminuendo hairpin `>{ ... }<`
    self.pos = self.pos + 2
    let items : Array[OmnMiniAst] = []
    let sub : OmnParser = {
      src: self.src,
      base_byte: self.base_byte,
      pos: self.pos,
      fuel: self.fuel,
      diags: self.diags,
      depth: self.depth + 1,
    }
    while !sub.eof() {
      sub.skip_ws()
      if sub.eof() || (sub.peek() == 125 && sub.peek_at(1) == 60) {
        break
      }
      sub.fuel.consume(1, TextSpan::new(sub.base_byte + sub.pos, sub.base_byte + sub.pos + 1))
      items.push(sub.parse_elem())
    }
    self.pos = sub.pos
    if self.peek() == 125 && self.peek_at(1) == 60 {
      self.pos = self.pos + 2
    }
    OHairpin(-1, items, TextSpan::new(st, self.base_byte + self.pos))
  } else if c == 40 {
    // Slur `(a4 f5 e5 d5)`
    self.pos = self.pos + 1
    let items : Array[OmnMiniAst] = []
    let sub : OmnParser = {
      src: self.src,
      base_byte: self.base_byte,
      pos: self.pos,
      fuel: self.fuel,
      diags: self.diags,
      depth: self.depth + 1,
    }
    while !sub.eof() {
      sub.skip_ws()
      if sub.eof() || sub.peek() == 41 {
        break
      }
      sub.fuel.consume(1, TextSpan::new(sub.base_byte + sub.pos, sub.base_byte + sub.pos + 1))
      items.push(sub.parse_elem())
    }
    self.pos = sub.pos
    if self.peek() == 41 {
      self.pos = self.pos + 1
    }
    OSlur(items, TextSpan::new(st, self.base_byte + self.pos))
  } else if c == 91 {
    // Subdivision `[ ... ]`
    self.pos = self.pos + 1
    let sub : OmnParser = {
      src: self.src,
      base_byte: self.base_byte,
      pos: self.pos,
      fuel: self.fuel,
      diags: self.diags,
      depth: self.depth + 1,
    }
    let inner = sub.parse_layers(93)
    self.pos = sub.pos
    if self.peek() == 93 {
      self.pos = self.pos + 1
    }
    inner
  } else if c == 60 {
    // Alternation `< ... >`
    self.pos = self.pos + 1
    let items : Array[OmnMiniAst] = []
    let sub : OmnParser = {
      src: self.src,
      base_byte: self.base_byte,
      pos: self.pos,
      fuel: self.fuel,
      diags: self.diags,
      depth: self.depth + 1,
    }
    while !sub.eof() {
      sub.skip_ws()
      if sub.eof() || sub.peek() == 62 {
        break
      }
      sub.fuel.consume(1, TextSpan::new(sub.base_byte + sub.pos, sub.base_byte + sub.pos + 1))
      items.push(sub.parse_elem())
    }
    self.pos = sub.pos
    if self.peek() == 62 {
      self.pos = self.pos + 1
    }
    OAlt(items, TextSpan::new(st, self.base_byte + self.pos))
  } else if c == 126 {
    self.pos = self.pos + 1
    ORest(TextSpan::new(st, self.base_byte + self.pos))
  } else {
    let atom_st = self.pos
    while !self.eof() {
      let ch = self.peek()
      if ch == 32 ||
        ch == 9 ||
        ch == 10 ||
        ch == 13 ||
        ch == 91 ||
        ch == 93 ||
        ch == 60 ||
        ch == 62 ||
        ch == 40 ||
        ch == 41 ||
        ch == 123 ||
        ch == 125 ||
        ch == 44 ||
        ch == 42 ||
        ch == 47 ||
        ch == 124 {
        break
      }
      // `!` followed by digit is replicate operator; trailing `!` is marcato articulation!
      if ch == 33 && self.peek_at(1) >= 48 && self.peek_at(1) <= 57 {
        break
      }
      self.pos = self.pos + 1
    }
    if self.pos == atom_st {
      self.pos = self.pos + 1
      ORest(TextSpan::new(st, self.base_byte + self.pos))
    } else {
      let raw = self.src.unsafe_substring(start=atom_st, end=self.pos)
      OAtom(raw, TextSpan::new(st, self.base_byte + self.pos))
    }
  }
  // Postfix `*N`, `!N`, `/N`
  while !self.eof() {
    let op = self.peek()
    if op == 42 || (op == 33 && self.peek_at(1) >= 48 && self.peek_at(1) <= 57) {
      self.fuel.consume(1, TextSpan::new(st, self.base_byte + self.pos + 1))
      self.pos = self.pos + 1
      match self.read_int_digits() {
        Some(k) if k >= 1 =>
          node = ORepeat(node, k, TextSpan::new(st, self.base_byte + self.pos))
        _ => ()
      }
    } else if op == 47 {
      self.fuel.consume(1, TextSpan::new(st, self.base_byte + self.pos + 1))
      self.pos = self.pos + 1
      match self.read_int_digits() {
        Some(k) if k >= 1 =>
          node = OSlow(node, k.to_double(), TextSpan::new(st, self.base_byte + self.pos))
        _ => ()
      }
    } else {
      break
    }
  }
  node
}

///|
priv struct OmnStickyState {
  mut velocity : Double
  mut ornament_steps : Int
}

///|
fn parse_omn_atom_attrs(
  raw : String,
  span : TextSpan,
  sticky : OmnStickyState,
  diags : Array[Diagnostic],
) -> (String, Double, Double, @music.Ornament?) {
  let mut base = raw
  let mut gate = 0.88
  let mut accent_mult = 1.0
  let mut orn : @music.Ornament? = None
  // Check trailing LilyPond-style postfix marks on base (before or after `:`)
  let mut colon_idx = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw[i].to_int() == 58 {
      colon_idx = i
      break
    }
  }
  let mut attr_part = ""
  if colon_idx > 0 {
    base = raw.unsafe_substring(start=0, end=colon_idx)
    attr_part = raw.unsafe_substring(start=colon_idx + 1, end=raw.length())
  }
  // Strip postfix articulation chars from `base` (`.`, `-`, `^`, `!`)
  while base.length() > 1 {
    let last = base[base.length() - 1].to_int()
    if last == 46 {
      gate = 0.45 // staccato
      base = base.unsafe_substring(start=0, end=base.length() - 1)
    } else if last == 45 {
      gate = 0.98 // tenuto
      base = base.unsafe_substring(start=0, end=base.length() - 1)
    } else if last == 94 {
      accent_mult = accent_mult * 1.18 // accent
      base = base.unsafe_substring(start=0, end=base.length() - 1)
    } else if last == 33 {
      accent_mult = accent_mult * 1.25 // marcato
      gate = 0.65
      base = base.unsafe_substring(start=0, end=base.length() - 1)
    } else {
      break
    }
  }
  // Parse colon-separated / `+`-joined OMN tags (e.g. `mp`, `f+^`, `mf+tr`, `2` sample index)
  if attr_part.length() > 0 {
    // Split on `+`
    let tags : Array[String] = []
    let buf = StringBuilder()
    for i = 0; i < attr_part.length(); i = i + 1 {
      let ch = attr_part[i].to_int()
      if ch == 43 {
        let s = buf.to_string()
        if s.length() > 0 {
          tags.push(s)
        }
        buf.reset()
      } else {
        buf.write_string(attr_part.unsafe_substring(start=i, end=i + 1))
      }
    }
    let last_t = buf.to_string()
    if last_t.length() > 0 {
      tags.push(last_t)
    }
    for tag in tags {
      match parse_positive_int_local(tag) {
        Some(_) => () // sample index like sd:2
        None =>
          match dynamic_mark_velocity(tag) {
            Some(v) => sticky.velocity = v
            None =>
              match tag {
                "stacc" | "staccato" | "." => gate = 0.45
                "leg" | "legato" => gate = 1.02
                "ten" | "tenuto" | "-" => gate = 0.98
                "acc" | "accent" | "^" => accent_mult = accent_mult * 1.18
                "marc" | "marcato" | "!" => {
                  accent_mult = accent_mult * 1.25
                  gate = 0.65
                }
                "tr" | "trill" => orn = Some(@music.Trill)
                "mord" | "mordent" => orn = Some(@music.Mordent)
                "turn" => orn = Some(@music.Turn)
                "grace" | "acciaccatura" => orn = Some(@music.Acciaccatura)
                _ =>
                  diags.push({
                    code: InvalidDynamicMark,
                    severity: Error,
                    message: "Unknown dynamic or articulation mark ':" + tag + "'.",
                    primary_span: span,
                    secondary_spans: [],
                    notes: [
                      "Valid dynamics: ppp, pp, p, mp, mf, f, ff, fff, sfz, v0..1; articulations: stacc, leg, ten, acc, marc; ornaments: tr, mord, turn, grace.",
                    ],
                    fixes: [],
                  })
              }
          }
      }
    }
  }
  let vel = clamp_d(sticky.velocity * accent_mult, 0.12, 1.0)
  (base, vel, gate, orn)
}

///|
fn expand_ornament_events(
  base_ev : V2Event,
  orn : @music.Ornament,
  key_pc : Int,
  key_mode : @music.KeyMode,
  sticky : OmnStickyState,
  fuel : FuelMeter,
  out : Array[V2Event],
) -> Unit raise FuelError {
  let max_orn_steps = 4096
  let dur = base_ev.bar_end - base_ev.bar_start
  let base_midi = base_ev.midi.round().to_int()
  let upper = @perf.diatonic_step(base_midi, 1, key_pc, key_mode).to_double()
  let lower = @perf.diatonic_step(base_midi, -1, key_pc, key_mode).to_double()
  let pitches : Array[Double] = match orn {
    @music.Trill => [base_ev.midi, upper, base_ev.midi, upper, base_ev.midi, upper]
    @music.Mordent => [base_ev.midi, lower, base_ev.midi]
    @music.Turn => [upper, base_ev.midi, lower, base_ev.midi]
    @music.Acciaccatura | @music.Appoggiatura => [upper, base_ev.midi]
    @music.Arpeggio => [base_ev.midi]
  }
  let n = pitches.length()
  let step_d = dur / n.to_double()
  for i = 0; i < n; i = i + 1 {
    sticky.ornament_steps = sticky.ornament_steps + 1
    if sticky.ornament_steps > max_orn_steps {
      fuel.remaining = 0
      raise OutOfFuel(span=base_ev.span)
    }
    fuel.consume(2, base_ev.span)
    let st = base_ev.bar_start + i.to_double() * step_d
    let en = st + step_d
    out.push({
      ..base_ev,
      bar_start: st,
      bar_end: en,
      midi: pitches[i],
      velocity: clamp_d(base_ev.velocity * (if i == 0 { 1.0 } else { 0.92 }), 0.15, 1.0),
      ornament: None,
    })
  }
}

///|
fn expand_omn_node(
  node : OmnMiniAst,
  start_b : Double,
  end_b : Double,
  cycle : Int,
  is_sound : Bool,
  key_pc : Int,
  key_mode : @music.KeyMode,
  sticky : OmnStickyState,
  fuel : FuelMeter,
  diags : Array[Diagnostic],
  out : Array[V2Event],
) -> Unit raise FuelError {
  if end_b <= start_b {
    return
  }
  match node {
    ORest(sp) => fuel.consume(1, sp)
    OAtom(raw, sp) => {
      fuel.consume(1, sp)
      let (base, vel, gate, orn) = parse_omn_atom_attrs(raw, sp, sticky, diags)
      let midi_val = if is_sound {
        60.0
      } else {
        match parse_double_str(base) {
          Some(n) => n
          None => {
            let sp_note = @harmony.parse_note(base, default_octave=4) catch {
              _ => { step: 0, midi: 60, fifths_k: 0, has_octave: true }
            }
            sp_note.midi.to_double()
          }
        }
      }
      let ev : V2Event = {
        bar_start: start_b,
        bar_end: end_b,
        midi: midi_val,
        is_sound,
        sample_name: if is_sound { base } else { "" },
        velocity: vel,
        gate_ratio: gate,
        glide_sec: 0.0,
        vibrato_depth: 0.0,
        vibrato_delay_ms: 250.0,
        ornament: orn,
        span: sp,
      }
      match orn {
        Some(o) =>
          expand_ornament_events(ev, o, key_pc, key_mode, sticky, fuel, out)
        None => out.push(ev)
      }
    }
    OSeq(items, sp) => {
      fuel.consume(1, sp)
      if items.length() == 0 {
        return
      }
      let seg = (end_b - start_b) / items.length().to_double()
      for i = 0; i < items.length(); i = i + 1 {
        let s = start_b + i.to_double() * seg
        expand_omn_node(
          items[i],
          s,
          s + seg,
          cycle,
          is_sound,
          key_pc,
          key_mode,
          sticky,
          fuel,
          diags,
          out,
        )
      }
    }
    OStack(layers, sp) => {
      fuel.consume(1, sp)
      for layer in layers {
        expand_omn_node(
          layer,
          start_b,
          end_b,
          cycle,
          is_sound,
          key_pc,
          key_mode,
          sticky,
          fuel,
          diags,
          out,
        )
      }
    }
    OAlt(items, sp) => {
      fuel.consume(1, sp)
      if items.length() > 0 {
        let chosen = items[cycle % items.length()]
        expand_omn_node(
          chosen,
          start_b,
          end_b,
          cycle,
          is_sound,
          key_pc,
          key_mode,
          sticky,
          fuel,
          diags,
          out,
        )
      }
    }
    ORepeat(inner, count, sp) => {
      let seg = (end_b - start_b) / count.to_double()
      for k = 0; k < count; k = k + 1 {
        fuel.consume(1, sp)
        let s = start_b + k.to_double() * seg
        expand_omn_node(
          inner,
          s,
          s + seg,
          cycle,
          is_sound,
          key_pc,
          key_mode,
          sticky,
          fuel,
          diags,
          out,
        )
      }
    }
    OSlow(inner, factor, sp) => {
      fuel.consume(1, sp)
      let p = factor.to_int()
      if p <= 1 || cycle % p == 0 {
        expand_omn_node(
          inner,
          start_b,
          end_b,
          cycle / (if p <= 1 { 1 } else { p }),
          is_sound,
          key_pc,
          key_mode,
          sticky,
          fuel,
          diags,
          out,
        )
      }
    }
    OSlur(items, sp) => {
      fuel.consume(1, sp)
      let start_idx = out.length()
      if items.length() == 0 {
        return
      }
      let seg = (end_b - start_b) / items.length().to_double()
      for i = 0; i < items.length(); i = i + 1 {
        let s = start_b + i.to_double() * seg
        expand_omn_node(
          items[i],
          s,
          s + seg,
          cycle,
          is_sound,
          key_pc,
          key_mode,
          sticky,
          fuel,
          diags,
          out,
        )
      }
      // Euterpea Slurred semantics: all notes strictly before final slur note overlap (1.04); final note releases cleanly (0.82).
      let end_idx = out.length()
      if end_idx > start_idx {
        let last_start = out[end_idx - 1].bar_start
        for k = start_idx; k < end_idx; k = k + 1 {
          let e = out[k]
          if e.bar_start < last_start - 1.0e-6 {
            out[k] = { ..e, gate_ratio: 1.04 }
          } else {
            out[k] = { ..e, gate_ratio: 0.82 }
          }
        }
      }
    }
    OHairpin(dir, items, sp) => {
      fuel.consume(1, sp)
      let start_idx = out.length()
      if items.length() == 0 {
        return
      }
      let seg = (end_b - start_b) / items.length().to_double()
      for i = 0; i < items.length(); i = i + 1 {
        let s = start_b + i.to_double() * seg
        expand_omn_node(
          items[i],
          s,
          s + seg,
          cycle,
          is_sound,
          key_pc,
          key_mode,
          sticky,
          fuel,
          diags,
          out,
        )
      }
      // Euterpea `inflate` linear velocity ramp across enclosed hairpin span.
      let end_idx = out.length()
      let dur = end_b - start_b
      if end_idx > start_idx && dur > 0.0 {
        let (v_lo, v_hi) = if dir > 0 { (0.45, 0.96) } else { (0.94, 0.42) }
        for k = start_idx; k < end_idx; k = k + 1 {
          let e = out[k]
          let frac = clamp_d((e.bar_start - start_b) / dur, 0.0, 1.0)
          let target_v = v_lo + (v_hi - v_lo) * frac
          out[k] = { ..e, velocity: clamp_d(target_v, 0.15, 1.0) }
        }
      }
    }
  }
}

///|
fn parse_omn_mini_to_events(
  text : String,
  base_byte : Int,
  bars : Int,
  is_sound : Bool,
  key_pc : Int,
  key_mode : @music.KeyMode,
  fuel : FuelMeter,
  diags : Array[Diagnostic],
) -> (Array[V2Event], Bool) raise FuelError {
  let p : OmnParser = {
    src: text,
    base_byte,
    pos: 0,
    fuel,
    diags,
    depth: 0,
  }
  let ast = p.parse_layers(-1)
  let out : Array[V2Event] = []
  let sticky : OmnStickyState = { velocity: 0.78, ornament_steps: 0 }
  let total_bars = if bars < 1 { 1 } else { bars }
  for c = 0; c < total_bars; c = c + 1 {
    fuel.consume(1, TextSpan::new(base_byte, base_byte))
    expand_omn_node(
      ast,
      c.to_double(),
      (c + 1).to_double(),
      c,
      is_sound,
      key_pc,
      key_mode,
      sticky,
      fuel,
      diags,
      out,
    )
  }
  (out, sticky.ornament_steps > 0)
}

///|
fn parse_sieve_expr_str(raw : String) -> @compose.SieveExpr {
  // Parse `3@0 | 5@2` (supports `|`, `&`, `^`, `~`, `m@r`)
  let parts_or : Array[String] = []
  let buf = StringBuilder()
  for i = 0; i < raw.length(); i = i + 1 {
    let c = raw[i].to_int()
    if c == 124 {
      parts_or.push(buf.to_string().trim().to_owned())
      buf.reset()
    } else {
      buf.write_string(raw.unsafe_substring(start=i, end=i + 1))
    }
  }
  let last = buf.to_string().trim().to_owned()
  if last.length() > 0 {
    parts_or.push(last)
  }
  let parse_atom = (s : String) => {
    let t = s.trim().to_owned()
    let mut at_idx = -1
    for j = 0; j < t.length(); j = j + 1 {
      if t[j].to_int() == 64 {
        at_idx = j
        break
      }
    }
    if at_idx > 0 && at_idx + 1 < t.length() {
      let m = parse_positive_int_local(t.unsafe_substring(start=0, end=at_idx)).unwrap_or(3)
      let r = parse_positive_int_local(t.unsafe_substring(start=at_idx + 1, end=t.length())).unwrap_or(0)
      @compose.Residue(if m < 1 { 1 } else { m }, r)
    } else {
      @compose.Residue(3, 0)
    }
  }
  if parts_or.length() == 0 {
    return @compose.Residue(3, 0)
  }
  let mut acc = parse_atom(parts_or[0])
  for i = 1; i < parts_or.length(); i = i + 1 {
    acc = @compose.Union(acc, parse_atom(parts_or[i]))
  }
  acc
}

///|
fn collect_ident_refs(node : CstNode, out : Array[(String, TextSpan)]) -> Unit {
  if node.kind == IdentRef {
    match first_token_of_kind(node, Ident) {
      Some(t) => out.push((t.text, t.span))
      None => ()
    }
    return
  }
  for el in node.children {
    match el {
      Node(ch) => collect_ident_refs(ch, out)
      _ => ()
    }
  }
}

///|
fn topo_dfs(
  name : String,
  bindings : Map[String, (CstNode, TextSpan)],
  state : Map[String, Int],
  sorted : Array[String],
  stack_names : Array[String],
  stack_spans : Array[TextSpan],
  diags : Array[Diagnostic],
) -> Unit raise DslError {
  let st = state.get(name).unwrap_or(0)
  if st == 2 {
    return
  }
  let (rhs, def_span) = match bindings.get(name) {
    Some(v) => v
    None => return
  }
  if st == 1 {
    let cycle : Array[String] = []
    let sec : Array[LabeledSpan] = []
    let mut in_cyc = false
    for i = 0; i < stack_names.length(); i = i + 1 {
      if stack_names[i] == name {
        in_cyc = true
      }
      if in_cyc {
        cycle.push(stack_names[i])
        sec.push({
          span: stack_spans[i],
          label: "binding '" + stack_names[i] + "' in cycle",
        })
      }
    }
    cycle.push(name)
    diags.push({
      code: CyclicReference,
      severity: Error,
      message: "Cyclic motif/let reference detected involving '" + name + "'.",
      primary_span: def_span,
      secondary_spans: sec,
      notes: ["Break the cyclic dependency so motif definitions form an acyclic DAG."],
      fixes: [],
    })
    raise CyclicBinding(name~, cycle~, span=def_span)
  }
  state[name] = 1
  stack_names.push(name)
  stack_spans.push(def_span)
  let refs : Array[(String, TextSpan)] = []
  collect_ident_refs(rhs, refs)
  for pair in refs {
    let ref_name = pair.0
    if bindings.contains(ref_name) {
      topo_dfs(ref_name, bindings, state, sorted, stack_names, stack_spans, diags)
    }
  }
  let _ = stack_names.pop()
  let _ = stack_spans.pop()
  state[name] = 2
  sorted.push(name)
}

///|
fn topo_sort_bindings(
  order : Array[String],
  bindings : Map[String, (CstNode, TextSpan)],
  diags : Array[Diagnostic],
) -> Array[String] raise DslError {
  let state : Map[String, Int] = Map([]) // 0=unvisited, 1=visiting, 2=done
  let sorted : Array[String] = []
  let stack_names : Array[String] = []
  let stack_spans : Array[TextSpan] = []
  for name in order {
    topo_dfs(name, bindings, state, sorted, stack_names, stack_spans, diags)
  }
  sorted
}

///|
fn cp_error_reason(err : @counterpoint.CounterpointError) -> String {
  match err {
    FuelExhausted(steps~, limit~) =>
      "fuel exhausted (" + steps.to_string() + "/" + limit.to_string() + ")"
    Infeasible(reason~) => reason
    InvalidInput(reason~) => reason
  }
}

///|
fn parse_subject_to_cp_notes(
  subj_str : String,
  bars : Int,
) -> Array[@counterpoint.CounterpointNote] {
  let toks = split_chord_tokens(subj_str)
  let out : Array[@counterpoint.CounterpointNote] = []
  if toks.length() == 0 {
    return out
  }
  let total_b = if bars < 1 { 2 } else { bars }
  let step_rat = @time.Rat::of_int(total_b, toks.length()) catch {
    _ => @time.Rat::of_int(1, 2) catch { _ => @time.Rat::one() }
  }
  let mut cur = @time.Rat::zero()
  for tok in toks {
    let sp = @harmony.parse_note(tok, default_octave=4) catch {
      _ => { step: 0, midi: 62, fifths_k: 2, has_octave: true }
    }
    out.push(
      @counterpoint.CounterpointNote::new(
        onset=cur,
        dur=step_rat,
        pitch=sp,
        velocity=0.82,
      ),
    )
    cur = cur + step_rat
  }
  out
}

///|
fn eval_fugue_block(
  node : CstNode,
  scale_def : @harmony.ScaleDef,
  is_minor : Bool,
  seed : UInt64,
  fuel : FuelMeter,
  diags : Array[Diagnostic],
) -> (String, V2PatternValue) raise FuelError {
  fuel.consume(4, node.span)
  let name = match block_name_ident(node) {
    Some(t) => t.text
    None => "fugue"
  }
  let kv = block_kv_map(node)
  let subj_str = match kv.get("subject") {
    Some(nd) => node_to_string(nd).unwrap_or("d4 a4 f4 e4 d4 cs4 d4")
    None => "d4 a4 f4 e4 d4 cs4 d4"
  }
  let voices = match kv.get("voices") {
    Some(nd) =>
      match node_to_double(nd) {
        Some(v) => {
          let iv = v.to_int()
          if iv >= 2 && iv <= 4 { iv } else { 3 }
        }
        None => 3
      }
    None => 3
  }
  let answer_policy : @counterpoint.AnswerPolicy = match kv.get("answer") {
    Some(nd) =>
      match node_to_string(nd) {
        Some("real") => @counterpoint.ForceReal
        Some("tonal") => @counterpoint.ForceTonal
        _ => @counterpoint.Auto
      }
    None => @counterpoint.Auto
  }
  let bars = match kv.get("bars") {
    Some(nd) =>
      match node_to_double(nd) {
        Some(v) if v >= 2.0 => v.to_int()
        _ => 8
      }
    None => 8
  }
  let synth = match kv.get("synth") {
    Some(nd) => node_to_string(nd).unwrap_or("pluck")
    None => "pluck"
  }
  let body = match kv.get("body") {
    Some(nd) => node_to_string(nd).unwrap_or("")
    None => ""
  }
  let stage_p = match kv.get("stage") {
    Some(nd) => stage_plane_from_str(node_to_string(nd).unwrap_or("fg"))
    None => @score.Foreground
  }
  let subj_notes = parse_subject_to_cp_notes(subj_str, 2)
  let cfg = @counterpoint.FugueConfig::default(
    scale=scale_def,
    is_minor~,
    voices~,
    answer_policy~,
    picardy_third=is_minor,
    fuel_limit=50000,
  )
  let events : Array[V2Event] = []
  let arch = @counterpoint.FugueArchitect::new()
  let plan_opt : @counterpoint.FuguePlan? = Some(
    arch.compose(subj_notes, cfg, @harmony.EvalCtx::new(seed)),
  ) catch {
    err => {
      diags.push({
        code: CounterpointConstraintFailed,
        severity: Error,
        message: "Fugue '" + name + "' counterpoint failed: " + cp_error_reason(err),
        primary_span: node.span,
        secondary_spans: [],
        notes: [],
        fixes: [],
      })
      None
    }
  }
  match plan_opt {
    Some(plan) =>
      for vi = 0; vi < plan.voices.length(); vi = vi + 1 {
        let fv = plan.voices[vi]
        for cn in fv.notes {
          fuel.consume(1, node.span)
          let st = cn.onset.to_double()
          let en = st + cn.dur.to_double()
          if st < bars.to_double() {
            events.push({
              bar_start: st,
              bar_end: clamp_d(en, st + 0.05, bars.to_double()),
              midi: cn.midi.to_double(),
              is_sound: false,
              sample_name: "",
              velocity: clamp_d(cn.velocity, 0.35, 0.96),
              gate_ratio: 0.92,
              glide_sec: 0.0,
              vibrato_depth: 0.0,
              vibrato_delay_ms: 250.0,
              ornament: None,
              span: node.span,
            })
          }
        }
      }
    None => ()
  }
  let base_st = V2TrackState::default(bars)
  let state : V2TrackState = {
    ..base_st,
    sound: synth,
    body_preset: body,
    stage_plane: stage_p,
    room: 0.35,
    rt60: 2.6,
  }
  (name, { events, bars, state })
}

///|
fn eval_canon_block(
  node : CstNode,
  scale_def : @harmony.ScaleDef,
  default_bars : Int,
  fuel : FuelMeter,
) -> (String, V2PatternValue) raise FuelError {
  fuel.consume(4, node.span)
  let name = match block_name_ident(node) {
    Some(t) => t.text
    None => "canon"
  }
  let kv = block_kv_map(node)
  let subj_str = match kv.get("subject") {
    Some(nd) => node_to_string(nd).unwrap_or("d4 e4 f4 g4 a4 g4 f4 e4")
    None => "d4 e4 f4 g4 a4 g4 f4 e4"
  }
  let kind : @counterpoint.CanonKind = match kv.get("kind") {
    Some(nd) =>
      match node_to_string(nd) {
        Some("crab") => @counterpoint.Crab
        Some("mirror") => @counterpoint.Mirror
        Some("mensuration") => @counterpoint.Mensuration
        Some("perpetual") => @counterpoint.Perpetual
        _ => @counterpoint.Strict
      }
    None => @counterpoint.Strict
  }
  let delay_bars = match kv.get("delay") {
    Some(nd) => node_to_double(nd).unwrap_or(1.0)
    None => 1.0
  }
  let trans = match kv.get("transpose") {
    Some(nd) => node_to_double(nd).unwrap_or(0.0).to_int()
    None => 0
  }
  let synth = match kv.get("synth") {
    Some(nd) => node_to_string(nd).unwrap_or("vibraphone")
    None => "vibraphone"
  }
  let subj_notes = parse_subject_to_cp_notes(subj_str, 2)
  let delay_rat = @time.Rat::from_double(delay_bars) catch { _ => @time.Rat::one() }
  let res = @counterpoint.build_canon(subj_notes, kind, delay_rat, trans, scale_def)
  let events : Array[V2Event] = []
  let mut max_end = default_bars.to_double()
  for voice in res.voices {
    for cn in voice {
      fuel.consume(1, node.span)
      let st = cn.onset.to_double()
      let en = st + cn.dur.to_double()
      if en > max_end {
        max_end = en
      }
      events.push({
        bar_start: st,
        bar_end: en,
        midi: cn.midi.to_double(),
        is_sound: false,
        sample_name: "",
        velocity: clamp_d(cn.velocity, 0.4, 0.95),
        gate_ratio: 0.92,
        glide_sec: 0.0,
        vibrato_depth: 0.0,
        vibrato_delay_ms: 250.0,
        ornament: None,
        span: node.span,
      })
    }
  }
  let bars = max_end.ceil().to_int()
  let base_st = V2TrackState::default(bars)
  (name, { events, bars, state: { ..base_st, sound: synth, room: 0.35 } })
}

///|
priv struct EvalV2Ctx {
  default_bars : Int
  scale_def : @harmony.ScaleDef
  scale_pcs : Array[Int]
  key_pc : Int
  is_minor : Bool
  key_mode : @music.KeyMode
  seed : UInt64
  harmonies : Map[String, HarmonySpec]
  motifs : Map[String, V2PatternValue]
  fuel : FuelMeter
  diags : Array[Diagnostic]
  mut ornament_tripped : Bool
}

///|
fn lookup_harmony_from_node(
  ctx : EvalV2Ctx,
  nd : CstNode,
) -> (HarmonySpec?, Bool) {
  // Supports `main` or `main.cadence`
  if nd.kind == IdentRef {
    match first_token_of_kind(nd, Ident) {
      Some(t) =>
        match ctx.harmonies.get(t.text) {
          Some(h) => (Some(h), false)
          None => {
            ctx.diags.push({
              code: UnknownHarmony,
              severity: Error,
              message: "Unknown harmony '" + t.text + "'.",
              primary_span: t.span,
              secondary_spans: [],
              notes: ["Declare 'harmony " + t.text + " { prog: \"...\" }' before referencing it."],
              fixes: [],
            })
            (None, false)
          }
        }
      None => (None, false)
    }
  } else if nd.kind == ExprChain {
    let mut h_name = ""
    let mut h_span = nd.span
    let mut is_cad = false
    for el in nd.children {
      match el {
        Node(ch) if ch.kind == IdentRef =>
          match first_token_of_kind(ch, Ident) {
            Some(t) => {
              h_name = t.text
              h_span = t.span
            }
            None => ()
          }
        Node(ch) if ch.kind == MethodCall =>
          match first_token_of_kind(ch, Ident) {
            Some(t) if t.text == "cadence" => is_cad = true
            _ => ()
          }
        _ => ()
      }
    }
    match ctx.harmonies.get(h_name) {
      Some(h) => (Some(h), is_cad)
      None => {
        ctx.diags.push({
          code: UnknownHarmony,
          severity: Error,
          message: "Unknown harmony '" + h_name + "'.",
          primary_span: h_span,
          secondary_spans: [],
          notes: [],
          fixes: [],
        })
        (None, false)
      }
    }
  } else {
    (None, false)
  }
}

///|
fn eval_v2_call_head(
  ctx : EvalV2Ctx,
  call_nd : CstNode,
) -> V2PatternValue raise FuelError {
  ctx.fuel.consume(1, call_nd.span)
  let name = match first_token_of_kind(call_nd, Ident) {
    Some(t) => t.text
    None => return { events: [], bars: ctx.default_bars, state: V2TrackState::default(ctx.default_bars) }
  }
  let (pos, named) = match first_node_of_kind(call_nd, ArgList) {
    Some(al) => extract_named_or_pos_args(al)
    None => ([], Map([]))
  }
  let bars = match named.get("bars") {
    Some(nd) =>
      match node_to_double(nd) {
        Some(v) if v >= 1.0 => v.to_int()
        _ => ctx.default_bars
      }
    None => ctx.default_bars
  }
  let base_st = V2TrackState::default(bars)
  match name {
    "s" | "sound" =>
      if pos.length() >= 1 {
        let pat_str = node_to_string(pos[0]).unwrap_or("bd")
        let (evs, has_orn) = parse_omn_mini_to_events(
          pat_str,
          pos[0].span.start + 1,
          bars,
          true,
          ctx.key_pc,
          ctx.key_mode,
          ctx.fuel,
          ctx.diags,
        )
        if has_orn {
          ctx.ornament_tripped = true
        }
        { events: evs, bars, state: { ..base_st, sound: pat_str } }
      } else {
        { events: [], bars, state: base_st }
      }
    "note" | "n" | "phrase" =>
      if pos.length() >= 1 {
        let pat_str = node_to_string(pos[0]).unwrap_or("c4")
        let (evs, has_orn) = parse_omn_mini_to_events(
          pat_str,
          pos[0].span.start + 1,
          bars,
          false,
          ctx.key_pc,
          ctx.key_mode,
          ctx.fuel,
          ctx.diags,
        )
        if has_orn {
          ctx.ornament_tripped = true
        }
        { events: evs, bars, state: base_st }
      } else {
        { events: [], bars, state: base_st }
      }
    "chord" =>
      if pos.length() >= 1 {
        let pat_str = node_to_string(pos[0]).unwrap_or("Cm7")
        let ch_toks = split_chord_tokens(pat_str)
        let spans = spans_from_chord_list(ch_toks, ctx.key_pc, if ctx.is_minor { "minor" } else { "major" })
        let voicings = if spans.length() > 0 {
          @harmony.voice_spans_with_lets(
            spans,
            build_soprano_arc(spans.length(), 67),
            idiom=@harmony.SatbChorale,
          )
        } else {
          []
        }
        let evs : Array[V2Event] = []
        for b = 0; b < bars; b = b + 1 {
          ctx.fuel.consume(1, call_nd.span)
          if voicings.length() > 0 {
            let v = voicings[b % voicings.length()]
            for m in v {
              ctx.fuel.consume(1, call_nd.span)
              evs.push({
                bar_start: b.to_double(),
                bar_end: (b + 1).to_double(),
                midi: m.to_double(),
                is_sound: false,
                sample_name: "",
                velocity: 0.72,
                gate_ratio: 0.95,
                glide_sec: 0.0,
                vibrato_depth: 0.0,
                vibrato_delay_ms: 250.0,
                ornament: None,
                span: pos[0].span,
              })
            }
          }
        }
        { events: evs, bars, state: { ..base_st, voicing: true } }
      } else {
        { events: [], bars, state: base_st }
      }
    "arp" => {
      let pat_str = if pos.length() >= 1 {
        node_to_string(pos[0]).unwrap_or("0 1 2 3")
      } else {
        "0 1 2 3"
      }
      let h_node = match named.get("over") {
        Some(nd) => Some(nd)
        None => if pos.length() >= 2 { Some(pos[1]) } else { None }
      }
      let (h_opt, use_cad) = match h_node {
        Some(nd) => lookup_harmony_from_node(ctx, nd)
        None => (None, false)
      }
      let idxs : Array[Int] = []
      for tok in split_chord_tokens(pat_str) {
        idxs.push(parse_positive_int_local(tok).unwrap_or(0))
      }
      let evs : Array[V2Event] = []
      let voicings = match h_opt {
        Some(h) => if use_cad { h.cadence_voicings } else { h.voicings }
        None => [[60, 63, 67, 72]]
      }
      if idxs.length() > 0 && voicings.length() > 0 {
        let step_d = 1.0 / idxs.length().to_double()
        for b = 0; b < bars; b = b + 1 {
          let ch = voicings[b % voicings.length()]
          for k = 0; k < idxs.length(); k = k + 1 {
            ctx.fuel.consume(1, call_nd.span)
            let idx = idxs[k]
            let oct_shift = if ch.length() > 0 { (idx / ch.length()) * 12 } else { 0 }
            let base_m = if ch.length() > 0 { ch[idx % ch.length()] } else { 60 }
            let st = b.to_double() + k.to_double() * step_d
            evs.push({
              bar_start: st,
              bar_end: st + step_d,
              midi: (base_m + oct_shift).to_double(),
              is_sound: false,
              sample_name: "",
              velocity: 0.76,
              gate_ratio: 0.85,
              glide_sec: 0.0,
              vibrato_depth: 0.0,
              vibrato_delay_ms: 250.0,
              ornament: None,
              span: call_nd.span,
            })
          }
        }
      }
      { events: evs, bars, state: base_st }
    }
    "bass_root" => {
      let h_node = if pos.length() >= 1 { Some(pos[0]) } else { named.get("over") }
      let (h_opt, use_cad) = match h_node {
        Some(nd) => lookup_harmony_from_node(ctx, nd)
        None => (None, false)
      }
      let evs : Array[V2Event] = []
      match h_opt {
        Some(h) => {
          let sp_list = if use_cad { h.cadence_spans } else { h.spans }
          if sp_list.length() > 0 {
            for b = 0; b < bars; b = b + 1 {
              ctx.fuel.consume(1, call_nd.span)
              let sp = sp_list[b % sp_list.length()]
              let midi_bass = 36 + @harmony.mod_pos(sp.root_pc, 12)
              evs.push({
                bar_start: b.to_double(),
                bar_end: (b + 1).to_double(),
                midi: midi_bass.to_double(),
                is_sound: false,
                sample_name: "",
                velocity: 0.86,
                gate_ratio: 0.94,
                glide_sec: 0.0,
                vibrato_depth: 0.0,
                vibrato_delay_ms: 250.0,
                ornament: None,
                span: call_nd.span,
              })
            }
          }
        }
        None => ()
      }
      { events: evs, bars, state: { ..base_st, stage_plane: @score.SubDry } }
    }
    "chords" => {
      let h_node = if pos.length() >= 1 { Some(pos[0]) } else { named.get("over") }
      let (h_opt, use_cad) = match h_node {
        Some(nd) => lookup_harmony_from_node(ctx, nd)
        None => (None, false)
      }
      let evs : Array[V2Event] = []
      match h_opt {
        Some(h) => {
          let voicings = if use_cad { h.cadence_voicings } else { h.voicings }
          if voicings.length() > 0 {
            for b = 0; b < bars; b = b + 1 {
              let ch = voicings[b % voicings.length()]
              for m in ch {
                ctx.fuel.consume(1, call_nd.span)
                evs.push({
                  bar_start: b.to_double(),
                  bar_end: (b + 1).to_double(),
                  midi: m.to_double(),
                  is_sound: false,
                  sample_name: "",
                  velocity: 0.70,
                  gate_ratio: 0.96,
                  glide_sec: 0.0,
                  vibrato_depth: 0.0,
                  vibrato_delay_ms: 250.0,
                  ornament: None,
                  span: call_nd.span,
                })
              }
            }
          }
        }
        None => ()
      }
      { events: evs, bars, state: { ..base_st, voicing: true } }
    }
    "counterpoint" => {
      let cf_val = if pos.length() >= 1 {
        eval_v2_expr(ctx, pos[0])
      } else {
        { events: [], bars, state: base_st }
      }
      let species_num = match named.get("species") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0).to_int()
        None => 1
      }
      let species : @counterpoint.SpeciesKind = match species_num {
        2 => @counterpoint.Second
        3 => @counterpoint.Third
        4 => @counterpoint.Fourth
        5 => @counterpoint.Fifth
        _ => @counterpoint.First
      }
      let position : @counterpoint.VoicePosition = match named.get("voice") {
        Some(nd) =>
          match node_to_string(nd) {
            Some("below") => @counterpoint.Below
            _ => @counterpoint.Above
          }
        None => @counterpoint.Above
      }
      // Convert motif events into cantus firmus notes (first bar, capped to 12 notes for clean species solving)
      let cf_notes : Array[@counterpoint.CounterpointNote] = []
      let max_cf = if cf_val.events.length() > 8 { 8 } else { cf_val.events.length() }
      for i = 0; i < max_cf; i = i + 1 {
        let e = cf_val.events[i]
        let m = e.midi.round().to_int()
        let sp = @harmony.parse_note(@harmony.midi_to_note_name(m)) catch {
          _ => { step: 0, midi: m, fifths_k: 0, has_octave: true }
        }
        let onset_r = @time.Rat::from_int(i)
        let dur_r = @time.Rat::one()
        cf_notes.push(@counterpoint.CounterpointNote::new(onset=onset_r, dur=dur_r, pitch=sp, velocity=e.velocity))
      }
      let evs : Array[V2Event] = []
      if cf_notes.length() >= 2 {
        let cp_cfg = @counterpoint.SpeciesConfig::default(
          scale=ctx.scale_def,
          species~,
          position~,
          is_minor=ctx.is_minor,
          fuel_limit=50000,
          require_unique_climax=false,
          strict_fux_bounds=false,
        )
        let cp_fuel = @counterpoint.FuelMeter::new(50000)
        let poly_opt : @counterpoint.PolyScore? = Some(
          @counterpoint.solve_species(
            cf_notes,
            cp_cfg,
            @harmony.EvalCtx::new(ctx.seed),
            cp_fuel,
          ),
        ) catch {
          err => {
            ctx.diags.push({
              code: CounterpointConstraintFailed,
              severity: Error,
              message: "Counterpoint solver failed: " + cp_error_reason(err),
              primary_span: call_nd.span,
              secondary_spans: [],
              notes: [],
              fixes: [],
            })
            None
          }
        }
        match poly_opt {
          Some(poly) => {
            // Counterpoint voice is voices[1] (voices[0] is cantus firmus)
            let cp_voice = if poly.voices.length() > 1 { poly.voices[1] } else { poly.voices[0] }
            for cn in cp_voice {
              ctx.fuel.consume(1, call_nd.span)
              let st = cn.onset.to_double()
              let en = st + cn.dur.to_double()
              evs.push({
                bar_start: st,
                bar_end: en,
                midi: cn.midi.to_double(),
                is_sound: false,
                sample_name: "",
                velocity: clamp_d(cn.velocity, 0.4, 0.95),
                gate_ratio: 0.90,
                glide_sec: 0.0,
                vibrato_depth: 0.0,
                vibrato_delay_ms: 250.0,
                ornament: None,
                span: call_nd.span,
              })
            }
          }
          None => ()
        }
      }
      { events: evs, bars, state: base_st }
    }
    "pink_melody" => {
      let alpha = match named.get("alpha") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0)
        None => 1.0
      }
      let pseed = match named.get("seed") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0).to_int64().reinterpret_as_uint64()
        None => ctx.seed
      }
      let chord_pcs_per_bar : Array[Array[Int]] = match named.get("over") {
        Some(nd) => {
          let (h_opt, _) = lookup_harmony_from_node(ctx, nd)
          match h_opt {
            Some(h) => {
              let arr : Array[Array[Int]] = []
              for b = 0; b < bars; b = b + 1 {
                if h.spans.length() > 0 {
                  arr.push(h.spans[b % h.spans.length()].pitch_classes)
                }
              }
              arr
            }
            None => []
          }
        }
        None => []
      }
      let cfg = @compose.PinkMelodyConfig::new(
        alpha~,
        bars~,
        root_midi=60 + ctx.key_pc,
        scale_pcs=ctx.scale_pcs,
        chord_pcs_per_bar~,
        seed=pseed,
      )
      let cnotes = @compose.generate_fractal_melody(cfg)
      let evs : Array[V2Event] = []
      for cn in cnotes {
        ctx.fuel.consume(1, call_nd.span)
        let st = cn.onset.to_double()
        let en = st + cn.dur.to_double()
        evs.push({
          bar_start: st,
          bar_end: en,
          midi: cn.midi.to_double(),
          is_sound: false,
          sample_name: "",
          velocity: clamp_d(cn.velocity, 0.3, 0.96),
          gate_ratio: 0.88,
          glide_sec: 0.0,
          vibrato_depth: 0.0,
          vibrato_delay_ms: 250.0,
          ornament: None,
          span: call_nd.span,
        })
      }
      { events: evs, bars, state: base_st }
    }
    "lsys" => {
      let depth = match named.get("depth") {
        Some(nd) => {
          let d = node_to_double(nd).unwrap_or(2.0).to_int()
          if d < 1 { 1 } else if d > 4 { 4 } else { d }
        }
        None => 2
      }
      let lseed = match named.get("seed") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0).to_int64().reinterpret_as_uint64()
        None => ctx.seed
      }
      let half = @time.Rat::of_int(1, 2) catch { _ => @time.Rat::one() }
      let quarter = @time.Rat::of_int(1, 4) catch { _ => @time.Rat::one() }
      let axiom : Array[@compose.LSymbol] = [
        @compose.NoteStep(id=0, dur=@time.Rat::from_int(bars), degree_delta=0, vel_scale=0.85),
      ]
      let rules : Array[@compose.LRule] = [
        {
          lhs_id: 0,
          weight: 1.0,
          cadence_only: false,
          children: [
            { kind: @compose.Step(id=0, degree_delta=1, vel_scale=0.95), ratio: half },
            { kind: @compose.Step(id=1, degree_delta=-1, vel_scale=0.8), ratio: half },
          ],
        },
        {
          lhs_id: 1,
          weight: 1.0,
          cadence_only: false,
          children: [
            { kind: @compose.Step(id=0, degree_delta=2, vel_scale=0.9), ratio: quarter },
            { kind: @compose.Step(id=1, degree_delta=-1, vel_scale=0.75), ratio: quarter },
            { kind: @compose.Step(id=0, degree_delta=0, vel_scale=0.85), ratio: half },
          ],
        },
      ]
      let evs : Array[V2Event] = []
      let expanded = @compose.expand_lsystem(axiom, rules, depth, lseed, 4096) catch {
        _ => axiom
      }
      let cnotes = @compose.interpret_lsystem_notes(
        expanded,
        60 + ctx.key_pc,
        ctx.scale_pcs,
        base_vel=0.82,
      )
      for cn in cnotes {
        ctx.fuel.consume(1, call_nd.span)
        let st = cn.onset.to_double()
        let en = st + cn.dur.to_double()
        evs.push({
          bar_start: st,
          bar_end: en,
          midi: cn.midi.to_double(),
          is_sound: false,
          sample_name: "",
          velocity: clamp_d(cn.velocity, 0.3, 0.96),
          gate_ratio: 0.86,
          glide_sec: 0.0,
          vibrato_depth: 0.0,
          vibrato_delay_ms: 250.0,
          ornament: None,
          span: call_nd.span,
        })
      }
      { events: evs, bars, state: base_st }
    }
    "oracle" => {
      let min_lrs = match named.get("min_lrs") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0).to_int()
        None => 1
      }
      let oseed = match named.get("seed") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0).to_int64().reinterpret_as_uint64()
        None => ctx.seed
      }
      let seed_evs : Array[V2Event] = match named.get("seed_motif") {
        Some(nd) => eval_v2_expr(ctx, nd).events
        None =>
          if pos.length() >= 1 {
            eval_v2_expr(ctx, pos[0]).events
          } else {
            []
          }
      }
      let syms : Array[@compose.OracleSymbol] = []
      for i = 0; i < seed_evs.length(); i = i + 1 {
        let m = seed_evs[i].midi.round().to_int()
        syms.push({
          degree_step: i % 7,
          dur_ticks: 2,
          beat_phase: i % 4,
          pitch_class: @harmony.mod_pos(m, 12),
        })
      }
      if syms.length() == 0 {
        for pc in ctx.scale_pcs {
          syms.push({ degree_step: 0, dur_ticks: 2, beat_phase: 0, pitch_class: pc })
        }
      }
      let evs : Array[V2Event] = []
      let steps = bars * 4
      let improvised = try {
        let fo = @compose.FactorOracle::build(syms)
        fo.improvise(steps, 0.65, min_lrs, 2, _bar => ctx.scale_pcs, oseed)
      } catch {
        _ => syms
      }
      for i = 0; i < improvised.length() && i < steps; i = i + 1 {
        ctx.fuel.consume(1, call_nd.span)
        let s = improvised[i]
        let st = i.to_double() * 0.25
        evs.push({
          bar_start: st,
          bar_end: st + 0.25,
          midi: (60 + @harmony.mod_pos(s.pitch_class, 12)).to_double(),
          is_sound: false,
          sample_name: "",
          velocity: 0.78,
          gate_ratio: 0.85,
          glide_sec: 0.0,
          vibrato_depth: 0.0,
          vibrato_delay_ms: 250.0,
          ornament: None,
          span: call_nd.span,
        })
      }
      { events: evs, bars, state: base_st }
    }
    "sieve" => {
      let s_str = if pos.length() >= 1 {
        node_to_string(pos[0]).unwrap_or("3@0 | 5@2")
      } else {
        "3@0 | 5@2"
      }
      let expr = parse_sieve_expr_str(s_str)
      let evs : Array[V2Event] = []
      let cnotes = @compose.generate_sieve_cloud(
        expr,
        bars,
        0.5,
        ctx.seed,
        lo_midi=52,
        hi_midi=76,
      ) catch {
        _ => []
      }
      for cn in cnotes {
        ctx.fuel.consume(1, call_nd.span)
        let st = cn.onset.to_double()
        let en = st + cn.dur.to_double()
        evs.push({
          bar_start: st,
          bar_end: en,
          midi: cn.midi.to_double(),
          is_sound: false,
          sample_name: "",
          velocity: clamp_d(cn.velocity, 0.35, 0.95),
          gate_ratio: 0.75,
          glide_sec: 0.0,
          vibrato_depth: 0.0,
          vibrato_delay_ms: 250.0,
          ornament: None,
          span: call_nd.span,
        })
      }
      { events: evs, bars, state: base_st }
    }
    "tonnetz_arch" => {
      let tseed = match named.get("seed") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0).to_int64().reinterpret_as_uint64()
        None => ctx.seed
      }
      let target_curve : Array[Double] = []
      for i = 0; i < bars; i = i + 1 {
        let x = i.to_double() / (if bars <= 1 { 1.0 } else { (bars - 1).to_double() })
        target_curve.push(if x <= 0.62 { 0.3 + 0.6 * (x / 0.62) } else { 0.9 - 0.55 * ((x - 0.62) / 0.38) })
      }
      let steps = @compose.beam_search_tonnetz(
        ctx.key_pc,
        ctx.is_minor,
        target_curve,
        6,
        tseed,
      ) catch {
        _ => []
      }
      let evs : Array[V2Event] = []
      for i = 0; i < steps.length(); i = i + 1 {
        let pcs = steps[i].triad.pitch_classes()
        for pc in pcs {
          ctx.fuel.consume(1, call_nd.span)
          evs.push({
            bar_start: i.to_double(),
            bar_end: (i + 1).to_double(),
            midi: (48 + @harmony.mod_pos(pc, 12)).to_double(),
            is_sound: false,
            sample_name: "",
            velocity: 0.72,
            gate_ratio: 0.96,
            glide_sec: 0.0,
            vibrato_depth: 0.0,
            vibrato_delay_ms: 250.0,
            ornament: None,
            span: call_nd.span,
          })
        }
      }
      { events: evs, bars, state: base_st }
    }
    "stack" => {
      let all_evs : Array[V2Event] = []
      let mut out_st = base_st
      for arg_nd in pos {
        let child = eval_v2_expr(ctx, arg_nd)
        if child.state.sound != "sine" {
          out_st = { ..out_st, sound: child.state.sound }
        }
        for e in child.events {
          ctx.fuel.consume(1, call_nd.span)
          all_evs.push(e)
        }
      }
      { events: all_evs, bars, state: out_st }
    }
    _ => { events: [], bars, state: base_st }
  }
}

///|
fn apply_v2_transform_by_name(
  ctx : EvalV2Ctx,
  events : Array[V2Event],
  bars : Int,
  op_node : CstNode,
) -> Array[V2Event] raise FuelError {
  let op_name = if op_node.kind == CallExpr {
    match first_token_of_kind(op_node, Ident) {
      Some(t) => t.text
      None => ""
    }
  } else {
    node_to_string(op_node).unwrap_or("")
  }
  let (pos, _) = match first_node_of_kind(op_node, ArgList) {
    Some(al) => extract_named_or_pos_args(al)
    None => ([], Map([]))
  }
  let out : Array[V2Event] = []
  match op_name {
    "rev" | "retro" => {
      let max_b = bars.to_double()
      for e in events {
        ctx.fuel.consume(1, op_node.span)
        let ns = clamp_d(max_b - e.bar_end, 0.0, max_b)
        let ne = clamp_d(max_b - e.bar_start, ns + 0.01, max_b)
        out.push({ ..e, bar_start: ns, bar_end: ne })
      }
    }
    "transpose" => {
      let semis = if pos.length() >= 1 { node_to_double(pos[0]).unwrap_or(0.0) } else { 7.0 }
      for e in events {
        ctx.fuel.consume(1, op_node.span)
        out.push({ ..e, midi: clamp_d(e.midi + semis, 12.0, 120.0) })
      }
    }
    "fast" | "fast2" => {
      let f = if pos.length() >= 1 { node_to_double(pos[0]).unwrap_or(2.0) } else { 2.0 }
      let reps = if f < 1.0 { 1 } else { f.to_int() }
      for e in events {
        let base_bar = e.bar_start.to_int()
        let rs = e.bar_start - base_bar.to_double()
        let re = e.bar_end - base_bar.to_double()
        for r = 0; r < reps; r = r + 1 {
          ctx.fuel.consume(1, op_node.span)
          let ns = base_bar.to_double() + (r.to_double() + rs) / f
          let ne = base_bar.to_double() + (r.to_double() + re) / f
          out.push({ ..e, bar_start: ns, bar_end: ne })
        }
      }
    }
    _ =>
      for e in events {
        ctx.fuel.consume(1, op_node.span)
        out.push(e)
      }
  }
  out
}

///|
fn apply_v2_method(
  ctx : EvalV2Ctx,
  val : V2PatternValue,
  m_nd : CstNode,
) -> V2PatternValue raise FuelError {
  ctx.fuel.consume(1, m_nd.span)
  let m_tok = match first_token_of_kind(m_nd, Ident) {
    Some(t) => t
    None => return val
  }
  let (pos, named) = match first_node_of_kind(m_nd, ArgList) {
    Some(al) => extract_named_or_pos_args(al)
    None => ([], Map([]))
  }
  let mut events = val.events
  let mut st = val.state
  let bars = val.bars
  let handle_signal_or_scalar = (
    param_name : String,
    fallback : Double,
  ) => {
    if pos.length() == 0 {
      return (fallback, st.signals)
    }
    match parse_signal_expr(pos[0], ctx.seed, ctx.diags) {
      Some(Const(v)) => (v, st.signals)
      Some(sig) => {
        let sigs : Array[(String, SignalExpr)] = []
        for s in st.signals {
          sigs.push(s)
        }
        sigs.push((param_name, sig))
        (eval_signal_at_bar(sig, 0.0), sigs)
      }
      None => (node_to_double(pos[0]).unwrap_or(fallback), st.signals)
    }
  }
  match m_tok.text {
    "s" | "sound" =>
      if pos.length() >= 1 {
        let snd = node_to_string(pos[0]).unwrap_or(st.sound)
        st = { ..st, sound: snd }
      }
    "ftype" =>
      if pos.length() >= 1 {
        st = { ..st, ftype: node_to_string(pos[0]).unwrap_or(st.ftype) }
      }
    "lpf" | "cutoff" => {
      let (v, sigs) = handle_signal_or_scalar("cutoff_hz", st.lpf)
      st = { ..st, lpf: v, signals: sigs }
    }
    "hpf" | "hcutoff" => {
      let (v, sigs) = handle_signal_or_scalar("hpf_hz", st.hpf)
      st = { ..st, hpf: v, signals: sigs }
    }
    "resonance" | "lpq" | "res" => {
      let (v, sigs) = handle_signal_or_scalar("resonance", st.resonance)
      st = { ..st, resonance: v, signals: sigs }
    }
    "gain" | "amp" => {
      let (v, sigs) = handle_signal_or_scalar("gain", st.gain)
      st = { ..st, gain: v, signals: sigs }
    }
    "pan" => {
      let (v, sigs) = handle_signal_or_scalar("pan", st.pan)
      st = { ..st, pan: v, signals: sigs }
    }
    "fm" => {
      let (v, sigs) = handle_signal_or_scalar("fm_index", st.fm)
      st = { ..st, fm: v, signals: sigs }
    }
    "fmh" =>
      if pos.length() >= 1 {
        st = { ..st, fmh: node_to_double(pos[0]).unwrap_or(st.fmh) }
      }
    "wt" => {
      let (v, sigs) = handle_signal_or_scalar("wt_pos", st.wt_pos)
      st = { ..st, wt_pos: v, signals: sigs }
    }
    "detune" | "det" =>
      if pos.length() >= 1 {
        st = { ..st, detune: node_to_double(pos[0]).unwrap_or(st.detune) }
      }
    "attack" | "att" =>
      if pos.length() >= 1 {
        st = { ..st, attack: node_to_double(pos[0]).unwrap_or(st.attack) }
      }
    "decay" | "dec" =>
      if pos.length() >= 1 {
        st = { ..st, decay: node_to_double(pos[0]).unwrap_or(st.decay) }
      }
    "sustain" | "sus" =>
      if pos.length() >= 1 {
        st = { ..st, sustain: node_to_double(pos[0]).unwrap_or(st.sustain) }
      }
    "release" | "rel" =>
      if pos.length() >= 1 {
        st = { ..st, release: node_to_double(pos[0]).unwrap_or(st.release) }
      }
    "room" | "reverb" => {
      let (v, sigs) = handle_signal_or_scalar("room", st.room)
      st = { ..st, room: v, signals: sigs }
    }
    "rt60" | "size" | "roomsize" =>
      if pos.length() >= 1 {
        st = { ..st, rt60: node_to_double(pos[0]).unwrap_or(st.rt60) }
      }
    "delay" =>
      if pos.length() >= 1 {
        st = { ..st, delay: node_to_double(pos[0]).unwrap_or(st.delay) }
      }
    "delayfb" | "dfb" =>
      if pos.length() >= 1 {
        st = { ..st, delayfb: node_to_double(pos[0]).unwrap_or(st.delayfb) }
      }
    "chorus" =>
      if pos.length() >= 1 {
        st = { ..st, chorus: clamp_d(node_to_double(pos[0]).unwrap_or(0.25), 0.0, 1.0) }
      }
    "duck" =>
      if pos.length() >= 1 {
        st = { ..st, duck: node_to_double(pos[0]).unwrap_or(st.duck) }
      }
    "drive" | "shape" =>
      if pos.length() >= 1 {
        st = { ..st, drive: node_to_double(pos[0]).unwrap_or(st.drive) }
      }
    "orbit" =>
      if pos.length() >= 1 {
        st = { ..st, orbit: node_to_double(pos[0]).unwrap_or(0.0).to_int() }
      }
    "cut" =>
      if pos.length() >= 1 {
        st = { ..st, cut_group: node_to_double(pos[0]).unwrap_or(0.0).to_int() }
      }
    "voicing" => st = { ..st, voicing: true }
    "stage" =>
      if pos.length() >= 1 {
        st = { ..st, stage_plane: stage_plane_from_str(node_to_string(pos[0]).unwrap_or("mid")) }
      }
    "body" =>
      if pos.length() >= 1 {
        st = { ..st, body_preset: node_to_string(pos[0]).unwrap_or("") }
      }
    "exciter" =>
      if pos.length() >= 1 {
        st = { ..st, exciter_kind: node_to_string(pos[0]).unwrap_or("") }
      }
    "coupled" => st = { ..st, coupled: true }
    "mod" =>
      if pos.length() >= 1 {
        st = { ..st, mod_preset: node_to_string(pos[0]).unwrap_or("") }
      }
    "vintage" =>
      if pos.length() >= 1 {
        st = { ..st, vintage: clamp_d(node_to_double(pos[0]).unwrap_or(0.2), 0.0, 1.0) }
      }
    "rit" =>
      if pos.length() >= 1 {
        st = { ..st, rit_amount: clamp_d(node_to_double(pos[0]).unwrap_or(0.2), 0.0, 0.85) }
      }
    "humanize" => {
      let t_ms = match named.get("timing_ms") {
        Some(nd) => node_to_double(nd).unwrap_or(6.0)
        None => if pos.length() >= 1 { node_to_double(pos[0]).unwrap_or(6.0) } else { 6.0 }
      }
      let vel_j = match named.get("vel") {
        Some(nd) => node_to_double(nd).unwrap_or(0.08)
        None => if pos.length() >= 2 { node_to_double(pos[1]).unwrap_or(0.08) } else { 0.08 }
      }
      st = {
        ..st,
        humanize_ms: clamp_d(t_ms, 0.0, @perf.MAX_HUMANIZER_JITTER_MS),
        humanize_vel: clamp_d(vel_j, 0.0, 0.35),
      }
    }
    "breath" => {
      let beats = match named.get("beats") {
        Some(nd) => node_to_double(nd).unwrap_or(0.5)
        None => if pos.length() >= 1 { node_to_double(pos[0]).unwrap_or(0.5) } else { 0.5 }
      }
      st = { ..st, breath_beats: clamp_d(beats, 0.0, 4.0) }
    }
    "dyn" =>
      if pos.length() >= 1 {
        let mk = node_to_string(pos[0]).unwrap_or("mf")
        match dynamic_mark_velocity(mk) {
          Some(target_v) => {
            let next : Array[V2Event] = []
            for e in events {
              ctx.fuel.consume(1, m_nd.span)
              next.push({ ..e, velocity: target_v })
            }
            events = next
          }
          None =>
            ctx.diags.push({
              code: InvalidDynamicMark,
              severity: Error,
              message: "Unknown dynamic mark '" + mk + "' in .dyn().",
              primary_span: pos[0].span,
              secondary_spans: [],
              notes: ["Valid dynamic marks: ppp, pp, p, mp, mf, f, ff, fff, sfz."],
              fixes: [],
            })
        }
      }
    "cresc" | "dim" =>
      if pos.length() >= 2 {
        let a_str = node_to_string(pos[0]).unwrap_or("mp")
        let b_str = node_to_string(pos[1]).unwrap_or("ff")
        match (dynamic_mark_velocity(a_str), dynamic_mark_velocity(b_str)) {
          (Some(va), Some(vb)) => {
            let max_b = if bars < 1 { 1.0 } else { bars.to_double() }
            let next : Array[V2Event] = []
            for e in events {
              ctx.fuel.consume(1, m_nd.span)
              let frac = clamp_d(e.bar_start / max_b, 0.0, 1.0)
              next.push({ ..e, velocity: clamp_d(va + (vb - va) * frac, 0.15, 1.0) })
            }
            events = next
          }
          _ =>
            ctx.diags.push({
              code: InvalidDynamicMark,
              severity: Error,
              message: "Invalid dynamic endpoints in '." + m_tok.text + "()'.",
              primary_span: m_nd.span,
              secondary_spans: [],
              notes: [],
              fixes: [],
            })
        }
      }
    "vel" =>
      if pos.length() >= 1 {
        let toks = split_chord_tokens(node_to_string(pos[0]).unwrap_or("0.8"))
        let vals : Array[Double] = []
        for t in toks {
          match parse_double_str(t) {
            Some(v) => vals.push(clamp_d(v, 0.1, 1.0))
            None =>
              match dynamic_mark_velocity(t) {
                Some(v) => vals.push(v)
                None => ()
              }
          }
        }
        if vals.length() > 0 {
          let next : Array[V2Event] = []
          for i = 0; i < events.length(); i = i + 1 {
            ctx.fuel.consume(1, m_nd.span)
            next.push({ ..events[i], velocity: vals[i % vals.length()] })
          }
          events = next
        }
      }
    "during" =>
      if pos.length() >= 2 {
        let s_b = node_to_double(pos[0]).unwrap_or(0.0)
        let e_b = node_to_double(pos[1]).unwrap_or(bars.to_double())
        st = { ..st, during_start: s_b, during_end: e_b }
        let gated : Array[V2Event] = []
        for e in events {
          ctx.fuel.consume(1, m_nd.span)
          if e.bar_start >= s_b - 1.0e-6 && e.bar_start < e_b - 1.0e-6 {
            gated.push(e)
          }
        }
        events = gated
      }
    "intensity" =>
      if pos.length() >= 1 {
        let lo = node_to_double(pos[0]).unwrap_or(0.0)
        let hi = if pos.length() >= 2 { node_to_double(pos[1]).unwrap_or(1.0) } else { 1.0 }
        st = { ..st, intensity_min: lo, intensity_max: hi }
      }
    "transpose" =>
      if pos.length() >= 1 {
        let semis = node_to_double(pos[0]).unwrap_or(0.0)
        let next : Array[V2Event] = []
        for e in events {
          ctx.fuel.consume(1, m_nd.span)
          next.push({ ..e, midi: clamp_d(e.midi + semis, 12.0, 120.0) })
        }
        events = next
      }
    "diatonic" =>
      if pos.length() >= 1 {
        let steps = node_to_double(pos[0]).unwrap_or(0.0).to_int()
        let next : Array[V2Event] = []
        for e in events {
          ctx.fuel.consume(1, m_nd.span)
          let shifted = @perf.diatonic_step(e.midi.round().to_int(), steps, ctx.key_pc, ctx.key_mode)
          next.push({ ..e, midi: shifted.to_double() })
        }
        events = next
      }
    "invert" => {
      let axis = if pos.length() >= 1 {
        match node_to_string(pos[0]) {
          Some(s) => {
            let sp = @harmony.parse_note(s, default_octave=4) catch {
              _ => { step: 0, midi: 60, fifths_k: 0, has_octave: true }
            }
            sp.midi
          }
          None => node_to_double(pos[0]).unwrap_or(60.0).to_int()
        }
      } else if events.length() > 0 {
        events[0].midi.round().to_int()
      } else {
        60
      }
      let next : Array[V2Event] = []
      for e in events {
        ctx.fuel.consume(1, m_nd.span)
        let m_music = @music.invert_chromatic(axis, @music.Note(@time.Rat::one(), e.midi.round().to_int()))
        let inv_midi = match m_music {
          @music.Note(_, m) => m
          _ => 2 * axis - e.midi.round().to_int()
        }
        next.push({ ..e, midi: clamp_d(inv_midi.to_double(), 12.0, 120.0) })
      }
      events = next
    }
    "retro" | "rev" => {
      let max_b = bars.to_double()
      let next : Array[V2Event] = []
      for e in events {
        ctx.fuel.consume(1, m_nd.span)
        let ns = clamp_d(max_b - e.bar_end, 0.0, max_b)
        let ne = clamp_d(max_b - e.bar_start, ns + 0.02, max_b)
        next.push({ ..e, bar_start: ns, bar_end: ne })
      }
      events = next
    }
    "fast" =>
      if pos.length() >= 1 {
        let f = clamp_d(node_to_double(pos[0]).unwrap_or(2.0), 0.125, 64.0)
        let reps = if f < 1.0 { 1 } else { f.to_int() }
        let next : Array[V2Event] = []
        for e in events {
          let bb = e.bar_start.to_int()
          let rs = e.bar_start - bb.to_double()
          let re = e.bar_end - bb.to_double()
          for r = 0; r < reps; r = r + 1 {
            ctx.fuel.consume(1, m_nd.span)
            let ns = bb.to_double() + (r.to_double() + rs) / f
            let ne = bb.to_double() + (r.to_double() + re) / f
            if ns < bars.to_double() {
              next.push({ ..e, bar_start: ns, bar_end: clamp_d(ne, ns + 0.01, bars.to_double()) })
            }
          }
        }
        events = next
      }
    "slow" =>
      if pos.length() >= 1 {
        let f = clamp_d(node_to_double(pos[0]).unwrap_or(2.0), 0.125, 64.0)
        let next : Array[V2Event] = []
        for e in events {
          ctx.fuel.consume(1, m_nd.span)
          let ns = e.bar_start * f
          let ne = e.bar_end * f
          if ns < bars.to_double() {
            next.push({ ..e, bar_start: ns, bar_end: clamp_d(ne, ns + 0.01, bars.to_double()) })
          }
        }
        events = next
      }
    "euclid" =>
      if pos.length() >= 2 && events.length() > 0 {
        let pulses = node_to_double(pos[0]).unwrap_or(3.0).to_int()
        let steps = node_to_double(pos[1]).unwrap_or(8.0).to_int()
        let rot = if pos.length() >= 3 { node_to_double(pos[2]).unwrap_or(0.0).to_int() } else { 0 }
        let mask = euclid_hits(pulses, steps, rot)
        let step_d = 1.0 / (if steps < 1 { 1 } else { steps }).to_double()
        let next : Array[V2Event] = []
        let mut idx = 0
        for b = 0; b < bars; b = b + 1 {
          for s = 0; s < mask.length(); s = s + 1 {
            ctx.fuel.consume(1, m_nd.span)
            if mask[s] {
              let proto = events[idx % events.length()]
              idx = idx + 1
              let st_t = b.to_double() + s.to_double() * step_d
              next.push({ ..proto, bar_start: st_t, bar_end: st_t + step_d })
            }
          }
        }
        events = next
      }
    "canon" => {
      let delay_b = match named.get("delay") {
        Some(nd) => node_to_double(nd).unwrap_or(1.0)
        None => if pos.length() >= 1 { node_to_double(pos[0]).unwrap_or(1.0) } else { 1.0 }
      }
      let trans = match named.get("transpose") {
        Some(nd) => node_to_double(nd).unwrap_or(-5.0).to_int()
        None => if pos.length() >= 2 { node_to_double(pos[1]).unwrap_or(-5.0).to_int() } else { -5 }
      }
      let next : Array[V2Event] = []
      for e in events {
        ctx.fuel.consume(1, m_nd.span)
        next.push(e)
      }
      for e in events {
        ctx.fuel.consume(1, m_nd.span)
        let ns = e.bar_start + delay_b
        let ne = e.bar_end + delay_b
        if ns < bars.to_double() {
          next.push({
            ..e,
            bar_start: ns,
            bar_end: clamp_d(ne, ns + 0.02, bars.to_double()),
            midi: clamp_d(e.midi + trans.to_double(), 12.0, 120.0),
          })
        }
      }
      events = next
    }
    "every" =>
      if pos.length() >= 2 {
        let period = node_to_double(pos[0]).unwrap_or(2.0).to_int()
        let next : Array[V2Event] = []
        if period >= 1 {
          for e in events {
            ctx.fuel.consume(1, m_nd.span)
            if e.bar_start.to_int() % period == 0 {
              for t_ev in apply_v2_transform_by_name(ctx, [e], bars, pos[1]) {
                next.push(t_ev)
              }
            } else {
              next.push(e)
            }
          }
          events = next
        }
      }
    "whenmod" =>
      if pos.length() >= 3 {
        let modulus = node_to_double(pos[0]).unwrap_or(4.0).to_int()
        let thresh = node_to_double(pos[1]).unwrap_or(2.0).to_int()
        let next : Array[V2Event] = []
        if modulus >= 1 {
          for e in events {
            ctx.fuel.consume(1, m_nd.span)
            if e.bar_start.to_int() % modulus >= thresh {
              for t_ev in apply_v2_transform_by_name(ctx, [e], bars, pos[2]) {
                next.push(t_ev)
              }
            } else {
              next.push(e)
            }
          }
          events = next
        }
      }
    "chunk" =>
      if pos.length() >= 2 {
        let n_chunks = node_to_double(pos[0]).unwrap_or(4.0).to_int()
        if n_chunks >= 1 {
          let next : Array[V2Event] = []
          for e in events {
            ctx.fuel.consume(1, m_nd.span)
            let b = e.bar_start.to_int()
            let active_chunk = b % n_chunks
            let rel = e.bar_start - b.to_double()
            let cur_chunk = (rel * n_chunks.to_double()).to_int()
            if cur_chunk == active_chunk {
              for t_ev in apply_v2_transform_by_name(ctx, [e], bars, pos[1]) {
                next.push(t_ev)
              }
            } else {
              next.push(e)
            }
          }
          events = next
        }
      }
    "off" =>
      if pos.length() >= 2 {
        let dt = node_to_double(pos[0]).unwrap_or(0.25)
        let transformed = apply_v2_transform_by_name(ctx, events, bars, pos[1])
        let next : Array[V2Event] = []
        for e in events {
          ctx.fuel.consume(1, m_nd.span)
          next.push(e)
        }
        for e in transformed {
          ctx.fuel.consume(1, m_nd.span)
          let ns = e.bar_start + dt
          if ns < bars.to_double() {
            next.push({ ..e, bar_start: ns, bar_end: clamp_d(e.bar_end + dt, ns + 0.02, bars.to_double()) })
          }
        }
        events = next
      }
    "jux" =>
      if pos.length() >= 1 {
        let transformed = apply_v2_transform_by_name(ctx, events, bars, pos[0])
        let next : Array[V2Event] = []
        for e in events {
          ctx.fuel.consume(1, m_nd.span)
          next.push(e)
        }
        for e in transformed {
          ctx.fuel.consume(1, m_nd.span)
          next.push(e)
        }
        events = next
      }
    "over" =>
      if pos.length() >= 1 {
        let (h_opt, use_cad) = lookup_harmony_from_node(ctx, pos[0])
        match h_opt {
          Some(h) => {
            let voicings = if use_cad { h.cadence_voicings } else { h.voicings }
            if voicings.length() > 0 {
              let next : Array[V2Event] = []
              for i = 0; i < events.length(); i = i + 1 {
                ctx.fuel.consume(1, m_nd.span)
                let e = events[i]
                let ch = voicings[e.bar_start.to_int() % voicings.length()]
                let m = if ch.length() > 0 { ch[i % ch.length()] } else { e.midi.round().to_int() }
                next.push({ ..e, midi: m.to_double() })
              }
              events = next
            }
          }
          None => ()
        }
      }
    _ => ()
  }
  { events, bars, state: st }
}

///|
fn eval_v2_expr(
  ctx : EvalV2Ctx,
  node : CstNode,
) -> V2PatternValue raise FuelError {
  ctx.fuel.consume(1, node.span)
  if node.kind == CallExpr {
    return eval_v2_call_head(ctx, node)
  }
  if node.kind == IdentRef {
    match first_token_of_kind(node, Ident) {
      Some(t) =>
        match ctx.motifs.get(t.text) {
          Some(mval) => {
            // Deep-copy events while consuming fuel so exponential DAG bombs halt cleanly!
            let copied : Array[V2Event] = []
            for e in mval.events {
              ctx.fuel.consume(1, t.span)
              copied.push(e)
            }
            return { events: copied, bars: mval.bars, state: mval.state }
          }
          None =>
            if t.text == "silence" {
              return { events: [], bars: ctx.default_bars, state: V2TrackState::default(ctx.default_bars) }
            } else {
              ctx.diags.push({
                code: UnknownMotif,
                severity: Error,
                message: "Unknown motif or track binding '" + t.text + "'.",
                primary_span: t.span,
                secondary_spans: [],
                notes: ["Declare 'motif " + t.text + " = ...' or 'let " + t.text + " = ...' first."],
                fixes: [],
              })
              return { events: [], bars: ctx.default_bars, state: V2TrackState::default(ctx.default_bars) }
            }
        }
      None => return { events: [], bars: ctx.default_bars, state: V2TrackState::default(ctx.default_bars) }
    }
  }
  if node.kind == ParenExpr {
    for el in node.children {
      match el {
        Node(ch) => return eval_v2_expr(ctx, ch)
        _ => ()
      }
    }
    return { events: [], bars: ctx.default_bars, state: V2TrackState::default(ctx.default_bars) }
  }
  if node.kind == ExprChain {
    let mut cur : V2PatternValue = {
      events: [],
      bars: ctx.default_bars,
      state: V2TrackState::default(ctx.default_bars),
    }
    let mut has_head = false
    for el in node.children {
      match el {
        Node(ch) if !has_head &&
          (ch.kind == CallExpr || ch.kind == IdentRef || ch.kind == ParenExpr) => {
          cur = eval_v2_expr(ctx, ch)
          has_head = true
        }
        Node(ch) if ch.kind == MethodCall =>
          cur = apply_v2_method(ctx, cur, ch)
        Node(ch) if ch.kind == BinaryExpr => {
          let mut is_seq = true
          let mut rhs_nd : CstNode? = None
          for bel in ch.children {
            match bel {
              Tok(t) if t.kind == Pipe => is_seq = false
              Tok(t) if t.kind == Plus => is_seq = true
              Node(r) => rhs_nd = Some(r)
              _ => ()
            }
          }
          match rhs_nd {
            Some(r) => {
              let rhs = eval_v2_expr(ctx, r)
              let combined : Array[V2Event] = []
              let mut lhs_max = 0.0
              for e in cur.events {
                ctx.fuel.consume(1, ch.span)
                if e.bar_end > lhs_max {
                  lhs_max = e.bar_end
                }
                combined.push(e)
              }
              if is_seq {
                let shift = if lhs_max > 0.0 { lhs_max.ceil() } else { cur.bars.to_double() }
                let mut total_max = shift
                for e in rhs.events {
                  ctx.fuel.consume(1, ch.span)
                  let ns = e.bar_start + shift
                  let ne = e.bar_end + shift
                  if ne > total_max {
                    total_max = ne
                  }
                  combined.push({ ..e, bar_start: ns, bar_end: ne })
                }
                cur = {
                  events: combined,
                  bars: total_max.ceil().to_int(),
                  state: cur.state,
                }
              } else {
                for e in rhs.events {
                  ctx.fuel.consume(1, ch.span)
                  combined.push(e)
                }
                let max_b = if rhs.bars > cur.bars { rhs.bars } else { cur.bars }
                cur = { events: combined, bars: max_b, state: cur.state }
              }
            }
            None => ()
          }
        }
        _ => ()
      }
    }
    return cur
  }
  { events: [], bars: ctx.default_bars, state: V2TrackState::default(ctx.default_bars) }
}

///|
fn materialize_v2_events(
  track_name : String,
  track_idx : Int,
  pat : V2PatternValue,
  bar_offset : Double,
  bar_limit : Int,
  tempo_map : @score.TempoMap,
  groove : @perf.GrooveStyle,
  kth_opt : @perf.KthConfig?,
  key_pc : Int,
  seed : UInt64,
  fuel : FuelMeter,
  out_events : Array[EventV2],
  track_curves : Array[(String, Array[@score.AutoCurve])],
) -> Unit raise FuelError {
  let st = pat.state
  // Sample continuous signal curves for this track
  if st.signals.length() > 0 {
    let curves : Array[@score.AutoCurve] = []
    for pair in st.signals {
      let ac = sample_signal_to_auto_curve(pair.0, pair.1, bar_limit, fuel)
      let _ = @score.validate_curve(ac, track_name + "." + pair.0) catch { _ => () }
      curves.push(ac)
    }
    track_curves.push((track_name, curves))
  }
  // Prepare humanizer
  let humanizer = @perf.PinkHumanizer::new(
    seed ^ (track_idx.to_int64().reinterpret_as_uint64() * 0x9E37_79B9_7F4A_7C15UL),
    max_jitter_ms=if st.humanize_ms > 0.0 { st.humanize_ms } else { 0.0 },
  )
  let total_dur_bars = bar_limit.to_double()
  let breath_bars = st.breath_beats / 4.0
  let cut_end = if breath_bars > 0.0 && total_dur_bars > breath_bars {
    total_dur_bars - breath_bars
  } else {
    total_dur_bars
  }
  let raw_perf : Array[@perf.PerfNote] = []
  let meta_list : Array[V2Event] = []
  let mut max_ev_end = 0.0
  for ev in pat.events {
    if ev.bar_end > max_ev_end {
      max_ev_end = ev.bar_end
    }
  }
  let tile_span = if pat.bars > 0 {
    pat.bars.to_double()
  } else if max_ev_end > 0.0 {
    max_ev_end.ceil()
  } else {
    total_dur_bars
  }
  let safe_tile = if tile_span < 1.0 { 1.0 } else { tile_span }
  let max_passes = if cut_end > 0.0 && pat.events.length() > 0 {
    (cut_end / safe_tile).ceil().to_int()
  } else {
    1
  }
  let clamped_passes = if max_passes < 1 {
    1
  } else if max_passes > 64 {
    64
  } else {
    max_passes
  }
  for pass_idx = 0; pass_idx < clamped_passes; pass_idx = pass_idx + 1 {
    let pass_offset = pass_idx.to_double() * safe_tile
    if pass_offset >= cut_end - 1.0e-6 {
      break
    }
    for ev in pat.events {
      fuel.consume(1, ev.span)
      let rel_s = pass_offset + ev.bar_start
      if rel_s >= cut_end - 1.0e-6 {
        continue
      }
      let rel_e = clamp_d(pass_offset + ev.bar_end, rel_s + 0.02, cut_end)
      // Apply phrase ritardando warp if set on track/section
      let (warped_s, warped_e) = if st.rit_amount > 0.0 && total_dur_bars > 0.0 {
        let x0 = clamp_d(rel_s / total_dur_bars, 0.0, 1.0)
        let x1 = clamp_d(rel_e / total_dur_bars, 0.0, 1.0)
        let t0 = @perf.runner_ritard_time(x0, st.rit_amount) catch { _ => x0 }
        let t1 = @perf.runner_ritard_time(x1, st.rit_amount) catch { _ => x1 }
        (t0 * total_dur_bars, clamp_d(t1 * total_dur_bars, t0 * total_dur_bars + 0.02, total_dur_bars * (1.0 + st.rit_amount)))
      } else {
        (rel_s, rel_e)
      }
      let abs_s_beat = (bar_offset + warped_s) * 4.0
      let abs_e_beat = (bar_offset + warped_e) * 4.0
      let mut onset_sec = tempo_map.beat_to_sec(abs_s_beat)
      let raw_dur = tempo_map.beat_to_sec(abs_e_beat) - onset_sec
      let dur_sec = clamp_d(raw_dur * ev.gate_ratio, @perf.MIN_NOTE_DUR_SEC, 32.0)
      let mut vel = ev.velocity
      if st.humanize_ms > 0.0 {
        onset_sec = clamp_d(onset_sec + humanizer.next_timing_sec(), 0.0, 3600.0)
      }
      if st.humanize_vel > 0.0 {
        vel = clamp_d(vel + humanizer.next_velocity_offset(depth=st.humanize_vel), 0.15, 1.0)
      }
      let phrase_pos = if total_dur_bars > 0.0 {
        clamp_d(rel_s / total_dur_bars, 0.0, 1.0)
      } else {
        0.0
      }
      raw_perf.push(
        @perf.PerfNote::new(
          onset_sec~,
          dur_sec~,
          midi=ev.midi.round().to_int(),
          velocity=vel,
          track_id=track_idx,
          voice_id=track_idx,
          phrase_pos~,
          is_final_phrase=st.rit_amount > 0.0,
          chord_root_pc=key_pc,
          key_root_pc=key_pc,
        ),
      )
      meta_list.push({ ..ev, bar_start: rel_s, bar_end: rel_e })
    }
  }
  // Apply global KTH performance rules & Groove if enabled
  let perf_after_kth = match kth_opt {
    Some(kcfg) =>
      if raw_perf.length() > 0 {
        @perf.apply_kth_palette(raw_perf, kcfg)
      } else {
        raw_perf
      }
    None => raw_perf
  }
  let final_perf = if groove != @perf.Straight && perf_after_kth.length() > 0 {
    let g_hum = @perf.PinkHumanizer::new(seed ^ 0xA5A5UL, max_jitter_ms=3.0)
    @perf.apply_groove(
      perf_after_kth,
      groove,
      _tid => @perf.Solo,
      tempo_map.default_bpm,
      g_hum,
    )
  } else {
    perf_after_kth
  }
  let count = if final_perf.length() < meta_list.length() {
    final_perf.length()
  } else {
    meta_list.length()
  }
  for i = 0; i < count; i = i + 1 {
    let pn = final_perf[i]
    let me = meta_list[i]
    let bar_at = bar_offset + me.bar_start
    // Sample initial signal values at event onset
    let mut lpf_v = st.lpf
    let mut pan_v = st.pan
    let mut gain_v = st.gain
    let mut fm_v = st.fm
    let mut wt_v = st.wt_pos
    let mut room_v = st.room
    for pair in st.signals {
      let sv = eval_signal_at_bar(pair.1, bar_at)
      match pair.0 {
        "cutoff_hz" => lpf_v = sv
        "pan" => pan_v = clamp_d(sv, 0.0, 1.0)
        "gain" => gain_v = clamp_d(sv, 0.0, 2.0)
        "fm_index" => fm_v = clamp_d(sv, 0.0, 32.0)
        "wt_pos" => wt_v = clamp_d(sv, 0.0, 1.0)
        "room" => room_v = clamp_d(sv, 0.0, 1.0)
        _ => ()
      }
    }
    out_events.push({
      onset_sec: pn.onset_sec,
      dur_sec: pn.dur_sec,
      midi: pn.midi.to_double(),
      velocity: clamp_d(pn.velocity, 0.1, 1.0),
      gain: gain_v,
      pan: pan_v,
      lpf: lpf_v,
      hpf: st.hpf,
      resonance: st.resonance,
      fm: fm_v,
      fmh: st.fmh,
      wt_pos: wt_v,
      vibrato_depth: if pn.vibrato_depth > 0.0 { pn.vibrato_depth } else { me.vibrato_depth },
      vibrato_delay_ms: pn.vibrato_delay_ms,
      glide_sec: me.glide_sec,
      synth: st.sound,
      ftype: st.ftype,
      sample_name: me.sample_name,
      stage_plane: st.stage_plane,
      body_preset: st.body_preset,
      exciter_kind: st.exciter_kind,
      coupled: st.coupled,
      mod_preset: st.mod_preset,
      vintage: st.vintage,
      room: room_v,
      rt60: st.rt60,
      delay: st.delay,
      delayfb: st.delayfb,
      chorus: st.chorus,
      cut_group: st.cut_group,
      orbit: st.orbit,
      bar_index: bar_at.to_int(),
    })
  }
}

///|
fn v1_program_to_song_v2(
  prog : CompiledProgram,
  diags : Array[Diagnostic],
) -> CompiledSongV2 {
  let tmap = @score.TempoMap::constant(prog.header.tempo)
  let total_bars = prog.header.bars
  let total_sec = tmap.beat_to_sec(total_bars.to_double() * 4.0)
  let events : Array[EventV2] = []
  for tr in prog.tracks {
    let p = tr.params
    for ev in tr.events {
      if ev.kind == Rest {
        continue
      }
      let onset_sec = tmap.beat_to_sec(ev.bar_start * 4.0)
      let end_sec = tmap.beat_to_sec(ev.bar_end * 4.0)
      let dur_sec = clamp_d(end_sec - onset_sec, @perf.MIN_NOTE_DUR_SEC, 32.0)
      let midi_val = match ev.kind {
        Note => {
          let sp = @harmony.parse_note(ev.value, default_octave=4) catch {
            _ => { step: 0, midi: 60, fifths_k: 0, has_octave: true }
          }
          sp.midi.to_double()
        }
        Chord => {
          let cs = @harmony.parse_chord_symbol(ev.value) catch {
            _ =>
              @harmony.parse_chord_symbol("Cm") catch {
                _ => {
                  root: { step: 0, midi: 60, fifths_k: 0, has_octave: true },
                  root_pc: 0,
                  quality: @harmony.Minor,
                  quality_raw: "m",
                  bass: None,
                  bass_pc: None,
                  tensions: [],
                  intervals: [0, 3, 7],
                  pitch_classes: [0, 3, 7],
                }
              }
          }
          (48 + cs.root_pc).to_double()
        }
        _ => 60.0
      }
      events.push({
        ..EventV2::default(),
        onset_sec,
        dur_sec,
        midi: midi_val,
        velocity: 0.85,
        gain: p.gain,
        pan: p.pan,
        lpf: p.lpf,
        hpf: p.hpf,
        resonance: p.resonance,
        fm: p.fm,
        fmh: p.fmh,
        synth: p.sound,
        ftype: p.ftype,
        sample_name: if ev.kind == Sound { ev.value } else { "" },
        room: p.room,
        rt60: p.rt60,
        delay: p.delay,
        delayfb: p.delayfb,
        cut_group: p.cut,
        orbit: p.orbit,
        bar_index: ev.bar_start.to_int(),
      })
    }
  }
  {
    song: prog,
    tempo_map: tmap,
    total_bars,
    total_sec,
    section_arcs: [@score.SectionArc::default(name="main", start_bar=0, end_bar=total_bars)],
    track_curves: [],
    tape_amount: 0.0,
    sympathetic_db: -36.0,
    room_preset: "hall",
    events,
    diagnostics: diags,
    has_v2_features: false,
  }
}

///|
pub fn compile_wzr_v2(
  src : String,
  seed? : UInt64 = 0x5EED_BAC4_0002UL,
) -> CompiledSongV2 raise DslError {
  let doc_rev = compute_doc_rev(src)
  let parsed = parse_cst(src)
  let has_v2 = cst_has_v2_constructs(parsed.root)
  if !has_v2 {
    let out = compile_wzr(src, fuel_limit=DEFAULT_V2_FUEL_LIMIT)
    match out.program {
      Some(prog) if out.ok => return v1_program_to_song_v2(prog, out.diagnostics)
      _ => {
        for d in out.diagnostics {
          if d.code == FuelExhausted {
            raise FuelLimitExceeded(
              used=out.fuel_used,
              limit=out.fuel_limit,
              span=d.primary_span,
            )
          }
        }
        raise CompileFailed(
          diagnostics=out.diagnostics,
          message="v1 .wzr compilation failed with " +
          out.diagnostics.length().to_string() +
          " diagnostic(s).",
        )
      }
    }
  }
  // ---- Full v2 Pipeline ----
  let diags : Array[Diagnostic] = []
  for d in parsed.diagnostics {
    diags.push(d)
  }
  let fuel = FuelMeter::new(DEFAULT_V2_FUEL_LIMIT)
  let mut header = SongHeader::default()
  let mut stage_cfg = StageConfig::default()
  let mut groove = @perf.Straight
  let mut kth_opt : @perf.KthConfig? = None
  let mut tempo_map_node : CstNode? = None
  let harmony_nodes : Array[CstNode] = []
  let fugue_nodes : Array[CstNode] = []
  let canon_nodes : Array[CstNode] = []
  let binding_order : Array[String] = []
  let bindings : Map[String, (CstNode, TextSpan)] = Map([])
  let track_nodes : Array[CstNode] = []
  let section_nodes : Map[String, CstNode] = Map([])
  let arrange_order : Array[(String, TextSpan)] = []
  // Pass 1: collect top-level items & headers
  try {
    for el in parsed.root.children {
      match el {
        Node(nd) =>
          match nd.kind {
            HeaderDirective => {
              let kw = match first_token_of_kind(nd, Ident) {
                Some(t) => t.text
                None => ""
              }
              if kw == "groove" {
                match first_node_of_kind(nd, Literal) {
                  Some(lit) =>
                    groove = groove_style_from_str(node_to_string(lit).unwrap_or("straight"))
                  None => ()
                }
              } else if kw == "kth" {
                match first_node_of_kind(nd, Literal) {
                  Some(lit) =>
                    kth_opt = kth_config_from_str(node_to_string(lit).unwrap_or("literal"))
                  None => ()
                }
              } else {
                header = eval_header_directive(nd, header, fuel, diags)
              }
            }
            MasterBlock => {
              let m = eval_master_block(nd, header.master, fuel, diags)
              header = { ..header, master: m }
            }
            TempoMapBlock => tempo_map_node = Some(nd)
            StageBlock => stage_cfg = parse_stage_block(nd)
            HarmonyBlock => harmony_nodes.push(nd)
            FugueBlock => fugue_nodes.push(nd)
            CanonBlock => canon_nodes.push(nd)
            MotifDecl | LetDecl =>
              match (binding_name_ident(nd), first_node_of_kind(nd, ExprChain)) {
                (Some(n_tok), Some(rhs)) => {
                  binding_order.push(n_tok.text)
                  bindings[n_tok.text] = (rhs, n_tok.span)
                }
                _ => ()
              }
            TrackDecl => track_nodes.push(nd)
            SectionBlock =>
              match block_name_ident(nd) {
                Some(t) => section_nodes[t.text] = nd
                None => ()
              }
            ArrangeStmt =>
              match first_node_of_kind(nd, ArrayLit) {
                Some(arr) =>
                  for ael in arr.children {
                    match ael {
                      Node(id_nd) if id_nd.kind == IdentRef =>
                        match first_token_of_kind(id_nd, Ident) {
                          Some(t) => arrange_order.push((t.text, t.span))
                          None => ()
                        }
                      _ => ()
                    }
                  }
                None => ()
              }
            _ => ()
          }
        _ => ()
      }
    }
  } catch {
    OutOfFuel(span~) =>
      raise FuelLimitExceeded(used=fuel.used(), limit=fuel.limit, span~)
  }
  // Pass 2: Topological cycle detection on motif/let bindings (raises CyclicBinding W0015!)
  let topo_order = topo_sort_bindings(binding_order, bindings, diags)
  let (scale_def, key_pc, is_minor, key_mode, mode_str) = resolve_scale_header(header.scale)
  let scale_pcs = scale_pcs_of(scale_def)
  // Pass 3: Resolve harmonies
  let harmonies : Map[String, HarmonySpec] = Map([])
  for h_nd in harmony_nodes {
    match parse_harmony_block(h_nd, header.bars, key_pc, mode_str, seed) {
      Some(hs) => harmonies[hs.name] = hs
      None => ()
    }
  }
  let ctx : EvalV2Ctx = {
    default_bars: header.bars,
    scale_def,
    scale_pcs,
    key_pc,
    is_minor,
    key_mode,
    seed,
    harmonies,
    motifs: Map([]),
    fuel,
    diags,
    ornament_tripped: false,
  }
  // Pass 4: Evaluate motifs/lets, fugues, canons, and tracks under FuelMeter
  let track_order : Array[String] = []
  let tracks_map : Map[String, V2PatternValue] = Map([])
  try {
    for b_name in topo_order {
      match bindings.get(b_name) {
        Some((rhs, _)) => {
          let val = eval_v2_expr(ctx, rhs)
          ctx.motifs[b_name] = val
        }
        None => ()
      }
    }
    for f_nd in fugue_nodes {
      let (fname, fval) = eval_fugue_block(
        f_nd,
        scale_def,
        is_minor,
        seed,
        ctx.fuel,
        ctx.diags,
      )
      track_order.push(fname)
      tracks_map[fname] = fval
      ctx.motifs[fname] = fval
    }
    for c_nd in canon_nodes {
      let (cname, cval) = eval_canon_block(c_nd, scale_def, header.bars, ctx.fuel)
      track_order.push(cname)
      tracks_map[cname] = cval
      ctx.motifs[cname] = cval
    }
    for t_nd in track_nodes {
      match (track_decl_ident(t_nd), first_node_of_kind(t_nd, ExprChain)) {
        (Some(name_tok), Some(chain)) => {
          let val = eval_v2_expr(ctx, chain)
          track_order.push(name_tok.text)
          tracks_map[name_tok.text] = val
          ctx.motifs[name_tok.text] = val
        }
        _ => ()
      }
    }
  } catch {
    OutOfFuel(span~) => {
      let code : DiagnosticCode = if ctx.ornament_tripped {
        OrnamentFuelExceeded
      } else {
        FuelExhausted
      }
      ctx.diags.push({
        code,
        severity: Error,
        message: "DSL v2 evaluation exceeded deterministic fuel budget (" +
        ctx.fuel.limit.to_string() +
        " steps).",
        primary_span: span,
        secondary_spans: [],
        notes: ["Reduce exponential motif duplication or ornament repetitions."],
        fixes: [],
      })
      raise FuelLimitExceeded(used=ctx.fuel.used(), limit=ctx.fuel.limit, span~)
    }
  }
  // Check for fatal errors (like W0020 InvalidSignalRange, W0016, W0017, W0019, W0022)
  for d in ctx.diags {
    if d.code == InvalidSignalRange {
      raise InvalidSignal(message=d.message, span=d.primary_span)
    }
  }
  // Pass 5: Arrange sections (if `arrange [...]` present) or materialize all tracks directly
  let section_arcs : Array[@score.SectionArc] = []
  let mut total_bars = header.bars
  let all_events : Array[EventV2] = []
  let track_curves : Array[(String, Array[@score.AutoCurve])] = []
  let compiled_tracks : Array[CompiledTrack] = []
  if arrange_order.length() > 0 {
    // Compute total bars across sections first for TempoMap & NarrativeFormPlanner
    let sec_bars_list : Array[(String, Int, CstNode)] = []
    let mut sum_bars = 0
    for pair in arrange_order {
      let (sname, sspan) = pair
      match section_nodes.get(sname) {
        Some(snd) => {
          let sbars = match first_node_of_kind(snd, ArgList) {
            Some(al) => {
              let (pos, _) = extract_named_or_pos_args(al)
              if pos.length() >= 1 {
                node_to_double(pos[0]).unwrap_or(4.0).to_int()
              } else {
                4
              }
            }
            None => 4
          }
          let safe_b = if sbars < 1 { 1 } else { sbars }
          sec_bars_list.push((sname, safe_b, snd))
          sum_bars = sum_bars + safe_b
        }
        None =>
          ctx.diags.push({
            code: UnknownSection,
            severity: Error,
            message: "Unknown section '" + sname + "' in arrange statement.",
            primary_span: sspan,
            secondary_spans: [],
            notes: ["Declare 'section " + sname + "(bars) { ... }' before arrange."],
            fixes: [],
          })
      }
    }
    if sum_bars > 0 {
      total_bars = sum_bars
    }
    let tempo_map = match tempo_map_node {
      Some(tnd) => parse_tempo_map_block(tnd, header.tempo, total_bars)
      None => @score.TempoMap::constant(header.tempo)
    }
    // Consult NarrativeFormPlanner for golden-ratio tension/climax guidance
    let narrative_opt : @form.NarrativePlan? = Some(
      @form.NarrativeFormPlanner::plan(
        @form.ThroughComposed(if total_bars >= 8 { total_bars } else { 8 }),
        if total_bars >= 8 { total_bars } else { 8 },
        tempo_map.default_bpm,
        seed,
      ),
    ) catch {
      _ => None
    }
    let mut cur_bar = 0
    let mut tr_counter = 0
    try {
      for si = 0; si < sec_bars_list.length(); si = si + 1 {
        let (sname, sbars, snd) = sec_bars_list[si]
        let is_peak = sname == "climax" || sname == "peak" || (sec_bars_list.length() >= 3 && si == sec_bars_list.length() - 2)
        let mut pre_breath = if is_peak { 0.5 } else { 0.0 }
        let mut t_lufs = if is_peak { -12.0 } else { -16.0 }
        let mut t_tens = if is_peak { 0.88 } else { 0.45 }
        match narrative_opt {
          Some(np) if si < np.section_arcs.length() => {
            t_lufs = np.section_arcs[si].target_lufs
            t_tens = np.section_arcs[si].target_tension
          }
          _ => ()
        }
        for el in snd.children {
          match el {
            Node(item) if item.kind == ExprChain => {
              let v = eval_v2_expr(ctx, item)
              if v.state.breath_beats > pre_breath {
                pre_breath = v.state.breath_beats
              }
              materialize_v2_events(
                sname + "." + tr_counter.to_string(),
                tr_counter,
                v,
                cur_bar.to_double(),
                sbars,
                tempo_map,
                groove,
                kth_opt,
                key_pc,
                seed,
                ctx.fuel,
                all_events,
                track_curves,
              )
              tr_counter = tr_counter + 1
            }
            Node(entry) if entry.kind == BlockEntry =>
              match first_token_of_kind(entry, Ident) {
                Some(k_tok) if k_tok.text == "breath" =>
                  for eel in entry.children {
                    match eel {
                      Node(vnd) =>
                        match node_to_double(vnd) {
                          Some(bv) => pre_breath = clamp_d(bv, 0.0, 4.0)
                          None => ()
                        }
                      _ => ()
                    }
                  }
                Some(k_tok) =>
                  for eel in entry.children {
                    match eel {
                      Node(expr_nd) => {
                        let v = eval_v2_expr(ctx, expr_nd)
                        materialize_v2_events(
                          sname + "." + k_tok.text,
                          tr_counter,
                          v,
                          cur_bar.to_double(),
                          sbars,
                          tempo_map,
                          groove,
                          kth_opt,
                          key_pc,
                          seed,
                          ctx.fuel,
                          all_events,
                          track_curves,
                        )
                        tr_counter = tr_counter + 1
                        break
                      }
                      _ => ()
                    }
                  }
                None => ()
              }
            _ => ()
          }
        }
        section_arcs.push({
          name: sname,
          start_bar: cur_bar,
          end_bar: cur_bar + sbars,
          target_lufs: t_lufs,
          target_tension: t_tens,
          target_novelty: @form.WUNDT_OPTIMUM,
          width_start: if is_peak { 0.7 } else { 0.45 },
          width_end: if is_peak { 1.0 } else { 0.65 },
          pre_breath_beats: pre_breath,
          is_climax: is_peak,
        })
        cur_bar = cur_bar + sbars
      }
    } catch {
      OutOfFuel(span~) =>
        raise FuelLimitExceeded(used=ctx.fuel.used(), limit=ctx.fuel.limit, span~)
    }
    if has_errors(ctx.diags) {
      raise CompileFailed(
        diagnostics=ctx.diags,
        message="DSL v2 compilation failed with " + ctx.diags.length().to_string() + " diagnostic(s).",
      )
    }
    let total_sec = tempo_map.beat_to_sec(total_bars.to_double() * 4.0)
    let song_prog : ParsedSong = {
      header: { ..header, bars: total_bars, tempo: tempo_map.default_bpm },
      tracks: compiled_tracks,
      span_table: { spans: [] },
      doc_rev,
      total_events: all_events.length(),
    }
    return {
      song: song_prog,
      tempo_map,
      total_bars,
      total_sec,
      section_arcs,
      track_curves,
      tape_amount: stage_cfg.tape_amount,
      sympathetic_db: stage_cfg.sympathetic_db,
      room_preset: stage_cfg.room_preset,
      events: all_events,
      diagnostics: ctx.diags,
      has_v2_features: true,
    }
  }
  // No `arrange [...]`: materialize all top-level tracks directly
  for tname in track_order {
    match tracks_map.get(tname) {
      Some(v) =>
        if v.bars > total_bars {
          total_bars = v.bars
        }
      None => ()
    }
  }
  let tempo_map = match tempo_map_node {
    Some(tnd) => parse_tempo_map_block(tnd, header.tempo, total_bars)
    None => @score.TempoMap::constant(header.tempo)
  }
  try {
    for ti = 0; ti < track_order.length(); ti = ti + 1 {
      let tname = track_order[ti]
      match tracks_map.get(tname) {
        Some(v) =>
          materialize_v2_events(
            tname,
            ti,
            v,
            0.0,
            total_bars,
            tempo_map,
            groove,
            kth_opt,
            key_pc,
            seed,
            ctx.fuel,
            all_events,
            track_curves,
          )
        None => ()
      }
    }
  } catch {
    OutOfFuel(span~) =>
      raise FuelLimitExceeded(used=ctx.fuel.used(), limit=ctx.fuel.limit, span~)
  }
  if has_errors(ctx.diags) {
    raise CompileFailed(
      diagnostics=ctx.diags,
      message="DSL v2 compilation failed with " + ctx.diags.length().to_string() + " diagnostic(s).",
    )
  }
  section_arcs.push(@score.SectionArc::default(name="main", start_bar=0, end_bar=total_bars))
  let total_sec = tempo_map.beat_to_sec(total_bars.to_double() * 4.0)
  let song_prog : ParsedSong = {
    header: { ..header, bars: total_bars, tempo: tempo_map.default_bpm },
    tracks: compiled_tracks,
    span_table: { spans: [] },
    doc_rev,
    total_events: all_events.length(),
  }
  {
    song: song_prog,
    tempo_map,
    total_bars,
    total_sec,
    section_arcs,
    track_curves,
    tape_amount: stage_cfg.tape_amount,
    sympathetic_db: stage_cfg.sympathetic_db,
    room_preset: stage_cfg.room_preset,
    events: all_events,
    diagnostics: ctx.diags,
    has_v2_features: true,
  }
}
