///|
fn has_code(diags : Array[@syntax.Diagnostic], code : String) -> Bool {
  for d in diags {
    if d.code == code {
      return true
    }
  }
  false
}

///|
test "valid module with Quint/Veil model proof, implementation proof with witness/drop, and MAY exclusion" {
  let src =
    #|mars 1.0
    #|module LedgerCore version 1.0.0
    #|source drwatt "requirements.json"
    #|
    #|quint Model:
    #|  file "model.qnt" sha256 "1111111111111111111111111111111111111111111111111111111111111111"
    #|  main ledger_model
    #|  version "0.35.0"
    #|  checks inv_a, inv_b, inv_all
    #|  ir "model.ir.json" sha256 "2222222222222222222222222222222222222222222222222222222222222222"
    #|  proofs "model_proofs.lean" sha256 "3333333333333333333333333333333333333333333333333333333333333333"
    #|  witness wit_settled
    #|  mode exhaustive
    #|  models inv_a SafeA
    #|  models inv_b SafeB
    #|  models inv_all SafeAll
    #|  conjunction inv_all = inv_a, inv_b
    #|end
    #|
    #|requirement SafeA:
    #|  status stubbed
    #|  scope model
    #|  priority MUST
    #|  THE `inv_a` SHALL PROVE `holds% inv_a`
    #|  proof veil `ledger_model.inv_a_holds` from quint Model invariant inv_a
    #|  covers "96e708c6-1190-4f00-b2f9-90f1dcf85f96" digest "sha256-ears-utf8-v1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|end
    #|
    #|requirement SafeB:
    #|  status stubbed
    #|  scope model
    #|  priority MUST
    #|  THE `inv_b` SHALL PROVE `holds% inv_b`
    #|  proof veil `ledger_model.inv_b_holds` from quint Model invariant inv_b
    #|end
    #|
    #|requirement SafeAll:
    #|  status stubbed
    #|  scope model
    #|  priority MUST
    #|  THE `inv_all` SHALL PROVE `holds% inv_all`
    #|  proof veil `ledger_model.inv_all_holds` from quint Model invariant inv_all
    #|end
    #|
    #|requirement Withdraw:
    #|  status stubbed
    #|  scope implementation
    #|  priority MUST
    #|  subject amount : `Nat`
    #|  WHERE funded : `0 < amount`
    #|  THE `withdraw` SHALL PROVE `amount - 1 < amount`
    #|  proof lean `Core.withdraw`
    #|  witness `Core.fundedWitness`
    #|  drop funded `Core.fundedDrop`
    #|end
    #|
    #|requirement OptionalHint:
    #|  status open
    #|  priority MAY
    #|  intent "Optional optimization hint excluded from release blockers"
    #|end
    #|
  let doc = @syntax.parse_mars("obligations.mars", src)
  let base_ctx = CheckContext::empty()
  let ctx_unaudited : CheckContext = {
    ..base_ctx,
    file_digests: [
      { path: "model.qnt", actual_sha256: "1111111111111111111111111111111111111111111111111111111111111111", exists: true },
      { path: "model.ir.json", actual_sha256: "2222222222222222222222222222222222222222222222222222222222222222", exists: true },
      { path: "model_proofs.lean", actual_sha256: "3333333333333333333333333333333333333333333333333333333333333333", exists: true },
    ],
    drwatt_entries: [
      {
        id: "REQ-001",
        uid: "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
        statement_digest: "sha256-ears-utf8-v1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        manifest_digest: "sha256-ears-utf8-v1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        source_path: "requirements.json",
        module_prefix: "",
      },
    ],
    quint_symbols: [
      ("ledger_model", "inv_a"),
      ("ledger_model", "inv_b"),
      ("ledger_model", "inv_all"),
    ],
    check_fresh: true,
  }
  // M1: Without audit results, all 4 MUST stubbed rows stay owed (4 blockers)!
  let res_un = check_document(doc, ctx_unaudited)
  assert_eq(res_un.ok, true)
  assert_eq(release_blocker_count(res_un), 4)

  // With audited_rows populated by strict Lean/Veil audit, 4 MUST rows promote and MAY stays non-blocking (0 blockers)!
  let ctx : CheckContext = {
    ..ctx_unaudited,
    audited_rows: ["SafeA", "SafeB", "SafeAll", "Withdraw"],
  }
  let res = check_document(doc, ctx)
  assert_eq(res.ok, true)
  assert_eq(res.stale_sources.length(), 0)
  assert_eq(res.uncovered_sources.length(), 0)
  // OptionalHint is MAY so release blockers MUST be 0!
  assert_eq(release_blocker_count(res), 0)
}

