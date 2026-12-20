///|
/// Whitebox tests for T16 Formal QA Tool-Adapter Manifest & Control-Record Bridge
/// (`libs/formal_bridge/q16_qa_bridge.mbt`, wasm-clean across native/wasm/wasm-gc/js).

///|
fn q16_fb_tree40(ch : String) -> String {
  let sb = StringBuilder(capacity=40)
  for _ in 0..<40 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn q16_fb_tool_cmd(tool : String, target : String) -> (String, Array[String]) {
  match tool {
    "moon-prove" => ("moon", ["moon", "prove", "--frozen", target])
    "quint" => ("quint", ["quint", "verify", "--invariant=inv_all", target])
    "lean4" => ("lean", ["lean", "-R", "qa/lean4", target])
    "mars" => ("mars1", ["mars1", "check", target])
    "drwatt" => ("drwatt", ["drwatt", "check", target])
    "openspec" => ("openspec", ["openspec", "validate", target])
    "z3" => ("z3", ["z3", "-smt2", target])
    "cvc5" => ("cvc5", ["cvc5", "--lang", "smt2", target])
    "bitwuzla" => ("bitwuzla", ["bitwuzla", "--smt2", target])
    "cbmc" => ("cbmc", ["cbmc", "--bounds-check", target])
    _ => (tool, [tool, "check", target])
  }
}

///|
fn q16_fb_neg_diag(tool : String) -> String {
  match tool {
    "moon-prove" => "Failed goals: 2"
    "quint" => "[violation] Found an issue (29ms at 34 traces/second)."
    "lean4" => "qa/lean4/negative.lean:4:0: error: MARS NEG: forbidden sorryAx"
    "mars" =>
      "<input>:1:1: error[MARS-E091]: Q14-19: obligation ledger 'SilverfireV1' must import a versioned TrustCatalog by name and sha256 digest"
    "drwatt" =>
      "Reason: SEL-001: statement must match a supported EARS sentence"
    "openspec" =>
      "\u2717 [ERROR] auditor-interface/spec.md: ADDED \"Q04-01 Uniform Backend Interface Per Row\" must include at least one scenario"
    "z3" => "(error \"line 34 column 10: check annotation that says unsat\")"
    "cvc5" => "(error \"Expected result unsat but got sat\")"
    "bitwuzla" =>
      "[error] qa/bitwuzla/negative.smt2:34:11: 'sat' but status is 'unsat'"
    "cbmc" => "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED"
    _ => "TOOL-NEG-DIAG"
  }
}

///|
fn q16_fb_obs_neg_diag(tool : String) -> String {
  match tool {
    "drwatt" =>
      "Reason: SEL-001: statement must match a supported EARS sentence"
    "openspec" =>
      "\u2717 [ERROR] auditor-interface/spec.md: ADDED \"Q04-01 Uniform Backend Interface Per Row\" must include at least one scenario"
    "cbmc" => "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED"
    _ => q16_fb_neg_diag(tool)
  }
}

///|
fn q16_fb_valid_manifest(tree : String) -> Q16ToolAdapterManifest {
  let controls : Array[Q16ControlRecord] = []
  let checker_dig = sha256_utf8_hex("mars1-q16-bridge-checker")
  let tc_dig = "tc:sha256:" + sha256_utf8_hex("toolchain-lock-v1")
  for tool in q16_installed_tool_ids() {
    let pos_verdict = if tool == "moon-prove" ||
      tool == "lean4" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      VerdictProved
    } else {
      VerdictPassed
    }
    let neg_verdict = if tool == "quint" ||
      tool == "z3" ||
      tool == "cvc5" ||
      tool == "bitwuzla" ||
      tool == "cbmc" {
      VerdictCounterexample
    } else if tool == "moon-prove" {
      VerdictDisproved
    } else {
      VerdictFailed
    }
    let pos_target = "qa/" + tool + "/pos.txt"
    let neg_target = "qa/" + tool + "/neg.txt"
    let (pos_exe, pos_cmd) = q16_fb_tool_cmd(tool, pos_target)
    let (neg_exe, neg_cmd) = q16_fb_tool_cmd(tool, neg_target)
    let neg_exit = if tool == "cbmc" { 10 } else { 1 }
    let neg_diag = q16_fb_neg_diag(tool)
    controls.push({
      tool_id: tool,
      control_kind: "positive",
      row: "QA-" + tool + "-positive",
      method_name: "formal-qa-" + tool + "-positive",
      target_path: pos_target,
      input_sha256: sha256_utf8_hex("measured:" + pos_target),
      executable: pos_exe,
      command: pos_cmd,
      checker_digest: checker_dig,
      toolchain_digest: tc_dig,
      fault_id: "",
      expected_verdict: pos_verdict,
      observed_verdict: pos_verdict,
      expected_exit_code: 0,
      exit_code: 0,
      tree_oid: tree,
      dirty_count: 0,
      expected_diagnostic: "",
      diagnostic_excerpt: "verified cleanly",
      receipt_path: "receipts/" + tool + "_pos.json",
    })
    controls.push({
      tool_id: tool,
      control_kind: "negative",
      row: "QA-" + tool + "-negative",
      method_name: "formal-qa-" + tool + "-negative",
      target_path: neg_target,
      input_sha256: sha256_utf8_hex("measured:" + neg_target),
      executable: neg_exe,
      command: neg_cmd,
      checker_digest: checker_dig,
      toolchain_digest: tc_dig,
      fault_id: q16_fb_expected_negative_fault_id(tool),
      expected_verdict: neg_verdict,
      observed_verdict: neg_verdict,
      expected_exit_code: neg_exit,
      exit_code: neg_exit,
      tree_oid: tree,
      dirty_count: 0,
      expected_diagnostic: neg_diag,
      diagnostic_excerpt: q16_fb_obs_neg_diag(tool),
      receipt_path: "receipts/" + tool + "_neg.json",
    })
  }
  let disclosures : Array[Q16UninstalledToolDisclosure] = []
  for tool in q16_uninstalled_owner_gated_tool_ids() {
    disclosures.push({
      tool_id: tool,
      owner_gate: "T-OWN-02",
      status: "NEEDS-RUN",
      release_credit: false,
      claimed_installed: false,
      reason: "Uninstalled under T-OWN-02; zero release credit",
    })
  }
  {
    schema: Q16_QA_MANIFEST_SCHEMA_V1,
    tree_oid: tree,
    dirty_count: 0,
    installed_tool_controls: controls,
    uninstalled_disclosures: disclosures,
  }
}

