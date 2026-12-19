///|
/// Whitebox tests for `BuiltinVariant`, the string size measures, and the FLAT
/// decoder rules that the upstream corpus requires.

///|
fn variant_budget(src : String, cm : CostModel) -> ExBudget raise {
  let prog = match parse_uplc_program(src) {
    Ok(p) => p
    Err(e) => fail("parse error: " + e)
  }
  match eval_program(prog, budget=ExBudget::unlimited(), cost_model=cm, restricting=false) {
    Ok(r) => r.budget_spent
    Err(_) => fail("evaluation failed")
  }
}

///|
test "variant C is the default and keeps its budgets" {
  // These four budgets were recorded on commit 80615d23, before the variant
  // field existed.
  let c = CostModel::default()
  assert_true(c.builtin_variant is VariantC)
  assert_eq(c.language_view_tag(), "PlutusV3-Conway-v1")
  assert_eq(
    variant_budget(
      "(program 1.0.0 [(builtin divideInteger) (con integer 503) (con integer 13)])",
      c,
    ),
    ExBudget::new(212030L, 601L),
  )
  assert_eq(
    variant_budget(
      "(program 1.0.0 [ [ (builtin appendString) (con string \"Ola\")] (con string \" mundo!\") ])",
      c,
    ),
    ExBudget::new(680670L, 614L),
  )
  assert_eq(
    variant_budget(
      "(program 1.0.0 [(builtin encodeUtf8) (con string \"Ola\")])",
      c,
    ),
    ExBudget::new(177863L, 410L),
  )
}

///|
test "variant G changes the five CPU models and the string measure" {
  let g = CostModel::upstream_testing()
  assert_true(g.builtin_variant is VariantG)
  assert_true(g.language_view_tag() != CostModel::default().language_view_tag())
  assert_eq(
    variant_budget(
      "(program 1.0.0 [(builtin divideInteger) (con integer 503) (con integer 13)])",
      g,
    ),
    ExBudget::new(212441L, 601L),
  )
  // "Ola" has 3 UTF-8 bytes and " mundo!" has 7: sizes 0 and 1 in variant G.
  assert_eq(
    variant_budget(
      "(program 1.0.0 [ [ (builtin appendString) (con string \"Ola\")] (con string \" mundo!\") ])",
      g,
    ),
    ExBudget::new(141057L, 605L),
  )
  assert_eq(
    variant_budget(
      "(program 1.0.0 [(builtin encodeUtf8) (con string \"Ola\")])",
      g,
    ),
    ExBudget::new(49100L, 404L),
  )
}

///|
test "string size: characters in variant C, UTF-8 bytes / 4 in variant G" {
  // U+00E9 is 1 character and 2 UTF-8 bytes. U+1F600 is 1 character, 2 UTF-16
  // code units and 4 UTF-8 bytes.
  let s = "\u{e9}\u{1f600}abc"
  assert_eq(string_char_count(s), 5L)
  assert_eq(string_ex_mem(s), 9L)
  assert_eq(arg_str_mem(VariantC, Con(Constant::String(s))), 5L)
  assert_eq(arg_str_mem(VariantG, Con(Constant::String(s))), 2L)
  assert_eq(string_char_count(""), 0L)
}

///|
test "above_and_below_diagonal evaluates the quadratic at (max, min)" {
  let m = AboveBelowDiagonal(85848L, 123203L, 1716L, 7305L, 57L, 960L, -900L)
  assert_eq(m.eval(1L, 3L), m.eval(3L, 1L))
  // 123203 + 1716*3 + 7305*1 + 57*9 + 960*3 - 900*1
  assert_eq(m.eval(3L, 1L), 138149L)
  // The minimum applies.
  assert_eq(AboveBelowDiagonal(500000L, 0L, 1L, 1L, 0L, 0L, 0L).eval(2L, 9L), 500000L)
}

///|
test "FLAT decoder refuses an open term" {
  // Upstream `term/free-vars/var/var.flat`: `(program 1.0.0 x)`.
  assert_true(decode_flat_program(b"\x01\x00\x00\x00\x01") is Err(_))
  // Upstream `term/free-vars/unused-free-var`: `(program 1.0.0 (lam x y))`.
  assert_true(decode_flat_program(b"\x01\x00\x00\x20\x02\x01") is Err(_))
  // A closed term with the same shape decodes.
  let closed : Program = { version: Version::v1_0_0(), term: Lambda(Var(1)) }
  let bytes = encode_flat_program(closed).unwrap()
  assert_eq(decode_flat_program(bytes), Ok(closed))
  assert_eq(first_free_var(Lambda(Lambda(Var(2)))), None)
  assert_eq(first_free_var(Lambda(Lambda(Var(3)))), Some(3))
  assert_eq(first_free_var(Lambda(Var(0))), Some(0))
  assert_eq(first_free_var(Apply(Lambda(Var(1)), Var(1))), Some(1))
  assert_eq(first_free_var(Lambda(Case(Var(1), [Var(1), Lambda(Var(2))]))), None)
  assert_eq(first_free_var(Lambda(Constr(0UL, [Var(1), Var(2)]))), Some(2))
}

///|
test "FLAT decoder accepts an integer constant longer than 65536 bits" {
  let big = @bigint.BigInt::from_int(1) << 70000
  let prog : Program = {
    version: Version::v1_0_0(),
    term: Constant(Constant::Integer(big)),
  }
  let bytes = encode_flat_program(prog).unwrap()
  assert_eq(decode_flat_program(bytes), Ok(prog))
  // An explicit smaller limit still applies.
  let strict = { ..FlatDecodeLimits::default(), max_integer_bits: 65536 }
  assert_true(
    decode_flat_program_strict(bytes, limits=strict)
    is Err(IntegerBitWidthExceeded(65536)),
  )
}

///|
test "shiftByteString and rotateByteString refuse a shift outside Int64" {
  let out_of_range = "9223372036854775808"
  for name in ["shiftByteString", "rotateByteString"] {
    let src = "(program 1.0.0 [(builtin " + name + ") (con bytestring #ff) (con integer " +
      out_of_range +
      ")])"
    assert_true(eval_uplc_text(src, restricting=false) is Err(EvaluationFailure(_)))
    let ok = "(program 1.0.0 [(builtin " + name + ") (con bytestring #ff) (con integer 9223372036854775807)])"
    assert_true(eval_uplc_text(ok, restricting=false) is Ok(_))
  }
}
