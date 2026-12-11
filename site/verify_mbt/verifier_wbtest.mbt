///|
/// White-box unit tests for `selune/site_verify` (`moon test --deny-warn --target js`).

///|
test "local origin isolation accepts localhost and rejects external hosts" {
  let origin = "http://127.0.0.1:41234"
  assert_true(is_allowed_local_url("http://127.0.0.1:41234/index.html", origin))
  assert_true(is_allowed_local_url("http://127.0.0.1:41234", origin))
  assert_true(is_allowed_local_url("data:image/png;base64,AAA", origin))
  assert_true(is_allowed_local_url("blob:http://127.0.0.1:41234/abc", origin))
  assert_true(is_allowed_local_url("about:blank", origin))
  assert_false(is_allowed_local_url("https://fonts.googleapis.com/css", origin))
  assert_false(is_allowed_local_url("http://127.0.0.1:9999/evil.js", origin))
  assert_false(
    is_allowed_local_url("http://127.0.0.1:41234.evil.com/x", origin),
  )
}

///|
test "WCAG RGB parsing and contrast calculation match standard ratios" {
  assert_eq(parse_css_rgb("rgb(255, 255, 255)"), (255, 255, 255))
  assert_eq(parse_css_rgb("rgba(15, 23, 42, 0.9)"), (15, 23, 42))
  assert_eq(wcag_contrast_ratio("rgb(255, 255, 255)", "rgb(0, 0, 0)"), 21.0)
  assert_eq(
    wcag_contrast_ratio("rgb(128, 128, 128)", "rgb(128, 128, 128)"),
    1.0,
  )
  assert_true(
    wcag_contrast_ratio("rgb(148, 163, 184)", "rgb(15, 23, 42)") >= 3.0,
  )
}

///|
test "asset probe evaluator accepts HTTP 200 non-empty and rejects 404 or empty" {
  let ok_json =
    #|[{"path":"index.html","status":200,"bytes":1200,"error":""},{"path":"css/site.css","status":200,"bytes":800,"error":""}]
  let (n_ok, errs_ok) = evaluate_asset_probes(ok_json)
  assert_eq(n_ok, 2)
  assert_eq(errs_ok.length(), 0)

  let bad_json =
    #|[{"path":"missing.png","status":404,"bytes":12,"error":""},{"path":"empty.js","status":200,"bytes":0,"error":""}]
  let (n_bad, errs_bad) = evaluate_asset_probes(bad_json)
  assert_eq(n_bad, 2)
  assert_eq(errs_bad.length(), 2)
}

///|
test "site manifest parser validates schema v1, defaults fallback, and deduplicates entries" {
  let valid_json =
    #|{
    #|  "schema_version": 1,
    #|  "doc_pages": ["index.html", "tools.html", "index.html"],
    #|  "js_modules": ["js/site.js", "ecdsa-lab/ecdsa-lab.js"],
    #|  "required_assets": ["index.html", "css/site.css"],
    #|  "labs": {
    #|    "auto_discover": true,
    #|    "exclude_dirs": ["verify_mbt", "play", "mars-3d", "play"],
    #|    "entries": ["ecdsa-lab/index.html", "ecdsa-lab/index.html"],
    #|    "min_contrast": 4.5
    #|  }
    #|}
  let m = parse_site_manifest(valid_json)
  assert_eq(m.schema_version, 1)
  assert_eq(m.doc_pages, ["index.html", "tools.html"])
  assert_eq(m.js_modules, ["js/site.js", "ecdsa-lab/ecdsa-lab.js"])
  assert_eq(m.required_assets, ["index.html", "css/site.css"])
  assert_true(m.labs.auto_discover)
  assert_eq(m.labs.exclude_dirs, ["verify_mbt", "play", "mars-3d"])
  assert_eq(m.labs.entries, ["ecdsa-lab/index.html"])
  assert_eq(m.labs.min_contrast, 4.5)

  // Absent manifest cleanly falls back to built-in defaults
  let fallback = load_site_manifest_or_default(None)
  assert_eq(fallback, default_site_manifest())
  assert_eq(fallback.doc_pages.length(), 6)
  assert_true(fallback.labs.auto_discover)
  assert_eq(fallback.labs.min_contrast, 4.5)

  // Default min_contrast applies when omitted inside labs object
  let no_min_cr =
    #|{
    #|  "schema_version": 1,
    #|  "doc_pages": ["index.html"],
    #|  "js_modules": [],
    #|  "required_assets": ["index.html"],
    #|  "labs": { "auto_discover": false, "exclude_dirs": [], "entries": [] }
    #|}
  let m2 = parse_site_manifest(no_min_cr)
  assert_false(m2.labs.auto_discover)
  assert_eq(m2.labs.min_contrast, 4.5)
}

