///|
fn mk_sym(
  logical : String,
  pkg : String,
  name : String,
  file : String,
) -> SymbolHandle {
  { logical, pkg, name, kind: "fn", file, loc: None, expected_digest: None }
}

///|
test "fallback_ratio and requires_full_revalidation tracking" {
  let sym = mk_sym("def:auth/fn/verify", "auth", "verify", "packages/auth/auth.mbt")
  let clean_plan : EditPlan = {
    base: "rev:base001",
    operations: [
      ReplaceBody(sym, WholeBody("  token.length() > 0")),
      Rename(sym, "verify_token"),
    ],
    read_set: [{ logical: "def:auth/fn/verify", seen: "body:sha256:aaa" }],
  }
  assert_eq(clean_plan.fallback_count(), 0)
  assert_eq(clean_plan.fallback_ratio(), 0.0)
  assert_eq(clean_plan.requires_full_revalidation(), false)

  let mixed_plan : EditPlan = {
    base: "rev:base001",
    operations: [
      ReplaceBody(sym, WholeBody("  true")),
      ReplaceFileRegion(
        "packages/auth/auth.mbt",
        { text: "// START", line_hint: Some(1) },
        { text: "// END", line_hint: Some(3) },
        "// UPDATED",
      ),
    ],
    read_set: [],
  }
  assert_eq(mixed_plan.fallback_count(), 1)
  assert_eq(mixed_plan.fallback_ratio(), 0.5)
  assert_eq(mixed_plan.requires_full_revalidation(), true)

  let dep_plan : EditPlan = {
    base: "rev:base001",
    operations: [AddDependency("moonbitlang/x", "0.5.9")],
    read_set: [],
  }
  assert_eq(dep_plan.fallback_ratio(), 0.0)
  assert_eq(dep_plan.requires_full_revalidation(), true)
}

///|
test "JSON round-trip for all 7 EditOp variants, OperationLog, and WorkspaceSnapshot" {
  let sym_h = mk_sym(
    "def:auth/fn/normalize_subject",
    "packages/auth",
    "normalize_subject",
    "packages/auth/auth.mbt",
  )
  let sym_c = mk_sym(
    "def:auth/fn/verify",
    "packages/auth",
    "verify",
    "packages/auth/auth.mbt",
  )
  let plan : EditPlan = {
    base: "rev:abc123",
    operations: [
      Rename(sym_h, "canonicalize_subject"),
      ReplaceBody(
        sym_c,
        ReplaceSnippet(old="normalize_subject(t)", new="canonicalize_subject(t)"),
      ),
      ChangeSignature(sym_c, {
        new_name: None,
        params: [
          { name: "token", type_expr: "String", default_value: None },
          { name: "clock_ms", type_expr: "Int64", default_value: None },
        ],
        return_type: "Bool",
        raise_clause: None,
        visibility: Some("pub"),
        is_async: false,
        call_site_updates: [
          {
            file: "packages/api/api.mbt",
            caller: "def:api/fn/handle",
            old_call: "@auth.verify(tok)",
            new_call: "@auth.verify(tok, now)",
          },
        ],
      }),
      ExtractFunction(
        { enclosing: sym_c, expr_text: "token.length() > 3", occurrence: 0 },
        {
          new_fn_name: "has_min_len",
          new_logical_id: "def:auth/fn/has_min_len",
          visibility: "priv",
          params: [{ name: "token", type_expr: "String", default_value: None }],
          return_type: "Bool",
          call_args: ["token"],
        },
      ),
      AddDependency("moonbitlang/x", "0.5.9"),
      RemoveDependency("legacy/unused"),
      ReplaceFileRegion(
        "README.md",
        { text: "<!-- BEGIN -->", line_hint: Some(1) },
        { text: "<!-- END -->", line_hint: Some(2) },
        "<!-- BEGIN -->\nok\n<!-- END -->",
      ),
    ],
    read_set: [
      { logical: "def:auth/fn/normalize_subject", seen: "if:sha256:1111" },
      { logical: "def:auth/fn/verify", seen: "body:sha256:2222" },
    ],
  }
  let encoded = plan.to_json_string()
  let parsed = match parse_edit_plan_json(encoded) {
    Ok(p) => p
    Err(e) => fail("JSON parse failed: " + @debug.to_string(e))
  }
  assert_eq(parsed, plan)
  assert_eq(parsed.candidate_id(), plan.candidate_id())
  assert_true(parsed.candidate_id().has_prefix("cand:sha256:"))

  let overridden = match
    parse_edit_plan_json(encoded, base_override=Some("rev:override999")) {
    Ok(p) => p
    Err(e) => fail("override failed: " + @debug.to_string(e))
  }
  assert_eq(overridden.base, "rev:override999")

  // OperationLog round-trip
  let log = OperationLog::new()
  let _ = log.record_landed("rev:abc123", "rev:def456", plan.candidate_id(), plan)
  let log_json = log.to_json().stringify()
  let log_rt = match parse_operation_log_json(log_json) {
    Ok(l) => l
    Err(e) => fail("oplog parse failed: " + @debug.to_string(e))
  }
  assert_eq(log_rt.records.length(), 1)
  assert_eq(log_rt.records[0].renames.length(), 1)
  assert_eq(log_rt.records[0].renames[0].new_name, "canonicalize_subject")

  // WorkspaceSnapshot round-trip
  let defs : Map[LogicalDefId, DefState] = Map([])
  defs["def:auth/fn/verify"] = {
    logical: "def:auth/fn/verify",
    pkg: "packages/auth",
    name: "verify",
    file: "packages/auth/auth.mbt",
    interface_digest: "if:sha256:aaa",
    body_digest: "body:sha256:bbb",
    deleted: false,
  }
  let files : Map[FileId, String] = Map([])
  files["packages/auth/auth.mbt"] = "pub fn verify() -> Bool { true }"
  let snap : WorkspaceSnapshot = { revision: "rev:def456", defs, files }
  let snap_rt = parse_workspace_snapshot_json(snap.to_json().stringify()).unwrap()
  assert_eq(snap_rt, snap)
}

