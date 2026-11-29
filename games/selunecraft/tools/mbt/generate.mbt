///| SeluneCraft v2 ElevenLabs + ffmpeg studio audio pipeline (MoonBit 1.0 RC1).
/// Security: reads API key ONLY at runtime from ELEVENLABS_API_KEY env var or
/// $XDG_RUNTIME_DIR/selunecraft-el-key (0600 tmpfs). Never logs, prints, embeds,
/// or passes the key on a subprocess command line (uses 0600 curl config file).

///| Minimal JSON emitter supporting exact integer/float distinction and sorted-key
/// pretty printing matching Python `json.dumps(..., indent=2, sort_keys=True)`.
enum JsonOut {
  JBool(Bool)
  JInt(Int)
  JFloat(Double)
  JStr(String)
  JObj(Array[(String, JsonOut)])
}

///|
fn write_json_escaped_str(sb : StringBuilder, s : String) -> Unit {
  sb.write_char('"')
  for ch in s {
    let code = ch.to_int()
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else if code < 0x20 {
      sb.write_string("\\u00")
      sb.write_char(hex_nibble((code >> 4).reinterpret_as_uint()))
      sb.write_char(hex_nibble(code.reinterpret_as_uint()))
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
}

///| Format a Double cleanly for JSON (ensuring integer-valued floats like -22.0
/// keep `.0`, matching Python's float JSON serialization).
fn format_json_float(d : Double) -> String {
  let s = d.to_string()
  if s.contains(".") || s.contains("e") || s.contains("E") {
    s
  } else {
    s + ".0"
  }
}

///|
fn write_json_compact(sb : StringBuilder, v : JsonOut) -> Unit {
  match v {
    JBool(b) => sb.write_string(if b { "true" } else { "false" })
    JInt(n) => sb.write_string(n.to_string())
    JFloat(d) => sb.write_string(format_json_float(d))
    JStr(s) => write_json_escaped_str(sb, s)
    JObj(entries) => {
      sb.write_char('{')
      for i = 0; i < entries.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_json_escaped_str(sb, entries[i].0)
        sb.write_char(':')
        write_json_compact(sb, entries[i].1)
      }
      sb.write_char('}')
    }
  }
}

///|
fn to_compact_json(v : JsonOut) -> String {
  let sb = StringBuilder()
  write_json_compact(sb, v)
  sb.to_string()
}

///|
fn write_indent(sb : StringBuilder, spaces : Int) -> Unit {
  for _i = 0; _i < spaces; _i = _i + 1 {
    sb.write_char(' ')
  }
}

///|
fn write_json_pretty_sorted(sb : StringBuilder, v : JsonOut, depth : Int) -> Unit {
  match v {
    JBool(b) => sb.write_string(if b { "true" } else { "false" })
    JInt(n) => sb.write_string(n.to_string())
    JFloat(d) => sb.write_string(format_json_float(d))
    JStr(s) => write_json_escaped_str(sb, s)
    JObj(entries) => {
      if entries.length() == 0 {
        sb.write_string("{}")
        return
      }
      let sorted : Array[(String, JsonOut)] = []
      for pair in entries {
        sorted.push(pair)
      }
      sorted.sort_by(fn(a, b) { lexical_compare(a.0, b.0) })
      sb.write_string("{\n")
      let child_indent = (depth + 1) * 2
      for i = 0; i < sorted.length(); i = i + 1 {
        write_indent(sb, child_indent)
        write_json_escaped_str(sb, sorted[i].0)
        sb.write_string(": ")
        write_json_pretty_sorted(sb, sorted[i].1, depth + 1)
        if i + 1 < sorted.length() {
          sb.write_char(',')
        }
        sb.write_char('\n')
      }
      write_indent(sb, depth * 2)
      sb.write_char('}')
    }
  }
}

///|
fn to_pretty_sorted_json(v : JsonOut) -> String {
  let sb = StringBuilder()
  write_json_pretty_sorted(sb, v, 0)
  sb.write_char('\n')
  sb.to_string()
}

///|
fn trim_whitespace(s : String) -> String {
  let len = s.length()
  let mut start = 0
  while start < len {
    let c = s[start].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      start = start + 1
    } else {
      break
    }
  }
  let mut end = len
  while end > start {
    let c = s[end - 1].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      end = end - 1
    } else {
      break
    }
  }
  if start == 0 && end == len {
    s
  } else {
    s[start:end].to_owned()
  }
}

