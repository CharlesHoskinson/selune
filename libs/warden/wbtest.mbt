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
    "games/selunecraft/audit/sfx-round2/generate_and_master_sfx.py",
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
test "WD-PY-001 Blender exemption is an explicit ten-file list only" {
  let cfg = PolicyConfig::default()
  // The list holds exactly the ten approved paths.
  let listed = blender_python_exempt_files()
  assert_eq(listed.length(), 10)
  // Each listed file is exempt, whatever its content (no content
  // sniffing), through both the files form and the path-only form.
  let all_listed : Array[(String, String)] = []
  for f in listed {
    assert_true(is_blender_python_exempt_path(f))
    assert_eq(check_zero_python_files([(f, "")], cfg).length(), 0)
    assert_eq(check_zero_python_files([(f, "import os\n")], cfg).length(), 0)
    all_listed.push((f, "import bpy\n"))
  }
  assert_eq(check_zero_python_files(all_listed, cfg).length(), 0)
  let listed_paths : Array[String] = []
  for f in listed {
    listed_paths.push(f)
  }
  assert_eq(check_zero_python(listed_paths, cfg).length(), 0)
  // A .py file anywhere else still fails, even when it imports bpy.
  let elsewhere : Array[(String, String)] = [
    ("scripts/helper.py", "import bpy\n"),
    ("tools/other/tool.py", "import bpy\n"),
  ]
  let f_else = check_zero_python_files(elsewhere, cfg)
  assert_eq(f_else.length(), 1)
  assert_eq(f_else[0].id, "WD-PY-001")
  assert_eq(f_else[0].severity, Severity::High)
  assert_true(f_else[0].evidence.contains("2 non-ignored .py file(s)"))
  // A new .py file in the folder fails, with or without import bpy.
  let new_plain : Array[(String, String)] = [
    (
      "tools/jenevelle-v4-blender/jobs/scripts/new_tool.py",
      "import os\nprint('x')\n",
    ),
  ]
  let f_new = check_zero_python_files(new_plain, cfg)
  assert_eq(f_new.length(), 1)
  assert_eq(f_new[0].id, "WD-PY-001")
  assert_true(f_new[0].evidence.contains("new_tool.py"))
  let new_bpy : Array[(String, String)] = [
    ("tools/jenevelle-v4-blender/jobs/scripts/new_tool.py", "import bpy\n"),
  ]
  assert_eq(check_zero_python_files(new_bpy, cfg).length(), 1)
  // A docstring that contains the text import bpy does not exempt.
  let docstring_bpy : Array[(String, String)] = [
    (
      "tools/jenevelle-v4-blender/jobs/scripts/notes.py",
      "\"\"\"notes\nimport bpy\n\"\"\"\n",
    ),
  ]
  let f_doc = check_zero_python_files(docstring_bpy, cfg)
  assert_eq(f_doc.length(), 1)
  assert_eq(f_doc[0].id, "WD-PY-001")
  assert_true(f_doc[0].evidence.contains("notes.py"))
  // No transitive treatment: importing an exempt stage module does
  // not exempt a new file.
  let via_stage : Array[(String, String)] = [
    (
      "tools/jenevelle-v4-blender/jobs/scripts/new_entry.py",
      "import stage_build\n",
    ),
  ]
  let f_via = check_zero_python_files(via_stage, cfg)
  assert_eq(f_via.length(), 1)
  assert_eq(f_via[0].id, "WD-PY-001")
  assert_true(f_via[0].evidence.contains("new_entry.py"))
}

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
test "parse_mars_file and evaluate_mars_checks detect stale code_pins and undropped WHERE premises" {
  let h_good = "ffff9999eeee8888dddd7777cccc6666aaaa1111bbbb2222cccc3333dddd4444"
  let h_wrong = "aaaa1111bbbb2222cccc3333dddd444400001111222233334444555566667777"
  let h_miss = "1111222233334444555566667777888899990000aaaabbbbccccddddeeeeffff"
  let mars_src =
    #|requirement ReqAlpha:
    #|  status stubbed
    #|  WHERE h_nz : `Alpha.nonzero`
    #|  witness `Alpha.w1`
    #|  code_pin "../../../libs/crypto_field/params.mbt" sha256 "aaaa1111bbbb2222cccc3333dddd444400001111222233334444555566667777" symbol "secp256k1_p"
    #|  code_pin "../../../libs/crypto_field/missing.mbt" sha256 "1111222233334444555566667777888899990000aaaabbbbccccddddeeeeffff" symbol "foo"
    #|
  let _ = (h_wrong, h_miss)
  let summary = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    mars_src,
  )
  assert_eq(summary.requirement_count, 1)
  assert_eq(summary.witness_count, 1)
  assert_eq(summary.drop_count, 0)
  assert_eq(summary.undropped_premises, 1)
  assert_eq(summary.first_undropped_requirement, "ReqAlpha (WHERE=1, drop=0)")
  assert_eq(summary.pins.length(), 2)
  assert_eq(summary.pins[0].resolved_target, "libs/crypto_field/params.mbt")
  assert_eq(summary.pins[0].symbol, "secp256k1_p")

  let hashes : Map[String, String] = Map([])
  hashes["libs/crypto_field/params.mbt"] = h_good
  let findings = evaluate_mars_checks(summary, hashes)
  assert_eq(findings.length(), 3)
  assert_eq(findings[0].id, "WD-MARS-001")
  assert_eq(findings[1].id, "WD-MARS-002")
  assert_eq(findings[2].id, "WD-MARS-003")

  // Clean MARS file with matching full 64-char lowercase SHA-256 and drop control produces 0 findings
  let mars_clean =
    #|requirement ReqClean:
    #|  witness `Clean.w1`
    #|  drop h_nz `Clean.drop_nz`
    #|  code_pin "../../../libs/crypto_field/params.mbt" sha256 "ffff9999eeee8888dddd7777cccc6666aaaa1111bbbb2222cccc3333dddd4444" symbol "p"
    #|
  let clean_sum = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    mars_clean,
  )
  assert_eq(evaluate_mars_checks(clean_sum, hashes).length(), 0)
  assert_eq(count_verified_mars_pins(clean_sum, hashes), 1)
}

///|
test "WD-MARS-003 follows the spec rule: one drop per WHERE premise on stubbed rows" {
  let path = "openspec/changes/demo/obligations.mars"
  let no_hashes : Map[String, String] = Map([])
  let count_003 = fn(src : String) -> Int {
    evaluate_mars_checks(parse_mars_file(path, src), no_hashes)
    .filter(fn(f) { f.id == "WD-MARS-003" })
    .length()
  }
  // Open-only ledger with no drops: no finding.
  let open_only =
    #|requirement OpenA:
    #|  status open
    #|  WHERE h : `A.h`
    #|  THE `OpenA` SHALL PROVE `A.p`
    #|end
    #|
    #|requirement OpenB:
    #|  status open
    #|end
  assert_eq(parse_mars_file(path, open_only).undropped_premises, 0)
  assert_eq(count_003(open_only), 0)
  // Stubbed row with a WHERE premise and no drop: finding.
  // MARS blocks are flat; an evidence block is a top-level block with its own end.
  let stub_missing =
    #|requirement StubA:
    #|  status stubbed
    #|  WHERE h : `A.h`
    #|  proof lean `A.thm`
    #|  witness `A.w`
    #|end
    #|
    #|evidence StubAEv:
    #|  file "receipt.txt"
    #|end
    #|
    #|requirement StubA2:
    #|  status stubbed
    #|  WHERE g : `A.g`
    #|  drop g `A.drop_g`
    #|end
  let s_missing = parse_mars_file(path, stub_missing)
  assert_eq(s_missing.undropped_premises, 1)
  assert_eq(s_missing.first_undropped_requirement, "StubA (WHERE=1, drop=0)")
  assert_eq(count_003(stub_missing), 1)
  // Stubbed row with two WHERE premises and two drops: no finding.
  let stub_matched =
    #|requirement StubB:
    #|  status stubbed
    #|  WHERE h1 : `B.h1`
    #|  WHERE h2 : `B.h2`
    #|  proof lean `B.thm`
    #|  witness `B.w`
    #|  drop h1 `B.drop_h1`
    #|  drop h2 `B.drop_h2`
    #|end
  assert_eq(parse_mars_file(path, stub_matched).undropped_premises, 0)
  assert_eq(count_003(stub_matched), 0)
  // Stubbed row without a WHERE premise: no finding.
  let stub_no_where =
    #|requirement StubC:
    #|  status stubbed
    #|  proof lean `C.thm`
    #|  witness `C.w`
    #|end
  assert_eq(parse_mars_file(path, stub_no_where).undropped_premises, 0)
  assert_eq(count_003(stub_no_where), 0)
  // Drops on another row do not cover a stubbed row's premise.
  let cross_row =
    #|requirement StubD:
    #|  status stubbed
    #|  WHERE h : `D.h`
    #|end
    #|
    #|requirement OpenE:
    #|  status open
    #|  drop h `E.drop_h`
    #|end
  let s_cross = parse_mars_file(path, cross_row)
  assert_eq(s_cross.drop_count, 1)
  assert_eq(s_cross.undropped_premises, 1)
  assert_eq(count_003(cross_row), 1)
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
    scratch_path: "/mnt/ai-scratch",
    scratch_device: "0:1",
    scratch_probe_error: "",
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
  sb_full.write_string(
    "{\"evidence_lattice\":{\"assumptions\":[{\"id\":\"A1\"}]},\"gates\":[",
  )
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

  // Malformed JSON must fail WD-CAG-003 even if all 36 substrings exist
  let malformed = "{\"gates\":[{\"id\":\"CAG-01\"}"
  let mal_f = check_crypto_checklist(true, true, malformed)
  assert_eq(mal_f.length(), 1)
  assert_eq(mal_f[0].id, "WD-CAG-003")

  // Duplicate gate ID (37 total entries with CAG-01 duplicated) must fail WD-CAG-003
  let sb_dup = StringBuilder()
  sb_dup.write_string("{\"gates\":[{\"id\":\"CAG-01\"},")
  for n = 1; n <= 36; n = n + 1 {
    if n > 1 {
      sb_dup.write_char(',')
    }
    let gid = if n < 10 { "CAG-0" + n.to_string() } else { "CAG-" + n.to_string() }
    sb_dup.write_string("{\"id\":\"" + gid + "\"}")
  }
  sb_dup.write_string("]}")
  let dup_f = check_crypto_checklist(true, true, sb_dup.to_string())
  assert_eq(dup_f.length(), 1)
  assert_eq(dup_f[0].id, "WD-CAG-003")
  assert_true(dup_f[0].evidence.contains("duplicate: CAG-01"))

  // Fake CAG substrings outside top-level gates array must fail WD-CAG-003
  let fake_notes = "{\"notes\":\"\\\"id\\\":\\\"CAG-01\\\"\",\"gates\":[]}"
  let fake_f = check_crypto_checklist(true, true, fake_notes)
  assert_eq(fake_f.length(), 1)
  assert_eq(fake_f[0].id, "WD-CAG-003")
}