///|
test "lexer rewrite preserves strings, comments, multiline strings and rejects shadowing" {
  let code =
    #|  // normalize_subject should not change in comment
    #|  let label = "normalize_subject"
    #|  let raw =
    #|    #|normalize_subject
    #|  normalize_subject(raw_input) + label + raw
  match
    rewrite_symbol_refs(
      code,
      "packages/auth",
      "packages/auth",
      "normalize_subject",
      "canonicalize_subject",
      ["raw_input"],
    ) {
    Err(e) => fail("unexpected error: " + e)
    Ok((rewritten, count)) => {
      assert_eq(count, 1)
      assert_true(rewritten.contains("// normalize_subject should not change in comment"))
      assert_true(rewritten.contains("\"normalize_subject\""))
      assert_true(rewritten.contains("#|normalize_subject"))
      assert_true(rewritten.contains("canonicalize_subject(raw_input)"))
    }
  }

  let shadowed_code =
    #|  let tag = "prefix:"
    #|  tag + fmt_id(raw)
  match
    rewrite_symbol_refs(
      shadowed_code,
      "packages/auth",
      "packages/auth",
      "fmt_id",
      "tag",
      ["raw"],
    ) {
    Ok(_) => fail("expected shadowing conflict rejection")
    Err(msg) => assert_true(msg.contains("shadowing conflict"))
  }
}