///|
fn assert_manifest_rejected(raw : String) -> Unit raise {
  let ok = try {
    let _ = parse_site_manifest(raw)
    true
  } catch {
    ManifestError(_) => false
  }
  assert_false(ok)
}

///|
test "site manifest parser strictly rejects malformed JSON, missing keys, bad types, and unsafe paths" {
  // Syntax error & empty file
  assert_manifest_rejected("")
  assert_manifest_rejected("{not json")
  assert_manifest_rejected("[]")

  // Missing required top-level keys
  assert_manifest_rejected(
    (
      #|{"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"js_modules":[],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"]}
    ),
  )

  // Unsupported schema_version / non-integer schema_version
  assert_manifest_rejected(
    (
      #|{"schema_version":2,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1.5,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )

  // Empty required arrays & wrong element types
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":[],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":[123],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )

  // Missing or invalid labs fields & invalid min_contrast range
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":"yes","exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[],"min_contrast":25.0}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[],"min_contrast":"4.5"}}
    ),
  )

  // Path traversal / absolute path / slash in exclude_dirs rejected
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["../secret.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["/etc/passwd"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":[],"entries":[]}}
    ),
  )
  assert_manifest_rejected(
    (
      #|{"schema_version":1,"doc_pages":["index.html"],"js_modules":[],"required_assets":["index.html"],"labs":{"auto_discover":true,"exclude_dirs":["bad/dir"],"entries":[]}}
    ),
  )
}

///|
test "lab auto-discovery excludes verify_mbt/play/mars-3d, deduplicates declared entries, and picks up future labs in lex order" {
  let manifest : SiteManifest = {
    ..default_site_manifest(),
    labs: {
      auto_discover: true,
      exclude_dirs: ["verify_mbt", "play", "mars-3d"],
      entries: ["ecdsa-lab/index.html"],
      min_contrast: 4.5,
    },
  }

  // Case 1: Current disk state (ecdsa-lab, mars-3d, play) -> ecdsa-lab deduplicated to 1 entry
  let current = resolve_lab_pages(manifest, ["play", "mars-3d", "ecdsa-lab"])
  assert_eq(current, ["ecdsa-lab/index.html"])

  // Case 2: Future labs added on disk (silverfire-cat, cardano-lab, z-lab, aa-lab)
  // Verifies lex order ("aa-lab" before "z-lab", NOT shortlex!) and automatic pickup
  let future = resolve_lab_pages(manifest, [
    "z-lab", "verify_mbt", "silverfire-cat", "play", "mars-3d", "ecdsa-lab", "cardano-lab",
    "aa-lab",
  ])
  assert_eq(future, [
    "ecdsa-lab/index.html", "aa-lab/index.html", "cardano-lab/index.html", "silverfire-cat/index.html",
    "z-lab/index.html",
  ])

  // Case 3: auto_discover = false only keeps explicit declarative entries
  let manual_only : SiteManifest = {
    ..manifest,
    labs: { ..manifest.labs, auto_discover: false, },
  }
  assert_eq(
    resolve_lab_pages(manual_only, [
      "ecdsa-lab", "silverfire-cat", "cardano-lab",
    ]),
    ["ecdsa-lab/index.html"],
  )

  // Case 4: collect_probe_assets merges & deduplicates assets, docs, mars-3d, and labs
  let assets = collect_probe_assets(manifest, future, true)
  assert_true(contains_str(assets, "mars-3d/index.html"))
  assert_true(contains_str(assets, "ecdsa-lab/index.html"))
  assert_true(contains_str(assets, "silverfire-cat/index.html"))
  assert_true(contains_str(assets, "cardano-lab/index.html"))
  // Verify no duplicates exist in probe asset list
  for i = 0; i < assets.length(); i = i + 1 {
    for j = i + 1; j < assets.length(); j = j + 1 {
      assert_true(assets[i] != assets[j])
    }
  }
}

