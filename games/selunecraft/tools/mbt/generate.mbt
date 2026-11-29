///| SeluneCraft v2 ElevenLabs + ffmpeg studio audio pipeline (MoonBit 1.0 RC1).
/// Security: reads API key ONLY at runtime from ELEVENLABS_API_KEY env var or
/// $XDG_RUNTIME_DIR/selunecraft-el-key (0600 tmpfs). Never logs, prints, embeds,
/// or passes the key on a subprocess command line (uses 0600 curl config file).

///| Minimal JSON emitter supporting exact integer/float distinction and sorted-key
/// pretty printing matching Python `json.dumps(..., indent=2, sort_keys=True)`.
enum JsonOut {
  JNull
  JBool(Bool)
  JInt(Int)
  JFloat(Double)
  JStr(String)
  JArr(Array[JsonOut])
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
    JNull => sb.write_string("null")
    JBool(b) => sb.write_string(if b { "true" } else { "false" })
    JInt(n) => sb.write_string(n.to_string())
    JFloat(d) => sb.write_string(format_json_float(d))
    JStr(s) => write_json_escaped_str(sb, s)
    JArr(items) => {
      sb.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_json_compact(sb, items[i])
      }
      sb.write_char(']')
    }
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
    JNull => sb.write_string("null")
    JBool(b) => sb.write_string(if b { "true" } else { "false" })
    JInt(n) => sb.write_string(n.to_string())
    JFloat(d) => sb.write_string(format_json_float(d))
    JStr(s) => write_json_escaped_str(sb, s)
    JArr(items) => {
      if items.length() == 0 {
        sb.write_string("[]")
        return
      }
      sb.write_string("[\n")
      let child_indent = (depth + 1) * 2
      for i = 0; i < items.length(); i = i + 1 {
        write_indent(sb, child_indent)
        write_json_pretty_sorted(sb, items[i], depth + 1)
        if i + 1 < items.length() {
          sb.write_char(',')
        }
        sb.write_char('\n')
      }
      write_indent(sb, depth * 2)
      sb.write_char(']')
    }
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