///|
test "Worked Example B: concurrent helper rename + caller ReplaceBody replays cleanly" {
  let base_auth =
    #|///|
    #|pub fn normalize_subject(raw : String) -> String {
    #|  raw.trim().to_owned()
    #|}
    #|
    #|///|
    #|pub fn verify_claim(raw : String) -> String {
    #|  "sub:" + normalize_subject(raw)
    #|}
    #|
  let sym_norm = mk_sym(
    "def:auth/fn/normalize_subject",
    "packages/auth",
    "normalize_subject",
    "packages/auth/auth.mbt",
  )
  let sym_verify = mk_sym(
    "def:auth/fn/verify_claim",
    "packages/auth",
    "verify_claim",
    "packages/auth/auth.mbt",
  )

  let agent1_plan : EditPlan = {
    base: "rev:B0",
    operations: [Rename(sym_norm, "canonicalize_subject")],
    read_set: [
      { logical: "def:auth/fn/normalize_subject", seen: "if:sha256:norm_v0" },
    ],
  }
  let base_files : Map[FileId, String] = Map([])
  base_files["packages/auth/auth.mbt"] = base_auth
  let (h1_files, _) = apply_plan_to_files(agent1_plan, base_files).unwrap()
  assert_true(h1_files["packages/auth/auth.mbt"].contains("pub fn canonicalize_subject"))

  let oplog = OperationLog::new()
  let _ = oplog.record_landed("rev:B0", "rev:H1", agent1_plan.candidate_id(), agent1_plan)

  let h1_defs : Map[LogicalDefId, DefState] = Map([])
  h1_defs["def:auth/fn/normalize_subject"] = {
    logical: "def:auth/fn/normalize_subject",
    pkg: "packages/auth",
    name: "canonicalize_subject",
    file: "packages/auth/auth.mbt",
    interface_digest: "if:sha256:norm_v1_renamed",
    body_digest: "body:sha256:norm_body_v0",
    deleted: false,
  }
  h1_defs["def:auth/fn/verify_claim"] = {
    logical: "def:auth/fn/verify_claim",
    pkg: "packages/auth",
    name: "verify_claim",
    file: "packages/auth/auth.mbt",
    interface_digest: "if:sha256:verify_v0",
    body_digest: "body:sha256:verify_v0",
    deleted: false,
  }
  let h1_snap : WorkspaceSnapshot = {
    revision: "rev:H1",
    defs: h1_defs,
    files: h1_files,
  }

  let agent2_plan : EditPlan = {
    base: "rev:B0",
    operations: [
      ReplaceBody(
        sym_verify,
        WholeBody("  let clean = normalize_subject(raw)\n  \"verified:\" + clean"),
      ),
    ],
    read_set: [
      { logical: "def:auth/fn/normalize_subject", seen: "if:sha256:norm_v0" },
      { logical: "def:auth/fn/verify_claim", seen: "body:sha256:verify_v0" },
    ],
  }

  let engine = ReplayEngine::new(oplog)
  match engine.replay(agent2_plan, h1_snap) {
    Replayed(
      original_base~,
      new_head~,
      lifted_plan~,
      applied_renames~,
      modified_files~,
      modified_paths~,
      fallback_ratio~,
      requires_full_revalidation~,
    ) => {
      assert_eq(original_base, "rev:B0")
      assert_eq(new_head, "rev:H1")
      assert_eq(lifted_plan.base, "rev:H1")
      assert_eq(applied_renames.length(), 1)
      assert_eq(applied_renames[0].old_name, "normalize_subject")
      assert_eq(applied_renames[0].new_name, "canonicalize_subject")
      assert_eq(modified_paths, ["packages/auth/auth.mbt"])
      assert_eq(fallback_ratio, 0.0)
      assert_eq(requires_full_revalidation, false)
      let final_src = modified_files["packages/auth/auth.mbt"]
      assert_true(final_src.contains("let clean = canonicalize_subject(raw)"))
      assert_true(final_src.contains("\"verified:\" + clean"))
      assert_false(final_src.contains("normalize_subject"))
    }
    other => fail("expected Replayed, got: " + @debug.to_string(other))
  }
}

///|
test "transitive chained renames across packages preserve string literals" {
  let base_helper =
    #|///|
    #|pub fn compute(x : Int) -> Int {
    #|  x + 1
    #|}
    #|
  let base_api =
    #|///|
    #|pub fn handle(x : Int) -> String {
    #|  "compute:" + @helper.compute(x).to_string()
    #|}
    #|
  let sym_h0 = mk_sym("def:helper/fn/compute", "packages/helper", "compute", "packages/helper/helper.mbt")
  let sym_h1 = mk_sym("def:helper/fn/compute", "packages/helper", "evaluate", "packages/helper/helper.mbt")
  let sym_api = mk_sym("def:api/fn/handle", "packages/api", "handle", "packages/api/api.mbt")

  let p1 : EditPlan = { base: "rev:B0", operations: [Rename(sym_h0, "evaluate")], read_set: [] }
  let p2 : EditPlan = { base: "rev:H1", operations: [Rename(sym_h1, "score")], read_set: [] }
  let files0 : Map[FileId, String] = Map([])
  files0["packages/helper/helper.mbt"] = base_helper
  files0["packages/api/api.mbt"] = base_api
  let (files1, _) = apply_plan_to_files(p1, files0).unwrap()
  let (files2, _) = apply_plan_to_files(p2, files1).unwrap()

  let oplog = OperationLog::new()
  let _ = oplog.record_landed("rev:B0", "rev:H1", p1.candidate_id(), p1)
  let _ = oplog.record_landed("rev:H1", "rev:H2", p2.candidate_id(), p2)

  let defs : Map[LogicalDefId, DefState] = Map([])
  defs["def:helper/fn/compute"] = {
    logical: "def:helper/fn/compute",
    pkg: "packages/helper",
    name: "score",
    file: "packages/helper/helper.mbt",
    interface_digest: "if:sha256:h2",
    body_digest: "body:sha256:hb0",
    deleted: false,
  }
  defs["def:api/fn/handle"] = {
    logical: "def:api/fn/handle",
    pkg: "packages/api",
    name: "handle",
    file: "packages/api/api.mbt",
    interface_digest: "if:sha256:a0",
    body_digest: "body:sha256:ab0",
    deleted: false,
  }
  let snap : WorkspaceSnapshot = { revision: "rev:H2", defs, files: files2 }

  let p3 : EditPlan = {
    base: "rev:B0",
    operations: [
      ReplaceBody(
        sym_api,
        WholeBody("  // compute stays in comment\n  \"compute=\" + @helper.compute(x * 2).to_string()"),
      ),
    ],
    read_set: [
      { logical: "def:helper/fn/compute", seen: "if:sha256:h0" },
      { logical: "def:api/fn/handle", seen: "body:sha256:ab0" },
    ],
  }
  match ReplayEngine::new(oplog).replay(p3, snap) {
    Replayed(applied_renames~, modified_files~, ..) => {
      assert_eq(applied_renames.length(), 1)
      assert_eq(applied_renames[0].old_name, "compute")
      assert_eq(applied_renames[0].new_name, "score")
      let out = modified_files["packages/api/api.mbt"]
      assert_true(out.contains("@helper.score(x * 2)"))
      assert_true(out.contains("\"compute=\""))
      assert_true(out.contains("// compute stays in comment"))
    }
    other => fail("expected Replayed, got: " + @debug.to_string(other))
  }
}

