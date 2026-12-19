///|
/// Q02 pre-fix regression tests (written BEFORE editing `lattice.mbt` or any non-test file)
/// plus full executable coverage of `Q02-01`..`Q02-58` (positive + negative controls +
/// all 15 named fixtures `Q02-44`..`Q02-58`).

///|
test "Q02 pre-fix regression: exclusions precede positive levels and L3 requires strict Lean" {
  // 1. Written status `blocked` MUST yield L0 even if closure string were `model-proved` (Q02-28)
  assert_eq(
    compute_row_evidence_level(
      "requirement",
      "blocked",
      "model-proved",
      "lean",
      false,
      [],
      false,
    ),
    "L0",
  )
  // 2. `assumption` / `non_upgradable` MUST yield L0 before any positive level (Q02-28)
  assert_eq(
    compute_row_evidence_level(
      "assumption",
      "assumed",
      "model-proved",
      "lean",
      true,
      [],
      false,
    ),
    "L0",
  )
  // 3. `lean_bv_decide` MUST cap at L2, never L3 (Q02-29, Q02-31, Q02-53)
  assert_eq(
    compute_row_evidence_level(
      "requirement",
      "stubbed",
      "implementation-proved",
      "lean_bv_decide",
      false,
      [],
      false,
    ),
    "L2",
  )
  // 4. Empirical `test` evidence MUST cap at L0, never L1 (Q02-17, Q02-26, Q02-41)
  assert_eq(
    compute_row_evidence_level(
      "requirement",
      "open",
      "open",
      "",
      false,
      ["test"],
      false,
    ),
    "L0",
  )
  // 5. Unclosed `owed` row MUST stay L0 even with backing `lean4` evidence (Q02-17, Q02-26)
  assert_eq(
    compute_row_evidence_level(
      "requirement",
      "stubbed",
      "owed",
      "lean",
      false,
      ["lean4"],
      false,
    ),
    "L0",
  )
}

///|
test "Q02 pre-fix regression: audited lean_bv_decide row in check_document must cap at L2, not L3" {
  let sha_rec = "1111111111111111111111111111111111111111111111111111111111111111"
  let src =
    $|mars 1.0
    $|module PreFixBvL3Bug version 1.0.0
    $|requirement R_Bv:
    $|  status stubbed
    $|  scope implementation
    $|  priority MUST
    $|  subject x : `BitVec 64`
    $|  THE `ct_select` SHALL PROVE `ct_select x = x`
    $|  proof lean_bv_decide `CT_SELECT_BV` receipt "receipts/bv.json" sha256 "\{sha_rec}"
    $|  witness `CT_SELECT_BV`
    $|end
    $|
  let doc = @syntax.parse_mars("prefix_bv.mars", src)
  let ctx : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    file_digests: [{ path: "receipts/bv.json", actual_sha256: sha_rec, exists: true }],
    audited_rows: ["R_Bv"],
  }
  let res = check_document(doc, ctx)
  assert_true(res.ok)
  let mut got_lvl = ""
  for r in res.rows {
    if r.id == "R_Bv" {
      got_lvl = r.evidence_level
    }
  }
  assert_eq(got_lvl, "L2")
}

///|
fn q02_strict_lean_receipt(
  tree : String,
  src_dig : String,
  word : EvidenceVerdict,
) -> Q02EvidenceReceipt {
  {
    ..Q02EvidenceReceipt::default(Lean, word, tree, src_dig),
    axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
  }
}

///|
fn q02_bv_receipt(
  tree : String,
  src_dig : String,
  decl : String,
  axioms : Array[String]?,
  claimed : EvidenceLevel?,
) -> Q02EvidenceReceipt {
  {
    ..Q02EvidenceReceipt::default(LeanBvDecide, Proved, tree, src_dig),
    declaration_name: decl,
    axioms_audit: axioms,
    claimed_level: claimed,
  }
}

///|
fn q02_find_row(res : Q02GraphResult, id : String) -> Q02RowResult {
  for r in res.rows {
    if r.id == id {
      return r
    }
  }
  abort("missing row in Q02GraphResult: " + id)
}

///|
test "Q02-01..Q02-05: separate closure/level, deterministic 9-test sequence, Erratum E1, L0 obs bypass" {
  let tree = "tree-cur-01"
  let dig = "dig-cur-01"

  // Q02-01: dependency demotion in check_document recomputes L0 via separate level function (never hard-coded L2)
  let demote_src =
    #|mars 1.0
    #|module DemoteSep version 1.0.0
    #|requirement DepOpen:
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  intent "unclosed dep"
    #|end
    #|requirement Consumer:
    #|  USES DepOpen
    #|  status stubbed
    #|  scope model
    #|  priority MUST
    #|  subject x : `Nat`
    #|  THE `f` SHALL PROVE `f x = x`
    #|  proof lean `P.consumer`
    #|  witness `P.w`
    #|end
    #|
  let demote_res = check_document(
    @syntax.parse_mars("demote.mars", demote_src),
    { ..CheckContext::empty(), audited_rows: ["Consumer"] },
  )
  assert_true(demote_res.ok)
  let mut cons_closure = ""
  let mut cons_lvl = ""
  for r in demote_res.rows {
    if r.id == "Consumer" {
      cons_closure = r.closure
      cons_lvl = r.evidence_level
    }
  }
  assert_eq(cons_closure, "owed")
  assert_eq(cons_lvl, "L0")

  // Q02-02: deterministic classification on repeated runs + L0 observation bypasses Tests 1-9
  let formal_row : Q02RowInput = {
    ..Q02RowInput::formal("R_Det", ModelScope, Lean),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let (c1, _, _) = compute_closure(formal_row, false)
  let (c2, _, _) = compute_closure(formal_row, false)
  assert_eq(c1, ModelProved)
  assert_eq(c1, c2)

  let obs_row : Q02RowInput = {
    ..Q02RowInput::formal("Obs_Emp", ImplementationScope, UnitTest),
    is_l0_required_observation: true,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(UnitTest, Passed, tree, dig)),
  }
  let obs_res = evaluate_q02_graph([obs_row], ["Obs_Emp"])
  assert_true(obs_res.ok)
  assert_false(obs_res.release_blocked)
  let orr = q02_find_row(obs_res, "Obs_Emp")
  assert_true(orr.observation_passed)
  assert_true(orr.satisfied)
  assert_not_eq(orr.closure, Failed)

  // Q02-03: strict sequential order 1..9 (earlier condition wins over later condition)
  let blocked_and_missing : Q02RowInput = {
    ..Q02RowInput::formal("R_T1", ModelScope, Lean),
    written_status: "blocked",
    has_any_binding: false,
    missing_required_binding: true,
    source_stale: true,
  }
  assert_eq(compute_closure(blocked_and_missing, true).0, Blocked)

  let assumed_and_stale : Q02RowInput = {
    ..Q02RowInput::formal("R_T2", ModelScope, Lean),
    written_status: "assumed",
    assumption_authorized: true,
    source_stale: true,
  }
  assert_eq(compute_closure(assumed_and_stale, true).0, Assumed)

  let stale_and_no_receipt : Q02RowInput = {
    ..Q02RowInput::formal("R_T5", ModelScope, Lean),
    source_stale: true,
    receipt: None,
    current_tree_sha: tree,
    current_source_digest: dig,
  }
  assert_eq(compute_closure(stale_and_no_receipt, true).0, StaleSource)

  // Q02-04 (Erratum E1): Tests 1-5 fall through, current moon_prove receipt carries `timeout` -> `failed`
  let mp_timeout : Q02RowInput = {
    ..Q02RowInput::formal("R_MpTimeout", ImplementationScope, MoonProve),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(MoonProve, Timeout, tree, dig)),
  }
  assert_eq(compute_closure(mp_timeout, false).0, Failed)

  // Q02-05 (Erratum E1): Tests 1-5 fall through, bound row lacking current Receipt -> `not-audited` (not `owed`)
  let missing_rec : Q02RowInput = {
    ..Q02RowInput::formal("R_NotAud", ImplementationScope, Lean),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: None,
  }
  assert_eq(compute_closure(missing_rec, false).0, NotAudited)
  // Negative control: partially bound row lacking required binding + no receipt -> `owed` at Test 4
  let partial_missing : Q02RowInput = {
    ..missing_rec,
    has_any_binding: true,
    missing_required_binding: true,
  }
  assert_eq(compute_closure(partial_missing, false).0, Owed)
}

