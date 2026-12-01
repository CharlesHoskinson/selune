///| Comprehensive 4-target whitebox tests for Selune Warden.

///|
test "sha256_hex matches NIST FIPS 180-4 KATs" {
  assert_eq(
    sha256_utf8_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_utf8_hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
}

///|
test "check_zero_python respects ignored paths and catches repo violations" {
  let cfg = PolicyConfig::default()
  let clean_paths : Array[String] = [
    "spec/.lake/packages/mathlib/scripts/lint.py",
    "tools/vendor/tree-sitter-moonbit/bindings/python/setup.py",
    "libs/warden/_build/tmp.py",
    "libs/warden/checks.mbt",
  ]
  assert_eq(check_zero_python(clean_paths, cfg).length(), 0)

  let mixed_paths : Array[String] = [
    "spec/.lake/foo.py",
    "games/selunecraft/tests/live_harness/verdict.py",
    "scripts/helper.py",
    "libs/warden/types.mbt",
  ]
  let findings = check_zero_python(mixed_paths, cfg)
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].id, "WD-PY-001")
  assert_eq(findings[0].severity, Severity::High)
  assert_true(findings[0].evidence.contains("2 non-ignored .py file(s)"))
  assert_true(findings[0].evidence.contains("verdict.py"))
}

///|
test "check_ai_attribution_lines catches trailers and leaks while avoiding false positives" {
  let cfg = PolicyConfig::default()
  // Safe historical names and ordinary English words must produce zero findings
  let name_c = decode_ascii_codes([67, 108, 97, 117, 100, 101])
  let safe_prose =
    "The theorem of " +
    name_c +
    " Chevalley and " +
    name_c +
    " Shannon amuses and bemused readers in the museum about a classic " +
    decode_ascii_codes([102, 97, 98, 108, 101]) +
    " and solar orbits.\n"
  assert_eq(
    check_ai_attribution_lines("docs/math-notes.md", safe_prose, cfg).length(),
    0,
  )

  // Archival paper exclusions must not fire even when tokens appear verbatim
  let tok_g = decode_ascii_codes([71, 101, 109, 105, 110, 105])
  assert_eq(
    check_ai_attribution_lines(
      "docs/audit-governance/papers/2505.12345.md",
      "Benchmark compared " + tok_g + " on SWE tasks.\n",
      cfg,
    ).length(),
    0,
  )

  // Standalone model/brand leak in production code MUST trigger HIGH
  let leak_findings = check_ai_attribution_lines(
    "libs/sample/engine.mbt",
    "// written for " + tok_g + " audit\n",
    cfg,
  )
  assert_eq(leak_findings.length(), 1)
  assert_eq(leak_findings[0].id, "WD-ATTR-002")
  assert_eq(leak_findings[0].severity, Severity::High)

  // Automated co-author trailer with bot/tool token MUST trigger CRITICAL
  let trailer =
    decode_ascii_codes([
      67, 111, 45, 65, 117, 116, 104, 111, 114, 101, 100, 45, 66, 121, 58, 32,
    ]) +
    name_c +
    " <noreply@example.com>\n"
  let trailer_findings = check_ai_attribution_lines(
    "docs/changelog.md",
    trailer,
    cfg,
  )
  assert_eq(trailer_findings.length(), 1)
  assert_eq(trailer_findings[0].id, "WD-ATTR-001")
  assert_eq(trailer_findings[0].severity, Severity::Critical)
}

///|
test "parse_mars_file and evaluate_mars_checks detect stale code_pins and drop=0 vacuity" {
  let mars_src =
    #|requirement ReqAlpha:
    #|  witness `Alpha.w1`
    #|  code_pin "../../../libs/crypto_field/params.mbt" sha256 "aaaa1111bbbb2222cccc3333dddd4444" symbol "secp256k1_p"
    #|  code_pin "../../../libs/crypto_field/missing.mbt" sha256 "11112222333344445555666677778888" symbol "foo"
    #|
  let summary = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    mars_src,
  )
  assert_eq(summary.requirement_count, 1)
  assert_eq(summary.witness_count, 1)
  assert_eq(summary.drop_count, 0)
  assert_eq(summary.pins.length(), 2)
  assert_eq(summary.pins[0].resolved_target, "libs/crypto_field/params.mbt")
  assert_eq(summary.pins[0].symbol, "secp256k1_p")

  let hashes : Map[String, String] = Map([])
  hashes["libs/crypto_field/params.mbt"] = "ffff9999eeee8888dddd7777cccc6666"
  let findings = evaluate_mars_checks(summary, hashes)
  assert_eq(findings.length(), 3)
  assert_eq(findings[0].id, "WD-MARS-001")
  assert_eq(findings[1].id, "WD-MARS-002")
  assert_eq(findings[2].id, "WD-MARS-003")

  // Clean MARS file with matching hash and drop control produces 0 findings
  let mars_clean =
    #|requirement ReqClean:
    #|  witness `Clean.w1`
    #|  drop h_nz `Clean.drop_nz`
    #|  code_pin "../../../libs/crypto_field/params.mbt" sha256 "ffff9999eeee8888dddd7777cccc6666" symbol "p"
    #|
  let clean_sum = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    mars_clean,
  )
  assert_eq(evaluate_mars_checks(clean_sum, hashes).length(), 0)
}