///|
test "ReplayEngine rejects variable capture shadowing after rename (zero silent semantic change)" {
  let src =
    #|///|
    #|pub fn fmt_id(x : String) -> String {
    #|  "[" + x + "]"
    #|}
    #|
    #|///|
    #|pub fn build(raw : String) -> String {
    #|  fmt_id(raw)
    #|}
    #|
  let sym_fmt = mk_sym("def:pkg/fn/fmt_id", "pkg", "fmt_id", "pkg.mbt")
  let sym_build = mk_sym("def:pkg/fn/build", "pkg", "build", "pkg.mbt")
  let p1 : EditPlan = {
    base: "rev:B0",
    operations: [Rename(sym_fmt, "tag")],
    read_set: [{ logical: "def:pkg/fn/fmt_id", seen: "if:sha256:f0" }],
  }
  let files0 : Map[FileId, String] = Map([])
  files0["pkg.mbt"] = src
  let (files1, _) = apply_plan_to_files(p1, files0).unwrap()
  let oplog = OperationLog::new()
  let _ = oplog.record_landed("rev:B0", "rev:H1", p1.candidate_id(), p1)
  let defs : Map[LogicalDefId, DefState] = Map([])
  defs["def:pkg/fn/fmt_id"] = {
    logical: "def:pkg/fn/fmt_id",
    pkg: "pkg",
    name: "tag",
    file: "pkg.mbt",
    interface_digest: "if:sha256:f1",
    body_digest: "body:sha256:fb0",
    deleted: false,
  }
  defs["def:pkg/fn/build"] = {
    logical: "def:pkg/fn/build",
    pkg: "pkg",
    name: "build",
    file: "pkg.mbt",
    interface_digest: "if:sha256:b0",
    body_digest: "body:sha256:bb0",
    deleted: false,
  }
  let snap : WorkspaceSnapshot = { revision: "rev:H1", defs, files: files1 }
  let p2 : EditPlan = {
    base: "rev:B0",
    operations: [
      ReplaceBody(sym_build, WholeBody("  let tag = \"v1:\"\n  tag + fmt_id(raw)")),
    ],
    read_set: [
      { logical: "def:pkg/fn/fmt_id", seen: "if:sha256:f0" },
      { logical: "def:pkg/fn/build", seen: "body:sha256:bb0" },
    ],
  }
  match ReplayEngine::new(oplog).replay(p2, snap) {
    Conflict(rep) => {
      assert_eq(rep.changed_definitions.length(), 1)
      assert_eq(rep.changed_definitions[0].logical, "def:pkg/fn/fmt_id")
      assert_eq(rep.changed_definitions[0].kind, ShadowingConflict)
    }
    other => fail("expected ShadowingConflict, got: " + @debug.to_string(other))
  }
}

