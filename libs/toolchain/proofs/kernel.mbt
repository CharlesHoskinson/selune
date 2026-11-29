///|
/// Pure `moon prove`-verified kernels for M0 3-run determinism and SARIF 2.1.0
/// severity mapping (Owner Formal-Verification Directive, zero imports,
/// zero `proof_axiomatized` assumptions).

///|
/// M0 3-run determinism equality transitivity:
/// whenever run 1 matches run 2 (`a == b`) and run 2 matches run 3 (`b == c`),
/// run 1 is guaranteed to match run 3 (`a == c`).
pub fn m0_three_run_transitive(a : Int, b : Int, c : Int) -> Bool where {
  proof_require: a == b && b == c,
  proof_ensure: res => res && a == c,
} {
  a == c
}

///|
/// M0 3-run determinism gate kernel:
/// returns true iff all three run digests agree pairwise (`a == b && b == c && a == c`).
pub fn m0_three_run_agree(a : Int, b : Int, c : Int) -> Bool where {
  proof_ensure: res => res == (a == b && b == c && a == c),
} {
  a == b && b == c
}

///|
/// Sec 8 10-value status vocabulary -> bounded SARIF 2.1.0 severity level:
///   status codes: 0=proved, 1=passed -> 1 (note)
///                 2=failed, 3=disproved, 4=counterexample, 9=tool-error -> 3 (error)
///                 5=timeout, 6=unknown, 7=unsupported, 8=cancelled, other -> 2 (warning)
/// Proves totality and strict bounds (`0 <= sev && sev <= 3`) over all `Int`,
/// and guarantees non-passing statuses are never upgraded to note (`sev >= 2`).
pub fn sarif_severity_of_status(status_code : Int) -> Int where {
  proof_ensure: sev =>
    0 <= sev &&
    sev <= 3 &&
    ((status_code != 0 && status_code != 1) || sev == 1) &&
    ((status_code == 0 || status_code == 1) || sev >= 2),
} {
  if status_code == 0 || status_code == 1 {
    1
  } else if status_code == 2 ||
    status_code == 3 ||
    status_code == 4 ||
    status_code == 9 {
    3
  } else {
    2
  }
}

///|
/// Clamp any raw severity integer into the canonical SARIF severity range `[0, 3]`.
pub fn clamp_sarif_severity(raw : Int) -> Int where {
  proof_ensure: sev => 0 <= sev && sev <= 3,
} {
  if raw < 0 {
    0
  } else if raw > 3 {
    3
  } else {
    raw
  }
}

///|
test "verified M0 transitivity and SARIF severity kernels match runtime behavior" {
  assert_true(m0_three_run_transitive(42, 42, 42))
  assert_true(m0_three_run_agree(7, 7, 7))
  assert_false(m0_three_run_agree(7, 7, 8))
  assert_false(m0_three_run_agree(6, 7, 7))
  assert_eq(sarif_severity_of_status(0), 1)
  assert_eq(sarif_severity_of_status(1), 1)
  assert_eq(sarif_severity_of_status(2), 3)
  assert_eq(sarif_severity_of_status(3), 3)
  assert_eq(sarif_severity_of_status(4), 3)
  assert_eq(sarif_severity_of_status(5), 2)
  assert_eq(sarif_severity_of_status(6), 2)
  assert_eq(sarif_severity_of_status(7), 2)
  assert_eq(sarif_severity_of_status(8), 2)
  assert_eq(sarif_severity_of_status(9), 3)
  assert_eq(sarif_severity_of_status(-1), 2)
  assert_eq(sarif_severity_of_status(99), 2)
  assert_eq(clamp_sarif_severity(-5), 0)
  assert_eq(clamp_sarif_severity(2), 2)
  assert_eq(clamp_sarif_severity(99), 3)
}