///|
test "T16 formal_bridge positive: 10-tool manifest roundtrip JSON and validation passes" {
  let tree = q16_fb_tree40("a")
  let manifest = q16_fb_valid_manifest(tree)
  let raw = manifest.to_canonical_json()
  let parsed = match parse_q16_qa_manifest_json(raw) {
    Ok(m) => m
    Err(e) => fail("expected valid manifest JSON parse, got: " + e)
  }
  assert_eq(parsed, manifest)
  let rep = validate_q16_qa_manifest_json(raw, tree, 0)
  assert_true(rep.ok)
  assert_eq(rep.verdict, VerdictPassed)
  assert_eq(rep.installed_tools_covered, 10)
  assert_eq(rep.missing_tools.length(), 0)
  assert_eq(rep.uninstalled_falsely_credited, 0)
  assert_eq(rep.needs_run_tools.length(), 4)
}

///|
test "T16 formal_bridge negative: missing tool, dirty tree, inconclusive negative control, and uninstalled T-OWN-02 credit fail closed" {
  let tree = q16_fb_tree40("b")

  // 1. Missing cbmc negative control
  let m_missing = q16_fb_valid_manifest(tree)
  let filtered = m_missing.installed_tool_controls.filter(fn(c) {
    !(c.tool_id == "cbmc" && c.control_kind == "negative")
  })
  let rep_missing = validate_q16_qa_manifest(
    { ..m_missing, installed_tool_controls: filtered },
    tree,
    0,
  )
  assert_false(rep_missing.ok)
  assert_eq(rep_missing.verdict, VerdictFailed)
  assert_eq(rep_missing.installed_tools_covered, 9)

  // 2. Negative control with VerdictTimeout rejected (crash/timeout cannot pass neg control)
  let m_timeout = q16_fb_valid_manifest(tree)
  m_timeout.installed_tool_controls[1] = {
    ..m_timeout.installed_tool_controls[1],
    observed_verdict: VerdictTimeout,
  }
  let rep_timeout = validate_q16_qa_manifest(m_timeout, tree, 0)
  assert_false(rep_timeout.ok)
  assert_true(
    rep_timeout.reasons.iter().any(fn(r) { r.contains("Q16[negative-control-not-caught]") }),
  )

  // 3. Uninstalled tool claiming passed / release_credit rejected
  let m_uninst = q16_fb_valid_manifest(tree)
  m_uninst.uninstalled_disclosures[0] = {
    tool_id: "jasminc",
    owner_gate: "T-OWN-02",
    status: "passed",
    release_credit: true,
    claimed_installed: true,
    reason: "forged",
  }
  let rep_uninst = validate_q16_qa_manifest(m_uninst, tree, 0)
  assert_false(rep_uninst.ok)
  assert_eq(rep_uninst.uninstalled_falsely_credited, 1)
  assert_true(
    rep_uninst.reasons.iter().any(fn(r) {
      r.contains("Q16[uninstalled-tool-credit-rejected]")
    }),
  )

  // 4. Dirty tree rejected
  let m_dirty = q16_fb_valid_manifest(tree)
  let rep_dirty = validate_q16_qa_manifest(m_dirty, tree, 1)
  assert_false(rep_dirty.ok)
  assert_true(
    rep_dirty.reasons.iter().any(fn(r) { r.contains("Q16[dirty-tree-rejected]") }),
  )
}

