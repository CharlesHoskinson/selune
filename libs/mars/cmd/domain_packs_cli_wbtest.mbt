///|
/// Native end-to-end CLI tests for T07 domain packs (`validate-pack`, `check --pack`)
/// and core packaging/decoupling (`check-packaging`), validating the real on-disk
/// `libs/silverfire_ct/crypto-domain-pack.json` and `libs/silverfire_mt/crypto-domain-pack.json`
/// records and verifying zero drift between in-process and disk workflows.

///|
test "T07 CLI: validate-pack and check --pack on real Selune crypto domain packs (Q10-01..Q10-11)" {
  let ct_pack = "../silverfire_ct/crypto-domain-pack.json"
  let mt_pack = "../silverfire_mt/crypto-domain-pack.json"

  // 1. Both shipped crypto domain pack JSON files MUST validate cleanly
  let (rc1, out1) = exec_mars_inproc([
    "mars1", "validate-pack", ct_pack, "--format", "json",
  ])
  if rc1 != 0 {
    fail("validate-pack failed on silverfire_ct crypto pack: " + out1)
  }
  assert_true(out1.contains("\"ok\":true"))
  assert_true(out1.contains("\"pack_name\":\"selune-crypto\""))
  assert_true(out1.contains("\"x-ecdsa.assumption\""))

  let (rc2, out2) = exec_mars_inproc([
    "mars1", "validate-pack", mt_pack, "--format", "json",
  ])
  if rc2 != 0 {
    fail("validate-pack failed on silverfire_mt crypto pack: " + out2)
  }
  assert_true(out2.contains("\"ok\":true"))
  assert_true(out2.contains("\"pack_name\":\"selune-crypto-mt\""))
  assert_true(out2.contains("\"x-ecdsa.assumption\""))

  // 2. End-to-end MARS check with & without --pack on a temp module using x-ecdsa.assumption
  let tmp = "/tmp/sf-v2-t07-cli-pack-test"
  let _ = @fs.create_dir(tmp) catch { _ => () }
  let mars_f = tmp + "/ecdsa_pack_test.mars"
  let mars_src =
    #|mars 1.0
    #|module CliPackTest version 1.0.0
    #|trust NonUpgradableAssumptions:
    #|  admits A4_HardwareMicroarch
    #|end
    #|assumption A4_HardwareMicroarch "CT boundary":
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  x-ecdsa.assumption "A4"
    #|  cites "ThreatModel" version "1.0" theorem "A4" proposition `True`
    #|  instantiation InstA4
    #|end
    #|requirement InstA4:
    #|  trust NonUpgradableAssumptions
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  owner "crypto"
    #|  role gap
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  intent "InstA4"
    #|end
    #|requirement RowCt:
    #|  trust NonUpgradableAssumptions
    #|  GIVEN A4_HardwareMicroarch
    #|  status open
    #|  scope implementation
    #|  priority MUST
    #|  owner "crypto"
    #|  role gap
    #|  x-evidence.lane "ct-receipt"
    #|  intent "Constant-time check"
    #|end
    #|evidence EvCt:
    #|  kind x-ecdsa.ct-receipt
    #|  label derived
    #|  backs RowCt
    #|end
  @fs.write_string_to_file(mars_f, mars_src) catch {
    _ => fail("cannot write temp mars file")
  }

  // Without --pack -> MUST reject x-ecdsa.assumption & x-ecdsa.ct-receipt (MARS-E090)
  let (no_pack_rc, no_pack_out) = exec_mars_inproc([
    "mars1", "check", mars_f, "--format", "json",
  ])
  assert_true(no_pack_rc != 0)
  assert_true(no_pack_out.contains("MARS-E090"))

  // With --pack silverfire_ct/crypto-domain-pack.json -> MUST PASS!
  let (with_pack_rc, with_pack_out) = exec_mars_inproc([
    "mars1", "check", "--pack", ct_pack, mars_f, "--format", "json",
  ])
  if with_pack_rc != 0 {
    fail("check --pack failed: " + with_pack_out)
  }

  // Negative pack: L3 evidence kind injection -> validate-pack MUST fail closed
  let bad_l3_f = tmp + "/bad_l3_pack.json"
  @fs.write_string_to_file(
    bad_l3_f,
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"evil\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"evidence_kinds\":[{\"name\":\"x-evil.l3\",\"backend\":\"lean\",\"level\":\"L3\"}]}",
  ) catch {
    _ => fail("write bad_l3_f failed")
  }
  let (bad_rc, bad_out) = exec_mars_inproc([
    "mars1", "validate-pack", bad_l3_f, "--format", "json",
  ])
  assert_true(bad_rc != 0)
  assert_true(bad_out.contains("Q10-03"))

  let _ = @fs.remove_file(mars_f) catch { _ => () }
  let _ = @fs.remove_file(bad_l3_f) catch { _ => () }
  let _ = @fs.remove_dir(tmp) catch { _ => () }
}