///|
test "Q02-06..Q02-11: min formula, impl L3, USES floor, neutral L3, USES ANY selection, UTF-8 byte order, receipt validation" {
  let tree = "tree-06"
  let dig = "dig-06"

  // Q02-06 & Q02-08: strict Lean implementation-scope row with zero USES reaches L3 (no scope-based L2 cap!)
  let impl_lean : Q02RowInput = {
    ..Q02RowInput::formal("R_ImplLean", ImplementationScope, Lean),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
    target_level: L3,
    pack_floor: L3,
  }
  let impl_mp : Q02RowInput = {
    ..Q02RowInput::formal("R_ImplMp", ImplementationScope, MoonProve),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig)),
    target_level: L2,
    pack_floor: L2,
  }
  let g1 = evaluate_q02_graph([impl_lean, impl_mp], ["R_ImplLean", "R_ImplMp"])
  assert_true(g1.ok)
  let r_il = q02_find_row(g1, "R_ImplLean")
  assert_eq(r_il.closure, ImplementationProved)
  assert_eq(r_il.uses_floor, L3)
  assert_eq(r_il.backend_cap, L3)
  assert_eq(r_il.evidence_level, L3)
  assert_true(r_il.satisfied)
  let r_im = q02_find_row(g1, "R_ImplMp")
  assert_eq(r_im.closure, ImplementationProved)
  assert_eq(r_im.uses_floor, L3)
  assert_eq(r_im.backend_cap, L2)
  assert_eq(r_im.evidence_level, L2)

  // Q02-07 & Q02-09 & Q02-10 & Q02-11:
  // Plain USES at L2 + USES ANY group with refuted L3, proved L2 ("pkg.beta", "pkg.alpha"), proved L1, owed L0
  let dep_l2 : Q02RowInput = {
    ..Q02RowInput::formal("dep.l2", ImplementationScope, EasyCrypt),
    declared_proof_target: "EC.dep_l2",
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(EasyCrypt, Proved, tree, dig),
      consumer_row: "dep.l2",
      declaration_name: "EC.dep_l2",
    }),
  }
  let m_refuted_l3 : Q02RowInput = {
    ..Q02RowInput::formal("pkg.00_refuted", StatementScope, Lean),
    declared_proof_target: "M.ref00",
    binding_direction: Refute,
    required_polarity: Refute,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..q02_strict_lean_receipt(tree, dig, Disproved),
      consumer_row: "pkg.00_refuted",
      declaration_name: "M.ref00",
    }),
  }
  // Note: declare pkg.beta BEFORE pkg.alpha AND pkg.b (shorter!) to prove UTF-8 byte order beats both declaration order and shortlex!
  let m_beta : Q02RowInput = {
    ..Q02RowInput::formal("pkg.beta", ImplementationScope, MoonProve),
    declared_proof_target: "MP.beta",
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig),
      consumer_row: "pkg.beta",
      declaration_name: "MP.beta",
    }),
  }
  let m_short_b : Q02RowInput = {
    ..Q02RowInput::formal("pkg.b", ImplementationScope, MoonProve),
    declared_proof_target: "MP.b",
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig),
      consumer_row: "pkg.b",
      declaration_name: "MP.b",
    }),
  }
  let m_alpha : Q02RowInput = {
    ..Q02RowInput::formal("pkg.alpha", ImplementationScope, MoonProve),
    declared_proof_target: "MP.alpha",
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig),
      consumer_row: "pkg.alpha",
      declaration_name: "MP.alpha",
    }),
  }
  let m_unselected_l0 : Q02RowInput = {
    ..Q02RowInput::formal("pkg.open_l0", ModelScope, Lean),
    has_any_binding: false,
    current_tree_sha: tree,
    current_source_digest: dig,
  }
  let m_l1 : Q02RowInput = {
    ..Q02RowInput::formal("pkg.q_l1", ModelScope, Quint),
    declared_proof_target: "Q.inv_l1",
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(Quint, Passed, tree, dig),
      consumer_row: "pkg.q_l1",
      declaration_name: "Q.inv_l1",
      quint_mutants_killed: true,
    }),
  }
  let consumer_base_rec : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Proved),
    consumer_row: "R_Consumer",
    declaration_name: "M.r_consumer",
  }
  let consumer_base : Q02RowInput = {
    ..Q02RowInput::formal("R_Consumer", ImplementationScope, Lean),
    declared_proof_target: "M.r_consumer",
    plain_uses: ["dep.l2"],
    uses_any: [
      ["pkg.00_refuted", "pkg.beta", "pkg.b", "pkg.alpha", "pkg.open_l0"],
      ["pkg.q_l1", "pkg.open_l0"],
    ],
    given: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(consumer_base_rec),
    target_level: L1,
    pack_floor: L1,
  }
  let dep_rows = [
    dep_l2, m_refuted_l3, m_beta, m_short_b, m_alpha, m_unselected_l0, m_l1,
  ]
  // Q02-11 negative control: default unbound receipt (uses_any_bindings = []) MUST be rejected
  // through the consumer graph decision path BEFORE granting credit!
  let g_unbound = evaluate_q02_graph(
    [
      dep_l2, m_refuted_l3, m_beta, m_short_b, m_alpha, m_unselected_l0, m_l1, consumer_base,
    ],
    ["R_Consumer"],
  )
  assert_true(g_unbound.release_blocked)
  assert_false(g_unbound.release_known)
  let r_unb = q02_find_row(g_unbound, "R_Consumer")
  assert_eq(r_unb.closure, Failed)
  assert_eq(r_unb.evidence_level, L0)
  assert_false(r_unb.satisfied)
  assert_true(r_unb.audit_error.contains("USES ANY"))

  // Q02-11 issuance + real JSON encode/decode round-trip!
  let issued_rec = match
    issue_consumer_uses_any_receipt(
      [
        dep_l2, m_refuted_l3, m_beta, m_short_b, m_alpha, m_unselected_l0, m_l1,
        consumer_base,
      ],
      "R_Consumer",
      consumer_base_rec,
    ) {
    Ok(r) => r
    Err(e) => fail("issue_consumer_uses_any_receipt failed: " + e)
  }
  let encoded_json = encode_q02_evidence_receipt_json(issued_rec)
  let decoded_rec = match decode_q02_evidence_receipt_json(encoded_json) {
    Ok(r) => r
    Err(e) => fail("decode_q02_evidence_receipt_json failed: " + e)
  }
  assert_eq(decoded_rec.uses_any_bindings.length(), 2)
  assert_eq(decoded_rec.uses_any_bindings[0].selected_member, "pkg.alpha")
  assert_eq(decoded_rec.uses_any_bindings[0].selected_premises, ["P1"])
  assert_eq(decoded_rec.uses_any_bindings[1].selected_member, "pkg.q_l1")

  let consumer : Q02RowInput = { ..consumer_base, receipt: Some(decoded_rec) }
  let g2 = evaluate_q02_graph(
    [
      dep_l2, m_refuted_l3, m_beta, m_short_b, m_alpha, m_unselected_l0, m_l1, consumer,
    ],
    ["R_Consumer"],
  )
  assert_true(g2.ok)
  let rc = q02_find_row(g2, "R_Consumer")
  assert_eq(rc.closure, ImplementationProved)
  // Group 0 excludes refuted L3 and ties pkg.beta, pkg.b, pkg.alpha at L2 -> UTF-8 byte order picks "pkg.alpha"
  assert_eq(rc.selected_uses_any.length(), 2)
  assert_eq(rc.selected_uses_any[0].selected_member, "pkg.alpha")
  assert_eq(rc.selected_uses_any[0].selected_level, L2)
  assert_eq(rc.selected_uses_any[0].selected_premises, ["P1"])
  // Group 1 selects pkg.q_l1 (L1) and ignores unselected pkg.open_l0 (L0)
  assert_eq(rc.selected_uses_any[1].selected_member, "pkg.q_l1")
  assert_eq(rc.selected_uses_any[1].selected_level, L1)
  // USES floor = min(dep.l2=L2, grp0=L2, grp1=L1) = L1; NOT lowered to L0 by unselected pkg.open_l0!
  assert_eq(rc.uses_floor, L1)
  assert_eq(rc.evidence_level, L1)
  assert_true(compare_utf8_bytes("pkg.alpha", "pkg.b") < 0)
  assert_true(compare_utf8_bytes("pkg.alpha", "pkg.beta") < 0)

  // Q02-11 consumer-path negative controls after real JSON mutation + decode:
  // (1) Omitted selected member in JSON -> rejected in evaluate_q02_graph!
  let omitted_json = encoded_json.replace(
    old="\"selected_member\":\"pkg.alpha\"",
    new="\"selected_member\":\"\"",
  )
  let omitted_rec = match decode_q02_evidence_receipt_json(omitted_json) {
    Ok(r) => r
    Err(e) => fail("decode omitted_json failed: " + e)
  }
  let g_omitted = evaluate_q02_graph(
    [
      dep_rows[0], dep_rows[1], dep_rows[2], dep_rows[3], dep_rows[4], dep_rows[5],
      dep_rows[6],
      { ..consumer_base, receipt: Some(omitted_rec) },
    ],
    ["R_Consumer"],
  )
  assert_true(g_omitted.release_blocked)
  assert_false(g_omitted.release_known)
  assert_eq(q02_find_row(g_omitted, "R_Consumer").closure, Failed)
  assert_eq(q02_find_row(g_omitted, "R_Consumer").evidence_level, L0)
  assert_false(q02_find_row(g_omitted, "R_Consumer").satisfied)

  // (2) Changed selected member ("pkg.beta" instead of deterministic "pkg.alpha") -> rejected!
  let changed_json = encoded_json.replace(
    old="\"selected_member\":\"pkg.alpha\"",
    new="\"selected_member\":\"pkg.beta\"",
  )
  let changed_rec = match decode_q02_evidence_receipt_json(changed_json) {
    Ok(r) => r
    Err(e) => fail("decode changed_json failed: " + e)
  }
  let g_changed = evaluate_q02_graph(
    [
      dep_rows[0], dep_rows[1], dep_rows[2], dep_rows[3], dep_rows[4], dep_rows[5],
      dep_rows[6],
      { ..consumer_base, receipt: Some(changed_rec) },
    ],
    ["R_Consumer"],
  )
  assert_true(g_changed.release_blocked)
  assert_false(g_changed.release_known)
  assert_eq(q02_find_row(g_changed, "R_Consumer").closure, Failed)
  assert_eq(q02_find_row(g_changed, "R_Consumer").evidence_level, L0)
  assert_false(q02_find_row(g_changed, "R_Consumer").satisfied)

  // (3) Refuted member ("pkg.00_refuted") recorded on receipt -> rejected!
  let refuted_json = encoded_json.replace(
    old="\"selected_member\":\"pkg.alpha\"",
    new="\"selected_member\":\"pkg.00_refuted\"",
  )
  let refuted_rec = match decode_q02_evidence_receipt_json(refuted_json) {
    Ok(r) => r
    Err(e) => fail("decode refuted_json failed: " + e)
  }
  let g_refuted = evaluate_q02_graph(
    [
      dep_rows[0], dep_rows[1], dep_rows[2], dep_rows[3], dep_rows[4], dep_rows[5],
      dep_rows[6],
      { ..consumer_base, receipt: Some(refuted_rec) },
    ],
    ["R_Consumer"],
  )
  assert_true(g_refuted.release_blocked)
  assert_false(g_refuted.release_known)
  assert_eq(q02_find_row(g_refuted, "R_Consumer").closure, Failed)
  assert_eq(q02_find_row(g_refuted, "R_Consumer").evidence_level, L0)
  assert_false(q02_find_row(g_refuted, "R_Consumer").satisfied)

  // (4) Wrong premises ("P_wrong" instead of "P1") recorded on receipt -> rejected!
  let wrong_prem_json = encoded_json.replace(
    old="\"selected_premises\":[\"P1\"]",
    new="\"selected_premises\":[\"P_wrong\"]",
  )
  let wrong_prem_rec = match decode_q02_evidence_receipt_json(wrong_prem_json) {
    Ok(r) => r
    Err(e) => fail("decode wrong_prem_json failed: " + e)
  }
  let g_wrong_prem = evaluate_q02_graph(
    [
      dep_rows[0], dep_rows[1], dep_rows[2], dep_rows[3], dep_rows[4], dep_rows[5],
      dep_rows[6],
      { ..consumer_base, receipt: Some(wrong_prem_rec) },
    ],
    ["R_Consumer"],
  )
  assert_true(g_wrong_prem.release_blocked)
  assert_false(g_wrong_prem.release_known)
  assert_eq(q02_find_row(g_wrong_prem, "R_Consumer").closure, Failed)
  assert_eq(q02_find_row(g_wrong_prem, "R_Consumer").evidence_level, L0)
  assert_false(q02_find_row(g_wrong_prem, "R_Consumer").satisfied)
}

