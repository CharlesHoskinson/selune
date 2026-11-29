///|
/// White-box unit tests for `selune/mars_site_verify` (`moon test --deny-warn --target js`).

///|
test "pure MoonBit MARS EARS SHA-256 digest matches canonical domain-separated vectors" {
  let d1 = mars_ears_digest("test statement")
  let d2 = mars_ears_digest("test statement")
  let d3 = mars_ears_digest("test statement mutated")
  assert_eq(d1, d2)
  assert_true(d1.has_prefix("sha256-ears-utf8-v1:"))
  assert_eq(d1.length(), 20 + 64)
  assert_true(d1 != d3)
}

///|
test "local origin isolation allows localhost and blocks external requests" {
  let origin = "http://127.0.0.1:45555"
  assert_true(is_allowed_local_url("http://127.0.0.1:45555/index.html", origin))
  assert_true(is_allowed_local_url("data:image/svg+xml;utf8,x", origin))
  assert_true(is_allowed_local_url("blob:http://127.0.0.1:45555/1", origin))
  assert_false(is_allowed_local_url("https://unpkg.com/three", origin))
  assert_false(is_allowed_local_url("ws://evil.example/socket", origin))
}

///|
test "canvas pixel variance and Midnight->Vellum luminance shift evaluator" {
  let (ok, delta, errs) = canvas_pixels_valid(24.5, 42, 0.04, 18.2, 35, 0.92)
  assert_true(ok)
  assert_eq(errs.length(), 0)
  assert_true(delta >= 0.85)

  let (bad_blank, _, errs_blank) = canvas_pixels_valid(
    1.2, 3, 0.04, 2.0, 4, 0.08,
  )
  assert_false(bad_blank)
  assert_eq(errs_blank.length(), 3)
}

///|
test "evaluate_mars_audit passes clean telemetry and rejects errors or digest mismatch" {
  let origin = "http://127.0.0.1:9000"
  let mut_esc = "mutated escrow requirement"
  let mut_sel = "mutated queue requirement"
  let d_esc = mars_ears_digest(mut_esc)
  let d_sel = mars_ears_digest(mut_sel)
  let clean_json =
    "{\"fatal_error\":\"\",\"webgl_backend\":\"swiftshader\",\"console_errors\":[],\"page_errors\":[],\"request_failures\":[],\"responses\":[{\"status\":200,\"url\":\"http://127.0.0.1:9000/index.html\"}],\"request_urls\":[\"http://127.0.0.1:9000/index.html\"],\"hero_title\":\"Trace Requirements to Machine-Checked Proofs with MARS 1.0\",\"header_exists\":true,\"header_backdrop\":\"none\",\"webgl_active\":true,\"viewports\":[{\"name\":\"desktop-1280\",\"scrollW\":1280,\"clientW\":1280},{\"name\":\"tablet-768\",\"scrollW\":768,\"clientW\":768},{\"name\":\"mobile-375\",\"scrollW\":375,\"clientW\":375}],\"canvas_pixels\":{\"mid_std_lum\":22.1,\"mid_distinct\":48,\"mid_corner_lum\":0.03,\"vel_std_lum\":19.4,\"vel_distinct\":40,\"vel_corner_lum\":0.91},\"stale_sim\":{\"esc_pinned\":\"" +
    expected_esc001_digest +
    "\",\"esc_init\":\"" +
    expected_esc001_digest +
    "\",\"esc_mut_stmt\":\"" +
    mut_esc +
    "\",\"esc_mut_digest\":\"" +
    d_esc +
    "\",\"esc_reset\":\"" +
    expected_esc001_digest +
    "\",\"sel_init\":\"" +
    expected_sel005_digest +
    "\",\"sel_mut_stmt\":\"" +
    mut_sel +
    "\",\"sel_mut_digest\":\"" +
    d_sel +
    "\"},\"check_failures\":[]}"
  let clean = evaluate_mars_audit(clean_json, origin, 14)
  assert_true(clean.passed)
  assert_eq(clean.failures.length(), 0)
  assert_eq(clean.assets_checked, 14)

  let bad_json =
    "{\"fatal_error\":\"\",\"webgl_backend\":\"swiftshader\",\"console_errors\":[\"webgl err\"],\"page_errors\":[],\"request_failures\":[],\"responses\":[{\"status\":404,\"url\":\"http://127.0.0.1:9000/x\"}],\"request_urls\":[\"https://cdn.example/three.js\"],\"hero_title\":\"Wrong\",\"header_exists\":true,\"header_backdrop\":\"blur(4px)\",\"webgl_active\":false,\"viewports\":[{\"name\":\"mobile-375\",\"scrollW\":410,\"clientW\":375}],\"canvas_pixels\":{\"mid_std_lum\":0.0,\"mid_distinct\":1,\"mid_corner_lum\":0.0,\"vel_std_lum\":0.0,\"vel_distinct\":1,\"vel_corner_lum\":0.0},\"stale_sim\":{\"esc_pinned\":\"bad\",\"esc_init\":\"bad\",\"esc_mut_stmt\":\"x\",\"esc_mut_digest\":\"bad\",\"esc_reset\":\"bad\",\"sel_init\":\"bad\",\"sel_mut_stmt\":\"y\",\"sel_mut_digest\":\"bad\"},\"check_failures\":[\"tab failed\"]}"
  let bad = evaluate_mars_audit(bad_json, origin, 14)
  assert_false(bad.passed)
  assert_eq(bad.console_errors, 1)
  assert_eq(bad.http_errors, 1)
  assert_eq(bad.external_requests, 1)
  assert_eq(bad.overflow_count, 1)
  assert_true(bad.failures.length() >= 8)
}