///|
test "WD-ATTR scoping: binary skip, CLI adapter exemption, warden self-exemption, trailer enforcement, and shipped web leaks" {
  let cfg = PolicyConfig::default()
  let tok_c = decode_ascii_codes([99, 108, 97, 117, 100, 101])
  let tok_g = decode_ascii_codes([103, 101, 109, 105, 110, 105])
  let tok_x = decode_ascii_codes([99, 111, 100, 101, 120])
  let coauth_hdr = decode_ascii_codes([
    67, 111, 45, 65, 117, 116, 104, 111, 114, 101, 100, 45, 66, 121, 58, 32,
  ])
  let trailer_line = coauth_hdr + tok_c + " <noreply@example.com>\n"
  let root_doc_a = decode_ascii_codes([67, 76, 65, 85, 68, 69, 46, 109, 100])
  let root_doc_b = decode_ascii_codes([71, 69, 77, 73, 78, 73, 46, 109, 100])

  // 1. Binary asset extensions must be skipped completely (case-insensitive)
  let bin_paths : Array[String] = [
    "site/logo.png", "site/hero.JPG", "site/pic.jpeg", "site/img.webp", "site/fav.ico",
    "games/selunecraft/sfx.wav", "games/selunecraft/bgm.ogg", "games/selunecraft/voice.mp3",
    "site/font.woff2", "site/font.ttf", "ffi/fixture.bin",
  ]
  for bp in bin_paths {
    assert_true(is_binary_asset_path(bp, cfg))
    assert_eq(
      check_ai_attribution_lines(bp, trailer_line + tok_g + "\n", cfg).length(),
      0,
    )
  }

  // 2. Legitimate external-CLI adapter/harness infra paths are exempt from WD-ATTR-002
  let infra_paths : Array[String] = [
    "adapters/cli/install.sh",
    "libs/adapter/src/validator.mbt",
    "libs/ramdisk/anti_rot_broker_wbtest.mbt",
    "libs/ramdisk/cli_adapters.mbt",
    "libs/ramdisk/cmd/cli_parse.mbt",
    "libs/ramdisk/k15_panes_governance.mbt",
    "libs/cells/commands.mbt",
    "libs/validate/sandbox.mbt",
    "libs/validate/cmd/test_escape.mbt",
    "plugins/agent-hook/plugin.json",
    "schemas/selune-agent-adapter.v1.schema.json",
    "scripts/selune-init.sh",
    "scripts/selune-guard-held-out.sh",
    "scripts/test-guard-held-out.sh",
    "llm-wiki/SIM.md",
    "llm-wiki/sim/stale-metric-drift.md",
    "llm-wiki/wiki/log.md",
    "llm-wiki/tools/mbt/cmd/cmd_wbtest.mbt",
    "skills/humanizer/CHANGELOG.md",
    "skills/humanizer/README.md",
    "skills/humanizer/UPSTREAM.md",
    root_doc_a,
    root_doc_b,
    "docs/AGENT-CLI-ADAPTERS.md",
    "docs/FORK-AND-PLUGIN-ADAPTERS.md",
  ]
  // Narrow regression for test_escape.mbt protected-path literals
  let escape_fixture =
    "  host_home + \"/." + tok_c + ".json\",\n  host_home + \"/." + tok_x + "\",\n"
  for ip in infra_paths {
    assert_true(is_cli_adapter_infra_path(ip, cfg))
    assert_eq(check_ai_attribution_lines(ip, escape_fixture, cfg).length(), 0)
    // WD-ATTR-001 (co-author trailers) MUST STILL fire as CRITICAL on every infra path!
    let tf = check_ai_attribution_lines(ip, trailer_line, cfg)
    assert_eq(tf.length(), 1)
    assert_eq(tf[0].id, "WD-ATTR-001")
    assert_eq(tf[0].severity, Severity::Critical)
  }

  // 3. libs/warden/ itself is self-exempt from both WD-ATTR-001 and WD-ATTR-002 (Tick 3)
  assert_eq(
    check_ai_attribution_lines(
      "libs/warden/checks.mbt",
      trailer_line + tok_g + "\n",
      cfg,
    ).length(),
    0,
  )
  assert_eq(
    check_ai_attribution_lines(
      "libs/warden/wbtest.mbt",
      trailer_line + tok_x + "\n",
      cfg,
    ).length(),
    0,
  )

  // 4. Functional external-CLI mentions in general docs / top-level site pages must NOT false-positive
  let tok_k = decode_ascii_codes([103, 114, 111, 107])
  let tok_m = decode_ascii_codes([77, 117, 115, 101])
  let tok_o = decode_ascii_codes([111, 112, 101, 110, 97, 105])
  let tok_f = decode_ascii_codes([102, 97, 98, 108, 101])
  let tok_s = decode_ascii_codes([115, 111, 108])
  let tok_p = decode_ascii_codes([111, 112, 117, 115])
  let tok_w = decode_ascii_codes([119, 111, 110, 100, 101, 114])
  let tok_gpt = decode_ascii_codes([103, 112, 116, 45])
  let functional_cli_prose =
    "Install adapters for " +
    tok_c +
    " Code, " +
    tok_x +
    " CLI, " +
    tok_k +
    " CLI, " +
    tok_g +
    " CLI, and " +
    tok_m +
    " Code via adapters/" +
    tok_c +
    "-code and " +
    root_doc_a +
    ".\n"
  let general_doc_paths : Array[String] = [
    "README.md",
    "CONTRIBUTING.md",
    "llms.txt",
    "site/architecture.html",
    "site/tools.html",
    "site/data/catalog.js",
    "docs/WIKI-LLM-WORKFLOW.md",
    "docs/ARCHITECTURE-INFRASTRUCTURE.md",
    "design/ARCHITECTURE-INFRASTRUCTURE.md",
  ]
  for gp in general_doc_paths {
    assert_false(is_strict_deliverable_path(gp, cfg))
    assert_eq(
      check_ai_attribution_lines(gp, functional_cli_prose, cfg).length(),
      0,
    )
  }

  // 5. Tier-1 real model-version / audit-seat / authorship attribution MUST fire EVERYWHERE (zero exemptions)
  let hard_leaks : Array[String] = [
    "artworks from " + tok_gpt + "6.2-" + tok_s + "\n",
    "model=" + tok_c + "-" + tok_f + "-5-2\n",
    "model=" + tok_c + "-" + tok_p + "\n",
    "review by " + tok_f + " r3\n",
    "review by " + tok_f + " 5.2\n",
    "seat " + tok_m + "-" + tok_w + "\n",
    "model=" + tok_k + "-4.7\n",
    "model=" + tok_g + "-4\n",
    "generated by " + tok_o + "\n",
    "authored by " + tok_c + "\n",
    "blocker from audit-" + tok_f + "-r3\n",
    "review by " + tok_x + " " + tok_s + "\n",
  ]
  // Cross-sentence non-attribution prose ("Generated by tool. <adapter doc> ...") must NOT false-positive
  let cross_sentence_ok =
    "Gap: SIM.md says \"Generated by sim index\". Also " +
    root_doc_a +
    " forbids Python.\n"
  assert_eq(
    check_ai_attribution_lines("docs/README-GAPS.md", cross_sentence_ok, cfg).length(),
    0,
  )
  for hl in hard_leaks {
    for target_p in [
      "README.md", "CONTRIBUTING.md", "site/architecture.html", "site/data/catalog.js",
      "openspec/changes/selune-v030/GOALS.json", "games/selunecraft/web/main.js",
      "docs/ARCHITECTURE.md",
    ] {
      let hf = check_ai_attribution_lines(target_p, hl, cfg)
      assert_eq(hf.length(), 1)
      assert_eq(hf[0].id, "WD-ATTR-002")
      assert_eq(hf[0].severity, Severity::High)
    }
  }

  // 6. Strict zero-tolerance deliverables MUST reject even bare external-CLI/vendor mentions
  let strict_paths : Array[String] = [
    "libs/crypto_field/fe9.mbt",
    "libs/silverfire_cat/commutative.mbt",
    "libs/cardano_ledger/bbody_exec.mbt",
    "libs/formal_bridge/bridge.mbt",
    "spec/silverfire_field_bv_proofs.lean",
    "proofs/crypto/mont_fe9_kernels.mbt",
    "ffi/c/include/silverfire.h",
    "bindings/ts/index.mjs",
    "site/silverfire/index.html",
    "site/ecdsa-lab/ecdsa-lab.js",
    "site/cardano-lab/index.html",
    "site/play/main.js",
  ]
  for sp in strict_paths {
    assert_true(is_strict_deliverable_path(sp, cfg))
    let sf = check_ai_attribution_lines(sp, functional_cli_prose, cfg)
    assert_eq(sf.length(), 1)
    assert_eq(sf[0].id, "WD-ATTR-002")
    assert_eq(sf[0].severity, Severity::High)
  }
}

///|
test "SIM-5 WD-CAG-004 accepts hardened Fe9/Fe9Table and flags unchecked raw FixedArray or unsafe_get APIs" {
  // Hardened opaque Fe9 wrapper + checked constructor + checked Bytes slice -> 0 findings
  let hardened_fe9 =
    #|pub struct Fe9 {
    #|  priv limbs : FixedArray[UInt64]
    #|}
    #|pub fn fe9_secp_from_raw_limbs(src : FixedArray[UInt64]) -> Fe9? {
    #|  if src.length() < 9 { return None }
    #|  Some({ limbs: FixedArray::make(9, src[0]) })
    #|}
    #|pub fn fe9_secp_mul(out_fe : Fe9, a_fe : Fe9, b_fe : Fe9) -> Unit {
    #|  let a = a_fe.limbs
    #|  let b = b_fe.limbs
    #|  out_fe.limbs.unsafe_set(0, a.unsafe_get(0) + b.unsafe_get(0))
    #|}
    #|pub fn update_slice(data : Bytes, idx : Int) -> Byte {
    #|  if idx < 0 || idx >= data.length() { abort("oob") }
    #|  data.unsafe_get(idx)
    #|}
    #|
  assert_eq(
    check_crypto_unsafe_api("libs/crypto_field/fe9.mbt", hardened_fe9).length(),
    0,
  )

  // Non-test filter: _wbtest.mbt, _test.mbt, and non-crypto packages are ignored
  let bad_raw =
    #|pub fn fe9_mul(out : FixedArray[UInt64], a : FixedArray[UInt64]) -> Unit {
    #|  out.unsafe_set(0, a.unsafe_get(0))
    #|}
    #|
  assert_eq(
    check_crypto_unsafe_api("libs/crypto_field/fe9_wbtest.mbt", bad_raw).length(),
    0,
  )
  assert_eq(
    check_crypto_unsafe_api("libs/crypto_field/fe9_test.mbt", bad_raw).length(),
    0,
  )
  assert_eq(
    check_crypto_unsafe_api("libs/other/fe9.mbt", bad_raw).length(),
    0,
  )

  // Raw FixedArray + .unsafe_get/.unsafe_set in pub fn -> HIGH WD-CAG-004
  let f1 = check_crypto_unsafe_api("libs/crypto_field/fe9.mbt", bad_raw)
  assert_eq(f1.length(), 1)
  assert_eq(f1[0].id, "WD-CAG-004")
  assert_eq(f1[0].severity, Severity::High)

  // Transparent public FixedArray alias -> HIGH WD-CAG-004
  let bad_alias = "pub type Fe9 = FixedArray[UInt64]\n"
  let f2 = check_crypto_unsafe_api("libs/crypto_field/fe9.mbt", bad_alias)
  assert_eq(f2.length(), 1)
  assert_eq(f2[0].id, "WD-CAG-004")

  // Unchecked numeric limb FixedArray delegating to private helper without length check -> HIGH WD-CAG-004
  let bad_delegate =
    #|pub fn fe9_add_raw(
    #|  out : FixedArray[UInt64],
    #|  a : FixedArray[UInt64],
    #|) -> Unit {
    #|  private_add(out, a)
    #|}
    #|
  let f3 = check_crypto_unsafe_api("libs/crypto_field/fe9.mbt", bad_delegate)
  assert_eq(f3.length(), 1)
  assert_eq(f3[0].id, "WD-CAG-004")

  // Direct pub fn unsafe_get entrypoint -> HIGH WD-CAG-004
  let bad_entry =
    #|pub fn fe9_unsafe_get(a : Fe9, i : Int) -> UInt64 {
    #|  a.limbs.unsafe_get(i)
    #|}
    #|
  let f4 = check_crypto_unsafe_api("libs/crypto_field/fe9.mbt", bad_entry)
  assert_eq(f4.length(), 1)
  assert_eq(f4[0].id, "WD-CAG-004")

  // Unchecked raw Bytes .unsafe_get without .length() check -> HIGH WD-CAG-004
  let bad_bytes =
    #|pub fn read_raw(data : Bytes, i : Int) -> Byte {
    #|  data.unsafe_get(i)
    #|}
    #|
  let f5 = check_crypto_unsafe_api("libs/crypto_codec/sha256.mbt", bad_bytes)
  assert_eq(f5.length(), 1)
  assert_eq(f5[0].id, "WD-CAG-004")
}

