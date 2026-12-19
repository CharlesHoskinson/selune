// Silverfire v1.0.0 Q07 Language-Neutral Contract Row IR & Digest Binding Model (Quint 0.35.0).
//
// Verifies:
// - Q07-09 (`contractModelRejectsWhyML`): WhyML format payloads are NEVER accepted as ContractRowIR.
// - Q07-07 (`projectionPerDefinitionCheck`): Every accepted projected prover goal carries a
//   per-definition translation check matching exact row_id, interface_digest, contract_digest,
//   and goal_digest.
// - Q07-08 (`callerBindsInterfaceDigest`): Every accepted caller binding binds strictly by
//   callee row id + interface_digest + contract_digest (NEVER body_digest), and stays intact
//   across body-only callee edits that change body_rev while keeping interface & contract digests equal.
module contract_ir {
  pure val TARGETS = Set("moonbit", "jasmin")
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

  // Reachability witness flags
  var saw_moonbit_row: bool
  var saw_jasmin_row: bool
  var saw_translation_verified: bool
  var saw_caller_survived_body_edit: bool
  var saw_whyml_rejected: bool
  var saw_body_digest_rejected: bool

  // Monotone safety violation latches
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
    saw_moonbit_row' = false,
    saw_jasmin_row' = false,
    saw_translation_verified' = false,
    saw_caller_survived_body_edit' = false,
    saw_whyml_rejected' = false,
    saw_body_digest_rejected' = false,
    whyml_accepted' = false,
    invalid_translation_accepted' = false,
    body_digest_binding_accepted' = false,
  }

  // Q07-03, Q07-04, Q07-05, Q07-09: Ingest a ContractRowIR from MoonBit or Jasmin adapter.
  // Strictly refuses WhyML format rows fail-closed.
  action ingest_contract_row = {
    nondet rid = ROW_IDS.oneOf()
    nondet fmt = FORMATS.oneOf()
    nondet iface = IFACE_DIGESTS.oneOf()
    val tgt = if (rid == "R_MBT") "moonbit" else "jasmin"
    val cdig = contractDigestOf(rid, iface)
    val is_canon = (fmt == "silverfire-contract-row-ir/1")
    val is_whyml = (fmt == "whyml")
    val accepted = is_canon and not(is_whyml)
    val rec: RowRec = {
      row_id: rid,
      target: tgt,
      fmt: fmt,
      iface_digest: iface,
      contract_digest: cdig,
      body_rev: 100
    }
    val next_rows = if (accepted) rows.set(rid, rec) else rows
    val next_admitted = if (accepted) admitted_rows.union(Set(rid)) else admitted_rows
    val next_goals = if (accepted) projected_goals.filter(g => g.row_id != rid or (g.chk_iface_digest == iface and g.chk_contract_digest == cdig)) else projected_goals
    val next_binds = if (accepted) caller_bindings.filter(b => b.callee_row_id != rid or (b.cited_iface_digest == iface and b.cited_contract_digest == cdig)) else caller_bindings
    val next_saw_mbt = saw_moonbit_row or (accepted and tgt == "moonbit")
    val next_saw_jazz = saw_jasmin_row or (accepted and tgt == "jasmin")
    val next_saw_whyml_rej = saw_whyml_rejected or (is_whyml and not(accepted))
    val next_whyml_acc = whyml_accepted or (accepted and is_whyml)
    all {
      rows' = next_rows,
      admitted_rows' = next_admitted,
      projected_goals' = next_goals,
      caller_bindings' = next_binds,
      saw_moonbit_row' = next_saw_mbt,
      saw_jasmin_row' = next_saw_jazz,
      saw_translation_verified' = saw_translation_verified,
      saw_caller_survived_body_edit' = saw_caller_survived_body_edit,
      saw_whyml_rejected' = next_saw_whyml_rej,
      saw_body_digest_rejected' = saw_body_digest_rejected,
      whyml_accepted' = next_whyml_acc,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = body_digest_binding_accepted,
    }
  }

  // Q07-06, Q07-07: Project an admitted row to a prover backend and verify its
  // per-definition translation check (must match row_id, iface_digest, contract_digest, goal_digest).
  action project_and_verify_translation = {
    nondet rid = ROW_IDS.oneOf()
    nondet bk = BACKENDS.oneOf()
    nondet attach_check = Set(true, false).oneOf()
    nondet tamper_digest = Set(true, false).oneOf()
    val is_adm = admitted_rows.contains(rid)
    val r = rows.get(rid)
    val gdig = goalDigestOf(rid, bk, r.contract_digest)
    val chk_cdig = if (tamper_digest) r.contract_digest + 99 else r.contract_digest
    val chk_gdig = if (tamper_digest) gdig + 99 else gdig
    val tr_ok = attach_check and
      (chk_cdig == r.contract_digest) and
      (chk_gdig == gdig) and
      (r.fmt == "silverfire-contract-row-ir/1")
    val goal: ProjectedGoalRec = {
      row_id: rid,
      backend: bk,
      has_check: attach_check,
      chk_iface_digest: r.iface_digest,
      chk_contract_digest: chk_cdig,
      chk_goal_digest: chk_gdig,
      actual_goal_digest: gdig
    }
    val next_goals = if (tr_ok) projected_goals.union(Set(goal)) else projected_goals
    val next_saw_tr = saw_translation_verified or tr_ok
    val next_inv_tr = invalid_translation_accepted or
      (tr_ok and (not(attach_check) or chk_cdig != r.contract_digest or chk_gdig != gdig))
    all {
      is_adm,
      rows' = rows,
      admitted_rows' = admitted_rows,
      projected_goals' = next_goals,
      caller_bindings' = caller_bindings,
      saw_moonbit_row' = saw_moonbit_row,
      saw_jasmin_row' = saw_jasmin_row,
      saw_translation_verified' = next_saw_tr,
      saw_caller_survived_body_edit' = saw_caller_survived_body_edit,
      saw_whyml_rejected' = saw_whyml_rejected,
      saw_body_digest_rejected' = saw_body_digest_rejected,
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = next_inv_tr,
      body_digest_binding_accepted' = body_digest_binding_accepted,
    }
  }

  // Q07-08: Bind a caller to a callee strictly by interface_digest + contract_digest.
  // Rejects body_digest citations and stale/mismatched digests fail-closed.
  action bind_caller = {
    nondet callee_id = ROW_IDS.oneOf()
    nondet dkind = DIGEST_KINDS.oneOf()
    nondet use_body_val = Set(true, false).oneOf()
    val is_adm = admitted_rows.contains(callee_id)
    val c = rows.get(callee_id)
    val cited_iface = if (use_body_val) c.body_rev else c.iface_digest
    val kind_ok = (dkind == "interface_digest")
    val digest_ok = (cited_iface == c.iface_digest) and (cited_iface != c.body_rev)
    val bind_ok = is_adm and kind_ok and digest_ok
    val rec: CallerBindRec = {
      caller_id: "CALLER_MAIN",
      callee_row_id: callee_id,
      digest_kind: dkind,
      cited_iface_digest: cited_iface,
      cited_contract_digest: c.contract_digest
    }
    val next_binds = if (bind_ok) caller_bindings.union(Set(rec)) else caller_bindings
    val next_saw_bd_rej = saw_body_digest_rejected or
      ((dkind == "body_digest" or use_body_val) and not(bind_ok))
    val next_bd_acc = body_digest_binding_accepted or
      (bind_ok and (dkind != "interface_digest" or cited_iface != c.iface_digest or cited_iface == c.body_rev))
    all {
      is_adm,
      rows' = rows,
      admitted_rows' = admitted_rows,
      projected_goals' = projected_goals,
      caller_bindings' = next_binds,
      saw_moonbit_row' = saw_moonbit_row,
      saw_jasmin_row' = saw_jasmin_row,
      saw_translation_verified' = saw_translation_verified,
      saw_caller_survived_body_edit' = saw_caller_survived_body_edit,
      saw_whyml_rejected' = saw_whyml_rejected,
      saw_body_digest_rejected' = next_saw_bd_rej,
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = next_bd_acc,
    }
  }

  // Q07-08: Body-only edit to an admitted callee changes body_rev while preserving
  // iface_digest & contract_digest; existing caller bindings remain valid and intact.
  action edit_callee_body_only = {
    nondet rid = ROW_IDS.oneOf()
    nondet new_body = BODY_REVS.oneOf()
    val is_adm = admitted_rows.contains(rid)
    val old_r = rows.get(rid)
    val new_r: RowRec = { ...old_r, body_rev: new_body }
    val has_intact_caller = caller_bindings.exists(b =>
      b.callee_row_id == rid and
      b.digest_kind == "interface_digest" and
      b.cited_iface_digest == new_r.iface_digest and
      b.cited_contract_digest == new_r.contract_digest
    )
    val next_saw_surv = saw_caller_survived_body_edit or has_intact_caller
    all {
      is_adm,
      new_body != old_r.body_rev,
      rows' = rows.set(rid, new_r),
      admitted_rows' = admitted_rows,
      projected_goals' = projected_goals,
      caller_bindings' = caller_bindings,
      saw_moonbit_row' = saw_moonbit_row,
      saw_jasmin_row' = saw_jasmin_row,
      saw_translation_verified' = saw_translation_verified,
      saw_caller_survived_body_edit' = next_saw_surv,
      saw_whyml_rejected' = saw_whyml_rejected,
      saw_body_digest_rejected' = saw_body_digest_rejected,
      whyml_accepted' = whyml_accepted,
      invalid_translation_accepted' = invalid_translation_accepted,
      body_digest_binding_accepted' = body_digest_binding_accepted,
    }
  }

  action step = any {
    ingest_contract_row,
    project_and_verify_translation,
    bind_caller,
    edit_callee_body_only,
  }

  // Q07-09 invariant: contract model strictly rejects WhyML as its row format.
  val inv_q07_09_contractModelRejectsWhyML: bool =
    not(whyml_accepted) and
    admitted_rows.forall(rid => rows.get(rid).fmt == "silverfire-contract-row-ir/1")

  // Q07-07 invariant: every projected goal carries an intact translation check binding digests.
  val inv_q07_07_translation_binds_digest: bool =
    not(invalid_translation_accepted) and
    projected_goals.forall(g =>
      g.has_check and
      g.chk_goal_digest == g.actual_goal_digest and
      admitted_rows.contains(g.row_id) and
      g.chk_iface_digest == rows.get(g.row_id).iface_digest and
      g.chk_contract_digest == rows.get(g.row_id).contract_digest
    )

  // Q07-08 invariant: every caller binding cites interface_digest & matches callee digests.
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

  // Negated reachability witness: `quint run --seed=42 --invariant=witness_not_reached`
  // MUST return `[violation]` to prove all key positive and rejection paths are reachable.
  val witness_not_reached: bool = not(
    saw_moonbit_row and
    saw_jasmin_row and
    saw_translation_verified and
    saw_caller_survived_body_edit and
    saw_whyml_rejected and
    saw_body_digest_rejected
  )
}
