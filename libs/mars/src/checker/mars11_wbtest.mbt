///|
fn has_code11(diags : Array[@syntax.Diagnostic], code : String) -> Bool {
  for d in diags {
    if d.code == code {
      return true
    }
  }
  false
}

///|
test "mars 1.1 statement status: written proved and directionless binding rejected" {
  let src =
    #|mars 1.1
    #|module M11 version 0.1.0
    #|
    #|statement S1:
    #|  status proved
    #|  lean `True`
    #|  proof lean `D.one`
    #|end
    #|
  let doc = @syntax.parse_mars("t.mars", src)
  let res = check_document(doc, CheckContext::empty())
  if !has_code11(res.diagnostics, "MARS-E077") {
    fail("expected MARS-E077 for written status proved")
  }
  if !has_code11(res.diagnostics, "MARS-E078") {
    fail("expected MARS-E078 for directionless binding")
  }
}

///|
test "mars 1.1 toolchain form, landau scan, moonprove verdict, closure clause" {
  let src =
    #|mars 1.1
    #|module M11 version 0.1.0
    #|toolchain lean "lean4-4.35"
    #|lean-import Facts from "Facts.lean" sha256 "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    #|
    #|policy Closure:
    #|  THE MODULE SHALL DEPEND ONLY ON Helpers
    #|end
    #|
    #|requirement R1:
    #|  status open
    #|  priority MUST
    #|  owner "t"
    #|  x-moonprove.status "proved"
    #|  x-moonprove.target "proofs/p.mbt::f"
    #|  THE `f` SHALL PROVE `2 * n = O(n)`
    #|end
    #|
  let doc = @syntax.parse_mars("t.mars", src)
  let res = check_document(doc, CheckContext::empty())
  if !has_code11(res.diagnostics, "MARS-E071") {
    fail("expected MARS-E071 for malformed toolchain")
  }
  if !has_code11(res.diagnostics, "MARS-E076") {
    fail("expected MARS-E076 for O(n)")
  }
  if !has_code11(res.diagnostics, "MARS-E081") {
    fail("expected MARS-E081 for written x-moonprove.status")
  }
  if !has_code11(res.diagnostics, "MARS-E080") {
    fail("expected MARS-E080 for unlisted lean-import name")
  }
}

///|
test "mars 1.1 USES ANY group and computed statement closure" {
  let src =
    #|mars 1.1
    #|module M11 version 0.1.0
    #|
    #|requirement A:
    #|  status stubbed
    #|  subject n : `Nat`
    #|  THE `a` SHALL PROVE `n <= n`
    #|  trivial "t"
    #|end
    #|
    #|requirement B:
    #|  status stubbed
    #|  subject n : `Nat`
    #|  THE `b` SHALL PROVE `n <= n`
    #|  trivial "t"
    #|end
    #|
    #|requirement G:
    #|  status stubbed
    #|  subject n : `Nat`
    #|  USES ANY A, B
    #|  THE `g` SHALL PROVE `n <= n`
    #|  trivial "t"
    #|end
    #|
    #|statement S:
    #|  status open
    #|  lean `forall n : Nat, n <= Nat.succ n`
    #|  proof PROVE lean `D.s`
    #|end
    #|
  let doc = @syntax.parse_mars("t.mars", src)
  let ctx : CheckContext = { ..CheckContext::empty(), audited_rows: ["S"], }
  let res = check_document(doc, ctx)
  if !res.ok {
    fail("expected ok 1.1 module with USES ANY")
  }
  let mut s_closure = ""
  for r in res.rows {
    if r.id == "S" {
      s_closure = r.closure
    }
  }
  if s_closure != "proved" {
    fail(
      "expected computed proved for audited PROVE statement, got " + s_closure,
    )
  }
}

///|
test "mars 1.1 failed audit binding is failed with MARS-E086, not owed" {
  let src =
    #|mars 1.1
    #|module M11 version 0.1.0
    #|
    #|statement S:
    #|  status open
    #|  lean `forall n : Nat, n <= Nat.succ n`
    #|  proof PROVE lean `D.s`
    #|end
    #|
  let doc = @syntax.parse_mars("t.mars", src)
  let ctx : CheckContext = { ..CheckContext::empty(), failed_rows: ["S"], }
  let res = check_document(doc, ctx)
  if !has_code11(res.diagnostics, "MARS-E086") {
    fail("expected MARS-E086 for a binding that failed the audit")
  }
  let mut s_closure = ""
  for r in res.rows {
    if r.id == "S" {
      s_closure = r.closure
    }
  }
  if s_closure != "failed" {
    fail("expected closure failed for failed binding, got " + s_closure)
  }
  let mut diag_block = ""
  for d in res.diagnostics {
    if d.code == "MARS-E086" {
      diag_block = d.block_id
    }
  }
  if diag_block != "S" {
    fail("expected MARS-E086 block S, got " + diag_block)
  }
}

///|
test "mars 1.0 module rejects 1.1 constructs and keeps legacy moonprove rule" {
  let src =
    #|mars 1.0
    #|module M10 version 0.1.0
    #|toolchain lean "leanprover/lean4:v4.35.0"
    #|
    #|requirement R1:
    #|  status open
    #|  priority MUST
    #|  owner "t"
    #|  x-moonprove.target "proofs/p.mbt::f"
    #|  THE `f` SHALL PROVE "x"
    #|end
    #|
  let doc = @syntax.parse_mars("t.mars", src)
  let res = check_document(doc, CheckContext::empty())
  if !has_code11(res.diagnostics, "MARS-E070") {
    fail("expected MARS-E070 for toolchain in a 1.0 module")
  }
  if !has_code11(res.diagnostics, "MARS-E057") {
    fail("expected MARS-E057 for target without status in 1.0")
  }
}