///|
test "W4-08 formal_bridge negative: incidental negative tool failure, empty input_sha256, nominal --qa command, and swapped fault_id fail closed" {
  let tree = q16_fb_tree40("c")

  // 1. Incidental negative failure (exit 127 + command not found)
  let m_inc = q16_fb_valid_manifest(tree)
  m_inc.installed_tool_controls[1] = {
    ..m_inc.installed_tool_controls[1],
    exit_code: 127,
    diagnostic_excerpt: "sh: 1: moon: command not found",
  }
  let rep_inc = validate_q16_qa_manifest(m_inc, tree, 0)
  assert_false(rep_inc.ok)
  assert_true(
    rep_inc.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-diagnostic-mismatch]")
    }),
  )

  // 2. Empty input_sha256 -> Q16[empty-control-reads]
  let m_emp = q16_fb_valid_manifest(tree)
  m_emp.installed_tool_controls[1] = {
    ..m_emp.installed_tool_controls[1],
    input_sha256: "",
  }
  let rep_emp = validate_q16_qa_manifest(m_emp, tree, 0)
  assert_false(rep_emp.ok)
  assert_true(
    rep_emp.reasons.iter().any(fn(r) {
      r.contains("Q16[empty-control-reads]")
    }),
  )

  // 3. Nominal `--qa` command -> Q16[nominal-or-missing-command]
  let m_qa = q16_fb_valid_manifest(tree)
  m_qa.installed_tool_controls[3] = {
    ..m_qa.installed_tool_controls[3],
    command: ["quint", "--qa", "negative"],
  }
  let rep_qa = validate_q16_qa_manifest(m_qa, tree, 0)
  assert_false(rep_qa.ok)
  assert_true(
    rep_qa.reasons.iter().any(fn(r) {
      r.contains("Q16[nominal-or-missing-command]")
    }),
  )

  // 4. Swapped fault_id across tools -> Q16[swapped-control-case]
  let m_swap = q16_fb_valid_manifest(tree)
  m_swap.installed_tool_controls[13] = {
    ..m_swap.installed_tool_controls[13],
    fault_id: "Q16-NEG-CBMC",
  }
  let rep_swap = validate_q16_qa_manifest(m_swap, tree, 0)
  assert_false(rep_swap.ok)
  assert_true(
    rep_swap.reasons.iter().any(fn(r) {
      r.contains("Q16[swapped-control-case]")
    }),
  )
}

