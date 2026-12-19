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

  // Clean synthetic repo MUST pass check-packaging (Q06-01, Q06-02, Q06-06, Q06-07)
  let (ok_rc, ok_out) = exec_mars_inproc([
    "mars1", "check-packaging", "--repo", root, "--format", "json",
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
    "mars1", "check-packaging", "--repo", root, "--format", "json",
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
    "mars1", "check-packaging", "--repo", root, "--format", "json",
  ])
  assert_true(cry_rc != 0)
  assert_true(cry_out.contains("Q06-02"))

  // Cleanup temp synthetic tree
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