///|
test "Q02-12..Q02-16: dependency demotion scope, plain USES closed set, GIVEN non-demotion & level invariance, cycle rejection" {
  let tree = "tree-12"
  let dig = "dig-12"

  // Q02-13: plain USES accepts model-proved, implementation-proved, proved; rejects refuted
  let u_model : Q02RowInput = {
    ..Q02RowInput::formal("U_Model", ModelScope, Lean),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let u_impl : Q02RowInput = {
    ..Q02RowInput::formal("U_Impl", ImplementationScope, Lean),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let u_stmt : Q02RowInput = {
    ..Q02RowInput::formal("U_Stmt", StatementScope, Lean),
    binding_direction: Prove,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let u_refuted : Q02RowInput = {
    ..Q02RowInput::formal("U_Refuted", StatementScope, Lean),
    binding_direction: Refute,
    required_polarity: Refute,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Disproved)),
  }
  // Q02-12/Q02-14/Q02-15: Unrelated open sibling, unclosed GIVEN premise, listed named assumption, L2 foreign contract
  let sibling_open : Q02RowInput = {
    ..Q02RowInput::formal("R_OpenSibling", ModelScope, Lean),
    has_any_binding: false,
  }
  let given_open : Q02RowInput = {
    ..Q02RowInput::formal("G_OpenPremise", StatementScope, Lean),
    has_any_binding: false,
  }
  let given_assumed : Q02RowInput = {
    ..Q02RowInput::formal("G_NamedAssumption", StatementScope, Lean),
    written_status: "assumed",
    assumption_authorized: true,
    non_upgradable: true,
  }
  let given_foreign_l2 : Q02RowInput = {
    ..Q02RowInput::formal("G_ForeignContract", ImplementationScope, EasyCrypt),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(EasyCrypt, Proved, tree, dig)),
  }
  let cons_ok : Q02RowInput = {
    ..Q02RowInput::formal("R_ConsOk", ImplementationScope, Lean),
    plain_uses: ["U_Model", "U_Impl", "U_Stmt"],
    given: ["G_OpenPremise", "G_NamedAssumption", "G_ForeignContract"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
    target_level: L3,
    pack_floor: L3,
  }
  let cons_uses_refuted : Q02RowInput = {
    ..Q02RowInput::formal("R_ConsBadRefuted", ImplementationScope, Lean),
    plain_uses: ["U_Refuted"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let g = evaluate_q02_graph(
    [
      u_model, u_impl, u_stmt, u_refuted, sibling_open, given_open, given_assumed,
      given_foreign_l2, cons_ok, cons_uses_refuted,
    ],
    ["R_ConsOk"],
  )
  assert_true(g.ok)
  let r_ok = q02_find_row(g, "R_ConsOk")
  assert_eq(r_ok.closure, ImplementationProved) // Q02-12, Q02-13, Q02-14
  assert_eq(r_ok.evidence_level, L3) // Q02-15, Q02-28 (named assumption & L2 foreign contract in GIVEN do NOT reduce L3!)
  let r_bad = q02_find_row(g, "R_ConsBadRefuted")
  assert_eq(r_bad.closure, Owed) // Q02-13 negative control: refuted plain USES demotes to owed!
  assert_eq(r_bad.evidence_level, L0)

  // Q02-14 & Q02-15 in `check_document` as well: GIVEN assumption does NOT demote closure or reduce L3!
  let mars_given =
    #|mars 1.0
    #|module GivenNonDemote version 1.0.0
    #|trust T1:
    #|  admits A1
    #|end
    #|assumption A1 "hardness":
    #|  x-evidence.lane "NonUpgradableEvidence"
    #|  cites "Spec" version "1.0" theorem "A1" proposition `True`
    #|  instantiation InstA1
    #|end
    #|requirement InstA1:
    #|  trust T1
    #|  GIVEN A1
    #|  status open
    #|  scope model
    #|  priority MUST
    #|  intent "inst"
    #|end
    #|requirement LeanConsumer:
    #|  trust T1
    #|  GIVEN A1
    #|  status stubbed
    #|  scope model
    #|  priority MUST
    #|  subject x : `Nat`
    #|  THE `p` SHALL PROVE `p x = x`
    #|  proof lean `P.ok`
    #|  witness `P.w`
    #|end
    #|
  let doc_res = check_document(
    @syntax.parse_mars("given_nondemote.mars", mars_given),
    { ..CheckContext::empty(), audited_rows: ["LeanConsumer"] },
  )
  assert_true(doc_res.ok)
  let mut lc_cl = ""
  let mut lc_lvl = ""
  for r in doc_res.rows {
    if r.id == "LeanConsumer" {
      lc_cl = r.closure
      lc_lvl = r.evidence_level
    }
  }
  assert_eq(lc_cl, "model-proved")
  assert_eq(lc_lvl, "L3")

  // Q02-16: Mixed cycle across USES -> USES ANY -> GIVEN MUST be rejected!
  let cyc_a : Q02RowInput = {
    ..Q02RowInput::formal("CycA", ModelScope, Lean),
    plain_uses: ["CycB"],
  }
  let cyc_b : Q02RowInput = {
    ..Q02RowInput::formal("CycB", ModelScope, Lean),
    uses_any: [["CycC"]],
  }
  let cyc_c : Q02RowInput = {
    ..Q02RowInput::formal("CycC", ModelScope, Lean),
    given: ["CycA"],
  }
  assert_true(detect_q02_dependency_cycle([cyc_a, cyc_b, cyc_c]) is Some(_))
  let cyc_res = evaluate_q02_graph([cyc_a, cyc_b, cyc_c], ["CycA"])
  assert_false(cyc_res.ok)
  assert_true(cyc_res.release_blocked)

  // Q02-16 in `check_document` (MARS-E022) across USES + USES ANY + GIVEN
  let cyc_mars =
    #|mars 1.1
    #|module CycleMix version 1.0.0
    #|requirement CA:
    #|  USES CB
    #|  status open
    #|  scope model
    #|  intent "a"
    #|end
    #|requirement CB:
    #|  USES ANY CC
    #|  status open
    #|  scope model
    #|  intent "b"
    #|end
    #|requirement CC:
    #|  GIVEN CA
    #|  status open
    #|  scope model
    #|  intent "c"
    #|end
    #|
  let cyc_doc_res = check_document(
    @syntax.parse_mars("cyc_mix.mars", cyc_mars),
    CheckContext::empty(),
  )
  assert_false(cyc_doc_res.ok)
  assert_true(has_code(cyc_doc_res.diagnostics, "MARS-E022"))
}

///|
test "Q02-17..Q02-28: eligibility table, obligation satisfaction, empirical L0 obs, non-upgradability, exclusions" {
  let tree = "tree-17"
  let dig = "dig-17"

  // Q02-17: All 7 unclosed statuses have eligibility L0
  for st in [Assumed, Open, Owed, NotAudited, Failed, StaleSource, Blocked] {
    assert_eq(st.eligibility(), L0)
  }
  // Q02-18: All 4 closed statuses have eligibility L3
  for st in [ModelProved, ImplementationProved, Proved, Refuted] {
    assert_eq(st.eligibility(), L3)
  }

  // Q02-19, Q02-20, Q02-21, Q02-22: Polarity, current accepted receipt, target/pack floor, L0 eligibility never satisfied
  let stmt_proved : Q02RowInput = {
    ..Q02RowInput::formal("S_Proved", StatementScope, Lean),
    binding_direction: Prove,
    required_polarity: Prove,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
    target_level: L2,
    pack_floor: L1,
  }
  let stmt_refuted_ok : Q02RowInput = {
    ..Q02RowInput::formal("S_RefutedOk", StatementScope, Lean),
    binding_direction: Refute,
    required_polarity: Refute,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Disproved)),
    target_level: L3,
    pack_floor: L2,
  }
  let below_pack_floor : Q02RowInput = {
    ..Q02RowInput::formal("R_BelowFloor", ModelScope, Quint),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(Quint, Passed, tree, dig),
      quint_mutants_killed: true,
    }),
    target_level: L1,
    pack_floor: L2, // L1 < pack_floor L2 -> unsatisfied!
  }
  let stale_tree_rec : Q02RowInput = {
    ..Q02RowInput::formal("R_OldTree", ImplementationScope, MoonProve),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(
      Q02EvidenceReceipt::default(MoonProve, Proved, "tree-OLD", dig),
    ),
    target_level: L0,
    pack_floor: L0,
  }
  let unknown_word_rec : Q02RowInput = {
    ..Q02RowInput::formal("R_UnknownWord", ImplementationScope, MoonProve),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(MoonProve, Unknown, tree, dig)),
    target_level: L0,
    pack_floor: L0,
  }
  // Q02-23: Formal row with empirical backend (cap L0) + passed Receipt NEVER closes
  let emp_formal : Q02RowInput = {
    ..Q02RowInput::formal("R_EmpFormal", ImplementationScope, UnitTest),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(UnitTest, Passed, tree, dig)),
    target_level: L0,
    pack_floor: L0,
  }
  // Q02-26: Owed row with auxiliary L2 receipt stays L0
  let owed_with_l2 : Q02RowInput = {
    ..Q02RowInput::formal("R_OwedL2", ImplementationScope, MoonProve),
    missing_required_binding: true,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig)),
  }
  // Q02-28: Written status assumed / blocked / non_upgradable exclusions precede positive level
  let excl_assumed : Q02RowInput = {
    ..Q02RowInput::formal("R_ExclAssumed", ModelScope, Lean),
    written_status: "assumed",
    assumption_authorized: true,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let excl_non_upg : Q02RowInput = {
    ..Q02RowInput::formal("R_ExclNonUpg", ModelScope, Lean),
    non_upgradable: true,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }

  let g = evaluate_q02_graph(
    [
      stmt_proved, stmt_refuted_ok, below_pack_floor, stale_tree_rec, unknown_word_rec,
      emp_formal, owed_with_l2, excl_assumed, excl_non_upg,
    ],
    ["S_Proved", "S_RefutedOk"],
  )
  assert_true(g.ok)
  assert_false(g.release_blocked)
  assert_true(q02_find_row(g, "S_Proved").satisfied)
  assert_true(q02_find_row(g, "S_RefutedOk").satisfied)
  assert_false(q02_find_row(g, "R_BelowFloor").satisfied) // Q02-21
  assert_eq(q02_find_row(g, "R_OldTree").closure, NotAudited) // Q02-27
  assert_false(q02_find_row(g, "R_OldTree").satisfied) // Q02-20, Q02-22
  assert_eq(q02_find_row(g, "R_UnknownWord").closure, Failed)
  assert_false(q02_find_row(g, "R_UnknownWord").satisfied) // Q02-20, Q02-22
  assert_eq(q02_find_row(g, "R_EmpFormal").closure, Failed) // Q02-23
  assert_eq(q02_find_row(g, "R_EmpFormal").evidence_level, L0)
  assert_eq(q02_find_row(g, "R_OwedL2").closure, Owed)
  assert_eq(q02_find_row(g, "R_OwedL2").evidence_level, L0) // Q02-26
  assert_eq(q02_find_row(g, "R_ExclAssumed").evidence_level, L0) // Q02-28
  assert_eq(q02_find_row(g, "R_ExclNonUpg").evidence_level, L0) // Q02-28

  // Q02-24 & Q02-25: Required L0 observation blocks release when missing, stale, or non-passed
  let obs_missing : Q02RowInput = {
    ..Q02RowInput::formal("Obs_Missing", ImplementationScope, UnitTest),
    is_l0_required_observation: true,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: None,
  }
  let obs_stale : Q02RowInput = {
    ..obs_missing,
    id: "Obs_Stale",
    receipt: Some(Q02EvidenceReceipt::default(UnitTest, Passed, "old-tree", dig)),
  }
  let obs_unknown : Q02RowInput = {
    ..obs_missing,
    id: "Obs_Unknown",
    receipt: Some(Q02EvidenceReceipt::default(UnitTest, Unknown, tree, dig)),
  }
  let g_obs_block = evaluate_q02_graph(
    [stmt_proved, obs_missing, obs_stale, obs_unknown],
    ["S_Proved"],
  )
  assert_true(g_obs_block.release_blocked)
  assert_false(q02_find_row(g_obs_block, "Obs_Missing").observation_passed)
  assert_false(q02_find_row(g_obs_block, "Obs_Stale").observation_passed)
  assert_false(q02_find_row(g_obs_block, "Obs_Unknown").observation_passed)
}

