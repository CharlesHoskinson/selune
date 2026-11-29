///|
/// Pure MoonBit verification domain logic for the MARS 1.0 3D Orrery Website (`mars-site/`).
/// Independently computes canonical DrWatt/MARS EARS UTF-8 SHA-256 digests in MoonBit,
/// validates HTTP 200 local assets, zero-external-network isolation, WebGL2 canvas pixel
/// variance & Midnight->Vellum clear-color luminance shift, responsive 1280/768/375
/// viewports, and interactive stage/grammar/dataset/inspector/fallback controls.

///|
pub let expected_hero_title : String = "Trace Requirements to Machine-Checked Proofs with MARS 1.0"

///|
pub let expected_esc001_digest : String = "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"

///|
pub let expected_sel005_digest : String = "sha256-ears-utf8-v1:4de0acdf21343b3880428661d06943a6f094c6a54367ae5fa2ece910fdf6ccc7"

///|
pub let js_modules : Array[String] = [
  "data/mars-data.js",
  "data/mars-story.js",
  "data/mars-bindings.js",
  "js/mars-audit.js",
  "js/mars-evidence.js",
  "js/mars-permalink.js",
  "js/mars-scene.js",
  "js/mars-ui.js",
]

///|
pub let required_assets : Array[String] = [
  "index.html",
  "data/source/token_escrow.graph.json",
  "data/source/selune_commit_queue.graph.json",
  "data/source/token_escrow.audit.json",
  "data/source/selune_commit_queue.audit.json",
  "css/tokens.css",
  "css/mars-site.css",
  "data/mars-data.js",
  "data/mars-story.js",
  "data/mars-bindings.js",
  "js/mars-audit.js",
  "js/mars-evidence.js",
  "js/mars-permalink.js",
  "js/mars-scene.js",
  "js/mars-ui.js",
  "vendor/three.module.min.js",
  "vendor/fonts/cinzel-latin-500-normal.woff2",
  "vendor/fonts/cinzel-latin-600-normal.woff2",
  "vendor/fonts/inter-latin-400-normal.woff2",
  "vendor/fonts/inter-latin-500-normal.woff2",
  "vendor/fonts/inter-latin-600-normal.woff2",
  "vendor/fonts/jetbrains-mono-latin-400-normal.woff2",
  "vendor/fonts/jetbrains-mono-latin-500-normal.woff2",
]

///|
pub let grammar_tab_keys : Array[String] = [
  "module",
  "quint",
  "nonvacuity",
  "ears",
  "openspec",
  "trust",
]

///|
#derive(Eq, Debug)
pub struct MarsGateSummary {
  passed : Bool
  webgl_backend : String
  assets_checked : Int
  console_errors : Int
  page_errors : Int
  http_errors : Int
  request_failures : Int
  external_requests : Int
  overflow_count : Int
  clear_color_lum_delta : Double
  failures : Array[String]
}

///|
/// Canonical DrWatt / MARS 1.0 EARS requirement statement digest computed in pure MoonBit:
/// `"sha256-ears-utf8-v1:" + hex(sha256("drwatt:requirement-statement:v1\0" || utf8(statement)))`.
pub fn mars_ears_digest(statement : String) -> String {
  let prefix = @utf8.encode("drwatt:requirement-statement:v1")
  let body = @utf8.encode(statement)
  let buf : Array[Byte] = Array::make(prefix.length() + 1 + body.length(), b'\x00')
  for i in 0..<prefix.length() {
    buf[i] = prefix[i]
  }
  buf[prefix.length()] = b'\x00'
  for j in 0..<body.length() {
    buf[prefix.length() + 1 + j] = body[j]
  }
  let digest = @crypto.sha256(Bytes::from_array(buf))
  "sha256-ears-utf8-v1:" + @crypto.bytes_to_hex_string(digest)
}

