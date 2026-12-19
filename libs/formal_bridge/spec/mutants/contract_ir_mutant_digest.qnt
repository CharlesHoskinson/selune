// Single-fault mutant for Q07-08 (BodyDigest caller binding admitted):
// Fault: `bind_caller` omits the `digest_kind == "interface_digest"` and
// `cited_iface == c.iface_digest` guards, allowing a caller to bind by `body_digest`.
// Expected outcome: VIOLATES `inv_q07_08_caller_binds_interface_digest` and `inv_all` (`[violation]`).
module contract_ir_mutant_digest {
  pure val FORMATS = Set("silverfire-contract-row-ir/1", "whyml")
  pure val BACKENDS = Set("lean4", "moon_prove", "easycrypt", "quint", "cbmc")
  pure val DIGEST_KINDS = Set("interface_digest", "body_digest")
  pure val ROW_IDS = Set("R_MBT", "R_JAZZ")
  pure val IFACE_DIGESTS = Set(10, 20)
  pure val BODY_REVS = Set(100, 101)

  type RowRec = {
    row_id: str,
    target: str,
    fmt: str,
    iface_digest: int,
    contract_digest: int,
    body_rev: int
  }

  type ProjectedGoalRec = {
    row_id: str,
    backend: str,
    has_check: bool,
    chk_iface_digest: int,
    chk_contract_digest: int,
    chk_goal_digest: int,
    actual_goal_digest: int
  }

  type CallerBindRec = {
    caller_id: str,
    callee_row_id: str,
    digest_kind: str,
    cited_iface_digest: int,
    cited_contract_digest: int
  }

  pure def contractDigestOf(r: str, iface: int): int =
    if (r == "R_MBT") iface + 1000 else iface + 2000

  pure def goalDigestOf(r: str, b: str, cdig: int): int =
    if (b == "lean4") cdig + 1
    else if (b == "moon_prove") cdig + 2
    else if (b == "easycrypt") cdig + 3
    else if (b == "quint") cdig + 4
    else cdig + 5

  var rows: str -> RowRec
  var admitted_rows: Set[str]
  var projected_goals: Set[ProjectedGoalRec]
  var caller_bindings: Set[CallerBindRec]

  var whyml_accepted: bool
  var invalid_translation_accepted: bool
  var body_digest_binding_accepted: bool

  pure val EMPTY_ROW: RowRec = {
    row_id: "NONE",
    target: "none",
    fmt: "none",
    iface_digest: 0,
    contract_digest: 0,
    body_rev: 0
  }

  action init = all {
    rows' = ROW_IDS.mapBy(_ => EMPTY_ROW),
    admitted_rows' = Set(),
    projected_goals' = Set(),
    caller_bindings' = Set(),
    whyml_accepted' = false,
    invalid_translation_accepted' = false,
    body_digest_binding_accepted' = false,
  }

  action ingest_contract_row = {
    nondet rid = ROW_IDS.oneOf()
    nondet fmt = FORMATS.oneOf()
    nondet iface = IFACE_DIGESTS.oneOf()
    val tgt = if (rid == "R_MBT") "moonbit" else "jasmin"
    val cdig = contractDigestOf(rid, iface)
    val accepted = (fmt == "silverfire-contract-row-ir/1")
    val rec: RowRec = {
      row_id: rid,
      target: tgt,
      fmt: fmt,
      iface_digest: iface,
      contract_digest: cdig,
      body_rev: 100
    }
    val next_goals = if (accepted) projected_goals.filter(g => g.row_id != rid or (g.chk_iface_digest == iface and g.chk_contract_digest == cdig)) else projected_goals
    val next_binds = if (accepted) caller_bindings.filter(b => b.callee_row_id != rid or (b.cited_iface_digest == iface and b.cited_contract_digest == cdig)) else caller_bindings
    all {
      rows' = if (accepted) rows.set(rid, rec) else rows,
      admitted_rows' = if (accepted) admitted_rows.union(Set(rid)) else admitted_rows,
      projected_goals' = next_goals,
      caller_bindings' = next_binds,
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = body_digest_binding_accepted,
    }
  }

  action project_and_verify_translation = {
    nondet rid = ROW_IDS.oneOf()
    nondet bk = BACKENDS.oneOf()
    val is_adm = admitted_rows.contains(rid)
    val r = rows.get(rid)
    val gdig = goalDigestOf(rid, bk, r.contract_digest)
    val goal: ProjectedGoalRec = {
      row_id: rid,
      backend: bk,
      has_check: true,
      chk_iface_digest: r.iface_digest,
      chk_contract_digest: r.contract_digest,
      chk_goal_digest: gdig,
      actual_goal_digest: gdig
    }
    all {
      is_adm,
      rows' = rows,
      admitted_rows' = admitted_rows,
      projected_goals' = projected_goals.union(Set(goal)),
      caller_bindings' = caller_bindings,
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = body_digest_binding_accepted,
    }
  }

  // FAULT: omits `dkind == "interface_digest"` and `cited_iface == c.iface_digest` checks!
  action bind_caller = {
    nondet callee_id = ROW_IDS.oneOf()
    nondet dkind = DIGEST_KINDS.oneOf()
    nondet use_body_val = Set(true, false).oneOf()
    val is_adm = admitted_rows.contains(callee_id)
    val c = rows.get(callee_id)
    val cited_iface = if (use_body_val) c.body_rev else c.iface_digest
    val bind_ok = is_adm
    val rec: CallerBindRec = {
      caller_id: "CALLER_MAIN",
      callee_row_id: callee_id,
      digest_kind: dkind,
      cited_iface_digest: cited_iface,
      cited_contract_digest: c.contract_digest
    }
    val next_bd_acc = body_digest_binding_accepted or
      (bind_ok and (dkind != "interface_digest" or cited_iface != c.iface_digest or cited_iface == c.body_rev))
    all {
      is_adm,
      rows' = rows,
      admitted_rows' = admitted_rows,
      projected_goals' = projected_goals,
      caller_bindings' = caller_bindings.union(Set(rec)),
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = next_bd_acc,
    }
  }

  action step = any {
    ingest_contract_row,
    project_and_verify_translation,
    bind_caller,
  }

  val inv_q07_09_contractModelRejectsWhyML: bool =
    not(whyml_accepted) and
    admitted_rows.forall(rid => rows.get(rid).fmt == "silverfire-contract-row-ir/1")

  val inv_q07_07_translation_binds_digest: bool =
    not(invalid_translation_accepted) and
    projected_goals.forall(g =>
      g.has_check and
      g.chk_goal_digest == g.actual_goal_digest and
      admitted_rows.contains(g.row_id) and
      g.chk_iface_digest == rows.get(g.row_id).iface_digest and
      g.chk_contract_digest == rows.get(g.row_id).contract_digest
    )

  val inv_q07_08_caller_binds_interface_digest: bool =
    not(body_digest_binding_accepted) and
    caller_bindings.forall(b =>
      b.digest_kind == "interface_digest" and
      admitted_rows.contains(b.callee_row_id) and
      b.cited_iface_digest == rows.get(b.callee_row_id).iface_digest and
      b.cited_contract_digest == rows.get(b.callee_row_id).contract_digest and
      b.cited_iface_digest != rows.get(b.callee_row_id).body_rev
    )

  val inv_all: bool =
    inv_q07_09_contractModelRejectsWhyML and
    inv_q07_07_translation_binds_digest and
    inv_q07_08_caller_binds_interface_digest
}
