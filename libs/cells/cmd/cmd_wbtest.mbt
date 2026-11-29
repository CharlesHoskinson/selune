///|
/// Native whitebox integration & regression tests for `libs/cells/cmd`.
/// Verifies canonical lexicographical JSON sorting, live SQLite + Git Opus 01b GC fixes
/// (W7.3/W5.2, W9.6, W9.4, W7.2, W9.2), and Dogfood #169/#170/#190/#193 fixes.

///|
test "lexicographical_json_sorting_not_shortlex" {
  // MoonBit String::compare is shortlex ("z" < "aa"); json_obj MUST sort lexicographically ("aa" < "z")!
  let j = json_obj([("z", "1"), ("aa", "2"), ("b", "3")])
  assert_eq(j, "{\"aa\":2,\"b\":3,\"z\":1}")
}

///|
test "live_opus_01b_all_5_gc_regressions_and_dogfood_fixes" {
  match verify_opus_01b_gc_regressions() {
    Ok(res) => assert_true(str_index_of(res, "\"status\":\"PASS\"") >= 0)
    Err(e) => fail("Opus 01b GC regressions failed: " + e.tag() + ": " + e.message())
  }
}

///|
test "live_gate_12_positive_cgroup_observation_fail_closed" {
  match verify_gate_12_positive_proc_observation() {
    Ok(res) => assert_true(str_index_of(res, "\"status\":\"PASS\"") >= 0)
    Err(e) => fail("Gate 12 failed: " + e.tag() + ": " + e.message())
  }
}
