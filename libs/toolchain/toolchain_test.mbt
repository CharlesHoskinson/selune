///|
test "canonical toolchain.lock parse and digest match sha256sum" {
  let lock_toml =
    #|# Canonical pinned toolchain lock for MoonBit Agentic Platform
    #|# ToolchainDigest = "tc:sha256:" + sha256(exact bytes of this file)
    #|
    #|[moonbit]
    #|arch = "linux-aarch64"
    #|core = "1.0.0-rc1+3c0520448"
    #|moon = "0.1.20261126 (ccd306a 2026-11-26)"
    #|moonc = "v1.0.0-rc1+3c0520448 (2026-11-26)"
    #|moonrun = "0.1.20261126 (ccd306a 2026-11-26)"
    #|toolchain = "1.0.0-rc1+3c0520448"
    #|x = "0.5.9"
    #|x_checksum = "410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86"
    #|
    #|[verification]
    #|solvers = []
    #|why3 = "1.7.2"
    #|
    #|[syntax]
    #|moonbit_agent_guide = "7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442"
    #|moonbit_parser = "d7972eacc35bf9fa6eeaa0d0135096b17227270a"
    #|tree_sitter_cli = "0.26.9"
    #|tree_sitter_moonbit = "dd8c9ebab659cf5cd039342704e42aca88b2b34a"
    #|
    #|[platform]
    #|bubblewrap = "0.13.1"
    #|clang = "23.1.3"
    #|fact_extractor = "0.1.0"
    #|fact_schema = "moonbit-source-facts/1"
    #|graphify = "0.9.121"
    #|node = "26.13.1"
    #|python = "3.14.8"
    #|quint = "0.34.0"
    #|sqlite3 = "3.54.0"
    #|
  let lock = @agentic_toolchain.parse_toolchain_lock(lock_toml)
  assert_eq(lock.toolchain, "1.0.0-rc1+3c0520448")
  assert_eq(lock.core, "1.0.0-rc1+3c0520448")
  assert_eq(lock.x, "0.5.9")
  assert_eq(lock.why3, "1.7.2")
  assert_eq(lock.solvers.length(), 0)
  assert_eq(
    lock.tree_sitter_moonbit,
    "dd8c9ebab659cf5cd039342704e42aca88b2b34a",
  )
  assert_eq(lock.fact_schema, "moonbit-source-facts/1")
  assert_eq(
    @agentic_toolchain.canonical_toolchain_digest(lock_toml),
    "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb",
  )
}

///|
test "pinned toolchain digest is the current lock pin (R1-02)" {
  // The fixture above is a golden snapshot; this pin is the digest of the
  // real toolchain.lock bytes. scripts/doctor.sh (toolchain-digest check)
  // recomputes sha256 of the real lock and fails on any drift, and this
  // assert fails if pinned_toolchain_digest itself drifts.
  assert_eq(
    @agentic_toolchain.pinned_toolchain_digest,
    "tc:sha256:317cbbb43e5d34ff9a3a35728850e40c24af27d70f6a39c184926ec4921bac47",
  )
}

///|
test "golden moon check --output-json parser (E4188 + passing)" {
  let failing_json =
    #|{"$message_type":"diagnostic","level":"warning","error_code":67,"path":"/tmp/e4188/main.mbt","loc":"2:1-2:6","message":"Warning (unused_async): This `async` annotation is useless.","context":"1 |///|\n2 |async fn bad_async() -> Unit raise? {\n"}
    #|{"$message_type":"diagnostic","level":"error","error_code":4188,"path":"/tmp/e4188/main.mbt","loc":"2:30-2:36","message":"Using error polymorphism (`raise?`) with `async` is currently not supported.","context":"2 |async fn bad_async() -> Unit raise? {\n"}
    #|Failed with 1 warnings, 1 errors.
    #|Error: failed when checking project
  let res = @agentic_toolchain.parse_check_json(failing_json)
  assert_eq(res.warning_count, 1)
  assert_eq(res.error_count, 1)
  assert_eq(res.up_to_date, false)
  assert_eq(res.diagnostics.length(), 2)
  assert_eq(res.diagnostics[1].error_code, 4188)
  assert_eq(res.diagnostics[1].level, "error")
  assert_eq(
    res.diagnostics[1].range,
    Some({ start: { line: 2, col: 30, }, end: { line: 2, col: 36, }, }),
  )

  let ok_res = @agentic_toolchain.parse_check_json(
    "Finished. moon: ran 3 tasks, now up to date\n",
  )
  assert_eq(ok_res.error_count, 0)
  assert_eq(ok_res.warning_count, 0)
  assert_eq(ok_res.up_to_date, true)
}