///|
test "stale DrWatt digest (live or manifest_digest mismatch) marks stale_source=true and emits MARS-E053" {
  let src =
    #|mars 1.0
    #|module Freshness version 1.0.0
    #|source drwatt "requirements.json"
    #|
    #|requirement R1:
    #|  status open
    #|  intent "Covers an EARS requirement whose sentence changed"
    #|  covers "96e708c6-1190-4f00-b2f9-90f1dcf85f96" digest "sha256-ears-utf8-v1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|end
    #|
  let doc = @syntax.parse_mars("fresh.mars", src)
  let base_ctx = CheckContext::empty()
  let ctx : CheckContext = {
    ..base_ctx,
    drwatt_entries: [
      {
        id: "REQ-001",
        uid: "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
        statement_digest: "sha256-ears-utf8-v1:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        manifest_digest: "sha256-ears-utf8-v1:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        source_path: "requirements.json",
        module_prefix: "",
      },
    ],
    check_fresh: true,
  }
  let res = check_document(doc, ctx)
  assert_eq(res.ok, false)
  assert_true(has_code(res.diagnostics, "MARS-E053"))
  assert_eq(res.stale_sources, ["96e708c6-1190-4f00-b2f9-90f1dcf85f96"])
  assert_eq(res.rows[0].stale_source, true)
  assert_eq(res.rows[0].closure, "stale-source")

  // M8: Sentence & row match, but manifest_digest is stale zeros -> MUST flag stale-source!
  let ctx_m8 : CheckContext = {
    ..base_ctx,
    drwatt_entries: [
      {
        id: "REQ-001",
        uid: "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
        statement_digest: "sha256-ears-utf8-v1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        manifest_digest: "sha256-ears-utf8-v1:0000000000000000000000000000000000000000000000000000000000000000",
        source_path: "requirements.json",
        module_prefix: "",
      },
    ],
    check_fresh: true,
  }
  let res_m8 = check_document(doc, ctx_m8)
  assert_eq(res_m8.ok, false)
  assert_true(has_code(res_m8.diagnostics, "MARS-E053"))
  assert_eq(res_m8.rows[0].closure, "stale-source")
}