///|
test "Q02-29..Q02-41: strict Lean/Veil L3, bv_decide L2 & audit, EasyCrypt/moon_prove, 5 SMT/BMC predicates, Quint/Jasmin, Empirical" {
  let tree = "tree-29"
  let dig = "dig-29"

  // Q02-29 & Q02-30: Strict Lean / Veil accepts standard axioms only, rejects every native/compiler/sorry/custom axiom
  assert_eq(
    audit_strict_lean_axioms(Some(["propext", "Classical.choice", "Quot.sound"])),
    AxiomAuditPassed,
  )
  for bad_ax in [
    "D._native.bv_decide.ax_1_5",
    "D._native.native_decide.ax_0",
    "Lean.ofReduceBool",
    "Lean.trustCompiler",
    "sorryAx",
    "MyCustomAxiom",
  ] {
    assert_true(audit_strict_lean_axioms(Some(["propext", bad_ax])) is AxiomAuditFailed(_))
  }
  let veil_ok : Q02RowInput = {
    ..Q02RowInput::formal("R_Veil", ModelScope, Veil),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(Veil, Proved, tree, dig),
      axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
    }),
  }
  let g_veil = evaluate_q02_graph([veil_ok], ["R_Veil"])
  assert_eq(q02_find_row(g_veil, "R_Veil").evidence_level, L3)

  // Q02-31..Q02-35: lean_bv_decide L2 cap, mandatory audit at every level, scoped allow-list, forbidden axioms, non-empty audit
  assert_eq(
    audit_lean_bv_decide_axioms(
      Some(["propext", "Classical.choice", "Quot.sound", "D._native.bv_decide.ax_1_5"]),
      None,
      "D",
    ),
    AxiomAuditPassed,
  )
  // Different declaration scope rejected (Q02-33)
  assert_true(
    audit_lean_bv_decide_axioms(
      Some(["propext", "OtherD._native.bv_decide.ax_1_5"]),
      None,
      "D",
    ) is AxiomAuditFailed(_),
  )
  // Custom axiom rejected (Q02-33)
  assert_true(
    audit_lean_bv_decide_axioms(Some(["propext", "CustomAx"]), None, "D")
    is AxiomAuditFailed(_),
  )
  // Four forbidden axioms rejected (Q02-34)
  for forb in [
    "sorryAx",
    "D._native.native_decide.ax_0",
    "Lean.ofReduceBool",
    "Lean.trustCompiler",
  ] {
    assert_true(
      audit_lean_bv_decide_axioms(Some(["propext", forb]), None, "D")
      is AxiomAuditFailed(_),
    )
  }
  // Empty string, empty array, missing field rejected (Q02-35)
  assert_true(
    audit_lean_bv_decide_axioms(None, None, "D") is AxiomAuditFailed(_),
  )
  assert_true(
    audit_lean_bv_decide_axioms(Some([]), None, "D") is AxiomAuditFailed(_),
  )
  assert_true(
    audit_lean_bv_decide_axioms(None, Some(""), "D") is AxiomAuditFailed(_),
  )
  assert_true(
    audit_lean_bv_decide_axioms_str("kernel-only: []", "D") is AxiomAuditFailed(_),
  )
  // Q02-31: L3 claim from lean_bv_decide rejected even with standard axioms only
  let bv_l3_claim = q02_bv_receipt(
    tree,
    dig,
    "D",
    Some(["propext", "Classical.choice", "Quot.sound"]),
    Some(L3),
  )
  assert_false(check_backend_accepts_receipt(LeanBvDecide, Prove, bv_l3_claim).0)
  // Q02-32: Mandatory audit runs at L1 AND L2 (sorryAx rejected at L1 and L2)
  let bv_l1_sorry = q02_bv_receipt(tree, dig, "D", Some(["sorryAx"]), Some(L1))
  let bv_l2_sorry = q02_bv_receipt(tree, dig, "D", Some(["sorryAx"]), Some(L2))
  assert_false(check_backend_accepts_receipt(LeanBvDecide, Prove, bv_l1_sorry).0)
  assert_false(check_backend_accepts_receipt(LeanBvDecide, Prove, bv_l2_sorry).0)

  // Q02-36: EasyCrypt and moon prove cap at L2
  assert_eq(
    compute_backend_cap(
      EasyCrypt,
      Unspecified,
      Some(Q02EvidenceReceipt::default(EasyCrypt, Proved, tree, dig)),
    ),
    L2,
  )
  assert_eq(
    compute_backend_cap(
      MoonProve,
      Unspecified,
      Some(Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig)),
    ),
    L2,
  )

  // Q02-37, Q02-38, Q02-39: All 5 SMT/BMC total exhaustive predicates (exhaustive=true, bounded=false, missing=false)
  let cbmc_exh : SmtExhaustiveFields = {
    ..SmtExhaustiveFields::empty(),
    cbmc_unwinding_assertions_enabled: Some(true),
    cbmc_unwinding_assertions_passed: Some(true),
  }
  let cbmc_bnd : SmtExhaustiveFields = {
    ..cbmc_exh,
    cbmc_unwinding_assertions_passed: Some(false),
  }
  let cbmc_miss : SmtExhaustiveFields = {
    ..SmtExhaustiveFields::empty(),
    cbmc_unwinding_assertions_enabled: Some(true),
  }
  assert_true(eval_smt_exhaustive_predicate(Cbmc, cbmc_exh))
  assert_false(eval_smt_exhaustive_predicate(Cbmc, cbmc_bnd))
  assert_false(eval_smt_exhaustive_predicate(Cbmc, cbmc_miss))
  assert_eq(
    compute_backend_cap(
      Cbmc,
      Exhaustive,
      Some({
        ..Q02EvidenceReceipt::default(Cbmc, Proved, tree, dig),
        recorded_mode: Exhaustive,
        smt_fields: cbmc_exh,
      }),
    ),
    L2,
  )
  assert_eq(
    compute_backend_cap(
      Cbmc,
      Exhaustive,
      Some({
        ..Q02EvidenceReceipt::default(Cbmc, Proved, tree, dig),
        recorded_mode: Exhaustive,
        smt_fields: cbmc_bnd,
      }),
    ),
    L1,
  )
  assert_eq(
    compute_backend_cap(
      Cbmc,
      Exhaustive,
      Some({
        ..Q02EvidenceReceipt::default(Cbmc, Proved, tree, dig),
        recorded_mode: Bounded,
        smt_fields: cbmc_exh,
      }),
    ),
    L1,
  )

  let binsec_exh : SmtExhaustiveFields = {
    ..SmtExhaustiveFields::empty(),
    binsec_depth_cut_paths: Some(0),
    binsec_time_cut_paths: Some(0),
    binsec_path_budget_cut_paths: Some(0),
  }
  assert_true(eval_smt_exhaustive_predicate(BinsecRel, binsec_exh))
  assert_false(
    eval_smt_exhaustive_predicate(BinsecRel, {
      ..binsec_exh,
      binsec_path_budget_cut_paths: Some(1),
    }),
  )
  assert_false(
    eval_smt_exhaustive_predicate(BinsecRel, {
      ..binsec_exh,
      binsec_time_cut_paths: None,
    }),
  )

  let llvm_exh : SmtExhaustiveFields = {
    ..SmtExhaustiveFields::empty(),
    llvm_all_queries_unsat: Some(true),
    llvm_loop_bound_used: Some(false),
  }
  assert_true(eval_smt_exhaustive_predicate(LlvmCtSmt, llvm_exh))
  assert_false(
    eval_smt_exhaustive_predicate(LlvmCtSmt, {
      ..llvm_exh,
      llvm_loop_bound_used: Some(true),
    }),
  )
  assert_false(eval_smt_exhaustive_predicate(LlvmCtSmt, SmtExhaustiveFields::empty()))

  let cl_exh : SmtExhaustiveFields = {
    ..SmtExhaustiveFields::empty(),
    cryptoline_algebraic_goals_proved: Some(true),
    cryptoline_range_goals_proved: Some(true),
    cryptoline_bounded_option_used: Some(false),
  }
  assert_true(eval_smt_exhaustive_predicate(Cryptoline, cl_exh))
  assert_false(
    eval_smt_exhaustive_predicate(Cryptoline, {
      ..cl_exh,
      cryptoline_bounded_option_used: Some(true),
    }),
  )
  assert_false(
    eval_smt_exhaustive_predicate(Cryptoline, {
      ..cl_exh,
      cryptoline_range_goals_proved: None,
    }),
  )

  let saw_exh : SmtExhaustiveFields = {
    ..SmtExhaustiveFields::empty(),
    saw_all_goals_proved: Some(true),
    saw_bounded_unrolling_used: Some(false),
  }
  assert_true(eval_smt_exhaustive_predicate(Saw, saw_exh))
  assert_false(
    eval_smt_exhaustive_predicate(Saw, {
      ..saw_exh,
      saw_bounded_unrolling_used: Some(true),
    }),
  )
  assert_false(eval_smt_exhaustive_predicate(Saw, SmtExhaustiveFields::empty()))

  // Map-based total exhaustive predicate adapter also fails closed on missing fields
  let cbmc_map : Map[String, String] = Map([
    ("unwinding_assertions_enabled", "true"),
    ("unwinding_assertions_passed", "true"),
  ])
  assert_true(eval_smt_exhaustive_predicate_map(Cbmc, cbmc_map))
  assert_false(
    eval_smt_exhaustive_predicate_map(
      Cbmc,
      Map([("unwinding_assertions_enabled", "true")]),
    ),
  )

  // Q02-40: Quint, jasmin-ct, jasmin-checksafety cap at L1
  for b in [Quint, JasminCt, JasminChecksafety] {
    assert_eq(
      compute_backend_cap(
        b,
        Unspecified,
        Some(Q02EvidenceReceipt::default(b, Passed, tree, dig)),
      ),
      L1,
    )
  }

  // Q02-41: All empirical checks cap at L0
  for eb in [UnitTest, DifferentialTest, Fuzz, Dudect, Asan, Benchmark] {
    assert_eq(
      compute_backend_cap(
        eb,
        Unspecified,
        Some(Q02EvidenceReceipt::default(eb, Passed, tree, dig)),
      ),
      L0,
    )
  }
}

///|
test "Q02-42..Q02-43: generate skill lattice and CAG rank tables from single core table and detect CI drift" {
  let entries = core_lattice_table()
  assert_true(entries.length() >= 8)
  let skill_md = generate_skill_lattice_table_markdown()
  let cag_md = generate_cag_rank_table_markdown()
  let json_tbl = generate_lattice_tables_json()
  assert_true(skill_md.contains("lean_bv_decide"))
  assert_true(skill_md.contains("`L3`"))
  assert_true(skill_md.contains("`L0`"))
  assert_true(cag_md.contains("`empirical` | 0 | `L0`"))
  assert_true(cag_md.contains("`lean` | 3 | `L3`"))
  assert_true(json_tbl.contains("\"schema\":\"silverfire-lattice-table/1\""))

  // Q02-43 acceptance: matching committed tables pass byte-for-byte
  let clean_drift = check_lattice_table_drift(skill_md, cag_md)
  assert_true(clean_drift.ok)
  assert_false(clean_drift.skill_table_drifted)
  assert_false(clean_drift.cag_table_drifted)
  assert_eq(clean_drift.messages.length(), 0)

  // Q02-43 negative controls: edited skill table or CAG table MUST fail drift gate
  let drifted_skill = check_lattice_table_drift(
    skill_md.replace(old="`L2`", new="`L3`"),
    cag_md,
  )
  assert_false(drifted_skill.ok)
  assert_true(drifted_skill.skill_table_drifted)
  assert_false(drifted_skill.cag_table_drifted)

  let drifted_cag = check_lattice_table_drift(
    skill_md,
    cag_md + "\n| `fake` | 3 | `L3` | drift |\n",
  )
  assert_false(drifted_cag.ok)
  assert_false(drifted_cag.skill_table_drifted)
  assert_true(drifted_cag.cag_table_drifted)
}

