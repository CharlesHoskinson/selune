// Single-fault mutant for Q07-09 (WhyML contract row admitted):
// Fault: `ingest_contract_row` omits the WhyML rejection guard (`not(is_whyml)`),
// admitting `fmt == "whyml"` rows into `admitted_rows`.
// Expected outcome: VIOLATES `inv_q07_09_contractModelRejectsWhyML` and `inv_all` (`[violation]`).
module contract_ir_mutant_whyml {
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

  // FAULT: accepts any format including "whyml" without checking is_canon / not(is_whyml)!
  action ingest_contract_row = {
    nondet rid = ROW_IDS.oneOf()
    nondet fmt = FORMATS.oneOf()
    nondet iface = IFACE_DIGESTS.oneOf()
    val tgt = if (rid == "R_MBT") "moonbit" else "jasmin"
    val cdig = contractDigestOf(rid, iface)
    val is_whyml = (fmt == "whyml")
    val accepted = true
    val rec: RowRec = {
      row_id: rid,
      target: tgt,
      fmt: fmt,
      iface_digest: iface,
      contract_digest: cdig,
      body_rev: 100
    }
    val next_goals = projected_goals.filter(g => g.row_id != rid or (g.chk_iface_digest == iface and g.chk_contract_digest == cdig))
    val next_binds = caller_bindings.filter(b => b.callee_row_id != rid or (b.cited_iface_digest == iface and b.cited_contract_digest == cdig))
    val next_whyml_acc = whyml_accepted or (accepted and is_whyml)
    all {
      rows' = rows.set(rid, rec),
      admitted_rows' = admitted_rows.union(Set(rid)),
      projected_goals' = next_goals,
      caller_bindings' = next_binds,
      whyml_accepted' = next_whyml_acc,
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
    val tr_ok = (r.fmt == "silverfire-contract-row-ir/1")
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
      projected_goals' = if (tr_ok) projected_goals.union(Set(goal)) else projected_goals,
      caller_bindings' = caller_bindings,
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = body_digest_binding_accepted,
    }
  }

  action bind_caller = {
    nondet callee_id = ROW_IDS.oneOf()
    nondet dkind = DIGEST_KINDS.oneOf()
    val is_adm = admitted_rows.contains(callee_id)
    val c = rows.get(callee_id)
    val bind_ok = is_adm and (dkind == "interface_digest")
    val rec: CallerBindRec = {
      caller_id: "CALLER_MAIN",
      callee_row_id: callee_id,
      digest_kind: dkind,
      cited_iface_digest: c.iface_digest,
      cited_contract_digest: c.contract_digest
    }
    all {
      is_adm,
      rows' = rows,
      admitted_rows' = admitted_rows,
      projected_goals' = projected_goals,
      caller_bindings' = if (bind_ok) caller_bindings.union(Set(rec)) else caller_bindings,
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = body_digest_binding_accepted,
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