///|
test "ExtractFunction replays cleanly across concurrent helper rename" {
  let src =
    #|///|
    #|pub fn tax_rate() -> Int {
    #|  10
    #|}
    #|
    #|///|
    #|pub fn invoice(amount : Int) -> Int {
    #|  let fee = amount * tax_rate() / 100
    #|  amount + fee
    #|}
    #|
  let sym_tax = mk_sym("def:fin/fn/tax_rate", "fin", "tax_rate", "fin.mbt")
  let sym_inv = mk_sym("def:fin/fn/invoice", "fin", "invoice", "fin.mbt")
  let p1 : EditPlan = { base: "rev:B0", operations: [Rename(sym_tax, "vat_rate")], read_set: [] }
  let files0 : Map[FileId, String] = Map([])
  files0["fin.mbt"] = src
  let (files1, _) = apply_plan_to_files(p1, files0).unwrap()
  let oplog = OperationLog::new()
  let _ = oplog.record_landed("rev:B0", "rev:H1", p1.candidate_id(), p1)
  let defs : Map[LogicalDefId, DefState] = Map([])
  defs["def:fin/fn/tax_rate"] = {
    logical: "def:fin/fn/tax_rate",
    pkg: "fin",
    name: "vat_rate",
    file: "fin.mbt",
    interface_digest: "if:sha256:t1",
    body_digest: "body:sha256:tb0",
    deleted: false,
  }
  defs["def:fin/fn/invoice"] = {
    logical: "def:fin/fn/invoice",
    pkg: "fin",
    name: "invoice",
    file: "fin.mbt",
    interface_digest: "if:sha256:i0",
    body_digest: "body:sha256:ib0",
    deleted: false,
  }
  let snap : WorkspaceSnapshot = { revision: "rev:H1", defs, files: files1 }
  let p2 : EditPlan = {
    base: "rev:B0",
    operations: [
      ExtractFunction(
        { enclosing: sym_inv, expr_text: "amount * tax_rate() / 100", occurrence: 0 },
        {
          new_fn_name: "compute_tax",
          new_logical_id: "def:fin/fn/compute_tax",
          visibility: "priv",
          params: [{ name: "amount", type_expr: "Int", default_value: None }],
          return_type: "Int",
          call_args: ["amount"],
        },
      ),
    ],
    read_set: [
      { logical: "def:fin/fn/tax_rate", seen: "if:sha256:t0" },
      { logical: "def:fin/fn/invoice", seen: "body:sha256:ib0" },
    ],
  }
  match ReplayEngine::new(oplog).replay(p2, snap) {
    Replayed(applied_renames~, modified_files~, ..) => {
      assert_eq(applied_renames.length(), 1)
      let out = modified_files["fin.mbt"]
      assert_true(out.contains("let fee = compute_tax(amount)"))
      assert_true(out.contains("fn compute_tax(amount : Int) -> Int"))
      assert_true(out.contains("amount * vat_rate() / 100"))
    }
    other => fail("expected Replayed, got: " + @debug.to_string(other))
  }
}