///|
test "W4-08 r3 formal_bridge negative: joint unrelated diagnostic relabeling, unauthorized exit code (2 on z3), unauthorized verdict, and version-only command fail closed" {
  let tree = q16_fb_tree40("d")

  // 1. Astra reproducer: BOTH expected_diagnostic and diagnostic_excerpt set to "unrelated configuration mismatch" on z3
  let m_rel = q16_fb_valid_manifest(tree)
  for i in 0..<m_rel.installed_tool_controls.length() {
    if m_rel.installed_tool_controls[i].tool_id == "z3" &&
      m_rel.installed_tool_controls[i].control_kind == "negative" {
      m_rel.installed_tool_controls[i] = {
        ..m_rel.installed_tool_controls[i],
        expected_diagnostic: "unrelated configuration mismatch",
        diagnostic_excerpt: "unrelated configuration mismatch",
      }
    }
  }
  let rep_rel = validate_q16_qa_manifest(m_rel, tree, 0)
  assert_false(rep_rel.ok)
  assert_eq(rep_rel.installed_tools_covered, 9)
  assert_true(
    rep_rel.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-diagnostic-mismatch]")
    }),
  )

  // 2. Unauthorized exit code: BOTH expected_exit_code and exit_code set to 2 on z3
  let m_ex2 = q16_fb_valid_manifest(tree)
  for i in 0..<m_ex2.installed_tool_controls.length() {
    if m_ex2.installed_tool_controls[i].tool_id == "z3" &&
      m_ex2.installed_tool_controls[i].control_kind == "negative" {
      m_ex2.installed_tool_controls[i] = {
        ..m_ex2.installed_tool_controls[i],
        expected_exit_code: 2,
        exit_code: 2,
      }
    }
  }
  let rep_ex2 = validate_q16_qa_manifest(m_ex2, tree, 0)
  assert_false(rep_ex2.ok)
  assert_eq(rep_ex2.installed_tools_covered, 9)
  assert_true(
    rep_ex2.reasons.iter().any(fn(r) {
      r.contains("Q16[negative-control-exit-mismatch]")
    }),
  )

  // 3. Version-only command on z3 positive control
  let m_ver = q16_fb_valid_manifest(tree)
  for i in 0..<m_ver.installed_tool_controls.length() {
    if m_ver.installed_tool_controls[i].tool_id == "z3" &&
      m_ver.installed_tool_controls[i].control_kind == "positive" {
      m_ver.installed_tool_controls[i] = {
        ..m_ver.installed_tool_controls[i],
        command: ["z3", "--version", "qa/z3/pos.txt"],
      }
    }
  }
  let rep_ver = validate_q16_qa_manifest(m_ver, tree, 0)
  assert_false(rep_ver.ok)
  assert_true(
    rep_ver.reasons.iter().any(fn(r) {
      r.contains("Q16[nominal-or-missing-command]")
    }),
  )
}

///|
test "W4-08 fu formal_bridge: reject MARS-E001, MARS-E0910, DRWATT-E001, OPENSPEC-E001, and non-sorryAx lean4" {
  let tree = q16_fb_tree40("e")

  let probe = fn(tool_id : String, diag : String) -> Q16BridgeValidationReport {
    let m = q16_fb_valid_manifest(tree)
    for i in 0..<m.installed_tool_controls.length() {
      if m.installed_tool_controls[i].tool_id == tool_id &&
        m.installed_tool_controls[i].control_kind == "negative" {
        m.installed_tool_controls[i] = {
          ..m.installed_tool_controls[i],
          expected_diagnostic: diag,
          diagnostic_excerpt: diag,
        }
      }
    }
    validate_q16_qa_manifest(m, tree, 0)
  }

  // Astra exact probe: BOTH expected and observed on mars set to "MARS-E001: unrelated parse error"
  let rep_e001 = probe("mars", "MARS-E001: unrelated parse error")
  assert_false(rep_e001.ok)
  assert_eq(rep_e001.installed_tools_covered, 9)
  assert_true(
    rep_e001.reasons
    .iter()
    .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
  )

  // Digit boundary probe: MARS-E0910 must NOT match MARS-E091
  let rep_e0910 = probe("mars", "MARS-E0910: wrong code")
  assert_false(rep_e0910.ok)
  assert_eq(rep_e0910.installed_tools_covered, 9)
  assert_true(
    rep_e0910.reasons
    .iter()
    .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
  )

  // Removed generic prefixes & lean4 sorryAx pin
  for pair in [
    ("drwatt", "DRWATT-E001: unrelated"),
    ("openspec", "OPENSPEC-E001: unrelated"),
    ("lean4", "type mismatch"),
  ] {
    let (tool_id, diag) = pair
    let rep = probe(tool_id, diag)
    assert_false(rep.ok)
    assert_eq(rep.installed_tools_covered, 9)
    assert_true(
      rep.reasons
      .iter()
      .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
    )
  }
}

