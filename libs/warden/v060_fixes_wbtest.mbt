///|
fn f6_finding(id : String, category : String) -> Finding {
  {
    id,
    category,
    severity: Severity::High,
    title: id,
    evidence: id,
    remediation: id,
  }
}

///|
test "F6 --scope project drops only Selune-product findings" {
  let mixed : Array[Finding] = [
    f6_finding("WD-HOST-STOP", "host-safety"),
    f6_finding("WD-HOST-SCRATCH", "host-safety"),
    f6_finding("WD-ATTR-001", "attribution"),
    f6_finding("WD-MARS-001", "mars-code-pin"),
    f6_finding("WD-MARS-002", "mars-vacuity"),
    f6_finding("WD-DRIFT-001", "formal-mirror-drift"),
    f6_finding("WD-RCPT-001", "receipt-integrity"),
    f6_finding("WD-COORD-003", "coordinator"),
    f6_finding("WD-SCQA-001", "selunecraft-qa"),
    f6_finding("WD-QUINT-001", "quint-controls"),
    f6_finding("WD-KG-001", "graph-ontology-integrity"),
    f6_finding("WD-DOC-001", "doc-integrity"),
    f6_finding("WD-CAG-001", "crypto-checklist"),
    f6_finding("WD-CAG-006", "crypto-ct-hygiene"),
    f6_finding("WD-API-001", "crypto-api-safety"),
    f6_finding("WD-ERR-001", "crypto-error-discard"),
    f6_finding("WD-ARENA-001", "crypto-arena-hygiene"),
    f6_finding("WD-MANIFEST-001", "crypto-manifest"),
    f6_finding("WD-ABI-001", "abi-parity"),
    f6_finding("WD-BENCH-001", "benchmark-provenance"),
    f6_finding("WD-PY-001", "zero-python"),
  ]
  let kept = filter_findings_by_scope(mixed, "project")
  let kept_ids = kept.map(fn(f) { f.id })
  assert_eq(kept_ids, [
    "WD-HOST-STOP", "WD-HOST-SCRATCH", "WD-ATTR-001", "WD-MARS-001", "WD-MARS-002",
    "WD-DRIFT-001", "WD-RCPT-001", "WD-COORD-003",
  ])
  // "all" is unchanged and never drops anything
  assert_eq(filter_findings_by_scope(mixed, "all").length(), mixed.length())
}

///|
test "F4d omitted checked_affected_paths aggregate into one HIGH finding" {
  let rcpt =
    #|{"models": [], "changed_path_map": [{"model_id": "m1", "paths": ["libs/a_custody/"]}],
    #| "checked_affected_paths": [{"path": "libs/a_custody/x.mbt", "model_id": "m1"}]}
  let paths = [
    "libs/a_custody/x.mbt", "libs/a_custody/y.mbt", "libs/a_custody/z.mbt", "libs/a_custody/w.mbt",
  ]
  let fs = check_quint_controls_receipt_bound(
    true,
    rcpt,
    Map([]),
    paths,
    "1111111111111111111111111111111111111111",
    "2222222222222222222222222222222222222222",
    "",
    "",
    "",
    false,
    [],
    false,
    false,
  )
  let omitted = fs.filter(fn(f) {
    f.evidence.contains("checked_affected_paths")
  })
  assert_eq(omitted.length(), 1)
  assert_eq(omitted[0].severity, Severity::High)
  assert_eq(omitted[0].id, "WD-QUINT-001")
  assert_true(omitted[0].evidence.contains("3 path"))
  assert_true(omitted[0].evidence.contains("libs/a_custody/y.mbt"))
  assert_true(omitted[0].evidence.contains("libs/a_custody/z.mbt"))
  assert_true(omitted[0].evidence.contains("libs/a_custody/w.mbt"))
}