///|
/// Return true if a URL is strictly allowed under local-only network isolation.
pub fn is_allowed_local_url(url : String, allowed_origin : String) -> Bool {
  if url.has_prefix("data:") ||
    url.has_prefix("blob:") ||
    url.has_prefix("about:") {
    return true
  }
  if url == allowed_origin {
    return true
  }
  url.has_prefix(allowed_origin + "/") ||
  url.has_prefix(allowed_origin + "?") ||
  url.has_prefix(allowed_origin + "#")
}

///|
/// True when a viewport exhibits horizontal overflow beyond 1px subpixel tolerance.
pub fn has_horizontal_overflow(scroll_w : Int, client_w : Int) -> Bool {
  if scroll_w < 0 || client_w < 0 {
    return true
  }
  scroll_w > client_w + 1
}

///|
/// Validate WebGL2 canvas pixel statistics (non-blank Midnight & Vellum renders
/// plus clear-color luminance shift >= 0.50 from dark Midnight to bright Vellum).
pub fn canvas_pixels_valid(
  mid_std_lum : Double,
  mid_distinct : Int,
  mid_corner_lum : Double,
  vel_std_lum : Double,
  vel_distinct : Int,
  vel_corner_lum : Double,
) -> (Bool, Double, Array[String]) {
  let errs : Array[String] = []
  let delta = ((vel_corner_lum - mid_corner_lum) * 10000.0).round() / 10000.0
  if mid_std_lum < 6.0 || mid_distinct < 12 {
    errs.push(
      "Midnight WebGL canvas appears blank (std_lum=\{mid_std_lum}, distinct=\{mid_distinct})",
    )
  }
  if vel_std_lum < 6.0 || vel_distinct < 12 {
    errs.push(
      "Vellum WebGL canvas appears blank (std_lum=\{vel_std_lum}, distinct=\{vel_distinct})",
    )
  }
  if delta < 0.5 {
    errs.push(
      "Scene clear color did not shift from dark Midnight to bright Vellum (delta=\{delta})",
    )
  }
  (errs.is_empty(), delta, errs)
}

///|
fn json_int(obj : Map[String, Json], key : String, default_val : Int) -> Int {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => default_val
  }
}

///|
fn json_double(
  obj : Map[String, Json],
  key : String,
  default_val : Double,
) -> Double {
  match obj.get(key) {
    Some(Number(n, ..)) => n
    _ => default_val
  }
}

///|
fn json_str(
  obj : Map[String, Json],
  key : String,
  default_val : String,
) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => default_val
  }
}

///|
fn json_bool(
  obj : Map[String, Json],
  key : String,
  default_val : Bool,
) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => default_val
  }
}