///|
test "T07 CLI: check-packaging verifies clean synthetic repo and rejects duplicate MarsAudit.lean or crypto import" {
  let root = "/tmp/sf-v2-t07-cli-pkg-test"
  let _ = @fs.create_dir(root) catch { _ => () }
  let _ = @fs.create_dir(root + "/libs") catch { _ => () }
  @fs.write_string_to_file(
    root + "/LICENSE",
    "Apache License\nVersion 2.0, January 2004\n",
  ) catch {
    _ => fail("write LICENSE failed")
  }
  let mods = [
    ("mars", "hoskinson/agentic_mars"),
    ("evidence", "hoskinson/agentic_evidence"),
    ("identity", "hoskinson/agentic_identity"),
    ("toolchain", "hoskinson/agentic_toolchain"),
    ("formal_bridge", "hoskinson/formal_bridge"),
    ("coordinator", "hoskinson/selune_coordinator"),
    ("cells", "hoskinson/agentic_cells"),
  ]
  for pair in mods {
    let d = root + "/libs/" + pair.0
    let _ = @fs.create_dir(d) catch { _ => () }
    @fs.write_string_to_file(
      d + "/moon.mod",
      "name = \"" + pair.1 + "\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\n",
    ) catch {
      _ => fail("write moon.mod failed")
    }
    @fs.write_string_to_file(d + "/moon.pkg", "import {\n  \"moonbitlang/x/crypto\",\n}\n") catch {
      _ => fail("write moon.pkg failed")
    }
  }
  let _ = @fs.create_dir(root + "/libs/mars/lean") catch { _ => () }
  @fs.write_string_to_file(
    root + "/libs/mars/lean/MarsAudit.lean",
    "-- authoritative MarsAudit\n",
  ) catch {
    _ => fail("write MarsAudit.lean failed")
  }

  let mars_pin_digest = compute_dir_module_pin_digest(root + "/libs/mars")
  let manifest_path = root + "/consumer_pins.json"
  @fs.write_string_to_file(
    manifest_path,
    "{\"consumer_name\":\"selune-cli\",\"pins\":[{\"module_path\":\"libs/mars\",\"module_name\":\"hoskinson/agentic_mars\",\"exact_version\":\"1.0.0\",\"digest_sha256\":\"" +
    mars_pin_digest +
    "\"}]}",
  ) catch {
    _ => fail("write consumer_pins.json failed")
  }

  // Clean synthetic repo MUST pass check-packaging (Q06-01, Q06-02, Q06-06, Q06-07)
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  if ok_rc != 0 {
    fail("expected clean synthetic repo to pass check-packaging, got: " + ok_out)
  }
  assert_true(ok_out.contains("\"ok\":true"))
  assert_true(ok_out.contains("\"mars_audit_count\":1"))

  // Negative control 1 (Q06-07): add duplicate MarsAudit.lean -> MUST FAIL
  let _ = @fs.create_dir(root + "/mars-next") catch { _ => () }
  let _ = @fs.create_dir(root + "/mars-next/lean") catch { _ => () }
  @fs.write_string_to_file(
    root + "/mars-next/lean/MarsAudit.lean",
    "-- authoritative MarsAudit\n",
  ) catch {
    _ => fail("write dup MarsAudit.lean failed")
  }
  let (dup_rc, dup_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(dup_rc != 0)
  assert_true(dup_out.contains("\"mars_audit_count\":2"))
  assert_true(dup_out.contains("Q06-07"))

  // Negative control 2 (Q06-02): inject crypto import into libs/mars/moon.pkg -> MUST FAIL
  let _ = @fs.remove_file(root + "/mars-next/lean/MarsAudit.lean") catch { _ => () }
  @fs.write_string_to_file(
    root + "/libs/mars/moon.pkg",
    "import {\n  \"hoskinson/agentic_crypto_core\",\n}\n",
  ) catch {
    _ => fail("write bad moon.pkg failed")
  }
  let (cry_rc, cry_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(cry_rc != 0)
  assert_true(cry_out.contains("Q06-02"))

  // Cleanup temp synthetic tree
  let _ = @fs.remove_file(manifest_path) catch { _ => () }
  let _ = @fs.remove_file(root + "/libs/mars/lean/MarsAudit.lean") catch { _ => () }
  let _ = @fs.remove_dir(root + "/libs/mars/lean") catch { _ => () }
  let _ = @fs.remove_dir(root + "/mars-next/lean") catch { _ => () }
  let _ = @fs.remove_dir(root + "/mars-next") catch { _ => () }
  for pair in mods {
    let d = root + "/libs/" + pair.0
    let _ = @fs.remove_file(d + "/moon.mod") catch { _ => () }
    let _ = @fs.remove_file(d + "/moon.pkg") catch { _ => () }
    let _ = @fs.remove_dir(d) catch { _ => () }
  }
  let _ = @fs.remove_dir(root + "/libs") catch { _ => () }
  let _ = @fs.remove_file(root + "/LICENSE") catch { _ => () }
  let _ = @fs.remove_dir(root) catch { _ => () }
}

///|
test "W2-13c CLI: check-packaging enforces license, transitive core/engine graphs, frozen builds, consumer pins, and staged prefix (Q06-01..07, Q10-07)" {
  let root = match host_mkdtemp("mars-w213c-pkg-") {
    Some(d) => d
    None => fail("failed to create temp repo dir")
  }
  fn cleanup() -> Unit {
    host_rm_rf(root)
  }
  ignore(host_mkdir_p(root + "/libs"))
  @fs.write_string_to_file(
    root + "/LICENSE",
    "Apache License\nVersion 2.0, January 2004\n",
  ) catch {
    _ => {
      cleanup()
      fail("write LICENSE failed")
    }
  }
  let mods = [
    ("mars", "hoskinson/agentic_mars"),
    ("evidence", "hoskinson/agentic_evidence"),
    ("identity", "hoskinson/agentic_identity"),
    ("toolchain", "hoskinson/agentic_toolchain"),
    ("formal_bridge", "hoskinson/formal_bridge"),
    ("coordinator", "hoskinson/selune_coordinator"),
    ("cells", "hoskinson/agentic_cells"),
  ]
  for pair in mods {
    let d = root + "/libs/" + pair.0
    ignore(host_mkdir_p(d))
    @fs.write_string_to_file(
      d + "/moon.mod",
      "name = \"" + pair.1 + "\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\n",
    ) catch {
      _ => {
        cleanup()
        fail("write core moon.mod failed")
      }
    }
    @fs.write_string_to_file(d + "/moon.pkg", "import {}\n") catch {
      _ => {
        cleanup()
        fail("write core moon.pkg failed")
      }
    }
    @fs.write_string_to_file(d + "/lib.mbt", "pub fn ok() -> Bool { true }\n") catch {
      _ => {
        cleanup()
        fail("write core lib.mbt failed")
      }
    }
  }
  ignore(host_mkdir_p(root + "/libs/mars/lean"))
  @fs.write_string_to_file(
    root + "/libs/mars/lean/MarsAudit.lean",
    "-- single authoritative MarsAudit\n",
  ) catch {
    _ => {
      cleanup()
      fail("write MarsAudit.lean failed")
    }
  }
  let engines = [
    ("silverfire_ct", "hoskinson/silverfire_ct"),
    ("silverfire_cat", "hoskinson/silverfire_cat"),
    ("silverfire_mt", "hoskinson/silverfire_mt"),
  ]
  for pair in engines {
    let d = root + "/libs/" + pair.0
    ignore(host_mkdir_p(d))
    @fs.write_string_to_file(
      d + "/moon.mod",
      "name = \"" + pair.1 + "\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\n",
    ) catch {
      _ => {
        cleanup()
        fail("write engine moon.mod failed")
      }
    }
    @fs.write_string_to_file(
      d + "/moon.pkg",
      "import {\n  \"moonbitlang/x/crypto\",\n}\n",
    ) catch {
      _ => {
        cleanup()
        fail("write engine moon.pkg failed")
      }
    }
    @fs.write_string_to_file(d + "/moon.work", "members = [\".\"]\n") catch {
      _ => {
        cleanup()
        fail("write engine moon.work failed")
      }
    }
  }

  // Build valid staged prefix & consumer manifest
  let staged_dir = root + "/staged_prefix"
  ignore(host_mkdir_p(staged_dir + "/bin"))
  let staged_bin = staged_dir + "/bin/mars1"
  @fs.write_string_to_file(staged_bin, "#!/bin/sh\nexit 0\n") catch {
    _ => {
      cleanup()
      fail("write staged bin failed")
    }
  }
  let (ch_rc, _, _) = run_capture(["chmod", "0755", staged_bin], root, [])
  assert_eq(ch_rc, 0)
  let (has_bin_sha, staged_bin_sha) = hash_file_on_disk(staged_bin)
  assert_true(has_bin_sha)

  let mars_pin_digest = compute_dir_module_pin_digest(root + "/libs/mars")
  let manifest_path = root + "/consumer_pins.json"
  @fs.write_string_to_file(
    manifest_path,
    "{\"consumer_name\":\"selune-cli\",\"pins\":[{\"module_path\":\"libs/mars\",\"module_name\":\"hoskinson/agentic_mars\",\"exact_version\":\"1.0.0\",\"digest_sha256\":\"" +
    mars_pin_digest +
    "\"}]}",
  ) catch {
    _ => {
      cleanup()
      fail("write consumer manifest failed")
    }
  }

  // 1. FULL POSITIVE CONTROL: all 7 checks pass together!
  let (all_rc, all_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--engines",
    "--verify-frozen-builds", "--consumer-manifest", manifest_path,
    "--staged-prefix", staged_dir, "--staged-digest",
    "mars1=" + staged_bin_sha, "--format", "json",
  ])
  if all_rc != 0 {
    cleanup()
    fail("expected full clean check-packaging to pass, got: " + all_out)
  }
  assert_true(all_out.contains("\"ok\":true"))
  assert_true(all_out.contains("\"core_modules_checked\":7"))
  assert_true(all_out.contains("\"transitive_core_ok\":true"))
  assert_true(all_out.contains("\"engines_checked\":true"))
  assert_true(all_out.contains("\"engines_ok\":true"))
  assert_true(all_out.contains("\"frozen_builds_checked\":7"))
  assert_true(all_out.contains("\"frozen_builds_ok\":true"))
  assert_true(all_out.contains("\"consumer_manifests_checked\":1"))
  assert_true(all_out.contains("\"consumer_manifests_ok\":true"))
  assert_true(all_out.contains("\"staged_prefix_checked\":true"))
  assert_true(all_out.contains("\"staged_prefix_ok\":true"))
  assert_true(all_out.contains("\"mars_audit_count\":1"))

  // 2. NEGATIVE CONTROL (Q06-01): missing license in libs/evidence/moon.mod
  let ev_mod = root + "/libs/evidence/moon.mod"
  let ev_mod_orig = @fs.read_file_to_string(ev_mod) catch { _ => "" }
  @fs.write_string_to_file(
    ev_mod,
    "name = \"hoskinson/agentic_evidence\"\nversion = \"1.0.0\"\n",
  ) catch {
    _ => ()
  }
  let (lic_rc, lic_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(lic_rc != 0)
  assert_true(lic_out.contains("Q06-01"))
  @fs.write_string_to_file(ev_mod, ev_mod_orig) catch { _ => () }

  // 3. NEGATIVE CONTROL (Q06-02 + Q06-06): transitive crypto & domain-pack imports in core
  ignore(host_mkdir_p(root + "/libs/protocol_vocab"))
  @fs.write_string_to_file(
    root + "/libs/protocol_vocab/moon.mod",
    "name = \"hoskinson/agentic_protocol_vocab\"\nversion = \"0.3.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_crypto_types@0.3.0\" }\n",
  ) catch {
    _ => ()
  }
  ignore(host_mkdir_p(root + "/libs/demo_domain_pack"))
  @fs.write_string_to_file(
    root + "/libs/demo_domain_pack/moon.mod",
    "name = \"hoskinson/demo_domain_pack\"\nversion = \"0.1.0\"\nlicense = \"Apache-2.0\"\n",
  ) catch {
    _ => ()
  }
  // Core module libs/mars -> libs/evidence -> libs/protocol_vocab -> agentic_crypto_types
  let mars_mod = root + "/libs/mars/moon.mod"
  let mars_mod_orig = @fs.read_file_to_string(mars_mod) catch { _ => "" }
  @fs.write_string_to_file(
    mars_mod,
    "name = \"hoskinson/agentic_mars\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_evidence@1.0.0\" }\n",
  ) catch {
    _ => ()
  }
  @fs.write_string_to_file(
    ev_mod,
    "name = \"hoskinson/agentic_evidence\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_protocol_vocab@0.3.0\", \"hoskinson/demo_domain_pack@0.1.0\" }\n",
  ) catch {
    _ => ()
  }
  let (trans_rc, trans_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(trans_rc != 0)
  assert_true(trans_out.contains("\"transitive_core_ok\":false"))
  assert_true(trans_out.contains("Q06-02"))
  assert_true(trans_out.contains("Q06-06"))
  assert_true(trans_out.contains("agentic_crypto_types"))
  @fs.write_string_to_file(mars_mod, mars_mod_orig) catch { _ => () }
  @fs.write_string_to_file(ev_mod, ev_mod_orig) catch { _ => () }

  // 4. NEGATIVE CONTROL (Q10-07): transitive crypto & direct protocol_vocab in --engines
  ignore(host_mkdir_p(root + "/libs/neutral_helper"))
  @fs.write_string_to_file(
    root + "/libs/neutral_helper/moon.mod",
    "name = \"hoskinson/neutral_helper\"\nversion = \"0.1.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_crypto_core@0.3.0\" }\n",
  ) catch {
    _ => ()
  }
  let ct_mod = root + "/libs/silverfire_ct/moon.mod"
  let ct_mod_orig = @fs.read_file_to_string(ct_mod) catch { _ => "" }
  @fs.write_string_to_file(
    ct_mod,
    "name = \"hoskinson/silverfire_ct\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/neutral_helper@0.1.0\" }\n",
  ) catch {
    _ => ()
  }
  let cat_mod = root + "/libs/silverfire_cat/moon.mod"
  let cat_mod_orig = @fs.read_file_to_string(cat_mod) catch { _ => "" }
  @fs.write_string_to_file(
    cat_mod,
    "name = \"hoskinson/silverfire_cat\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/agentic_protocol_vocab@0.3.0\" }\n",
  ) catch {
    _ => ()
  }
  let (eng_rc, eng_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--engines", "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(eng_rc != 0)
  assert_true(eng_out.contains("\"engines_ok\":false"))
  assert_true(eng_out.contains("Q10-07"))
  assert_true(eng_out.contains("agentic_crypto_core"))
  assert_true(eng_out.contains("protocol_vocab"))
  @fs.write_string_to_file(ct_mod, ct_mod_orig) catch { _ => () }
  @fs.write_string_to_file(cat_mod, cat_mod_orig) catch { _ => () }

  // 5. NEGATIVE CONTROL (Q06-04): floating version & missing/mismatched digest in consumer manifest
  let bad_float_path = root + "/consumer_float.json"
  @fs.write_string_to_file(
    bad_float_path,
    "{\"consumer_name\":\"selune-cli\",\"pins\":[{\"module_path\":\"libs/mars\",\"module_name\":\"hoskinson/agentic_mars\",\"exact_version\":\"^1.0.0\",\"digest_sha256\":\"" +
    mars_pin_digest +
    "\"}]}",
  ) catch {
    _ => ()
  }
  let (flt_rc, flt_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", bad_float_path, "--format", "json",
  ])
  assert_true(flt_rc != 0)
  assert_true(flt_out.contains("\"consumer_manifests_ok\":false"))
  assert_true(flt_out.contains("Q06-04"))

  let bad_dig_path = root + "/consumer_bad_dig.json"
  @fs.write_string_to_file(
    bad_dig_path,
    "{\"consumer_name\":\"selune-cli\",\"pins\":[{\"module_path\":\"libs/mars\",\"module_name\":\"hoskinson/agentic_mars\",\"exact_version\":\"1.0.0\",\"digest_sha256\":\"0000000000000000000000000000000000000000000000000000000000000000\"}]}",
  ) catch {
    _ => ()
  }
  let (dig_rc, dig_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", bad_dig_path, "--format", "json",
  ])
  assert_true(dig_rc != 0)
  assert_true(dig_out.contains("Q06-04"))

  // 6. NEGATIVE CONTROL (Q06-05): staged symlink pointing into mutable _build/ directory
  let bad_staged = root + "/bad_staged_prefix"
  ignore(host_mkdir_p(bad_staged + "/bin"))
  ignore(host_mkdir_p(root + "/libs/mars/_build/native/release/build/cmd"))
  let build_target = root + "/libs/mars/_build/native/release/build/cmd/cmd.exe"
  @fs.write_string_to_file(build_target, "#!/bin/sh\nexit 0\n") catch { _ => () }
  ignore(run_capture(["chmod", "0755", build_target], root, []))
  let (ln_rc, _, _) = run_capture(
    ["ln", "-s", build_target, bad_staged + "/bin/mars1"],
    root,
    [],
  )
  assert_eq(ln_rc, 0)
  let (sym_rc, sym_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--staged-prefix", bad_staged,
    "--format", "json",
  ])
  assert_true(sym_rc != 0)
  assert_true(sym_out.contains("\"staged_prefix_ok\":false"))
  assert_true(sym_out.contains("Q06-05"))
  assert_true(sym_out.contains("_build"))

  // 6b. NEGATIVE CONTROL (Q06-05): non-executable regular file & digest mismatch
  let noexec_staged = root + "/noexec_staged_prefix"
  ignore(host_mkdir_p(noexec_staged + "/bin"))
  let noexec_bin = noexec_staged + "/bin/mars1"
  @fs.write_string_to_file(noexec_bin, "#!/bin/sh\nexit 0\n") catch { _ => () }
  ignore(run_capture(["chmod", "0644", noexec_bin], root, []))
  let (nx_rc, nx_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--staged-prefix", noexec_staged,
    "--format", "json",
  ])
  assert_true(nx_rc != 0)
  assert_true(nx_out.contains("Q06-05"))
  let (bad_sd_rc, bad_sd_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--staged-prefix", staged_dir,
    "--staged-digest",
    "mars1=ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    "--format", "json",
  ])
  assert_true(bad_sd_rc != 0)
  assert_true(bad_sd_out.contains("Q06-05"))

  // 6c. NEGATIVE CONTROL (Q06-04): missing digest in consumer manifest
  let miss_dig_path = root + "/consumer_missing_dig.json"
  @fs.write_string_to_file(
    miss_dig_path,
    "{\"consumer_name\":\"selune-cli\",\"pins\":[{\"module_path\":\"libs/mars\",\"module_name\":\"hoskinson/agentic_mars\",\"exact_version\":\"1.0.0\"}]}",
  ) catch {
    _ => ()
  }
  let (md_rc, md_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", miss_dig_path, "--format", "json",
  ])
  assert_true(md_rc != 0)
  assert_true(md_out.contains("Q06-04"))

  // 6d. NEGATIVE CONTROL (Q06-01): missing repo LICENSE file
  let _ = @fs.remove_file(root + "/LICENSE") catch { _ => () }
  let (nolic_rc, nolic_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(nolic_rc != 0)
  assert_true(nolic_out.contains("Q06-01"))
  @fs.write_string_to_file(
    root + "/LICENSE",
    "Apache License\nVersion 2.0, January 2004\n",
  ) catch {
    _ => ()
  }

  // 6e. NEGATIVE CONTROL (Q10-07): transitive cardano import in silverfire_mt
  ignore(host_mkdir_p(root + "/libs/mt_helper"))
  @fs.write_string_to_file(
    root + "/libs/mt_helper/moon.mod",
    "name = \"hoskinson/mt_helper\"\nversion = \"0.1.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/selune_cardano_conway@0.3.0\" }\n",
  ) catch {
    _ => ()
  }
  let mt_mod = root + "/libs/silverfire_mt/moon.mod"
  let mt_mod_orig = @fs.read_file_to_string(mt_mod) catch { _ => "" }
  @fs.write_string_to_file(
    mt_mod,
    "name = \"hoskinson/silverfire_mt\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\nimport { \"hoskinson/mt_helper@0.1.0\" }\n",
  ) catch {
    _ => ()
  }
  let (mt_rc, mt_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--engines", "--static-only",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(mt_rc != 0)
  assert_true(mt_out.contains("Q10-07"))
  assert_true(mt_out.contains("selune_cardano_conway"))
  @fs.write_string_to_file(mt_mod, mt_mod_orig) catch { _ => () }

  // 7. NEGATIVE CONTROL (Q06-03): core module fails `moon build --frozen` (unvendored dependency)
  @fs.write_string_to_file(
    ev_mod,
    "name = \"hoskinson/agentic_evidence\"\nversion = \"1.0.0\"\nlicense = \"Apache-2.0\"\nimport { \"moonbitlang/x@0.5.9\" }\n",
  ) catch {
    _ => ()
  }
  let (fb_rc, fb_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--verify-frozen-builds",
    "--consumer-manifest", manifest_path, "--format", "json",
  ])
  assert_true(fb_rc != 0)
  assert_true(fb_out.contains("\"frozen_builds_ok\":false"))
  assert_true(fb_out.contains("Q06-03"))

  cleanup()
}

