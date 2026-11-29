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
    match master_with_ffmpeg_bytes(raw, cue_obj) {
      Ok(meta) => {
        assert_true(host_write_bytes(out_mp3, meta.staged_data, 0o644))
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
        abort("master_with_ffmpeg_bytes failed: " + e)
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

///|
test "build_music_request_payload serializes composition_plan with exact integer duration_ms and omits mutually exclusive fields" {
  let raw_cue =
    #|{
    #|  "id": "ost_01_awakening_in_the_dream",
    #|  "kind": "music",
    #|  "prompt": "ignored when composition_plan is set",
    #|  "music_length_ms": 200000,
    #|  "composition_plan": {
    #|    "chunks": [
    #|      {
    #|        "text": "[Intro]\n{solo piano}",
    #|        "duration_ms": 18000,
    #|        "positive_styles": ["cinematic", "96 BPM"],
    #|        "negative_styles": ["vocals", "singing"],
    #|        "context_adherence": "high"
    #|      },
    #|      {
    #|        "text": "[Climax]\n{full orchestra}",
    #|        "duration_ms": 182000,
    #|        "positive_styles": ["lush strings"],
    #|        "negative_styles": ["vocals"],
    #|        "context_adherence": "medium"
    #|      }
    #|    ]
    #|  }
    #|}
  let parsed = @json.parse(raw_cue)
  let cue_map = match parsed {
    Object(m) => m
    _ => abort("expected object")
  }
  match build_music_request_payload(cue_map, "music_v2_5") {
    Ok((payload, timeout_s, is_plan)) => {
      assert_true(is_plan)
      assert_eq(timeout_s, 480)
      let compact = to_compact_json(payload)
      assert_true(compact.contains("\"model_id\":\"music_v2_5\""))
      assert_true(compact.contains("\"composition_plan\":{"))
      assert_true(compact.contains("\"duration_ms\":18000"))
      assert_false(compact.contains("\"duration_ms\":18000.0"))
      assert_false(compact.contains("\"prompt\":"))
      assert_false(compact.contains("\"force_instrumental\":"))
      assert_false(compact.contains("\"music_length_ms\":"))
    }
    Err(e) => abort("unexpected error: " + e)
  }
}

///|
test "is_safe_audio_filename blocks path traversal and accepts clean mp3 basenames" {
  assert_true(is_safe_audio_filename("ost_01_awakening_in_the_dream.mp3"))
  assert_true(is_safe_audio_filename("ui_click.mp3"))
  assert_false(is_safe_audio_filename("../escape.mp3"))
  assert_false(is_safe_audio_filename("sub/dir.mp3"))
  assert_false(is_safe_audio_filename("/etc/passwd.mp3"))
  assert_false(is_safe_audio_filename(".hidden.mp3"))
  assert_false(is_safe_audio_filename("not_audio.wav"))
  assert_false(is_safe_audio_filename("a..b.mp3"))
}

///|
#borrow(target_buf, link_buf)
extern "c" fn test_ffi_symlink(
  target_buf : Bytes,
  target_len : Int,
  link_buf : Bytes,
  link_len : Int,
) -> Int = "sc2_symlink"

///|
fn test_host_symlink(target : String, link_path : String) -> Bool {
  let tb = @utf8.encode(target)
  let lb = @utf8.encode(link_path)
  test_ffi_symlink(tb, tb.length(), lb, lb.length()) == 0
}

///|
test "P0-7: stage_and_publish_audio_bank publishes atomically, preserves siblings, and rolls back on mismatch" {
  let root = host_mkdtemp("selune-bank-test-").unwrap()
  let bank_dir = path_join(root, "audio")
  let art_dir = path_join(bank_dir, "art")
  assert_true(host_mkdir_p(art_dir))
  assert_true(host_write_string(path_join(art_dir, "01.jpg"), "ART_BYTES", 0o644))
  assert_true(host_write_string(path_join(bank_dir, "album.json"), "{\"ok\":true}", 0o644))

  let d1 = Bytes::makei(2048, fn(i) { ((i * 7 + 13) & 0xFF).to_byte() })
  let d2 = Bytes::makei(2048, fn(i) { ((i * 11 + 5) & 0xFF).to_byte() })
  let s1 = sha256_bytes(d1)
  let s2 = sha256_bytes(d2)
  let r1 : CueResult = {
    id: "cue_one",
    fname: "cue_one.mp3",
    bytes: d1.length(),
    sha256: s1,
    entry: JObj([
      ("id", JStr("cue_one")),
      ("filename", JStr("cue_one.mp3")),
      ("bytes", JInt(d1.length())),
      ("sha256", JStr(s1)),
    ]),
    pending_write: Some(d1),
  }
  let r2 : CueResult = {
    id: "cue_two",
    fname: "cue_two.mp3",
    bytes: d2.length(),
    sha256: s2,
    entry: JObj([
      ("id", JStr("cue_two")),
      ("filename", JStr("cue_two.mp3")),
      ("bytes", JInt(d2.length())),
      ("sha256", JStr(s2)),
    ]),
    pending_write: Some(d2),
  }

  // Publish complete v1 bank atomically
  match stage_and_publish_audio_bank(bank_dir, [r1, r2]) {
    Ok((tot, mpath)) => {
      assert_eq(tot, 4096)
      assert_eq(mpath, path_join(bank_dir, "manifest.json"))
    }
    Err(e) => {
      host_rm_rf(root)
      abort("initial atomic publish failed: " + e)
    }
  }
  assert_eq(sha256_bytes(host_read_bytes(path_join(bank_dir, "cue_one.mp3")).unwrap()), s1)
  assert_eq(sha256_bytes(host_read_bytes(path_join(bank_dir, "cue_two.mp3")).unwrap()), s2)
  assert_eq(host_read_string(path_join(art_dir, "01.jpg")).unwrap(), "ART_BYTES")
  assert_eq(host_read_string(path_join(bank_dir, "album.json")).unwrap(), "{\"ok\":true}")
  let manifest_v1 = host_read_string(path_join(bank_dir, "manifest.json")).unwrap()
  assert_true(manifest_v1.contains(s1) && manifest_v1.contains(s2))

  // Now attempt a broken v2 publish where cue_two has a corrupted declared sha256:
  // MUST fail before swap AND leave BOTH cue_one.mp3 and manifest.json at untouched v1!
  let d1_v2 = Bytes::makei(2048, fn(i) { ((i * 3 + 99) & 0xFF).to_byte() })
  let s1_v2 = sha256_bytes(d1_v2)
  let r1_v2 : CueResult = {
    id: "cue_one",
    fname: "cue_one.mp3",
    bytes: d1_v2.length(),
    sha256: s1_v2,
    entry: JObj([
      ("id", JStr("cue_one")),
      ("filename", JStr("cue_one.mp3")),
      ("bytes", JInt(d1_v2.length())),
      ("sha256", JStr(s1_v2)),
    ]),
    pending_write: Some(d1_v2),
  }
  let r2_bad : CueResult = {
    id: "cue_two",
    fname: "cue_two.mp3",
    bytes: d2.length(),
    sha256: "0000000000000000000000000000000000000000000000000000000000000000",
    entry: JObj([
      ("id", JStr("cue_two")),
      ("filename", JStr("cue_two.mp3")),
      ("bytes", JInt(d2.length())),
      ("sha256", JStr("0000000000000000000000000000000000000000000000000000000000000000")),
    ]),
    pending_write: Some(d2),
  }
  match stage_and_publish_audio_bank(bank_dir, [r1_v2, r2_bad]) {
    Ok(_) => {
      host_rm_rf(root)
      abort("expected integrity-mismatched staged publish to fail")
    }
    Err(_) => ()
  }
  // Original v1 cue_one and v1 manifest MUST be 100% intact (zero mixed bank)!
  assert_eq(sha256_bytes(host_read_bytes(path_join(bank_dir, "cue_one.mp3")).unwrap()), s1)
  assert_eq(host_read_string(path_join(bank_dir, "manifest.json")).unwrap(), manifest_v1)

  host_rm_rf(root)
}

///|
test "P0-6: cached reads and staged publication strictly reject symlinked files and symlinked parent directories" {
  let root = host_mkdtemp("selune-symlink-test-").unwrap()
  let real_out = path_join(root, "real_audio")
  let secret_dir = path_join(root, "outside")
  assert_true(host_mkdir_p(real_out))
  assert_true(host_mkdir_p(secret_dir))
  let secret_file = path_join(secret_dir, "secret.mp3")
  let secret_data = Bytes::makei(2048, fn(_) { b'\x41' })
  assert_true(host_write_bytes(secret_file, secret_data, 0o600))

  // 1. Symlinked cached MP3 inside real_out MUST be rejected by both stat_at_nofollow, read_cached_audio_at_nofollow, and host_read_bytes
  let link_mp3 = path_join(real_out, "cached_link.mp3")
  assert_true(test_host_symlink(secret_file, link_mp3))
  assert_false(host_is_file(link_mp3))
  assert_true(host_read_bytes(link_mp3) is None)
  assert_false(host_write_bytes(link_mp3, secret_data, 0o644))
  let dfd = host_open_dir_nofollow(real_out).unwrap()
  assert_eq(host_stat_at_nofollow(dfd, "cached_link.mp3"), -2L)
  match read_cached_audio_at_nofollow(dfd, "cached_link.mp3", link_mp3) {
    Err(msg) => assert_true(msg.contains("symlink"))
    Ok(_) => {
      host_close_fd(dfd)
      host_rm_rf(root)
      abort("expected symlinked cached MP3 read to be rejected")
    }
  }
  host_close_fd(dfd)

  // 2. Symlinked output directory MUST be rejected by open_dir_nofollow, host_write_bytes, and stage_and_publish_audio_bank
  let link_dir = path_join(root, "linked_audio")
  assert_true(test_host_symlink(secret_dir, link_dir))
  assert_true(host_open_dir_nofollow(link_dir) is None)
  assert_false(host_write_bytes(path_join(link_dir, "pwn.mp3"), secret_data, 0o644))
  let s = sha256_bytes(secret_data)
  let r : CueResult = {
    id: "pwn",
    fname: "pwn.mp3",
    bytes: secret_data.length(),
    sha256: s,
    entry: JObj([("id", JStr("pwn")), ("filename", JStr("pwn.mp3")), ("bytes", JInt(secret_data.length())), ("sha256", JStr(s))]),
    pending_write: Some(secret_data),
  }
  match stage_and_publish_audio_bank(link_dir, [r]) {
    Err(_) => ()
    Ok(_) => {
      host_rm_rf(root)
      abort("expected publication through symlinked directory to be rejected")
    }
  }
  assert_false(host_is_file(path_join(secret_dir, "pwn.mp3")))

  host_rm_rf(root)
}

///|
#borrow(path_buf)
extern "c" fn test_ffi_mkdir_p(path_buf : Bytes, path_len : Int) -> Int = "sc2_mkdir_p"

///|
fn host_mkdir_p(path : String) -> Bool {
  let pb = @utf8.encode(path)
  test_ffi_mkdir_p(pb, pb.length()) == 0
}

///|
test "Audit3 P1 #4: dirfd mkdir_p rejects symlinked ancestor before creating dirs, and post-swap cleanup uses dirfd" {
  let root = host_mkdtemp("selune-audit3-p1-4-").unwrap()
  let outside = path_join(root, "outside")
  assert_true(host_mkdir_p(outside))
  let outside_secret = path_join(outside, "keep_me.txt")
  let secret_bytes = Bytes::makei(64, fn(_) { b'\x5a' })
  assert_true(host_write_bytes(outside_secret, secret_bytes, 0o600))

  // 1a. Live symlinked ancestor MUST fail BEFORE creating any child directories outside root
  let link_anc = path_join(root, "link_ancestor")
  assert_true(test_host_symlink(outside, link_anc))
  let escape_path = path_join(path_join(link_anc, "created_outside"), "audio")
  assert_false(host_mkdir_p(escape_path))
  assert_true(host_mkdir_p_open_nofollow(escape_path) is None)
  assert_true(host_open_dir_nofollow(path_join(outside, "created_outside")) is None)

  // 1b. Dangling symlinked ancestor MUST also fail without creating target outside root
  let dangling_target = path_join(outside, "dangling_target")
  let dangling_link = path_join(root, "dangling_ancestor")
  assert_true(test_host_symlink(dangling_target, dangling_link))
  assert_false(host_mkdir_p(path_join(dangling_link, "sub")))
  assert_true(host_mkdir_p_open_nofollow(path_join(dangling_link, "sub")) is None)
  assert_true(host_open_dir_nofollow(dangling_target) is None)

  // 1c. Legitimate nested path creates and returns an open verified dirfd
  let nested_ok = path_join(path_join(root, "real_tree"), "nested_audio")
  match host_mkdir_p_open_nofollow(nested_ok) {
    Some(fd) => {
      assert_true(host_write_at_nofollow(fd, "ok.txt", secret_bytes, 0o644))
      assert_eq(host_stat_at_nofollow(fd, "ok.txt"), 64L)
      host_close_fd(fd)
    }
    None => {
      host_rm_rf(root)
      abort("expected legitimate nested path to succeed in host_mkdir_p_open_nofollow")
    }
  }

  // 1d. host_rm_rf MUST refuse deletion through a symlinked ancestor
  let victim_dir = path_join(outside, "victim")
  assert_true(host_mkdir_p(victim_dir))
  let victim_file = path_join(victim_dir, "intact.txt")
  assert_true(host_write_bytes(victim_file, secret_bytes, 0o600))
  host_rm_rf(path_join(link_anc, "victim"))
  assert_true(host_is_file(victim_file))

  // 2. Post-swap staging cleanup removes old bank & staging entry via dirfd without following symlinks
  let bank_dir = path_join(root, "bank")
  let old_sub = path_join(bank_dir, "old_sub")
  assert_true(host_mkdir_p(old_sub))
  let old_file = path_join(old_sub, "stale.mp3")
  assert_true(host_write_bytes(old_file, secret_bytes, 0o644))
  // Plant a symlink inside old bank pointing to outside_secret; dirfd cleanup must unlink the link itself and NOT touch outside_secret
  let old_link = path_join(old_sub, "ext_link.txt")
  assert_true(test_host_symlink(outside_secret, old_link))

  let stage_dir = host_mkstage_sibling(bank_dir).unwrap()
  let stage_fd = host_open_dir_nofollow(stage_dir).unwrap()
  let new_bytes = Bytes::makei(128, fn(_) { b'\x42' })
  assert_true(host_write_at_nofollow(stage_fd, "fresh.mp3", new_bytes, 0o644))
  host_close_fd(stage_fd)

  assert_true(host_atomic_swap_dir(stage_dir, bank_dir))
  // New bank is live, old bank & staging dir are completely removed
  assert_true(host_is_file(path_join(bank_dir, "fresh.mp3")))
  assert_false(host_is_file(path_join(bank_dir, "old_sub/stale.mp3")))
  assert_true(host_open_dir_nofollow(stage_dir) is None)
  // External symlink target MUST remain untouched
  assert_true(host_is_file(outside_secret))
  assert_eq(host_read_bytes(outside_secret).unwrap(), secret_bytes)

  host_rm_rf(root)
}