///|
test "Q02-44..Q02-54: named regression fixtures 1 through 11" {
  let tree = "tree-fix"
  let dig = "dig-fix"

  // Q02-44: Owed row with valid L2 Receipt from an older tree -> L0
  let f44 : Q02RowInput = {
    ..Q02RowInput::formal("F44_OwedOldTree", ImplementationScope, MoonProve),
    missing_required_binding: true,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(
      Q02EvidenceReceipt::default(MoonProve, Proved, "tree-OLDER", dig),
    ),
  }
  let r44 = q02_find_row(evaluate_q02_graph([f44], ["F44_OwedOldTree"]), "F44_OwedOldTree")
  assert_eq(r44.closure, Owed)
  assert_eq(r44.evidence_level, L0)

  // Q02-45: Failed formal row at target L0 -> unsatisfied
  let f45 : Q02RowInput = {
    ..Q02RowInput::formal("F45_FailedL0", ImplementationScope, MoonProve),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(MoonProve, Failed, tree, dig)),
    target_level: L0,
    pack_floor: L0,
  }
  let r45 = q02_find_row(evaluate_q02_graph([f45], ["F45_FailedL0"]), "F45_FailedL0")
  assert_eq(r45.closure, Failed)
  assert_false(r45.satisfied)

  // Q02-46: Open formal row (zero bindings) at target L0 -> unsatisfied
  let f46 : Q02RowInput = {
    ..Q02RowInput::formal("F46_OpenL0", ModelScope, Lean),
    has_any_binding: false,
    target_level: L0,
    pack_floor: L0,
  }
  let r46 = q02_find_row(evaluate_q02_graph([f46], ["F46_OpenL0"]), "F46_OpenL0")
  assert_eq(r46.closure, Open)
  assert_false(r46.satisfied)

  // Q02-47: Refuted statement at L3 under prove polarity -> unsatisfied
  let f47 : Q02RowInput = {
    ..Q02RowInput::formal("F47_RefutedProve", StatementScope, Lean),
    binding_direction: Refute,
    required_polarity: Prove,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Disproved)),
    target_level: L3,
    pack_floor: L0,
  }
  let r47 = q02_find_row(
    evaluate_q02_graph([f47], ["F47_RefutedProve"]),
    "F47_RefutedProve",
  )
  assert_eq(r47.closure, Refuted)
  assert_eq(r47.evidence_level, L3)
  assert_false(r47.satisfied)

  // Q02-48: Passing Quint model-scope formal row with killed mutants -> model-proved at L1
  let f48 : Q02RowInput = {
    ..Q02RowInput::formal("F48_QuintL1", ModelScope, Quint),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(Quint, Passed, tree, dig),
      quint_mutants_killed: true,
    }),
    target_level: L1,
    pack_floor: L1,
  }
  let r48 = q02_find_row(evaluate_q02_graph([f48], ["F48_QuintL1"]), "F48_QuintL1")
  assert_eq(r48.closure, ModelProved)
  assert_eq(r48.evidence_level, L1)
  assert_true(r48.satisfied)
  // Negative control: surviving mutants (quint_mutants_killed = false) -> failed at L0
  let f48_neg : Q02RowInput = {
    ..f48,
    receipt: Some({
      ..Q02EvidenceReceipt::default(Quint, Passed, tree, dig),
      quint_mutants_killed: false,
    }),
  }
  let r48_neg = q02_find_row(
    evaluate_q02_graph([f48_neg], ["F48_QuintL1"]),
    "F48_QuintL1",
  )
  assert_eq(r48_neg.closure, Failed)
  assert_eq(r48_neg.evidence_level, L0)

  // Q02-49: Partially bound row missing required binding -> owed at Test 4 (L0); unbound -> open (Test 3); blocked partial -> blocked (Test 1)
  let f49_partial : Q02RowInput = {
    ..Q02RowInput::formal("F49_Partial", ModelScope, Lean),
    has_any_binding: true,
    missing_required_binding: true,
  }
  let f49_unbound : Q02RowInput = {
    ..Q02RowInput::formal("F49_Unbound", ModelScope, Lean),
    has_any_binding: false,
    missing_required_binding: true,
  }
  let f49_blocked : Q02RowInput = {
    ..Q02RowInput::formal("F49_Blocked", ModelScope, Lean),
    written_status: "blocked",
    has_any_binding: true,
    missing_required_binding: true,
  }
  let g49 = evaluate_q02_graph(
    [f49_partial, f49_unbound, f49_blocked],
    ["F49_Partial"],
  )
  assert_eq(q02_find_row(g49, "F49_Partial").closure, Owed)
  assert_eq(q02_find_row(g49, "F49_Partial").evidence_level, L0)
  assert_eq(q02_find_row(g49, "F49_Unbound").closure, Open)
  assert_eq(q02_find_row(g49, "F49_Blocked").closure, Blocked)

  // Q02-50: Exhaustive SMT Receipt under bounded plan -> L1
  let f50 : Q02RowInput = {
    ..Q02RowInput::formal("F50_BoundedPlan", ImplementationScope, Cbmc),
    plan_mode: Bounded,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(Cbmc, Proved, tree, dig),
      recorded_mode: Exhaustive,
      smt_fields: {
        ..SmtExhaustiveFields::empty(),
        cbmc_unwinding_assertions_enabled: Some(true),
        cbmc_unwinding_assertions_passed: Some(true),
      },
    }),
    target_level: L1,
    pack_floor: L1,
  }
  let r50 = q02_find_row(
    evaluate_q02_graph([f50], ["F50_BoundedPlan"]),
    "F50_BoundedPlan",
  )
  assert_eq(r50.closure, ImplementationProved)
  assert_eq(r50.evidence_level, L1)

  // Q02-51: Discharged USES ANY group with unselected owed member -> release_known stays true
  let m51_good : Q02RowInput = {
    ..Q02RowInput::formal("F51_Good", ImplementationScope, MoonProve),
    declared_proof_target: "MP.f51_good",
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig),
      consumer_row: "F51_Good",
      declaration_name: "MP.f51_good",
    }),
    target_level: L2,
    pack_floor: L2,
  }
  let m51_owed : Q02RowInput = {
    ..Q02RowInput::formal("F51_UnselectedOwed", ImplementationScope, Lean),
    declared_proof_target: "M.f51_owed",
    missing_required_binding: true,
    current_tree_sha: tree,
    current_source_digest: dig,
  }
  let c51_base_rec : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Proved),
    consumer_row: "F51_Consumer",
    declaration_name: "M.f51_consumer",
  }
  let c51_base : Q02RowInput = {
    ..Q02RowInput::formal("F51_Consumer", ImplementationScope, Lean),
    declared_proof_target: "M.f51_consumer",
    uses_any: [["F51_Good", "F51_UnselectedOwed"]],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(c51_base_rec),
    target_level: L2,
    pack_floor: L2,
  }
  let c51_issued = match
    issue_consumer_uses_any_receipt(
      [m51_good, m51_owed, c51_base],
      "F51_Consumer",
      c51_base_rec,
    ) {
    Ok(r) =>
      match decode_q02_evidence_receipt_json(encode_q02_evidence_receipt_json(r)) {
        Ok(dr) => dr
        Err(e) => fail("c51 decode failed: " + e)
      }
    Err(e) => fail("c51 issue failed: " + e)
  }
  let c51 : Q02RowInput = { ..c51_base, receipt: Some(c51_issued) }
  let g51 = evaluate_q02_graph([m51_good, m51_owed, c51], ["F51_Consumer"])
  assert_true(g51.ok)
  assert_true(g51.release_known)
  assert_false(g51.release_blocked)

  // Q02-52: USES ANY member at L3 with external premise P_ext outside consumer GIVEN -> rejected
  let m52_ext : Q02RowInput = {
    ..Q02RowInput::formal("F52_MemWithExt", ModelScope, Lean),
    external_premises: ["P_ext"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let c52 : Q02RowInput = {
    ..Q02RowInput::formal("F52_Consumer", ModelScope, Lean),
    uses_any: [["F52_MemWithExt"]],
    given: [], // P_ext missing!
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let g52 = evaluate_q02_graph([m52_ext, c52], ["F52_Consumer"])
  let r52 = q02_find_row(g52, "F52_Consumer")
  assert_eq(r52.selected_uses_any.length(), 0)
  assert_eq(r52.closure, Owed)
  assert_eq(r52.evidence_level, L0)

  // Q02-53: ct_select bv_decide proof in lean_bv_decide lane passes at L2; forbidden extra native axiom fails
  let f53_ok : Q02RowInput = {
    ..Q02RowInput::formal("F53_CtSelectBv", ImplementationScope, LeanBvDecide),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(
      q02_bv_receipt(
        tree,
        dig,
        "ct_select_sound",
        Some([
          "propext",
          "Classical.choice",
          "Quot.sound",
          "ct_select_sound._native.bv_decide.ax_1_1",
        ]),
        Some(L2),
      ),
    ),
    target_level: L2,
    pack_floor: L2,
  }
  let r53_ok = q02_find_row(
    evaluate_q02_graph([f53_ok], ["F53_CtSelectBv"]),
    "F53_CtSelectBv",
  )
  assert_eq(r53_ok.closure, ImplementationProved)
  assert_eq(r53_ok.evidence_level, L2)
  assert_true(r53_ok.satisfied)

  let f53_bad : Q02RowInput = {
    ..f53_ok,
    receipt: Some(
      q02_bv_receipt(
        tree,
        dig,
        "ct_select_sound",
        Some([
          "propext",
          "ct_select_sound._native.bv_decide.ax_1_1",
          "ct_select_sound._native.native_decide.ax_0",
        ]),
        Some(L2),
      ),
    ),
  }
  let r53_bad = q02_find_row(
    evaluate_q02_graph([f53_bad], ["F53_CtSelectBv"]),
    "F53_CtSelectBv",
  )
  assert_eq(r53_bad.closure, Failed)
  assert_eq(r53_bad.evidence_level, L0)

  // Q02-54: Same ct_select bv_decide proof submitted to strict Lean lane at L3 -> rejected
  let f54 : Q02RowInput = {
    ..Q02RowInput::formal("F54_CtSelectStrictL3", ImplementationScope, Lean),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(Lean, Proved, tree, dig),
      claimed_level: Some(L3),
      declaration_name: "ct_select_sound",
      axioms_audit: Some([
        "propext",
        "Classical.choice",
        "Quot.sound",
        "ct_select_sound._native.bv_decide.ax_1_1",
      ]),
    }),
    target_level: L3,
    pack_floor: L3,
  }
  let r54 = q02_find_row(
    evaluate_q02_graph([f54], ["F54_CtSelectStrictL3"]),
    "F54_CtSelectStrictL3",
  )
  assert_eq(r54.closure, Failed)
  assert_eq(r54.evidence_level, L0)
  assert_false(r54.satisfied)
  assert_true(r54.audit_error.contains("native axiom"))
}

///|
test "Q02-55..Q02-58: moon prove counterexample witness replay, in_bounds timeout reason code, Erratum E1 fixtures" {
  let tree = "tree-55"
  let dig = "dig-55"

  // Q02-55: moon prove counterexample ONLY with replay-confirmed concrete witness
  let ce_ok = classify_moon_prove_goal_output(
    "add_no_overflow'vc.0",
    "counterexample",
    "goal add_no_overflow'vc.0 : x + 1 <= 10",
    Some("x = 10"),
    true,
  )
  assert_eq(ce_ok.verdict, Counterexample)
  assert_eq(ce_ok.witness_input, Some("x = 10"))
  assert_true(ce_ok.witness_replay_confirmed)
  assert_true(validate_moon_prove_runner_outcome(ce_ok, "x + 1 <= 10") is Ok(_))

  // Negative control: unconfirmed counterexample (no witness or replay false) downgraded by classifier AND rejected by Gate
  let ce_unconfirmed = classify_moon_prove_goal_output(
    "add_no_overflow'vc.0",
    "counterexample",
    "goal add_no_overflow'vc.0",
    None,
    false,
  )
  assert_eq(ce_unconfirmed.verdict, Failed)
  let forged_ce : MoonProveGoalOutcome = {
    goal_id: "add_no_overflow'vc.0",
    verdict: Counterexample,
    reason_code: "",
    witness_input: None,
    witness_replay_confirmed: false,
  }
  assert_true(
    validate_moon_prove_runner_outcome(forged_ce, "goal add_no_overflow'vc.0")
    is Err(_),
  )

  // Q02-56: witnessless `in_bounds` timeout -> `timeout` + `reason_code = "machine-int-in-bounds"`, row stays `failed`
  let task_pretty_ib = "goal f'vc.1 : in_bounds (a * b)"
  let ib_out = classify_moon_prove_goal_output(
    "f'vc.1",
    "timeout",
    task_pretty_ib,
    None,
    false,
  )
  assert_eq(ib_out.verdict, Timeout)
  assert_eq(ib_out.reason_code, "machine-int-in-bounds")
  assert_true(validate_moon_prove_runner_outcome(ib_out, task_pretty_ib) is Ok(_))
  // Formal row receiving that timeout receipt classifies as `failed` (not disproved / closed)
  let f56_row : Q02RowInput = {
    ..Q02RowInput::formal("F56_InBoundsTimeout", ImplementationScope, MoonProve),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(MoonProve, ib_out.verdict, tree, dig),
      reason_code: ib_out.reason_code,
    }),
  }
  let r56 = q02_find_row(
    evaluate_q02_graph([f56_row], ["F56_InBoundsTimeout"]),
    "F56_InBoundsTimeout",
  )
  assert_eq(r56.closure, Failed)
  assert_eq(r56.evidence_level, L0)
  // Negative control: fabricated counterexample or disproved on witnessless in_bounds MUST be rejected
  for forged_v in [Counterexample, Disproved] {
    let forged_ib : MoonProveGoalOutcome = {
      goal_id: "f'vc.1",
      verdict: forged_v,
      reason_code: "",
      witness_input: None,
      witness_replay_confirmed: false,
    }
    assert_true(
      validate_moon_prove_runner_outcome(forged_ib, task_pretty_ib) is Err(_),
    )
  }

  // Q02-57 (Erratum E1): Partially bound row (Tests 1-3 fall through) missing required binding AND Receipt -> `owed` at Test 4 (not `not-audited`)
  let f57 : Q02RowInput = {
    ..Q02RowInput::formal("F57_PartialNoRec", ImplementationScope, Lean),
    written_status: "stubbed",
    has_any_binding: true,
    missing_required_binding: true,
    source_stale: false,
    receipt: None,
    current_tree_sha: tree,
    current_source_digest: dig,
  }
  let r57 = q02_find_row(
    evaluate_q02_graph([f57], ["F57_PartialNoRec"]),
    "F57_PartialNoRec",
  )
  assert_eq(r57.closure, Owed)
  assert_eq(r57.evidence_level, L0)

  // Q02-58 (Erratum E1): Stale bound row (Tests 1-4 fall through) with changed read digest AND no replacement Receipt -> `stale-source` at Test 5 (not `not-audited`)
  let f58 : Q02RowInput = {
    ..Q02RowInput::formal("F58_StaleNoReplace", ImplementationScope, Lean),
    written_status: "stubbed",
    has_any_binding: true,
    missing_required_binding: false,
    source_stale: false,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..q02_strict_lean_receipt("tree-PREV", "dig-PREV", Proved),
      read_changed: true,
    }),
  }
  let r58 = q02_find_row(
    evaluate_q02_graph([f58], ["F58_StaleNoReplace"]),
    "F58_StaleNoReplace",
  )
  assert_eq(r58.closure, StaleSource)
  assert_eq(r58.evidence_level, L0)
}