///|
test "evaluate_site_audit_for_manifest enforces lab presence, >= 4.5:1 contrast, and zero-error gate" {
  let origin = "http://127.0.0.1:8080"
  let mini_manifest : SiteManifest = {
    schema_version: 1,
    doc_pages: ["index.html"],
    js_modules: ["js/site.js"],
    required_assets: ["index.html"],
    labs: {
      auto_discover: true,
      exclude_dirs: ["verify_mbt", "play", "mars-3d"],
      entries: ["ecdsa-lab/index.html"],
      min_contrast: 4.5,
    },
  }
  let labs = ["ecdsa-lab/index.html"]

  // Passing doc + lab telemetry (midnight & vellum contrast >= 4.5:1)
  let ok_json =
    #|{"pages":[
    #|  {"page":"index.html","is_doc_page":true,"is_lab_page":false,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/index.html"}],"request_urls":["http://127.0.0.1:8080/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"lab_contrast":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"ecdsa-lab/index.html","is_doc_page":false,"is_lab_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/ecdsa-lab/index.html"}],"request_urls":["http://127.0.0.1:8080/ecdsa-lab/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"lab_contrast":[{"sample":"midnight:body","fg":"rgb(241, 245, 249)","bg":"rgb(15, 23, 42)"},{"sample":"vellum:body","fg":"rgb(15, 23, 42)","bg":"rgb(248, 250, 252)"}]}
    #|],"contrast":{"midnight_border":"rgb(255, 255, 255)","midnight_bg":"rgb(0, 0, 0)","vellum_border":"rgb(0, 0, 0)","vellum_bg":"rgb(255, 255, 255)"},"check_failures":[]}
  let ok_res = evaluate_site_audit_for_manifest(
    ok_json, origin, 2, mini_manifest, labs,
  )
  assert_true(ok_res.passed)
  assert_eq(ok_res.pages_checked, 2)
  assert_eq(ok_res.failures.length(), 0)

  // Low contrast lab (< 4.5:1) MUST fail
  let low_cr_json =
    #|{"pages":[
    #|  {"page":"index.html","is_doc_page":true,"is_lab_page":false,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/index.html"}],"request_urls":["http://127.0.0.1:8080/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280}],"broken_imgs":[],"broken_links":[],"lab_contrast":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"ecdsa-lab/index.html","is_doc_page":false,"is_lab_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/ecdsa-lab/index.html"}],"request_urls":["http://127.0.0.1:8080/ecdsa-lab/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280}],"broken_imgs":[],"broken_links":[],"lab_contrast":[{"sample":"midnight:body","fg":"rgb(120, 120, 120)","bg":"rgb(100, 100, 100)"}]}
    #|],"contrast":{"midnight_border":"rgb(255, 255, 255)","midnight_bg":"rgb(0, 0, 0)","vellum_border":"rgb(0, 0, 0)","vellum_bg":"rgb(255, 255, 255)"},"check_failures":[]}
  let low_cr_res = evaluate_site_audit_for_manifest(
    low_cr_json, origin, 2, mini_manifest, labs,
  )
  assert_false(low_cr_res.passed)
  assert_true(low_cr_res.failures.length() >= 1)

  // Missing expected lab page in Playwright telemetry MUST fail
  let missing_lab_json =
    #|{"pages":[
    #|  {"page":"index.html","is_doc_page":true,"is_lab_page":false,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/index.html"}],"request_urls":["http://127.0.0.1:8080/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280}],"broken_imgs":[],"broken_links":[],"lab_contrast":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true}
    #|],"contrast":{"midnight_border":"rgb(255, 255, 255)","midnight_bg":"rgb(0, 0, 0)","vellum_border":"rgb(0, 0, 0)","vellum_bg":"rgb(255, 255, 255)"},"check_failures":[]}
  let missing_lab_res = evaluate_site_audit_for_manifest(
    missing_lab_json, origin, 2, mini_manifest, labs,
  )
  assert_false(missing_lab_res.passed)
  assert_true(missing_lab_res.failures.length() >= 1)
}

