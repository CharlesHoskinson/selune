///|
/// Whitebox unit tests for pure SHA-256 vectors, StateStore absence-version
/// monotonicity, and SnapshotHost internal dependency tracking (`SCR-008`, `SCR-027`).

///|
test "sha256_bytes matches FIPS 180-4 canonical vectors across all targets" {
  assert_eq(
    sha256_bytes(b"").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_bytes(b"abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_bytes(b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq").to_hex(),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // Domain separation prevents cross-domain collisions
  assert_true(
    sha256_domain("domain.a", [b"payload"]) !=
    sha256_domain("domain.b", [b"payload"]),
  )
}

///|
test "StateStore tracks monotonic absence versions and canonical sorted state_root" {
  let s = StateStore::empty()
  assert_false(s.is_present("x"))
  assert_eq(s.version_of("x"), 0L)

  // Absent (v0) -> created (v1) -> deleted (v2): absent again, but version changed!
  s.put_cell("x", b"1")
  assert_true(s.is_present("x"))
  assert_eq(s.version_of("x"), 1L)

  s.delete_cell("x")
  assert_false(s.is_present("x"))
  assert_eq(s.version_of("x"), 2L)

  // Canonical state_root is insertion-order independent
  let a = StateStore::from_entries([("k2", b"v2"), ("k1", b"v1")])
  let b = StateStore::from_entries([("k1", b"v1"), ("k2", b"v2")])
  assert_eq(a.state_root(), b.state_root())

  // Clone isolates mutations from durable parent
  let cloned = a.clone()
  cloned.put_cell("k3", b"v3")
  assert_false(a.is_present("k3"))
  assert_true(cloned.is_present("k3"))
}

///|
test "SnapshotHost pre-records blind write targets, rejects undeclared writes, and flags global reads" {
  let base = StateStore::from_entries([("a", b"1"), ("b", b"2")])
  let host = SnapshotHost::new(base, ["a"], ["blind_k"])
  // Blind write without prior read_point still records parent version of blind_k
  assert_true(host.write_point("blind_k", b"new_val"))
  let vers = host.snapshot_versions()
  assert_true(vers.contains(("a", 0L)))
  assert_true(vers.contains(("blind_k", 0L)))

  // Undeclared write is rejected and finalize_writes returns empty
  assert_false(host.write_point("rogue", b"bad"))
  assert_true(host.had_undeclared_write())
  assert_eq(host.undeclared_write_key(), Some("rogue"))
  assert_eq(host.finalize_writes().length(), 0)

  // Range and rolling-root reads set used_range_or_global_read
  let host2 = SnapshotHost::new(base, ["a"], ["a"])
  assert_false(host2.used_range_or_global_read())
  let _ = host2.read_range("a")
  assert_true(host2.used_range_or_global_read())

  let host3 = SnapshotHost::new(base, ["a"], ["a"])
  let root = host3.read_rolling_root()
  assert_eq(root, base.state_root())
  assert_true(host3.used_range_or_global_read())
}