///|
test "Q02 edge cases: source-digest mismatch, refuted GIVEN rejection, receipt attachment, cap clamping" {
  let tree = "tree-edge"
  let dig = "dig-edge"

  // Q02-27: same tree but modified source digest MUST be disregarded (not-audited / L0)
  let bad_dig_row : Q02RowInput = {
    ..Q02RowInput::formal("R_BadSourceDigest", ImplementationScope, Lean),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, "dig-MODIFIED", Proved)),
  }
  let g_dig = evaluate_q02_graph([bad_dig_row], ["R_BadSourceDigest"])
  assert_eq(q02_find_row(g_dig, "R_BadSourceDigest").closure, NotAudited)
  assert_eq(q02_find_row(g_dig, "R_BadSourceDigest").evidence_level, L0)

  // Q02-36 & Q02-40: EasyCrypt/moon_prove claiming L3 clamped to L2; Quint/jasmin-ct/jasmin-checksafety claiming L2 clamped to L1
  let ec_claim_l3 : Q02RowInput = {
    ..Q02RowInput::formal("R_EcClaimL3", ImplementationScope, EasyCrypt),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(EasyCrypt, Proved, tree, dig),
      claimed_level: Some(L3),
    }),
  }
  let jct_claim_l2 : Q02RowInput = {
    ..Q02RowInput::formal("R_JctClaimL2", ImplementationScope, JasminCt),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(JasminCt, Passed, tree, dig),
      claimed_level: Some(L2),
    }),
  }
  let jcs_claim_l2 : Q02RowInput = {
    ..Q02RowInput::formal("R_JcsClaimL2", ImplementationScope, JasminChecksafety),
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..Q02EvidenceReceipt::default(JasminChecksafety, Passed, tree, dig),
      claimed_level: Some(L2),
    }),
  }
  let g_clamp = evaluate_q02_graph(
    [ec_claim_l3, jct_claim_l2, jcs_claim_l2],
    ["R_EcClaimL3", "R_JctClaimL2", "R_JcsClaimL2"],
  )
  assert_eq(q02_find_row(g_clamp, "R_EcClaimL3").evidence_level, L2)
  assert_eq(q02_find_row(g_clamp, "R_JctClaimL2").evidence_level, L1)
  assert_eq(q02_find_row(g_clamp, "R_JcsClaimL2").evidence_level, L1)

  // Q02-11: attach_uses_any_selections_to_receipt + JSON round-trip
  let sel : UsesAnySelection = {
    group_index: 0,
    group_members: ["R_EcClaimL3", "R_JctClaimL2"],
    selected_member: "R_EcClaimL3",
    selected_level: L2,
    selected_premises: [],
  }
  let bound_rec = attach_uses_any_selections_to_receipt(
    q02_strict_lean_receipt(tree, dig, Proved),
    [sel],
  )
  let rt_rec = match
    decode_q02_evidence_receipt_json(encode_q02_evidence_receipt_json(bound_rec)) {
    Ok(r) => r
    Err(e) => fail("round-trip decode failed: " + e)
  }
  assert_eq(rt_rec.uses_any_bindings, [sel])

  // design.md: computed `refuted` statement CANNOT serve as a `GIVEN` premise
  let ref_stmt : Q02RowInput = {
    ..Q02RowInput::formal("S_RefutedPrem", StatementScope, Lean),
    binding_direction: Refute,
    required_polarity: Refute,
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Disproved)),
  }
  let bad_given_cons : Q02RowInput = {
    ..Q02RowInput::formal("R_UsesRefutedGiven", ModelScope, Lean),
    given: ["S_RefutedPrem"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
  }
  let g_ref = evaluate_q02_graph([ref_stmt, bad_given_cons], ["R_UsesRefutedGiven"])
  assert_false(g_ref.ok)
  assert_true(g_ref.release_blocked)

  // Same check in `check_document` (MARS 1.1 computed refuted statement in GIVEN -> MARS-E023)
  let ref_mars =
    #|mars 1.1
    #|module RefutedGiven version 1.0.0
    #|statement SRef:
    #|  status open
    #|  lean `False`
    #|  proof REFUTE lean `D.ref`
    #|end
    #|requirement ConsRef:
    #|  GIVEN SRef
    #|  status stubbed
    #|  scope model
    #|  subject x : `Nat`
    #|  THE `p` SHALL PROVE `p x = x`
    #|  proof lean `D.p`
    #|  witness `D.w`
    #|end
    #|
  let ref_doc_res = check_document(
    @syntax.parse_mars("ref_given.mars", ref_mars),
    { ..CheckContext::empty(), audited_rows: ["SRef", "ConsRef"] },
  )
  assert_false(ref_doc_res.ok)
  assert_true(has_code(ref_doc_res.diagnostics, "MARS-E023"))
}

///|
test "W1-02 (Q02-03/05/49/57/58): check_document routes formal rows through ordered 9-test classifier" {
  let uid_stale = "11111111-1111-4111-8111-111111111111"
  let uid_curr = "22222222-2222-4222-8222-222222222222"
  let dig_old = "sha256-ears-utf8-v1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let dig_new = "sha256-ears-utf8-v1:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let dig_curr = "sha256-ears-utf8-v1:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"

  let src =
    $|mars 1.0
    $|module W102Ordered version 1.0.0
    $|source drwatt "requirements.json"
    $|
    $|requirement R_BlockedStale:
    $|  status blocked "waiting on upstream"
    $|  owner "team"
    $|  due 2026-12-31
    $|  intent "Blocked row even with stale source"
    $|  covers "\{uid_stale}" digest "\{dig_old}"
    $|end
    $|
    $|requirement R_OpenStale:
    $|  status open
    $|  intent "Unbound open row with stale source must classify as open (Test 3 preempts Test 5)"
    $|  covers "\{uid_stale}" digest "\{dig_old}"
    $|end
    $|
    $|requirement R_PartialSigStale:
    $|  status signature
    $|  subject n : `Nat`
    $|  THE `f` SHALL PROVE `f n < n + 1`
    $|  conclusion `f n < n + 1`
    $|  covers "\{uid_stale}" digest "\{dig_old}"
    $|end
    $|
    $|requirement R_PartialStubStale:
    $|  status stubbed
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `g` SHALL PROVE `g n < n`
    $|  proof lean `M.g`
    $|  witness `M.w_g`
    $|  covers "\{uid_stale}" digest "\{dig_old}"
    $|end
    $|
    $|requirement R_BoundStaleNoReceipt:
    $|  status stubbed
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `h` SHALL PROVE `h n < n`
    $|  proof lean `M.h`
    $|  witness `M.w_h`
    $|  drop p `M.d_h`
    $|  covers "\{uid_stale}" digest "\{dig_old}"
    $|end
    $|
    $|requirement R_BoundCurrNoReceipt:
    $|  status stubbed
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `k` SHALL PROVE `k n < n`
    $|  proof lean `M.k`
    $|  witness `M.w_k`
    $|  drop p `M.d_k`
    $|  covers "\{uid_curr}" digest "\{dig_curr}"
    $|end
    $|
    $|requirement R_BoundCurrFailed:
    $|  status stubbed
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `m` SHALL PROVE `m n < n`
    $|  proof lean `M.m`
    $|  witness `M.w_m`
    $|  drop p `M.d_m`
    $|  covers "\{uid_curr}" digest "\{dig_curr}"
    $|end
    $|
    $|requirement R_DepConsumer:
    $|  status stubbed
    $|  USES R_BoundCurrNoReceipt
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `c` SHALL PROVE `c n < n`
    $|  proof lean `M.c`
    $|  witness `M.w_c`
    $|  drop p `M.d_c`
    $|  covers "\{uid_curr}" digest "\{dig_curr}"
    $|end
    $|
    $|requirement R_BoundCurrClosed:
    $|  status stubbed
    $|  subject n : `Nat`
    $|  WHERE p : `0 < n`
    $|  THE `ok` SHALL PROVE `ok n < n`
    $|  proof lean `M.ok`
    $|  witness `M.w_ok`
    $|  drop p `M.d_ok`
    $|  covers "\{uid_curr}" digest "\{dig_curr}"
    $|end
    $|
  let doc = @syntax.parse_mars("w102.mars", src)
  let ctx : CheckContext = {
    ..CheckContext::empty(),
    check_fresh: true,
    drwatt_entries: [
      {
        id: "REQ-STALE",
        uid: uid_stale,
        statement_digest: dig_new,
        manifest_digest: dig_new,
        source_path: "requirements.json",
        module_prefix: "",
      },
      {
        id: "REQ-CURR",
        uid: uid_curr,
        statement_digest: dig_curr,
        manifest_digest: dig_curr,
        source_path: "requirements.json",
        module_prefix: "",
      },
    ],
    audited_rows: ["R_DepConsumer", "R_BoundCurrClosed"],
    failed_rows: ["R_OpenStale", "R_PartialSigStale", "R_BoundCurrFailed"],
  }
  let res = check_document(doc, ctx)
  let by_id : Map[String, RowStatus] = Map([])
  for r in res.rows {
    by_id[r.id] = r
  }
  // Test 1: blocked preempts stale
  assert_eq(by_id["R_BlockedStale"].closure, "blocked")
  assert_eq(by_id["R_BlockedStale"].evidence_level, "L0")
  // (a) Test 3: open + stale + failed_rows -> open (preempts stale-source and failed)
  assert_eq(by_id["R_OpenStale"].closure, "open")
  assert_eq(by_id["R_OpenStale"].evidence_level, "L0")
  // (b) Test 4: partial bindings + stale -> owed (preempts stale-source and failed)
  assert_eq(by_id["R_PartialSigStale"].closure, "owed")
  assert_eq(by_id["R_PartialStubStale"].closure, "owed")
  // (d) Test 5: stale bound without replacement receipt -> stale-source (preempts not-audited)
  assert_eq(by_id["R_BoundStaleNoReceipt"].closure, "stale-source")
  // (c) Test 6: current bound stubbed requirement without current receipt -> not-audited (NOT owed)
  assert_eq(by_id["R_BoundCurrNoReceipt"].closure, "not-audited")
  assert_eq(by_id["R_BoundCurrNoReceipt"].evidence_level, "L0")
  // Test 7: current bound with failed receipt -> failed
  assert_eq(by_id["R_BoundCurrFailed"].closure, "failed")
  // Test 8: audited consumer whose plain USES is not-audited -> owed
  assert_eq(by_id["R_DepConsumer"].closure, "owed")
  assert_eq(by_id["R_DepConsumer"].evidence_level, "L0")
  // Test 9: current bound audited with no unclosed deps -> implementation-proved (L3)
  assert_eq(by_id["R_BoundCurrClosed"].closure, "implementation-proved")
  assert_eq(by_id["R_BoundCurrClosed"].evidence_level, "L3")
}

