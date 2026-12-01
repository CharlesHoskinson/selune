///|
/// Pure MoonBit 5-Class Evidence Verdict Aggregator (`selunecraft.live_harness.report.v1`).
///
/// Strictly enforces independent evidence classes matching `schemas/report.schema.json`:
/// - `reducer_injection`
/// - `trusted_chromium_input`
/// - `physical_host_input`
/// - `in_page_audio_meter`
/// - `host_pipewire_pcm`
///
/// A CI exit 0 NEVER closes host claims (`host_claim_closed == false`).

///|
pub struct EvidenceSubgate {
  status : String
  detail : String
}

///|
pub struct EvidenceClass {
  status : String
  scope : String
  reason : String
  subgates : Map[String, EvidenceSubgate]
}

///|
pub struct VerdictSummary {
  profile : String
  audio_mode : String
  physical_check_requested : Bool
  overall_verdict : String
  host_claim_closed : Bool
  exit_code : Int
  applicable_gates : Array[String]
  failing_gates : Array[String]
  open_gates : Array[String]
  evidence_classes : Map[String, EvidenceClass]
}

///|
fn json_obj(v : Json) -> Map[String, Json]? {
  match v {
    Object(m) => Some(m)
    _ => None
  }
}

///|
fn json_bool_or(m : Map[String, Json], key : String, fallback : Bool) -> Bool {
  match m.get(key) {
    Some(True) => true
    Some(False) => false
    _ => fallback
  }
}

///|
fn json_str_or(m : Map[String, Json], key : String, fallback : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => fallback
  }
}

///|
fn parse_json_obj(raw : String) -> Map[String, Json]? {
  if raw.trim().length() == 0 {
    return None
  }
  let parsed : Json? = try Some(@json.parse(raw)) catch { _ => None }
  match parsed {
    Some(v) => json_obj(v)
    None => None
  }
}

