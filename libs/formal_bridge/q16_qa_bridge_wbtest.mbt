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
fn q16_fb_valid_manifest(tree : String) -> Q16ToolAdapterManifest {
  let controls : Array[Q16ControlRecord] = []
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
    controls.push({
      tool_id: tool,
      control_kind: "positive",
      target_path: "qa/" + tool + "/pos",
      expected_verdict: pos_verdict,
      observed_verdict: pos_verdict,
      exit_code: 0,
      tree_oid: tree,
      dirty_count: 0,
      diagnostic_excerpt: "ok",
      receipt_path: "receipts/" + tool + "_pos.json",
    })
    controls.push({
      tool_id: tool,
      control_kind: "negative",
      target_path: "qa/" + tool + "/neg",
      expected_verdict: neg_verdict,
      observed_verdict: neg_verdict,
      exit_code: if tool == "z3" || tool == "cvc5" || tool == "bitwuzla" {
        0
      } else {
        1
      },
      tree_oid: tree,
      dirty_count: 0,
      diagnostic_excerpt: "planted-fault-caught",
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
