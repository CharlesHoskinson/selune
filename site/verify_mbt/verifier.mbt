///|
/// Pure MoonBit verification domain logic for the Selûne Documentation Site (`site/`).
/// Loads declarative `site-manifest.json` (with built-in fallback if absent and strict
/// schema validation when present), resolves auto-discovered interactive lab pages, and
/// evaluates HTTP asset probes, local-origin isolation, WCAG contrast ratios, responsive
/// 1280/768/375 viewport overflow, and Chromium audit JSON telemetry using the formally
/// verified gate kernel in `selune/site_verify/proofs`.

///|
pub let manifest_filename : String = "site-manifest.json"

///|
pub let default_lab_min_contrast : Double = 4.5

///|
pub let doc_pages : Array[String] = [
  "index.html", "tools.html", "architecture.html", "verification.html", "mars.html",
  "selunecraft.html",
]

///|
pub let js_modules : Array[String] = [
  "js/site.js", "data/catalog.js", "play/selunecraft_app_mbt.mjs", "play/selunecraft_worker_mbt.mjs",
  "play/selunecraft_loader_v3.mjs", "play/selune_wasm_gc_bridge_v3.mjs", "play/selunecraft_mbt.mjs",
]

///|
pub let retired_play_js_files : Array[String] = [
  "play/atlas.js", "play/audio.js", "play/webgl.js", "play/main.js", "play/ui.js",
  "play/opfs_regions.js", "play/gen_worker.js",
]

///|
/// Return any retired hand-written SelûneCraft JS paths present in `entries`.
pub fn find_retired_play_js(entries : Array[String]) -> Array[String] {
  let hits : Array[String] = []
  for item in entries {
    if contains_str(retired_play_js_files, item) && !contains_str(hits, item) {
      hits.push(item)
    }
  }
  hits
}

///|
pub let required_assets : Array[String] = [
  "index.html", "tools.html", "architecture.html", "verification.html", "mars.html",
  "selunecraft.html", "selunecraft-launcher.html", "css/site.css", "js/site.js",
  "data/catalog.js", "assets/01-selune-hero-emblem.png", "assets/02-selune-constellation-architecture.png",
  "assets/03-selune-lunar-cell-lifecycle.png", "assets/04-selune-design-system-sheet.png",
  "assets/five-pillars-01-five-pillars-intersection.png", "assets/five-pillars-02-change-lifecycle-architecture.png",
  "assets/five-pillars-03-assurance-and-identity-prism.png", "assets/five-pillars-04-trust-boundary-matrix.png",
  "assets/selunecraft-logo.png", "assets/selunecraft-icon.png", "play/index.html",
  "play/index_wasm_gc.html", "play/selunecraft_app_mbt.mjs", "play/selunecraft_worker_mbt.mjs",
  "play/selunecraft_loader_v3.mjs", "play/selune_wasm_gc_bridge_v3.mjs", "play/selunecraft_mbt.mjs",
]

///|
pub let default_lab_exclude_dirs : Array[String] = [
  "verify_mbt", "play", "mars-3d",
]

///|
pub let default_min_svg_scale : Double = 0.99

///|
pub let default_max_aspect_delta : Double = 0.01

///|
pub let default_min_svg_font_px : Double = 11.5

///|
#derive(Eq, Debug)
pub(all) struct SvgVisualPolicy {
  min_reflow_scale : Double
  max_aspect_delta : Double
  min_effective_font_px : Double
  enforce_scale_without_reflow_attr : Bool
}