///|
test "W2-13 r3: real repo check-packaging defaults frozen builds ON, auto-discovers consumer imports, rejects empty/incomplete manifests, passes complete manifest" {
  let tmp = match host_mkdtemp("mars-w213-r3-") {
    Some(d) => d
    None => fail("cannot create temp dir")
  }
  let build_cache = tmp + "/build_cache"
  fn cleanup() -> Unit {
    host_rm_rf(tmp)
  }

  // Compute exact real on-disk digests for all 5 discovered used Silverfire core modules.
  let mars_dig = compute_dir_module_pin_digest("../../libs/mars")
  let ev_dig = compute_dir_module_pin_digest("../../libs/evidence")
  let id_dig = compute_dir_module_pin_digest("../../libs/identity")
  let tc_dig = compute_dir_module_pin_digest("../../libs/toolchain")
  let coord_dig = compute_dir_module_pin_digest("../../libs/coordinator")

  let pin_mars = "{\"module_path\":\"libs/mars\",\"module_name\":\"hoskinson/agentic_mars\",\"exact_version\":\"1.1.0\",\"digest_sha256\":\"" +
    mars_dig +
    "\"}"
  let pin_ev = "{\"module_path\":\"libs/evidence\",\"module_name\":\"hoskinson/agentic_evidence\",\"exact_version\":\"0.1.0\",\"digest_sha256\":\"" +
    ev_dig +
    "\"}"
  let pin_id = "{\"module_path\":\"libs/identity\",\"module_name\":\"hoskinson/agentic_identity\",\"exact_version\":\"0.1.0\",\"digest_sha256\":\"" +
    id_dig +
    "\"}"
  let pin_tc = "{\"module_path\":\"libs/toolchain\",\"module_name\":\"hoskinson/agentic_toolchain\",\"exact_version\":\"0.1.0\",\"digest_sha256\":\"" +
    tc_dig +
    "\"}"
  let pin_coord = "{\"module_path\":\"libs/coordinator\",\"module_name\":\"hoskinson/selune_coordinator\",\"exact_version\":\"0.1.0\",\"digest_sha256\":\"" +
    coord_dig +
    "\"}"

  // 1. NEGATIVE: empty consumer manifests on real repo MUST fail closed, WITH default frozen builds ON (7/7 passing)!
  let (empty_rc, empty_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--target-dir", build_cache, "--format", "json",
  ])
  if empty_rc == 0 {
    cleanup()
    fail("expected empty consumer manifests on real repo to fail closed, got: " + empty_out)
  }
  assert_true(empty_out.contains("\"consumer_manifests_ok\":false"))
  assert_true(empty_out.contains("missing-consumer-manifest"))
  assert_true(empty_out.contains("\"frozen_builds_checked\":7"))
  assert_true(empty_out.contains("\"frozen_builds_ok\":true"))
  assert_true(empty_out.contains("\"engines_ok\":true"))
  assert_true(empty_out.contains("hoskinson/agentic_evidence"))
  assert_true(empty_out.contains("hoskinson/agentic_mars"))
  assert_true(empty_out.contains("hoskinson/selune_coordinator"))

  let all_consumers_json = "[\"hoskinson/agentic_cache\",\"hoskinson/agentic_cli\",\"hoskinson/agentic_mcp\",\"hoskinson/agentic_validate\",\"hoskinson/crypto_jasmin_rewrite_gate\",\"hoskinson/selune_warden\",\"hoskinson/silverfire_dbos_adapter\"]"
  let other_consumers_no_cli_json = "[\"hoskinson/agentic_cache\",\"hoskinson/agentic_mcp\",\"hoskinson/agentic_validate\",\"hoskinson/crypto_jasmin_rewrite_gate\",\"hoskinson/selune_warden\",\"hoskinson/silverfire_dbos_adapter\"]"

  // 2. NEGATIVE: drop ONE real pin (hoskinson/agentic_evidence) -> MUST fail closed with missing-consumer-pin!
  let drop_ev_p = tmp + "/drop_evidence.json"
  @fs.write_string_to_file(
    drop_ev_p,
    "{\"consumer_name\":\"selune-consumers\",\"covered_consumers\":" +
    all_consumers_json +
    ",\"pins\":[" +
    pin_mars +
    "," +
    pin_id +
    "," +
    pin_tc +
    "," +
    pin_coord +
    "]}",
  ) catch {
    _ => {
      cleanup()
      fail("write drop_evidence.json failed")
    }
  }
  let (de_rc, de_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--static-only", "--consumer-manifest", drop_ev_p, "--format", "json",
  ])
  assert_true(de_rc != 0)
  assert_true(de_out.contains("\"consumer_manifests_ok\":false"))
  assert_true(de_out.contains("missing-consumer-pin"))
  assert_true(de_out.contains("hoskinson/agentic_evidence"))

  // 3. NEGATIVE: drop ONE different real pin (hoskinson/selune_coordinator) -> MUST fail closed!
  let drop_coord_p = tmp + "/drop_coordinator.json"
  @fs.write_string_to_file(
    drop_coord_p,
    "{\"consumer_name\":\"selune-consumers\",\"covered_consumers\":" +
    all_consumers_json +
    ",\"pins\":[" +
    pin_mars +
    "," +
    pin_ev +
    "," +
    pin_id +
    "," +
    pin_tc +
    "]}",
  ) catch {
    _ => {
      cleanup()
      fail("write drop_coordinator.json failed")
    }
  }
  let (dc_rc, dc_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--static-only", "--consumer-manifest", drop_coord_p, "--format", "json",
  ])
  assert_true(dc_rc != 0)
  assert_true(dc_out.contains("missing-consumer-pin"))
  assert_true(dc_out.contains("hoskinson/selune_coordinator"))

  // 4. NEGATIVE: per-consumer manifest for hoskinson/agentic_cli omitting hoskinson/agentic_toolchain
  // even when another manifest pins ALL 5 modules for the other consumers -> per-consumer completeness MUST reject!
  let partial_cli_p = tmp + "/partial_cli.json"
  let rest_bound_p = tmp + "/rest_bound_pins.json"
  @fs.write_string_to_file(
    partial_cli_p,
    "{\"consumer_name\":\"hoskinson/agentic_cli\",\"pins\":[" +
    pin_mars +
    "," +
    pin_id +
    "]}",
  ) catch {
    _ => {
      cleanup()
      fail("write partial_cli.json failed")
    }
  }
  @fs.write_string_to_file(
    rest_bound_p,
    "{\"consumer_name\":\"other-consumers\",\"covered_consumers\":" +
    other_consumers_no_cli_json +
    ",\"pins\":[" +
    pin_mars +
    "," +
    pin_ev +
    "," +
    pin_id +
    "," +
    pin_tc +
    "," +
    pin_coord +
    "]}",
  ) catch {
    _ => {
      cleanup()
      fail("write rest_bound_pins.json failed")
    }
  }
  let (pcli_rc, pcli_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--static-only", "--consumer-manifest", partial_cli_p,
    "--consumer-manifest", rest_bound_p, "--format", "json",
  ])
  assert_true(pcli_rc != 0)
  assert_true(pcli_out.contains("missing-consumer-pin"))
  assert_true(pcli_out.contains("hoskinson/agentic_toolchain"))

  // 5. NEGATIVE (W2-13 fu — Astra's exact rename attack): rename the incomplete hoskinson/agentic_cli
  // manifest to "unrelated-consumer" while keeping the second manifest covering overlapping pins -> MUST fail closed!
  let renamed_cli_p = tmp + "/renamed_unrelated.json"
  @fs.write_string_to_file(
    renamed_cli_p,
    "{\"consumer_name\":\"unrelated-consumer\",\"pins\":[" +
    pin_mars +
    "," +
    pin_id +
    "]}",
  ) catch {
    _ => {
      cleanup()
      fail("write renamed_unrelated.json failed")
    }
  }
  let (ren_rc, ren_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--static-only", "--consumer-manifest", renamed_cli_p,
    "--consumer-manifest", rest_bound_p, "--format", "json",
  ])
  assert_true(ren_rc != 0)
  assert_true(ren_out.contains("\"consumer_manifests_ok\":false"))
  assert_true(ren_out.contains("unrecognized-consumer-manifest"))

  // 6. NEGATIVE (W2-13 fu — missing consumer with overlapping pins): omit ONE discovered consumer
  // (hoskinson/agentic_cli) from covered_consumers while pinning ALL 5 core modules -> MUST fail closed with uncovered-consumer!
  let (miss_c_rc, miss_c_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--static-only", "--consumer-manifest", rest_bound_p, "--format", "json",
  ])
  assert_true(miss_c_rc != 0)
  assert_true(miss_c_out.contains("\"consumer_manifests_ok\":false"))
  assert_true(miss_c_out.contains("uncovered-consumer"))
  assert_true(miss_c_out.contains("hoskinson/agentic_cli"))

  // 7. NEGATIVE (W2-13 fu — unbound aggregate name): old {"consumer_name":"selune-consumers"} WITHOUT
  // explicit covered_consumers MUST fail closed even with all 5 pins!
  let unbound_p = tmp + "/unbound_aggregate.json"
  @fs.write_string_to_file(
    unbound_p,
    "{\"consumer_name\":\"selune-consumers\",\"pins\":[" +
    pin_mars +
    "," +
    pin_ev +
    "," +
    pin_id +
    "," +
    pin_tc +
    "," +
    pin_coord +
    "]}",
  ) catch {
    _ => {
      cleanup()
      fail("write unbound_aggregate.json failed")
    }
  }
  let (ub_rc, ub_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--static-only", "--consumer-manifest", unbound_p, "--format", "json",
  ])
  assert_true(ub_rc != 0)
  assert_true(ub_out.contains("unrecognized-consumer-manifest"))

  // 8. POSITIVE 1 (W2-13 fu): independently constructed PER-CONSUMER manifests (one per discovered
  // consumer with exact on-disk pins) -> PASSES!
  let m_cache = tmp + "/m_cache.json"
  let m_cli = tmp + "/m_cli.json"
  let m_mcp = tmp + "/m_mcp.json"
  let m_val = tmp + "/m_validate.json"
  let m_jasmin_rg = tmp + "/m_jasmin_rg.json"
  let m_warden = tmp + "/m_warden.json"
  let m_dbos = tmp + "/m_dbos.json"
  @fs.write_string_to_file(
    m_cache,
    "{\"consumer_name\":\"hoskinson/agentic_cache\",\"pins\":[" + pin_ev + "]}",
  ) catch { _ => fail("write m_cache failed") }
  @fs.write_string_to_file(
    m_cli,
    "{\"consumer_name\":\"hoskinson/agentic_cli\",\"pins\":[" +
    pin_mars + "," + pin_id + "," + pin_tc + "," + pin_ev + "," + pin_coord + "]}",
  ) catch { _ => fail("write m_cli failed") }
  @fs.write_string_to_file(
    m_mcp,
    "{\"consumer_name\":\"hoskinson/agentic_mcp\",\"pins\":[" +
    pin_mars + "," + pin_id + "," + pin_tc + "," + pin_ev + "," + pin_coord + "]}",
  ) catch { _ => fail("write m_mcp failed") }
  @fs.write_string_to_file(
    m_val,
    "{\"consumer_name\":\"hoskinson/agentic_validate\",\"pins\":[" + pin_ev + "]}",
  ) catch { _ => fail("write m_validate failed") }
  @fs.write_string_to_file(
    m_jasmin_rg,
    "{\"consumer_name\":\"hoskinson/crypto_jasmin_rewrite_gate\",\"pins\":[" +
    pin_ev +
    "]}",
  ) catch { _ => fail("write m_jasmin_rg failed") }
  @fs.write_string_to_file(
    m_warden,
    "{\"consumer_name\":\"hoskinson/selune_warden\",\"pins\":[" +
    pin_ev + "," + pin_coord + "," + pin_tc + "]}",
  ) catch { _ => fail("write m_warden failed") }
  @fs.write_string_to_file(
    m_dbos,
    "{\"consumer_name\":\"hoskinson/silverfire_dbos_adapter\",\"pins\":[" +
    pin_ev + "," + pin_coord + "," + pin_tc + "]}",
  ) catch { _ => fail("write m_dbos failed") }
  let (pc_rc, pc_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines", "--static-only",
    "--consumer-manifest", m_cache, "--consumer-manifest", m_cli,
    "--consumer-manifest", m_mcp, "--consumer-manifest", m_val,
    "--consumer-manifest", m_jasmin_rg, "--consumer-manifest", m_warden,
    "--consumer-manifest", m_dbos, "--format", "json",
  ])
  if pc_rc != 0 {
    cleanup()
    fail("expected per-consumer manifests on real repo to pass, got: " + pc_out)
  }
  assert_true(pc_out.contains("\"ok\":true"))
  assert_true(pc_out.contains("\"consumer_manifests_checked\":7"))
  assert_true(pc_out.contains("\"consumer_manifests_ok\":true"))

  // 9. POSITIVE 2 on REAL repository layout: explicitly bound aggregate consumer pin manifest
  // covering EVERY discovered consumer AND default real `--frozen` builds of all 7 core modules PASS!
  let complete_p = tmp + "/complete_pins.json"
  @fs.write_string_to_file(
    complete_p,
    "{\"consumer_name\":\"selune-consumers\",\"covered_consumers\":" +
    all_consumers_json +
    ",\"pins\":[" +
    pin_mars +
    "," +
    pin_ev +
    "," +
    pin_id +
    "," +
    pin_tc +
    "," +
    pin_coord +
    "]}",
  ) catch {
    _ => {
      cleanup()
      fail("write complete_pins.json failed")
    }
  }
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", "../..", "--engines",
    "--target-dir", build_cache, "--consumer-manifest", complete_p,
    "--format", "json",
  ])
  if ok_rc != 0 {
    cleanup()
    fail("expected complete real-repo check-packaging to pass, got: " + ok_out)
  }
  assert_true(ok_out.contains("\"ok\":true"))
  assert_true(ok_out.contains("\"core_modules_checked\":7"))
  assert_true(ok_out.contains("\"transitive_core_ok\":true"))
  assert_true(ok_out.contains("\"engines_checked\":true"))
  assert_true(ok_out.contains("\"engines_ok\":true"))
  assert_true(ok_out.contains("\"frozen_builds_checked\":7"))
  assert_true(ok_out.contains("\"frozen_builds_ok\":true"))
  assert_true(ok_out.contains("\"consumer_manifests_checked\":1"))
  assert_true(ok_out.contains("\"consumer_manifests_ok\":true"))
  assert_true(ok_out.contains("\"mars_audit_count\":1"))

  cleanup()
}