///|
test "genuine semantic conflicts fail closed with exact LogicalDefIds" {
  let src =
    #|///|
    #|pub fn verify(token : String) -> Bool {
    #|  token.length() > 0
    #|}
    #|
    #|///|
    #|pub fn route(token : String) -> Bool {
    #|  verify(token)
    #|}
    #|
  let sym_verify = mk_sym("def:auth/fn/verify", "packages/auth", "verify", "packages/auth/auth.mbt")
  let sym_route = mk_sym("def:auth/fn/route", "packages/auth", "route", "packages/auth/auth.mbt")

  // Case A: Concurrent Body Edit
  let p1 : EditPlan = {
    base: "rev:B0",
    operations: [ReplaceBody(sym_route, WholeBody("  verify(token) && token != \"\""))],
    read_set: [{ logical: "def:auth/fn/route", seen: "body:sha256:r0" }],
  }
  let files0 : Map[FileId, String] = Map([])
  files0["packages/auth/auth.mbt"] = src
  let (files1, _) = apply_plan_to_files(p1, files0).unwrap()
  let oplog1 = OperationLog::new()
  let _ = oplog1.record_landed("rev:B0", "rev:H1", p1.candidate_id(), p1)
  let defs1 : Map[LogicalDefId, DefState] = Map([])
  defs1["def:auth/fn/route"] = {
    logical: "def:auth/fn/route",
    pkg: "packages/auth",
    name: "route",
    file: "packages/auth/auth.mbt",
    interface_digest: "if:sha256:r0",
    body_digest: "body:sha256:r1",
    deleted: false,
  }
  let snap1 : WorkspaceSnapshot = { revision: "rev:H1", defs: defs1, files: files1 }
  let p2 : EditPlan = {
    base: "rev:B0",
    operations: [ReplaceBody(sym_route, WholeBody("  !verify(token)"))],
    read_set: [{ logical: "def:auth/fn/route", seen: "body:sha256:r0" }],
  }
  match ReplayEngine::new(oplog1).replay(p2, snap1) {
    Conflict(rep) => {
      assert_true(rep.changed_definitions.length() >= 1)
      assert_eq(rep.changed_definitions[0].logical, "def:auth/fn/route")
      assert_eq(rep.changed_definitions[0].kind, ConcurrentBodyEdit)
    }
    other => fail("expected ConcurrentBodyEdit, got: " + @debug.to_string(other))
  }

  // Case B: Incompatible ChangeSignature in read_set
  let sig_plan : EditPlan = {
    base: "rev:B0",
    operations: [
      ChangeSignature(sym_verify, {
        new_name: None,
        params: [
          { name: "token", type_expr: "String", default_value: None },
          { name: "now_ms", type_expr: "Int64", default_value: None },
        ],
        return_type: "Bool",
        raise_clause: None,
        visibility: Some("pub"),
        is_async: false,
        call_site_updates: [],
      }),
    ],
    read_set: [{ logical: "def:auth/fn/verify", seen: "if:sha256:v0" }],
  }
  let (files_sig, _) = apply_plan_to_files(sig_plan, files0).unwrap()
  let oplog2 = OperationLog::new()
  let _ = oplog2.record_landed("rev:B0", "rev:H_sig", sig_plan.candidate_id(), sig_plan)
  let defs2 : Map[LogicalDefId, DefState] = Map([])
  defs2["def:auth/fn/verify"] = {
    logical: "def:auth/fn/verify",
    pkg: "packages/auth",
    name: "verify",
    file: "packages/auth/auth.mbt",
    interface_digest: "if:sha256:v1_2arg",
    body_digest: "body:sha256:vb0",
    deleted: false,
  }
  defs2["def:auth/fn/route"] = {
    logical: "def:auth/fn/route",
    pkg: "packages/auth",
    name: "route",
    file: "packages/auth/auth.mbt",
    interface_digest: "if:sha256:r0",
    body_digest: "body:sha256:r0",
    deleted: false,
  }
  let snap2 : WorkspaceSnapshot = { revision: "rev:H_sig", defs: defs2, files: files_sig }
  let caller_plan : EditPlan = {
    base: "rev:B0",
    operations: [ReplaceBody(sym_route, WholeBody("  verify(token)"))],
    read_set: [
      { logical: "def:auth/fn/verify", seen: "if:sha256:v0" },
      { logical: "def:auth/fn/route", seen: "body:sha256:r0" },
    ],
  }
  match ReplayEngine::new(oplog2).replay(caller_plan, snap2) {
    Conflict(rep) => {
      assert_eq(rep.changed_definitions.length(), 1)
      assert_eq(rep.changed_definitions[0].logical, "def:auth/fn/verify")
      assert_eq(rep.changed_definitions[0].kind, IncompatibleSignatureChange)
    }
    other => fail("expected IncompatibleSignatureChange, got: " + @debug.to_string(other))
  }

  // Case C: Divergent Rename
  let ren1 : EditPlan = { base: "rev:B0", operations: [Rename(sym_verify, "check_tok")], read_set: [] }
  let oplog3 = OperationLog::new()
  let _ = oplog3.record_landed("rev:B0", "rev:H_r1", ren1.candidate_id(), ren1)
  let ren2 : EditPlan = { base: "rev:B0", operations: [Rename(sym_verify, "validate_tok")], read_set: [] }
  match ReplayEngine::new(oplog3).replay(ren2, snap2) {
    Conflict(rep) => {
      assert_eq(rep.changed_definitions[0].logical, "def:auth/fn/verify")
      assert_eq(rep.changed_definitions[0].kind, DivergentRename)
    }
    other => fail("expected DivergentRename, got: " + @debug.to_string(other))
  }

  // Case D: Untracked mutation (no oplog entry) fails closed
  let empty_log = OperationLog::new()
  match ReplayEngine::new(empty_log).replay(caller_plan, snap2) {
    Conflict(rep) => {
      assert_eq(rep.changed_definitions[0].logical, "def:auth/fn/verify")
      assert_eq(rep.changed_definitions[0].kind, UntrackedMutation)
    }
    other => fail("expected UntrackedMutation, got: " + @debug.to_string(other))
  }
}