///|
fn url_encode(s : String) -> String {
  let bytes = @utf8.encode(s)
  let sb = StringBuilder()
  for i = 0; i < bytes.length(); i = i + 1 {
    let b = bytes[i].to_int()
    let unreserved = (b >= 65 && b <= 90) ||
      (b >= 97 && b <= 122) ||
      (b >= 48 && b <= 57) ||
      b == 45 ||
      b == 95 ||
      b == 46 ||
      b == 126
    if unreserved {
      sb.write_char(b.unsafe_to_char())
    } else {
      sb.write_char('%')
      let hi = (b >> 4) & 0xF
      let lo = b & 0xF
      sb.write_char(if hi < 10 { (48 + hi).unsafe_to_char() } else { (65 + hi - 10).unsafe_to_char() })
      sb.write_char(if lo < 10 { (48 + lo).unsafe_to_char() } else { (65 + lo - 10).unsafe_to_char() })
    }
  }
  sb.to_string()
}

///|
fn format_curl_header_config(api_key : String) -> String {
  let sb = StringBuilder()
  sb.write_string("header = \"xi-api-key: ")
  for ch in api_key {
    if ch == '\r' || ch == '\n' {
      continue
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '"' {
      sb.write_string("\\\"")
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_string("\"\n")
  sb.to_string()
}

///|
fn runtime_key_path() -> String {
  let base = match host_getenv("XDG_RUNTIME_DIR") {
    Some(dir) if dir.length() > 0 => dir
    _ => "/run/user/" + host_getuid().to_string()
  }
  path_join(base, "selunecraft-el-key")
}

///|
fn load_api_key_from(env_val : String?, key_file_path : String) -> Result[String, String] {
  match env_val {
    Some(raw) => {
      let trimmed = trim_whitespace(raw)
      if trimmed.length() > 0 {
        return Ok(trimmed)
      }
    }
    None => ()
  }
  if host_is_file(key_file_path) {
    match host_read_string(key_file_path) {
      Some(raw) => {
        let trimmed = trim_whitespace(raw)
        if trimmed.length() > 0 {
          return Ok(trimmed)
        }
      }
      None => ()
    }
  }
  Err("No ElevenLabs API key found in ELEVENLABS_API_KEY or runtime tmpfs.")
}

///|
fn load_api_key() -> Result[String, String] {
  load_api_key_from(host_getenv("ELEVENLABS_API_KEY"), runtime_key_path())
}

///|
fn round_to_decimals(v : Double, scale : Double) -> Double {
  let scaled = v * scale
  let rounded = if scaled >= 0.0 {
    (scaled + 0.5).floor()
  } else {
    (scaled - 0.5).ceil()
  }
  rounded / scale
}

///|
fn format_fixed(v : Double, decimals : Int) -> String {
  let neg = v < 0.0
  let av = if neg { -v } else { v }
  let mut scale = 1.0
  let mut iscale = 1
  for _i = 0; _i < decimals; _i = _i + 1 {
    scale = scale * 10.0
    iscale = iscale * 10
  }
  let total = (av * scale + 0.5).floor().to_int()
  let whole = total / iscale
  let frac = total % iscale
  let frac_str = frac.to_string()
  let sb = StringBuilder()
  if neg {
    sb.write_char('-')
  }
  sb.write_string(whole.to_string())
  sb.write_char('.')
  for _p = frac_str.length(); _p < decimals; _p = _p + 1 {
    sb.write_char('0')
  }
  sb.write_string(frac_str)
  sb.to_string()
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn clamp_int(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn truncate_str(s : String, max_len : Int) -> String {
  if s.length() <= max_len {
    s
  } else {
    s[0:max_len].to_owned()
  }
}

///|
fn is_retryable_http(code : Int) -> Bool {
  code == 429 || code == 500 || code == 502 || code == 503 || code == 504
}

///| POST JSON payload to ElevenLabs via `curl`, passing API key strictly via
/// a mode-0600 config file inside a mode-0700 temp dir (never in argv or logs).
fn http_post_audio(
  url : String,
  api_key : String,
  payload : JsonOut,
  timeout_s : Int,
) -> Result[Bytes, (Int, String)] {
  let curl_exe = match host_which("curl") {
    Some(p) => p
    None => return Err((0, "curl executable not found in PATH"))
  }
  let td = match host_mkdtemp("selune-el-") {
    Some(d) => d
    None => return Err((0, "failed to create temp directory for HTTP request"))
  }
  let key_cfg = path_join(td, "auth.cfg")
  let req_path = path_join(td, "req.json")
  let resp_path = path_join(td, "resp.bin")
  let status_path = path_join(td, "status.txt")
  let err_path = path_join(td, "curl.err")

  if !host_write_string(key_cfg, format_curl_header_config(api_key), 0o600) {
    host_rm_rf(td)
    return Err((0, "failed to write private curl auth config"))
  }
  if !host_write_string(req_path, to_compact_json(payload), 0o600) {
    host_rm_rf(td)
    return Err((0, "failed to write request payload"))
  }

  let argv : Array[String] = [
    curl_exe,
    "-sS",
    "-X",
    "POST",
    "-K",
    key_cfg,
    "-H",
    "Content-Type: application/json",
    "-H",
    "Accept: audio/mpeg",
    "--max-time",
    timeout_s.to_string(),
    "--data-binary",
    "@" + req_path,
    "-o",
    resp_path,
    "-w",
    "%{http_code}",
    url,
  ]

  let mut last_code = 0
  let mut last_err = "Request failed"
  for attempt = 0; attempt < 3; attempt = attempt + 1 {
    let rc = host_run_cmd(argv, "", [], status_path, err_path)
    if rc == 0 {
      let status_raw = match host_read_string(status_path) {
        Some(s) => trim_whitespace(s)
        None => ""
      }
      let http_code = @string.parse_int(status_raw) catch { _ => 0 }
      if http_code >= 200 && http_code < 300 {
        let result = match host_read_bytes(resp_path) {
          Some(b) => Ok(b)
          None => Err((0, "failed to read response audio payload"))
        }
        host_rm_rf(td)
        return result
      }
      let err_body = match host_read_string(resp_path) {
        Some(s) => truncate_str(s, 400)
        None => ""
      }
      last_code = http_code
      last_err = "HTTP \{http_code} on \{url}: \{err_body}"
      if is_retryable_http(http_code) && attempt < 2 {
        host_sleep_ms(2000 * (attempt + 1))
        continue
      }
      host_rm_rf(td)
      return Err((http_code, last_err))
    } else {
      let stderr_txt = match host_read_string(err_path) {
        Some(s) => truncate_str(trim_whitespace(s), 400)
        None => ""
      }
      last_code = 0
      last_err = "curl exit \{rc} on \{url}: \{stderr_txt}"
      if attempt < 2 {
        host_sleep_ms(2000 * (attempt + 1))
        continue
      }
    }
  }
  host_rm_rf(td)
  Err((last_code, last_err))
}

///|
fn cue_str(cue : Map[String, Json], key : String, default_val : String) -> String {
  match json_as_string(cue.get(key)) {
    Some(s) => s
    None => default_val
  }
}

///|
fn cue_bool(cue : Map[String, Json], key : String, default_val : Bool) -> Bool {
  match json_as_bool(cue.get(key)) {
    Some(b) => b
    None => default_val
  }
}

///|
fn cue_double(cue : Map[String, Json], key : String, default_val : Double) -> Double {
  match json_as_number(cue.get(key)) {
    Some(n) => n
    None => default_val
  }
}

///|
fn generate_raw_cue(
  cue : Map[String, Json],
  api_key : String,
) -> Result[(Bytes, String), String] {
  let cid = cue_str(cue, "id", "?")
  let kind = to_ascii_lower(cue_str(cue, "kind", "sfx"))
  let prompt = match json_as_string(cue.get("prompt")) {
    Some(p) => p
    None => return Err("\{cid}: missing prompt")
  }
  let out_fmt = cue_str(cue, "output_format", "mp3_44100_128")
  let enc_fmt = url_encode(out_fmt)

  if kind == "music" {
    let default_ms = (cue_double(cue, "duration_seconds", 24.0) * 1000.0).to_int()
    let raw_ms = match json_as_number(cue.get("music_length_ms")) {
      Some(v) => v.to_int()
      None => default_ms
    }
    let length_ms = clamp_int(raw_ms, 5000, 600000)
    let timeout_sec = if length_ms > 180000 { 480 } else { 180 }
    let url = "https://api.elevenlabs.io/v1/music?output_format=" + enc_fmt
    let primary_model = cue_str(cue, "model_id", "music_v2_5")
    let models : Array[String] = [primary_model]
    if primary_model != "music_v1" {
      models.push("music_v1")
    }
    for model_id in models {
      let payload = JObj([
        ("model_id", JStr(model_id)),
        ("prompt", JStr(prompt)),
        ("music_length_ms", JInt(length_ms)),
        ("force_instrumental", JBool(true)),
      ])
      match http_post_audio(url, api_key, payload, timeout_sec) {
        Ok(raw) => return Ok((raw, "v1/music:" + model_id))
        Err((code, msg)) =>
          if code == 400 || code == 403 || code == 404 || code == 422 {
            continue
          } else {
            return Err(msg)
          }
      }
    }
    // Clean fallback to sound-generation v3 looping instrumental texture
    let sfx_url = "https://api.elevenlabs.io/v1/sound-generation?output_format=" +
      enc_fmt
    let fb_dur = clamp_double(length_ms.to_double() / 1000.0, 0.5, 22.0)
    let fb_payload = JObj([
      ("text", JStr(prompt)),
      ("model_id", JStr("eleven_text_to_sound_v3")),
      ("duration_seconds", JFloat(fb_dur)),
      ("prompt_influence", JFloat(cue_double(cue, "prompt_influence", 0.45))),
      ("loop", JBool(true)),
    ])
    return match http_post_audio(sfx_url, api_key, fb_payload, 180) {
      Ok(raw) =>
        Ok((raw, "v1/sound-generation:eleven_text_to_sound_v3-fallback"))
      Err((_, msg)) => Err(msg)
    }
  }

  // SFX or looping ambience
  let sfx_url = "https://api.elevenlabs.io/v1/sound-generation?output_format=" +
    enc_fmt
  let dur_opt = json_as_number(cue.get("duration_seconds"))
  let is_loop = cue_bool(cue, "loop", false)
  let influence = cue_double(cue, "prompt_influence", 0.45)
  let primary_model = cue_str(cue, "model_id", "eleven_text_to_sound_v3")
  let models : Array[String] = [primary_model]
  if primary_model != "eleven_text_to_sound_v2" {
    models.push("eleven_text_to_sound_v2")
  }
  for model_id in models {
    let fields : Array[(String, JsonOut)] = [
      ("text", JStr(prompt)),
      ("model_id", JStr(model_id)),
      ("prompt_influence", JFloat(influence)),
    ]
    match dur_opt {
      Some(d) => fields.push(("duration_seconds", JFloat(clamp_double(d, 0.5, 22.0))))
      None => ()
    }
    if is_loop {
      fields.push(("loop", JBool(true)))
    }
    match http_post_audio(sfx_url, api_key, JObj(fields), 120) {
      Ok(raw) => return Ok((raw, "v1/sound-generation:" + model_id))
      Err((code, msg)) =>
        if model_id != "eleven_text_to_sound_v2" && (code == 400 || code == 422) {
          continue
        } else {
          return Err(msg)
        }
    }
  }
  Err("Unable to generate cue " + cid)
}

///|
fn build_ffmpeg_filter_chain(
  kind : String,
  is_loop : Bool,
  target_lufs : Double,
) -> String {
  let lufs_str = format_json_float(target_lufs)
  if !is_loop && kind != "music" {
    "silenceremove=start_periods=1:start_duration=0:start_threshold=-45dB,afade=t=in:st=0:d=0.004,loudnorm=I=\{lufs_str}:TP=-1.5:LRA=9"
  } else {
    "afade=t=in:st=0:d=0.08,loudnorm=I=\{lufs_str}:TP=-1.5:LRA=9"
  }
}

///|
struct MasterMeta {
  mastered : Bool
  bytes : Int
  duration_s : Double?
  target_lufs : Double?
  sha256 : String
}

///|
fn master_with_ffmpeg(
  raw_bytes : Bytes,
  dest_path : String,
  cue : Map[String, Json],
) -> Result[MasterMeta, String] {
  let parent = path_dirname(dest_path)
  if parent != "." && parent.length() > 0 {
    ignore(host_mkdir_p(parent))
  }
  let kind = to_ascii_lower(cue_str(cue, "kind", "sfx"))
  let is_loop = cue_bool(cue, "loop", false)
  let default_lufs = if is_loop || kind == "music" { -22.0 } else { -15.0 }
  let target_lufs = cue_double(cue, "target_lufs", default_lufs)
  let default_bitrate = if is_loop || kind == "music" { "96k" } else { "112k" }
  let bitrate = cue_str(cue, "bitrate", default_bitrate)
  let channels = if is_loop || kind == "music" { "2" } else { "1" }

  let ffmpeg_exe = match host_which("ffmpeg") {
    Some(p) => p
    None => {
      if !host_write_bytes(dest_path, raw_bytes, 0o644) {
        return Err("failed to write raw audio to " + dest_path)
      }
      return Ok({
        mastered: false,
        bytes: raw_bytes.length(),
        duration_s: None,
        target_lufs: None,
        sha256: sha256_bytes(raw_bytes),
      })
    }
  }

  let td = match host_mkdtemp("selune-audio-") {
    Some(d) => d
    None => return Err("failed to create temp directory for ffmpeg mastering")
  }
  let src_path = path_join(td, "raw.mp3")
  let ff_out = path_join(td, "ffmpeg.out")
  let ff_err = path_join(td, "ffmpeg.err")
  if !host_write_bytes(src_path, raw_bytes, 0o600) {
    host_rm_rf(td)
    return Err("failed to stage raw mp3 for ffmpeg")
  }

  let filter_chain = build_ffmpeg_filter_chain(kind, is_loop, target_lufs)
  let ff_argv : Array[String] = [
    ffmpeg_exe,
    "-y",
    "-hide_banner",
    "-loglevel",
    "error",
    "-i",
    src_path,
    "-af",
    filter_chain,
    "-ar",
    "44100",
    "-ac",
    channels,
    "-c:a",
    "libmp3lame",
    "-b:a",
    bitrate,
    dest_path,
  ]
  let ff_rc = host_run_cmd(ff_argv, "", [], ff_out, ff_err)
  if ff_rc != 0 {
    let err_txt = match host_read_string(ff_err) {
      Some(s) => truncate_str(trim_whitespace(s), 400)
      None => ""
    }
    host_rm_rf(td)
    return Err("ffmpeg failed (exit \{ff_rc}) for \{dest_path}: \{err_txt}")
  }

  let mut dur_sec = 0.0
  match host_which("ffprobe") {
    Some(ffprobe_exe) => {
      let probe_out = path_join(td, "probe.out")
      let probe_err = path_join(td, "probe.err")
      let probe_argv : Array[String] = [
        ffprobe_exe,
        "-v",
        "error",
        "-show_entries",
        "format=duration",
        "-of",
        "default=noprint_wrappers=1:nokey=1",
        dest_path,
      ]
      let prc = host_run_cmd(probe_argv, "", [], probe_out, probe_err)
      if prc == 0 {
        match host_read_string(probe_out) {
          Some(raw_dur) => {
            let trimmed = trim_whitespace(raw_dur)
            let parsed = @string.parse_double(trimmed) catch { _ => 0.0 }
            dur_sec = round_to_decimals(parsed, 1000.0)
          }
          None => ()
        }
      }
    }
    None => ()
  }

  host_rm_rf(td)
  let mastered_bytes = match host_read_bytes(dest_path) {
    Some(b) => b
    None => return Err("failed to read mastered audio from " + dest_path)
  }
  Ok({
    mastered: true,
    bytes: mastered_bytes.length(),
    duration_s: Some(dur_sec),
    target_lufs: Some(target_lufs),
    sha256: sha256_bytes(mastered_bytes),
  })
}

///|
struct CueResult {
  id : String
  bytes : Int
  entry : JsonOut
}

///|
fn process_one_cue(
  cue : Map[String, Json],
  out_dir : String,
  api_key : String,
  force : Bool,
) -> Result[CueResult, String] {
  let cid = match json_as_string(cue.get("id")) {
    Some(s) => s
    None => return Err("cue missing 'id' field")
  }
  let fname = cue_str(cue, "filename", cid + ".mp3")
  let kind = cue_str(cue, "kind", "sfx")
  let category = cue_str(cue, "category", "sfx")
  let is_loop = cue_bool(cue, "loop", false)
  let is_spatial = cue_bool(cue, "spatial", false)
  let dest = path_join(out_dir, fname)

  if !force && host_is_file(dest) && host_file_size(dest) > 1024L {
    let data = match host_read_bytes(dest) {
      Some(b) => b
      None => return Err("failed to read cached audio: " + dest)
    }
    let sha = sha256_bytes(data)
    let entry = JObj([
      ("id", JStr(cid)),
      ("filename", JStr(fname)),
      ("kind", JStr(kind)),
      ("category", JStr(category)),
      ("loop", JBool(is_loop)),
      ("spatial", JBool(is_spatial)),
      ("status", JStr("cached")),
      ("bytes", JInt(data.length())),
      ("sha256", JStr(sha)),
    ])
    return Ok({ id: cid, bytes: data.length(), entry })
  }

  let t0 = host_monotonic_ms()
  let (raw, engine) = match generate_raw_cue(cue, api_key) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let meta = match master_with_ffmpeg(raw, dest, cue) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let dt_s = (host_monotonic_ms() - t0).to_double() / 1000.0
  let kib_s = format_fixed(meta.bytes.to_double() / 1024.0, 1)
  let dur_s = match meta.duration_s {
    Some(d) => format_fixed(d, 2)
    None => "0.00"
  }
  let dt_fmt = format_fixed(dt_s, 2)
  println("[OK] \{cid} -> \{fname} (\{kib_s} KiB, \{dur_s}s, \{engine}, \{dt_fmt}s)")

  let fields : Array[(String, JsonOut)] = [
    ("id", JStr(cid)),
    ("filename", JStr(fname)),
    ("kind", JStr(kind)),
    ("category", JStr(category)),
    ("loop", JBool(is_loop)),
    ("spatial", JBool(is_spatial)),
    ("engine", JStr(engine)),
    ("status", JStr("generated")),
    ("mastered", JBool(meta.mastered)),
    ("bytes", JInt(meta.bytes)),
    ("sha256", JStr(meta.sha256)),
  ]
  match meta.duration_s {
    Some(d) => fields.push(("duration_s", JFloat(d)))
    None => ()
  }
  match meta.target_lufs {
    Some(l) => fields.push(("target_lufs", JFloat(l)))
    None => ()
  }
  Ok({ id: cid, bytes: meta.bytes, entry: JObj(fields) })
}

///| Resolve default game directory relative to current working directory
/// without hardcoding any user or machine-specific path.
fn detect_default_game_dir() -> String {
  if host_is_file("audio-cue-sheet.json") {
    "."
  } else if host_is_file("../../audio-cue-sheet.json") {
    "../.."
  } else if host_is_file("../audio-cue-sheet.json") {
    ".."
  } else if host_is_file("games/selunecraft/audio-cue-sheet.json") {
    "games/selunecraft"
  } else {
    "."
  }
}

///|
fn build_manifest_json(results : Array[CueResult]) -> (Int, JsonOut) {
  let mut total_bytes = 0
  let cues_entries : Array[(String, JsonOut)] = []
  for r in results {
    total_bytes = total_bytes + r.bytes
    cues_entries.push((r.id, r.entry))
  }
  let manifest = JObj([
    ("schema", JStr("selunecraft-audio-manifest/2")),
    ("provider", JStr("ElevenLabs (SFX v3 + Music v2.5) + ffmpeg loudnorm")),
    ("cue_count", JInt(results.length())),
    ("total_bytes", JInt(total_bytes)),
    ("cues", JObj(cues_entries)),
  ])
  (total_bytes, manifest)
}

///|
fn cmd_generate(args : Array[String]) -> Int {
  let default_dir = detect_default_game_dir()
  let mut cue_sheet_path = path_join(default_dir, "audio-cue-sheet.json")
  let mut out_dir = path_join(path_join(default_dir, "web"), "audio")
  let mut force = false
  let mut delete_runtime_key = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--cue-sheet" {
      if i + 1 >= args.length() {
        println("error: --cue-sheet requires a path")
        return 2
      }
      cue_sheet_path = args[i + 1]
      i = i + 2
    } else if a.has_prefix("--cue-sheet=") {
      cue_sheet_path = a[12:].to_owned()
      i = i + 1
    } else if a == "--out-dir" {
      if i + 1 >= args.length() {
        println("error: --out-dir requires a path")
        return 2
      }
      out_dir = args[i + 1]
      i = i + 2
    } else if a.has_prefix("--out-dir=") {
      out_dir = a[10:].to_owned()
      i = i + 1
    } else if a == "--workers" {
      if i + 1 >= args.length() {
        println("error: --workers requires an integer")
        return 2
      }
      let _ = @string.parse_int(args[i + 1]) catch {
        _ => {
          println("error: --workers must be an integer")
          return 2
        }
      }
      i = i + 2
    } else if a.has_prefix("--workers=") {
      let _ = @string.parse_int(a[10:]) catch {
        _ => {
          println("error: --workers must be an integer")
          return 2
        }
      }
      i = i + 1
    } else if a == "--force" {
      force = true
      i = i + 1
    } else if a == "--delete-runtime-key" {
      delete_runtime_key = true
      i = i + 1
    } else {
      println("error: unknown generate option '" + a + "'")
      return 2
    }
  }

  let raw_sheet = match host_read_string(cue_sheet_path) {
    Some(s) => s
    None => {
      println("error: cannot read cue sheet '" + cue_sheet_path + "'")
      return 1
    }
  }
  let parsed_sheet = @json.parse(raw_sheet) catch {
    _ => {
      println("error: invalid JSON in cue sheet '" + cue_sheet_path + "'")
      return 1
    }
  }
  let cues = match parsed_sheet {
    Object(root) =>
      match root.get("cues") {
        Some(Array(xs)) => xs
        _ => {
          println("error: cue sheet object must contain a 'cues' array")
          return 1
        }
      }
    Array(xs) => xs
    _ => {
      println("error: cue sheet must be an object or array")
      return 1
    }
  }

  let api_key = match load_api_key() {
    Ok(k) => k
    Err(msg) => {
      println("error: " + msg)
      return 1
    }
  }

  if !host_mkdir_p(out_dir) {
    println("error: cannot create output directory '" + out_dir + "'")
    return 1
  }

  let results : Array[CueResult] = []
  for c in cues {
    let obj = match c {
      Object(m) => m
      _ => {
        println("error: cue entry must be a JSON object")
        return 1
      }
    }
    match process_one_cue(obj, out_dir, api_key, force) {
      Ok(res) => results.push(res)
      Err(e) => {
        println("error: " + e)
        return 1
      }
    }
  }

  let (total_bytes, manifest) = build_manifest_json(results)
  let manifest_path = path_join(out_dir, "manifest.json")
  if !host_write_string(manifest_path, to_pretty_sorted_json(manifest), 0o644) {
    println("error: failed to write manifest to '" + manifest_path + "'")
    return 1
  }
  let total_kib = format_fixed(total_bytes.to_double() / 1024.0, 1)
  println(
    "\nAUDIO_BANK_READY cues=\{results.length()} total_kib=\{total_kib} manifest=\{manifest_path}",
  )

  if delete_runtime_key {
    let key_path = runtime_key_path()
    if host_is_file(key_path) && host_unlink(key_path) {
      println("DELETED_RUNTIME_KEY")
    }
  }
  0
}
