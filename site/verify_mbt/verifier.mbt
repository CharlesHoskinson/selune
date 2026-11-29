///|
/// Pure MoonBit verification domain logic for the Selûne Documentation Site (`site/`).
/// Evaluates HTTP asset probes, local-origin isolation, WCAG contrast ratios,
/// responsive 1280/768/375 viewport overflow, and Chromium audit JSON telemetry
/// using the formally verified gate kernel in `selune/site_verify/proofs`.

///|
pub let doc_pages : Array[String] = [
  "index.html",
  "tools.html",
  "architecture.html",
  "verification.html",
  "mars.html",
  "selunecraft.html",
]

///|
pub let js_modules : Array[String] = [
  "js/site.js",
  "data/catalog.js",
  "play/atlas.js",
  "play/audio.js",
  "play/webgl.js",
  "play/main.js",
  "play/selunecraft_mbt.mjs",
]

///|
pub let required_assets : Array[String] = [
  "index.html",
  "tools.html",
  "architecture.html",
  "verification.html",
  "mars.html",
  "selunecraft.html",
  "selunecraft-launcher.html",
  "css/site.css",
  "js/site.js",
  "data/catalog.js",
  "assets/01-selune-hero-emblem.png",
  "assets/02-selune-constellation-architecture.png",
  "assets/03-selune-lunar-cell-lifecycle.png",
  "assets/04-selune-design-system-sheet.png",
  "assets/five-pillars-01-five-pillars-intersection.png",
  "assets/five-pillars-02-change-lifecycle-architecture.png",
  "assets/five-pillars-03-assurance-and-identity-prism.png",
  "assets/five-pillars-04-trust-boundary-matrix.png",
  "assets/selunecraft-logo.png",
  "assets/selunecraft-icon.png",
  "play/index.html",
  "play/selunecraft_mbt.mjs",
]

///|
#derive(Eq, Debug)
pub struct GateSummary {
  passed : Bool
  pages_checked : Int
  assets_checked : Int
  console_errors : Int
  page_errors : Int
  http_errors : Int
  external_requests : Int
  failed_requests : Int
  overflow_count : Int
  failures : Array[String]
}

///|
/// Return true if a URL is strictly allowed under zero-external-network isolation:
/// `data:`, `blob:`, `about:` schemes, or HTTP(S) targeting `allowed_origin`.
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
/// Parse up to three decimal integer RGB channels from a CSS `rgb(r, g, b)` or `rgba(...)` string.
pub fn parse_css_rgb(css : String) -> (Int, Int, Int) {
  let nums : Array[Int] = []
  let mut in_num = false
  let mut cur = 0
  for ch in css {
    if ch >= '0' && ch <= '9' {
      in_num = true
      cur = cur * 10 + (ch.to_int() - '0'.to_int())
    } else if in_num {
      nums.push(cur)
      cur = 0
      in_num = false
      if nums.length() == 3 {
        break
      }
    }
  }
  if in_num && nums.length() < 3 {
    nums.push(cur)
  }
  if nums.length() >= 3 {
    (nums[0], nums[1], nums[2])
  } else {
    (0, 0, 0)
  }
}

///|
fn srgb_channel(v : Int) -> Double {
  let clamped = if v < 0 { 0 } else if v > 255 { 255 } else { v }
  let x = clamped.to_double() / 255.0
  if x <= 0.03928 {
    x / 12.92
  } else {
    @math.pow((x + 0.055) / 1.055, 2.4)
  }
}

///|
/// WCAG 2.1 relative luminance for an 8-bit sRGB triple.
pub fn relative_luminance(rgb : (Int, Int, Int)) -> Double {
  let (r, g, b) = rgb
  0.2126 * srgb_channel(r) + 0.7152 * srgb_channel(g) + 0.0722 * srgb_channel(b)
}

///|
/// WCAG 2.1 contrast ratio between two CSS `rgb(...)` strings, rounded to 2 decimal places.
pub fn wcag_contrast_ratio(c1 : String, c2 : String) -> Double {
  let l1 = relative_luminance(parse_css_rgb(c1))
  let l2 = relative_luminance(parse_css_rgb(c2))
  let hi = if l1 >= l2 { l1 } else { l2 }
  let lo = if l1 <= l2 { l1 } else { l2 }
  let raw = (hi + 0.05) / (lo + 0.05)
  (raw * 100.0).round() / 100.0
}

