///|
/// Cases copied from the upstream `plutus-conformance` corpus
/// (IntersectMBO/plutus, commit 0485f672f6de12df4132d87779671a37a87bc1b2,
/// directory `plutus-conformance/test-cases/uplc`, Apache-2.0).
///
/// Each test holds the text of `<case>.uplc` and the content of
/// `<case>.uplc.expected` and `<case>.budget.expected`. The machine runs with
/// `CostModel::upstream_testing()`, as upstream does. The full corpus runs with
/// `moon run cmd/conformance -- --tests <dir> --include-bls --strict-budget --with-flat`.
fn corpus_eval(src : String) -> Result[@cek.EvalResult, @cek.CekError] {
  match @cek.parse_uplc_program(src) {
    Err(e) => Err(@cek.CekError::ParseError(e))
    Ok(prog) =>
      @cek.eval_program(
        prog,
        budget=@cek.ExBudget::unlimited(),
        cost_model=@cek.CostModel::upstream_testing(),
        restricting=false,
      )
  }
}

///|
fn corpus_expect_ok(
  src : String,
  want : String,
  cpu : Int64,
  mem : Int64,
) -> Unit raise {
  let res = match corpus_eval(src) {
    Ok(r) => r
    Err(e) => fail("expected a result, got: " + e_desc(e))
  }
  let want_prog = match @cek.parse_uplc_program(want) {
    Ok(p) => p
    Err(e) => fail("cannot parse the expected program: " + e)
  }
  assert_eq(@cek.pretty_term(res.term), @cek.pretty_term(want_prog.term))
  assert_eq(res.budget_spent.cpu, cpu)
  assert_eq(res.budget_spent.mem, mem)
}

///|
fn corpus_expect_eval_failure(src : String) -> Unit raise {
  match corpus_eval(src) {
    Ok(r) => fail("expected an evaluation failure, got: " + @cek.pretty_term(r.term))
    Err(ParseError(m)) =>
      // The textual parser refuses a free variable. Upstream reports the same
      // program as an evaluation failure.
      if !m.has_prefix("free variable:") {
        fail("expected an evaluation failure, got a parse error: " + m)
      }
    Err(UnsupportedBuiltin(b)) => fail("unsupported builtin: " + b)
    Err(_) => ()
  }
}

///|
fn corpus_expect_parse_error(src : String) -> Unit raise {
  match @cek.parse_uplc_program(src) {
    Ok(_) => fail("expected a parse error")
    Err(_) => ()
  }
}

///|
test "upstream corpus: builtin/semantics/policies/policies-01" {
  let src =
    #|-- Empty Value
    #|(program 1.1.0
    #|  [ (builtin policies)
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con (list bytestring) [])
    #|)
  corpus_expect_ok(src, want, 979012L, 404L)
}

///|
test "upstream corpus: builtin/semantics/policies/policies-02" {
  let src =
    #|-- Single asset
    #|(program 1.1.0
    #|  [ (builtin policies)
    #|    (con value [(#aa, [(#01, 42)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con (list bytestring) [#aa])
    #|)
  corpus_expect_ok(src, want, 992232L, 407L)
}

///|
test "upstream corpus: builtin/semantics/policies/policies-03" {
  let src =
    #|-- Lovelace only
    #|(program 1.1.0
    #|  [ (builtin policies)
    #|    (con value [(#, [(#, 1000000)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con (list bytestring) [#])
    #|)
  corpus_expect_ok(src, want, 992232L, 407L)
}

///|
test "upstream corpus: builtin/semantics/policies/policies-04" {
  let src =
    #|-- Multiple assets per policy
    #|(program 1.1.0
    #|  [ (builtin policies)
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con (list bytestring) [#, #aa, #bb, #cc])
    #|)
  corpus_expect_ok(src, want, 1031892L, 416L)
}

///|
test "upstream corpus: builtin/semantics/policies/policies-05" {
  let src =
    #|-- Bytewise ordering and maximum keys
    #|(program 1.1.0
    #|  [ (builtin policies)
    #|    (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#0000, [(#01, 170141183460469231731687303715884105727)]),
    #|      (#01, [(#, 1)]),
    #|      (#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con (list bytestring) [#00, #0000, #01, #ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff])
    #|)
  corpus_expect_ok(src, want, 1031892L, 416L)
}

///|
test "upstream corpus: builtin/semantics/assetCount/assetCount-01" {
  let src =
    #|-- Empty Value
    #|(program 1.1.0
    #|  [ (builtin assetCount)
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con integer 0)
    #|)
  corpus_expect_ok(src, want, 177143L, 410L)
}

///|
test "upstream corpus: builtin/semantics/assetCount/assetCount-02" {
  let src =
    #|-- Lovelace and native assets
    #|(program 1.1.0
    #|  [ (builtin assetCount)
    #|    (con value [(#, [(#, 1000000)]),
    #|                (#aa, [(#01, 42), (#02, 7)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con integer 3)
    #|)
  corpus_expect_ok(src, want, 177143L, 410L)
}

///|
test "upstream corpus: builtin/semantics/assetCount/assetCount-03" {
  let src =
    #|-- Lovelace only
    #|(program 1.1.0
    #|  [ (builtin assetCount)
    #|    (con value [(#, [(#, 1000000)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con integer 1)
    #|)
  corpus_expect_ok(src, want, 177143L, 410L)
}

///|
test "upstream corpus: builtin/semantics/assetCount/assetCount-04" {
  let src =
    #|-- Several token names under one policy
    #|(program 1.1.0
    #|  [ (builtin assetCount)
    #|    (con value [(#aa, [(#, 1), (#00, 2), (#01, 3)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con integer 3)
    #|)
  corpus_expect_ok(src, want, 177143L, 410L)
}

///|
test "upstream corpus: builtin/semantics/assetCount/assetCount-05" {
  let src =
    #|-- Multiple policies and signed quantities
    #|(program 1.1.0
    #|  [ (builtin assetCount)
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con integer 6)
    #|)
  corpus_expect_ok(src, want, 177143L, 410L)
}