///|
test "evaluate_site_audit enforces proved zero-error gate across clean and failing telemetry" {
  let origin = "http://127.0.0.1:8080"
  let clean_pages =
    #|{"pages":[
    #|  {"page":"index.html","is_doc_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/index.html"}],"request_urls":["http://127.0.0.1:8080/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"tools.html","is_doc_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/tools.html"}],"request_urls":["http://127.0.0.1:8080/tools.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"architecture.html","is_doc_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/architecture.html"}],"request_urls":["http://127.0.0.1:8080/architecture.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"verification.html","is_doc_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/verification.html"}],"request_urls":["http://127.0.0.1:8080/verification.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"mars.html","is_doc_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/mars.html"}],"request_urls":["http://127.0.0.1:8080/mars.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"selunecraft.html","is_doc_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/selunecraft.html"}],"request_urls":["http://127.0.0.1:8080/selunecraft.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true}
    #|],"contrast":{"midnight_border":"rgb(255, 255, 255)","midnight_bg":"rgb(0, 0, 0)","vellum_border":"rgb(0, 0, 0)","vellum_bg":"rgb(255, 255, 255)"},"check_failures":[]}
  let clean = evaluate_site_audit(clean_pages, origin, 22)
  assert_true(clean.passed)
  assert_eq(clean.pages_checked, 6)
  assert_eq(clean.failures.length(), 0)

  let failing =
    #|{"pages":[
    #|  {"page":"index.html","is_doc_page":true,"console_errors":["boom"],"page_errors":[],"request_failures":[],"responses":[{"status":404,"url":"http://127.0.0.1:8080/x.png"}],"request_urls":["https://cdn.example.com/font.woff2"],"viewports":[{"name":"mobile-375","scrollW":420,"clientW":375}],"broken_imgs":[],"broken_links":[],"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true}
    #|],"contrast":{"midnight_border":"rgb(255, 255, 255)","midnight_bg":"rgb(0, 0, 0)","vellum_border":"rgb(0, 0, 0)","vellum_bg":"rgb(255, 255, 255)"},"check_failures":[]}
  let bad = evaluate_site_audit(failing, origin, 22)
  assert_false(bad.passed)
  assert_eq(bad.console_errors, 1)
  assert_eq(bad.http_errors, 1)
  assert_eq(bad.external_requests, 1)
  assert_eq(bad.overflow_count, 1)
  assert_true(bad.failures.length() >= 4)
}