///|
test "ExtractFunction, AddDependency, RemoveDependency, ReplaceFileRegion, and moon ide patch parser" {
  let mod_src =
    #|name = "demo/app"
    #|version = "0.1.0"
    #|
    #|import {
    #|  "moonbitlang/x@0.5.9",
    #|}
    #|
  let app_src =
    #|///|
    #|pub fn total(price : Int, tax : Int) -> Int {
    #|  let base = price * 100
    #|  base + tax
    #|}
    #|
  let files : Map[FileId, String] = Map([])
  files["moon.mod"] = mod_src
  files["app.mbt"] = app_src

  let sym_total = mk_sym("def:app/fn/total", "root", "total", "app.mbt")
  let plan : EditPlan = {
    base: "rev:0",
    operations: [
      ExtractFunction(
        { enclosing: sym_total, expr_text: "price * 100", occurrence: 0 },
        {
          new_fn_name: "to_cents",
          new_logical_id: "def:app/fn/to_cents",
          visibility: "priv",
          params: [{ name: "price", type_expr: "Int", default_value: None }],
          return_type: "Int",
          call_args: ["price"],
        },
      ),
      AddDependency("hoskinson/agentic_identity", "0.1.0"),
      RemoveDependency("moonbitlang/x"),
    ],
    read_set: [],
  }
  let (out_files, touched) = apply_plan_to_files(plan, files).unwrap()
  assert_eq(touched, ["app.mbt", "moon.mod"])
  assert_true(out_files["app.mbt"].contains("let base = to_cents(price)"))
  assert_true(out_files["app.mbt"].contains("fn to_cents(price : Int) -> Int"))
  assert_true(out_files["moon.mod"].contains("\"hoskinson/agentic_identity@0.1.0\""))
  assert_false(out_files["moon.mod"].contains("moonbitlang/x"))

  // ReplaceFileRegion: exact unique anchors pass, missing/duplicate anchors fail with EDIT004
  let r_ok : EditPlan = {
    base: "rev:0",
    operations: [
      ReplaceFileRegion(
        "app.mbt",
        { text: "let base = price * 100", line_hint: None },
        { text: "base + tax", line_hint: None },
        "let base = price * 100\n  base + tax + 1",
      ),
    ],
    read_set: [],
  }
  let (r_files, _) = apply_plan_to_files(r_ok, files).unwrap()
  assert_true(r_files["app.mbt"].contains("base + tax + 1"))

  let r_bad : EditPlan = {
    base: "rev:0",
    operations: [
      ReplaceFileRegion(
        "app.mbt",
        { text: "NON_EXISTENT_ANCHOR", line_hint: None },
        { text: "base + tax", line_hint: None },
        "x",
      ),
    ],
    read_set: [],
  }
  match apply_plan_to_files(r_bad, files) {
    Err(e) => assert_eq(e.code, "EDIT004")
    Ok(_) => fail("expected EDIT004 on missing anchor")
  }

  // Verify moon ide rename patch parser
  let sample_patch =
    #|*** Begin Patch
    #|*** Update File: packages/auth/auth.mbt
    #|@@
    #| ///|
    #|-pub fn normalize_subject(raw : String) -> String {
    #|+pub fn canonicalize_subject(raw : String) -> String {
    #|   raw
    #| }
    #|*** End Patch
  let patches = parse_moon_ide_patch(sample_patch).unwrap()
  assert_eq(patches.length(), 1)
  assert_eq(patches[0].path, "packages/auth/auth.mbt")
  assert_eq(patches[0].removed_count, 1)
  assert_eq(patches[0].added_count, 1)

  let args = build_moon_ide_rename_args(
    { ..sym_total, loc: Some({ file: "app.mbt", line: 2, col: 8 }) },
    "grand_total",
    apply=true,
  )
  assert_eq(
    args,
    ["ide", "rename", "total", "grand_total", "--loc", "app.mbt:2:8", "--apply"],
  )
}

///|
test "rename_affected_defs explains caller body digest drift from moon ide rename" {
  let sym_norm = mk_sym("def:auth/fn/norm", "auth", "norm", "auth.mbt")
  let sym_call = mk_sym("def:auth/fn/caller", "auth", "caller", "auth.mbt")
  let p1 : EditPlan = { base: "rev:B0", operations: [Rename(sym_norm, "canon")], read_set: [] }
  let oplog = OperationLog::new()
  let _ = oplog.record_landed(
    "rev:B0",
    "rev:H1",
    p1.candidate_id(),
    p1,
    rename_affected_defs=["def:auth/fn/caller"],
  )
  let files : Map[FileId, String] = Map([])
  files["auth.mbt"] = "pub fn canon(x : String) -> String { x }\npub fn caller(x : String) -> String { canon(x) }\n"
  let defs : Map[LogicalDefId, DefState] = Map([])
  defs["def:auth/fn/norm"] = {
    logical: "def:auth/fn/norm",
    pkg: "auth",
    name: "canon",
    file: "auth.mbt",
    interface_digest: "if:sha256:n1",
    body_digest: "body:sha256:nb0",
    deleted: false,
  }
  defs["def:auth/fn/caller"] = {
    logical: "def:auth/fn/caller",
    pkg: "auth",
    name: "caller",
    file: "auth.mbt",
    interface_digest: "if:sha256:c0",
    body_digest: "body:sha256:c1_after_rename",
    deleted: false,
  }
  let snap : WorkspaceSnapshot = { revision: "rev:H1", defs, files }
  let p2 : EditPlan = {
    base: "rev:B0",
    operations: [ReplaceBody(sym_call, WholeBody("  \"ok:\" + norm(x)"))],
    read_set: [
      { logical: "def:auth/fn/norm", seen: "if:sha256:n0" },
      { logical: "def:auth/fn/caller", seen: "body:sha256:c0_before_rename" },
    ],
  }
  match ReplayEngine::new(oplog).replay(p2, snap) {
    Replayed(modified_files~, ..) =>
      assert_true(modified_files["auth.mbt"].contains("\"ok:\" + canon(x)"))
    other => fail("expected Replayed with rename_affected_defs, got: " + @debug.to_string(other))
  }
}

