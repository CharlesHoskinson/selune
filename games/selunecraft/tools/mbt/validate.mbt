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

///| Checks that album prose/prompts contain zero external Forgotten Realms / D&D lore.
fn has_forbidden_lore(text : String) -> Bool {
  let lower = to_ascii_lower(text)
  let forbidden_phrases : Array[String] = [
    "forgotten realms", "time of troubles", "spellplague",
  ]
  for phrase in forbidden_phrases {
    if lower.contains(phrase) {
      return true
    }
  }
  let forbidden_words : Array[String] = [
    "toril", "shar", "mystra", "chauntea", "faerun", "waterdeep", "lathander",
    "amaunator",
  ]
  let cur = StringBuilder()
  let mut has_token = false
  for ch in lower {
    if is_word_char(ch.to_int()) {
      cur.write_char(ch)
      has_token = true
    } else if has_token {
      let tok = cur.to_string()
      if arr_contains(forbidden_words, tok) {
        return true
      }
      cur.reset()
      has_token = false
    }
  }
  if has_token && arr_contains(forbidden_words, cur.to_string()) {
    return true
  }
  false
}

///| Validates the 10-track SeluneCraft v2 Composer Council OST album sheet.
fn check_album_sheet(sheet : Json) -> Array[String] {
  let errors : Array[String] = []
  let root = match sheet {
    Object(m) => m
    _ => return ["album sheet must be a JSON object"]
  }
  match root.get("album") {
    Some(Object(album_meta)) => {
      match album_meta.get("title") {
        Some(String(t)) if t.length() > 0 =>
          if has_forbidden_lore(t) {
            errors.push("album title contains forbidden lore")
          }
        _ => errors.push("album missing title")
      }
      match album_meta.get("premise") {
        Some(String(p)) if p.length() > 0 =>
          if has_forbidden_lore(p) {
            errors.push("album premise contains forbidden lore")
          }
        _ => ()
      }
    }
    _ => errors.push("album sheet missing 'album' metadata object")
  }
  let cues = match root.get("cues") {
    Some(Array(xs)) => xs
    _ => return ["album sheet must contain a 'cues' array"]
  }
  if cues.length() != 10 {
    errors.push("album must have exactly 10 tracks, got \{cues.length()}")
  }
  let seen_ids : Array[String] = []
  let prompt_traps : Array[String] = ["cathedral", "breathy"]
  for idx = 0; idx < cues.length(); idx = idx + 1 {
    let track_num = idx + 1
    let c = match cues[idx] {
      Object(m) => m
      _ => {
        errors.push("track \{track_num}: must be a JSON object")
        continue
      }
    }
    let cid = match json_as_string(c.get("id")) {
      Some(s) if s.length() > 0 => s
      _ => {
        errors.push("track \{track_num}: missing id")
        continue
      }
    }
    if arr_contains(seen_ids, cid) {
      errors.push("\{cid}: duplicate track id")
    } else {
      seen_ids.push(cid)
    }
    if json_as_string(c.get("filename")) != Some(cid + ".mp3") {
      errors.push("\{cid}: filename must be \{cid}.mp3")
    }
    if json_as_string(c.get("kind")) != Some("music") ||
      json_as_string(c.get("model_id")) != Some("music_v2_5") {
      errors.push("\{cid}: must use kind 'music' and model_id 'music_v2_5'")
    }
    let ms_ok = match json_as_number(c.get("music_length_ms")) {
      Some(ms) => ms >= 60000.0 && ms <= 600000.0
      None => false
    }
    if json_as_bool(c.get("force_instrumental")) != Some(true) || !ms_ok {
      errors.push(
        "\{cid}: requires force_instrumental=true and music_length_ms in [60000, 600000]",
      )
    }
    let expected_loop = track_num >= 2 && track_num <= 9
    if json_as_bool(c.get("loop")) != Some(expected_loop) {
      errors.push("\{cid}: expected loop=\{expected_loop} for track \{track_num}")
    }
    match json_as_number(c.get("target_lufs")) {
      Some(lufs) if lufs >= -19.5 && lufs <= -15.5 => ()
      _ => errors.push("\{cid}: target_lufs must be in [-19.5, -15.5]")
    }
    match json_as_string(c.get("chapter")) {
      Some(ch) if ch.length() >= 30 =>
        if has_forbidden_lore(ch) {
          errors.push("\{cid}: chapter contains forbidden lore")
        }
      _ => errors.push("\{cid}: missing or too-short chapter description")
    }
    match c.get("composition_plan") {
      Some(Object(plan_obj)) =>
        match plan_obj.get("chunks") {
          Some(Array(chunks)) if chunks.length() >= 1 && chunks.length() <= 30 => {
            let mut sum_ms = 0
            for ci = 0; ci < chunks.length(); ci = ci + 1 {
              match chunks[ci] {
                Object(cm) => {
                  match json_as_string(cm.get("text")) {
                    Some(txt) if txt.length() >= 3 =>
                      if has_forbidden_lore(txt) {
                        errors.push(
                          "\{cid}: chunk \{ci} text contains forbidden lore",
                        )
                      }
                    _ =>
                      errors.push("\{cid}: chunk \{ci} missing non-empty text")
                  }
                  match json_as_number(cm.get("duration_ms")) {
                    Some(d) if d >= 3000.0 && d <= 120000.0 =>
                      sum_ms = sum_ms + d.to_int()
                    _ =>
                      errors.push(
                        "\{cid}: chunk \{ci} duration_ms must be in [3000, 120000]",
                      )
                  }
                  match cm.get("positive_styles") {
                    Some(Array(ps)) if ps.length() >= 1 =>
                      for item in ps {
                        match item {
                          String(st) => {
                            if has_forbidden_lore(st) {
                              errors.push(
                                "\{cid}: chunk \{ci} positive_styles contains forbidden lore",
                              )
                            }
                            if has_forbidden_vocals(st) &&
                              !to_ascii_lower(st).contains("wordless") {
                              errors.push(
                                "\{cid}: chunk \{ci} positive_styles requests vocals",
                              )
                            }
                            let lst = to_ascii_lower(st)
                            if lst.contains("lyrics") ||
                              lst.contains("spoken") ||
                              lst.contains("rap ") {
                              errors.push(
                                "\{cid}: chunk \{ci} positive_styles requests lyrics/spoken text",
                              )
                            }
                          }
                          _ =>
                            errors.push(
                              "\{cid}: chunk \{ci} positive_styles entries must be strings",
                            )
                        }
                      }
                    _ =>
                      errors.push(
                        "\{cid}: chunk \{ci} requires non-empty positive_styles",
                      )
                  }
                  let mut blocks_lyrics = false
                  match cm.get("negative_styles") {
                    Some(Array(ns)) =>
                      for item in ns {
                        match item {
                          String(st) => {
                            let ls = to_ascii_lower(st)
                            if ls.contains("vocal") ||
                              ls.contains("singing") ||
                              ls.contains("lyrics") {
                              blocks_lyrics = true
                            }
                          }
                          _ => ()
                        }
                      }
                    _ => ()
                  }
                  if !blocks_lyrics {
                    errors.push(
                      "\{cid}: chunk \{ci} negative_styles must exclude lyrics/vocals",
                    )
                  }
                }
                _ => errors.push("\{cid}: chunk \{ci} must be an object")
              }
            }
            if sum_ms < 60000 || sum_ms > 600000 {
              errors.push(
                "\{cid}: composition_plan total duration \{sum_ms}ms outside [60000, 600000]",
              )
            }
          }
          _ =>
            errors.push(
              "\{cid}: composition_plan must have a chunks array of length 1..30",
            )
        }
      Some(_) => errors.push("\{cid}: composition_plan must be a JSON object")
      None =>
        match json_as_string(c.get("prompt")) {
          Some(prompt) if prompt.length() >= 80 => {
            let lower = to_ascii_lower(prompt)
            if has_forbidden_vocals(prompt) ||
              !lower.contains("no vocals") ||
              !lower.contains("no choir") {
              errors.push(
                "\{cid}: prompt must include strict no vocals/choir guardrails",
              )
            }
            if has_forbidden_lore(prompt) {
              errors.push("\{cid}: prompt contains forbidden lore")
            }
            for trap in prompt_traps {
              if lower.contains(trap) {
                errors.push("\{cid}: prompt contains disallowed trigger '\{trap}'")
              }
            }
          }
          _ => errors.push("\{cid}: prompt must be at least 80 characters")
        }
    }
  }
  errors
}

///|
fn cmd_validate_album(args : Array[String]) -> Int {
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
      println("error: unknown validate-album option '" + a + "'")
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
      println(
        "usage: selunecraft-tools validate-album <album_sheet_path> [--manifest <manifest_path>]",
      )
      return 2
    }
  }
  let raw = match host_read_string(spath) {
    Some(s) => s
    None => {
      println("DEFECT cannot read album sheet: " + spath)
      println("0 tracks, 1 defects")
      return 1
    }
  }
  let sheet = @json.parse(raw) catch {
    _ => {
      println("DEFECT invalid JSON in album sheet: " + spath)
      println("0 tracks, 1 defects")
      return 1
    }
  }
  let errors = check_album_sheet(sheet)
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
  println("\{n} tracks, \{errors.length()} defects")
  if errors.length() > 0 {
    1
  } else {
    0
  }
}