///|
test "SIM-6 WD-RCPT-001 validates OpenSpec receipt paths and structural JSON objects" {
  assert_true(
    is_openspec_receipt_path(
      "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json",
    ),
  )
  assert_false(
    is_openspec_receipt_path(
      "openspec/changes/selune-v030/verification/receipts/proof.json",
    ),
  )
  assert_false(
    is_openspec_receipt_path(
      "openspec/changes/selune-ecdsa/receipts/sub/nested.json",
    ),
  )
  assert_false(
    is_openspec_receipt_path(
      "openspec/changes/selune-ecdsa/receipts/notes.txt",
    ),
  )

  // Empty receipt list raises WD-RCPT-001
  let empty_f = check_receipt_integrity([])
  assert_eq(empty_f.length(), 1)
  assert_eq(empty_f[0].id, "WD-RCPT-001")
  assert_eq(empty_f[0].severity, Severity::High)

  // Valid structured JSON objects pass cleanly (including escaped quotes and braces inside strings)
  let ok_entries : Array[ReceiptEntry] = [
    {
      path: "openspec/changes/selune-ecdsa/receipts/r1.json",
      exists: true,
      content: "{\"schema\":\"v1\",\"items\":[{\"note\":\"brace } \\\"{\\\"\"}],\"ok\":true}\n",
    },
  ]
  assert_eq(check_receipt_integrity(ok_entries).length(), 0)

  // Missing, empty, array-root, truncated, mismatched, and trailing-token files all raise WD-RCPT-001
  let bad_entries : Array[ReceiptEntry] = [
    {
      path: "openspec/changes/c/receipts/missing.json",
      exists: false,
      content: "",
    },
    {
      path: "openspec/changes/c/receipts/empty.json",
      exists: true,
      content: "   \n\t ",
    },
    {
      path: "openspec/changes/c/receipts/array.json",
      exists: true,
      content: "[1, 2, 3]",
    },
    {
      path: "openspec/changes/c/receipts/trunc.json",
      exists: true,
      content: "{\"a\": {\"b\": 1}",
    },
    {
      path: "openspec/changes/c/receipts/mismatch.json",
      exists: true,
      content: "{\"a\": [1, 2}",
    },
    {
      path: "openspec/changes/c/receipts/trailing.json",
      exists: true,
      content: "{\"a\": 1} {\"b\": 2}",
    },
  ]
  let bad_f = check_receipt_integrity(bad_entries)
  assert_eq(bad_f.length(), 6)
  for f in bad_f {
    assert_eq(f.id, "WD-RCPT-001")
    assert_eq(f.severity, Severity::High)
  }
}

///|
test "SIM-4 WD-ABI-001 verifies SF_ABI_VERSION and SFMT_MAGIC parity across all 5 language surfaces" {
  let c_hdr =
    #|#define SF_ABI_MAJOR 1U
    #|#define SF_ABI_MINOR 0U
    #|#define SF_ABI_VERSION (((SF_ABI_MAJOR) << 16) | (SF_ABI_MINOR))
    #|
  let mbt_types = "pub const SFMT_MAGIC : UInt = 0x53464D54U\n"
  let rust_sys =
    #|pub const SF_ABI_MAJOR: u32 = 1;
    #|pub const SF_ABI_MINOR: u32 = 0;
    #|pub const SF_ABI_VERSION: u32 = (SF_ABI_MAJOR << 16) | SF_ABI_MINOR;
    #|
  let ts_sdk =
    #|export const SF_ABI_MAJOR = 1;
    #|export const SF_ABI_MINOR = 0;
    #|export const SF_ABI_VERSION = 0x00010000;
    #|
  let hs_cip49 =
    #|sfAbiMajor :: Word32
    #|sfAbiMajor = 1
    #|sfAbiMinor :: Word32
    #|sfAbiMinor = 0
    #|sfAbiVersion :: Word32
    #|sfAbiVersion = (sfAbiMajor `shiftL` 16) + sfAbiMinor
    #|

  let aligned : Array[AbiSurface] = [
    {
      path: "ffi/c/include/silverfire.h",
      kind: "abi_version",
      exists: true,
      content: c_hdr,
    },
    {
      path: "libs/silverfire_mt/types.mbt",
      kind: "sfmt_magic",
      exists: true,
      content: mbt_types,
    },
    {
      path: "bindings/rust/silverfire-sys/src/lib.rs",
      kind: "abi_version",
      exists: true,
      content: rust_sys,
    },
    {
      path: "bindings/ts/index.mjs",
      kind: "abi_version",
      exists: true,
      content: ts_sdk,
    },
    {
      path: "bindings/haskell/src/Silverfire/Cardano/Cip49.hs",
      kind: "abi_version",
      exists: true,
      content: hs_cip49,
    },
  ]
  assert_eq(check_abi_parity(aligned).length(), 0)

  // Detect drift on every surface + missing file
  let drifted : Array[AbiSurface] = [
    {
      path: "ffi/c/include/silverfire.h",
      kind: "abi_version",
      exists: true,
      content: "#define SF_ABI_MAJOR 2U\n#define SF_ABI_MINOR 0U\n#define SF_ABI_VERSION (((SF_ABI_MAJOR) << 16) | (SF_ABI_MINOR))\n",
    },
    {
      path: "libs/silverfire_mt/types.mbt",
      kind: "sfmt_magic",
      exists: true,
      content: "pub const SFMT_MAGIC : UInt = 0x53464D55U\n",
    },
    {
      path: "bindings/ts/index.mjs",
      kind: "abi_version",
      exists: true,
      content: "export const SF_ABI_VERSION = 0x00020000;\n",
    },
    {
      path: "bindings/haskell/src/Silverfire/Cardano/Cip49.hs",
      kind: "abi_version",
      exists: false,
      content: "",
    },
  ]
  let df = check_abi_parity(drifted)
  assert_eq(df.length(), 4)
  for f in df {
    assert_eq(f.id, "WD-ABI-001")
    assert_eq(f.severity, Severity::High)
  }
}

///|
test "WD-STALE-001 surfaces missing proof mirrors and WD-COLLECT-001..003 surfaces incomplete collection" {
  // Missing expected proof mirror emits WD-STALE-001 rather than silent skip
  let missing_mirror = check_mtime_staleness([
    {
      source_path: "libs/crypto_field/mont.mbt",
      source_mtime: 2000L,
      derived_path: "proofs/crypto/mont_fe9_kernels.mbt",
      derived_mtime: 0L,
      label: "proof-mirror",
    },
  ])
  assert_eq(missing_mirror.length(), 1)
  assert_eq(missing_mirror[0].id, "WD-STALE-001")
  assert_eq(missing_mirror[0].severity, Severity::Medium)

  // Clean collector status emits 0 findings
  assert_eq(check_collection_integrity(CollectionStatus::clean()).length(), 0)

  // Walk cap/error + read truncation/failure + host probe failure all surface explicitly
  let degraded : CollectionStatus = {
    walk_truncated: true,
    walk_depth_capped: true,
    walk_io_error: false,
    truncated_reads: ["site/huge.js"],
    failed_reads: ["openspec/changes/x/receipts/r.json"],
    host_probe_errors: ["/tmp statvfs failed"],
  }
  let cf = check_collection_integrity(degraded)
  assert_eq(cf.length(), 3)
  assert_eq(cf[0].id, "WD-COLLECT-001")
  assert_eq(cf[0].severity, Severity::High)
  assert_eq(cf[1].id, "WD-COLLECT-002")
  assert_eq(cf[1].severity, Severity::High)
  assert_eq(cf[2].id, "WD-COLLECT-003")
  assert_eq(cf[2].severity, Severity::Medium)
}