///|
test "W4-07 CLI (Q12-20): mars1 validate-pack rejects AArch64 L2 evidence kind and AArch64 L1 lane_id=rewrite separately, and accepts shipped crypto-domain-pack.json" {
  let tmp = match host_mkdtemp("mars-w407-pack-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  // (a) L2 evidence kind with compatible_lanes: ["jasmin-aarch64"] -> REJECT!
  let bad_l2_path = tmp + "/bad_l2_aarch64.json"
  @fs.write_string_to_file(
    bad_l2_path,
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"bad-l2\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"evidence_kinds\":[{\"name\":\"x-ecdsa.mt-stage5-ec\",\"backend\":\"easycrypt\",\"level\":\"L2\",\"compatible_lanes\":[\"jasmin-aarch64\"]}]}",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write bad_l2_path failed")
    }
  }
  let (rc_l2, out_l2) = exec_mars_inproc([
    "mars1", "validate-pack", bad_l2_path, "--format", "json",
  ])
  assert_true(rc_l2 != 0)
  assert_true(out_l2.contains("Q12-20[aarch64-level-cap-exceeded]"))

  // (b) Enabled aarch64 L1 jasmin_lanes entry with lane_id: "rewrite" -> REJECT!
  let bad_rw_path = tmp + "/bad_rw_aarch64.json"
  @fs.write_string_to_file(
    bad_rw_path,
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"bad-rw\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"jasmin_lanes\":[{\"lane_id\":\"rewrite\",\"arch\":\"aarch64\",\"max_level\":\"L1\",\"enabled\":true,\"rewrite_lane_enabled\":false}]}",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      fail("write bad_rw_path failed")
    }
  }
  let (rc_rw, out_rw) = exec_mars_inproc([
    "mars1", "validate-pack", bad_rw_path, "--format", "json",
  ])
  assert_true(rc_rw != 0)
  assert_true(out_rw.contains("Q12-20[aarch64-rewrite-lane-forbidden]"))

  // (c) Shipped libs/silverfire_mt/crypto-domain-pack.json has honest jasmin_lanes (x86_64 L2 + aarch64 L1) and passes validate-pack!
  let mt_pack = "../silverfire_mt/crypto-domain-pack.json"
  let mt_raw = @fs.read_file_to_string(mt_pack) catch {
    _ => {
      host_rm_rf(tmp)
      fail("read mt_pack failed")
    }
  }
  assert_true(mt_raw.contains("\"jasmin_lanes\""))
  assert_true(mt_raw.contains("\"jasmin-aarch64-l1\""))
  let (rc_ok, out_ok) = exec_mars_inproc([
    "mars1", "validate-pack", mt_pack, "--format", "json",
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"ok\":true"))
  host_rm_rf(tmp)
}