///|
test "upstream corpus: builtin/semantics/assetCount/assetCount-06" {
  let src =
    #|-- Quantity and key boundaries
    #|(program 1.1.0
    #|  [ (builtin assetCount)
    #|    (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#0000, [(#01, 170141183460469231731687303715884105727)]),
    #|      (#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con integer 3)
    #|)
  corpus_expect_ok(src, want, 177143L, 410L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-01" {
  let src =
    #|-- Empty inputs
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [])
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 415379L, 632L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-02" {
  let src =
    #|-- Empty Value with requested policy
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#aa])
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 472456L, 664L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-03" {
  let src =
    #|-- Empty policy list
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 415379L, 632L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-04" {
  let src =
    #|-- Single matching asset
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#aa])
    #|    (con value [(#aa, [(#01, 42)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#aa, [(#01, 42)])])
    #|)
  corpus_expect_ok(src, want, 472456L, 664L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-05" {
  let src =
    #|-- Absent policy
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#dd])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 586610L, 728L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-06" {
  let src =
    #|-- Subset in reverse order with duplicates
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#cc, #aa, #aa])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#aa, [(#01, 5), (#02, -7)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 929072L, 920L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-07" {
  let src =
    #|-- All policies
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#cc, #bb, #aa, #])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 1100303L, 1016L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-08" {
  let src =
    #|-- Lovelace policy
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)])])
    #|)
  corpus_expect_ok(src, want, 586610L, 728L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-09" {
  let src =
    #|-- Non-lovelace policies
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#aa, #bb, #cc])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 929072L, 920L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-10" {
  let src =
    #|-- Mixed known and absent policies
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#dd, #bb, #ee])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#bb, [(#, -2), (#ff, 9)])])
    #|)
  corpus_expect_ok(src, want, 929072L, 920L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-11" {
  let src =
    #|-- Overlong policy does not match its prefix
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, #0000])
    #|    (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#0000, [(#01, 170141183460469231731687303715884105727)]),
    #|      (#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#0000, [(#01, 170141183460469231731687303715884105727)])])
    #|)
  corpus_expect_ok(src, want, 643687L, 760L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-12" {
  let src =
    #|-- Maximum-length policy
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff])
    #|    (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#0000, [(#01, 170141183460469231731687303715884105727)]),
    #|      (#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|)
  corpus_expect_ok(src, want, 529533L, 696L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-24" {
  let src =
    #|-- Preserve assets with duplicate policy IDs
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#aa, #bb, #aa])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)])])
    #|)
  corpus_expect_ok(src, want, 929072L, 920L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-25" {
  let src =
    #|-- Remove policies containing negative quantities
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#, #cc])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 757841L, 824L)
}

///|
test "upstream corpus: builtin/semantics/keepPolicies/keepPolicies-26" {
  let src =
    #|-- Retain a policy containing negative quantities
    #|(program 1.1.0
    #|  [ (builtin keepPolicies)
    #|    (con (list bytestring) [#bb])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#bb, [(#, -2), (#ff, 9)])])
    #|)
  corpus_expect_ok(src, want, 586610L, 728L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-01" {
  let src =
    #|-- Empty inputs
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [])
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 425502L, 632L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-02" {
  let src =
    #|-- Empty Value with requested policy
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#aa])
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 483434L, 668L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-03" {
  let src =
    #|-- Empty policy list
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 425502L, 632L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-04" {
  let src =
    #|-- Single matching asset
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#aa])
    #|    (con value [(#aa, [(#01, 42)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 483434L, 668L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-05" {
  let src =
    #|-- Absent policy
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#dd])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 599298L, 740L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-06" {
  let src =
    #|-- Subset in reverse order with duplicates
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#cc, #aa, #aa])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#bb, [(#, -2), (#ff, 9)])])
    #|)
  corpus_expect_ok(src, want, 946890L, 956L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-07" {
  let src =
    #|-- All policies
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#cc, #bb, #aa, #])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [])
    #|)
  corpus_expect_ok(src, want, 1120686L, 1064L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-08" {
  let src =
    #|-- Lovelace policy
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 599298L, 740L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-09" {
  let src =
    #|-- Non-lovelace policies
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#aa, #bb, #cc])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)])])
    #|)
  corpus_expect_ok(src, want, 946890L, 956L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-10" {
  let src =
    #|-- Mixed known and absent policies
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#dd, #bb, #ee])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 946890L, 956L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-11" {
  let src =
    #|-- Overlong policy does not match its prefix
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, #0000])
    #|    (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#0000, [(#01, 170141183460469231731687303715884105727)]),
    #|      (#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|)
  corpus_expect_ok(src, want, 657230L, 776L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-12" {
  let src =
    #|-- Maximum-length policy
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff])
    #|    (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#0000, [(#01, 170141183460469231731687303715884105727)]),
    #|      (#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, [(#ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff, -1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#00, [(#, -170141183460469231731687303715884105728)]),
    #|      (#0000, [(#01, 170141183460469231731687303715884105727)])])
    #|)
  corpus_expect_ok(src, want, 541366L, 704L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-24" {
  let src =
    #|-- Preserve the complement with duplicate policy IDs
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#aa, #bb, #aa])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 946890L, 956L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-25" {
  let src =
    #|-- Dual law with duplicates and absent IDs
    #|(program 1.1.0
    #|  [ (lam v (lam ps
    #|    [ (builtin equalsData)
    #|    [ (builtin valueData)
    #|    [ (builtin unionValue)
    #|    [ (builtin keepPolicies)
    #|    ps
    #|    v
    #|  ]
    #|    [ (builtin dropPolicies)
    #|    ps
    #|    v
    #|  ]
    #|  ]
    #|  ]
    #|    [ (builtin valueData)
    #|    v
    #|  ]
    #|  ]
    #|  ))
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  (con (list bytestring) [#bb, #, #dd, #bb, #ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff])
    #|]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con bool True)
    #|)
  corpus_expect_ok(src, want, 8293211L, 4353L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-27" {
  let src =
    #|-- Remove policies containing negative quantities
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#aa, #bb])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 773094L, 848L)
}

///|
test "upstream corpus: builtin/semantics/dropPolicies/dropPolicies-28" {
  let src =
    #|-- Retain negative quantities in the complement
    #|(program 1.1.0
    #|  [ (builtin dropPolicies)
    #|    (con (list bytestring) [#aa])
    #|    (con value [(#, [(#, 1000000)]),
    #|      (#aa, [(#01, 5), (#02, -7)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0
    #|  (con value [(#, [(#, 1000000)]),
    #|      (#bb, [(#, -2), (#ff, 9)]),
    #|      (#cc, [(#01, 1)])])
    #|)
  corpus_expect_ok(src, want, 599298L, 740L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-01" {
  let src =
    #|-- Single lookup
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [2])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) [30]))
  corpus_expect_ok(src, want, 434569L, 707L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-02" {
  let src =
    #|-- First and last elements
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [0, 4])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) [10, 50]))
  corpus_expect_ok(src, want, 446879L, 710L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-03" {
  let src =
    #|-- Ascending selection
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [0, 1, 2, 3, 4])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) [10, 20, 30, 40, 50]))
  corpus_expect_ok(src, want, 483833L, 719L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-04" {
  let src =
    #|-- Reversed selection
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [4, 3, 2, 1, 0])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) [50, 40, 30, 20, 10]))
  corpus_expect_ok(src, want, 483833L, 719L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-05" {
  let src =
    #|-- Nonadjacent selection
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [0, 2, 4])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) [10, 30, 50]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-06" {
  let src =
    #|-- Duplicate indices are preserved
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [2, 2, 2])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) [30, 30, 30]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-07" {
  let src =
    #|-- Mixed ordering and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [4, 0, 0, 2, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) [50, 10, 10, 30, 20]))
  corpus_expect_ok(src, want, 483833L, 719L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-08" {
  let src =
    #|-- Empty indices with a nonempty array
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) []))
  corpus_expect_ok(src, want, 422263L, 704L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-09" {
  let src =
    #|-- Empty indices with an empty array
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [])
    #|    ]
    #|    (con (list integer) [])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list integer) []))
  corpus_expect_ok(src, want, 422263L, 704L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-10" {
  let src =
    #|-- Nonempty indices with an empty array fail
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [])
    #|    ]
    #|    (con (list integer) [0])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-11" {
  let src =
    #|-- Negative index fails
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [-1])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-12" {
  let src =
    #|-- Index equal to array length fails
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [5])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-13" {
  let src =
    #|-- Index greater than array length fails
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [6])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-14" {
  let src =
    #|-- Index beyond the machine integer range fails without wrapping
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [18446744073709551616])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-15" {
  let src =
    #|-- Negative index beyond the machine integer range fails
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [-18446744073709551616])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-16" {
  let src =
    #|-- An invalid index between valid lookups fails the whole call
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array integer) [10, 20, 30, 40, 50])
    #|    ]
    #|    (con (list integer) [0, 5, 1])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-19" {
  let src =
    #|-- Boolean elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array bool) [False, True])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list bool) [True, False, True]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-20" {
  let src =
    #|-- Bytestring elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array bytestring) [#00, #ff01])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list bytestring) [#ff01, #00, #ff01]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-21" {
  let src =
    #|-- String elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array string) ["alpha", "beta"])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list string) ["beta", "alpha", "beta"]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-22" {
  let src =
    #|-- Unit elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array unit) [(), ()])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list unit) [(), (), ()]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-23" {
  let src =
    #|-- Data elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array data) [Constr 1 [I 10], List [B #ff, I 20]])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list data) [List [B #ff, I 20], Constr 1 [I 10], List [B #ff, I 20]]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-24" {
  let src =
    #|-- List elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array (list integer)) [[10, 20], []])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list (list integer)) [[], [10, 20], []]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-25" {
  let src =
    #|-- Pair elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array (pair integer bool)) [(10, False), (20, True)])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list (pair integer bool)) [(20, True), (10, False), (20, True)]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/multiIndexArray/multiIndexArray-26" {
  let src =
    #|-- Nested array elements retain their values, order and duplicates
    #|(program 1.1.0
    #|  [
    #|    [ (force (builtin multiIndexArray))
    #|      (con (array (array integer)) [[10, 20], []])
    #|    ]
    #|    (con (list integer) [1, 0, 1])
    #|  ]
    #|)
  let want =
    #|(program 1.1.0 (con (list (array integer)) [[], [10, 20], []]))
  corpus_expect_ok(src, want, 459193L, 713L)
}