///|
test "W1-03 (Q02-11): consumer USES ANY receipt round-trip persistence and rejection on graph and check_document" {
  let tree = "tree-w103"
  let dig = "dig-w103"
  let m_alpha : Q02RowInput = {
    ..Q02RowInput::formal("pkg.alpha", ImplementationScope, MoonProve),
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig)),
  }
  let m_beta : Q02RowInput = {
    ..Q02RowInput::formal("pkg.beta", ImplementationScope, MoonProve),
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(Q02EvidenceReceipt::default(MoonProve, Proved, tree, dig)),
  }
  // 1. Unbound default receipt (uses_any_bindings = []) MUST be rejected before granting credit!
  let cons_unbound : Q02RowInput = {
    ..Q02RowInput::formal("R_Consumer", ImplementationScope, Lean),
    uses_any: [["pkg.beta", "pkg.alpha"]],
    given: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(q02_strict_lean_receipt(tree, dig, Proved)),
    target_level: L2,
    pack_floor: L2,
  }
  let g_unbound = evaluate_q02_graph(
    [m_alpha, m_beta, cons_unbound],
    ["R_Consumer"],
  )
  let r_unbound = q02_find_row(g_unbound, "R_Consumer")
  assert_eq(r_unbound.closure, Failed)
  assert_eq(r_unbound.evidence_level, L0)
  assert_false(r_unbound.satisfied)
  assert_true(g_unbound.release_blocked)
  assert_false(g_unbound.release_known)
  assert_true(r_unbound.audit_error.contains("USES ANY"))

  // 2. Document checker (`check_document`) consumer path with GIVEN premise + USES ANY + downstream USES
  let doc_src =
    #|mars 1.1
    #|module W103Doc version 1.0.0
    #|
    #|trust T_P1:
    #|  admits P1
    #|end
    #|
    #|statement P1:
    #|  status assumed
    #|  lean `True`
    #|end
    #|
    #|statement S_Refuted:
    #|  status open
    #|  lean `False`
    #|  proof REFUTE lean `M.ref`
    #|end
    #|
    #|requirement Alpha:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `a` SHALL PROVE `a n = n`
    #|  proof lean `M.a`
    #|  witness `M.w_a`
    #|end
    #|
    #|requirement Beta:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `b` SHALL PROVE `b n = n`
    #|  proof lean `M.b`
    #|  witness `M.w_b`
    #|end
    #|
    #|requirement Cons:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  USES ANY Beta, Alpha
    #|  subject n : `Nat`
    #|  THE `c` SHALL PROVE `c n = n`
    #|  proof lean `M.c`
    #|  witness `M.w_c`
    #|end
    #|
    #|requirement Downstream:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  USES Cons
    #|  subject n : `Nat`
    #|  THE `d` SHALL PROVE `d n = n`
    #|  proof lean `M.d`
    #|  witness `M.w_d`
    #|end
    #|
  let doc = @syntax.parse_mars("w103.mars", doc_src)
  // 2a. Unbound audited consumer MUST fail with MARS-E087 and demote Downstream to owed/L0!
  let res_unbound = check_document(doc, {
    ..CheckContext::empty(),
    audited_rows: ["S_Refuted", "Alpha", "Beta", "Cons", "Downstream"],
  })
  assert_false(res_unbound.ok)
  assert_true(has_code(res_unbound.diagnostics, "MARS-E087"))
  let mut cons_cl = ""
  let mut cons_lvl = ""
  let mut down_cl = ""
  let mut down_lvl = ""
  let mut computed_sels : Array[UsesAnySelection] = []
  for r in res_unbound.rows {
    if r.id == "Cons" {
      cons_cl = r.closure
      cons_lvl = r.evidence_level
      computed_sels = r.selected_uses_any
    }
    if r.id == "Downstream" {
      down_cl = r.closure
      down_lvl = r.evidence_level
    }
  }
  assert_eq(cons_cl, "failed")
  assert_eq(cons_lvl, "L0")
  assert_eq(down_cl, "owed")
  assert_eq(down_lvl, "L0")
  assert_eq(computed_sels.length(), 1)
  assert_eq(computed_sels[0].selected_member, "Alpha")
  assert_eq(computed_sels[0].selected_premises, ["P1"])

  // 2b. Persist computed selections onto JSON, round-trip decode, pass to check_document -> CREDITED!
  let sels_json = encode_uses_any_bindings_json(computed_sels)
  let decoded_sels = match decode_uses_any_bindings_json(sels_json) {
    Ok(xs) => xs
    Err(e) => fail("decode_uses_any_bindings_json failed: " + e)
  }
  let res_valid = check_document(doc, {
    ..CheckContext::empty(),
    audited_rows: ["S_Refuted", "Alpha", "Beta", "Cons", "Downstream"],
    consumer_uses_any_receipts: [("Cons", decoded_sels)],
  })
  assert_true(res_valid.ok)
  let mut ok_cons_cl = ""
  let mut ok_cons_lvl = ""
  let mut ok_down_cl = ""
  for r in res_valid.rows {
    if r.id == "Cons" {
      ok_cons_cl = r.closure
      ok_cons_lvl = r.evidence_level
    }
    if r.id == "Downstream" {
      ok_down_cl = r.closure
    }
  }
  assert_eq(ok_cons_cl, "model-proved")
  assert_eq(ok_cons_lvl, "L3")
  assert_eq(ok_down_cl, "model-proved")

  // 2c. Negative controls through check_document after JSON mutation + decode:
  //     omitted, changed, refuted, and wrong-premise selections MUST ALL be rejected!
  let mut_jsons = [
    sels_json.replace(old="\"selected_member\":\"Alpha\"", new="\"selected_member\":\"\""),
    sels_json.replace(old="\"selected_member\":\"Alpha\"", new="\"selected_member\":\"Beta\""),
    sels_json.replace(old="\"selected_member\":\"Alpha\"", new="\"selected_member\":\"S_Refuted\""),
    sels_json.replace(old="\"selected_premises\":[\"P1\"]", new="\"selected_premises\":[]"),
  ]
  for mj in mut_jsons {
    let bad_sels = match decode_uses_any_bindings_json(mj) {
      Ok(xs) => xs
      Err(e) => fail("decode mutated JSON failed: " + e)
    }
    let res_bad = check_document(doc, {
      ..CheckContext::empty(),
      audited_rows: ["S_Refuted", "Alpha", "Beta", "Cons", "Downstream"],
      consumer_uses_any_receipts: [("Cons", bad_sels)],
    })
    assert_false(res_bad.ok)
    assert_true(has_code(res_bad.diagnostics, "MARS-E087"))
    for r in res_bad.rows {
      if r.id == "Cons" {
        assert_eq(r.closure, "failed")
        assert_eq(r.evidence_level, "L0")
      }
    }
  }

  // 2d. Strict JSON decoding rejects malformed entries (negative/fractional group_index, missing selected_member, extra garbage entry)
  assert_true(decode_uses_any_bindings_json("[{\"bad\":1}]") is Err(_))
  assert_true(
    decode_uses_any_bindings_json(
      "[{\"group_index\":-1,\"selected_member\":\"Alpha\",\"selected_level\":\"L3\",\"selected_premises\":[]}]",
    )
    is Err(_),
  )
  assert_true(
    decode_uses_any_bindings_json(
      "[{\"group_index\":0.5,\"selected_member\":\"Alpha\",\"selected_level\":\"L3\",\"selected_premises\":[]}]",
    )
    is Err(_),
  )
  assert_true(
    decode_uses_any_bindings_json(
      "[{\"group_index\":0,\"selected_level\":\"L3\",\"selected_premises\":[]}]",
    )
    is Err(_),
  )
}

///|
test "W1-03 fu (Q02-11): issue_consumer_uses_any_receipt rejects unaudited/non-passing consumers and evaluate_q02_graph enforces consumer_row" {
  let tree = "tree-w103-fu"
  let dig = "dig-w103-fu"
  let m_alpha : Q02RowInput = {
    ..Q02RowInput::formal("Alpha", ModelScope, Lean),
    declared_proof_target: "M.a",
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..q02_strict_lean_receipt(tree, dig, Proved),
      consumer_row: "Alpha",
      declaration_name: "M.a",
    }),
  }
  let m_beta : Q02RowInput = {
    ..Q02RowInput::formal("Beta", ModelScope, Lean),
    declared_proof_target: "M.b",
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some({
      ..q02_strict_lean_receipt(tree, dig, Proved),
      consumer_row: "Beta",
      declaration_name: "M.b",
    }),
  }

  // 1. Formal row with NO USES ANY groups and an unaudited / failed / timeout base receipt -> MUST refuse!
  let plain_formal : Q02RowInput = {
    ..Q02RowInput::formal("PlainFormal", ModelScope, Lean),
    declared_proof_target: "M.plain",
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: None,
  }
  let unaudited_lean : Q02EvidenceReceipt = {
    ..Q02EvidenceReceipt::default(Lean, Proved, tree, dig),
    consumer_row: "PlainFormal",
    declaration_name: "M.plain",
  }
  let failed_lean : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Failed),
    consumer_row: "PlainFormal",
    declaration_name: "M.plain",
  }
  let timeout_lean : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Timeout),
    consumer_row: "PlainFormal",
    declaration_name: "M.plain",
  }
  assert_true(
    issue_consumer_uses_any_receipt([plain_formal], "PlainFormal", unaudited_lean)
    is Err(_),
  )
  assert_true(
    issue_consumer_uses_any_receipt([plain_formal], "PlainFormal", failed_lean)
    is Err(_),
  )
  assert_true(
    issue_consumer_uses_any_receipt([plain_formal], "PlainFormal", timeout_lean)
    is Err(_),
  )

  // 2. Unaudited / failed / timeout consumer row EVEN WITH valid USES ANY members -> MUST refuse!
  let cons_a_base : Q02RowInput = {
    ..Q02RowInput::formal("ConsA", ModelScope, Lean),
    declared_proof_target: "M.cons_a",
    uses_any: [["Beta", "Alpha"]],
    given: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: None,
  }
  let unaudited_cons_a : Q02EvidenceReceipt = {
    ..Q02EvidenceReceipt::default(Lean, Proved, tree, dig),
    consumer_row: "ConsA",
    declaration_name: "M.cons_a",
  }
  let failed_cons_a : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Failed),
    consumer_row: "ConsA",
    declaration_name: "M.cons_a",
  }
  let timeout_cons_a : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Timeout),
    consumer_row: "ConsA",
    declaration_name: "M.cons_a",
  }
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha, m_beta, cons_a_base],
      "ConsA",
      unaudited_cons_a,
    )
    is Err(_),
  )
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha, m_beta, cons_a_base],
      "ConsA",
      failed_cons_a,
    )
    is Err(_),
  )
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha, m_beta, cons_a_base],
      "ConsA",
      timeout_cons_a,
    )
    is Err(_),
  )
  let quint_cons : Q02RowInput = {
    ..Q02RowInput::formal("ConsQuint", ModelScope, Quint),
    declared_proof_target: "Q.cons_quint",
    uses_any: [["Beta", "Alpha"]],
    given: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: None,
  }
  let quint_unkilled : Q02EvidenceReceipt = {
    ..Q02EvidenceReceipt::default(Quint, Passed, tree, dig),
    consumer_row: "ConsQuint",
    declaration_name: "Q.cons_quint",
  }
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha, m_beta, quint_cons],
      "ConsQuint",
      quint_unkilled,
    )
    is Err(_),
  )

  // 3. Valid verified passing consumer base receipt bound to ConsA + M.cons_a succeeds and preserves exact fields!
  let real_base : Q02EvidenceReceipt = {
    ..Q02EvidenceReceipt::default(Lean, Proved, tree, dig),
    consumer_row: "ConsA",
    declaration_name: "M.cons_a",
    axioms_audit: Some(["propext", "Quot.sound"]),
  }
  let issued_a = match
    issue_consumer_uses_any_receipt(
      [m_alpha, m_beta, cons_a_base],
      "ConsA",
      real_base,
    ) {
    Ok(r) => r
    Err(e) => fail("expected verified ConsA receipt issuance to succeed: " + e)
  }
  assert_eq(issued_a.consumer_row, "ConsA")
  assert_eq(issued_a.declaration_name, "M.cons_a")
  assert_eq(issued_a.axioms_audit, Some(["propext", "Quot.sound"]))
  assert_eq(issued_a.tree_sha, tree)
  assert_eq(issued_a.source_digest, dig)
  assert_eq(issued_a.uses_any_bindings.length(), 1)
  assert_eq(issued_a.uses_any_bindings[0].selected_member, "Alpha")

  // 4. Another consumer (`ConsB`) with identical USES ANY + GIVEN using ConsA's receipt -> REJECTED on evaluate_q02_graph!
  let cons_b_stolen : Q02RowInput = {
    ..Q02RowInput::formal("ConsB", ModelScope, Lean),
    declared_proof_target: "M.cons_b",
    uses_any: [["Beta", "Alpha"]],
    given: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(issued_a),
  }
  let g_stolen = evaluate_q02_graph([m_alpha, m_beta, cons_b_stolen], ["ConsB"])
  let rb_stolen = q02_find_row(g_stolen, "ConsB")
  assert_eq(rb_stolen.closure, Failed)
  assert_eq(rb_stolen.evidence_level, L0)
  assert_false(rb_stolen.satisfied)
  assert_true(g_stolen.release_blocked)

  // 5. Empty consumer_row ("") with otherwise identical valid uses_any_bindings -> REJECTED on evaluate_q02_graph!
  let empty_row_rec : Q02EvidenceReceipt = { ..issued_a, consumer_row: "" }
  let cons_a_empty : Q02RowInput = {
    ..cons_a_base,
    receipt: Some(empty_row_rec),
  }
  let g_empty = evaluate_q02_graph([m_alpha, m_beta, cons_a_empty], ["ConsA"])
  let ra_empty = q02_find_row(g_empty, "ConsA")
  assert_eq(ra_empty.closure, Failed)
  assert_eq(ra_empty.evidence_level, L0)
  assert_false(ra_empty.satisfied)
  assert_true(g_empty.release_blocked)
}