///|
/// Evaluate the 5 independent evidence classes and fail-closed overall verdict.
pub fn evaluate_verdict(
  profile : String,
  audio_mode : String,
  physical_check : Bool,
  skip_endurance : Bool,
  preflight_raw : String,
  faults_raw : String,
  endurance_raw : String,
  pcm_1024_raw : String,
  pcm_2048_raw : String,
  pcm_speaker_raw : String,
  physical_raw : String,
) -> VerdictSummary {
  let faults_obj = parse_json_obj(faults_raw)
  let preflight_obj = parse_json_obj(preflight_raw)
  let endurance_obj = parse_json_obj(endurance_raw)
  let pcm_1024_obj = parse_json_obj(pcm_1024_raw)
  let pcm_2048_obj = parse_json_obj(pcm_2048_raw)
  let pcm_speaker_obj = parse_json_obj(pcm_speaker_raw)
  let physical_obj = parse_json_obj(physical_raw)
  let is_ci = profile == "ci" || profile == "faults_only"

  // 1. reducer_injection (fault_suite.mjs F1-F9 matrix)
  let red_sub : Map[String, EvidenceSubgate] = Map([])
  let red_class : EvidenceClass = match faults_obj {
    None => {
      red_sub.set("f1_f9_matrix", {
        status: "FAIL",
        detail: "fault_suite.mjs result JSON is missing or malformed",
      })
      {
        status: "FAIL",
        scope: "fault_suite_cdp",
        reason: "fault_suite.mjs result JSON is missing or malformed",
        subgates: red_sub,
      }
    }
    Some(fm) => {
      let ok = json_bool_or(fm, "passed", false)
      let st = if ok { "PASS" } else { "FAIL" }
      let det = if ok {
        "F1-F9 deterministic fault matrix passed"
      } else {
        json_str_or(fm, "error", "one or more F1-F9 fault scenarios failed")
      }
      red_sub.set("f1_f9_matrix", { status: st, detail: det })
      { status: st, scope: "fault_suite_cdp", reason: det, subgates: red_sub }
    }
  }

  // 2. trusted_chromium_input
  let inp_sub : Map[String, EvidenceSubgate] = Map([])
  let inp_fault_ok = match faults_obj {
    Some(fm) => json_bool_or(fm, "passed", false)
    None => false
  }
  inp_sub.set("cdp_fault_input", {
    status: if inp_fault_ok { "PASS" } else { "FAIL" },
    detail: if inp_fault_ok {
      "trusted CDP input scenarios passed"
    } else {
      "trusted CDP input scenarios failed or missing"
    },
  })
  let mut inp_status = if inp_fault_ok { "PASS" } else { "FAIL" }
  let mut inp_reason = if inp_fault_ok {
    "trusted Chromium input verified"
  } else {
    "trusted Chromium input failed"
  }
  if is_ci || skip_endurance {
    inp_sub.set("wayland_gpu_endurance", {
      status: "UNSUPPORTED_ENV",
      detail: "headed Wayland pointer-lock & GPU frame pacing skipped in CI/faults-only mode",
    })
  } else {
    match endurance_obj {
      Some(em) => {
        let eok = json_bool_or(em, "passed", false)
        inp_sub.set("wayland_gpu_endurance", {
          status: if eok { "PASS" } else { "FAIL" },
          detail: if eok {
            "headed GPU endurance passed"
          } else {
            json_str_or(em, "error", "headed GPU endurance failed")
          },
        })
        if !eok {
          inp_status = "FAIL"
          inp_reason = "headed Wayland/GPU endurance failed"
        }
      }
      None => {
        inp_sub.set("wayland_gpu_endurance", {
          status: "FAIL",
          detail: "endurance result JSON missing in host mode",
        })
        inp_status = "FAIL"
        inp_reason = "endurance result JSON missing in host mode"
      }
    }
  }
  let inp_class : EvidenceClass = {
    status: inp_status,
    scope: if is_ci { "headless_cdp_only" } else { "headed_wayland_cdp" },
    reason: inp_reason,
    subgates: inp_sub,
  }

  // 3. physical_host_input
  let phys_sub : Map[String, EvidenceSubgate] = Map([])
  let phys_class : EvidenceClass = if !physical_check {
    phys_sub.set("physical_touchpad_mouse", {
      status: "OPEN_HOST_REQUIRED",
      detail: "run with --physical-check on target host to close physical input claim",
    })
    {
      status: "OPEN_HOST_REQUIRED",
      scope: "physical_hardware_required",
      reason: "physical touchpad/mouse comparison not requested",
      subgates: phys_sub,
    }
  } else {
    match physical_obj {
      Some(pm) => {
        let pok = json_bool_or(pm, "passed", false)
        let st = if pok { "PASS" } else { "FAIL" }
        let det = if pok {
          "physical touchpad vs mouse comparison passed"
        } else {
          json_str_or(pm, "error", "physical input comparison failed")
        }
        phys_sub.set("physical_touchpad_mouse", { status: st, detail: det })
        {
          status: st,
          scope: "physical_host_input",
          reason: det,
          subgates: phys_sub,
        }
      }
      None => {
        phys_sub.set("physical_touchpad_mouse", {
          status: "FAIL",
          detail: "physical check requested but result JSON missing",
        })
        {
          status: "FAIL",
          scope: "physical_host_input",
          reason: "physical check requested but result JSON missing",
          subgates: phys_sub,
        }
      }
    }
  }

  // 4. in_page_audio_meter
  let meter_sub : Map[String, EvidenceSubgate] = Map([])
  let meter_ok = match faults_obj {
    Some(fm) => json_bool_or(fm, "passed", false)
    None => false
  }
  let mut meter_st = if meter_ok { "PASS" } else { "FAIL" }
  let mut meter_reason = if meter_ok {
    "in-page audio autoplay/meter controls passed"
  } else {
    "in-page audio autoplay/meter controls failed or missing"
  }
  meter_sub.set("fault_audio_gates", {
    status: meter_st,
    detail: meter_reason,
  })
  match preflight_obj {
    Some(pf) =>
      if !json_bool_or(pf, "preflight_ok", true) {
        meter_sub.set("static_csp_preflight", {
          status: "FAIL",
          detail: "host preflight reported errors",
        })
        meter_st = "FAIL"
        meter_reason = "preflight failed"
      }
    None => ()
  }
  let meter_class : EvidenceClass = {
    status: meter_st,
    scope: if is_ci { "headless_in_page_meter" } else { "headed_in_page_meter" },
    reason: meter_reason,
    subgates: meter_sub,
  }

  // 5. host_pipewire_pcm
  let pcm_sub : Map[String, EvidenceSubgate] = Map([])
  let pcm_class : EvidenceClass = if is_ci ||
    skip_endurance ||
    audio_mode == "none" {
    pcm_sub.set("pipewire_pcm_capture", {
      status: "UNSUPPORTED_ENV",
      detail: "host PipeWire 48 kHz PCM capture does not run in CI/faults-only mode",
    })
    {
      status: "UNSUPPORTED_ENV",
      scope: "host_pipewire_required",
      reason: "CI/faults-only mode never closes host PipeWire PCM claims",
      subgates: pcm_sub,
    }
  } else {
    let ok1024 = match pcm_1024_obj {
      Some(m) => json_bool_or(m, "passed", false)
      None => false
    }
    let ok2048 = match pcm_2048_obj {
      Some(m) => json_bool_or(m, "passed", false)
      None => false
    }
    pcm_sub.set("virtual_sink_1024", {
      status: if ok1024 { "PASS" } else { "FAIL" },
      detail: if ok1024 {
        "48 kHz / 1024 quantum PCM DSP gates passed"
      } else {
        "48 kHz / 1024 quantum PCM DSP gates failed or missing"
      },
    })
    pcm_sub.set("virtual_sink_2048", {
      status: if ok2048 { "PASS" } else { "FAIL" },
      detail: if ok2048 {
        "48 kHz / 2048 quantum PCM DSP gates passed"
      } else {
        "48 kHz / 2048 quantum PCM DSP gates failed or missing"
      },
    })
    let mut all_pcm_ok = ok1024 && ok2048
    if audio_mode == "live-speaker-monitor" {
      let ok_spk = match pcm_speaker_obj {
        Some(m) => json_bool_or(m, "passed", false)
        None => false
      }
      pcm_sub.set("live_speaker_monitor", {
        status: if ok_spk { "PASS" } else { "FAIL" },
        detail: if ok_spk {
          "live speaker monitor PCM DSP gates passed"
        } else {
          "live speaker monitor PCM DSP gates failed or missing"
        },
      })
      all_pcm_ok = all_pcm_ok && ok_spk
    }
    {
      status: if all_pcm_ok { "PASS" } else { "FAIL" },
      scope: "host_pipewire_pcm_" + audio_mode,
      reason: if all_pcm_ok {
        "host PipeWire PCM DSP verification passed"
      } else {
        "one or more host PipeWire PCM DSP gates failed"
      },
      subgates: pcm_sub,
    }
  }

  let classes : Map[String, EvidenceClass] = Map([])
  classes.set("reducer_injection", red_class)
  classes.set("trusted_chromium_input", inp_class)
  classes.set("physical_host_input", phys_class)
  classes.set("in_page_audio_meter", meter_class)
  classes.set("host_pipewire_pcm", pcm_class)

  let applicable : Array[String] = if profile == "host_full_release" {
    [
      "reducer_injection", "trusted_chromium_input", "physical_host_input", "in_page_audio_meter",
      "host_pipewire_pcm",
    ]
  } else if profile == "host_virtual_sink" {
    let arr = [
      "reducer_injection", "trusted_chromium_input", "in_page_audio_meter",
    ]
    if !skip_endurance {
      arr.push("host_pipewire_pcm")
    }
    if physical_check {
      arr.push("physical_host_input")
    }
    arr
  } else {
    ["reducer_injection", "trusted_chromium_input", "in_page_audio_meter"]
  }

  let failing : Array[String] = []
  let open : Array[String] = []
  for name in applicable {
    match classes.get(name) {
      Some(c) => if c.status != "PASS" { failing.push(name) }
      None => failing.push(name)
    }
  }
  for name in [
    "reducer_injection", "trusted_chromium_input", "physical_host_input", "in_page_audio_meter",
    "host_pipewire_pcm",
  ] {
    match classes.get(name) {
      Some(c) =>
        if c.status == "OPEN_HOST_REQUIRED" || c.status == "UNSUPPORTED_ENV" {
          open.push(name)
        }
      None => ()
    }
  }
  let overall_pass = failing.length() == 0
  let host_closed = profile == "host_full_release" &&
    overall_pass &&
    open.length() == 0
  {
    profile,
    audio_mode,
    physical_check_requested: physical_check,
    overall_verdict: if overall_pass { "PASS" } else { "FAIL" },
    host_claim_closed: host_closed,
    exit_code: if overall_pass { 0 } else { 1 },
    applicable_gates: applicable,
    failing_gates: failing,
    open_gates: open,
    evidence_classes: classes,
  }
}