///|
test "golden moon test --test-failure-json parser" {
  let sample =
    #|{"package":"hoskinson/fmt_probe","filename":"sample.mbt","index":"0","test_name":"failing probe","message":"sample.mbt:30:3-30:18@hoskinson/fmt_probe FAILED: `1 != 2`"}
    #|Total tests: 1, passed: 0, failed: 1.
  let res = @agentic_toolchain.parse_test_output(sample)
  assert_eq(res.total, 1)
  assert_eq(res.passed, 0)
  assert_eq(res.failed, 1)
  assert_eq(res.unsupported, 0)
  assert_eq(res.failures.length(), 1)
  assert_eq(res.failures[0].pkg, "hoskinson/fmt_probe")
  assert_eq(res.failures[0].test_name, "failing probe")
}

///|
test "moon test summary accepts rc2 unsupported field" {
  let res = @agentic_toolchain.parse_test_output(
    "Total tests: 37, passed: 30, failed: 0, unsupported: 7\n",
  )
  assert_eq(res.total, 37)
  assert_eq(res.passed, 30)
  assert_eq(res.failed, 0)
  assert_eq(res.unsupported, 7)
}

///|
test "golden moon prove missing solver is never upgraded to proved" {
  let raw =
    #|Error: failed to locate any SMT solver for `moon prove`: searched for `alt-ergo`, `cvc5`, `z3` in PATH. You can also set ALTERGOPATH, CVC5PATH, or Z3PATH. Install at least one of: Alt-Ergo, CVC5, Z3.
  let res = @agentic_toolchain.parse_prove_output(1, raw)
  assert_true(res.status is MissingSolver(_))
  let ok = @agentic_toolchain.parse_prove_output(
    0, "Finished. moon: ran 2 tasks, now up to date\n",
  )
  assert_eq(ok.status, Proved)
}

///|
test "golden moon ide peek-def, find-references, hover, workspace-symbols, codelens" {
  let peek_raw =
    #|[{"path":"/exp/mod_a/lib.mbt","range":"3:8-3:11"}]
  let defs = @agentic_toolchain.parse_peek_def_json(peek_raw)
  assert_eq(defs.length(), 1)
  assert_eq(defs[0].path, "/exp/mod_a/lib.mbt")
  assert_eq(defs[0].range.start, { line: 3, col: 8, })
  assert_eq(defs[0].range.end, { line: 3, col: 11, })

  let refs_raw =
    #|[{"path":"/exp/mod_a/lib.mbt","range":"10:3-10:6","is_test":false},{"path":"/exp/mod_a/lib_test.mbt","range":"3:20-3:23","is_test":true}]
  let refs = @agentic_toolchain.parse_find_references_json(refs_raw)
  assert_eq(refs.length(), 2)
  assert_eq(refs[0].is_test, false)
  assert_eq(refs[1].is_test, true)
  assert_eq(@agentic_toolchain.parse_find_references_json("null").length(), 0)

  let hover_raw =
    #|{"range":"3:8-3:11","contents":["```moonbit\nfn add(a : Int, b : Int) -> Int\n```","\n Add two integers."]}
  let hover = @agentic_toolchain.parse_hover_json(hover_raw)
  assert_eq(hover.range.start, { line: 3, col: 8, })
  assert_eq(hover.contents.length(), 2)

  let batch_raw =
    #|[{"loc":"./a.mbt:1:1","result":{"range":"1:1-1:4","contents":["fn f()"]}},{"loc":"./a.mbt:9:9","error":"not found"}]
  let batch = @agentic_toolchain.parse_hover_batch_json(batch_raw)
  assert_eq(batch.length(), 2)
  assert_true(batch[0].result is Some(_))
  assert_eq(batch[1].error, Some("not found"))

  let ws_raw =
    #|[{"name":"pub (all) struct Account","kind":"Object","location":{"path":"/exp/sample.mbt","range":"2:1-5:2"}},{"name":"pub fn Account::deposit","kind":"Function","location":{"path":"/exp/sample.mbt","range":"24:1-26:2"}}]
  let syms = @agentic_toolchain.parse_workspace_symbols_json(ws_raw)
  assert_eq(syms.length(), 2)
  assert_eq(syms[0].kind, "Object")
  assert_eq(syms[1].name, "pub fn Account::deposit")

  let cl_raw =
    #|[{"command":{"arguments":["/exp/mod_a/lib.mbt","3:8-3:8",[{"range":"10:3-10:6","path":"/exp/mod_a/lib.mbt","is_test":false},{"range":"3:20-3:23","path":"/exp/mod_a/lib_test.mbt","is_test":true}]],"command":"moonbit.action.goToLocations","title":"Local: 2 (1 in test)"},"range":"3:1-3:1"},{"command":{"arguments":["/exp/mod_a/lib.mbt","3:8-3:8"],"command":"moonbit.executeReferenceProvider","title":"Outside"},"range":"3:1-3:1"}]
  let lenses = @agentic_toolchain.parse_codelens_json(cl_raw)
  assert_eq(lenses.length(), 2)
  assert_eq(lenses[0].title, "Local: 2 (1 in test)")
  assert_eq(lenses[0].locations.length(), 2)
  assert_eq(lenses[1].locations.length(), 0)
}