///|
test "M2 recursive imports, M6 receipt TREE mismatch, M7 absent Markdown label, M10 stale ruling pin" {
  // M2: Import-only root importing Nested with open MUST row R -> blocker count = 1, id = lane.R
  let child_src = "mars 1.0\nmodule Nested version 1.0.0\nrequirement R:\n  status open\n  intent \"Draft\"\nend\n"
  let child_doc = @syntax.parse_mars("child.mars", child_src)
  let root_src = "mars 1.0\nmodule Root version 1.0.0\nimport lane from \"child.mars\" sha256 \"" + child_doc.source_sha256 + "\"\n"
  let root_doc = @syntax.parse_mars("root.mars", root_src)
  let base_ctx = CheckContext::empty()
  let ctx_imp : CheckContext = {
    ..base_ctx,
    imported_modules: [
      {
        alias_name: "lane",
        prefix: "lane.",
        module_name: child_doc.name,
        declared_path: "child.mars",
        sha256: child_doc.source_sha256,
        doc: child_doc,
      },
    ],
  }
  let res_imp = check_document(root_doc, ctx_imp)
  assert_eq(res_imp.ok, true)
  assert_eq(res_imp.rows.length(), 1)
  assert_eq(res_imp.rows[0].id, "lane.R")
  assert_eq(release_blocker_count(res_imp), 1)

  // M6: Receipt TREE mismatch rejected even when SHA-256 matches!
  let ev_src =
    #|mars 1.0
    #|module RecCheck version 1.0.0
    #|evidence E:
    #|  kind test
    #|  label measured
    #|  receipt "receipt" sha256 "1111111111111111111111111111111111111111111111111111111111111111" tree "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    #|end
    #|
  let ev_doc = @syntax.parse_mars("ev.mars", ev_src)
  let ctx_rec : CheckContext = {
    ..base_ctx,
    file_digests: [
      { path: "receipt", actual_sha256: "1111111111111111111111111111111111111111111111111111111111111111", exists: true },
    ],
    receipt_trees: [
      { path: "receipt", exists: true, tree_lines: ["TREE aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"] },
    ],
  }
  let res_rec = check_document(ev_doc, ctx_rec)
  assert_eq(res_rec.ok, false)
  assert_true(has_code(res_rec.diagnostics, "MARS-E050"))

  // M7: Absent Markdown label rejected!
  let md_src = "mars 1.0\nmodule MdCheck version 1.0.0\nsource markdown \"spec.md\" ids A-01..A-02\nrequirement R:\n  status open\n  intent \"Draft\"\nend\n"
  let md_doc = @syntax.parse_mars("md.mars", md_src)
  let ctx_md : CheckContext = {
    ..base_ctx,
    markdown_files: [{ path: "spec.md", exists: true, content: "Only A-01 here" }],
  }
  let res_md = check_document(md_doc, ctx_md)
  assert_eq(res_md.ok, false)
  assert_true(has_code(res_md.diagnostics, "MARS-E055"))
}

///|
test "non-vacuity rejects closed-prop, missing witness, missing drop, and missing signature conclusion" {
  let src =
    #|mars 1.0
    #|module NonVac version 1.0.0
    #|
    #|requirement ClosedStub:
    #|  status stubbed
    #|  subject n : `Nat`
    #|  THE `bad_true` SHALL PROVE `True`
    #|  witness `w1`
    #|end
    #|
    #|requirement MissingControls:
    #|  status stubbed
    #|  subject n : `Nat`
    #|  WHERE pos : `0 < n`
    #|  THE `pred_ok` SHALL PROVE `n - 1 < n`
    #|end
    #|
    #|requirement SigNoConclusion:
    #|  status signature
    #|  subject n : `Nat`
    #|  THE `sig_fn` SHALL PROVE `0 <= n`
    #|end
    #|
    #|requirement GapNoOwner:
    #|  status open
    #|  role gap
    #|  owner unset
    #|  intent "Missing owner"
    #|end
    #|
  let doc = @syntax.parse_mars("nonvac.mars", src)
  let res = check_document(doc, CheckContext::empty())
  assert_eq(res.ok, false)
  assert_true(has_code(res.diagnostics, "MARS-E011")) // closed-prop True
  assert_true(has_code(res.diagnostics, "MARS-E014")) // missing witness
  assert_true(has_code(res.diagnostics, "MARS-E015")) // missing drop pos
  assert_true(has_code(res.diagnostics, "MARS-E010")) // missing conclusion
  assert_true(has_code(res.diagnostics, "MARS-E004")) // role gap without owner
}