///|
test "upstream corpus: builtin/semantics/valueData/empty" {
  let src =
    #|(program 1.0.0
    #|  [(builtin valueData) (con value [])]
    #|)
  let want =
    #|(program 1.0.0 (con data (Map [])))
  corpus_expect_ok(src, want, 49100L, 402L)
}

///|
test "upstream corpus: builtin/semantics/valueData/multi-currency" {
  let src =
    #|(program 1.0.0
    #|  [(builtin valueData) (con value [(#aa, [(#aa, 1)]), (#bb, [(#bb, 2)])])]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con data (Map [(B #aa, Map [(B #aa, I 1)]), (B #bb, Map [(B #bb, I 2)])]))
    #|)
  corpus_expect_ok(src, want, 125418L, 446L)
}

///|
test "upstream corpus: builtin/semantics/valueData/multi-token" {
  let src =
    #|(program 1.0.0
    #|  [(builtin valueData) (con value [(#aa, [(#aa, 5), (#bb, 10)])])]
    #|)
  let want =
    #|(program 1.0.0 (con data (Map [(B #aa, Map [(B #aa, I 5), (B #bb, I 10)])])))
  corpus_expect_ok(src, want, 125418L, 446L)
}

///|
test "upstream corpus: builtin/semantics/valueData/negative-quantity" {
  let src =
    #|(program 1.0.0
    #|  [(builtin valueData) (con value [(#, [(#, -100)])])]
    #|)
  let want =
    #|(program 1.0.0 (con data (Map [(B #, Map [(B #, I -100)])])))
  corpus_expect_ok(src, want, 87259L, 424L)
}

///|
test "upstream corpus: builtin/semantics/valueData/roundtrip-from-value" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   [(builtin valueData)
    #|    (con value [(#aa, [(#bb, 100)])])
    #|   ]
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#bb, 100)])]))
  corpus_expect_ok(src, want, 763259L, 728L)
}