///| Convert parsed `@json.Json` into `JsonOut`, preserving exact integers
/// (e.g. `duration_ms: 18000`) for strict ElevenLabs JSON schemas.
fn json_to_out(j : Json) -> JsonOut {
  match j {
    Null => JNull
    True => JBool(true)
    False => JBool(false)
    Number(n, ..) => {
      let f = n.floor()
      if n == f && n >= -2147483648.0 && n <= 2147483647.0 {
        JInt(n.to_int())
      } else {
        JFloat(n)
      }
    }
    String(s) => JStr(s)
    Array(xs) => {
      let out : Array[JsonOut] = []
      for x in xs {
        out.push(json_to_out(x))
      }
      JArr(out)
    }
    Object(m) => {
      let entries : Array[(String, JsonOut)] = []
      for k, v in m {
        entries.push((k, json_to_out(v)))
      }
      entries.sort_by(fn(a, b) { lexical_compare(a.0, b.0) })
      JObj(entries)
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
fn persistent_key_path() -> String? {
  match host_getenv("HOME") {
    Some(home) if home.length() > 0 =>
      Some(path_join(path_join(path_join(home, ".config"), "selunecraft"), "elevenlabs.key"))
    _ => None
  }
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
  Err("No ElevenLabs API key found in ELEVENLABS_API_KEY, runtime tmpfs, or ~/.config/selunecraft/elevenlabs.key.")
}

///|
fn load_api_key() -> Result[String, String] {
  match load_api_key_from(host_getenv("ELEVENLABS_API_KEY"), runtime_key_path()) {
    Ok(k) => Ok(k)
    Err(_) =>
      match persistent_key_path() {
        Some(p) => load_api_key_from(None, p)
        None =>
          Err(
            "No ElevenLabs API key found in ELEVENLABS_API_KEY, runtime tmpfs, or ~/.config/selunecraft/elevenlabs.key.",
          )
      }
  }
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
///| Sum chunk durations in a composition_plan object (returns 0 if absent/invalid).
fn composition_plan_total_ms(plan_obj : Map[String, Json]) -> Int {
  match plan_obj.get("chunks") {
    Some(Array(chunks)) => {
      let mut total = 0
      for ch in chunks {
        match ch {
          Object(cm) =>
            match json_as_number(cm.get("duration_ms")) {
              Some(ms) => total = total + ms.to_int()
              None => ()
            }
          _ => ()
        }
      }
      total
    }
    _ => 0
  }
}

///| Build the ElevenLabs `/v1/music` JSON request payload and HTTP timeout.
/// When a cue includes `"composition_plan"`, emit ONLY `model_id` and
/// `composition_plan` (mutually exclusive with `prompt`, `music_length_ms`,
/// and `force_instrumental` per ElevenLabs Music v2.5 specification).
fn build_music_request_payload(
  cue : Map[String, Json],
  model_id : String,
) -> Result[(JsonOut, Int, Bool), String] {
  let cid = cue_str(cue, "id", "?")
  match cue.get("composition_plan") {
    Some(Object(plan_obj)) => {
      let total_ms = composition_plan_total_ms(plan_obj)
      let timeout_sec = if total_ms > 180000 { 480 } else { 240 }
      let payload = JObj([
        ("model_id", JStr(model_id)),
        ("composition_plan", json_to_out(Json::object(plan_obj))),
      ])
      Ok((payload, timeout_sec, true))
    }
    Some(_) => Err("\{cid}: composition_plan must be a JSON object")
    None => {
      let prompt = match json_as_string(cue.get("prompt")) {
        Some(p) => p
        None => return Err("\{cid}: missing prompt")
      }
      let default_ms = (cue_double(cue, "duration_seconds", 24.0) * 1000.0).to_int()
      let raw_ms = match json_as_number(cue.get("music_length_ms")) {
        Some(v) => v.to_int()
        None => default_ms
      }
      let length_ms = clamp_int(raw_ms, 5000, 600000)
      let timeout_sec = if length_ms > 180000 { 480 } else { 180 }
      let payload = JObj([
        ("model_id", JStr(model_id)),
        ("prompt", JStr(prompt)),
        ("music_length_ms", JInt(length_ms)),
        ("force_instrumental", JBool(true)),
      ])
      Ok((payload, timeout_sec, false))
    }
  }
}

///|
fn generate_raw_cue(
  cue : Map[String, Json],
  api_key : String,
) -> Result[(Bytes, String), String] {
  let cid = cue_str(cue, "id", "?")
  let kind = to_ascii_lower(cue_str(cue, "kind", "sfx"))
  let out_fmt = cue_str(cue, "output_format", "mp3_44100_128")
  let enc_fmt = url_encode(out_fmt)

  if kind == "music" {
    let url = "https://api.elevenlabs.io/v1/music?output_format=" + enc_fmt
    let primary_model = cue_str(cue, "model_id", "music_v2_5")
    let has_plan = match cue.get("composition_plan") {
      Some(Object(_)) => true
      _ => false
    }
    let models : Array[String] = [primary_model]
    if !has_plan && primary_model != "music_v1" {
      models.push("music_v1")
    }
    for model_id in models {
      let (payload, timeout_sec, is_plan) = match
        build_music_request_payload(cue, model_id) {
        Ok(triple) => triple
        Err(msg) => return Err(msg)
      }
      match http_post_audio(url, api_key, payload, timeout_sec) {
        Ok(raw) =>
          return Ok(
            (
              raw,
              if is_plan {
                "v1/music:plan:" + model_id
              } else {
                "v1/music:" + model_id
              },
            ),
          )
        Err((code, msg)) =>
          if !is_plan &&
            (code == 400 || code == 403 || code == 404 || code == 422) {
            continue
          } else {
            return Err(msg)
          }
      }
    }
    // Clean fallback to sound-generation v3 looping instrumental texture
    let prompt = match json_as_string(cue.get("prompt")) {
      Some(p) => p
      None => return Err("\{cid}: missing prompt")
    }
    let default_ms = (cue_double(cue, "duration_seconds", 24.0) * 1000.0).to_int()
    let raw_ms = match json_as_number(cue.get("music_length_ms")) {
      Some(v) => v.to_int()
      None => default_ms
    }
    let length_ms = clamp_int(raw_ms, 5000, 600000)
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

  let prompt = match json_as_string(cue.get("prompt")) {
    Some(p) => p
    None => return Err("\{cid}: missing prompt")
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
///| Validate that a cue filename is a safe single audio basename inside out_dir
/// (rejects slashes, backslashes, `..`, leading dots, control chars, non-.mp3).
fn is_safe_audio_filename(name : String) -> Bool {
  let len = name.length()
  if len < 5 || len > 128 || !name.has_suffix(".mp3") || name.has_prefix(".") {
    return false
  }
  if name.contains("..") {
    return false
  }
  for ch in name {
    let code = ch.to_int()
    let ok = (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      (code >= 48 && code <= 57) ||
      code == 45 ||
      code == 46 ||
      code == 95
    if !ok {
      return false
    }
  }
  true
}

///|
struct MasterMeta {
  mastered : Bool
  bytes : Int
  duration_s : Double?
  target_lufs : Double?
  sha256 : String
  staged_data : Bytes
}

///| Master audio into an isolated temp directory and return validated bytes
/// without modifying `dest_path` until the caller publishes atomically.
fn master_with_ffmpeg_bytes(
  raw_bytes : Bytes,
  cue : Map[String, Json],
) -> Result[MasterMeta, String] {
  let kind = to_ascii_lower(cue_str(cue, "kind", "sfx"))
  let is_loop = cue_bool(cue, "loop", false)
  let default_lufs = if is_loop || kind == "music" { -22.0 } else { -15.0 }
  let target_lufs = cue_double(cue, "target_lufs", default_lufs)
  let default_bitrate = if is_loop || kind == "music" { "96k" } else { "112k" }
  let bitrate = cue_str(cue, "bitrate", default_bitrate)
  let channels = if is_loop || kind == "music" { "2" } else { "1" }

  let ffmpeg_exe = match host_which("ffmpeg") {
    Some(p) => p
    None =>
      return Ok({
        mastered: false,
        bytes: raw_bytes.length(),
        duration_s: None,
        target_lufs: None,
        sha256: sha256_bytes(raw_bytes),
        staged_data: raw_bytes,
      })
  }

  let td = match host_mkdtemp("selune-audio-") {
    Some(d) => d
    None => return Err("failed to create temp directory for ffmpeg mastering")
  }
  let src_path = path_join(td, "raw.mp3")
  let stage_out = path_join(td, "mastered.mp3")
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
    stage_out,
  ]
  let ff_rc = host_run_cmd(ff_argv, "", [], ff_out, ff_err)
  if ff_rc != 0 {
    let err_txt = match host_read_string(ff_err) {
      Some(s) => truncate_str(trim_whitespace(s), 400)
      None => ""
    }
    host_rm_rf(td)
    return Err("ffmpeg failed (exit \{ff_rc}): \{err_txt}")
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
        stage_out,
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

  let mastered_bytes = match host_read_bytes(stage_out) {
    Some(b) => b
    None => {
      host_rm_rf(td)
      return Err("failed to read staged mastered audio")
    }
  }
  host_rm_rf(td)
  Ok({
    mastered: true,
    bytes: mastered_bytes.length(),
    duration_s: Some(dur_sec),
    target_lufs: Some(target_lufs),
    sha256: sha256_bytes(mastered_bytes),
    staged_data: mastered_bytes,
  })
}

///|
struct CueResult {
  id : String
  fname : String
  bytes : Int
  sha256 : String
  entry : JsonOut
  pending_write : Bytes?
}

///|
fn json_as_exact_int(j : Json?) -> Int? {
  match j {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
/// Reads a cached audio cue anchored to a verified non-symlink directory descriptor (`P0-6`).
/// Returns:
/// - `Ok(Some(bytes))` when a regular cached file > 1024 bytes exists
/// - `Ok(None)` when absent or `<= 1024` bytes (needs generation)
/// - `Err(msg)` when the cached entry is a symbolic link or unreadable
fn read_cached_audio_at_nofollow(
  out_dir_fd : Int,
  fname : String,
  dest_path : String,
) -> Result[Bytes?, String] {
  if !is_safe_audio_filename(fname) {
    return Err("unsafe audio filename '\{fname}'")
  }
  let sz = host_stat_at_nofollow(out_dir_fd, fname)
  if sz == -2L {
    return Err("refusing symlinked audio target '\{dest_path}'")
  }
  if sz <= 1024L {
    return Ok(None)
  }
  match host_read_at_nofollow(out_dir_fd, fname) {
    Some(b) => Ok(Some(b))
    None => Err("failed to read cached audio (O_NOFOLLOW): " + dest_path)
  }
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
  if !is_safe_audio_filename(fname) {
    return Err("\{cid}: unsafe audio filename '\{fname}'")
  }
  let kind = cue_str(cue, "kind", "sfx")
  let category = cue_str(cue, "category", "sfx")
  let is_loop = cue_bool(cue, "loop", false)
  let is_spatial = cue_bool(cue, "spatial", false)
  let dest = path_join(out_dir, fname)

  // Open verified non-symlink out_dir descriptor and always reject symlinked target (P0-6)
  let out_dir_fd = match host_open_dir_nofollow(out_dir) {
    Some(fd) => fd
    None => return Err("\{cid}: refusing symlinked or invalid output directory '\{out_dir}'")
  }
  if host_stat_at_nofollow(out_dir_fd, fname) == -2L {
    host_close_fd(out_dir_fd)
    return Err("\{cid}: refusing symlinked audio target '\{dest}'")
  }

  if !force {
    let cached_res = read_cached_audio_at_nofollow(out_dir_fd, fname, dest)
    host_close_fd(out_dir_fd)
    match cached_res {
      Err(e) => return Err("\{cid}: " + e)
      Ok(Some(data)) => {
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
        return Ok({
          id: cid,
          fname,
          bytes: data.length(),
          sha256: sha,
          entry,
          pending_write: None,
        })
      }
      Ok(None) => ()
    }
  } else {
    host_close_fd(out_dir_fd)
  }

  let t0 = host_monotonic_ms()
  let (raw, engine) = match generate_raw_cue(cue, api_key) {
    Ok(pair) => pair
    Err(e) => return Err(e)
  }
  let meta = match master_with_ffmpeg_bytes(raw, cue) {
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
  Ok({
    id: cid,
    fname,
    bytes: meta.bytes,
    sha256: meta.sha256,
    entry: JObj(fields),
    pending_write: Some(meta.staged_data),
  })
}

///|
/// Stages all generated MP3s + preserved sibling assets + updated `manifest.json`
/// in a versioned sibling staging directory (verified with O_NOFOLLOW / openat),
/// validates every staged file's byte length, SHA-256, and manifest consistency,
/// then atomically swaps the complete bank into `out_dir` via renameat2(RENAME_EXCHANGE) (`P0-6`, `P0-7`).
/// Any failure cleans up the staging directory and leaves `out_dir` completely untouched.
fn stage_and_publish_audio_bank(
  out_dir : String,
  results : Array[CueResult],
) -> Result[(Int, String), String] {
  // 1. Verify out_dir itself has zero symlink segments (P0-6)
  match host_open_dir_nofollow(out_dir) {
    None => return Err("refusing symlinked or invalid output directory '\{out_dir}'")
    Some(fd) => host_close_fd(fd)
  }

  // 2. Create a versioned sibling staging dir anchored to verified parent_fd (P0-7)
  let stage_dir = match host_mkstage_sibling(out_dir) {
    Some(d) => d
    None => return Err("failed to create versioned staging directory next to '\{out_dir}'")
  }

  let fail = fn(msg : String) -> Result[(Int, String), String] {
    host_rm_rf(stage_dir)
    Err(msg)
  }

  let stage_fd = match host_open_dir_nofollow(stage_dir) {
    Some(fd) => fd
    None => return fail("failed to open verified staging directory '\{stage_dir}'")
  }

  // 3. Write all newly generated MP3s into stage_fd with O_NOFOLLOW
  for r in results {
    if !is_safe_audio_filename(r.fname) {
      host_close_fd(stage_fd)
      return fail("unsafe staged audio filename '\{r.fname}'")
    }
    match r.pending_write {
      Some(data) =>
        if !host_write_at_nofollow(stage_fd, r.fname, data, 0o644) {
          host_close_fd(stage_fd)
          return fail("failed to stage audio file '\{r.fname}'")
        }
      None => ()
    }
  }

  // 4. Preserve non-replaced cached MP3s and sibling assets (e.g. `ost/`, `art/`, `album.json`)
  //    using O_NOFOLLOW (refusing any symlinks inside `out_dir`).
  if !host_preserve_bank_siblings(out_dir, stage_dir) {
    host_close_fd(stage_fd)
    return fail("failed to preserve bank siblings from '\{out_dir}' (symlink or I/O error)")
  }

  // 5. Write staged manifest.json via O_NOFOLLOW
  let (total_bytes, manifest) = build_manifest_json(results)
  let manifest_text = to_pretty_sorted_json(manifest)
  if !host_write_at_nofollow(stage_fd, "manifest.json", @utf8.encode(manifest_text), 0o644) {
    host_close_fd(stage_fd)
    return fail("failed to stage manifest.json")
  }

  // 6. Verify every staged MP3 + SHA-256 + manifest consistency BEFORE atomic swap
  let staged_manifest_bytes = match host_read_at_nofollow(stage_fd, "manifest.json") {
    Some(b) => b
    None => {
      host_close_fd(stage_fd)
      return fail("failed to read back staged manifest.json")
    }
  }
  let parsed_manifest = @json.parse(@utf8.decode_lossy(staged_manifest_bytes)) catch {
    _ => {
      host_close_fd(stage_fd)
      return fail("staged manifest.json is not valid JSON")
    }
  }
  let cues_map = match parsed_manifest {
    Object(root) => {
      let mc = match json_as_exact_int(root.get("cue_count")) {
        Some(n) => n
        None => -1
      }
      let mt = match json_as_exact_int(root.get("total_bytes")) {
        Some(n) => n
        None => -1
      }
      if mc != results.length() || mt != total_bytes {
        host_close_fd(stage_fd)
        return fail("staged manifest cue_count/total_bytes mismatch")
      }
      match root.get("cues") {
        Some(Object(cm)) => cm
        _ => {
          host_close_fd(stage_fd)
          return fail("staged manifest missing cues map")
        }
      }
    }
    _ => {
      host_close_fd(stage_fd)
      return fail("staged manifest root is not an object")
    }
  }

  let mut verified_total = 0
  for r in results {
    let staged_data = match host_read_at_nofollow(stage_fd, r.fname) {
      Some(b) => b
      None => {
        host_close_fd(stage_fd)
        return fail("staged file missing or symlinked: '\{r.fname}'")
      }
    }
    let actual_sha = sha256_bytes(staged_data)
    if staged_data.length() != r.bytes || actual_sha != r.sha256 {
      host_close_fd(stage_fd)
      return fail("staged file integrity mismatch for '\{r.fname}'")
    }
    match cues_map.get(r.id) {
      Some(Object(cm)) => {
        let decl_bytes = json_as_exact_int(cm.get("bytes")).unwrap_or(-1)
        let decl_sha = json_as_string(cm.get("sha256")).unwrap_or("")
        let decl_fname = json_as_string(cm.get("filename")).unwrap_or("")
        if decl_bytes != staged_data.length() || decl_sha != actual_sha || decl_fname != r.fname {
          host_close_fd(stage_fd)
          return fail("staged manifest entry mismatch for cue '\{r.id}'")
        }
      }
      _ => {
        host_close_fd(stage_fd)
        return fail("staged manifest missing cue entry '\{r.id}'")
      }
    }
    verified_total = verified_total + staged_data.length()
  }
  host_close_fd(stage_fd)

  if verified_total != total_bytes {
    return fail("staged total_bytes verification failed")
  }

  // 7. Atomically swap the complete verified staging dir into out_dir (RENAME_EXCHANGE)
  if !host_atomic_swap_dir(stage_dir, out_dir) {
    return fail("atomic bank swap failed for '\{out_dir}'")
  }
  Ok((total_bytes, path_join(out_dir, "manifest.json")))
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
  let mut only_id : String? = None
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
    } else if a == "--only" {
      if i + 1 >= args.length() {
        println("error: --only requires a cue id")
        return 2
      }
      only_id = Some(args[i + 1])
      i = i + 2
    } else if a.has_prefix("--only=") {
      only_id = Some(a[7:].to_owned())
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
  let out_dir_fd = match host_open_dir_nofollow(out_dir) {
    Some(fd) => fd
    None => {
      println("error: refusing symlinked or invalid output directory '" + out_dir + "'")
      return 1
    }
  }

  // Preflight all cue destinations (P0-6: prevent traversal, symlinks & duplicate overwrites).
  let seen_fnames : Map[String, Bool] = Map([])
  for c in cues {
    let obj = match c {
      Object(m) => m
      _ => {
        host_close_fd(out_dir_fd)
        println("error: cue entry must be a JSON object")
        return 1
      }
    }
    let cid = cue_str(obj, "id", "")
    let fname = cue_str(obj, "filename", cid + ".mp3")
    if !is_safe_audio_filename(fname) {
      host_close_fd(out_dir_fd)
      println("error: \{cid}: unsafe audio filename '\{fname}'")
      return 1
    }
    if host_stat_at_nofollow(out_dir_fd, fname) == -2L {
      host_close_fd(out_dir_fd)
      println("error: \{cid}: refusing symlinked audio target '\{fname}'")
      return 1
    }
    if seen_fnames.contains(fname) {
      host_close_fd(out_dir_fd)
      println("error: duplicate audio destination filename '\{fname}'")
      return 1
    }
    seen_fnames.set(fname, true)
  }

  let results : Array[CueResult] = []
  let mut matched_only = false
  for c in cues {
    let obj = match c {
      Object(m) => m
      _ => {
        host_close_fd(out_dir_fd)
        println("error: cue entry must be a JSON object")
        return 1
      }
    }
    let cid = cue_str(obj, "id", "")
    let fname = cue_str(obj, "filename", cid + ".mp3")
    let existing_sz = host_stat_at_nofollow(out_dir_fd, fname)
    if existing_sz == -2L {
      host_close_fd(out_dir_fd)
      println("error: \{cid}: refusing symlinked audio target '\{fname}'")
      return 1
    }
    let cue_force = match only_id {
      Some(target) =>
        if cid == target {
          matched_only = true
          true
        } else if existing_sz > 1024L {
          false
        } else {
          continue
        }
      None => force
    }
    match process_one_cue(obj, out_dir, api_key, cue_force) {
      Ok(res) => results.push(res)
      Err(e) => {
        host_close_fd(out_dir_fd)
        println("error: " + e)
        return 1
      }
    }
  }
  host_close_fd(out_dir_fd)
  match only_id {
    Some(target) =>
      if !matched_only {
        println("error: --only cue id '\{target}' not found in cue sheet")
        return 1
      }
    None => ()
  }

  // Stage complete bank + manifest in a versioned sibling dir, verify SHA-256 & manifest,
  // then atomically swap into out_dir (P0-6, P0-7).
  let (total_bytes, manifest_path) = match stage_and_publish_audio_bank(out_dir, results) {
    Ok(pair) => pair
    Err(e) => {
      println("error: " + e)
      return 1
    }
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