///|
test "P1-01 regression: two-package same-spelling Rename never touches independent package or string literals" {
  let left_src =
    #|///|
    #|pub fn measure() -> Int {
    #|  42
    #|}
    #|
  let right_src =
    #|///|
    #|pub fn measure() -> String {
    #|  "measure"
    #|}
    #|
  let app_pkg =
    #|import {
    #|  "demo/packages/left" @left,
    #|  "demo/packages/right" @right,
    #|}
    #|
  let app_src_orig =
    #|///|
    #|pub fn summary() -> String {
    #|  @right.measure() + ":" + @left.measure().to_string() + ":measure"
    #|}
    #|
  let files : Map[FileId, String] = Map([])
  files["packages/left/moon.pkg"] = "\n"
  files["packages/left/left.mbt"] = left_src
  files["packages/right/moon.pkg"] = "\n"
  files["packages/right/right.mbt"] = right_src
  files["packages/app/moon.pkg"] = app_pkg
  files["packages/app/app.mbt"] = app_src_orig
  let sym_left = mk_sym(
    "def:packages/left/fn/measure",
    "packages/left",
    "measure",
    "packages/left/left.mbt",
  )
  let ren_plan : EditPlan = {
    base: "rev:B0",
    operations: [Rename(sym_left, "measure_left")],
    read_set: [],
  }
  let (out_files, touched) = apply_plan_to_files(ren_plan, files).unwrap()
  // Only left and app (which imports left) may be touched — NEVER right!
  assert_eq(touched, ["packages/app/app.mbt", "packages/left/left.mbt"])
  assert_true(out_files["packages/left/left.mbt"].contains("pub fn measure_left()"))
  // Independent right.measure and its returned string literal "measure" MUST remain byte-identical!
  assert_eq(out_files["packages/right/right.mbt"], files["packages/right/right.mbt"])
  // app.mbt rewrites ONLY @left.measure() -> @left.measure_left(), leaving @right.measure() & ":measure" intact!
  let app_src = out_files["packages/app/app.mbt"]
  assert_true(app_src.contains("@left.measure_left()"))
  assert_true(app_src.contains("@right.measure()"))
  assert_true(app_src.contains("\":measure\""))

  // Same-leaf distinct package paths (services/a/util vs services/b/util) must NOT collide!
  let leaf_files : Map[FileId, String] = Map([])
  leaf_files["services/a/util/moon.pkg"] = "\n"
  leaf_files["services/a/util/util.mbt"] = "pub fn measure() -> Int { 1 }\n"
  leaf_files["services/b/util/moon.pkg"] = "\n"
  leaf_files["services/b/util/util.mbt"] = "pub fn measure() -> String { \"measure\" }\n"
  let sym_a = mk_sym(
    "def:services/a/util/fn/measure",
    "services/a/util",
    "measure",
    "services/a/util/util.mbt",
  )
  let (leaf_out, leaf_touched) = apply_plan_to_files(
    { base: "rev:B0", operations: [Rename(sym_a, "measure_a")], read_set: [] },
    leaf_files,
  ).unwrap()
  assert_eq(leaf_touched, ["services/a/util/util.mbt"])
  assert_eq(leaf_out["services/b/util/util.mbt"], leaf_files["services/b/util/util.mbt"])

  // Mismatched package qualifier on SymbolHandle MUST fail closed with EDIT003!
  let bad_sym = mk_sym(
    "def:packages/left/fn/measure",
    "packages/left",
    "@right.measure",
    "packages/left/left.mbt",
  )
  match
    apply_plan_to_files(
      { base: "rev:B0", operations: [Rename(bad_sym, "measure_x")], read_set: [] },
      files,
    ) {
    Err(e) => assert_eq(e.code, "EDIT003")
    Ok(_) => fail("expected EDIT003 on mismatched package qualifier")
  }
}