///|
test "typed USES checks subject binding, rebinds, evidence rejection, and duplicate singletons" {
  let src =
    #|mars 1.0
    #|module TypedUses version 1.0.0
    #|
    #|evidence BenchRun:
    #|  kind test
    #|  label measured
    #|end
    #|
    #|requirement Parent:
    #|  status stubbed
    #|  subject n : `Nat`
    #|  THE `p_ok` SHALL PROVE `0 <= n`
    #|  trivial "demonstrates subject export"
    #|end
    #|
    #|requirement BadChild:
    #|  status open
    #|  status open
    #|  USES Parent, BenchRun
    #|  subject m : `Int`
    #|  intent "Missing subject n and tries to USE evidence"
    #|  note "This note falsely claims it proves @row(NoSuchRow) under @ruling(NoSuchRuling)."
    #|end
    #|
    #|requirement GoodRebind:
    #|  status open
    #|  USES Parent
    #|  subject k : `Nat`
    #|  rebinds Parent.n to k "k denotes the same counter"
    #|  intent "Valid rebind with matching type"
    #|end
    #|
  let doc = @syntax.parse_mars("uses.mars", src)
  let res = check_document(doc, CheckContext::empty())
  assert_eq(res.ok, false)
  assert_true(has_code(res.diagnostics, "MARS-E050")) // measured without receipt
  assert_true(has_code(res.diagnostics, "MARS-E001")) // duplicate singleton status
  assert_true(has_code(res.diagnostics, "MARS-E020")) // USES evidence rejected
  assert_true(has_code(res.diagnostics, "MARS-E024")) // subject mismatch on BadChild
  assert_true(has_code(res.diagnostics, "MARS-E030")) // dangling @row
  assert_true(has_code(res.diagnostics, "MARS-E031")) // dangling @ruling
  assert_true(has_code(res.diagnostics, "MARS-W002")) // note over-claim lint
}

///|
test "Quint/Veil 3-level scope rejects proof veil discharging scope implementation" {
  let src =
    #|mars 1.0
    #|module ScopeCheck version 1.0.0
    #|
    #|quint Q:
    #|  file "q.qnt" sha256 "1111111111111111111111111111111111111111111111111111111111111111"
    #|  main q
    #|  version "0.35.0"
    #|  checks inv_ok
    #|  ir "q.ir.json" sha256 "2222222222222222222222222222222222222222222222222222222222222222"
    #|  proofs "q.lean" sha256 "3333333333333333333333333333333333333333333333333333333333333333"
    #|  witness wit_ok
    #|  mode exhaustive
    #|end
    #|
    #|requirement WrongScope:
    #|  status stubbed
    #|  scope implementation
    #|  THE `inv_ok` SHALL PROVE `holds% inv_ok`
    #|  proof veil `q.inv_ok_holds` from quint Q invariant inv_ok
    #|end
    #|
  let doc = @syntax.parse_mars("scope.mars", src)
  let res = check_document(doc, CheckContext::empty())
  assert_eq(res.ok, false)
  assert_true(has_code(res.diagnostics, "MARS-E047"))
}

///|
test "apply_delta enforces authorized-by on THE edits and diff_documents classifies meaning vs evidence" {
  let base_src =
    #|mars 1.0
    #|module Catalog version 1.0.0
    #|ruling D1 from "rulings/d1.md" sha256 "4444444444444444444444444444444444444444444444444444444444444444"
    #|
    #|requirement MissingKey:
    #|  status open
    #|  subject key : `Option Nat`
    #|  WHERE missing : `key = none`
    #|  THE `catalog` SHALL REFUSE "a sample with a missing key"
    #|end
    #|
    #|requirement OldRow:
    #|  status open
    #|  intent "To be removed"
    #|end
    #|
  let base_doc = @syntax.parse_mars("base.mars", base_src)

  // Unauthorized THE change MUST fail and leave base intact!
  let bad_delta_src =
    #|mars 1.0
    #|delta Catalog:
    #|MODIFIED
    #|requirement MissingKey:
    #|  status open
    #|  subject key : `Option Nat`
    #|  WHERE missing : `key = none`
    #|  THE `catalog` SHALL REFUSE "a sample with a missing primary key"
    #|end
    #|end
    #|
  let bad_delta = @syntax.parse_mars("bad.delta.mars", bad_delta_src)
  let (unchanged, bad_diags) = apply_delta(base_doc, bad_delta)
  assert_true(has_code(bad_diags, "MARS-E064"))
  assert_eq(unchanged.blocks.length(), base_doc.blocks.length())

  // Authorized THE change + ADDED + REMOVED succeeds and produces clean field-level diff!
  let good_delta_src =
    #|mars 1.0
    #|delta Catalog:
    #|ADDED
    #|requirement NewCheck:
    #|  status open
    #|  intent "Added requirement"
    #|end
    #|MODIFIED
    #|requirement MissingKey:
    #|  status open
    #|  subject key : `Option Nat`
    #|  WHERE missing : `key = none`
    #|  THE `catalog` SHALL REFUSE "a sample with a missing primary key"
    #|end
    #|authorized-by D1 sha256 "4444444444444444444444444444444444444444444444444444444444444444"
    #|REMOVED
    #|OldRow reason "Superseded by NewCheck"
    #|end
    #|
  let good_delta = @syntax.parse_mars("good.delta.mars", good_delta_src)
  let (updated, good_diags) = apply_delta(base_doc, good_delta)
  assert_eq(count_errors(good_diags), 0)
  assert_eq(updated.blocks.length(), 2)
  let diff = diff_documents(base_doc, updated)
  let mut saw_added = false
  let mut saw_removed = false
  let mut saw_meaning = false
  for line in diff {
    if line.has_prefix("+ requirement NewCheck") {
      saw_added = true
    } else if line.has_prefix("- requirement OldRow") {
      saw_removed = true
    } else if line.contains("[meaning] field THE:") {
      saw_meaning = true
    }
  }
  assert_true(saw_added)
  assert_true(saw_removed)
  assert_true(saw_meaning)
}