///|
test "B5: reject 8-hex prefix pins (07 M6) and re-hash lean-import/file/x-input/x-receipt/proof-receipt (07 M7)" {
  let h_lean = "1111111111111111111111111111111111111111111111111111111111111111"
  let h_ct = "2222222222222222222222222222222222222222222222222222222222222222"
  let h_fb = "3333333333333333333333333333333333333333333333333333333333333333"
  let h_qnt = "4444444444444444444444444444444444444444444444444444444444444444"
  let h_sat = "5555555555555555555555555555555555555555555555555555555555555555"
  let h_src = "1d52a07a99999999888888887777777766666666555555554444444433333333"

  let actual : Map[String, String] = Map([])
  actual["spec/ecdsa_algebra_proofs.lean"] = h_lean
  actual["openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json"] = h_ct
  actual["openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json"] = h_fb
  actual["models/quint/ecdsa_custody.qnt"] = h_qnt
  actual["openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-saturated-receipt.json"] = h_sat
  actual["libs/crypto_field/secp256k1.mbt"] = h_src

  // 07 M6: 8-hex prefix MUST be rejected as HIGH WD-MARS-002
  let m6_mars =
    #|requirement ReqM6:
    #|  drop h `d`
    #|  code_pin "../../../libs/crypto_field/secp256k1.mbt" sha256 "1d52a07a" symbol "fe_mul"
    #|
  let m6_sum = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    m6_mars,
  )
  assert_eq(m6_sum.pins.length(), 1)
  let m6_f = evaluate_mars_checks(m6_sum, actual)
  assert_eq(m6_f.length(), 1)
  assert_eq(m6_f[0].id, "WD-MARS-002")
  assert_eq(m6_f[0].severity, Severity::High)

  // Uppercase 64-hex MUST also be rejected (requires lowercase 64-hex)
  let upper_mars =
    #|requirement ReqUpper:
    #|  drop h `d`
    #|  code_pin "../../../libs/crypto_field/secp256k1.mbt" sha256 "1D52A07A99999999888888887777777766666666555555554444444433333333" symbol "fe_mul"
    #|
  let upper_f = evaluate_mars_checks(
    parse_mars_file("openspec/changes/selune-ecdsa/obligations.mars", upper_mars),
    actual,
  )
  assert_eq(upper_f.length(), 1)
  assert_eq(upper_f[0].id, "WD-MARS-002")

  // Clean full 64-hex for ALL pin directive families -> 0 findings
  let full_clean =
    #|lean-import EcdsaAlgebraProofs from "../../../spec/ecdsa_algebra_proofs.lean" sha256 "1111111111111111111111111111111111111111111111111111111111111111"
    #|requirement ReqAll:
    #|  drop h `d`
    #|  code_pin "../../../libs/crypto_field/secp256k1.mbt" sha256 "1d52a07a99999999888888887777777766666666555555554444444433333333" symbol "fe_mul"
    #|  proof lean_bv_decide `SF-BV-1` receipt "receipts/formal-bridge-impl-receipt.json" sha256 "3333333333333333333333333333333333333333333333333333333333333333"
    #|end
    #|evidence EvCt:
    #|  file "receipts/ecdsa-native-ct-receipt.json" sha256 "2222222222222222222222222222222222222222222222222222222222222222"
    #|  trace "../../../models/quint/ecdsa_custody.qnt"
    #|  x-input.sha256 "4444444444444444444444444444444444444444444444444444444444444444"
    #|  x-receipt.sha256 "2222222222222222222222222222222222222222222222222222222222222222"
    #|  x-receipt.saturated-receipt "receipts/ecdsa-native-ct-saturated-receipt.json"
    #|  x-receipt.saturated-sha256 "5555555555555555555555555555555555555555555555555555555555555555"
    #|end
    #|
  let clean_s = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    full_clean,
  )
  assert_eq(clean_s.pins.length(), 7)
  assert_eq(evaluate_mars_checks(clean_s, actual).length(), 0)
  assert_eq(count_verified_mars_pins(clean_s, actual), 7)

  // 07 M7: tampering lean-import, file, x-input, x-receipt, or proof receipt triggers HIGH WD-MARS-002
  let m7_tampered =
    #|lean-import EcdsaAlgebraProofs from "../../../spec/ecdsa_algebra_proofs.lean" sha256 "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
    #|requirement ReqM7:
    #|  drop h `d`
    #|  proof lean_bv_decide `SF-BV-1` receipt "receipts/formal-bridge-impl-receipt.json" sha256 "0000000000000000000000000000000000000000000000000000000000000000"
    #|end
    #|evidence EvM7:
    #|  file "receipts/ecdsa-native-ct-receipt.json" sha256 "0000000000000000000000000000000000000000000000000000000000000000"
    #|  x-receipt.sha256 "0000000000000000000000000000000000000000000000000000000000000000"
    #|end
    #|
  let m7_s = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    m7_tampered,
  )
  assert_eq(m7_s.pins.length(), 4)
  let m7_f = evaluate_mars_checks(m7_s, actual)
  assert_eq(m7_f.length(), 1)
  assert_eq(m7_f[0].id, "WD-MARS-002")
  assert_eq(m7_f[0].severity, Severity::High)
  assert_true(m7_f[0].evidence.contains("4/4 stale/invalid"))
}

///|
test "B2: content-digest mirror parity catches 07 M5 even when mirror mtime is newer" {
  let sha_orig = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let sha_edited = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let mir_src =
    #|/// Generated mirror
    #|/// MIRROR_SOURCE_SHA256 libs/crypto_field/mont.mbt aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
    #|pub fn stub() -> Unit { () }
    #|
  assert_eq(
    extract_mirror_header_sha256(mir_src, "libs/crypto_field/mont.mbt"),
    Some(sha_orig),
  )

  let ok_pairs : Array[MirrorDigestPair] = [
    {
      source_path: "libs/crypto_field/mont.mbt",
      source_sha256: sha_orig,
      mirror_path: "proofs/crypto/mont_fe9_kernels.mbt",
      mirror_exists: true,
      expected_source_sha256: sha_orig,
      pin_origin: "mirror-header",
    },
  ]
  assert_eq(check_mirror_digest_parity(ok_pairs).length(), 0)
  assert_eq(count_verified_mirror_digests(ok_pairs), 1)

  // 07 M5: edited source -> digest changes regardless of touch/mtime -> HIGH WD-DRIFT-001
  let drifted : Array[MirrorDigestPair] = [
    {
      source_path: "libs/crypto_field/mont.mbt",
      source_sha256: sha_edited,
      mirror_path: "proofs/crypto/mont_fe9_kernels.mbt",
      mirror_exists: true,
      expected_source_sha256: sha_orig,
      pin_origin: "release-manifest.json",
    },
  ]
  let df = check_mirror_digest_parity(drifted)
  assert_eq(df.length(), 1)
  assert_eq(df[0].id, "WD-DRIFT-001")
  assert_eq(df[0].severity, Severity::High)

  // Manifest parser extracts production_sources pins cleanly
  let manifest =
    #|{"production_sources":[{"source_id":"PROD-1","target_path":"libs/crypto_field/mont.mbt","expected_sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}]}
    #|
  let pins = extract_manifest_production_pins(manifest)
  assert_eq(pins.get("libs/crypto_field/mont.mbt"), Some(sha_orig))
}

///|
test "C7 (WD-CAG-005), B8 honest metrics, and F3 --scope crypto filtering" {
  let checklist =
    #|{
    #|  "gates": [
    #|    {
    #|      "id": "CAG-01",
    #|      "silverfire_evidence_paths": ["libs/crypto_field/params.mbt", "openspec/changes/selune-ecdsa/curve-params.json"],
    #|      "receipt_paths": ["openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json"]
    #|    }
    #|  ]
    #|}
    #|
  let refs = extract_checklist_receipt_refs(checklist)
  assert_eq(refs.length(), 2)

  let ok_map : Map[String, ReceiptEntry] = Map([])
  ok_map["openspec/changes/selune-ecdsa/curve-params.json"] = {
    path: "openspec/changes/selune-ecdsa/curve-params.json",
    exists: true,
    content: "{\"ok\":true}",
  }
  ok_map["openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json"] = {
    path: "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json",
    exists: true,
    content: "{\"verdict\":\"Admitted\"}",
  }
  assert_eq(check_checklist_receipt_presence(refs, ok_map).length(), 0)
  assert_eq(count_verified_checklist_receipts(refs, ok_map), (2, 2))

  // Removing a cited receipt raises HIGH WD-CAG-005
  let missing_map : Map[String, ReceiptEntry] = Map([])
  missing_map["openspec/changes/selune-ecdsa/curve-params.json"] = {
    path: "openspec/changes/selune-ecdsa/curve-params.json",
    exists: true,
    content: "{\"ok\":true}",
  }
  missing_map["openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json"] = {
    path: "openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json",
    exists: false,
    content: "",
  }
  let mf = check_checklist_receipt_presence(refs, missing_map)
  assert_eq(mf.length(), 1)
  assert_eq(mf[0].id, "WD-CAG-005")
  assert_eq(mf[0].severity, Severity::High)

  // --scope crypto keeps crypto/MARS/receipt findings and drops host-safety/non-crypto findings
  let mixed : Array[Finding] = [
    {
      id: "WD-HOST-TMP",
      category: "host-safety",
      severity: Severity::Medium,
      title: "tmp",
      evidence: "",
      remediation: "",
    },
    {
      id: "WD-CAG-005",
      category: "crypto-checklist",
      severity: Severity::High,
      title: "missing receipt",
      evidence: "",
      remediation: "",
    },
    {
      id: "WD-MARS-002",
      category: "mars-code-pin",
      severity: Severity::High,
      title: "stale pin",
      evidence: "",
      remediation: "",
    },
  ]
  let crypto_only = filter_findings_by_scope(mixed, "crypto")
  assert_eq(crypto_only.length(), 2)
  assert_eq(crypto_only[0].id, "WD-CAG-005")
  assert_eq(crypto_only[1].id, "WD-MARS-002")

  // Honest B8 rendering includes identifier-only caveat & exact counts
  let rep = build_tick_report_with_metrics(
    "2026-12-01T12:00:00Z",
    1,
    "/repo",
    HostSnapshot::clean(),
    [],
    {
      scope: "crypto",
      cag_ids_present: 36,
      cag_ids_expected: 36,
      cag_receipts_verified: 8,
      cag_receipts_total: 8,
      mars_pins_verified: 54,
      mars_pins_total: 54,
      mirror_digests_verified: 3,
      mirror_digests_total: 3,
    },
  )
  let md = render_markdown_tick(rep)
  let js = render_json_report(rep)
  let gt = render_gate_table(rep, false)
  assert_true(md.contains("not proof closure"))
  assert_true(md.contains("36/36"))
  assert_true(js.contains("\"cag_ids_note\":\"identifier_presence_only_not_proof_status\""))
  assert_true(gt.contains("scope=crypto"))
  assert_true(gt.contains("cag_ids=36/36(id-only)"))
}

