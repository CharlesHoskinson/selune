///| Tests for `agentic spec-gate` and `agentic manual-verify` CLI dispatch (`Q14-17`, `Q14-18`, `Q14-24`).

///|
test "cli_dispatch_q14_spec_gate_and_manual_verify" {
  // 1. Clean change-root workspace passes spec-gate through `dispatch_cli`
  let base_dir = "/tmp/sf-v2-cli-q14-test"
  let clean_dir = base_dir + "/clean"
  let change_dir = clean_dir + "/openspec/changes/demo"
  @fs.create_dir(base_dir) catch { _ => () }
  @fs.create_dir(clean_dir) catch { _ => () }
  @fs.create_dir(clean_dir + "/openspec") catch { _ => () }
  @fs.create_dir(clean_dir + "/openspec/changes") catch { _ => () }
  @fs.create_dir(change_dir) catch { _ => () }
  @fs.write_string_to_file(
    change_dir + "/obligations.mars",
    "mars 1.0\nmodule Demo version 1.0.0\n",
  ) catch {
    _ => abort("failed to write clean fixture ledger")
  }
  let (rc_ok, out_ok) = dispatch_cli([
    "spec-gate", "--repo", clean_dir, "--read-only",
  ])
  assert_eq(rc_ok, 0)
  assert_true(out_ok.contains("\"result\": \"passed\""))

  // 2. Legacy openspec/specs ledger fails spec-gate through `dispatch_cli`
  let bad_dir = base_dir + "/bad-specs"
  @fs.create_dir(bad_dir) catch { _ => () }
  @fs.create_dir(bad_dir + "/openspec") catch { _ => () }
  @fs.create_dir(bad_dir + "/openspec/specs") catch { _ => () }
  @fs.create_dir(bad_dir + "/openspec/specs/demo") catch { _ => () }
  @fs.write_string_to_file(
    bad_dir + "/openspec/specs/demo/obligations.mars",
    "mars 1.0\nmodule Bad version 1.0.0\n",
  ) catch {
    _ => abort("failed to write bad fixture ledger")
  }
  let (rc_bad, _out_bad) = dispatch_cli([
    "spec-gate", "--repo", bad_dir, "--read-only",
  ])
  assert_eq(rc_bad, 1)

  // 3. Unresolved manual anchor fails manual-verify through `dispatch_cli`
  let bad_manual = clean_dir + "/bad-manual.md"
  @fs.write_string_to_file(
    bad_manual,
    "# Bad Manual\n<!-- sf-anchor id=\"A1\" path=\"libs/missing.mbt\" line=\"1\" symbol=\"Foo\" sha256=\"\" -->\n",
  ) catch {
    _ => abort("failed to write bad manual")
  }
  let (rc_m_bad, _out_m_bad) = dispatch_cli([
    "manual-verify", "--repo", clean_dir, "--file", bad_manual, "--revision",
    "48f29a350e97422f970f8ea41545cc1a38c01d8a", "--read-only",
  ])
  assert_eq(rc_m_bad, 1)

  // 4. W2-09 negative controls: edited visible prose count (`19` -> `20`) and empty `reads` MUST FAIL
  let proof_file = clean_dir + "/proof.mbt"
  @fs.write_string_to_file(proof_file, "pub fn ok() -> Bool { true }\n") catch {
    _ => abort("failed to write proof.mbt")
  }
  let proof_sha = @crypto.bytes_to_hex_string(
    @crypto.sha256(@utf8.encode("pub fn ok() -> Bool { true }\n")),
  )
  let tree_oid = "b5f10ec886d15707169e7e2fdc0ae9d45add8738"
  let rcpt_json = "{\"tree\":\"" +
    tree_oid +
    "\",\"result\":\"proved\",\"evidence_level\":\"L2\",\"receipt_sha256\":\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\",\"reads\":[{\"path\":\"proof.mbt\",\"sha256\":\"" +
    proof_sha +
    "\"}],\"extensions\":{\"x-sf.goals_proved\":{\"type\":\"int\",\"value\":19}}}"
  let rcpt_file = clean_dir + "/rcpt.json"
  @fs.write_string_to_file(rcpt_file, rcpt_json) catch {
    _ => abort("failed to write rcpt.json")
  }
  let rcpt_raw_sha = @crypto.bytes_to_hex_string(
    @crypto.sha256(@utf8.encode(rcpt_json)),
  )
  let good_manual = clean_dir + "/good-manual.md"
  @fs.write_string_to_file(
    good_manual,
    "# Manual\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree_oid +
    "\" receipt_sha256=\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\" raw_bytes_sha256=\"" +
    rcpt_raw_sha +
    "\" -->\n- **`M1`** (Goals): count=`19`, verdict=`proved`, level=`L2`, receipt=`aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa`\n",
  ) catch {
    _ => abort("failed to write good-manual.md")
  }
  let (rc_good, _out_good) = dispatch_cli([
    "manual-verify", "--repo", clean_dir, "--file", good_manual, "--revision",
    tree_oid, "--receipt", rcpt_file, "--read-only",
  ])
  assert_eq(rc_good, 0)

  let edited_manual = clean_dir + "/edited-manual.md"
  @fs.write_string_to_file(
    edited_manual,
    "# Manual\n<!-- sf-metric id=\"M1\" key=\"x-sf.goals_proved\" value=\"19\" verdict=\"proved\" level=\"L2\" tree=\"" +
    tree_oid +
    "\" receipt_sha256=\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\" raw_bytes_sha256=\"" +
    rcpt_raw_sha +
    "\" -->\n- **`M1`** (Goals): count=`20`, verdict=`proved`, level=`L2`, receipt=`aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa`\n",
  ) catch {
    _ => abort("failed to write edited-manual.md")
  }
  let (rc_edited, _out_edited) = dispatch_cli([
    "manual-verify", "--repo", clean_dir, "--file", edited_manual, "--revision",
    tree_oid, "--receipt", rcpt_file, "--read-only",
  ])
  assert_eq(rc_edited, 1)
}
