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
  assert_false(is_allowed_local_url("http://127.0.0.1:41234.evil.com/x", origin))
}

///|
test "WCAG RGB parsing and contrast calculation match standard ratios" {
  assert_eq(parse_css_rgb("rgb(255, 255, 255)"), (255, 255, 255))
  assert_eq(parse_css_rgb("rgba(15, 23, 42, 0.9)"), (15, 23, 42))
  assert_eq(wcag_contrast_ratio("rgb(255, 255, 255)", "rgb(0, 0, 0)"), 21.0)
  assert_eq(wcag_contrast_ratio("rgb(128, 128, 128)", "rgb(128, 128, 128)"), 1.0)
  assert_true(wcag_contrast_ratio("rgb(148, 163, 184)", "rgb(15, 23, 42)") >= 3.0)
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