///|
/// Classify an HTTP status safely via the proved kernel (out-of-range statuses treated as errors).
pub fn status_is_ok_asset(status : Int, body_bytes : Int) -> Bool {
  if status < 100 || status > 599 {
    return false
  }
  @proofs.is_http_ok(status) && body_bytes > 0
}

///|
/// Return true when an HTTP response status represents an error (`>= 400` or invalid).
pub fn status_is_error(status : Int) -> Bool {
  if status < 100 || status > 599 {
    return true
  }
  @proofs.is_http_error(status)
}

///|
/// Safe wrapper around proved `has_horizontal_overflow` guarding non-negative widths.
pub fn viewport_overflows(scroll_w : Int, client_w : Int) -> Bool {
  if scroll_w < 0 || client_w < 0 || client_w > 100000 {
    return true
  }
  @proofs.has_horizontal_overflow(scroll_w, client_w)
}

///|
fn json_int(obj : Map[String, Json], key : String, default_val : Int) -> Int {
  match obj.get(key) {
    Some(Number(n, ..)) => n.to_int()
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
/// Expected JSON: `[{"path": "...", "status": 200, "bytes": 1234, "error": ""}]`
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
            } else if !status_is_ok_asset(status, bytes) {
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
/// Evaluate raw Playwright telemetry JSON for `site/` using the formally proved gate kernel.
pub fn evaluate_site_audit(
  raw_json : String,
  allowed_origin : String,
  assets_checked : Int,
) -> GateSummary {
  let failures : Array[String] = []
  let parsed = @json.parse(raw_json) catch {
    err => {
      failures.push("Failed to parse Playwright audit JSON: \{err}")
      return {
        passed: false,
        pages_checked: 0,
        assets_checked,
        console_errors: 0,
        page_errors: 0,
        http_errors: 0,
        external_requests: 0,
        failed_requests: 0,
        overflow_count: 0,
        failures,
      }
    }
  }
  let root = match parsed {
    Object(o) => o
    _ => {
      failures.push("Playwright audit output is not a JSON object")
      return {
        passed: false,
        pages_checked: 0,
        assets_checked,
        console_errors: 0,
        page_errors: 0,
        http_errors: 0,
        external_requests: 0,
        failed_requests: 0,
        overflow_count: 0,
        failures,
      }
    }
  }
  let fatal = json_str(root, "fatal_error", "")
  if fatal != "" {
    failures.push("Browser harness error: \{fatal}")
    return {
      passed: false,
      pages_checked: 0,
      assets_checked,
      console_errors: 0,
      page_errors: 0,
      http_errors: 0,
      external_requests: 0,
      failed_requests: 0,
      overflow_count: 0,
      failures,
    }
  }

  let mut console_errs = 0
  let mut page_errs = 0
  let mut http_errs = 0
  let mut external_reqs = 0
  let mut failed_reqs = 0
  let mut overflow_count = 0
  let mut pages_checked = 0

  // 1. Inspect every page telemetry record
  match root.get("pages") {
    Some(Array(pages)) => {
      pages_checked = pages.length()
      for p in pages {
        match p {
          Object(po) => {
            let rel = json_str(po, "page", "<unknown>")
            let c_list = json_str_array(po, "console_errors")
            let p_list = json_str_array(po, "page_errors")
            let f_list = json_str_array(po, "request_failures")
            console_errs = console_errs + c_list.length()
            page_errs = page_errs + p_list.length()
            failed_reqs = failed_reqs + f_list.length()
            for e in c_list {
              failures.push("[\{rel}] console.error: \{e}")
            }
            for e in p_list {
              failures.push("[\{rel}] pageerror: \{e}")
            }
            for e in f_list {
              failures.push("[\{rel}] requestfailed: \{e}")
            }

            // Classify HTTP response statuses through proved kernel
            match po.get("responses") {
              Some(Array(resps)) =>
                for r in resps {
                  match r {
                    Object(ro) => {
                      let st = json_int(ro, "status", 0)
                      let url = json_str(ro, "url", "")
                      if status_is_error(st) {
                        http_errs = http_errs + 1
                        failures.push("[\{rel}] HTTP \{st}: \{url}")
                      }
                    }
                    _ => ()
                  }
                }
              _ => ()
            }

            // Verify zero external requests
            let req_urls = json_str_array(po, "request_urls")
            for u in req_urls {
              if !is_allowed_local_url(u, allowed_origin) {
                external_reqs = external_reqs + 1
                failures.push("[\{rel}] external request blocked: \{u}")
              }
            }

            // Verify responsive viewports (1280 / 768 / 375)
            match po.get("viewports") {
              Some(Array(vps)) =>
                for vp in vps {
                  match vp {
                    Object(vo) => {
                      let label = json_str(vo, "name", "viewport")
                      let sw = json_int(vo, "scrollW", 0)
                      let cw = json_int(vo, "clientW", 0)
                      if viewport_overflows(sw, cw) {
                        overflow_count = overflow_count + 1
                        failures.push(
                          "[\{rel}] \{label} horizontal overflow: scrollW=\{sw} > clientW=\{cw}",
                        )
                      }
                    }
                    _ => ()
                  }
                }
              _ => ()
            }

            // Broken images and local links
            let broken_imgs = json_str_array(po, "broken_imgs")
            for img in broken_imgs {
              failures.push("[\{rel}] broken image: \{img}")
            }
            let broken_links = json_str_array(po, "broken_links")
            for lnk in broken_links {
              failures.push("[\{rel}] broken local link: \{lnk}")
            }

            // Doc-page design system invariants
            if json_bool(po, "is_doc_page", false) {
              let backdrop = json_str(po, "header_backdrop", "none")
              if backdrop != "" && backdrop != "none" {
                failures.push(
                  "[\{rel}] opaque header violated (backdrop-filter=\{backdrop})",
                )
              }
              let bad_icons = json_int(po, "bad_icons", 0)
              if bad_icons > 0 {
                failures.push(
                  "[\{rel}] \{bad_icons} SVG icons not normalized to 16x16 1.5px stroke",
                )
              }
              if !json_bool(po, "mobile_header_var_ok", true) {
                failures.push("[\{rel}] mobile --selune-header-h mismatch")
              }
            }
          }
          _ => failures.push("Invalid page telemetry entry")
        }
      }
    }
    _ => failures.push("Missing pages array in Playwright audit JSON")
  }

  // 2. Evaluate WCAG search border contrast in Midnight & Vellum inside MoonBit
  match root.get("contrast") {
    Some(Object(co)) => {
      let mid_border = json_str(co, "midnight_border", "")
      let mid_bg = json_str(co, "midnight_bg", "")
      let vel_border = json_str(co, "vellum_border", "")
      let vel_bg = json_str(co, "vellum_bg", "")
      let mid_cr = wcag_contrast_ratio(mid_border, mid_bg)
      let vel_cr = wcag_contrast_ratio(vel_border, vel_bg)
      if mid_cr < 3.0 || vel_cr < 3.0 {
        failures.push(
          "#site-search border contrast below 3.0:1 (midnight=\{mid_cr}, vellum=\{vel_cr})",
        )
      }
    }
    _ => failures.push("Missing #site-search contrast telemetry")
  }

  // 3. Collect interaction & play check failures reported by the browser checks
  let check_fails = json_str_array(root, "check_failures")
  for cf in check_fails {
    failures.push(cf)
  }

  // Final gate decision through the formally proved `full_site_gate` kernel
  let passed = @proofs.full_site_gate(
    console_errs,
    page_errs,
    http_errs,
    external_reqs,
    failed_reqs,
    overflow_count,
    failures.length(),
  ) && pages_checked >= doc_pages.length()

  {
    passed,
    pages_checked,
    assets_checked,
    console_errors: console_errs,
    page_errors: page_errs,
    http_errors: http_errs,
    external_requests: external_reqs,
    failed_requests: failed_reqs,
    overflow_count,
    failures,
  }
}

///|
/// Encode a string array as a compact JSON array for passing into JS FFI.
pub fn encode_string_array_json(items : Array[String]) -> String {
  let arr : Array[Json] = []
  for s in items {
    arr.push(Json::string(s))
  }
  Json::array(arr).stringify()
}