///|
test "evaluate_svg_visual_gate accepts clean 1:1 reflow SVG and rejects all 5 negative controls plus G1/G6 faults" {
  let policy = SvgVisualPolicy::strict()

  // Positive control: clean 1:1 reflow SVG across 1280/768/375
  let clean : SvgVisualTelemetry = {
    ..SvgVisualTelemetry::empty("silverfire-cat/index.html"),
    svg_count: 8,
    reflow_svg_count: 8,
    text_count: 142,
    min_svg_scale: 1.0,
    min_effective_font_px: 12.0,
  }
  let clean_res = evaluate_svg_visual_gate(clean, policy)
  assert_true(clean_res.passed)
  assert_eq(clean_res.failures.length(), 0)
  assert_eq(clean_res.warnings.length(), 0)

  // Negative Control 1 (G2): shrunk SVG text < 11.5px (e.g. 5.6px under width: 100%)
  let neg1_shrunk : SvgVisualTelemetry = {
    ..clean,
    min_svg_scale: 0.4,
    shrunk_reflow_svg_count: 1,
    min_effective_font_px: 5.6,
    tiny_text_count: 12,
    details: ["midnight/desktop-1280 ecdsa-smc tiny-text 'derive_k' 5.60px"],
  }
  let r1 = evaluate_svg_visual_gate(neg1_shrunk, policy)
  assert_false(r1.passed)
  assert_true(r1.failures.length() >= 2)

  // Even without reflow attr, effective_font_px < 11.5px MUST fail G2
  let neg1_font_only : SvgVisualTelemetry = {
    ..clean,
    reflow_svg_count: 0,
    min_effective_font_px: 11.2,
    tiny_text_count: 1,
  }
  let r1b = evaluate_svg_visual_gate(neg1_font_only, policy)
  assert_false(r1b.passed)
  assert_true(r1b.failures.length() >= 1)

  // Negative Control 2 (G4): overlapping <text> rects (> 1.0px on both axes)
  let neg2_overlap : SvgVisualTelemetry = {
    ..clean,
    svg_text_overlaps: 2,
    details: [
      "midnight/mobile-375 smc overlap 'Stage A'&'Stage B' (14.2x8.0px)",
    ],
  }
  let r2 = evaluate_svg_visual_gate(neg2_overlap, policy)
  assert_false(r2.passed)
  assert_true(r2.failures.length() >= 1)

  // Negative Control 3 (G3): text clipped outside SVG viewBox / container (> 2px)
  let neg3_clipped : SvgVisualTelemetry = {
    ..clean,
    svg_clipped_texts: 3,
    details: ["vellum/mobile-375 smc clipped 'Overflowing Label'"],
  }
  let r3 = evaluate_svg_visual_gate(neg3_clipped, policy)
  assert_false(r3.passed)
  assert_true(r3.failures.length() >= 1)

  // Negative Control 4 (G5): duplicate DOM id document-wide
  let neg4_dup_id : SvgVisualTelemetry = {
    ..clean,
    duplicate_dom_ids: 1,
    details: ["midnight/desktop-1280 dup-id:#arrow-primary(x2)"],
  }
  let r4 = evaluate_svg_visual_gate(neg4_dup_id, policy)
  assert_false(r4.passed)
  assert_true(r4.failures.length() >= 1)

  // Negative Control 5 (G5): broken url(#missing) / aria-labelledby reference
  let neg5_broken_ref : SvgVisualTelemetry = {
    ..clean,
    broken_svg_refs: 2,
    details: ["midnight/desktop-1280 smc broken marker-end=\"#missing-marker\""],
  }
  let r5 = evaluate_svg_visual_gate(neg5_broken_ref, policy)
  assert_false(r5.passed)
  assert_true(r5.failures.length() >= 1)

  // Additional G1 & G6 checks: bad viewBox, non-uniform aspect, CSP violation
  assert_false(
    evaluate_svg_visual_gate({ ..clean, bad_viewbox_count: 1, }, policy).passed,
  )
  assert_false(
    evaluate_svg_visual_gate({ ..clean, non_uniform_aspect_count: 1, }, policy).passed,
  )
  assert_false(
    evaluate_svg_visual_gate({ ..clean, csp_violations: 1, }, policy).passed,
  )
  assert_false(
    evaluate_svg_visual_gate({ ..clean, missing_role_or_title: 1, }, policy).passed,
  )
}