///|
fn subgate_to_json(sg : EvidenceSubgate) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("status", Json::string(sg.status))
  obj.set("detail", Json::string(sg.detail))
  Json::object(obj)
}

///|
fn class_to_json(c : EvidenceClass) -> Json {
  let sub : Map[String, Json] = Map([])
  for k, v in c.subgates {
    sub.set(k, subgate_to_json(v))
  }
  let obj : Map[String, Json] = Map([])
  obj.set("status", Json::string(c.status))
  obj.set("scope", Json::string(c.scope))
  obj.set("reason", Json::string(c.reason))
  obj.set("subgates", Json::object(sub))
  Json::object(obj)
}

///|
pub fn verdict_to_report_json(
  v : VerdictSummary,
  run_id : String,
  timestamp_utc : String,
  site_root : String,
  memory_capped : Bool,
  preflight_raw : String,
  faults_raw : String,
  endurance_raw : String,
  pcm_1024_raw : String,
  pcm_2048_raw : String,
  pcm_speaker_raw : String,
  physical_raw : String,
) -> String {
  let root : Map[String, Json] = Map([])
  root.set("schema_version", Json::string("selunecraft.live_harness.report.v1"))
  root.set("run_id", Json::string(run_id))
  root.set("timestamp_utc", Json::string(timestamp_utc))
  root.set("profile", Json::string(v.profile))
  root.set("audio_mode", Json::string(v.audio_mode))
  root.set(
    "physical_check_requested",
    Json::boolean(v.physical_check_requested),
  )
  root.set("overall_verdict", Json::string(v.overall_verdict))
  root.set("host_claim_closed", Json::boolean(v.host_claim_closed))
  root.set("exit_code", Json::number(v.exit_code.to_double()))
  root.set(
    "applicable_gates",
    Json::array(v.applicable_gates.map(fn(s) { Json::string(s) })),
  )
  root.set(
    "failing_gates",
    Json::array(v.failing_gates.map(fn(s) { Json::string(s) })),
  )
  root.set(
    "open_gates",
    Json::array(v.open_gates.map(fn(s) { Json::string(s) })),
  )
  let ev_obj : Map[String, Json] = Map([])
  for k, c in v.evidence_classes {
    ev_obj.set(k, class_to_json(c))
  }
  root.set("evidence_classes", Json::object(ev_obj))

  // Digests & environment populated from preflight JSON when available
  let pf_obj = parse_json_obj(preflight_raw)
  let digests : Map[String, Json] = Map([])
  digests.set("site_root", Json::string(site_root))
  digests.set("bundle_digests", Json::object(Map([])))
  digests.set("asset_digests", Json::object(Map([])))
  digests.set("tool_versions", Json::object(Map([])))
  digests.set("chromium_stale_running_detected", Json::boolean(false))
  let env : Map[String, Json] = Map([])
  env.set("compositor", Json::string("unknown"))
  env.set("backend", Json::string("unknown"))
  env.set("memory_capped", Json::boolean(memory_capped))
  env.set("pipewire_settings", Json::object(Map([])))
  env.set("preflight_warnings", Json::array([]))
  match pf_obj {
    Some(pf) => {
      match pf.get("git_head") {
        Some(h) => digests.set("git_head", h)
        None => ()
      }
      match pf.get("git_dirty") {
        Some(d) => digests.set("git_dirty", d)
        None => ()
      }
      match pf.get("tool_versions") {
        Some(tv) => digests.set("tool_versions", tv)
        None => ()
      }
      match pf.get("artifacts") {
        Some(Object(art)) => {
          match art.get("bundle_digests") {
            Some(bd) => digests.set("bundle_digests", bd)
            None => ()
          }
          match art.get("asset_digests") {
            Some(ad) => digests.set("asset_digests", ad)
            None => ()
          }
        }
        _ => ()
      }
      match pf.get("host") {
        Some(Object(h)) => {
          match h.get("hostname") {
            Some(x) => env.set("hostname", x)
            None => ()
          }
          match h.get("kernel") {
            Some(x) => env.set("kernel", x)
            None => ()
          }
          match h.get("arch") {
            Some(x) => env.set("arch", x)
            None => ()
          }
          match h.get("compositor") {
            Some(x) => env.set("compositor", x)
            None => ()
          }
          match h.get("xdg_session_type") {
            Some(x) => env.set("backend", x)
            None => ()
          }
        }
        _ => ()
      }
      match pf.get("warnings") {
        Some(w) => env.set("preflight_warnings", w)
        None => ()
      }
    }
    None => ()
  }
  root.set("digests", Json::object(digests))
  root.set("environment", Json::object(env))

  let layers : Map[String, Json] = Map([])
  fn opt_layer(raw : String) -> Json {
    match parse_json_obj(raw) {
      Some(m) => Json::object(m)
      None => Json::null()
    }
  }
  layers.set("preflight", opt_layer(preflight_raw))
  layers.set("pcm_1024", opt_layer(pcm_1024_raw))
  layers.set("pcm_2048", opt_layer(pcm_2048_raw))
  layers.set("pcm_speaker_monitor", opt_layer(pcm_speaker_raw))
  layers.set("endurance_60s", opt_layer(endurance_raw))
  layers.set("fault_matrix", opt_layer(faults_raw))
  layers.set("physical_check", opt_layer(physical_raw))
  root.set("layer_results", Json::object(layers))

  let thresh : Map[String, Json] = Map([])
  thresh.set("dropout_threshold_dbfs", Json::number(-55.0))
  thresh.set("max_dropout_ms", Json::number(40.0))
  thresh.set("min_zero_fill_run_frames", Json::number(64.0))
  thresh.set("min_headroom_margin_db", Json::number(1.0))
  thresh.set("min_sfx_crest_steps_db", Json::number(3.0))
  thresh.set("min_sfx_crest_combat_db", Json::number(3.5))
  root.set("thresholds", Json::object(thresh))

  Json::object(root).stringify(indent=2) + "\n"
}
