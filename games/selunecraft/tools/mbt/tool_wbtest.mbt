///| Whitebox unit tests for SeluneCraft v2 native audio tools CLI.

///|
fn sha256_str(s : String) -> String {
  sha256_bytes(@utf8.encode(s))
}

///|
fn make_valid_cue(
  cid : String,
  is_music : Bool,
  is_ambience : Bool,
) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("id", Json::string(cid))
  obj.set("filename", Json::string(cid + ".mp3"))
  obj.set(
    "prompt",
    Json::string(
      "Clean instrumental fantasy voxel game cue for " +
      cid +
      " with rich acoustic texture, no vocals.",
    ),
  )
  obj.set("prompt_influence", Json::number(0.5))
  obj.set("spatial", Json::boolean(false))
  if is_music {
    obj.set("kind", Json::string("music"))
    obj.set("model_id", Json::string("music_v2_5"))
    obj.set("music_length_ms", Json::number(30000.0))
    obj.set("force_instrumental", Json::boolean(true))
    obj.set("loop", Json::boolean(true))
    obj.set("category", Json::string("music"))
    obj.set("target_lufs", Json::number(-22.0))
  } else {
    obj.set("kind", Json::string("sfx"))
    obj.set("model_id", Json::string("eleven_text_to_sound_v3"))
    obj.set("duration_seconds", Json::number(if is_ambience { 20.0 } else { 0.6 }))
    obj.set("loop", Json::boolean(is_ambience))
    obj.set("category", Json::string(if is_ambience { "ambience" } else { "sfx" }))
    obj.set("target_lufs", Json::number(if is_ambience { -24.0 } else { -16.0 }))
  }
  Json::object(obj)
}

///|
fn make_valid_sheet() -> Json {
  let cues : Array[Json] = []
  for id in music_ids {
    cues.push(make_valid_cue(id, true, false))
  }
  for id in ambience_ids {
    cues.push(make_valid_cue(id, false, true))
  }
  for id in sfx_ids {
    cues.push(make_valid_cue(id, false, false))
  }
  let root : Map[String, Json] = Map([])
  root.set("cues", Json::array(cues))
  Json::object(root)
}

///|
fn errors_contain(errs : Array[String], needle : String) -> Bool {
  for e in errs {
    if e.contains(needle) {
      return true
    }
  }
  false
}