///|
test "W1-03 fu2 (Q02-11): reject empty consumer_row on base/dep, reused dep receipts, and mismatched declaration across engine and check_document" {
  let tree = "tree-w103-fu2"
  let dig = "dig-w103-fu2"
  let bound_alpha_rec : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Proved),
    consumer_row: "Alpha",
    declaration_name: "M.a",
  }
  let bound_beta_rec : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Proved),
    consumer_row: "Beta",
    declaration_name: "M.b",
  }
  let unbound_dep_rec : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Proved),
    consumer_row: "",
    declaration_name: "M.a",
  }
  let m_alpha_ok : Q02RowInput = {
    ..Q02RowInput::formal("Alpha", ModelScope, Lean),
    declared_proof_target: "M.a",
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(bound_alpha_rec),
  }
  let m_beta_ok : Q02RowInput = {
    ..Q02RowInput::formal("Beta", ModelScope, Lean),
    declared_proof_target: "M.b",
    external_premises: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: Some(bound_beta_rec),
  }
  let cons_base : Q02RowInput = {
    ..Q02RowInput::formal("Cons", ModelScope, Lean),
    declared_proof_target: "M.c",
    uses_any: [["Beta", "Alpha"]],
    given: ["P1"],
    current_tree_sha: tree,
    current_source_digest: dig,
    receipt: None,
  }
  let base_bound_ok : Q02EvidenceReceipt = {
    ..q02_strict_lean_receipt(tree, dig, Proved),
    consumer_row: "Cons",
    declaration_name: "M.c",
  }

  // 1. Empty consumer_row ("") on base_receipt -> MUST be rejected (NEVER relabeled to "Cons")!
  let base_empty_row : Q02EvidenceReceipt = {
    ..base_bound_ok,
    consumer_row: "",
  }
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha_ok, m_beta_ok, cons_base],
      "Cons",
      base_empty_row,
    )
    is Err(_),
  )

  // 2. Reusing ONE unbound receipt (empty consumer_row) for Alpha and Beta -> MUST be rejected!
  let m_alpha_unbound : Q02RowInput = {
    ..m_alpha_ok,
    receipt: Some(unbound_dep_rec),
  }
  let m_beta_unbound : Q02RowInput = {
    ..m_beta_ok,
    receipt: Some(unbound_dep_rec),
  }
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha_unbound, m_beta_unbound, cons_base],
      "Cons",
      base_bound_ok,
    )
    is Err(_),
  )

  // 3. Reusing Alpha's bound receipt on Beta -> MUST be rejected!
  let m_beta_reused_alpha : Q02RowInput = {
    ..m_beta_ok,
    receipt: Some(bound_alpha_rec),
  }
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha_ok, m_beta_reused_alpha, cons_base],
      "Cons",
      base_bound_ok,
    )
    is Err(_),
  )

  // 3b. Missing declared_proof_target on formal consumer -> MUST be rejected!
  let cons_no_target : Q02RowInput = {
    ..cons_base,
    declared_proof_target: "",
  }
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha_ok, m_beta_ok, cons_no_target],
      "Cons",
      base_bound_ok,
    )
    is Err(_),
  )

  // 3c. Mismatched declaration_name (M.c_verified, M.Cons, "") on base receipt -> MUST be rejected
  //     by check_backend_accepts_receipt, compute_closure, issue_consumer_uses_any_receipt, and evaluate_q02_graph!
  for bad_decl in ["M.c_verified", "M.Cons", ""] {
    let base_bad_decl : Q02EvidenceReceipt = {
      ..base_bound_ok,
      declaration_name: bad_decl,
    }
    assert_false(
      check_backend_accepts_receipt(
        Lean,
        Prove,
        base_bad_decl,
        declared_proof_target="M.c",
      ).0,
    )
    let (cl_bad, acc_bad, _) = compute_closure(
      { ..cons_base, receipt: Some(base_bad_decl) },
      false,
    )
    assert_eq(cl_bad, Failed)
    assert_false(acc_bad)
    assert_true(
      issue_consumer_uses_any_receipt(
        [m_alpha_ok, m_beta_ok, cons_base],
        "Cons",
        base_bad_decl,
      )
      is Err(_),
    )
    let g_bad = evaluate_q02_graph(
      [
        m_alpha_ok,
        m_beta_ok,
        {
          ..cons_base,
          receipt: Some({
            ..base_bad_decl,
            uses_any_bindings: [
              {
                group_index: 0,
                group_members: ["Beta", "Alpha"],
                selected_member: "Alpha",
                selected_level: L3,
                selected_premises: ["P1"],
              },
            ],
          }),
        },
      ],
      ["Cons"],
    )
    let r_bad = q02_find_row(g_bad, "Cons")
    assert_eq(r_bad.closure, Failed)
    assert_eq(r_bad.evidence_level, L0)
    assert_false(r_bad.satisfied)
    assert_true(g_bad.release_blocked)
  }

  // 3d. Mismatched declaration_name on a dependency row (Alpha declaring M.a given M.wrong) -> MUST be rejected!
  let m_alpha_bad_decl : Q02RowInput = {
    ..m_alpha_ok,
    receipt: Some({ ..bound_alpha_rec, declaration_name: "M.a_wrong" }),
  }
  assert_true(
    issue_consumer_uses_any_receipt(
      [m_alpha_bad_decl, m_beta_ok, cons_base],
      "Cons",
      base_bound_ok,
    )
    is Err(_),
  )

  // 3e. Positive matching case: Alpha(M.a), Beta(M.b), Cons(M.c) -> succeeds, persists P1 + Alpha, and passes evaluate_q02_graph!
  let issued_ok = match
    issue_consumer_uses_any_receipt(
      [m_alpha_ok, m_beta_ok, cons_base],
      "Cons",
      base_bound_ok,
    ) {
    Ok(r) => r
    Err(e) => fail("expected matching Cons(M.c) issuance to succeed: " + e)
  }
  assert_eq(issued_ok.consumer_row, "Cons")
  assert_eq(issued_ok.declaration_name, "M.c")
  assert_eq(issued_ok.uses_any_bindings.length(), 1)
  assert_eq(issued_ok.uses_any_bindings[0].selected_member, "Alpha")
  assert_eq(issued_ok.uses_any_bindings[0].selected_premises, ["P1"])
  let g_ok = evaluate_q02_graph(
    [m_alpha_ok, m_beta_ok, { ..cons_base, receipt: Some(issued_ok) }],
    ["Cons"],
  )
  assert_true(g_ok.ok)
  assert_false(g_ok.release_blocked)
  let r_ok = q02_find_row(g_ok, "Cons")
  assert_eq(r_ok.closure, ModelProved)
  assert_eq(r_ok.evidence_level, L3)
  assert_true(r_ok.satisfied)

  // 4. check_document intake: consumer receipt declaring M.c_verified (or M.Cons) for proof lean `M.c` -> MARS-E087, failed, L0!
  let doc_src =
    #|mars 1.1
    #|module W103Fu2Intake version 1.0.0
    #|
    #|trust T_P1:
    #|  admits P1
    #|end
    #|
    #|statement P1:
    #|  status assumed
    #|  lean `True`
    #|end
    #|
    #|requirement Alpha:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `a` SHALL PROVE `a n = n`
    #|  proof lean `M.a`
    #|  witness `M.w_a`
    #|end
    #|
    #|requirement Beta:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  subject n : `Nat`
    #|  THE `b` SHALL PROVE `b n = n`
    #|  proof lean `M.b`
    #|  witness `M.w_b`
    #|end
    #|
    #|requirement Cons:
    #|  trust T_P1
    #|  GIVEN P1
    #|  status stubbed
    #|  scope model
    #|  USES ANY Beta, Alpha
    #|  subject n : `Nat`
    #|  THE `c` SHALL PROVE `c n = n`
    #|  proof lean `M.c`
    #|  witness `M.w_c`
    #|  x-consumer.receipt "cons_wrong_decl.json"
    #|  x-consumer.receipt-sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|end
    #|
  let doc = @syntax.parse_mars("fu2_intake.mars", doc_src)
  let valid_binding : UsesAnySelection = {
    group_index: 0,
    group_members: ["Beta", "Alpha"],
    selected_member: "Alpha",
    selected_level: L3,
    selected_premises: ["P1"],
  }
  for bad_decl in ["M.c_verified", "M.Cons", ""] {
    let bad_qrec : Q02EvidenceReceipt = {
      ..q02_strict_lean_receipt(tree, dig, Proved),
      consumer_row: "Cons",
      declaration_name: bad_decl,
      uses_any_bindings: [valid_binding],
    }
    let bad_ri : ReceiptEvidenceInfo = {
      path: "cons_wrong_decl.json",
      exists: true,
      source_digest: dig,
      computed_source_digest: dig,
      canonical_source_files: [],
      candidate_digest: "",
      computed_candidate_digest: "",
      candidate_files: [],
      production_sources: [],
      positive_ids: [],
      negative_ids: [],
      consumer_row: "Cons",
      uses_any_bindings: [valid_binding],
      uses_any_bindings_errors: [],
      q02_receipt: Some(bad_qrec),
    }
    let res_bad = check_document(doc, {
      ..CheckContext::empty(),
      file_digests: [
        {
          path: "cons_wrong_decl.json",
          exists: true,
          actual_sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        },
      ],
      receipt_infos: [bad_ri],
      audited_rows: ["Alpha", "Beta", "Cons"],
    })
    assert_false(res_bad.ok)
    assert_true(has_code(res_bad.diagnostics, "MARS-E087"))
    let mut got_cl = ""
    let mut got_lvl = ""
    for r in res_bad.rows {
      if r.id == "Cons" {
        got_cl = r.closure
        got_lvl = r.evidence_level
      }
    }
    assert_eq(got_cl, "failed")
    assert_eq(got_lvl, "L0")
  }
}
