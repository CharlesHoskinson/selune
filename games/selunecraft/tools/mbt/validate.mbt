///| Exact SeluneCraft v2 ElevenLabs audio cue-sheet & manifest validator (SC2-015).

///|
let music_ids : Array[String] = ["music_day_meadow", "music_astral_midnight"]

///|
let ambience_ids : Array[String] = [
  "amb_wind_meadow", "amb_cave_depths", "amb_shrine_hum",
]

///|
let sfx_ids : Array[String] = [
  "step_grass", "step_stone", "step_sand", "step_water", "mine_stone",
  "mine_wood", "mine_crystal", "place_block", "craft_anvil", "smelt_fire",
  "splash_water", "hurt_impact", "eat_food", "mob_slime", "mob_stalker",
  "shrine_chime", "ui_click", "chest_open",
]

///| Sorted alphabetically so missing-field defect messages are deterministic.
let required_fields : Array[String] = [
  "category", "filename", "id", "kind", "loop", "model_id", "prompt",
  "prompt_influence", "spatial", "target_lufs",
]

///| Lexicographical string comparator matching Python's `sorted(...)`.
fn lexical_compare(a : String, b : String) -> Int {
  let la = a.length()
  let lb = b.length()
  let lim = if la < lb { la } else { lb }
  for i = 0; i < lim; i = i + 1 {
    let ca = a[i].to_int()
    let cb = b[i].to_int()
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
fn arr_contains(xs : Array[String], target : String) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn format_str_list(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(", ")
    }
    sb.write_char('\'')
    sb.write_string(items[i])
    sb.write_char('\'')
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn to_ascii_lower(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    let code = ch.to_int()
    if code >= 65 && code <= 90 {
      sb.write_char((code + 32).unsafe_to_char())
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn is_word_char(code : Int) -> Bool {
  (code >= 97 && code <= 122) ||
  (code >= 65 && code <= 90) ||
  (code >= 48 && code <= 57) ||
  code == 95
}

///| Matches Python `re.search(r"(?i)\b(vocals?|singing|lyrics)\b", prompt)
/// and "no vocals" not in prompt.lower()`.
fn has_forbidden_vocals(prompt : String) -> Bool {
  let lower = to_ascii_lower(prompt)
  if lower.contains("no vocals") {
    return false
  }
  let cur = StringBuilder()
  let mut has_token = false
  for ch in lower {
    if is_word_char(ch.to_int()) {
      cur.write_char(ch)
      has_token = true
    } else if has_token {
      let tok = cur.to_string()
      if tok == "vocal" ||
        tok == "vocals" ||
        tok == "singing" ||
        tok == "lyrics" {
        return true
      }
      cur.reset()
      has_token = false
    }
  }
  if has_token {
    let tok = cur.to_string()
    if tok == "vocal" || tok == "vocals" || tok == "singing" || tok == "lyrics" {
      return true
    }
  }
  false
}

///|
fn json_as_number(v : Json?) -> Double? {
  match v {
    Some(Number(n, ..)) => if n == n { Some(n) } else { None }
    _ => None
  }
}

///|
fn json_as_bool(v : Json?) -> Bool? {
  match v {
    Some(True) => Some(true)
    Some(False) => Some(false)
    _ => None
  }
}

///|
fn json_as_string(v : Json?) -> String? {
  match v {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn string_char_count(s : String) -> Int {
  let mut n = 0
  for _ in s {
    n = n + 1
  }
  n
}

///|
fn check_sheet(sheet : Json) -> Array[String] {
  let errors : Array[String] = []
  let cues = match sheet {
    Object(root) =>
      match root.get("cues") {
        Some(Array(xs)) => xs
        _ => return ["sheet must be an object with a 'cues' array"]
      }
    _ => return ["sheet must be an object with a 'cues' array"]
  }

  let ids : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let mut has_dup = false
  let mut none_id_count = 0
  for c in cues {
    match c {
      Object(obj) =>
        match json_as_string(obj.get("id")) {
          Some(cid) => {
            if seen.contains(cid) {
              has_dup = true
            } else {
              seen.set(cid, true)
            }
            ids.push(cid)
          }
          None => {
            none_id_count = none_id_count + 1
            if none_id_count > 1 {
              has_dup = true
            }
          }
        }
      _ => {
        none_id_count = none_id_count + 1
        if none_id_count > 1 {
          has_dup = true
        }
      }
    }
  }
  if has_dup {
    errors.push("duplicate cue ids")
  }

  let expected : Array[String] = []
  for id in music_ids {
    expected.push(id)
  }
  for id in ambience_ids {
    expected.push(id)
  }
  for id in sfx_ids {
    expected.push(id)
  }

  let missing : Array[String] = []
  for id in expected {
    if !seen.contains(id) {
      missing.push(id)
    }
  }
  let extra : Array[String] = []
  for id in ids {
    if !arr_contains(expected, id) {
      extra.push(id)
    }
  }
  if missing.length() > 0 {
    errors.push("missing cues: " + format_str_list(missing))
  }
  if extra.length() > 0 {
    errors.push("unexpected cues: " + format_str_list(extra))
  }

  for c in cues {
    let obj = match c {
      Object(m) => m
      _ => {
        errors.push("?: cue entry must be an object")
        continue
      }
    }
    let cid = match json_as_string(obj.get("id")) {
      Some(s) => s
      None => "?"
    }
    let absent : Array[String] = []
    for req in required_fields {
      if !obj.contains(req) {
        absent.push(req)
      }
    }
    if absent.length() > 0 {
      errors.push(cid + ": missing fields " + format_str_list(absent))
      continue
    }

    let expected_fname = cid + ".mp3"
    match json_as_string(obj.get("filename")) {
      Some(fname) if fname == expected_fname => ()
      _ => errors.push(cid + ": filename must be " + expected_fname)
    }

    match json_as_string(obj.get("prompt")) {
      Some(p) if string_char_count(p) >= 40 => ()
      _ =>
        errors.push(
          cid + ": prompt must be a string of at least 40 characters",
        )
    }

    match json_as_number(obj.get("prompt_influence")) {
      Some(pi) if pi >= 0.0 && pi <= 1.0 => ()
      _ => errors.push(cid + ": prompt_influence outside [0, 1]")
    }

    match json_as_number(obj.get("target_lufs")) {
      Some(lufs) if lufs >= -30.0 && lufs <= -9.0 => ()
      _ => errors.push(cid + ": target_lufs outside [-30, -9]")
    }

    let spatial_b = json_as_bool(obj.get("spatial"))
    let loop_b = json_as_bool(obj.get("loop"))
    if spatial_b is None || loop_b is None {
      errors.push(cid + ": spatial and loop must be booleans")
    }

    let kind_s = json_as_string(obj.get("kind"))
    let model_s = json_as_string(obj.get("model_id"))

    if arr_contains(music_ids, cid) {
      if kind_s != Some("music") || model_s != Some("music_v2_5") {
        errors.push(
          cid + ": music cue needs kind music and model_id music_v2_5",
        )
      }
      let len_ok = match json_as_number(obj.get("music_length_ms")) {
        Some(v) => v == 30000.0
        None => false
      }
      let inst_ok = json_as_bool(obj.get("force_instrumental")) == Some(true)
      if !len_ok || !inst_ok {
        errors.push(
          cid +
          ": music cue needs music_length_ms 30000 and force_instrumental true",
        )
      }
      if loop_b != Some(true) {
        errors.push(cid + ": music bed must loop")
      }
    } else {
      if kind_s != Some("sfx") || model_s != Some("eleven_text_to_sound_v3") {
        errors.push(
          cid + ": needs kind sfx and model_id eleven_text_to_sound_v3",
        )
      }
      match json_as_number(obj.get("duration_seconds")) {
        Some(dur) if dur >= 0.5 && dur <= 22.0 => ()
        _ => errors.push(cid + ": duration_seconds must be in [0.5, 22.0]")
      }
      let is_amb = arr_contains(ambience_ids, cid)
      let loop_matches = match loop_b {
        Some(lv) => lv == is_amb
        None => false
      }
      if !loop_matches {
        errors.push(cid + ": only ambience beds loop among sfx cues")
      }
    }

    match json_as_string(obj.get("prompt")) {
      Some(p) =>
        if has_forbidden_vocals(p) {
          errors.push(cid + ": prompt asks for vocals")
        }
      None => ()
    }
  }
  errors
}

///|
fn check_manifest_json(manifest : Json, sheet : Json) -> Array[String] {
  let have : Map[String, Bool] = Map([])
  match manifest {
    Object(mroot) =>
      match mroot.get("cues") {
        Some(Object(mcues)) =>
          for k, _ in mcues {
            have.set(k, true)
          }
        _ => ()
      }
    _ => ()
  }

  let lacking : Array[String] = []
  let seen_lacking : Map[String, Bool] = Map([])
  match sheet {
    Object(sroot) =>
      match sroot.get("cues") {
        Some(Array(scues)) =>
          for c in scues {
            match c {
              Object(obj) =>
                match json_as_string(obj.get("id")) {
                  Some(cid) =>
                    if !have.contains(cid) && !seen_lacking.contains(cid) {
                      seen_lacking.set(cid, true)
                      lacking.push(cid)
                    }
                  None => ()
                }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
  lacking.sort_by(lexical_compare)
  if lacking.length() > 0 {
    ["manifest lacks cues: " + format_str_list(lacking)]
  } else {
    []
  }
}

///|
fn check_manifest_file(manifest_path : String, sheet : Json) -> Array[String] {
  if !host_is_file(manifest_path) {
    return [
      "manifest not found: " +
      manifest_path +
      " (run generate subcommand first)",
    ]
  }
  let raw = match host_read_string(manifest_path) {
    Some(s) => s
    None => return ["cannot read manifest: " + manifest_path]
  }
  let parsed = @json.parse(raw) catch {
    _ => return ["invalid JSON in manifest: " + manifest_path]
  }
  check_manifest_json(parsed, sheet)
}

///|
fn sheet_cue_count(sheet : Json) -> Int {
  match sheet {
    Object(root) =>
      match root.get("cues") {
        Some(Array(xs)) => xs.length()
        _ => 0
      }
    _ => 0
  }
}

///|
fn cmd_validate(args : Array[String]) -> Int {
  let mut sheet_path : String? = None
  let mut manifest_path : String? = None
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--manifest" {
      if i + 1 >= args.length() {
        println("error: --manifest requires a path")
        return 2
      }
      manifest_path = Some(args[i + 1])
      i = i + 2
    } else if a.has_prefix("--manifest=") {
      manifest_path = Some(a[11:].to_owned())
      i = i + 1
    } else if a.has_prefix("-") {
      println("error: unknown validate option '" + a + "'")
      return 2
    } else if sheet_path is None {
      sheet_path = Some(a)
      i = i + 1
    } else {
      println("error: unexpected positional argument '" + a + "'")
      return 2
    }
  }
  let spath = match sheet_path {
    Some(p) => p
    None => {
      println("usage: selunecraft-tools validate <sheet_path> [--manifest <manifest_path>]")
      return 2
    }
  }
  let raw = match host_read_string(spath) {
    Some(s) => s
    None => {
      println("DEFECT cannot read cue sheet: " + spath)
      println("0 cues, 1 defects")
      return 1
    }
  }
  let sheet = @json.parse(raw) catch {
    _ => {
      println("DEFECT invalid JSON in cue sheet: " + spath)
      println("0 cues, 1 defects")
      return 1
    }
  }
  let errors = check_sheet(sheet)
  if errors.length() == 0 {
    match manifest_path {
      Some(mp) =>
        for e in check_manifest_file(mp, sheet) {
          errors.push(e)
        }
      None => ()
    }
  }
  for e in errors {
    println("DEFECT " + e)
  }
  let n = sheet_cue_count(sheet)
  println("\{n} cues, \{errors.length()} defects")
  if errors.length() > 0 {
    1
  } else {
    0
  }
}