///|
pub fn SvgVisualPolicy::strict() -> SvgVisualPolicy {
  {
    min_reflow_scale: default_min_svg_scale,
    max_aspect_delta: default_max_aspect_delta,
    min_effective_font_px: default_min_svg_font_px,
    enforce_scale_without_reflow_attr: false,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SvgVisualTelemetry {
  page : String
  svg_count : Int32
  reflow_svg_count : Int32
  text_count : Int32
  bad_viewbox_count : Int32
  non_uniform_aspect_count : Int32
  shrunk_reflow_svg_count : Int32
  min_svg_scale : Double
  min_effective_font_px : Double
  tiny_text_count : Int32
  svg_text_overlaps : Int32
  svg_clipped_texts : Int32
  duplicate_dom_ids : Int32
  broken_svg_refs : Int32
  csp_violations : Int32
  missing_role_or_title : Int32
  details : Array[String]
}

///|
pub fn SvgVisualTelemetry::empty(page : String) -> SvgVisualTelemetry {
  {
    page,
    svg_count: 0,
    reflow_svg_count: 0,
    text_count: 0,
    bad_viewbox_count: 0,
    non_uniform_aspect_count: 0,
    shrunk_reflow_svg_count: 0,
    min_svg_scale: 1.0,
    min_effective_font_px: 0.0,
    tiny_text_count: 0,
    svg_text_overlaps: 0,
    svg_clipped_texts: 0,
    duplicate_dom_ids: 0,
    broken_svg_refs: 0,
    csp_violations: 0,
    missing_role_or_title: 0,
    details: [],
  }
}

///|
#derive(Eq, Debug)
pub(all) struct SvgVisualGateResult {
  passed : Bool
  telemetry : SvgVisualTelemetry
  failures : Array[String]
  warnings : Array[String]
}

///|
#derive(Eq, Debug)
pub suberror ManifestError {
  ManifestError(String)
}

///|
#derive(Eq, Debug)
pub(all) struct LabDiscoveryConfig {
  auto_discover : Bool
  exclude_dirs : Array[String]
  entries : Array[String]
  min_contrast : Double
}

///|
#derive(Eq, Debug)
pub(all) struct SiteManifest {
  schema_version : Int32
  doc_pages : Array[String]
  js_modules : Array[String]
  required_assets : Array[String]
  labs : LabDiscoveryConfig
}

///|
#derive(Eq, Debug)
pub struct GateSummary {
  passed : Bool
  pages_checked : Int32
  assets_checked : Int32
  console_errors : Int32
  page_errors : Int32
  http_errors : Int32
  external_requests : Int32
  failed_requests : Int32
  overflow_count : Int32
  svg_visual_failures : Int32
  svg_reports : Array[SvgVisualTelemetry]
  failures : Array[String]
  warnings : Array[String]
}

///|
fn copy_strings(src : Array[String]) -> Array[String] {
  let out : Array[String] = Array(capacity=src.length())
  for s in src {
    out.push(s)
  }
  out
}

///|
fn contains_str(items : Array[String], target : String) -> Bool {
  for s in items {
    if s == target {
      return true
    }
  }
  false
}

///|
/// Explicit code-unit lexicographical comparator (`-1`, `0`, `1`).
/// Avoids MoonBit's shortlex `String::compare` so auto-discovered lab order
/// is deterministic and matches standard alphabetical sorting.
pub fn compare_str_lex(a : String, b : String) -> Int32 {
  let ua = a.code_units()
  let ub = b.code_units()
  let na = ua.length()
  let nb = ub.length()
  let min_n = if na < nb { na } else { nb }
  for i = 0; i < min_n; i = i + 1 {
    let ca = ua[i].to_int()
    let cb = ub[i].to_int()
    if ca < cb {
      return -1
    } else if ca > cb {
      return 1
    }
  }
  if na < nb {
    -1
  } else if na > nb {
    1
  } else {
    0
  }
}

///|
fn sort_strings_lex(src : Array[String]) -> Array[String] {
  let out = copy_strings(src)
  let n = out.length()
  for i = 1; i < n; i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && compare_str_lex(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn is_safe_rel_path(path : String) -> Bool {
  if path == "" || path.has_prefix("/") || path.has_prefix("\\") {
    return false
  }
  if path.contains("..") || path.contains("\\") {
    return false
  }
  true
}

///|
fn is_safe_dir_name(dir : String) -> Bool {
  if dir == "" || dir == "." || dir == ".." {
    return false
  }
  if dir.contains("/") || dir.contains("\\") {
    return false
  }
  true
}

///|
/// Return the built-in fallback manifest used when `site/site-manifest.json` is absent.
pub fn default_site_manifest() -> SiteManifest {
  {
    schema_version: 1,
    doc_pages: copy_strings(doc_pages),
    js_modules: copy_strings(js_modules),
    required_assets: copy_strings(required_assets),
    labs: {
      auto_discover: true,
      exclude_dirs: copy_strings(default_lab_exclude_dirs),
      entries: [],
      min_contrast: default_lab_min_contrast,
    },
  }
}

///|
fn require_manifest_str_array(
  obj : Map[String, Json],
  key : String,
  non_empty : Bool,
  dir_names_only : Bool,
) -> Array[String] raise ManifestError {
  let raw = match obj.get(key) {
    Some(v) => v
    None => raise ManifestError("Missing required manifest key '\{key}'")
  }
  match raw {
    Array(items) => {
      if non_empty && items.is_empty() {
        raise ManifestError("Manifest key '\{key}' must be a non-empty array")
      }
      let out : Array[String] = Array(capacity=items.length())
      for item in items {
        match item {
          String(s) => {
            if dir_names_only {
              if !is_safe_dir_name(s) {
                raise ManifestError(
                  "Invalid directory name '\{s}' in manifest key '\{key}'",
                )
              }
            } else if !is_safe_rel_path(s) {
              raise ManifestError(
                "Invalid relative path '\{s}' in manifest key '\{key}'",
              )
            }
            if !contains_str(out, s) {
              out.push(s)
            }
          }
          _ =>
            raise ManifestError(
              "Manifest key '\{key}' must contain only string entries",
            )
        }
      }
      out
    }
    _ => raise ManifestError("Manifest key '\{key}' must be a JSON array")
  }
}

///|
/// Strictly parse and validate `site/site-manifest.json` in pure MoonBit.
pub fn parse_site_manifest(
  raw_json : String,
) -> SiteManifest raise ManifestError {
  let parsed = @json.parse(raw_json) catch {
    err => raise ManifestError("Failed to parse site-manifest.json: \{err}")
  }
  let root = match parsed {
    Object(o) => o
    _ => raise ManifestError("site-manifest.json root must be a JSON object")
  }
  let schema_version = match root.get("schema_version") {
    Some(Number(n, ..)) => {
      let vi = n.to_int()
      if vi != 1 || vi.to_double() != n {
        raise ManifestError(
          "Unsupported manifest schema_version (expected integer 1)",
        )
      }
      vi
    }
    Some(_) =>
      raise ManifestError("Manifest key 'schema_version' must be integer 1")
    None =>
      raise ManifestError("Missing required manifest key 'schema_version'")
  }
  let parsed_docs = require_manifest_str_array(root, "doc_pages", true, false)
  let parsed_js = require_manifest_str_array(root, "js_modules", false, false)
  let parsed_assets = require_manifest_str_array(
    root, "required_assets", true, false,
  )

  let labs_obj = match root.get("labs") {
    Some(Object(lo)) => lo
    Some(_) => raise ManifestError("Manifest key 'labs' must be a JSON object")
    None => raise ManifestError("Missing required manifest key 'labs'")
  }
  let auto_discover = match labs_obj.get("auto_discover") {
    Some(True) => true
    Some(False) => false
    Some(_) =>
      raise ManifestError("Manifest key 'labs.auto_discover' must be a boolean")
    None =>
      raise ManifestError("Missing required manifest key 'labs.auto_discover'")
  }
  let exclude_dirs = require_manifest_str_array(
    labs_obj, "exclude_dirs", false, true,
  )
  let entries = require_manifest_str_array(labs_obj, "entries", false, false)
  let min_contrast = match labs_obj.get("min_contrast") {
    None => default_lab_min_contrast
    Some(Number(v, ..)) => {
      if v < 1.0 || v > 21.0 {
        raise ManifestError(
          "Manifest key 'labs.min_contrast' must be between 1.0 and 21.0",
        )
      }
      v
    }
    Some(_) =>
      raise ManifestError("Manifest key 'labs.min_contrast' must be a number")
  }

  {
    schema_version,
    doc_pages: parsed_docs,
    js_modules: parsed_js,
    required_assets: parsed_assets,
    labs: { auto_discover, exclude_dirs, entries, min_contrast, },
  }
}

///|
/// Load a manifest from optional file contents: falls back to `default_site_manifest()`
/// ONLY when `raw_json_opt` is `None`; raises `ManifestError` if present and invalid.
pub fn load_site_manifest_or_default(
  raw_json_opt : String?,
) -> SiteManifest raise ManifestError {
  match raw_json_opt {
    None => default_site_manifest()
    Some(raw) => parse_site_manifest(raw)
  }
}

///|
/// Parse a JSON array of strings returned by JS directory-discovery FFI.
pub fn parse_string_array_json(
  raw_json : String,
) -> Array[String] raise ManifestError {
  let parsed = @json.parse(raw_json) catch {
    err => raise ManifestError("Failed to parse JSON string array: \{err}")
  }
  match parsed {
    Array(items) => {
      let out : Array[String] = Array(capacity=items.length())
      for item in items {
        match item {
          String(s) => out.push(s)
          _ =>
            raise ManifestError("Expected string element in JSON string array")
        }
      }
      out
    }
    _ => raise ManifestError("Expected JSON array of strings")
  }
}

///|
/// Resolve final deduplicated lab entry paths by combining declarative
/// `manifest.labs.entries` with auto-discovered `site/<dir>/index.html` directories.
/// Excludes `manifest.labs.exclude_dirs` and any path already in `manifest.doc_pages`.
pub fn resolve_lab_pages(
  manifest : SiteManifest,
  discovered_dirs : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  for entry in manifest.labs.entries {
    if is_safe_rel_path(entry) &&
      !contains_str(manifest.doc_pages, entry) &&
      !contains_str(out, entry) {
      out.push(entry)
    }
  }
  if manifest.labs.auto_discover {
    let sorted_dirs = sort_strings_lex(discovered_dirs)
    for dir in sorted_dirs {
      if !is_safe_dir_name(dir) {
        continue
      }
      if contains_str(manifest.labs.exclude_dirs, dir) {
        continue
      }
      let rel = "\{dir}/index.html"
      if contains_str(manifest.doc_pages, rel) || contains_str(out, rel) {
        continue
      }
      out.push(rel)
    }
  }
  out
}

///|
/// Build deduplicated list of relative asset paths to probe via HTTP 200.
pub fn collect_probe_assets(
  manifest : SiteManifest,
  lab_pages : Array[String],
  has_mars_3d : Bool,
) -> Array[String] {
  let out : Array[String] = []
  for a in manifest.required_assets {
    if !contains_str(out, a) {
      out.push(a)
    }
  }
  for d in manifest.doc_pages {
    if !contains_str(out, d) {
      out.push(d)
    }
  }
  if has_mars_3d && !contains_str(out, "mars-3d/index.html") {
    out.push("mars-3d/index.html")
  }
  for l in lab_pages {
    if !contains_str(out, l) {
      out.push(l)
    }
  }
  out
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
pub fn parse_css_rgb(css : String) -> (Int32, Int32, Int32) {
  let nums : Array[Int32] = []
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
fn srgb_channel(v : Int32) -> Double {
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
pub fn relative_luminance(rgb : (Int32, Int32, Int32)) -> Double {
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
pub fn status_is_ok_asset(status : Int32, body_bytes : Int32) -> Bool {
  if status < 100 || status > 599 {
    return false
  }
  @proofs.is_http_ok(status) && body_bytes > 0
}

///|
/// Return true when an HTTP response status represents an error (`>= 400` or invalid).
pub fn status_is_error(status : Int32) -> Bool {
  if status < 100 || status > 599 {
    return true
  }
  @proofs.is_http_error(status)
}

///|
/// Safe wrapper around proved `has_horizontal_overflow` guarding non-negative widths.
pub fn viewport_overflows(scroll_w : Int32, client_w : Int32) -> Bool {
  if scroll_w < 0 || client_w < 0 || client_w > 100000 {
    return true
  }
  @proofs.has_horizontal_overflow(scroll_w, client_w)
}

///|
fn json_int(
  obj : Map[String, Json],
  key : String,
  default_val : Int32,
) -> Int32 {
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
/// Parse an `svg_visual` JSON object emitted by the Playwright geometry probe.
pub fn parse_svg_visual_telemetry(
  page : String,
  obj : Map[String, Json],
) -> SvgVisualTelemetry {
  {
    page,
    svg_count: json_int(obj, "svg_count", 0),
    reflow_svg_count: json_int(obj, "reflow_svg_count", 0),
    text_count: json_int(obj, "text_count", 0),
    bad_viewbox_count: json_int(obj, "bad_viewbox_count", 0),
    non_uniform_aspect_count: json_int(obj, "non_uniform_aspect_count", 0),
    shrunk_reflow_svg_count: json_int(obj, "shrunk_reflow_svg_count", 0),
    min_svg_scale: json_double(obj, "min_svg_scale", 1.0),
    min_effective_font_px: json_double(obj, "min_effective_font_px", 0.0),
    tiny_text_count: json_int(obj, "tiny_text_count", 0),
    svg_text_overlaps: json_int(obj, "svg_text_overlaps", 0),
    svg_clipped_texts: json_int(obj, "svg_clipped_texts", 0),
    duplicate_dom_ids: json_int(obj, "duplicate_dom_ids", 0),
    broken_svg_refs: json_int(obj, "broken_svg_refs", 0),
    csp_violations: json_int(obj, "csp_violations", 0),
    missing_role_or_title: json_int(obj, "missing_role_or_title", 0),
    details: json_str_array(obj, "details"),
  }
}

///|
fn non_neg(n : Int32) -> Int32 {
  if n < 0 {
    0
  } else {
    n
  }
}

///|
fn round2(x : Double) -> Double {
  (x * 100.0).round() / 100.0
}

///|
/// Pure-MoonBit evaluator for SVG visual quality gates `G1`–`G6`, backed by
/// the formally proved `@proofs.svg_visual_gate` and `@proofs.svg_effective_font_ok`
/// kernels.
pub fn evaluate_svg_visual_gate(
  telemetry : SvgVisualTelemetry,
  policy : SvgVisualPolicy,
) -> SvgVisualGateResult {
  let failures : Array[String] = []
  let warnings : Array[String] = []
  let p = telemetry.page

  // G1: Scale & Aspect
  if telemetry.bad_viewbox_count > 0 {
    failures.push(
      "[\{p}] G1: \{telemetry.bad_viewbox_count} SVG(s) missing finite positive viewBox or valid screen CTM",
    )
  }
  if telemetry.non_uniform_aspect_count > 0 {
    failures.push(
      "[\{p}] G1: \{telemetry.non_uniform_aspect_count} SVG(s) with non-uniform scale |m.a - m.d| >= \{policy.max_aspect_delta}",
    )
  }
  if telemetry.shrunk_reflow_svg_count > 0 {
    failures.push(
      "[\{p}] G1: \{telemetry.shrunk_reflow_svg_count} reflow SVG(s) scaled below \{policy.min_reflow_scale} (min_scale=\{round2(telemetry.min_svg_scale)})",
    )
  }
  if telemetry.svg_count > 0 &&
    telemetry.min_svg_scale < policy.min_reflow_scale {
    if policy.enforce_scale_without_reflow_attr {
      if telemetry.shrunk_reflow_svg_count == 0 {
        failures.push(
          "[\{p}] G1: SVG scale below \{policy.min_reflow_scale} (min_scale=\{round2(telemetry.min_svg_scale)})",
        )
      }
    } else if telemetry.shrunk_reflow_svg_count == 0 {
      warnings.push(
        "[\{p}] G1 advisory (pre-reflow): min_svg_scale=\{round2(telemetry.min_svg_scale)} < \{policy.min_reflow_scale}",
      )
    }
  }

  // G2: Effective SVG text size (>= policy.min_effective_font_px)
  let min_tenths = non_neg(
    (policy.min_effective_font_px * 10.0).round().to_int(),
  )
  let font_tenths = non_neg(
    (telemetry.min_effective_font_px * 10.0).round().to_int(),
  )
  let font_below_min = telemetry.text_count > 0 &&
    !@proofs.svg_effective_font_ok(font_tenths, min_tenths)
  let effective_tiny = if telemetry.tiny_text_count > 0 {
    telemetry.tiny_text_count
  } else if font_below_min {
    1
  } else {
    0
  }
  if effective_tiny > 0 {
    failures.push(
      "[\{p}] G2: \{effective_tiny} SVG <text> element(s) below \{policy.min_effective_font_px}px (min=\{round2(telemetry.min_effective_font_px)}px)",
    )
  }

  // G3: Clipped SVG texts
  if telemetry.svg_clipped_texts > 0 {
    failures.push(
      "[\{p}] G3: \{telemetry.svg_clipped_texts} SVG <text> element(s) clipped outside SVG/container bounds (>2px)",
    )
  }

  // G4: Overlapping SVG texts
  if telemetry.svg_text_overlaps > 0 {
    failures.push(
      "[\{p}] G4: \{telemetry.svg_text_overlaps} overlapping SVG <text> pair(s) (>1.0px on both axes)",
    )
  }

  // G5: DOM ID uniqueness, reference integrity, and accessibility
  if telemetry.duplicate_dom_ids > 0 {
    failures.push(
      "[\{p}] G5: \{telemetry.duplicate_dom_ids} duplicate DOM id(s) document-wide",
    )
  }
  if telemetry.broken_svg_refs > 0 {
    failures.push(
      "[\{p}] G5: \{telemetry.broken_svg_refs} broken SVG reference(s) (url(#x)/href/marker/aria-labelledby/aria-describedby)",
    )
  }
  if telemetry.missing_role_or_title > 0 {
    if telemetry.reflow_svg_count > 0 {
      failures.push(
        "[\{p}] G5: \{telemetry.missing_role_or_title} reflow SVG(s) missing role=\"img\" or non-empty <title>",
      )
    } else {
      warnings.push(
        "[\{p}] G5 advisory: \{telemetry.missing_role_or_title} SVG(s) missing role=\"img\" or non-empty <title>",
      )
    }
  }

  // G6: CSP hygiene
  if telemetry.csp_violations > 0 {
    failures.push(
      "[\{p}] G6: \{telemetry.csp_violations} CSP securitypolicyviolation event(s)",
    )
  }

  // Surface up to 6 concise diagnostic detail items when failures exist
  if !failures.is_empty() {
    let cap = if telemetry.details.length() < 6 {
      telemetry.details.length()
    } else {
      6
    }
    for i = 0; i < cap; i = i + 1 {
      failures.push("[\{p}] detail: \{telemetry.details[i]}")
    }
  }

  let kernel_ok = @proofs.svg_visual_gate(
    non_neg(telemetry.bad_viewbox_count),
    non_neg(telemetry.non_uniform_aspect_count),
    non_neg(telemetry.shrunk_reflow_svg_count),
    non_neg(effective_tiny),
    non_neg(telemetry.svg_text_overlaps),
    non_neg(telemetry.svg_clipped_texts),
    non_neg(telemetry.duplicate_dom_ids),
    non_neg(telemetry.broken_svg_refs),
    non_neg(telemetry.csp_violations),
  )
  let passed = kernel_ok && failures.is_empty()
  { passed, telemetry, failures, warnings, }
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
fn json_bool(obj : Map[String, Json], key : String, default_val : Bool) -> Bool {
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
pub fn evaluate_asset_probes(raw_json : String) -> (Int32, Array[String]) {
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
/// Evaluate raw Playwright telemetry JSON for `site/` against explicit expected
/// doc pages, lab pages, and minimum lab WCAG contrast threshold.
pub fn evaluate_site_audit_for_manifest(
  raw_json : String,
  allowed_origin : String,
  assets_checked : Int32,
  manifest : SiteManifest,
  lab_pages : Array[String],
) -> GateSummary {
  let failures : Array[String] = []
  let warnings : Array[String] = []
  let svg_reports : Array[SvgVisualTelemetry] = []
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
        svg_visual_failures: 0,
        svg_reports,
        failures,
        warnings,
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
        svg_visual_failures: 0,
        svg_reports,
        failures,
        warnings,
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
      svg_visual_failures: 0,
      svg_reports,
      failures,
      warnings,
    }
  }

  let mut console_errs = 0
  let mut page_errs = 0
  let mut http_errs = 0
  let mut external_reqs = 0
  let mut failed_reqs = 0
  let mut overflow_count = 0
  let mut svg_visual_failures = 0
  let mut pages_checked = 0
  let seen_pages : Array[String] = []
  let svg_policy = SvgVisualPolicy::strict()

  // 1. Inspect every page telemetry record
  match root.get("pages") {
    Some(Array(pages)) => {
      pages_checked = pages.length()
      for p in pages {
        match p {
          Object(po) => {
            let rel = json_str(po, "page", "<unknown>")
            seen_pages.push(rel)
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

            // Lab-page WCAG contrast invariant (>= manifest.labs.min_contrast)
            if json_bool(po, "is_lab_page", false) {
              match po.get("lab_contrast") {
                Some(Array(pairs)) =>
                  if pairs.is_empty() {
                    failures.push("[\{rel}] missing lab contrast telemetry")
                  } else {
                    for pair in pairs {
                      match pair {
                        Object(co) => {
                          let sample = json_str(co, "sample", "text")
                          let fg = json_str(co, "fg", "")
                          let bg = json_str(co, "bg", "")
                          let cr = wcag_contrast_ratio(fg, bg)
                          if cr < manifest.labs.min_contrast {
                            failures.push(
                              "[\{rel}] lab contrast \{sample} below \{manifest.labs.min_contrast}:1 (\{cr}:1, fg=\{fg}, bg=\{bg})",
                            )
                          }
                        }
                        _ =>
                          failures.push("[\{rel}] invalid lab contrast entry")
                      }
                    }
                  }
                _ => failures.push("[\{rel}] missing lab contrast telemetry")
              }
            }

            // SVG Visual Quality Gate G1-G6 (when Playwright svg_visual telemetry present)
            match po.get("svg_visual") {
              Some(Object(svo)) => {
                let telem = parse_svg_visual_telemetry(rel, svo)
                svg_reports.push(telem)
                let svg_res = evaluate_svg_visual_gate(telem, svg_policy)
                for w in svg_res.warnings {
                  warnings.push(w)
                }
                if !svg_res.passed {
                  svg_visual_failures = svg_visual_failures + 1
                  for f in svg_res.failures {
                    failures.push(f)
                  }
                }
              }
              _ => ()
            }
          }
          _ => failures.push("Invalid page telemetry entry")
        }
      }
    }
    _ => failures.push("Missing pages array in Playwright audit JSON")
  }

  // 2. Verify every declared doc page and resolved lab page was actually audited
  for expected_doc in manifest.doc_pages {
    if !contains_str(seen_pages, expected_doc) {
      failures.push("Expected doc page was not audited: \{expected_doc}")
    }
  }
  for expected_lab in lab_pages {
    if !contains_str(seen_pages, expected_lab) {
      failures.push("Expected lab page was not audited: \{expected_lab}")
    }
  }

  // 3. Evaluate WCAG search border contrast in Midnight & Vellum inside MoonBit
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

  // 4. Collect interaction & play check failures reported by the browser checks
  let check_fails = json_str_array(root, "check_failures")
  for cf in check_fails {
    failures.push(cf)
  }

  let min_expected_pages = manifest.doc_pages.length() + lab_pages.length()

  // Final gate decision through the formally proved `full_site_gate` kernel
  let passed = @proofs.full_site_gate(
      console_errs,
      page_errs,
      http_errs,
      external_reqs,
      failed_reqs,
      overflow_count,
      failures.length(),
    ) &&
    pages_checked >= min_expected_pages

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
    svg_visual_failures,
    svg_reports,
    failures,
    warnings,
  }
}

///|
/// Format a compact single-line summary of observed SVG telemetry for CLI output.
pub fn format_svg_telemetry_line(t : SvgVisualTelemetry) -> String {
  "[\{t.page}] svgs=\{t.svg_count} reflow=\{t.reflow_svg_count} texts=\{t.text_count} min_scale=\{round2(t.min_svg_scale)} min_font_px=\{round2(t.min_effective_font_px)} tiny=\{t.tiny_text_count} overlaps=\{t.svg_text_overlaps} clipped=\{t.svg_clipped_texts} dup_ids=\{t.duplicate_dom_ids} broken_refs=\{t.broken_svg_refs} csp=\{t.csp_violations}"
}

///|
/// Backwards-compatible wrapper evaluating Playwright telemetry against the built-in default manifest.
pub fn evaluate_site_audit(
  raw_json : String,
  allowed_origin : String,
  assets_checked : Int32,
) -> GateSummary {
  evaluate_site_audit_for_manifest(
    raw_json,
    allowed_origin,
    assets_checked,
    default_site_manifest(),
    [],
  )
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