///|
test "F5 scratch finding names the probed path and device; 80% cap kept" {
  let cfg = PolicyConfig::default()
  let base = HostSnapshot::clean()
  let hot : HostSnapshot = {
    ..base,
    scratch_used_pct: 85,
    scratch_path: "/srv/agent-scratch",
    scratch_device: "8:48",
  }
  let fs = check_host_safety(hot, cfg)
  assert_eq(fs.length(), 1)
  assert_eq(fs[0].id, "WD-HOST-SCRATCH")
  assert_eq(fs[0].severity, Severity::High)
  assert_true(fs[0].title.contains("/srv/agent-scratch"))
  assert_true(fs[0].evidence.contains("/srv/agent-scratch"))
  assert_true(fs[0].evidence.contains("device 8:48"))
  assert_eq(check_host_safety({ ..hot, scratch_used_pct: 79 }, cfg).length(), 0)
  assert_eq(check_host_safety({ ..hot, scratch_used_pct: 80 }, cfg).length(), 1)
  // STOP stays unconditional regardless of the scratch path
  let stop = check_host_safety({ ..hot, scratch_used_pct: 0, stop_flag_present: true }, cfg)
  assert_eq(stop.length(), 1)
  assert_eq(stop[0].id, "WD-HOST-STOP")
  let rep = build_tick_report_with_metrics("t", 1, "/r", hot, fs, AuditMetrics::empty())
  let js = render_json_report(rep)
  assert_true(js.contains("\"scratch_path\":\"/srv/agent-scratch\""))
  assert_true(js.contains("\"scratch_device\":\"8:48\""))
  assert_true(render_markdown_tick(rep).contains("/srv/agent-scratch"))
}

///|
test "F6 project scope is recorded in tick JSON and WARDEN-LOG markdown" {
  let m : AuditMetrics = { ..AuditMetrics::empty(), scope: "project" }
  let rep = build_tick_report_with_metrics("t", 1, "/r", HostSnapshot::clean(), [], m)
  assert_true(render_json_report(rep).contains("\"scope\":\"project\""))
  assert_true(render_markdown_tick(rep).contains("**Scope:** `project`"))
}

///|
test "F4b proven-empty governed diff needs no per-path coverage; unknown stays fail-closed" {
  let rcpt =
    #|{"models": [], "changed_path_map": [{"model_id": "m1", "paths": ["libs/a_custody/"]}],
    #| "checked_affected_paths": [{"path": "libs/a_custody/x.mbt", "model_id": "m1"}]}
  let b = "1111111111111111111111111111111111111111"
  let h = "2222222222222222222222222222222222222222"
  let run = fn(proven : Bool, base : String) {
    check_quint_controls_receipt_bound_range(
      true,
      rcpt,
      Map([]),
      [],
      base,
      h,
      "",
      "",
      "",
      false,
      [],
      false,
      false,
      if proven {
        QuintDiffState::ProvenEmpty
      } else {
        QuintDiffState::Collected
      },
    )
  }
  let empty_title = "Quint changed-path coverage check received empty affected_paths"
  // proven empty: no empty-path HIGH, one IMPROVEMENT note with both SHAs
  let p = run(true, b)
  assert_eq(p.filter(fn(f) { f.title == empty_title }).length(), 0)
  let notes = p.filter(fn(f) { f.severity == Severity::Improvement })
  assert_eq(notes.length(), 1)
  assert_true(notes[0].evidence.contains(b + ".." + h))
  // unknown diff: still fail-closed HIGH
  let u = run(false, b)
  assert_eq(u.filter(fn(f) { f.title == empty_title && f.severity == Severity::High }).length(), 1)
  // "proven" without a resolved base SHA is not proof
  let nb = run(true, "")
  assert_eq(nb.filter(fn(f) { f.title == empty_title }).length(), 1)
}

///|
test "F4 finding 1: governed-path classifier matches spec/run_quint_controls.sh globs" {
  for p in [
    "ffi/rust/src/lib.rs", "ffi/c/src/a.c", "libs/crypto_custody/journal.mbt", "libs/crypto_custody_v2/a.mbt",
    "libs/foo_ffi_bridge/x.mbt", "libs/crypto_ffi/sub/y.mbt", "libs/silverfire_mt/a.mbt", "libs/silverfire_mt_web/b.mbt",
    "libs/x/y_mt/z.mbt", "spec/CustodyWalAnchor.qnt", "spec/VaultSplitFfiProtocol.qnt", "models/quint/silverfire_multicore.qnt",
  ] {
    assert_true(is_quint_protocol_governed_path(p), msg=p)
  }
  for p in [
    "libs/custody.mbt", "libs/crypto_custody", "docs/ffi/x.md", "ffi", "spec/Other.qnt", "libs/silverfire_mtx/a.mbt",
    "models/quint/other.qnt",
  ] {
    assert_false(is_quint_protocol_governed_path(p), msg=p)
  }
}