///|
test "W4-08 fu2 formal_bridge: reject Astra OpenSpec ScenarioUnrelated, Moon Failed goals: 0, CBMC VERIFICATION FAILED_OTHER, and all substring/zero-count spoofs" {
  let tree = q16_fb_tree40("f")

  let probe = fn(tool_id : String, diag : String) -> Q16BridgeValidationReport {
    let m = q16_fb_valid_manifest(tree)
    for i in 0..<m.installed_tool_controls.length() {
      if m.installed_tool_controls[i].tool_id == tool_id &&
        m.installed_tool_controls[i].control_kind == "negative" {
        m.installed_tool_controls[i] = {
          ..m.installed_tool_controls[i],
          expected_diagnostic: diag,
          diagnostic_excerpt: diag,
        }
      }
    }
    validate_q16_qa_manifest(m, tree, 0)
  }

  let bad_cases : Array[(String, String)] = [
    // Astra's 3 exact W4-08 probes:
    ("openspec", "ScenarioUnrelated"),
    ("moon-prove", "Failed goals: 0"),
    ("cbmc", "VERIFICATION FAILED_OTHER"),
    // Additional strict structural & zero-count & boundary probes:
    ("openspec", "Scenario"),
    (
      "openspec",
      "[ERROR] auditor-interface/spec.md: ADDED \"Q04-01\" must include at least one scenario_OTHER",
    ),
    ("moon-prove", "Failed goals: 00"),
    ("moon-prove", "Failed goals: 01"),
    ("moon-prove", "Failed goals: 1_OTHER"),
    ("moon-prove", "Failed goals: 2/1"),
    ("cbmc", "VERIFICATION FAILED: unrelated"),
    ("cbmc", "** 0 of 10 failed | VERIFICATION FAILED"),
    ("cbmc", "** 11 of 10 failed | VERIFICATION FAILED"),
    ("quint", "[violation]_OTHER"),
    ("quint", "[violation] unrelated"),
    ("lean4", "sorryAx"),
    ("lean4", "sorryAx_other"),
    (
      "lean4",
      "qa/lean4/negative.lean:4:0: error: MARS NEG: forbidden sorryAx_other",
    ),
    ("mars", "MARS-E001: unrelated parse error"),
    ("mars", "MARS-E0910: wrong code"),
    ("mars", "MARS-E091: unrelated"),
    ("mars", "error[MARS-E091]: unrelated"),
    (
      "drwatt",
      "SEL-001: statement must match a supported EARS sentence_OTHER",
    ),
    ("drwatt", ": statement must match a supported EARS sentence"),
    ("z3", "check annotation that says unsat"),
    (
      "z3",
      "(error \"line 34 column 10: check annotation that says unsat\") trailing",
    ),
    ("cvc5", "Expected result unsat but got sat"),
    ("cvc5", "(error \"Expected result unsat but got sat\")_OTHER"),
    ("bitwuzla", "'sat' but status is 'unsat'"),
    (
      "bitwuzla",
      "[error] qa/bitwuzla/negative.smt2:34:11: 'sat' but status is 'unsat'_OTHER",
    ),
  ]

  for pair in bad_cases {
    let (tool_id, diag) = pair
    let rep = probe(tool_id, diag)
    assert_false(rep.ok)
    assert_eq(rep.installed_tools_covered, 9)
    assert_true(
      rep.reasons
      .iter()
      .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
    )
  }
}

///|
test "W4-08 fu3 formal_bridge: require complete normalized diagnostic equality with zero substring matching" {
  let tree = q16_fb_tree40("9")

  let probe_pair = fn(
    tool_id : String,
    exp_diag : String,
    obs_diag : String,
  ) -> Q16BridgeValidationReport {
    let m = q16_fb_valid_manifest(tree)
    for i in 0..<m.installed_tool_controls.length() {
      if m.installed_tool_controls[i].tool_id == tool_id &&
        m.installed_tool_controls[i].control_kind == "negative" {
        m.installed_tool_controls[i] = {
          ..m.installed_tool_controls[i],
          expected_diagnostic: exp_diag,
          diagnostic_excerpt: obs_diag,
        }
      }
    }
    validate_q16_qa_manifest(m, tree, 0)
  }

  let mismatch_pairs : Array[(String, String, String)] = [
    ("moon-prove", "Failed goals: 1", "Failed goals: 10"),
    ("moon-prove", "Failed goals: 2", "Failed goals: 20"),
    (
      "cbmc",
      "VERIFICATION FAILED",
      "** 11 of 75 failed (3 iterations) | VERIFICATION FAILED",
    ),
    (
      "quint",
      "[violation] Found an issue",
      "[violation] Found an issue (29ms at 34 traces/second).",
    ),
  ]

  for triple in mismatch_pairs {
    let (tool_id, exp_diag, obs_diag) = triple
    let rep = probe_pair(tool_id, exp_diag, obs_diag)
    assert_false(rep.ok)
    assert_eq(rep.installed_tools_covered, 9)
    assert_true(
      rep.reasons
      .iter()
      .any(fn(r) { r.contains("Q16[negative-control-diagnostic-mismatch]") }),
    )
  }

  // Positive: complete normalized equality passes (whitespace-normalized)
  let rep_ok = probe_pair(
    "quint",
    "[violation] Found an issue (29ms at 34 traces/second).",
    "  [violation]  Found   an issue (29ms at 34 traces/second).  ",
  )
  assert_true(rep_ok.ok)
  assert_eq(rep_ok.installed_tools_covered, 10)
}