///|
test "W4-07 r3 CLI (Q12-20): mars1 validate-pack rejects Astra reproducers on mutated real crypto-domain-pack.json" {
  let tmp = match host_mkdtemp("mars-w407-r3-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let mt_pack = "../silverfire_mt/crypto-domain-pack.json"
  let mt_raw = @fs.read_file_to_string(mt_pack) catch {
    _ => {
      host_rm_rf(tmp)
      fail("read mt_pack failed")
    }
  }
  let parsed_root = match (@json.parse(mt_raw) catch { _ => Json::null() }) {
    Object(m) => m
    _ => {
      host_rm_rf(tmp)
      fail("crypto-domain-pack.json root must be object")
    }
  }

  // Astra reproducer 1: add targets: [{"arch": "aarch64", "ceiling": "L2"}] to real crypto-domain-pack.json
  let mut_map_1 : Map[String, Json] = Map([])
  for kv in parsed_root {
    let (k, v) = kv
    mut_map_1[k] = v
  }
  mut_map_1["targets"] = Json::array([
    Json::object({
      "arch": Json::string("aarch64"),
      "ceiling": Json::string("L2"),
    }),
  ])
  let path_1 = tmp + "/crypto_targets_ceiling_l2.json"
  @fs.write_string_to_file(path_1, Json::object(mut_map_1).stringify()) catch {
    _ => ()
  }
  let (rc_1, out_1) = exec_mars_inproc([
    "mars1", "validate-pack", path_1, "--format", "json",
  ])
  assert_true(rc_1 != 0)
  assert_true(out_1.contains("Q12-20[aarch64-level-cap-exceeded]"))

  // Astra reproducer 2: add rewrite_lanes: [{"arch":"aarch64","level":"L1","enabled":false,"rewrite_lane_enabled":true}] to real crypto-domain-pack.json
  let mut_map_2 : Map[String, Json] = Map([])
  for kv in parsed_root {
    let (k, v) = kv
    mut_map_2[k] = v
  }
  mut_map_2["rewrite_lanes"] = Json::array([
    Json::object({
      "arch": Json::string("aarch64"),
      "level": Json::string("L1"),
      "enabled": Json::boolean(false),
      "rewrite_lane_enabled": Json::boolean(true),
    }),
  ])
  let path_2 = tmp + "/crypto_rewrite_lanes_contra.json"
  @fs.write_string_to_file(path_2, Json::object(mut_map_2).stringify()) catch {
    _ => ()
  }
  let (rc_2, out_2) = exec_mars_inproc([
    "mars1", "validate-pack", path_2, "--format", "json",
  ])
  assert_true(rc_2 != 0)
  assert_true(out_2.contains("Q12-20[aarch64-rewrite-lane-forbidden]"))
  host_rm_rf(tmp)
}

///|
test "W4-07 fu CLI (Q12-20): mars1 validate-pack rejects non-boolean string flags with Q12-20[malformed-lane-flag] and accepts boolean false" {
  let tmp = match host_mkdtemp("mars-w407-fu-") {
    Some(p) => p
    None => fail("host_mkdtemp failed")
  }
  let p_str_true = tmp + "/str_true.json"
  @fs.write_string_to_file(
    p_str_true,
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-cli\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":\"true\"}]}",
  ) catch {
    _ => ()
  }
  let (rc_st, out_st) = exec_mars_inproc([
    "mars1", "validate-pack", p_str_true, "--format", "json",
  ])
  assert_true(rc_st != 0)
  assert_true(out_st.contains("Q12-20[malformed-lane-flag]"))

  let p_str_false = tmp + "/str_false.json"
  @fs.write_string_to_file(
    p_str_false,
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-cli\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":\"false\"}]}",
  ) catch {
    _ => ()
  }
  let (rc_sf, out_sf) = exec_mars_inproc([
    "mars1", "validate-pack", p_str_false, "--format", "json",
  ])
  assert_true(rc_sf != 0)
  assert_true(out_sf.contains("Q12-20[malformed-lane-flag]"))

  let p_bool_false = tmp + "/bool_false.json"
  @fs.write_string_to_file(
    p_bool_false,
    "{\"schema\":\"silverfire-domain-pack/1\",\"pack_name\":\"w407-fu-cli\",\"version\":\"1.0.0\",\"license\":\"Apache-2.0\",\"rewrite_lanes\":[{\"arch\":\"aarch64\",\"level\":\"L1\",\"enabled\":false,\"rewrite_lane_enabled\":false}]}",
  ) catch {
    _ => ()
  }
  let (rc_bf, out_bf) = exec_mars_inproc([
    "mars1", "validate-pack", p_bool_false, "--format", "json",
  ])
  assert_eq(rc_bf, 0)
  assert_true(out_bf.contains("\"ok\":true"))
  host_rm_rf(tmp)
}