///|
test "evaluate_site_audit_for_manifest integrates Playwright svg_visual telemetry cleanly" {
  let origin = "http://127.0.0.1:8080"
  let mini_manifest : SiteManifest = {
    schema_version: 1,
    doc_pages: ["index.html"],
    js_modules: ["js/site.js"],
    required_assets: ["index.html"],
    labs: {
      auto_discover: true,
      exclude_dirs: ["verify_mbt", "play", "mars-3d"],
      entries: ["silverfire-cat/index.html"],
      min_contrast: 4.5,
    },
  }
  let labs = ["silverfire-cat/index.html"]

  let clean_svg_audit =
    #|{"pages":[
    #|  {"page":"index.html","is_doc_page":true,"is_lab_page":false,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/index.html"}],"request_urls":["http://127.0.0.1:8080/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280}],"broken_imgs":[],"broken_links":[],"lab_contrast":[],"svg_visual":{"svg_count":0,"reflow_svg_count":0,"text_count":0,"bad_viewbox_count":0,"non_uniform_aspect_count":0,"shrunk_reflow_svg_count":0,"min_svg_scale":1.0,"min_effective_font_px":0.0,"tiny_text_count":0,"svg_text_overlaps":0,"svg_clipped_texts":0,"duplicate_dom_ids":0,"broken_svg_refs":0,"csp_violations":0,"missing_role_or_title":0,"details":[]},"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"silverfire-cat/index.html","is_doc_page":false,"is_lab_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/silverfire-cat/index.html"}],"request_urls":["http://127.0.0.1:8080/silverfire-cat/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280},{"name":"tablet-768","scrollW":768,"clientW":768},{"name":"mobile-375","scrollW":375,"clientW":375}],"broken_imgs":[],"broken_links":[],"lab_contrast":[{"sample":"midnight:body","fg":"rgb(241, 245, 249)","bg":"rgb(15, 23, 42)"}],"svg_visual":{"svg_count":8,"reflow_svg_count":8,"text_count":120,"bad_viewbox_count":0,"non_uniform_aspect_count":0,"shrunk_reflow_svg_count":0,"min_svg_scale":1.0,"min_effective_font_px":12.0,"tiny_text_count":0,"svg_text_overlaps":0,"svg_clipped_texts":0,"duplicate_dom_ids":0,"broken_svg_refs":0,"csp_violations":0,"missing_role_or_title":0,"details":[]}}
    #|],"contrast":{"midnight_border":"rgb(255, 255, 255)","midnight_bg":"rgb(0, 0, 0)","vellum_border":"rgb(0, 0, 0)","vellum_bg":"rgb(255, 255, 255)"},"check_failures":[]}
  let ok = evaluate_site_audit_for_manifest(
    clean_svg_audit, origin, 2, mini_manifest, labs,
  )
  assert_true(ok.passed)
  assert_eq(ok.svg_visual_failures, 0)
  assert_eq(ok.svg_reports.length(), 2)

  let failing_svg_audit =
    #|{"pages":[
    #|  {"page":"index.html","is_doc_page":true,"is_lab_page":false,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/index.html"}],"request_urls":["http://127.0.0.1:8080/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280}],"broken_imgs":[],"broken_links":[],"lab_contrast":[],"svg_visual":{"svg_count":0,"reflow_svg_count":0,"text_count":0,"bad_viewbox_count":0,"non_uniform_aspect_count":0,"shrunk_reflow_svg_count":0,"min_svg_scale":1.0,"min_effective_font_px":0.0,"tiny_text_count":0,"svg_text_overlaps":0,"svg_clipped_texts":0,"duplicate_dom_ids":0,"broken_svg_refs":0,"csp_violations":0,"missing_role_or_title":0,"details":[]},"header_backdrop":"none","bad_icons":0,"mobile_header_var_ok":true},
    #|  {"page":"silverfire-cat/index.html","is_doc_page":false,"is_lab_page":true,"console_errors":[],"page_errors":[],"request_failures":[],"responses":[{"status":200,"url":"http://127.0.0.1:8080/silverfire-cat/index.html"}],"request_urls":["http://127.0.0.1:8080/silverfire-cat/index.html"],"viewports":[{"name":"desktop-1280","scrollW":1280,"clientW":1280}],"broken_imgs":[],"broken_links":[],"lab_contrast":[{"sample":"midnight:body","fg":"rgb(241, 245, 249)","bg":"rgb(15, 23, 42)"}],"svg_visual":{"svg_count":8,"reflow_svg_count":0,"text_count":120,"bad_viewbox_count":0,"non_uniform_aspect_count":0,"shrunk_reflow_svg_count":0,"min_svg_scale":0.42,"min_effective_font_px":5.88,"tiny_text_count":48,"svg_text_overlaps":0,"svg_clipped_texts":0,"duplicate_dom_ids":0,"broken_svg_refs":0,"csp_violations":0,"missing_role_or_title":0,"details":["midnight/desktop-1280 ecdsa-smc tiny-text 'derive_k' 5.88px"]}}
    #|],"contrast":{"midnight_border":"rgb(255, 255, 255)","midnight_bg":"rgb(0, 0, 0)","vellum_border":"rgb(0, 0, 0)","vellum_bg":"rgb(255, 255, 255)"},"check_failures":[]}
  let bad = evaluate_site_audit_for_manifest(
    failing_svg_audit, origin, 2, mini_manifest, labs,
  )
  assert_false(bad.passed)
  assert_eq(bad.svg_visual_failures, 1)
  assert_true(bad.failures.length() >= 1)
}

///|
test "default manifest ships pure MoonBit v3 play modules and rejects retired JS" {
  let def = default_site_manifest()
  assert_true(find_retired_play_js(def.js_modules).is_empty())
  assert_true(def.js_modules.contains("play/selunecraft_app_mbt.mjs"))
  assert_true(def.js_modules.contains("play/selunecraft_worker_mbt.mjs"))
  assert_true(def.js_modules.contains("play/selunecraft_loader_v3.mjs"))
  assert_true(def.js_modules.contains("play/selune_wasm_gc_bridge_v3.mjs"))
  assert_true(def.js_modules.contains("play/selunecraft_mbt.mjs"))
  let hits = find_retired_play_js(["js/site.js", "play/main.js", "play/webgl.js"])
  assert_eq(hits, ["play/main.js", "play/webgl.js"])
}