///|
test "check_mtime_staleness flags proof-mirror drift as HIGH and .mbti staleness as MEDIUM" {
  let pairs : Array[MtimePair] = [
    {
      source_path: "libs/crypto_field/mont.mbt",
      source_mtime: 2000L,
      derived_path: "proofs/crypto/ecdsa_kernels.mbt",
      derived_mtime: 1000L,
      label: "proof-mirror",
    },
    {
      source_path: "libs/silverfire_cat/commutative.mbt",
      source_mtime: 2000L,
      derived_path: "libs/silverfire_cat/pkg.generated.mbti",
      derived_mtime: 1500L,
      label: "mbti",
    },
    {
      source_path: "libs/warden/types.mbt",
      source_mtime: 1000L,
      derived_path: "libs/warden/pkg.generated.mbti",
      derived_mtime: 1200L,
      label: "mbti",
    },
  ]
  let findings = check_mtime_staleness(pairs)
  assert_eq(findings.length(), 2)
  assert_eq(findings[0].id, "WD-DRIFT-001")
  assert_eq(findings[0].severity, Severity::High)
  assert_eq(findings[1].id, "WD-MBTI-001")
  assert_eq(findings[1].severity, Severity::Medium)
}

///|
test "check_host_safety evaluates STOP, scratch, /tmp, /dev/shm, and worktrees" {
  let cfg = PolicyConfig::default()
  assert_eq(check_host_safety(HostSnapshot::clean(), cfg).length(), 0)

  let stressed : HostSnapshot = {
    stop_flag_present: true,
    scratch_used_pct: 85,
    tmp_used_mib: 1200,
    shm_used_mib: 128,
    worktree_count: 25,
    git_head: "abc1234",
    dirty_count: 4,
  }
  let findings = check_host_safety(stressed, cfg)
  assert_eq(findings.length(), 4)
  assert_eq(findings[0].id, "WD-HOST-STOP")
  assert_eq(findings[0].severity, Severity::Critical)
  assert_eq(findings[1].id, "WD-HOST-SCRATCH")
  assert_eq(findings[1].severity, Severity::High)
  assert_eq(findings[2].id, "WD-HOST-TMP")
  assert_eq(findings[2].severity, Severity::Medium)
  assert_eq(findings[3].id, "WD-HOST-WT")
  assert_eq(findings[3].severity, Severity::Medium)
}

///|
test "report rendering, gate exit codes, log parsing, and session brief" {
  let host = HostSnapshot::clean()
  let med_finding : Finding = {
    id: "WD-HOST-TMP",
    category: "host-safety",
    severity: Severity::Medium,
    title: "Host /tmp over cap",
    evidence: "/tmp used=1100 MiB",
    remediation: "Clean /tmp",
  }
  let rep = build_tick_report(
    "2026-12-01T07:00:00Z",
    1,
    "/repo",
    host,
    [med_finding],
  )
  assert_eq(rep.medium_count, 1)
  assert_eq(gate_exit_code(rep, false), 0)
  assert_eq(gate_exit_code(rep, true), 1)

  let json = render_json_report(rep)
  assert_true(json.contains("\"schema\":\"selune.warden.tick.v1\""))
  assert_true(json.contains("\"gate_pass\":true"))
  assert_true(json.contains("\"WD-HOST-TMP\""))

  let md = render_init_header("Selune") + render_markdown_tick(rep)
  let st = parse_watch_log_status(true, md)
  assert_eq(st.total_ticks, 1)
  assert_eq(st.latest_header, "2026-12-01T07:00:00Z — Tick 1 (Warden Automated Audit)")
  assert_eq(st.latest_medium, 1)
  assert_eq(st.latest_high, 0)

  let brief = render_session_brief("/repo", "docs/warden/WARDEN-LOG.md", 5)
  assert_true(brief.contains("tokenoptimizer"))
  assert_true(brief.contains("./bin/selune warden tick"))
  assert_true(brief.contains("docs/warden/WARDEN-LOG.md"))
}

///|
test "check_crypto_checklist enforces all 36 CAG-01..CAG-36 gates and catches missing or truncated files" {
  // Missing JSON and missing Markdown both raise HIGH
  let missing_both = check_crypto_checklist(false, false, "")
  assert_eq(missing_both.length(), 2)
  assert_eq(missing_both[0].id, "WD-CAG-001")
  assert_eq(missing_both[0].severity, Severity::High)
  assert_eq(missing_both[1].id, "WD-CAG-002")
  assert_eq(missing_both[1].severity, Severity::High)

  // Truncated JSON with only 35 gates (missing CAG-36) raises HIGH WD-CAG-003
  let sb_trunc = StringBuilder()
  sb_trunc.write_string("{\"gates\":[")
  for n = 1; n <= 35; n = n + 1 {
    if n > 1 {
      sb_trunc.write_char(',')
    }
    let gid = if n < 10 { "CAG-0" + n.to_string() } else { "CAG-" + n.to_string() }
    sb_trunc.write_string("{\"id\": \"" + gid + "\"}")
  }
  sb_trunc.write_string("]}")
  let trunc_findings = check_crypto_checklist(true, true, sb_trunc.to_string())
  assert_eq(trunc_findings.length(), 1)
  assert_eq(trunc_findings[0].id, "WD-CAG-003")
  assert_eq(trunc_findings[0].severity, Severity::High)
  assert_true(trunc_findings[0].evidence.contains("35/36"))
  assert_true(trunc_findings[0].evidence.contains("CAG-36"))

  // Full 36-gate JSON (both compact and pretty-printed spacing) + MD present passes cleanly
  let sb_full = StringBuilder()
  sb_full.write_string("{\"gates\":[")
  for n = 1; n <= 36; n = n + 1 {
    if n > 1 {
      sb_full.write_char(',')
    }
    let gid = if n < 10 { "CAG-0" + n.to_string() } else { "CAG-" + n.to_string() }
    if n % 2 == 0 {
      sb_full.write_string("{\"id\":\"" + gid + "\"}")
    } else {
      sb_full.write_string("{\"id\": \"" + gid + "\"}")
    }
  }
  sb_full.write_string("]}")
  assert_eq(check_crypto_checklist(true, true, sb_full.to_string()).length(), 0)
}