///|
test "golden moon ide rename, outline, analyze, doc, and mbti parsers" {
  let rename_raw =
    #|*** Begin Patch
    #|*** Update File: /exp/mod_a/lib.mbt
    #|@@
    #| ///|
    #|-pub fn add(a : Int, b : Int) -> Int {
    #|+pub fn sum_ints(a : Int, b : Int) -> Int {
    #|   a + b
    #| }
    #|@@
    #|-  add(x, x)
    #|+  sum_ints(x, x)
    #|*** Update File: /exp/mod_a/lib_test.mbt
    #|@@
    #|-  assert_eq(@mod_a.add(2, 3), 5)
    #|+  assert_eq(@mod_a.sum_ints(2, 3), 5)
    #|*** End Patch
  let patches = @agentic_toolchain.parse_rename_patch(rename_raw)
  assert_eq(patches.length(), 2)
  assert_eq(patches[0].path, "/exp/mod_a/lib.mbt")
  assert_eq(patches[0].hunks.length(), 2)
  assert_eq(patches[1].hunks.length(), 1)

  let outline_raw =
    #|sample.mbt:
    #| 2 |pub(all) struct Account {
    #|   |...
    #|24 |pub fn Account::deposit(self : Account, amount : Int) -> Account {
    #|   |...
  let outline = @agentic_toolchain.parse_outline_text(outline_raw)
  assert_eq(outline.length(), 2)
  assert_eq(outline[0].file, "sample.mbt")
  assert_eq(outline[0].line, 2)
  assert_eq(outline[1].line, 24)

  let analyze_raw =
    #|package "hoskinson/mod_a"
    #|
    #|// Values
    #|pub fn add(Int32, Int32) -> Int32  // usage: 1 (1 in test)
    #|pub fn double(Int32) -> Int32      // usage: 3 (1 in test)
  let analyze = @agentic_toolchain.parse_analyze_text(analyze_raw)
  assert_eq(analyze.length(), 2)
  assert_eq(analyze[0].pkg, "hoskinson/mod_a")
  assert_eq(analyze[0].total_usages, Some(1))
  assert_eq(analyze[0].test_usages, Some(1))
  assert_eq(analyze[1].total_usages, Some(3))

  let doc_raw =
    #|package "hoskinson/fmt_probe" // hoskinson/fmt_probe@0.1.0
    #|struct Account {
    #|  balance : Int32
    #|  id : String
    #|}
    #|
    #|  pub fn Account::deposit(Self, Int32) -> Self
    #|  pub impl Describable for Account
  let doc = @agentic_toolchain.parse_doc_text(doc_raw)
  assert_eq(doc.pkg, "hoskinson/fmt_probe")
  assert_eq(doc.module_version, Some("hoskinson/fmt_probe@0.1.0"))
  assert_eq(doc.signatures.length(), 3)

  let mbti_raw =
    #|// Generated using `moon info`, DON'T EDIT IT
    #|package "hoskinson/mod_a"
    #|
    #|import {
    #|  "moonbitlang/core/json",
    #|}
    #|
    #|// Values
    #|pub fn add(Int32, Int32) -> Int32
    #|
    #|// Types and methods
    #|pub(all) struct Account {
    #|  id : String
    #|}
  let mbti = @agentic_toolchain.parse_mbti(mbti_raw)
  assert_eq(mbti.pkg, "hoskinson/mod_a")
  assert_eq(mbti.imports, ["moonbitlang/core/json"])
  assert_eq(mbti.values, ["pub fn add(Int32, Int32) -> Int32"])
  assert_eq(
    @agentic_toolchain.mbti_digest(mbti_raw),
    @agentic_toolchain.mbti_digest(mbti_raw + "\n"),
  )
}

