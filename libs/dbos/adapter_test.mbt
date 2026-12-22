///|
test "test and proof order and distinct keys" {
  let p = @selune_dbos.plan("verify", "queue", "abc", "r1")
  inspect(
    p,
    content=(
      #|{"id":"selune:v1:abc:verify:queue:r1","steps":["test","prove"],"suite":"queue"}
    ),
  )
  assert_true(@selune_dbos.plan("test", "dbos", "abc", "r1") != "")
  assert_true(p != @selune_dbos.plan("verify", "queue", "def", "r1"))
  assert_true(p != @selune_dbos.plan("verify", "queue", "abc", "r2"))
}

///|
test "reject paths flags and unregistered operations" {
  for bad in ["", "-x", "../foo", "x:y", "x y", "x;echo"] {
    assert_eq(@selune_dbos.plan("test", bad, "abc", "r1"), "")
    assert_eq(@selune_dbos.plan("test", "queue", "abc", bad), "")
  }
  assert_eq(@selune_dbos.plan("verify", "runtime", "abc", "r1"), "")
  assert_eq(@selune_dbos.plan("exec", "queue", "abc", "r1"), "")
}

///|
test "process outcomes" {
  assert_eq(@selune_dbos.outcome(0), "passed")
  assert_eq(@selune_dbos.outcome(1), "failed")
  assert_eq(@selune_dbos.outcome(-1), "tool-error")
}

///|
test "workflow completion alone never certifies the checks" {
  assert_eq(@selune_dbos.evidence("SUCCESS", "failed"), "failed")
  assert_eq(@selune_dbos.evidence("SUCCESS", ""), "unknown")
  assert_eq(@selune_dbos.evidence("PENDING", "passed"), "unknown")
  assert_eq(@selune_dbos.evidence("CANCELLED", "passed"), "cancelled")
  assert_eq(@selune_dbos.evidence("ERROR", "passed"), "tool-error")
  assert_eq(@selune_dbos.evidence("SUCCESS", "passed"), "passed")
}

///|
test "Dreamscape supports a read-only status snapshot and verification" {
  assert_true(@selune_dbos.plan("dreamscape", "status", "abc", "r1") != "")
  assert_eq(@selune_dbos.plan("dreamscape", "purge", "abc", "r1"), "")
  assert_true(@selune_dbos.plan("verify", "ramdisk", "abc", "r1") != "")
}

///|
test "revision and run identifiers cannot change plan fields" {
  for bad in ["", "-a", "../a", "a:b", "a b", "x;echo", "a\n", "é"] {
    assert_eq(@selune_dbos.plan("test", "queue", bad, "r1"), "")
    assert_eq(@selune_dbos.plan("test", "queue", "abc", bad), "")
  }
  for status in ["", "QUEUED", "PENDING", "UNKNOWN", "CANCELLED", "ERROR"] {
    assert_true(@selune_dbos.evidence(status, "passed") != "passed")
  }
}

///|
test "dotted release names are allowed only in the revision" {
  assert_true(@selune_dbos.plan("test", "dbos", "silverfire-v1.1.0", "r1") != "")
  assert_eq(@selune_dbos.plan("test", "dbos", "..", "r1"), "")
  assert_eq(@selune_dbos.plan("test", "dbos", "abc", "r.1"), "")
  assert_eq(@selune_dbos.plan("test", "queue.extra", "abc", "r1"), "")
}