///|
test "F4 finding 1: NUL-delimited git paths keep quoted characters verbatim" {
  let raw = @utf8.encode("libs/crypto_custody/a\"b\tc.mbt\u{0}ffi/c/\u{e9}.c\u{0}\u{0}")
  assert_eq(split_nul_paths(raw), ["libs/crypto_custody/a\"b\tc.mbt", "ffi/c/\u{e9}.c"])
  assert_eq(split_nul_paths(b""), [])
}

///|
test "F4 finding 2: unknown diff always emits a HIGH; proven-empty accepts empty checked_affected_paths" {
  let b = "1111111111111111111111111111111111111111"
  let h = "2222222222222222222222222222222222222222"
  let covered =
    #|{"models": [], "changed_path_map": [{"model_id": "m1", "paths": ["libs/a_custody/"]}],
    #| "checked_affected_paths": [{"path": "libs/a_custody/x.mbt", "model_id": "m1"}]}
  let run = fn(rc : String, paths : Array[String], st : QuintDiffState) {
    check_quint_controls_receipt_bound_range(
      true, rc, Map([]), paths, b, h, "", "", "", false, [], false, false, st,
    )
  }
  let not_collected = "Quint governed diff could not be collected"
  // receipt covers the disk fallback, but the diff itself was unknown => HIGH
  let u = run(covered, ["libs/a_custody/x.mbt"], QuintDiffState::Unknown)
  let hits = u.filter(fn(f) { f.title == not_collected })
  assert_eq(hits.length(), 1)
  assert_eq(hits[0].severity, Severity::High)
  assert_eq(
    run(covered, ["libs/a_custody/x.mbt"], QuintDiffState::Collected)
    .filter(fn(f) { f.title == not_collected })
    .length(),
    0,
  )
  // proven-empty range: an empty checked_affected_paths array is valid
  let empty_cap =
    #|{"models": [], "changed_path_map": [{"model_id": "m1", "paths": ["libs/a_custody/"]}],
    #| "checked_affected_paths": []}
  let missing_title = "Bounded protocol controls receipt missing checked_affected_paths"
  assert_eq(
    run(empty_cap, [], QuintDiffState::ProvenEmpty)
    .filter(fn(f) { f.title == missing_title })
    .length(),
    0,
  )
  // but not for a collected or unknown range
  assert_eq(
    run(empty_cap, ["libs/a_custody/x.mbt"], QuintDiffState::Collected)
    .filter(fn(f) { f.title == missing_title })
    .length(),
    1,
  )
  assert_eq(
    run(empty_cap, ["libs/a_custody/x.mbt"], QuintDiffState::Unknown)
    .filter(fn(f) { f.title == missing_title })
    .length(),
    1,
  )
}

///|
test "F5 finding 9: scratch override must be absolute; unmeasurable scratch is a HIGH" {
  assert_eq(resolve_scratch_dir(None), ("/mnt/ai-scratch", false, ""))
  assert_eq(resolve_scratch_dir(Some("")), ("/mnt/ai-scratch", false, ""))
  assert_eq(resolve_scratch_dir(Some("/srv/s")), ("/srv/s", true, ""))
  let (_, configured, err) = resolve_scratch_dir(Some("rel/scratch"))
  assert_true(configured)
  assert_true(err.contains("absolute"))
  let cfg = PolicyConfig::default()
  let bad : HostSnapshot = {
    ..HostSnapshot::clean(),
    scratch_used_pct: 0,
    scratch_path: "/srv/missing",
    scratch_device: "absent",
    scratch_probe_error: "/srv/missing does not exist",
  }
  let fs = check_host_safety(bad, cfg)
  assert_eq(fs.length(), 1)
  assert_eq(fs[0].id, "WD-HOST-SCRATCH")
  assert_eq(fs[0].severity, Severity::High)
  assert_true(fs[0].evidence.contains("/srv/missing does not exist"))
}