///|
test "command builders produce deterministic pinned argv" {
  let c = @agentic_toolchain.cmd_check(
    frozen=true,
    deny_warn=true,
    target_dir="/tmp/b",
  )
  assert_eq(c.program, "moon")
  assert_eq(c.args, [
    "check", "--frozen", "--deny-warn", "--output-json", "--target-dir", "/tmp/b",
  ])
  let h = @agentic_toolchain.cmd_ide_hover(
    ["./a.mbt:1:1", "./a.mbt:2:3"],
    no_check=true,
  )
  assert_eq(h.args, [
    "ide", "hover", "--loc", "./a.mbt:1:1", "--loc", "./a.mbt:2:3", "--json", "--no-check",
  ])
}

///|
test "Gap 77: canonical_toolchain_digest normalizes CRLF and parse_prove_output catches plain-text failure" {
  let lf = "[moonbit]\ntoolchain = \"1.0.0-rc1\"\n"
  let crlf = "[moonbit]\r\ntoolchain = \"1.0.0-rc1\"\r\n"
  assert_eq(
    @agentic_toolchain.canonical_toolchain_digest(lf),
    @agentic_toolchain.canonical_toolchain_digest(crlf),
  )
  let failed = @agentic_toolchain.parse_prove_output(
    1,
    "hoskinson/pkg/proofs\n  Failed: 1 of 2 goals failed\n",
  )
  assert_eq(failed.status, Failed)
}

///|
test "QG10: parse_toolchain_lock accepts zero-Python toolchain.lock without platform.python" {
  let lock_toml =
    #|[moonbit]
    #|arch = "linux-aarch64"
    #|core = "1.0.0-rc1+3c0520448"
    #|moon = "0.1.20261126 (ccd306a 2026-11-26)"
    #|moonc = "v1.0.0-rc1+3c0520448 (2026-11-26)"
    #|moonrun = "0.1.20261126 (ccd306a 2026-11-26)"
    #|toolchain = "1.0.0-rc1+3c0520448"
    #|x = "0.5.9"
    #|x_checksum = "410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86"
    #|
    #|[verification]
    #|solvers = ["z3 5.3.3", "cvc5 1.4.2"]
    #|why3 = "1.7.2"
    #|
    #|[syntax]
    #|moonbit_agent_guide = "7fc203dfb9d0926c1b7d36ff02527cfdf4c8e442"
    #|moonbit_parser = "d7972eacc35bf9fa6eeaa0d0135096b17227270a"
    #|tree_sitter_cli = "0.26.9"
    #|tree_sitter_moonbit = "dd8c9ebab659cf5cd039342704e42aca88b2b34a"
    #|
    #|[platform]
    #|bubblewrap = "0.13.1"
    #|clang = "23.1.3"
    #|fact_extractor = "0.1.0"
    #|fact_schema = "moonbit-source-facts/1"
    #|graphify = "0.9.121"
    #|node = "26.13.1"
    #|quint = "0.35.0"
    #|sqlite3 = "3.54.0"
    #|
  let lock = @agentic_toolchain.parse_toolchain_lock(lock_toml)
  assert_eq(lock.python, "")
  assert_eq(lock.bubblewrap, "0.13.1")
  assert_eq(lock.node, "26.13.1")
}
