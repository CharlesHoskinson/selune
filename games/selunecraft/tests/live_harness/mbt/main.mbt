///|
/// Unified Pure-MoonBit CLI for SelûneCraft Tier 3 Live Harness (Zero Python).
///
/// Subcommands:
///   preflight     --site-root DIR [--out OUT.json]
///   analyze-pcm   --wav PATH [--pw-top-log PATH] [--sink-name NAME]
///                 [--expected-quantum N] [--require-sync] [--out OUT.json] [--quiet]
///   verdict       --profile PROFILE --audio-mode MODE [--run-id ID] [--site-root DIR]
///                 [--preflight PATH] [--faults PATH] [--endurance PATH]
///                 [--pcm-1024 PATH] [--pcm-2048 PATH] [--pcm-speaker PATH]
///                 [--physical PATH] [--physical-check] [--skip-endurance]
///                 [--memory-capped] [--out OUT.json] [--quiet]
///   raw-to-wav    <RAW_PCM> <OUT_WAV> <RATE>
///   capture-meta  <META_OUT> <MODE> ... (17 positional args from pw_sink_capture.sh)
///   write-err     <OUT_JSON> <GATE> <MESSAGE>
///   read-field    <JSON_PATH> <KEY>

///|
fn parse_argv() -> Array[String] {
  let raw = js_argv_json()
  let parsed : Json? = try Some(@json.parse(raw)) catch { _ => None }
  let out : Array[String] = []
  match parsed {
    Some(Array(items)) =>
      for it in items {
        match it {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn flag_val(args : Array[String], name : String, fallback : String) -> String {
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == name {
      return args[i + 1]
    }
  }
  fallback
}

///|
fn has_flag(args : Array[String], name : String) -> Bool {
  for a in args {
    if a == name {
      return true
    }
  }
  false
}

///|
fn cmd_preflight(args : Array[String]) -> Int {
  let site_root = flag_val(args, "--site-root", "")
  let out_path = flag_val(args, "--out", "")
  let payload = js_collect_preflight(site_root)
  if out_path.length() > 0 {
    ignore(js_write_text(out_path, payload))
  } else {
    println(payload)
  }
  match parse_json_obj(payload) {
    Some(m) => if json_bool_or(m, "preflight_ok", false) { 0 } else { 1 }
    None => 1
  }
}

///|
fn cmd_analyze_pcm(args : Array[String]) -> Int {
  let wav_path = flag_val(args, "--wav", "")
  let pw_log_path = flag_val(args, "--pw-top-log", "")
  let sink_name = flag_val(args, "--sink-name", "")
  let exp_q_str = flag_val(args, "--expected-quantum", "0")
  let exp_q = match parse_int_prefix(exp_q_str) {
    Some(v) => v
    None => 0
  }
  let req_sync = has_flag(args, "--require-sync")
  let out_path = flag_val(args, "--out", "")
  let quiet = has_flag(args, "--quiet")
  let bytes = js_read_file_bytes(wav_path)
  match parse_wav_s16le(bytes) {
    None => {
      let err_obj : Map[String, Json] = Map([])
      err_obj.set("passed", Json::boolean(false))
      err_obj.set(
        "failing_gates",
        Json::array([Json::string("invalid_or_missing_wav")]),
      )
      err_obj.set(
        "error",
        Json::string("failed to parse 16-bit PCM WAV: " + wav_path),
      )
      let out_s = Json::object(err_obj).stringify(indent=2) + "\n"
      if out_path.length() > 0 {
        ignore(js_write_text(out_path, out_s))
      }
      if !quiet {
        println(out_s)
      }
      return 1
    }
    Some(wav) => {
      let cont = check_stereo_continuity(wav.left, wav.right, wav.sample_rate)
      let zf = check_zero_fill_runs(wav.left, wav.right)
      let clip = check_clipping(wav.left, wav.right)
      let failing : Array[String] = []
      if !cont.passed {
        failing.push("music_continuity")
      }
      if !zf.passed {
        failing.push("zero_fill_runs")
      }
      if !clip.passed {
        failing.push("clipping")
      }
      let root : Map[String, Json] = Map([])
      let cont_j : Map[String, Json] = Map([])
      cont_j.set("passed", Json::boolean(cont.passed))
      cont_j.set("mean_active_dbfs", Json::number(cont.mean_active_dbfs))
      cont_j.set("p05_active_dbfs", Json::number(cont.p05_active_dbfs))
      cont_j.set("max_dropout_ms", Json::number(cont.max_dropout_ms))
      cont_j.set(
        "dropout_count",
        Json::number(cont.dropout_count.to_double()),
      )
      cont_j.set("reason", Json::string(cont.reason))
      root.set("music_continuity", Json::object(cont_j))

      let zf_j : Map[String, Json] = Map([])
      zf_j.set("passed", Json::boolean(zf.passed))
      zf_j.set(
        "bounded_zero_runs_count",
        Json::number(zf.bounded_zero_runs_count.to_double()),
      )
      zf_j.set("max_run_frames", Json::number(zf.max_run_frames.to_double()))
      zf_j.set("reason", Json::string(zf.reason))
      root.set("zero_fill_runs", Json::object(zf_j))

      let clip_j : Map[String, Json] = Map([])
      clip_j.set("passed", Json::boolean(clip.passed))
      clip_j.set(
        "clipped_sample_count",
        Json::number(clip.clipped_sample_count.to_double()),
      )
      clip_j.set("sample_peak_dbfs", Json::number(clip.sample_peak_dbfs))
      clip_j.set(
        "reconstructed_peak_dbfs",
        Json::number(clip.reconstructed_peak_dbfs),
      )
      clip_j.set("headroom_margin_db", Json::number(clip.headroom_margin_db))
      clip_j.set("reason", Json::string(clip.reason))
      root.set("clipping", Json::object(clip_j))

      if req_sync {
        let sync = detect_sync_train(wav.left, wav.right, wav.sample_rate)
        let sync_j : Map[String, Json] = Map([])
        sync_j.set("passed", Json::boolean(sync.passed))
        sync_j.set("spacing_12_ms", Json::number(sync.spacing_12_ms))
        sync_j.set("reason", Json::string(sync.reason))
        root.set("sync_pulses", Json::object(sync_j))
        if !sync.passed {
          failing.push("sync_pulses")
        }
      }
      if pw_log_path.length() > 0 {
        let pw_txt = js_read_text_opt(pw_log_path)
        let pw = parse_pw_top_log(pw_txt, exp_q, sink_name)
        let pw_j : Map[String, Json] = Map([])
        pw_j.set("passed", Json::boolean(pw.passed))
        pw_j.set(
          "selected_sink_err_delta",
          Json::number(pw.selected_sink_err_delta.to_double()),
        )
        pw_j.set(
          "chromium_err_delta",
          Json::number(pw.chromium_err_delta.to_double()),
        )
        pw_j.set("reason", Json::string(pw.reason))
        root.set("pw_top_summary", Json::object(pw_j))
        if !pw.passed {
          failing.push("pw_top_summary")
        }
      }
      let ok = failing.length() == 0
      root.set("passed", Json::boolean(ok))
      root.set(
        "failing_gates",
        Json::array(failing.map(fn(s) { Json::string(s) })),
      )
      let out_s = Json::object(root).stringify(indent=2) + "\n"
      if out_path.length() > 0 {
        ignore(js_write_text(out_path, out_s))
      }
      if !quiet {
        println(out_s)
      }
      if ok { 0 } else { 1 }
    }
  }
}

///|
fn cmd_verdict(args : Array[String]) -> Int {
  let profile = flag_val(args, "--profile", "ci")
  let audio_mode = flag_val(args, "--audio-mode", "none")
  let run_id = flag_val(args, "--run-id", "run-mbt")
  let site_root = flag_val(args, "--site-root", "")
  let preflight_raw = js_read_text_opt(flag_val(args, "--preflight", ""))
  let faults_raw = js_read_text_opt(flag_val(args, "--faults", ""))
  let endurance_raw = js_read_text_opt(flag_val(args, "--endurance", ""))
  let pcm_1024_raw = js_read_text_opt(flag_val(args, "--pcm-1024", ""))
  let pcm_2048_raw = js_read_text_opt(flag_val(args, "--pcm-2048", ""))
  let pcm_speaker_raw = js_read_text_opt(flag_val(args, "--pcm-speaker", ""))
  let physical_raw = js_read_text_opt(flag_val(args, "--physical", ""))
  let physical_check = has_flag(args, "--physical-check")
  let skip_endurance = has_flag(args, "--skip-endurance")
  let memory_capped = has_flag(args, "--memory-capped")
  let out_path = flag_val(args, "--out", "")
  let quiet = has_flag(args, "--quiet")

  let v = evaluate_verdict(
    profile, audio_mode, physical_check, skip_endurance, preflight_raw, faults_raw,
    endurance_raw, pcm_1024_raw, pcm_2048_raw, pcm_speaker_raw, physical_raw,
  )
  let report = verdict_to_report_json(
    v,
    run_id,
    js_utc_iso(),
    site_root,
    memory_capped,
    preflight_raw,
    faults_raw,
    endurance_raw,
    pcm_1024_raw,
    pcm_2048_raw,
    pcm_speaker_raw,
    physical_raw,
  )
  if out_path.length() > 0 {
    ignore(js_write_text(out_path, report))
  }
  if !quiet {
    println(report)
  }
  v.exit_code
}

///|
fn cmd_write_err(args : Array[String]) -> Int {
  if args.length() < 4 {
    return 2
  }
  let out_path = args[1]
  let gate = args[2]
  let msg = args[3]
  let obj : Map[String, Json] = Map([])
  obj.set("passed", Json::boolean(false))
  if gate.length() > 0 {
    obj.set("failing_gates", Json::array([Json::string(gate)]))
  }
  obj.set("error", Json::string(msg))
  if js_write_text(out_path, Json::object(obj).stringify(indent=2) + "\n") {
    0
  } else {
    1
  }
}

///|
fn cmd_read_field(args : Array[String]) -> Int {
  if args.length() < 3 {
    return 2
  }
  let raw = js_read_text_opt(args[1])
  match parse_json_obj(raw) {
    Some(m) => {
      println(json_str_or(m, args[2], ""))
      0
    }
    None => 0
  }
}

///|
fn main {
  let args = parse_argv()
  if args.length() == 0 {
    println(
      "Usage: selunecraft-live-harness <preflight|analyze-pcm|verdict|raw-to-wav|capture-meta|write-err|read-field> [args...]",
    )
    js_exit(2)
    return
  }
  let code = match args[0] {
    "preflight" => cmd_preflight(args)
    "analyze-pcm" => cmd_analyze_pcm(args)
    "verdict" => cmd_verdict(args)
    "raw-to-wav" =>
      if args.length() < 4 {
        2
      } else {
        let rate = match parse_int_prefix(args[3]) {
          Some(r) => r
          None => 48000
        }
        if js_raw_pcm_to_wav(args[1], args[2], rate) {
          0
        } else {
          1
        }
      }
    "capture-meta" =>
      if args.length() < 18 {
        2
      } else {
        let pos : Array[Json] = []
        for i = 1; i < 18; i = i + 1 {
          pos.push(Json::string(args[i]))
        }
        if js_write_capture_meta(Json::array(pos).stringify()) {
          0
        } else {
          1
        }
      }
    "write-err" => cmd_write_err(args)
    "read-field" => cmd_read_field(args)
    "-h" | "--help" | "help" => {
      println(
        "SelûneCraft Tier 3 Live Harness Pure-MoonBit CLI (preflight | analyze-pcm | verdict | raw-to-wav | capture-meta | write-err | read-field)",
      )
      0
    }
    other => {
      println("unknown subcommand: " + other)
      2
    }
  }
  if code != 0 {
    js_exit(code)
  }
}