///|
test "WD-GIT-001 stale local branches: 0 PASS, 2 MEDIUM, 6 HIGH, active worktree excluded" {
  // 0 stale branches (only master / main) => PASS
  assert_eq(check_stale_branches(["master"], ["master"]).length(), 0)
  assert_eq(check_stale_branches(["master", "main"], []).length(), 0)

  // Active worktree branch excluded (both direct helper and porcelain parser)
  let porcelain =
    #|worktree /repo
    #|HEAD 1111111111111111111111111111111111111111
    #|branch refs/heads/master
    #|
    #|worktree /repo-wt-active
    #|HEAD 2222222222222222222222222222222222222222
    #|branch refs/heads/feat/active-lane
    #|
    #|worktree /repo-wt-detached
    #|HEAD 3333333333333333333333333333333333333333
    #|detached
    #|
  let active_wt = parse_worktree_branches(porcelain)
  assert_eq(active_wt.length(), 2)
  assert_eq(active_wt[0], "master")
  assert_eq(active_wt[1], "feat/active-lane")
  let clean_from_git = check_stale_branches_from_git_outputs(
    "master\nfeat/active-lane\n",
    porcelain,
  )
  assert_eq(clean_from_git.length(), 0)

  // 2 stale branches => MEDIUM WD-GIT-001 naming both branches and recommending `git branch -d`
  let two_stale = check_stale_branches_from_git_outputs(
    "master\nfeat/active-lane\nold/merged-b\nold/merged-a\n",
    porcelain,
  )
  assert_eq(two_stale.length(), 1)
  assert_eq(two_stale[0].id, "WD-GIT-001")
  assert_eq(two_stale[0].severity, Severity::Medium)
  assert_true(two_stale[0].evidence.contains("2 stale local branch(es)"))
  assert_true(two_stale[0].evidence.contains("old/merged-a"))
  assert_true(two_stale[0].evidence.contains("old/merged-b"))
  assert_false(two_stale[0].evidence.contains("feat/active-lane"))
  assert_true(two_stale[0].remediation.contains("git branch -d <branch>"))

  // Boundary: 5 stale branches => MEDIUM
  let five_stale = check_stale_branches(
    ["master", "b1", "b2", "b3", "b4", "b5", "feat/active-lane"],
    ["master", "feat/active-lane"],
  )
  assert_eq(five_stale.length(), 1)
  assert_eq(five_stale[0].id, "WD-GIT-001")
  assert_eq(five_stale[0].severity, Severity::Medium)

  // 6 stale branches => HIGH WD-GIT-001 naming all 6 branches
  let six_stale = check_stale_branches(
    ["master", "b6", "b2", "b4", "b1", "b5", "b3"],
    ["master"],
  )
  assert_eq(six_stale.length(), 1)
  assert_eq(six_stale[0].id, "WD-GIT-001")
  assert_eq(six_stale[0].severity, Severity::High)
  assert_true(six_stale[0].evidence.contains("6 stale local branch(es)"))
  assert_true(six_stale[0].evidence.contains("b1, b2, b3, b4, b5, b6"))
  assert_true(six_stale[0].remediation.contains("git branch -d <branch>"))

  // Scope filtering: kept in "all", omitted in "crypto"
  assert_eq(filter_findings_by_scope(six_stale, "all").length(), 1)
  assert_eq(filter_findings_by_scope(six_stale, "crypto").length(), 0)
}

///|
test "parse_mars_file skips keywords inside quoted mutant labels before matching file/sha256" {
  let sample =
    #|quint EcdsaCustody:
    #|  mutant "M13: Store anti-rollback anchor inside journal instead of external file" file "../../../models/quint/ecdsa_custody_mutants/m13_anchor_inside_journal.qnt" sha256 "1476869204b755f98d8add9f2d2c07b114d19f4f42061b98ba12e4c7f805f956" main ecdsa_custody_m13_anchor_inside_journal expect violates invReloadMatchesStoredQAndPolicy, invAll
    #|end
    #|
  let summary = parse_mars_file(
    "openspec/changes/selune-ecdsa/obligations.mars",
    sample,
  )
  assert_eq(summary.pins.length(), 1)
  assert_eq(
    summary.pins[0].resolved_target,
    "models/quint/ecdsa_custody_mutants/m13_anchor_inside_journal.qnt",
  )
  assert_eq(
    summary.pins[0].expected_sha256,
    "1476869204b755f98d8add9f2d2c07b114d19f4f42061b98ba12e4c7f805f956",
  )
}