///|
test "sha256 NIST FIPS 180-4 vectors" {
  assert_eq(
    sha256_str(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_str("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_str("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  assert_eq(
    sha256_str(
      "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu",
    ),
    "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1",
  )
}

///|
test "has_forbidden_vocals boundary and no-vocals exemption" {
  assert_true(has_forbidden_vocals("Bright melody with vocals and harp"))
  assert_true(has_forbidden_vocals("Ethereal SINGING in the distance"))
  assert_true(has_forbidden_vocals("Soft flute and poetic lyrics"))
  assert_true(has_forbidden_vocals("Non-vocal tone still matches word vocal"))
  assert_false(
    has_forbidden_vocals(
      "Warm acoustic harp melody, distant choir pad, no vocals, clean loop",
    ),
  )
  assert_false(
    has_forbidden_vocals("Short crisp wooden tick with provocalic resonance"),
  )
  assert_false(has_forbidden_vocals("Pickaxe striking solid rock once, dry"))
}

///|
test "check_sheet accepts valid 23-cue sheet" {
  let sheet = make_valid_sheet()
  let errs = check_sheet(sheet)
  assert_eq(errs.length(), 0)
  assert_eq(sheet_cue_count(sheet), 23)
}

///|
test "check_sheet rejects non-object or missing cues array" {
  let e1 = check_sheet(Json::array([]))
  assert_eq(e1.length(), 1)
  assert_true(e1[0].contains("sheet must be an object"))
  let e2 = check_sheet(Json::object(Map([])))
  assert_eq(e2.length(), 1)
  assert_true(e2[0].contains("sheet must be an object"))
}

///|
test "check_sheet detects duplicates, missing, and unexpected cues" {
  let cues : Array[Json] = []
  cues.push(make_valid_cue("music_day_meadow", true, false))
  cues.push(make_valid_cue("music_day_meadow", true, false))
  cues.push(make_valid_cue("extra_mystery_cue", false, false))
  let root : Map[String, Json] = Map([])
  root.set("cues", Json::array(cues))
  let errs = check_sheet(Json::object(root))
  assert_true(errors_contain(errs, "duplicate cue ids"))
  assert_true(errors_contain(errs, "missing cues:"))
  assert_true(errors_contain(errs, "unexpected cues: ['extra_mystery_cue']"))
}

///|
test "check_sheet validates per-cue fields, music rules, sfx rules, and vocals" {
  let sheet = make_valid_sheet()
  let cues = match sheet {
    Object(root) =>
      match root.get("cues") {
        Some(Array(xs)) => xs
        _ => []
      }
    _ => []
  }
  // Corrupt music_day_meadow (index 0)
  match cues[0] {
    Object(m) => {
      m.set("filename", Json::string("wrong.wav"))
      m.set("prompt", Json::string("too short with singing"))
      m.set("prompt_influence", Json::number(1.5))
      m.set("target_lufs", Json::number(-5.0))
      m.set("music_length_ms", Json::number(15000.0))
      m.set("force_instrumental", Json::boolean(false))
      m.set("loop", Json::boolean(false))
    }
    _ => ()
  }
  // Corrupt amb_wind_meadow (index 2) — ambience with loop=false & bad duration
  match cues[2] {
    Object(m) => {
      m.set("loop", Json::boolean(false))
      m.set("duration_seconds", Json::number(25.0))
    }
    _ => ()
  }
  // Corrupt step_grass (index 5) — sfx with loop=true & wrong model_id
  match cues[5] {
    Object(m) => {
      m.set("loop", Json::boolean(true))
      m.set("model_id", Json::string("eleven_text_to_sound_v2"))
    }
    _ => ()
  }
  // Corrupt ui_click (index 21) — missing required field
  match cues[21] {
    Object(m) => m.remove("category")
    _ => ()
  }

  let errs = check_sheet(sheet)
  assert_true(errors_contain(errs, "music_day_meadow: filename must be music_day_meadow.mp3"))
  assert_true(errors_contain(errs, "music_day_meadow: prompt must be a string of at least 40 characters"))
  assert_true(errors_contain(errs, "music_day_meadow: prompt_influence outside [0, 1]"))
  assert_true(errors_contain(errs, "music_day_meadow: target_lufs outside [-30, -9]"))
  assert_true(errors_contain(errs, "music_day_meadow: music cue needs music_length_ms 30000 and force_instrumental true"))
  assert_true(errors_contain(errs, "music_day_meadow: music bed must loop"))
  assert_true(errors_contain(errs, "music_day_meadow: prompt asks for vocals"))
  assert_true(errors_contain(errs, "amb_wind_meadow: duration_seconds must be in [0.5, 22.0]"))
  assert_true(errors_contain(errs, "amb_wind_meadow: only ambience beds loop among sfx cues"))
  assert_true(errors_contain(errs, "step_grass: needs kind sfx and model_id eleven_text_to_sound_v3"))
  assert_true(errors_contain(errs, "step_grass: only ambience beds loop among sfx cues"))
  assert_true(errors_contain(errs, "ui_click: missing fields ['category']"))
}

///|
test "check_manifest_json detects complete and incomplete manifests" {
  let sheet = make_valid_sheet()
  let mcues : Map[String, Json] = Map([])
  for id in music_ids {
    mcues.set(id, Json::object(Map([])))
  }
  for id in ambience_ids {
    mcues.set(id, Json::object(Map([])))
  }
  for id in sfx_ids {
    mcues.set(id, Json::object(Map([])))
  }
  let full_manifest : Map[String, Json] = Map([])
  full_manifest.set("cues", Json::object(mcues))
  assert_eq(check_manifest_json(Json::object(full_manifest), sheet).length(), 0)

  mcues.remove("ui_click")
  mcues.remove("chest_open")
  let partial_errs = check_manifest_json(Json::object(full_manifest), sheet)
  assert_eq(partial_errs.length(), 1)
  assert_eq(partial_errs[0], "manifest lacks cues: ['chest_open', 'ui_click']")
}

///|
test "json serialization, url_encode, curl header config, and ffmpeg filters" {
  let j = JObj([
    ("ui_click", JFloat(-22.0)),
    ("chest_open", JInt(23)),
    ("m", JStr("hi \"quoted\"\nline")),
    ("b", JBool(true)),
  ])
  let pretty = to_pretty_sorted_json(j)
  assert_eq(
    pretty,
    "{\n  \"b\": true,\n  \"chest_open\": 23,\n  \"m\": \"hi \\\"quoted\\\"\\nline\",\n  \"ui_click\": -22.0\n}\n",
  )
  assert_eq(url_encode("mp3_44100_128"), "mp3_44100_128")
  assert_eq(url_encode("a b+c"), "a%20b%2Bc")
  assert_eq(
    format_curl_header_config("test-dummy-value"),
    "header = \"xi-api-key: test-dummy-value\"\n",
  )
  assert_eq(
    build_ffmpeg_filter_chain("sfx", false, -16.0),
    "silenceremove=start_periods=1:start_duration=0:start_threshold=-45dB,afade=t=in:st=0:d=0.004,loudnorm=I=-16.0:TP=-1.5:LRA=9",
  )
  assert_eq(
    build_ffmpeg_filter_chain("sfx", true, -24.0),
    "afade=t=in:st=0:d=0.08,loudnorm=I=-24.0:TP=-1.5:LRA=9",
  )
  assert_eq(
    build_ffmpeg_filter_chain("music", true, -22.0),
    "afade=t=in:st=0:d=0.08,loudnorm=I=-22.0:TP=-1.5:LRA=9",
  )
}

///|
test "load_api_key_from env precedence, runtime file fallback, and missing error" {
  let td = match host_mkdtemp("sc2-key-test-") {
    Some(d) => d
    None => abort("mkdtemp failed")
  }
  let kf = path_join(td, "selunecraft-el-key")
  assert_true(load_api_key_from(None, kf) is Err(_))
  assert_eq(load_api_key_from(Some("  env-tok  \n"), kf), Ok("env-tok"))
  assert_true(host_write_string(kf, "  file-tok\n", 0o600))
  assert_eq(load_api_key_from(None, kf), Ok("file-tok"))
  assert_eq(load_api_key_from(Some("   "), kf), Ok("file-tok"))
  assert_eq(load_api_key_from(Some("env-wins"), kf), Ok("env-wins"))
  host_rm_rf(td)
}

///|
test "process_one_cue reuses cached mp3 > 1024B with exact sha256" {
  let td = match host_mkdtemp("sc2-cache-test-") {
    Some(d) => d
    None => abort("mkdtemp failed")
  }
  let payload = Bytes::makei(2048, fn(i) { (i & 0xFF).to_byte() })
  let expected_sha = sha256_bytes(payload)
  let dest = path_join(td, "ui_click.mp3")
  assert_true(host_write_bytes(dest, payload, 0o644))
  let cue_obj : Map[String, Json] = Map([])
  cue_obj.set("id", Json::string("ui_click"))
  cue_obj.set("filename", Json::string("ui_click.mp3"))
  cue_obj.set("kind", Json::string("sfx"))
  cue_obj.set("category", Json::string("ui"))
  cue_obj.set("loop", Json::boolean(false))
  cue_obj.set("spatial", Json::boolean(false))
  match process_one_cue(cue_obj, td, "unused-when-cached", false) {
    Ok(res) => {
      assert_eq(res.id, "ui_click")
      assert_eq(res.bytes, 2048)
      let rendered = to_compact_json(res.entry)
      assert_true(rendered.contains("\"status\":\"cached\""))
      assert_true(rendered.contains("\"sha256\":\"" + expected_sha + "\""))
    }
    Err(e) => abort("expected cache hit, got error: " + e)
  }
  host_rm_rf(td)
}

///|
test "live repo cue sheet, manifest, and mp3 sha256 match" {
  let sheet_path = "../../audio-cue-sheet.json"
  let manifest_path = "../../web/audio/manifest.json"
  let ui_mp3_path = "../../web/audio/ui_click.mp3"
  if host_is_file(sheet_path) && host_is_file(manifest_path) {
    let sheet_raw = host_read_string(sheet_path).unwrap()
    let sheet = @json.parse(sheet_raw)
    assert_eq(sheet_cue_count(sheet), 23)
    assert_eq(check_sheet(sheet).length(), 0)
    assert_eq(check_manifest_file(manifest_path, sheet).length(), 0)
    if host_is_file(ui_mp3_path) {
      let mp3_bytes = host_read_bytes(ui_mp3_path).unwrap()
      assert_eq(
        sha256_bytes(mp3_bytes),
        "21cee91a59184cae03dd50c94cbcb49fe4ee71c8cda1a3473c842360dea38010",
      )
    }
  }
}

///|
test "master_with_ffmpeg runs loudnorm, silenceremove, afade, ffprobe, and sha256" {
  let sample_path = "../../web/audio/ui_click.mp3"
  if host_is_file(sample_path) && !(host_which("ffmpeg") is None) {
    let raw = host_read_bytes(sample_path).unwrap()
    let td = match host_mkdtemp("sc2-ff-test-") {
      Some(d) => d
      None => abort("mkdtemp failed")
    }
    let out_mp3 = path_join(td, "mastered.mp3")
    let cue_obj : Map[String, Json] = Map([])
    cue_obj.set("id", Json::string("ui_click"))
    cue_obj.set("kind", Json::string("sfx"))
    cue_obj.set("loop", Json::boolean(false))
    cue_obj.set("target_lufs", Json::number(-18.0))
    match master_with_ffmpeg(raw, out_mp3, cue_obj) {
      Ok(meta) => {
        assert_true(meta.mastered)
        assert_true(meta.bytes > 1024)
        assert_eq(meta.sha256.length(), 64)
        assert_eq(meta.target_lufs, Some(-18.0))
        match meta.duration_s {
          Some(d) => assert_true(d > 0.1 && d < 5.0)
          None => abort("expected ffprobe duration_s")
        }
      }
      Err(e) => {
        host_rm_rf(td)
        abort("master_with_ffmpeg failed: " + e)
      }
    }
    host_rm_rf(td)
  }
}

///|
test "check_album_sheet validates live 10-track OST and rejects lore/vocal leaks" {
  assert_true(has_forbidden_lore("Echoes of Toril and Shar"))
  assert_true(has_forbidden_lore("History of Forgotten Realms"))
  assert_false(has_forbidden_lore("A living dream of Selune's imagination in silver mist"))
  let album_path = "../../ost-album-sheet.json"
  if host_is_file(album_path) {
    let raw = host_read_string(album_path).unwrap()
    let doc = @json.parse(raw)
    assert_eq(sheet_cue_count(doc), 10)
    let errs = check_album_sheet(doc)
    assert_eq(errs.length(), 0)
  }
}