///|
test "upstream corpus: builtin/semantics/valueData/single-entry" {
  let src =
    #|(program 1.0.0
    #|  [(builtin valueData) (con value [(#, [(#, 1)])])]
    #|)
  let want =
    #|(program 1.0.0 (con data (Map [(B #, Map [(B #, I 1)])])))
  corpus_expect_ok(src, want, 87259L, 424L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/currency-key-too-long" {
  let src =
    #|-- Currency symbol with 33 bytes (> maxKeyLen)
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data
    #|      (Map
    #|        [ ( B #000000000000000000000000000000000000000000000000000000000000000000
    #|          , Map [(B #, I 1)]
    #|          )
    #|        ]
    #|      )
    #|    )
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-duplicate-currencies" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   (con data (Map [(B #aa, Map [(B #bb, I 100)]), (B #aa, Map [(B #cc, I 50)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-duplicate-currencies-cancel" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin unValueData)
    #|    (con data 
    #|      ( Map 
    #|        [ (B #aa, Map [(B #aa, I 123)])
    #|        , (B #bb, Map [(B #bb, I 2)])
    #|        , (B #aa, Map [(B #aa, I -80)])
    #|        , (B #cc, Map [(B #cc, I 2)])
    #|        , (B #aa, Map [(B #aa, I -43)])
    #|        ]
    #|      )
    #|    )
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-duplicate-currencies-merge" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin unValueData)
    #|    (con data 
    #|      ( Map 
    #|        [ (B #aa, Map [(B #aa, I 123)])
    #|        , (B #bb, Map [(B #bb, I 2)])
    #|        , (B #aa, Map [(B #aa, I 80)])
    #|        , (B #cc, Map [(B #cc, I 2)])
    #|        , (B #aa, Map [(B #aa, I 43)])
    #|        ]
    #|      )
    #|    )
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-duplicate-tokens" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   (con data (Map [(B #aa, Map [(B #bb, I 100), (B #bb, I 50)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-empty-tokens" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   (con data (Map [(B #aa, Map [])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-unordered-currencies" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   (con data (Map [(B #bb, Map [(B #aa, I 10)]), (B #aa, Map [(B #cc, I 20)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-unordered-tokens" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   (con data (Map [(B #aa, Map [(B #cc, I 100), (B #bb, I 50)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-zero-quantity" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   (con data (Map [(B #aa, Map [(B #bb, I 0), (B #cc, I 100)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/data-zero-sum" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData)
    #|   (con data (Map [(B #aa, Map [(B #bb, I 100), (B #bb, I -100)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/empty" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (Map []))]
    #|)
  let want =
    #|(program 1.0.0 (con value []))
  corpus_expect_ok(src, want, 177696L, 432L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/max-key-len" {
  let src =
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data
    #|      (Map
    #|        [ ( B #0000000000000000000000000000000000000000000000000000000000000000
    #|          , Map [(B #0000000000000000000000000000000000000000000000000000000000000000, I 1)]
    #|          )
    #|        ]
    #|      )
    #|    )
    #|  ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    value
    #|    [ ( #0000000000000000000000000000000000000000000000000000000000000000
    #|    , [ ( #0000000000000000000000000000000000000000000000000000000000000000
    #|      , 1 ) ] ) ]
    #|  )
    #|)
  corpus_expect_ok(src, want, 692100L, 504L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/multi-currency" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (Map [(B #aa, Map [(B #aa, I 1)]), (B #bb, Map [(B #bb, I 2)])]))]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, 1)]), (#bb, [(#bb, 2)])]))
  corpus_expect_ok(src, want, 1206536L, 576L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/multi-token" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (Map [(B #aa, Map [(B #aa, I 5), (B #bb, I 10)])]))]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, 5), (#bb, 10)])]))
  corpus_expect_ok(src, want, 949314L, 540L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/negative-quantity" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (Map [(B #, Map [(B #, I -100)])]))]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, -100)])]))
  corpus_expect_ok(src, want, 692100L, 504L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-bytestring-currency" {
  let src =
    #|-- Currency symbol key is I instead of B
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data (Map [(I 1, Map [(B #, I 1)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-bytestring-token" {
  let src =
    #|-- Token name key is I instead of B
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data (Map [(B #, Map [(I 1, I 1)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-integer-quantity" {
  let src =
    #|-- Quantity is B instead of I
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data (Map [(B #, Map [(B #, B #ff)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-map-bytes" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (B #ff))]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-map-constr" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (Constr 0 []))]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-map-integer" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (I 42))]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-map-list" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (List []))]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/non-map-tokens" {
  let src =
    #|-- Inner value should be Map but is I
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data (Map [(B #, I 1)]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/quantity-overflow" {
  let src =
    #|-- Quantity > 2^127-1
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data (Map [(B #, Map [(B #, I 170141183460469231731687303715884105728)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/quantity-underflow" {
  let src =
    #|-- Quantity < -2^127
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data (Map [(B #, Map [(B #, I -170141183460469231731687303715884105729)])]))
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unValueData/roundtrip-from-data" {
  let src =
    #|(program 1.0.0
    #|  [(builtin valueData)
    #|   [(builtin unValueData)
    #|    (con data (Map [(B #aa, Map [(B #bb, I 100)])]))
    #|   ]
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con data (Map [(B #aa, Map [(B #bb, I 100)])])))
  corpus_expect_ok(src, want, 763259L, 728L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/single-entry" {
  let src =
    #|(program 1.0.0
    #|  [(builtin unValueData) (con data (Map [(B #, Map [(B #, I 1)])]))]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, 1)])]))
  corpus_expect_ok(src, want, 692100L, 504L)
}

///|
test "upstream corpus: builtin/semantics/unValueData/token-key-too-long" {
  let src =
    #|-- Token name with 33 bytes (> maxKeyLen)
    #|(program 1.0.0
    #|  [
    #|    (builtin unValueData)
    #|    (con data
    #|      (Map
    #|        [ ( B #
    #|          , Map [(B #000000000000000000000000000000000000000000000000000000000000000000, I 1)]
    #|          )
    #|        ]
    #|      )
    #|    )
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/key-too-long-1" {
  let src =
    #|-- A key larger than 32-bit, which is not allowed
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa)
    #|    (con bytestring #)
    #|    (con integer 1)
    #|    (con value [])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/key-too-long-2" {
  let src =
    #|-- A key larger than 32-bit, which is not allowed
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa)
    #|    (con integer 1)
    #|    (con value [])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/long-key-zero-1" {
  let src =
    #|-- A key larger than 32-bit, which is only allowed when inserting 0 value
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa)
    #|    (con bytestring #)
    #|    (con integer 0)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, 1)])]))
  corpus_expect_ok(src, want, 595455L, 1101L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/long-key-zero-2" {
  let src =
    #|-- A key larger than 32-bit, which is only allowed when inserting 0 value
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa)
    #|    (con integer 0)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, 1)])]))
  corpus_expect_ok(src, want, 595455L, 1101L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/multi-ccy-empty" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #00)
    #|    (con bytestring #00)
    #|    (con integer 1)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, 1)]), (#00, [(#00, 1)])]))
  corpus_expect_ok(src, want, 595455L, 1101L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/multi-ccy-nonempty" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #aa)
    #|    (con bytestring #aa)
    #|    (con integer 5)
    #|    (con value [(#aa, [(#aa, 1)]), (#bb, [(#aa, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, 5)]), (#bb, [(#aa, 1)])]))
  corpus_expect_ok(src, want, 625712L, 1128L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/multi-token" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #aa)
    #|    (con bytestring #bb)
    #|    (con integer 10)
    #|    (con value [(#aa, [(#aa, 5), (#bb, 15), (#cc, 20)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, 5), (#bb, 10), (#cc, 20)])]))
  corpus_expect_ok(src, want, 625712L, 1128L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/negative-empty" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer -1)
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, -1)])]))
  corpus_expect_ok(src, want, 534941L, 1047L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/no-overflow" {
  let src =
    #|-- Inserts 2^17 - 1, which is the maximum allowed value for a token
    #|(program 1.0.0
    #|  [
    #|    (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer 170141183460469231731687303715884105727)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#, [(#, 170141183460469231731687303715884105727)])])
    #|)
  corpus_expect_ok(src, want, 595455L, 1101L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/no-underflow" {
  let src =
    #|-- Inserts -2^127, which is the minimum allowed value of a token
    #|(program 1.0.0
    #|  [
    #|    (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer -170141183460469231731687303715884105728)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#, [(#, -170141183460469231731687303715884105728)])])
    #|)
  corpus_expect_ok(src, want, 595455L, 1101L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/overflow" {
  let src =
    #|-- Inserts 2^127, which exceeds the maximum value of a token
    #|(program 1.0.0
    #|  [
    #|    (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer 170141183460469231731687303715884105728)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/positive-empty" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer 1)
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, 1)])]))
  corpus_expect_ok(src, want, 534941L, 1047L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/positive-nonempty" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer 1)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, 1)])]))
  corpus_expect_ok(src, want, 595455L, 1101L)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/underflow" {
  let src =
    #|-- Inserts -2^127 - 1, which exceeds the minimum allowed value of a token
    #|(program 1.0.0
    #|  [
    #|    (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer -170141183460469231731687303715884105729)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/insertCoin/zero-positive" {
  let src =
    #|(program 1.0.0
    #|  [
    #|    (builtin insertCoin)
    #|    (con bytestring #)
    #|    (con bytestring #)
    #|    (con integer 0)
    #|    (con value [(#, [(#, 1)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value []))
  corpus_expect_ok(src, want, 595455L, 1101L)
}

///|
test "upstream corpus: builtin/semantics/unionValue/cancel-01" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#, [(#, 100000)])])
    #|    (con value [(#, [(#, -100000)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value []))
  corpus_expect_ok(src, want, 537207L, 684L)
}

///|
test "upstream corpus: builtin/semantics/unionValue/cancel-02" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#, [(#, -100000)])])
    #|    (con value [(#, [(#, 100000)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value []))
  corpus_expect_ok(src, want, 537207L, 684L)
}

///|
test "upstream corpus: builtin/semantics/unionValue/combine" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#, [(#, 100000)])])
    #|    (con value [(#, [(#, 100000)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#, [(#, 200000)])]))
  corpus_expect_ok(src, want, 537207L, 684L)
}

///|
test "upstream corpus: builtin/semantics/unionValue/no-overflow" {
  let src =
    #|-- This adds up to 2^127 - 1, the maximum allowed value for a single token
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#aa, [(#aa, 170141183460469231731687303715884105726)])])
    #|    (con value [(#aa, [(#aa, 1)])])
    #|  ]
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#aa, [(#aa, 170141183460469231731687303715884105727)])])
    #|)
  corpus_expect_ok(src, want, 537207L, 684L)
}

///|
test "upstream corpus: builtin/semantics/unionValue/no-underflow" {
  let src =
    #|-- This adds up to -2^-127, which is the minimum allowed value for a single
    #|-- token
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#aa, [(#aa, -170141183460469231731687303715884105727)])])
    #|    (con value [(#aa, [(#aa, -1)])])
    #|  ]
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#aa, [(#aa, -170141183460469231731687303715884105728)])])
    #|)
  corpus_expect_ok(src, want, 537207L, 684L)
}

///|
test "upstream corpus: builtin/semantics/unionValue/overflow" {
  let src =
    #|-- This would add up to 2^127, which is over the allowed maximum value of a
    #|-- token
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#aa, [(#aa, 170141183460469231731687303715884105727)])])
    #|    (con value [(#aa, [(#aa, 1)])])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unionValue/underflow" {
  let src =
    #|-- This would add up to (-2^-127 - 1), which is less than the allowed minimum value of a
    #|-- token
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#aa, [(#aa, -170141183460469231731687303715884105728)])])
    #|    (con value [(#aa, [(#aa, -1)])])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/unionValue/unitl" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [])
    #|    (con value [(#aa, [(#aa, 100000)]), (#bb, [(#aa, 125)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, 100000)]), (#bb, [(#aa, 125)])]))
  corpus_expect_ok(src, want, 537204L, 684L)
}

///|
test "upstream corpus: builtin/semantics/unionValue/unitr" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin unionValue)
    #|    (con value [(#aa, [(#aa, 100000)]), (#bb, [(#aa, 125)])])
    #|    (con value [])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, 100000)]), (#bb, [(#aa, 125)])]))
  corpus_expect_ok(src, want, 537204L, 684L)
}

///|
test "upstream corpus: builtin/semantics/scaleValue/by-neg" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin scaleValue)
    #|    (con integer -2)
    #|    (con value [(#aa, [(#aa, 5), (#bb, -15), (#cc, 20)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, -10), (#bb, 30), (#cc, -40)])]))
  corpus_expect_ok(src, want, 1230793L, 701L)
}

///|
test "upstream corpus: builtin/semantics/scaleValue/by-pos" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin scaleValue)
    #|    (con integer 2)
    #|    (con value [(#aa, [(#aa, 5), (#bb, -15), (#cc, 20)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value [(#aa, [(#aa, 10), (#bb, -30), (#cc, 40)])]))
  corpus_expect_ok(src, want, 1230793L, 701L)
}

///|
test "upstream corpus: builtin/semantics/scaleValue/by-zero" {
  let src =
    #|(program 1.0.0
    #|  [ (builtin scaleValue)
    #|    (con integer 0)
    #|    (con value [(#aa, [(#aa, 5), (#bb, -15), (#cc, 20)])])
    #|  ]
    #|)
  let want =
    #|(program 1.0.0 (con value []))
  corpus_expect_ok(src, want, 1230793L, 701L)
}

///|
test "upstream corpus: builtin/semantics/scaleValue/no-overflow" {
  let src =
    #|-- Computes (2^127) - 2, which stays under the maximum allowed value (2^127 - 1)
    #|(program 1.0.0
    #|  [ (builtin scaleValue)
    #|    (con integer 2)
    #|    (con value [(#aa, [(#aa, 85070591730234615865843651857942052863)])])
    #|  ]
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#aa, [(#aa, 170141183460469231731687303715884105726)])])
    #|)
  corpus_expect_ok(src, want, 464331L, 643L)
}

///|
test "upstream corpus: builtin/semantics/scaleValue/no-underflow" {
  let src =
    #|-- This computes -(2^127), which is the minimum allowed value
    #|(program 1.0.0
    #|  [ (builtin scaleValue)
    #|    (con integer 2)
    #|    (con value [(#aa, [(#aa, -85070591730234615865843651857942052864)])])
    #|  ]
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#aa, [(#aa, -170141183460469231731687303715884105728)])])
    #|)
  corpus_expect_ok(src, want, 464331L, 643L)
}

///|
test "upstream corpus: builtin/semantics/scaleValue/overflow" {
  let src =
    #|-- Performs 2 * 2^126 = 2^127 which exceeds the maximum allowed value (2^127 - 1)
    #|(program 1.0.0
    #|  [ (builtin scaleValue)
    #|    (con integer 2)
    #|    (con value [(#aa, [(#aa, 85070591730234615865843651857942052864)])])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/scaleValue/underflow" {
  let src =
    #|-- Computes -(2^127) - 2, which exceeds the minimum allowed vallue of -(2^127)
    #|(program 1.0.0
    #|  [ (builtin scaleValue)
    #|    (con integer 2)
    #|    (con value [(#aa, [(#aa, -85070591730234615865843651857942052865)])])
    #|  ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/divideInteger/divideInteger-01" {
  let src =
    #|(program 1.0.0 [ [ (builtin divideInteger) (con integer 1) ] (con integer 2) ])
  let want =
    #|(program 1.0.0 (con integer 0))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/divideInteger/divideInteger-neg-neg" {
  let src =
    #|(program 1.0.0 [(builtin divideInteger) (con integer -503) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer 0))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/divideInteger/divideInteger-neg-pos" {
  let src =
    #|(program 1.0.0 [(builtin divideInteger) (con integer -503) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer -1))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/divideInteger/divideInteger-pos-neg" {
  let src =
    #|(program 1.0.0 [(builtin divideInteger) (con integer 503) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer -1))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/divideInteger/divideInteger-pos-pos" {
  let src =
    #|(program 1.0.0 [(builtin divideInteger) (con integer 503) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer 0))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/divideInteger/divideInteger-zero" {
  let src =
    #|(program 1.0.0 [(builtin divideInteger) (con integer 1) (con integer 0)])
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/modInteger/modInteger-01" {
  let src =
    #|(program 1.0.0 [ [ (builtin modInteger) (con integer 2) ] (con integer 3) ])
  let want =
    #|(program 1.0.0 (con integer 2))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/modInteger/modInteger-neg-neg" {
  let src =
    #|(program 1.0.0 [(builtin modInteger) (con integer -503) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer -503))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/modInteger/modInteger-neg-pos" {
  let src =
    #|(program 1.0.0 [(builtin modInteger) (con integer -503) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer 1777777274))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/modInteger/modInteger-pos-neg" {
  let src =
    #|(program 1.0.0 [(builtin modInteger) (con integer 503) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer -1777777274))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/modInteger/modInteger-pos-pos" {
  let src =
    #|(program 1.0.0 [(builtin modInteger) (con integer 503) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer 503))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/modInteger/modInteger-zero" {
  let src =
    #|(program 1.0.0 [(builtin modInteger) (con integer 1) (con integer 0)])
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/quotientInteger/quotientInteger-01" {
  let src =
    #|(program 1.0.0 [ [ (builtin quotientInteger) (con integer 1) ] (con integer 2) ])
  let want =
    #|(program 1.0.0 (con integer 0))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/quotientInteger/quotientInteger-neg-neg" {
  let src =
    #|(program 1.0.0 [(builtin quotientInteger) (con integer -503783783785265728700234277) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer 283378378503190012))
  corpus_expect_ok(src, want, 215288L, 601L)
}

///|
test "upstream corpus: builtin/semantics/quotientInteger/quotientInteger-neg-pos" {
  let src =
    #|(program 1.0.0 [(builtin quotientInteger) (con integer -503783783785265728700234277) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer -283378378503190012))
  corpus_expect_ok(src, want, 215288L, 601L)
}

///|
test "upstream corpus: builtin/semantics/quotientInteger/quotientInteger-pos-neg" {
  let src =
    #|(program 1.0.0 [(builtin quotientInteger) (con integer 503783783785265728700234277) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer -283378378503190012))
  corpus_expect_ok(src, want, 215288L, 601L)
}

///|
test "upstream corpus: builtin/semantics/quotientInteger/quotientInteger-pos-pos" {
  let src =
    #|(program 1.0.0 [(builtin quotientInteger) (con integer 503783783785265728700234277) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer 283378378503190012))
  corpus_expect_ok(src, want, 215288L, 601L)
}

///|
test "upstream corpus: builtin/semantics/quotientInteger/quotientInteger-zero" {
  let src =
    #|(program 1.0.0 [(builtin quotientInteger) (con integer 1) (con integer 0)])
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/remainderInteger/remainderInteger-01" {
  let src =
    #|(program 1.0.0 [ [ (builtin remainderInteger) (con integer 1) ] (con integer 2) ])
  let want =
    #|(program 1.0.0 (con integer 1))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/remainderInteger/remainderInteger-neg-neg" {
  let src =
    #|(program 1.0.0 [(builtin remainderInteger) (con integer -503) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer -503))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/remainderInteger/remainderInteger-neg-pos" {
  let src =
    #|(program 1.0.0 [(builtin remainderInteger) (con integer -503) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer -503))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/remainderInteger/remainderInteger-pos-neg" {
  let src =
    #|(program 1.0.0 [(builtin remainderInteger) (con integer 503) (con integer -1777777777)])
  let want =
    #|(program 1.0.0 (con integer 503))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/remainderInteger/remainderInteger-pos-pos" {
  let src =
    #|(program 1.0.0 [(builtin remainderInteger) (con integer 503) (con integer 1777777777)])
  let want =
    #|(program 1.0.0 (con integer 503))
  corpus_expect_ok(src, want, 212441L, 601L)
}

///|
test "upstream corpus: builtin/semantics/remainderInteger/remainderInteger-zero" {
  let src =
    #|(program 1.0.0 [(builtin remainderInteger) (con integer 1) (con integer 0)])
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/equalsByteString/equalsByteString" {
  let src =
    #|(program 1.0.0 [ [ (builtin equalsByteString) (con bytestring #00ffaa) ] (con bytestring #00ffaa) ])
  let want =
    #|(program 1.0.0 (con bool True))
  corpus_expect_ok(src, want, 108930L, 601L)
}

///|
test "upstream corpus: builtin/semantics/equalsByteString/equalsByteString-01" {
  let src =
    #|(program 1.0.0
    #|    [(builtin lengthOfByteString) (con bytestring #54686543616B654973414C6965)]
    #|)
  let want =
    #|(program 1.0.0 (con integer 13))
  corpus_expect_ok(src, want, 70200L, 410L)
}

///|
test "upstream corpus: builtin/semantics/equalsByteString/equalsByteString-02" {
  let src =
    #|(program 1.0.0
    #|    [(builtin equalsByteString) (con bytestring #54686543616B654973414C6965) (con bytestring #54686543616B65497341506965)]
    #|)
  let want =
    #|(program 1.0.0 (con bool False))
  corpus_expect_ok(src, want, 109005L, 601L)
}

///|
test "upstream corpus: builtin/semantics/equalsString/equalsString-01" {
  let src =
    #|(program 1.0.0 [ [ (builtin equalsString) (con string "Ola")] (con string " mundo!") ])
  let want =
    #|(program 1.0.0 (con bool False))
  corpus_expect_ok(src, want, 119284L, 601L)
}

///|
test "upstream corpus: builtin/semantics/equalsString/equalsString-02" {
  let src =
    #|(program 1.0.0 [ [ (builtin equalsString) (con string "Ola")] (con string "Ola") ])
  let want =
    #|(program 1.0.0 (con bool True))
  corpus_expect_ok(src, want, 81100L, 601L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-01" {
  let src =
    #|(program 1.0.0 [ [ (builtin shiftByteString) (con bytestring #) ] (con integer 3) ])
  let want =
    #|(program 1.0.0 (con bytestring #))
  corpus_expect_ok(src, want, 247561L, 601L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-02" {
  let src =
    #|(program 1.0.0 [ [ (builtin shiftByteString) (con bytestring #) ] (con integer -3) ])
  let want =
    #|(program 1.0.0 (con bytestring #))
  corpus_expect_ok(src, want, 247561L, 601L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-03" {
  let src =
    #|(program 1.0.0 [ [ (builtin shiftByteString) (con bytestring #ebfc) ] (con integer 5) ])
  let want =
    #|(program 1.0.0 (con bytestring #7f80))
  corpus_expect_ok(src, want, 247561L, 601L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-04" {
  let src =
    #|(program 1.0.0 [ [ (builtin shiftByteString) (con bytestring #ebfc) ] (con integer -5) ])
  let want =
    #|(program 1.0.0 (con bytestring #075f))
  corpus_expect_ok(src, want, 247561L, 601L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-05" {
  let src =
    #|(program 1.0.0 [ [ (builtin shiftByteString) (con bytestring #ebfc) ] (con integer 16) ])
  let want =
    #|(program 1.0.0 (con bytestring #0000))
  corpus_expect_ok(src, want, 247561L, 601L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-06" {
  let src =
    #|(program 1.0.0 [ [ (builtin shiftByteString) (con bytestring #ebfc) ] (con integer -16) ])
  let want =
    #|(program 1.0.0 (con bytestring #0000))
  corpus_expect_ok(src, want, 247561L, 601L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-07" {
  let src =
    #|-- Shift by 0: the result should be the same as the input.
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 0)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0
    #|  )
    #|)
  corpus_expect_ok(src, want, 292271L, 606L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-08" {
  let src =
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 23)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #6b42c2401dcee02d9d85ce5eb341f6e0673a15d84cabb09f220a8102b3ce9fb0d233d92e63ac51d8000000
    #|  )
    #|)
  corpus_expect_ok(src, want, 292271L, 606L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-09" {
  let src =
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -23)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #0000006785e1ad0b0900773b80b67617397acd07db819ce8576132aec27c882a040acf3a7ec348cf64b98e
    #|  )
    #|)
  corpus_expect_ok(src, want, 292271L, 606L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-10" {
  let src =
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 1000000)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #00000000000000000000000000000000000000000000000000000000000000000000000000000000000000
    #|  )
    #|)
  corpus_expect_ok(src, want, 292271L, 606L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-11" {
  let src =
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -1000000)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #00000000000000000000000000000000000000000000000000000000000000000000000000000000000000
    #|  )
    #|)
  corpus_expect_ok(src, want, 292271L, 606L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-12" {
  let src =
    #|-- Shift by maxBound :: Int64
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 9223372036854775807)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #00000000000000000000000000000000000000000000000000000000000000000000000000000000000000
    #|  )
    #|)
  corpus_expect_ok(src, want, 292271L, 606L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-13" {
  let src =
    #|-- Shift by (maxBound :: Int64) + 1
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 9223372036854775808)
    #| ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-14" {
  let src =
    #|-- Shift by minBound :: Int64
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -9223372036854775808)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #00000000000000000000000000000000000000000000000000000000000000000000000000000000000000
    #|  )
    #|)
  corpus_expect_ok(src, want, 292271L, 606L)
}

///|
test "upstream corpus: builtin/semantics/shiftByteString/case-15" {
  let src =
    #|-- Shift by (minBound :: Int64) - 1
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin shiftByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -9223372036854775809)
    #| ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-01" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #) ] (con integer 3) ])
  let want =
    #|(program 1.0.0 (con bytestring #))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-02" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #) ] (con integer -1) ])
  let want =
    #|(program 1.0.0 (con bytestring #))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-03" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #ebfc) ] (con integer 5) ])
  let want =
    #|(program 1.0.0 (con bytestring #7f9d))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-04" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #ebfc) ] (con integer -5) ])
  let want =
    #|(program 1.0.0 (con bytestring #e75f))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-05" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #ebfc) ] (con integer 16) ])
  let want =
    #|(program 1.0.0 (con bytestring #ebfc))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-06" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #ebfc) ] (con integer -16) ])
  let want =
    #|(program 1.0.0 (con bytestring #ebfc))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-07" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #ebfc) ] (con integer 21) ])
  let want =
    #|(program 1.0.0 (con bytestring #7f9d))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-08" {
  let src =
    #|(program 1.0.0 [ [ (builtin rotateByteString) (con bytestring #ebfc) ] (con integer -21) ])
  let want =
    #|(program 1.0.0 (con bytestring #e75f))
  corpus_expect_ok(src, want, 248291L, 601L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-09" {
  let src =
    #|-- Rotate by 0: the result should be the same as the input.
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 0)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-10" {
  let src =
    #|-- Rotate by 1000 times the bit length: the result should be the same as the input.
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 344000)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-11" {
  let src =
    #|-- Rotate by -10000 times the bit length: the result should be the same as the input.
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -3440000)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-12" {
  let src =
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 23)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #6b42c2401dcee02d9d85ce5eb341f6e0673a15d84cabb09f220a8102b3ce9fb0d233d92e63ac51d819e178
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-13" {
  let src =
    #|-- Rotate by (1000 times the bit length) + 23
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 344023)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #6b42c2401dcee02d9d85ce5eb341f6e0673a15d84cabb09f220a8102b3ce9fb0d233d92e63ac51d819e178
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-14" {
  let src =
    #|-- Rotate by (-10000 times the bit length) + 23
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -3439977)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #6b42c2401dcee02d9d85ce5eb341f6e0673a15d84cabb09f220a8102b3ce9fb0d233d92e63ac51d819e178
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-15" {
  let src =
    #|-- Rotate by maxBound :: Int64
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 9223372036854775807)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #41f6e0673a15d84cabb09f220a8102b3ce9fb0d233d92e63ac51d819e1786b42c2401dcee02d9d85ce5eb3
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-16" {
  let src =
    #|-- Rotate by (maxBound :: Int64)+1
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer 9223372036854775808)
    #| ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-17" {
  let src =
    #|-- Rotate by minBound :: Int64
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -9223372036854775808)
    #| ]
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    bytestring
    #|    #44150205679d3f61a467b25cc758a3b033c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e
    #|  )
    #|)
  corpus_expect_ok(src, want, 292356L, 606L)
}

///|
test "upstream corpus: builtin/semantics/rotateByteString/case-18" {
  let src =
    #|-- Rotate by (minBound :: Int64) - 1
    #|(program 1.0.0
    #| [
    #|  [
    #|   (builtin rotateByteString)
    #|   (con bytestring #33c2f0d68584803b9dc05b3b0b9cbd6683edc0ce742bb09957613e44150205679d3f61a467b25cc758a3b0)
    #|  ]
    #| (con integer -9223372036854775809)
    #| ]
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/semantics/appendString" {
  let src =
    #|(program 1.0.0 [ [ (builtin appendString) (con string "Ola")] (con string " mundo!") ])
  let want =
    #|(program 1.0.0 (con string "Ola mundo!"))
  corpus_expect_ok(src, want, 141057L, 605L)
}

///|
test "upstream corpus: builtin/semantics/encodeUtf8" {
  let src =
    #|(program 1.0.0 [(builtin encodeUtf8) (con string "Ola")])
  let want =
    #|(program 1.0.0 (con bytestring #4f6c61))
  corpus_expect_ok(src, want, 49100L, 404L)
}

///|
test "upstream corpus: term/constant-case/data/data-01" {
  let src =
    #|-- case on Data.Constr with no fields
    #|(program 1.2.0
    #|  (case
    #|    (con data (Constr 0 []))
    #|    (lam fields (con integer 42))
    #|  )
    #|)
  let want =
    #|(program 1.2.0 (con integer 42))
  corpus_expect_ok(src, want, 64100L, 500L)
}

///|
test "upstream corpus: term/constant-case/data/data-02" {
  let src =
    #|-- select the second Data.Constr branch and pass its fields to the handler
    #|(program 1.2.0
    #|  (case
    #|    (con data (Constr 1 [I 42, B #abcd, List [I 7]]))
    #|    (lam fields (con integer 0))
    #|    (lam fields fields)
    #|  )
    #|)
  let want =
    #|(program 1.2.0 (con (list data) [I 42, B #abcd, List [I 7]]))
  corpus_expect_ok(src, want, 64100L, 500L)
}

///|
test "upstream corpus: term/constant-case/data/data-03" {
  let src =
    #|-- Data.Constr tag is out of bounds
    #|(program 1.2.0
    #|  (case
    #|    (con data (Constr 2 []))
    #|    (lam fields fields)
    #|    (lam fields fields)
    #|  )
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: term/constant-case/data/data-04" {
  let src =
    #|-- the selected handler must accept the Data.Constr fields
    #|(program 1.2.0
    #|  (case
    #|    (con data (Constr 0 []))
    #|    (con integer 42)
    #|  )
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: term/constant-case/data/data-05" {
  let src =
    #|-- case on Data only supports Data.Constr values
    #|(program 1.2.0
    #|  (case
    #|    (con data (I 42))
    #|    (lam fields fields)
    #|  )
    #|)
  corpus_expect_eval_failure(src)
}

///|
test "upstream corpus: builtin/parser/value/currencyID-too-long-1" {
  let src =
    #|-- Reject a currency ID that is too long.
    #|(program 1.0.0
    #|  (con value
    #|    [ (#aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa,
    #|        [ (#11, 123)
    #|        , (#22, 456)
    #|        ]
    #|      )
    #|    , (#bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb,
    #|        [ (#0011, 12345)
    #|        , (#0022, 45678)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/currencyID-too-long-2" {
  let src =
    #|-- Reject a currency ID that is too long: note that the currencies are in the wrong order here.
    #|(program 1.0.0
    #|  (con value
    #|    [ (#bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb,
    #|        [ (#0011, 12345)
    #|        , (#0022, 45678)
    #|        ]
    #|      )
    #|    , (#aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa,
    #|        [ (#11, 123)
    #|        , (#22, 456)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/currencyIDs-unordered" {
  let src =
    #|(program 1.0.0
    #|  (con value
    #|    [ (#88,     [ (#aa, 123), (#bb, 456)])
    #|    , (#9999  , [ (#aa, 123)])
    #|    , (#123456, [ (#bb, 456)])  -- lexicograpically this precedes #88
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/duplicate-currencyIDs" {
  let src =
    #|(program 1.0.0
    #|  (con value
    #|    [ (#,
    #|        [ (#00, 123)
    #|        , (#01, 456)
    #|        ]
    #|      )
    #|    , (#1234,
    #|        [ (#00, 123)
    #|        , (#01, 456)
    #|        ]
    #|      )
    #|    , (#1234,
    #|        [ (#02, 789)
    #|        , (#03, 012)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/duplicate-tokenIDs" {
  let src =
    #|(program 1.0.0
    #|  (con value
    #|    [ (#,
    #|        [ (#, 123)
    #|        , (#, 456)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/empty-tokens" {
  let src =
    #|(program 1.0.0 (con value [ (#, [])]))
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/empty-value" {
  let src =
    #|(program 1.0.0 (con value []))
  let want =
    #|(program 1.0.0 (con value []))
  corpus_expect_ok(src, want, 16100L, 200L)
}

///|
test "upstream corpus: builtin/parser/value/ill-formed" {
  let src =
    #|(program 1.0.0 (con value [("CURRENCY", [("TOKEN", 123)])]))
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/max-currencyID-length" {
  let src =
    #|(program 1.0.0
    #|  (con value
    #|    [ (#aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa,
    #|        [ (#, 123)
    #|        , (#00, 456)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    value
    #|    [ ( #aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
    #|    , [(#, 123), (#00, 456)] ) ]
    #|  )
    #|)
  corpus_expect_ok(src, want, 16100L, 200L)
}

///|
test "upstream corpus: builtin/parser/value/max-tokenID-length" {
  let src =
    #|(program 1.0.0
    #|  (con value
    #|    [ (#,
    #|        [ (#1234, 456)
    #|        , (#aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, 123)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con
    #|    value
    #|    [ ( #
    #|    , [ (#1234, 456)
    #|      , ( #aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
    #|      , 123 ) ] ) ]
    #|  )
    #|)
  corpus_expect_ok(src, want, 16100L, 200L)
}

///|
test "upstream corpus: builtin/parser/value/no-overflow" {
  let src =
    #|(program 1.0.0
    #|  (con value [ (#, [ (# , 170141183460469231731687303715884105727)]) ])
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#, [(#, 170141183460469231731687303715884105727)])])
    #|)
  corpus_expect_ok(src, want, 16100L, 200L)
}

///|
test "upstream corpus: builtin/parser/value/no-underflow" {
  let src =
    #|(program 1.0.0
    #|  (con value [ (#, [ (# , -170141183460469231731687303715884105728)]) ])
    #|)
  let want =
    #|(program
    #|  1.0.0 (con value [(#, [(#, -170141183460469231731687303715884105728)])])
    #|)
  corpus_expect_ok(src, want, 16100L, 200L)
}

///|
test "upstream corpus: builtin/parser/value/overflow" {
  let src =
    #|(program 1.0.0
    #|  (con value [ (#, [ (# , 170141183460469231731687303715884105728)]) ])
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/tokenID-too-long-1" {
  let src =
    #|-- Reject a token ID that is too long.
    #|(program 1.0.0
    #|  (con value
    #|    [ (#,
    #|        [ (#, 456)
    #|        , (#aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, 123)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/tokenID-too-long-2" {
  let src =
    #|-- Reject a token ID that is too long: note that the tokens are in the wrong order here.
    #|(program 1.0.0
    #|  (con value
    #|    [ (#,
    #|        [ (#aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, 123)
    #|        , (#, 456)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/tokenIDs-unordered" {
  let src =
    #|(program 1.0.0
    #|  (con value
    #|    [ (#123456, [ (#bb, 456)])
    #|    , (#88,     [ (#88, 2), (#9999, 5), (#123456, 100)])
    #|    -- Lexicograpically, #123456 precedes #88, so the currencies
    #|    -- are in the correct order but the tokens aren't.
    #|    , (#9999  , [ (#aa, 123)])
    #|    ]
    #|  )
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/underflow" {
  let src =
    #|(program 1.0.0
    #|  (con value [ (#, [ (# , -170141183460469231731687303715884105729)]) ])
    #|)
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: builtin/parser/value/value-ok-1" {
  let src =
    #|(program 1.0.0
    #|  (con value
    #|    [ (#,
    #|        [ (#  , 123)
    #|        , (#bb, 50000)
    #|        ]
    #|      )
    #|    , (#ffff,
    #|        [ (#aa, -10)
    #|        , (#bb, 20)
    #|        ]
    #|      )
    #|    ]
    #|  )
    #|)
  let want =
    #|(program
    #|  1.0.0
    #|  (con value [(#, [(#, 123), (#bb, 50000)]), (#ffff, [(#aa, -10), (#bb, 20)])])
    #|)
  corpus_expect_ok(src, want, 16100L, 200L)
}

///|
test "upstream corpus: builtin/parser/value/zero-asset" {
  let src =
    #|(program 1.0.0 (con value [(#, [(#, 0), (#aa, 1)])]))
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: term/free-vars/constr-free-var" {
  let src =
    #|(program 1.1.0 (constr 0 x))
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: term/free-vars/unused-free-var" {
  let src =
    #|(program 1.0.0 (lam x y))
  corpus_expect_parse_error(src)
}

///|
test "upstream corpus: term/free-vars/var" {
  let src =
    #|(program 1.0.0 x)
  corpus_expect_parse_error(src)
}