///|
test "SF-01 WD-CAG-006 enforces branchless fixed-window RFC 6979 and curve-order allowlists across C11, MoonBit, and WASM" {
  // 1. Clean helper-based C11 mbcrypto.c (including accelerated vault sign path) => 0 findings
  let clean_c_helper =
    #|static int mbcrypto_is_supported_curve_order_be32(const uint8_t order_be32[32]);
    #|static const mbcrypto_curve_order_t *mbcrypto_curve_order_for_id(uint32_t curve_id) {
    #|    if (curve_id == 1U) { return &CURVE_ORDER_SECP256K1; }
    #|    if (curve_id == 2U) { return &CURVE_ORDER_P256; }
    #|    return NULL;
    #|}
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    if (!mbcrypto_is_supported_curve_order_be32(order_be32)) {
    #|        return err;
    #|    }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|    }
    #|    return ok;
    #|}
    #|static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
    #|    uint32_t curve_id, uint32_t retry_idx)
    #|{
    #|    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    #|    if (curve == NULL) { return err; }
    #|    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) { return err; }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        mbcrypto_rfc6979_select_candidate_ct(k_be, V, curve->n, retry_idx, &accepted, &found_mask);
    #|    }
    #|    return ok;
    #|}
    #|static int mbcrypto_is_supported_curve_order_be32(const uint8_t order_be32[32]) {
    #|    return mbcrypto_ct_equal32(order_be32, CURVE_ORDER_SECP256K1.order_be32) |
    #|           mbcrypto_ct_equal32(order_be32, CURVE_ORDER_P256.order_be32);
    #|}
    #|
  assert_eq(
    check_rfc6979_ct_hygiene("libs/crypto_ffi/csrc/mbcrypto.c", clean_c_helper).length(),
    0,
  )

  // Clean inline-allowlist C11 mbcrypto.c (including accelerated vault sign path) => 0 findings
  let clean_c_inline =
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    if (!(ct_eq32(order_be32, CURVE_ORDER_SECP256K1.order_be32) |
    #|          ct_eq32(order_be32, CURVE_ORDER_P256.order_be32))) {
    #|        return err;
    #|    }
    #|    mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|    return ok;
    #|}
    #|static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
    #|    uint32_t curve_id, uint32_t retry_idx)
    #|{
    #|    if (curve_id != 1U && curve_id != 2U) { (void)CURVE_ORDER_SECP256K1; (void)CURVE_ORDER_P256; return err; }
    #|    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) { return err; }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        mbcrypto_rfc6979_select_candidate_ct(k_be, V, curve->n, retry_idx, &accepted, &found_mask);
    #|    }
    #|    return ok;
    #|}
    #|
  assert_eq(
    check_rfc6979_ct_hygiene("libs/crypto_ffi/csrc/mbcrypto.c", clean_c_inline).length(),
    0,
  )

  // Clean MoonBit secret_rfc6979.mbt => 0 findings
  let clean_mbt =
    #|const SECRET_RFC6979_FIXED_EXTRA_ROUNDS : Int = 3
    #|fn secret_derive_rfc6979_u256(
    #|  secret : @core.U256,
    #|  digest : @crypto_types.Digest32,
    #|  order : @core.U256,
    #|  retry_idx : Int,
    #|) -> Result[@core.U256, @crypto_types.ProtocolErrorCode] {
    #|  let is_supported = @core.ct_eq_u256(order, k_secp256k1_n).bit_or(@core.ct_eq_u256(order, k_p256_n))
    #|  if !is_supported.to_bool() { return Err(InvalidEncoding) }
    #|  let fixed_steps = retry_idx + 1 + SECRET_RFC6979_FIXED_EXTRA_ROUNDS
    #|  for _step = 0; _step < fixed_steps; _step = _step + 1 {
    #|    let valid = is_nonzero.bit_and(is_lt_order)
    #|    selected = @core.ct_select_u256(take, cand, selected)
    #|  }
    #|  Ok(selected)
    #|}
    #|
  assert_eq(
    check_rfc6979_ct_hygiene("libs/crypto_field/secret_rfc6979.mbt", clean_mbt).length(),
    0,
  )

  // Clean WASM hedged_nonce.mbt => 0 findings
  let clean_wasm =
    #|const HEDGED_RFC6979_FIXED_EXTRA_ROUNDS : Int = 3
    #|fn rfc6979_sha256_core_internal(
    #|  secret_d : @core.U256,
    #|  digest32 : FixedArray[Byte],
    #|  order : @core.U256,
    #|  extra_a : FixedArray[Byte]?,
    #|  retry_idx : Int,
    #|) -> Result[@core.U256, Int] {
    #|  let ok_order = @core.ct_eq_u256(order, @field.secp256k1_n()).bit_or(@core.ct_eq_u256(order, @field.p256_n()))
    #|  if !ok_order.to_bool() { return Err(ERR_INVALID_REQUEST) }
    #|  let fixed_steps = retry_idx + 1 + HEDGED_RFC6979_FIXED_EXTRA_ROUNDS
    #|  for _step = 0; _step < fixed_steps; _step = _step + 1 {
    #|    let valid = is_nonzero.bit_and(is_lt_order)
    #|    selected = @core.ct_select_u256(take, cand, selected)
    #|  }
    #|  Ok(selected)
    #|}
    #|
  assert_eq(
    check_rfc6979_ct_hygiene("libs/crypto_wasm_signer/hedged_nonce.mbt", clean_wasm).length(),
    0,
  )

  // Unrelated path ignored
  assert_eq(
    check_rfc6979_ct_hygiene("libs/other/foo.mbt", "if is_nonzero.bit_and(is_lt_order).to_bool() {}").length(),
    0,
  )

  // 2. Re-introducing `if (valid == 1ULL)` in mbcrypto.c => HIGH WD-CAG-006
  let bad_c_branch =
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    if (!(ct_eq32(order_be32, CURVE_ORDER_SECP256K1.order_be32) |
    #|          ct_eq32(order_be32, CURVE_ORDER_P256.order_be32))) {
    #|        return err;
    #|    }
    #|    mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|    if (valid == 1ULL) { break; }
    #|    return ok;
    #|}
    #|
  let fc1 = check_rfc6979_ct_hygiene("libs/crypto_ffi/csrc/mbcrypto.c", bad_c_branch)
  assert_eq(fc1.length(), 1)
  assert_eq(fc1[0].id, "WD-CAG-006")
  assert_eq(fc1[0].severity, Severity::High)
  assert_true(fc1[0].evidence.contains("if (valid"))

  // 3. Removing curve-order allowlist validation in mbcrypto.c (even if constants exist elsewhere) => HIGH WD-CAG-006
  let bad_c_no_allowlist =
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    load_u256_be_to_le4(order_be32, order);
    #|    if ((order[3] >> 63) == 0ULL) { return err; }
    #|    mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|    return ok;
    #|}
    #|static const int CURVE_ORDER_SECP256K1 = 1;
    #|static const int CURVE_ORDER_P256 = 2;
    #|
  let fc2 = check_rfc6979_ct_hygiene("libs/crypto_ffi/csrc/mbcrypto.c", bad_c_no_allowlist)
  assert_eq(fc2.length(), 1)
  assert_eq(fc2[0].id, "WD-CAG-006")
  assert_eq(fc2[0].severity, Severity::High)
  assert_true(fc2[0].evidence.contains("allowlist"))

  // 4. Omitting mbcrypto_rfc6979_select_candidate_ct in mbcrypto.c => HIGH WD-CAG-006
  let bad_c_no_sel =
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    if (!(ct_eq32(order_be32, CURVE_ORDER_SECP256K1.order_be32) |
    #|          ct_eq32(order_be32, CURVE_ORDER_P256.order_be32))) {
    #|        return err;
    #|    }
    #|    return ok;
    #|}
    #|
  let fc3 = check_rfc6979_ct_hygiene("libs/crypto_ffi/csrc/mbcrypto.c", bad_c_no_sel)
  assert_eq(fc3.length(), 1)
  assert_eq(fc3[0].id, "WD-CAG-006")
  assert_eq(fc3[0].severity, Severity::High)
  assert_true(fc3[0].evidence.contains("mbcrypto_rfc6979_select_candidate_ct"))

  // 5. Re-introducing early break in secret_rfc6979.mbt => HIGH WD-CAG-006
  let bad_mbt_branch =
    #|fn secret_derive_rfc6979_u256(order : @core.U256, retry_idx : Int) -> Result[@core.U256, Int] {
    #|  let ok_ord = @core.ct_eq_u256(order, k_secp256k1_n).bit_or(@core.ct_eq_u256(order, k_p256_n))
    #|  let fixed_steps = retry_idx + 1 + SECRET_RFC6979_FIXED_EXTRA_ROUNDS
    #|  if is_nonzero.bit_and(is_lt_order).to_bool() {
    #|    break
    #|  }
    #|  Ok(order)
    #|}
    #|
  let fm1 = check_rfc6979_ct_hygiene("libs/crypto_field/secret_rfc6979.mbt", bad_mbt_branch)
  assert_eq(fm1.length(), 1)
  assert_eq(fm1[0].id, "WD-CAG-006")
  assert_eq(fm1[0].severity, Severity::High)
  assert_true(fm1[0].evidence.contains("is_nonzero.bit_and(is_lt_order).to_bool()"))

  // 6. Removing order allowlist or FIXED_EXTRA_ROUNDS in secret_rfc6979.mbt => HIGH WD-CAG-006
  let bad_mbt_missing =
    #|fn secret_derive_rfc6979_u256(order : @core.U256, retry_idx : Int) -> Result[@core.U256, Int] {
    #|  let _ = retry_idx
    #|  Ok(order)
    #|}
    #|
  let fm2 = check_rfc6979_ct_hygiene("libs/crypto_field/secret_rfc6979.mbt", bad_mbt_missing)
  assert_eq(fm2.length(), 1)
  assert_eq(fm2[0].id, "WD-CAG-006")
  assert_true(fm2[0].evidence.contains("FIXED_EXTRA_ROUNDS"))
  assert_true(fm2[0].evidence.contains("k_secp256k1_n"))

  // 7. Re-introducing early break in hedged_nonce.mbt => HIGH WD-CAG-006
  let bad_wasm_branch =
    #|fn rfc6979_sha256_core_internal(order : @core.U256, retry_idx : Int) -> Result[@core.U256, Int] {
    #|  let ok_ord = @core.ct_eq_u256(order, @field.secp256k1_n()).bit_or(@core.ct_eq_u256(order, @field.p256_n()))
    #|  let fixed_steps = retry_idx + 1 + HEDGED_RFC6979_FIXED_EXTRA_ROUNDS
    #|  if is_nonzero.bit_and(is_lt_order).to_bool() {
    #|    break
    #|  }
    #|  Ok(order)
    #|}
    #|
  let fw1 = check_rfc6979_ct_hygiene("libs/crypto_wasm_signer/hedged_nonce.mbt", bad_wasm_branch)
  assert_eq(fw1.length(), 1)
  assert_eq(fw1[0].id, "WD-CAG-006")
  assert_eq(fw1[0].severity, Severity::High)

  // 8. Removing curve-order allowlist in hedged_nonce.mbt => HIGH WD-CAG-006
  let bad_wasm_no_order =
    #|fn rfc6979_sha256_core_internal(order : @core.U256, retry_idx : Int) -> Result[@core.U256, Int] {
    #|  let fixed_steps = retry_idx + 1 + HEDGED_RFC6979_FIXED_EXTRA_ROUNDS
    #|  Ok(order)
    #|}
    #|
  let fw2 = check_rfc6979_ct_hygiene("libs/crypto_wasm_signer/hedged_nonce.mbt", bad_wasm_no_order)
  assert_eq(fw2.length(), 1)
  assert_eq(fw2[0].id, "WD-CAG-006")
  assert_true(fw2[0].evidence.contains("secp256k1_n"))

  // 8b. Re-introducing post-window secret-dependent tail loop across C11, MoonBit, and WASM => HIGH WD-CAG-006
  let bad_c_tail =
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32], uint32_t retry_idx)
    #|{
    #|    if (!(ct_eq32(order_be32, CURVE_ORDER_SECP256K1.order_be32) |
    #|          ct_eq32(order_be32, CURVE_ORDER_P256.order_be32))) {
    #|        return err;
    #|    }
    #|    uint32_t fixed_steps = retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;
    #|    for (uint32_t step = 0U; step < fixed_steps; ++step) {
    #|        mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|    }
    #|    if (mbcrypto_ct_value_barrier_u64(found_mask) == 0ULL) {
    #|        for (uint32_t step = fixed_steps; step < 128U; ++step) {
    #|            mbcrypto_rfc6979_select_candidate_ct(k_out, V, order, retry_idx, &accepted, &found_mask);
    #|        }
    #|    }
    #|    return ok;
    #|}
    #|
  let fc_tail = check_rfc6979_ct_hygiene("libs/crypto_ffi/csrc/mbcrypto.c", bad_c_tail)
  assert_eq(fc_tail.length(), 1)
  assert_eq(fc_tail[0].id, "WD-CAG-006")
  assert_eq(fc_tail[0].severity, Severity::High)
  assert_true(fc_tail[0].evidence.contains("tail loop"))

  let bad_mbt_tail =
    #|fn secret_derive_rfc6979_u256(order : @core.U256, retry_idx : Int) -> Result[@core.U256, Int] {
    #|  let ok_ord = @core.ct_eq_u256(order, k_secp256k1_n).bit_or(@core.ct_eq_u256(order, k_p256_n))
    #|  let fixed_steps = retry_idx + 1 + SECRET_RFC6979_FIXED_EXTRA_ROUNDS
    #|  if !found_choice.to_bool() {
    #|    for _step = fixed_steps; _step < 128; _step = _step + 1 {
    #|      ()
    #|    }
    #|  }
    #|  Ok(order)
    #|}
    #|
  let fm_tail = check_rfc6979_ct_hygiene("libs/crypto_field/secret_rfc6979.mbt", bad_mbt_tail)
  assert_eq(fm_tail.length(), 1)
  assert_eq(fm_tail[0].id, "WD-CAG-006")
  assert_eq(fm_tail[0].severity, Severity::High)
  assert_true(fm_tail[0].evidence.contains("tail loop"))

  let bad_wasm_tail =
    #|fn rfc6979_sha256_core_internal(order : @core.U256, retry_idx : Int) -> Result[@core.U256, Int] {
    #|  let ok_ord = @core.ct_eq_u256(order, @field.secp256k1_n()).bit_or(@core.ct_eq_u256(order, @field.p256_n()))
    #|  let fixed_steps = retry_idx + 1 + HEDGED_RFC6979_FIXED_EXTRA_ROUNDS
    #|  if !found_choice.to_bool() {
    #|    for _step = fixed_steps; _step < 128; _step = _step + 1 {
    #|      ()
    #|    }
    #|  }
    #|  Ok(order)
    #|}
    #|
  let fw_tail = check_rfc6979_ct_hygiene("libs/crypto_wasm_signer/hedged_nonce.mbt", bad_wasm_tail)
  assert_eq(fw_tail.length(), 1)
  assert_eq(fw_tail[0].id, "WD-CAG-006")
  assert_eq(fw_tail[0].severity, Severity::High)
  assert_true(fw_tail[0].evidence.contains("tail loop"))

  // 9. Included in `--scope crypto` and referenced in session brief
  assert_eq(filter_findings_by_scope(fc1, "crypto").length(), 1)
  let brief = render_session_brief("/repo", "docs/warden/WARDEN-LOG.md", 5)
  assert_true(brief.contains("WD-CAG-001..006"))
  assert_true(brief.contains("WD-API-001"))
  assert_true(brief.contains("WD-ERR-001"))
  assert_true(brief.contains("WD-ARENA-001"))
}

///|
test "WD-API-001 flags secret Bytes escapes, unredacted scalar Debug, and mutable AdditionChain" {
  // 1. Clean .mbti without secret->Bytes escape => 0 findings
  let clean_mbti =
    #|pub fn[T] with_scoped_secret(Bytes, (ScopedSecretBuffer) -> T raise) -> T raise
    #|pub fn BorrowedByteSlice::to_owned_bytes(Self) -> Bytes raise BorrowedViewError
    #|pub fn ScopedSecretBuffer::from_bytes(Bytes) -> Self raise CryptoError
    #|pub fn ScopedSecretBuffer::read(Self) -> FixedArray[Byte] raise CryptoError
    #|pub fn ScopedSecretBuffer::ecdsa_sign_s_secp256k1(Self, Self, Bytes, Bytes, normalize_low_s? : Bool) -> GuardedSignScalarResult raise CryptoError
    #|pub fn VaultHandleP256::sign_s_rfc6979_ct(Self, Bytes, Bytes, retry_idx? : UInt32, normalize_low_s? : Bool) -> GuardedSignScalarResult raise CryptoError
    #|pub fn VaultHandleSecp256k1::wipe_and_free(Self) -> Unit raise CryptoError
    #|
  assert_eq(
    check_negative_crypto_api("libs/crypto_ffi/pkg.generated.mbti", clean_mbti).length(),
    0,
  )

  // 2. ScopedSecretBuffer::read_bytes(Self) -> Bytes => HIGH WD-API-001
  let bad_mbti_scoped = clean_mbti +
    "pub fn ScopedSecretBuffer::read_bytes(Self) -> Bytes raise CryptoError\n"
  let fa1 = check_negative_crypto_api(
    "libs/crypto_ffi/pkg.generated.mbti",
    bad_mbti_scoped,
  )
  assert_eq(fa1.length(), 1)
  assert_eq(fa1[0].id, "WD-API-001")
  assert_eq(fa1[0].severity, Severity::High)
  assert_true(fa1[0].evidence.contains("read_bytes"))

  // 3. VaultHandle method or free function returning Bytes => HIGH WD-API-001
  let bad_mbti_vault =
    #|pub fn VaultHandleP256::export_raw(Self) -> Bytes raise CryptoError
    #|pub fn dump_vault(VaultHandleSecp256k1) -> Bytes
    #|
  let fa2 = check_negative_crypto_api(
    "libs/crypto_ffi/pkg.generated.mbti",
    bad_mbti_vault,
  )
  assert_eq(fa2.length(), 1)
  assert_eq(fa2[0].id, "WD-API-001")
  assert_true(fa2[0].evidence.contains("2 violation(s)"))

  // 4. Clean redacted scalar structs (comments mentioning Debug + Fp/LowS #derive(Debug)) => 0 findings
  let clean_secp =
    #|#derive(Debug)
    #|pub struct FpSecp256k1 {
    #|  priv inner : @core.U256
    #|}
    #|///|
    #|/// Implements redacted Debug so scalar material cannot leak.
    #|pub struct FnSecp256k1 {
    #|  priv inner : @core.U256
    #|}
    #|///|
    #|/// Implements redacted Debug.
    #|pub struct NonZeroScalarSecp256k1 {
    #|  priv inner : FnSecp256k1
    #|}
    #|#derive(Debug)
    #|pub struct LowSScalarSecp256k1 {
    #|  priv inner : NonZeroScalarSecp256k1
    #|}
    #|
  assert_eq(
    check_negative_crypto_api("libs/crypto_field/secp256k1.mbt", clean_secp).length(),
    0,
  )

  // 5. #derive(Eq, Debug) on FnSecp256k1 / NonZeroScalarP256 => HIGH WD-API-001
  let bad_secp_dbg =
    #|#derive(Eq, Debug)
    #|pub struct FnSecp256k1 {
    #|  priv inner : @core.U256
    #|}
    #|
  let fa3 = check_negative_crypto_api(
    "libs/crypto_field/secp256k1.mbt",
    bad_secp_dbg,
  )
  assert_eq(fa3.length(), 1)
  assert_eq(fa3[0].id, "WD-API-001")
  assert_true(fa3[0].evidence.contains("FnSecp256k1"))

  let bad_p256_dbg =
    #|#derive(Debug)
    #|pub struct FnP256 {
    #|  priv mont : @core.U256
    #|}
    #|pub struct NonZeroScalarP256 {
    #|  priv inner : FnP256
    #|} derive(Debug)
    #|
  let fa4 = check_negative_crypto_api(
    "libs/crypto_field/p256.mbt",
    bad_p256_dbg,
  )
  assert_eq(fa4.length(), 1)
  assert_eq(fa4[0].id, "WD-API-001")
  assert_true(fa4[0].evidence.contains("FnP256"))
  assert_true(fa4[0].evidence.contains("NonZeroScalarP256"))

  // 6. AdditionChain: private ops or ReadOnlyArray passes; pub(all) Array[ChainOp] fails HIGH
  let clean_params_priv =
    #|pub struct AdditionChain {
    #|  priv ops : Array[ChainOp]
    #|  out_slot : Int
    #|}
    #|
  assert_eq(
    check_negative_crypto_api("libs/crypto_field/params.mbt", clean_params_priv).length(),
    0,
  )
  let clean_params_ro =
    #|pub(all) struct AdditionChain {
    #|  ops : ReadOnlyArray[ChainOp]
    #|  out_slot : Int
    #|}
    #|
  assert_eq(
    check_negative_crypto_api("libs/crypto_field/params.mbt", clean_params_ro).length(),
    0,
  )
  let bad_params =
    #|#derive(Eq, Debug)
    #|pub(all) struct AdditionChain {
    #|  ops : Array[ChainOp]
    #|  out_slot : Int
    #|}
    #|
  let fa5 = check_negative_crypto_api("libs/crypto_field/params.mbt", bad_params)
  assert_eq(fa5.length(), 1)
  assert_eq(fa5[0].id, "WD-API-001")
  assert_eq(fa5[0].severity, Severity::High)
  assert_true(fa5[0].evidence.contains("AdditionChain"))

  // Included in --scope crypto
  assert_eq(filter_findings_by_scope(fa1, "crypto").length(), 1)
}

///|
test "WD-ERR-001 flags discarded wipe/load_into/ftruncate statuses and unchecked Makefile loops" {
  // 1. secret_arena.mbt: checked status passes; let _ / ignore discards fail HIGH
  let clean_arena =
    #|pub fn wipe_free(self : ScopedSecretBuffer) -> Unit raise CryptoError {
    #|  // let _ = ffi_secret_wipe_free(buf.raw)
    #|  let st = unpack_status(ffi_secret_wipe_free(self.raw))
    #|  if st.code != 0U { raise StatusError(code=st.code, detail=st.detail) }
    #|}
    #|
  assert_eq(
    check_error_discard_and_shell_loops(
      "libs/crypto_ffi/secret_arena.mbt",
      clean_arena,
    ).length(),
    0,
  )
  let bad_arena =
    #|pub fn from_bytes(secret : Bytes) -> ScopedSecretBuffer raise CryptoError {
    #|  let buf = alloc(secret.length())
    #|  errdefer {
    #|    let _ = ffi_secret_wipe_free(buf.raw)
    #|  }
    #|  buf
    #|}
    #|
  let fe1 = check_error_discard_and_shell_loops(
    "libs/crypto_ffi/secret_arena.mbt",
    bad_arena,
  )
  assert_eq(fe1.length(), 1)
  assert_eq(fe1[0].id, "WD-ERR-001")
  assert_eq(fe1[0].severity, Severity::High)
  assert_true(fe1[0].evidence.contains("ffi_secret_wipe"))

  // 2. fast_*.mbt: fail-closed load_into passes; let _ = *.load_into( fails HIGH; wbtest exempt
  let clean_fast =
    #|fn load_pt() -> Unit {
    #|  if !jz.load_into(0, cur) { abort("fe9_table_index_out_of_bounds") }
    #|}
    #|
  assert_eq(
    check_error_discard_and_shell_loops(
      "libs/crypto_curve/fast_secp256k1.mbt",
      clean_fast,
    ).length(),
    0,
  )
  let bad_fast =
    #|fn load_pt() -> Unit {
    #|  let _ = tbl.g_x.load_into(idx, px)
    #|}
    #|
  let fe2 = check_error_discard_and_shell_loops(
    "libs/crypto_curve/fast_p256.mbt",
    bad_fast,
  )
  assert_eq(fe2.length(), 1)
  assert_eq(fe2[0].id, "WD-ERR-001")
  assert_true(fe2[0].evidence.contains(".load_into("))
  assert_eq(
    check_error_discard_and_shell_loops(
      "libs/crypto_curve/fast_p256_wbtest.mbt",
      bad_fast,
    ).length(),
    0,
  )

  // 3. custody_fs_stub.c: checked while(ftruncate(...) != 0) passes; (void)_tr / ignored fails HIGH
  let clean_custody =
    #|/* ftruncate rollback must verify status */
    #|static int32_t wal_rollback(int32_t fd, off_t old_size) {
    #|  while (ftruncate(fd, old_size) != 0) {
    #|    if (errno == EINTR) continue;
    #|    return -2;
    #|  }
    #|  return -1;
    #|}
    #|
  assert_eq(
    check_error_discard_and_shell_loops(
      "libs/crypto_custody/custody_fs_stub.c",
      clean_custody,
    ).length(),
    0,
  )
  let bad_custody_tr =
    #|static int32_t wal_rollback(int32_t fd, off_t old_size) {
    #|  int _tr = ftruncate(fd, old_size);
    #|  (void)_tr;
    #|  return -1;
    #|}
    #|
  let fe3 = check_error_discard_and_shell_loops(
    "libs/crypto_custody/custody_fs_stub.c",
    bad_custody_tr,
  )
  assert_eq(fe3.length(), 1)
  assert_eq(fe3[0].id, "WD-ERR-001")
  assert_true(fe3[0].evidence.contains("(void)_tr"))

  let bad_custody_bare =
    #|static int32_t wal_rollback(int32_t fd, off_t old_size) {
    #|  ftruncate(fd, old_size);
    #|  return -1;
    #|}
    #|
  let fe4 = check_error_discard_and_shell_loops(
    "libs/crypto_custody/custody_fs_stub.c",
    bad_custody_bare,
  )
  assert_eq(fe4.length(), 1)
  assert_eq(fe4[0].id, "WD-ERR-001")
  assert_true(fe4[0].evidence.contains("ftruncate"))

  // 4. libs/crypto_jasmin/Makefile: set -euo pipefail or || exit 1 passes; unchecked loop fails HIGH
  let clean_mk =
    "check-jasmin-x86: a.jazz\n" +
    "\t@set -euo pipefail; \\\n" +
    "\tfor s in f1 f2; do \\\n" +
    "\t\t$(JASMIN_CT) --doit --slice=\"$$s\" a.jazz; \\\n" +
    "\t\t$(JASMIN_CT) --sct --slice=\"$$s\" a.jazz; \\\n" +
    "\tdone\n" +
    "check-jasmin-arm: b.jazz\n" +
    "\tfor s in g1 g2; do \\\n" +
    "\t\t$(JASMIN_CT) --doit --slice=\"$$s\" b.jazz || exit 1; \\\n" +
    "\t\t$(JASMIN_CT) --sct --slice=\"$$s\" b.jazz || exit 1; \\\n" +
    "\tdone\n"
  assert_eq(
    check_error_discard_and_shell_loops("libs/crypto_jasmin/Makefile", clean_mk).length(),
    0,
  )

  let bad_mk_unchecked =
    "check-jasmin-x86: a.jazz\n" +
    "\tfor s in f1 f2; do \\\n" +
    "\t\t$(JASMIN_CT) --doit --slice=\"$$s\" a.jazz; \\\n" +
    "\t\t$(JASMIN_CT) --sct --slice=\"$$s\" a.jazz; \\\n" +
    "\tdone\n"
  let fe5 = check_error_discard_and_shell_loops(
    "libs/crypto_jasmin/Makefile",
    bad_mk_unchecked,
  )
  assert_eq(fe5.length(), 1)
  assert_eq(fe5[0].id, "WD-ERR-001")
  assert_eq(fe5[0].severity, Severity::High)
  assert_true(fe5[0].evidence.contains("check-jasmin-x86"))

  // Partial || exit 1 (first command unchecked) ALSO fails HIGH
  let bad_mk_partial =
    "check-jasmin-x86: a.jazz\n" +
    "\tfor s in f1 f2; do \\\n" +
    "\t\t$(JASMIN_CT) --doit --slice=\"$$s\" a.jazz; \\\n" +
    "\t\t$(JASMIN_CT) --sct --slice=\"$$s\" a.jazz || exit 1; \\\n" +
    "\tdone\n"
  let fe6 = check_error_discard_and_shell_loops(
    "libs/crypto_jasmin/Makefile",
    bad_mk_partial,
  )
  assert_eq(fe6.length(), 1)
  assert_eq(fe6[0].id, "WD-ERR-001")

  // Included in --scope crypto
  assert_eq(filter_findings_by_scope(fe5, "crypto").length(), 1)
}

///|
test "WD-ARENA-001 enforces 768U workspace slot floor and zero stack secret arrays in mbcrypto" {
  // 1. Header floor >= 768U passes; < 768U or missing fails HIGH
  assert_eq(
    check_secret_workspace_stack_escape(
      "libs/crypto_ffi/csrc/mbcrypto.h",
      "#define MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES 768U\n",
    ).length(),
    0,
  )
  let fh_small = check_secret_workspace_stack_escape(
    "libs/crypto_ffi/csrc/mbcrypto.h",
    "#define MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES 512U\n",
  )
  assert_eq(fh_small.length(), 1)
  assert_eq(fh_small[0].id, "WD-ARENA-001")
  assert_eq(fh_small[0].severity, Severity::High)

  let fh_missing = check_secret_workspace_stack_escape(
    "libs/crypto_ffi/csrc/mbcrypto.h",
    "#define MBCRYPTO_ABI_VERSION 1U\n",
  )
  assert_eq(fh_missing.length(), 1)
  assert_eq(fh_missing[0].id, "WD-ARENA-001")

  // 2. Clean guarded workspace C functions (including public uint64_t order[4]) => 0 findings
  let clean_c =
    #|static void mbcrypto_hmac_sha256_k32_ws(
    #|    sf_hmac_k32_scratch_t *hs, uint32_t sha_w[64], const uint8_t key32[32],
    #|    const uint8_t *m1, size_t l1, uint8_t out32[32])
    #|{
    #|    sha256_init(&hs->ctx);
    #|    sha256_update_ws(&hs->ctx, hs->pad, 64U, sha_w);
    #|    sha256_final_ws(&hs->ctx, hs->tmp_out, sha_w);
    #|    memcpy(out32, hs->tmp_out, 32U);
    #|}
    #|static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    #|    const uint8_t order_be32[32])
    #|{
    #|    uint64_t order[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    #|    sf_sign_workspace_t *ws = NULL;
    #|    mbcrypto_hmac_sha256_k32_ws(&ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K, ws->phase.drbg.V, 32U, ws->phase.drbg.V);
    #|    return make_status(0U, 0U);
    #|}
    #|static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
    #|    uint32_t domain, uint32_t curve_id)
    #|{
    #|    sf_sign_workspace_t *ws = NULL;
    #|    const uint8_t marker0 = 0x00U;
    #|    if (domain == curve_id) {
    #|        mbcrypto_hmac_sha256_k32_ws(&ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K, &marker0, 1U, ws->phase.drbg.K);
    #|    }
    #|    return make_status(0U, 0U);
    #|}
    #|
  assert_eq(
    check_secret_workspace_stack_escape(
      "libs/crypto_ffi/csrc/mbcrypto.c",
      clean_c,
    ).length(),
    0,
  )

  // 3. Re-introducing local stack secret arrays (x[32], K[32], V[32], k_out[32]) inside if (a == b) block => HIGH WD-ARENA-001
  let bad_c_sign =
    #|static void mbcrypto_hmac_sha256_k32_ws(
    #|    sf_hmac_k32_scratch_t *hs, uint32_t sha_w[64])
    #|{
    #|    sha256_update_ws(&hs->ctx, hs->pad, 64U, sha_w);
    #|    sha256_final_ws(&hs->ctx, hs->tmp_out, sha_w);
    #|}
    #|static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
    #|    uint32_t domain, uint32_t curve_id)
    #|{
    #|    uint8_t x[32];
    #|    if (domain == curve_id) {
    #|        uint8_t K[32], V[32];
    #|        uint8_t k_out[32] = { 0 };
    #|        mbcrypto_hmac_sha256_k32_ws(NULL, NULL);
    #|    }
    #|    return make_status(0U, 0U);
    #|}
    #|
  let fr1 = check_secret_workspace_stack_escape(
    "libs/crypto_ffi/csrc/mbcrypto.c",
    bad_c_sign,
  )
  assert_eq(fr1.length(), 1)
  assert_eq(fr1[0].id, "WD-ARENA-001")
  assert_eq(fr1[0].severity, Severity::High)
  assert_true(fr1[0].evidence.contains("uint8_t x[...]"))
  assert_true(fr1[0].evidence.contains("uint8_t K[...]"))
  assert_true(fr1[0].evidence.contains("uint8_t V[...]"))
  assert_true(fr1[0].evidence.contains("uint8_t k_out[...]"))

  // 4. Re-introducing local stack uint32_t w[64] or sha256_ctx_t in mbcrypto_hmac_sha256_k32_ws => HIGH WD-ARENA-001
  let bad_c_hmac =
    #|static void mbcrypto_hmac_sha256_k32_ws(
    #|    sf_hmac_k32_scratch_t *hs, uint32_t sha_w[64])
    #|{
    #|    uint32_t w[64];
    #|    sha256_ctx_t ctx;
    #|    sha256_update(&ctx, hs->pad, 64U);
    #|    sha256_final(&ctx, hs->tmp_out);
    #|}
    #|static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(void)
    #|{
    #|    mbcrypto_hmac_sha256_k32_ws(NULL, NULL);
    #|    return make_status(0U, 0U);
    #|}
    #|
  let fr2 = check_secret_workspace_stack_escape(
    "libs/crypto_ffi/csrc/mbcrypto.c",
    bad_c_hmac,
  )
  assert_eq(fr2.length(), 1)
  assert_eq(fr2[0].id, "WD-ARENA-001")
  assert_true(fr2[0].evidence.contains("uint32_t w[...]"))
  assert_true(fr2[0].evidence.contains("sha256_ctx_t"))

  // Included in --scope crypto
  assert_eq(filter_findings_by_scope(fr1, "crypto").length(), 1)
}

///|
test "WD-DRIFT-001 expanded mirror registry locks coordinator advance_monotonic_counter_checked to advance_ticket_fence" {
  // 1. Canonical registry includes coordinator.mbt <-> crypto_kernels.mbt
  let reg = default_mirror_registry()
  let mut has_coord = false
  for pair in reg {
    if pair.0 == "libs/crypto_execution/coordinator.mbt" &&
      pair.1 == "proofs/crypto/crypto_kernels.mbt" {
      has_coord = true
    }
  }
  assert_true(has_coord)

  let proof_kernels =
    #|pub fn advance_ticket_fence(current_fence : Int64) -> (Bool, Int64) where {
    #|  proof_ensure: res => match res {
    #|    (advanced, next_fence) =>
    #|      if current_fence < 0L || current_fence == 9223372036854775807L {
    #|        !advanced && next_fence == current_fence
    #|      } else {
    #|        advanced && next_fence == current_fence + 1L
    #|      }
    #|  },
    #|} {
    #|  if current_fence < 0L || current_fence == 9223372036854775807L {
    #|    (false, current_fence)
    #|  } else {
    #|    (true, current_fence + 1L)
    #|  }
    #|}
    #|

  // 2. Exact matching production guard passes with identical 64-hex normalized digest
  let matching_coord =
    #|fn advance_monotonic_counter_checked(current : Int64) -> (Bool, Int64) {
    #|  if current < 0L || current == 9223372036854775807L {
    #|    (false, current)
    #|  } else {
    #|    (true, current + 1L)
    #|  }
    #|}
    #|
  let (d_prod, d_proof) = compute_coordinator_fence_guard_digests(
    matching_coord,
    proof_kernels,
  )
  assert_true(is_exact_sha256_lower_hex(d_prod))
  assert_eq(d_prod, d_proof)
  assert_eq(
    check_coordinator_fence_mirror_parity(matching_coord, proof_kernels).length(),
    0,
  )
  let ok_pair : Array[MirrorDigestPair] = [
    {
      source_path: "libs/crypto_execution/coordinator.mbt",
      source_sha256: d_prod,
      mirror_path: "proofs/crypto/crypto_kernels.mbt",
      mirror_exists: true,
      expected_source_sha256: d_proof,
      pin_origin: "extracted-guard-body",
    },
  ]
  assert_eq(check_mirror_digest_parity(ok_pair).length(), 0)
  assert_eq(count_verified_mirror_digests(ok_pair), 1)

  // 3. Missing advance_monotonic_counter_checked => HIGH WD-DRIFT-001
  let missing_coord = "pub fn dummy() -> Int { 0 }\n"
  let fd1 = check_coordinator_fence_mirror_parity(missing_coord, proof_kernels)
  assert_eq(fd1.length(), 1)
  assert_eq(fd1[0].id, "WD-DRIFT-001")
  assert_eq(fd1[0].severity, Severity::High)
  let (d_miss, d_proof2) = compute_coordinator_fence_guard_digests(
    missing_coord,
    proof_kernels,
  )
  assert_eq(d_miss, "")
  let miss_pair : Array[MirrorDigestPair] = [
    {
      source_path: "libs/crypto_execution/coordinator.mbt",
      source_sha256: d_miss,
      mirror_path: "proofs/crypto/crypto_kernels.mbt",
      mirror_exists: true,
      expected_source_sha256: d_proof2,
      pin_origin: "extracted-guard-body",
    },
  ]
  let fd_miss = check_mirror_digest_parity(miss_pair)
  assert_eq(fd_miss.length(), 1)
  assert_eq(fd_miss[0].id, "WD-DRIFT-001")

  // 4. Drifted guard body (omitting Int64.max_value saturation check) => HIGH WD-DRIFT-001
  let drifted_coord =
    #|fn advance_monotonic_counter_checked(current : Int64) -> (Bool, Int64) {
    #|  if current < 0L {
    #|    (false, current)
    #|  } else {
    #|    (true, current + 1L)
    #|  }
    #|}
    #|
  let fd2 = check_coordinator_fence_mirror_parity(drifted_coord, proof_kernels)
  assert_eq(fd2.length(), 1)
  assert_eq(fd2[0].id, "WD-DRIFT-001")
  assert_eq(fd2[0].severity, Severity::High)
  assert_eq(filter_findings_by_scope(fd2, "crypto").length(), 1)
}

///|
test "WD-RCPT-001 has no subject without openspec/changes and keeps every rule with one" {
  // Empty project repo: no openspec/changes/ means no finding in any scope.
  assert_eq(check_receipt_integrity_scoped([], "project", false, false, 0).length(), 0)
  assert_eq(check_receipt_integrity_scoped([], "all", false, false, 0).length(), 0)
  // Project scope, openspec/changes/ without any receipts/ directory: no subject.
  assert_eq(check_receipt_integrity_scoped([], "project", false, true, 0).length(), 0)
  // Project scope, a declared receipts/ directory with no JSON: HIGH.
  let declared = check_receipt_integrity_scoped([], "project", false, true, 1)
  assert_eq(declared.length(), 1)
  assert_eq(declared[0].id, "WD-RCPT-001")
  assert_eq(declared[0].severity, Severity::High)
  // Scope all with openspec/changes/ and no receipts: HIGH as before.
  let all_f = check_receipt_integrity_scoped([], "all", false, true, 0)
  assert_eq(all_f.length(), 1)
  assert_eq(all_f[0].severity, Severity::High)
  // Selune tree: unchanged, an empty receipt set is HIGH even without openspec/.
  for sc in ["all", "crypto", "project"] {
    let s = check_receipt_integrity_scoped([], sc, true, false, 0)
    assert_eq(s.length(), 1)
    assert_eq(s[0].id, "WD-RCPT-001")
    assert_eq(s[0].severity, Severity::High)
  }
  // A malformed receipt under project scope stays HIGH.
  let bad : Array[ReceiptEntry] = [
    { path: "openspec/changes/x/receipts/bad.json", exists: true, content: "{\"a\":" },
  ]
  let bad_f = check_receipt_integrity_scoped(bad, "project", false, true, 1)
  assert_eq(bad_f.length(), 1)
  assert_eq(bad_f[0].id, "WD-RCPT-001")
  assert_eq(bad_f[0].severity, Severity::High)
  let empty_file : Array[ReceiptEntry] = [
    { path: "openspec/changes/x/receipts/e.json", exists: true, content: "  " },
  ]
  assert_eq(check_receipt_integrity_scoped(empty_file, "project", false, true, 1)[0].severity, Severity::High)
  let missing : Array[ReceiptEntry] = [
    { path: "openspec/changes/x/receipts/m.json", exists: false, content: "" },
  ]
  assert_eq(check_receipt_integrity_scoped(missing, "project", false, true, 1)[0].severity, Severity::High)
  // Change folder names come from walked paths.
  assert_eq(
    openspec_change_names([
      "README.md", "openspec/changes/x/receipts/bad.json", "openspec/changes/x/spec.md",
      "openspec/changes/y/design.md", "openspec/changes/loose.md",
    ]),
    ["x", "y"],
  )
}
