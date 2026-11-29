///|
/// Formally verified pure MoonBit verification-gate kernel (`moon prove`, Z3 5.3.3).
/// Zero `proof_axiomatized` assumptions.
///
/// Proves:
///   1. Complete, disjoint HTTP status-code classification (1xx..5xx).
///   2. Exact HTTP 2xx success and >=400 error predicates.
///   3. Exact zero-error gate soundness:
///      `console_errs == 0 && page_errs == 0 && http_errs == 0 <=> zero_error_gate(...) == true`.
///   4. Extended full-site gate soundness (including external requests, failed requests,
///      responsive horizontal overflow, and interaction check failures).
///   5. Responsive viewport horizontal overflow boundary (`scroll_w > client_w + 1`).

///|
/// Classify an RFC 9110 HTTP status code into canonical class codes:
///   -1 = 1xx Informational
///    0 = 2xx Success
///    1 = 3xx Redirection
///    2 = 4xx Client Error
///    3 = 5xx Server Error
pub fn classify_http_status(status : Int) -> Int where {
  proof_require: status >= 100 && status <= 599,
  proof_ensure: res =>
    (res == -1 && status >= 100 && status < 200) ||
    (res == 0 && status >= 200 && status < 300) ||
    (res == 1 && status >= 300 && status < 400) ||
    (res == 2 && status >= 400 && status < 500) ||
    (res == 3 && status >= 500 && status <= 599),
} {
  if status < 200 {
    -1
  } else if status < 300 {
    0
  } else if status < 400 {
    1
  } else if status < 500 {
    2
  } else {
    3
  }
}

///|
/// Exact predicate for HTTP 2xx success.
pub fn is_http_ok(status : Int) -> Bool where {
  proof_require: status >= 100 && status <= 599,
  proof_ensure: res => res == (status >= 200 && status < 300),
} {
  classify_http_status(status) == 0
}

///|
/// Exact predicate for HTTP error status (`status >= 400`).
pub fn is_http_error(status : Int) -> Bool where {
  proof_require: status >= 100 && status <= 599,
  proof_ensure: res => res == (status >= 400),
} {
  classify_http_status(status) >= 2
}

///|
/// Zero-error verification gate soundness:
/// `zero_error_gate(console_errs, page_errs, http_errs)` holds iff
/// `console_errs == 0 && page_errs == 0 && http_errs == 0`.
pub fn zero_error_gate(
  console_errs : Int,
  page_errs : Int,
  http_errs : Int,
) -> Bool where {
  proof_require: console_errs >= 0 && page_errs >= 0 && http_errs >= 0,
  proof_ensure: res =>
    res == (console_errs == 0 && page_errs == 0 && http_errs == 0),
} {
  console_errs == 0 && page_errs == 0 && http_errs == 0
}

///|
/// Complete site verification gate combining runtime error counters with
/// network-isolation, responsive-overflow, and assertion failure counters.
pub fn full_site_gate(
  console_errs : Int,
  page_errs : Int,
  http_errs : Int,
  external_reqs : Int,
  failed_reqs : Int,
  overflow_count : Int,
  check_failures : Int,
) -> Bool where {
  proof_require:
    console_errs >= 0 &&
    page_errs >= 0 &&
    http_errs >= 0 &&
    external_reqs >= 0 &&
    failed_reqs >= 0 &&
    overflow_count >= 0 &&
    check_failures >= 0,
  proof_ensure: res =>
    res ==
    (
      console_errs == 0 &&
      page_errs == 0 &&
      http_errs == 0 &&
      external_reqs == 0 &&
      failed_reqs == 0 &&
      overflow_count == 0 &&
      check_failures == 0
    ),
} {
  zero_error_gate(console_errs, page_errs, http_errs) &&
  external_reqs == 0 &&
  failed_reqs == 0 &&
  overflow_count == 0 &&
  check_failures == 0
}

///|
/// Horizontal viewport overflow check (allows 1px subpixel rounding tolerance).
pub fn has_horizontal_overflow(scroll_w : Int, client_w : Int) -> Bool where {
  proof_require: scroll_w >= 0 && client_w >= 0 && client_w <= 100000,
  proof_ensure: res => res == (scroll_w > client_w + 1),
} {
  scroll_w > client_w + 1
}

///|
test "verified HTTP classification and zero-error gate boundary checks" {
  assert_eq(classify_http_status(100), -1)
  assert_eq(classify_http_status(200), 0)
  assert_eq(classify_http_status(204), 0)
  assert_eq(classify_http_status(301), 1)
  assert_eq(classify_http_status(400), 2)
  assert_eq(classify_http_status(404), 2)
  assert_eq(classify_http_status(500), 3)
  assert_eq(classify_http_status(599), 3)
  assert_true(is_http_ok(200))
  assert_false(is_http_ok(301))
  assert_false(is_http_ok(404))
  assert_false(is_http_error(200))
  assert_false(is_http_error(399))
  assert_true(is_http_error(400))
  assert_true(is_http_error(404))
  assert_true(is_http_error(503))
  assert_true(zero_error_gate(0, 0, 0))
  assert_false(zero_error_gate(1, 0, 0))
  assert_false(zero_error_gate(0, 1, 0))
  assert_false(zero_error_gate(0, 0, 1))
  assert_true(full_site_gate(0, 0, 0, 0, 0, 0, 0))
  assert_false(full_site_gate(0, 0, 0, 1, 0, 0, 0))
  assert_false(full_site_gate(0, 0, 0, 0, 1, 0, 0))
  assert_false(full_site_gate(0, 0, 0, 0, 0, 1, 0))
  assert_false(full_site_gate(0, 0, 0, 0, 0, 0, 1))
  assert_false(has_horizontal_overflow(375, 375))
  assert_false(has_horizontal_overflow(376, 375))
  assert_true(has_horizontal_overflow(377, 375))
}