///|
test "trust-catalog membership, GIVEN leak rejection, and weakened fidelity gating" {
  // 1. Unadmitted assumption is rejected with MARS-E029 (trust-catalog)
  let unadm_src =
    #|mars 1.0
    #|module TrustTest version 1.0.0
    #|assumption A:
    #|  cites "Paper" version "1" theorem "Thm1" proposition `True`
    #|  instantiation R
    #|end
    #|requirement R:
    #|  status open
    #|  intent "Draft"
    #|end
    #|
  let unadm_res = check_document(
    @syntax.parse_mars("unadm.mars", unadm_src),
    CheckContext::empty(),
  )
  assert_false(unadm_res.ok)
  assert_true(has_code(unadm_res.diagnostics, "MARS-E029"))

  // 2. GIVEN premise on parent cannot leak to child using USES without explicit GIVEN
  let leak_src =
    #|mars 1.0
    #|module LeakTest version 1.0.0
    #|statement A:
    #|  status open
    #|  lean `True`
    #|end
    #|requirement R:
    #|  GIVEN A
    #|  status stubbed
    #|  subject n : `Nat`
    #|  WHERE p : `n > 0`
    #|  THE `r` SHALL PROVE `n - 1 < n`
    #|  witness `W`
    #|  drop p `D`
    #|end
    #|requirement C:
    #|  USES R
    #|  status stubbed
    #|  subject n : `Nat`
    #|  WHERE p : `n > 0`
    #|  THE `r` SHALL PROVE `n - 1 < n`
    #|  witness `W`
    #|  drop p `D`
    #|end
    #|
  let leak_res = check_document(
    @syntax.parse_mars("leak.mars", leak_src),
    CheckContext::empty(),
  )
  assert_false(leak_res.ok)
  assert_true(has_code(leak_res.diagnostics, "MARS-E023"))

  // 3. Weakened fidelity keeps MUST row as owed / blocker even when audited
  let weak_src =
    #|mars 1.0
    #|module WeakTest version 1.0.0
    #|requirement R:
    #|  fidelity weakened "Missing direction"
    #|  status stubbed
    #|  priority MUST
    #|  subject n : `Nat`
    #|  WHERE p : `n > 0`
    #|  THE `r` SHALL PROVE `n - 1 < n`
    #|  proof lean `p_r`
    #|  witness `W`
    #|  drop p `D`
    #|end
    #|
  let weak_ctx : CheckContext = { ..CheckContext::empty(), audited_rows: ["R"] }
  let weak_res = check_document(
    @syntax.parse_mars("weak.mars", weak_src),
    weak_ctx,
  )
  assert_true(weak_res.ok)
  assert_eq(weak_res.rows[0].closure, "owed")
  assert_eq(release_blocker_count(weak_res), 1)
}