///|
fn json_str_array(obj : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match obj.get(key) {
    Some(Array(items)) =>
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
/// Evaluate raw HTTP asset probe JSON returned by Node HTTP client.
pub fn evaluate_asset_probes(raw_json : String) -> (Int, Array[String]) {
  let failures : Array[String] = []
  let parsed = @json.parse(raw_json) catch {
    err => {
      failures.push("Failed to parse asset probe JSON: \{err}")
      return (0, failures)
    }
  }
  match parsed {
    Array(items) => {
      for item in items {
        match item {
          Object(o) => {
            let path = json_str(o, "path", "<unknown>")
            let status = json_int(o, "status", 0)
            let bytes = json_int(o, "bytes", 0)
            let err = json_str(o, "error", "")
            if err != "" {
              failures.push("Asset \{path} request failed: \{err}")
            } else if status < 200 || status >= 300 || bytes <= 0 {
              failures.push(
                "Asset \{path} failed HTTP 200 non-empty check (status=\{status}, bytes=\{bytes})",
              )
            }
          }
          _ => failures.push("Invalid asset probe entry")
        }
      }
      (items.length(), failures)
    }
    _ => {
      failures.push("Asset probe response is not a JSON array")
      (0, failures)
    }
  }
}

///|
/// Evaluate complete Playwright + WebGL2 audit telemetry JSON for `mars-site/`.
pub fn evaluate_mars_audit(
  raw_json : String,
  allowed_origin : String,
  assets_checked : Int,
) -> MarsGateSummary {
  let failures : Array[String] = []
  let parsed = @json.parse(raw_json) catch {
    err => {
      failures.push("Failed to parse MARS Playwright audit JSON: \{err}")
      return {
        passed: false,
        webgl_backend: "",
        assets_checked,
        console_errors: 0,
        page_errors: 0,
        http_errors: 0,
        request_failures: 0,
        external_requests: 0,
        overflow_count: 0,
        clear_color_lum_delta: 0.0,
        failures,
      }
    }
  }
  let root = match parsed {
    Object(o) => o
    _ => {
      failures.push("MARS Playwright audit output is not a JSON object")
      return {
        passed: false,
        webgl_backend: "",
        assets_checked,
        console_errors: 0,
        page_errors: 0,
        http_errors: 0,
        request_failures: 0,
        external_requests: 0,
        overflow_count: 0,
        clear_color_lum_delta: 0.0,
        failures,
      }
    }
  }
  let fatal = json_str(root, "fatal_error", "")
  if fatal != "" {
    failures.push("Browser harness error: \{fatal}")
    return {
      passed: false,
      webgl_backend: "",
      assets_checked,
      console_errors: 0,
      page_errors: 0,
      http_errors: 0,
      request_failures: 0,
      external_requests: 0,
      overflow_count: 0,
      clear_color_lum_delta: 0.0,
      failures,
    }
  }

  let webgl_backend = json_str(root, "webgl_backend", "")
  let console_list = json_str_array(root, "console_errors")
  let page_list = json_str_array(root, "page_errors")
  let failed_list = json_str_array(root, "request_failures")
  let mut http_errs = 0
  let mut external_reqs = 0
  let mut overflow_count = 0

  for e in console_list {
    failures.push("console.error: \{e}")
  }
  for e in page_list {
    failures.push("pageerror: \{e}")
  }
  for e in failed_list {
    failures.push("requestfailed: \{e}")
  }

  match root.get("responses") {
    Some(Array(resps)) =>
      for r in resps {
        match r {
          Object(ro) => {
            let st = json_int(ro, "status", 0)
            let url = json_str(ro, "url", "")
            if st < 100 || st >= 400 {
              http_errs = http_errs + 1
              failures.push("HTTP \{st}: \{url}")
            }
          }
          _ => ()
        }
      }
    _ => ()
  }

  let req_urls = json_str_array(root, "request_urls")
  for u in req_urls {
    if !is_allowed_local_url(u, allowed_origin) {
      external_reqs = external_reqs + 1
      failures.push("External non-local request blocked: \{u}")
    }
  }

  // Hero title & header
  let hero_title = json_str(root, "hero_title", "")
  if hero_title != expected_hero_title {
    failures.push(
      "Hero title mismatch: got '\{hero_title}', expected '\{expected_hero_title}'",
    )
  }
  let hdr_backdrop = json_str(root, "header_backdrop", "none")
  if !json_bool(root, "header_exists", false) ||
    (hdr_backdrop != "" && hdr_backdrop != "none") {
    failures.push("Header missing or uses backdrop-filter (\{hdr_backdrop})")
  }
  if !json_bool(root, "webgl_active", false) {
    failures.push("WebGL2 Three.js Orrery canvas is not active")
  }

  // Responsive viewports (desktop 1280, tablet 768, mobile 375)
  let mut vp_seen = 0
  match root.get("viewports") {
    Some(Array(vps)) => {
      vp_seen = vps.length()
      for vp in vps {
        match vp {
          Object(vo) => {
            let name = json_str(vo, "name", "viewport")
            let sw = json_int(vo, "scrollW", 0)
            let cw = json_int(vo, "clientW", 0)
            if has_horizontal_overflow(sw, cw) {
              overflow_count = overflow_count + 1
              failures.push(
                "\{name} horizontal overflow: scrollW=\{sw} > clientW=\{cw}",
              )
            }
          }
          _ => ()
        }
      }
    }
    _ => ()
  }
  if vp_seen < 3 {
    failures.push(
      "Expected 3 responsive viewports (1280/768/375), got \{vp_seen}",
    )
  }

  // Canvas pixel variance & Midnight->Vellum clear color luminance shift
  let mut lum_delta = 0.0
  match root.get("canvas_pixels") {
    Some(Object(cp)) => {
      let (ok_px, d, px_errs) = canvas_pixels_valid(
        json_double(cp, "mid_std_lum", 0.0),
        json_int(cp, "mid_distinct", 0),
        json_double(cp, "mid_corner_lum", 0.0),
        json_double(cp, "vel_std_lum", 0.0),
        json_int(cp, "vel_distinct", 0),
        json_double(cp, "vel_corner_lum", 0.0),
      )
      lum_delta = d
      if !ok_px {
        for e in px_errs {
          failures.push(e)
        }
      }
    }
    _ => failures.push("Missing canvas_pixels telemetry")
  }

  // Independent pure-MoonBit SHA-256 verification of WebCrypto stale-source simulator
  match root.get("stale_sim") {
    Some(Object(sim)) => {
      let esc_pinned = json_str(sim, "esc_pinned", "")
      let esc_init = json_str(sim, "esc_init", "")
      let esc_mut_stmt = json_str(sim, "esc_mut_stmt", "")
      let esc_mut_digest = json_str(sim, "esc_mut_digest", "")
      let esc_reset = json_str(sim, "esc_reset", "")
      let expected_mut_esc = mars_ears_digest(esc_mut_stmt)
      if esc_pinned != expected_esc001_digest ||
        esc_init != expected_esc001_digest {
        failures.push(
          "ESC-001 initial digest mismatch (pinned=\{esc_pinned}, init=\{esc_init})",
        )
      }
      if esc_mut_digest != expected_mut_esc ||
        esc_mut_digest == expected_esc001_digest {
        failures.push(
          "ESC-001 mutated digest failed pure-MoonBit SHA-256 check (got=\{esc_mut_digest}, expected=\{expected_mut_esc})",
        )
      }
      if esc_reset != expected_esc001_digest {
        failures.push("ESC-001 reset digest did not restore pinned digest")
      }

      let sel_init = json_str(sim, "sel_init", "")
      let sel_mut_stmt = json_str(sim, "sel_mut_stmt", "")
      let sel_mut_digest = json_str(sim, "sel_mut_digest", "")
      let expected_mut_sel = mars_ears_digest(sel_mut_stmt)
      if sel_init != expected_sel005_digest {
        failures.push("SEL-005 initial digest mismatch (got=\{sel_init})")
      }
      if sel_mut_digest != expected_mut_sel ||
        sel_mut_digest == expected_sel005_digest {
        failures.push(
          "SEL-005 mutated digest failed pure-MoonBit SHA-256 check (got=\{sel_mut_digest}, expected=\{expected_mut_sel})",
        )
      }
    }
    _ => failures.push("Missing stale_sim telemetry")
  }

  // Interactive check failures from browser harness
  for cf in json_str_array(root, "check_failures") {
    failures.push(cf)
  }

  let passed = console_list.is_empty() &&
    page_list.is_empty() &&
    http_errs == 0 &&
    failed_list.is_empty() &&
    external_reqs == 0 &&
    overflow_count == 0 &&
    failures.is_empty()

  {
    passed,
    webgl_backend,
    assets_checked,
    console_errors: console_list.length(),
    page_errors: page_list.length(),
    http_errors: http_errs,
    request_failures: failed_list.length(),
    external_requests: external_reqs,
    overflow_count,
    clear_color_lum_delta: lum_delta,
    failures,
  }
}

///|
pub fn encode_string_array_json(items : Array[String]) -> String {
  let arr : Array[Json] = []
  for s in items {
    arr.push(Json::string(s))
  }
  Json::array(arr).stringify()
}
