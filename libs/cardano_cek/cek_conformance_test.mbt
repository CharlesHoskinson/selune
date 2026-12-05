///|
/// Hermetic Plutus V3 (Conway) conformance test suite for cardano_cek (runs across native/wasm/wasm-gc/js).

///|
fn assert_conformance_ok(
  src : String,
  expected_term : String,
  expected_cpu : Int64,
  expected_mem : Int64,
) -> Unit raise {
  let res = match
    @cek.eval_uplc_text(
      src,
      budget=@cek.ExBudget::unlimited(),
      restricting=false,
    ) {
    Ok(r) => r
    Err(e) =>
      fail(
        "unexpected CEK failure for conformance case: " +
        expected_term +
        ": " +
        e_desc(e),
      )
  }
  assert_eq(@cek.pretty_term(res.term), expected_term)
  assert_eq(res.budget_spent.cpu, expected_cpu)
  assert_eq(res.budget_spent.mem, expected_mem)
}

///|
fn e_desc(e : @cek.CekError) -> String {
  match e {
    EvaluationFailure(m) => "EvaluationFailure(" + m + ")"
    OutOfBudget(b) => "OutOfBudget(" + b.cpu.to_string() + "/" + b.mem.to_string() + ")"
    OpenTermEvaluated(i) => "OpenTerm(" + i.to_string() + ")"
    NonFunctionalApplication => "NonFunctionalApplication"
    NonPolymorphicInstantiation => "NonPolymorphicInstantiation"
    NonConstrScrutinized => "NonConstrScrutinized"
    MissingCaseBranch(u) => "MissingCaseBranch(" + u.to_string() + ")"
    UnexpectedBuiltinTermArgument => "UnexpectedBuiltinTermArgument"
    BuiltinTermArgumentExpected => "BuiltinTermArgumentExpected"
    BuiltinError(m) => "BuiltinError(" + m + ")"
    UnsupportedBuiltin(b) => "UnsupportedBuiltin(" + b + ")"
    DecodeError(m) => "DecodeError(" + m + ")"
    ParseError(m) => "ParseError(" + m + ")"
  }
}

///|
fn assert_conformance_eval_fail(src : String) -> Unit raise {
  match
    @cek.eval_uplc_text(
      src,
      budget=@cek.ExBudget::unlimited(),
      restricting=false,
    ) {
    Ok(r) => fail("expected evaluation failure, got: " + @cek.pretty_term(r.term))
    Err(ParseError(m)) => fail("expected evaluation failure, got parse error: " + m)
    Err(_) => ()
  }
}

///|
fn assert_conformance_parse_err(src : String) -> Unit raise {
  assert_true(@cek.parse_uplc_program(src) is Err(_))
}

///|
fn schnorr_uplc(pk_hex : String, msg_hex : String, sig_hex : String) -> String {
  "(program 1.0.0 [[[(builtin verifySchnorrSecp256k1Signature) (con bytestring #" +
  pk_hex +
  ")] (con bytestring #" +
  msg_hex +
  ")] (con bytestring #" +
  sig_hex +
  ")])"
}

///|
test "conformance: all 23 official BIP-340 Schnorr Plutus vectors + budgets" {
  // (pk_hex, msg_hex, sig_hex, expected_outcome: 1=True, 0=False, -1=EvalFailure, cpu, mem)
  let vectors : Array[(String, String, String, Int, Int64, Int64)] = [
    // test-vector-00..04 (True)
    ("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9", "0000000000000000000000000000000000000000000000000000000000000000", "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0", 1, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a", 1, 43791615L, 810L),
    ("dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8", "7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c", "5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7", 1, 43791615L, 810L),
    ("25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517", "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", "7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3", 1, 43791615L, 810L),
    ("d69c3509bb99e412e68b0fe8544e72837dfa30746d8be2aa65975f29d22dc7b9", "4df3c3f68fcc83b27e9d42c90431a72499f17875c81a599b566c9889b9696703", "00000000000000000000003b78ce563f89a0ed9414f5aa28ad0d96d6795f9c6376afb1548af603b3eb45c9f8207dee1060cb71c04e80f593060b07d28308d7f4", 1, 43791615L, 810L),
    // test-vector-05: off-curve pk (EvalFailure)
    ("eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e17776969e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b", -1, 0L, 0L),
    // test-vector-06..13 (False)
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "fff97bd5755eeea420453a14355235d382f6472f8568a18b2f057a14602975563cc27944640ac607cd107ae10923d9ef7a73c643e166be5ebeafa34b1ac553e2", 0, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "1fa62e331edbc21c394792d2ab1100a7b432b013df3f6ff4f99fcb33e0e1515f28890b3edb6e7189b630448b515ce4f8622a954cfe545735aaea5134fccdb2bd", 0, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e177769961764b3aa9b2ffcb6ef947b6887a226e8d7c93e00c5ed0c1834ff0d0c2e6da6", 0, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "0000000000000000000000000000000000000000000000000000000000000000123dda8328af9c23a94c1feecfd123ba4fb73476f0d594dcb65c6425bd186051", 0, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "00000000000000000000000000000000000000000000000000000000000000017615fbaf5ae28864013c099742deadb4dba87f11ac6754f93780d5a1837cf197", 0, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "4a298dacae57395a15d0795ddbfd1dcb564da82b0f269bc70a74f8220429ba1d69e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b", 0, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f69e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b", 0, 43791615L, 810L),
    ("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e177769fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", 0, 43791615L, 810L),
    // test-vector-14: pk >= p (EvalFailure)
    ("fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc30", "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", "6cff5c3ba86c69ea4b7376f31a9bcb4f74c1976089b2d9963da2e5543e17776969e89b4c5564d00349106b8497785dd7d1d713a8ae82b32fa79d5f7fc407d39b", -1, 0L, 0L),
    // test-vector-15..18: empty, 1B, 17B, 100B messages (True)
    ("778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117", "", "71535db165ecd9fbbc046e5ffaea61186bb6ad436732fccc25291a55895464cf6069ce26bf03466228f19a3a62db8a649f2d560fac652827d1af0574e427ab63", 1, 43712691L, 810L),
    ("778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117", "11", "08a20a0afef64124649232e0693c583ab1b9934ae63b4c3511f3ae1134c6a303ea3173bfea6683bd101fa5aa5dbc1996fe7cacfc5a577d33ec14564cec2bacbf", 1, 43712691L, 810L),
    ("778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117", "0102030405060708090a0b0c0d0e0f1011", "5130f39a4059b43bc7cac09a19ece52b5d8699d1a71e3c52da9afdb6b50ac370c4a482b77bf960f8681540e25b6771ece1e5a37fd80e5a51897c5566a97ea5a5", 1, 43765307L, 810L),
    ("778caa53b4393ac467774d09497a87224bf9fab6f6e68b23086497324d6fd117", "99999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999", "403b12b0d8555a344175ea7ec746566303321e5dbfa8be6f091635163eca79a8585ed3e3170807e7c03b720fc54c7b23897fcba0e9d0b4a06894cfd249f22367", 1, 44028387L, 810L),
    // short-key, long-key, short-sig, long-sig (EvalFailure)
    ("e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f", "18b6bec097", "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c09", -1, 0L, 0L),
    ("e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f0101", "18b6bec097", "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c09", -1, 0L, 0L),
    ("e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f01", "18b6bec097", "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c", -1, 0L, 0L),
    ("e253af0766804b869bb1595be9765b534886bbaab8305bf50dbc7f899bfb5f01", "18b6bec097", "b2fc46ad47af464478c199e1f8be169f1be6327c7f9a0a6689371ca94caf04064a01b22aff1520abd58951341603faed768cf78ce97ae7b038abfe456aa17c0909", -1, 0L, 0L),
  ]
  for v in vectors {
    let src = schnorr_uplc(v.0, v.1, v.2)
    if v.3 == -1 {
      assert_conformance_eval_fail(src)
    } else {
      let want = if v.3 == 1 { "(con bool True)" } else { "(con bool False)" }
      assert_conformance_ok(src, want, v.4, v.5)
    }
  }
  // FLAT round-trip & execution on test-vector-01
  let v1 = vectors[1]
  let prog = @cek.parse_uplc_program(schnorr_uplc(v1.0, v1.1, v1.2)).unwrap()
  let flat = @cek.encode_flat_program(prog).unwrap()
  let res = @cek.eval_flat_bytes(flat).unwrap()
  assert_eq(@cek.pretty_term(res.term), "(con bool True)")
}

///|
test "conformance: CIP-49 ECDSA and Ed25519 Plutus vectors + exact budgets" {
  // ECDSA test-vector-01 (True), 02 (True), 06 (sha3 True), 10 (wrong pk False), 17 (r==n Err), 18 (s==n Err)
  assert_conformance_ok(
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #032e433589dce61863199171f4d1e3fa946a5832621fcd29559940a0950f96fb6f)] [(builtin sha2_256) (con bytestring #)]] (con bytestring #4941155e2303988a1be97a021fbaf9fe6064d05ea694bc5e89328f297154e5c63a2f3e7b5f509294a4c2e22feb697a16b792fabfebe9d0f38403b1c929836b5a)])",
    "(con bool True)",
    43490883L,
    1014L,
  )
  assert_conformance_ok(
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #032e433589dce61863199171f4d1e3fa946a5832621fcd29559940a0950f96fb6f)] [(builtin sha2_256) (con bytestring #)]] (con bytestring #ccfd8a4781b4d69121727222f062d2c77e97496e1c701d3a0abd840207e6dcd1016c0ee3d92f1eec1ca335ec3eb285612fb82ee2c1d1f80e706b2e907dc60cc4)])",
    "(con bool True)",
    43490883L,
    1014L,
  )
  assert_conformance_ok(
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #032e433589dce61863199171f4d1e3fa946a5832621fcd29559940a0950f96fb6f)] [(builtin sha3_256) (con bytestring #)]] (con bytestring #d7086f9d50c7bbdd739c16da7d16bbabff5b58fc982013c9bac6df7a7200e3fe496c38ef025c3adf1cd060e0a74112580d9d2226213d7e70f0eee726c484e986)])",
    "(con bool True)",
    44719534L,
    1014L,
  )
  assert_conformance_ok(
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #03173d3b9b964301a4919be323571e64301904209a32631ccc76b42b89d38c6274)] [(builtin sha2_256) (con bytestring #)]] (con bytestring #4941155e2303988a1be97a021fbaf9fe6064d05ea694bc5e89328f297154e5c63a2f3e7b5f509294a4c2e22feb697a16b792fabfebe9d0f38403b1c929836b5a)])",
    "(con bool False)",
    43490883L,
    1014L,
  )
  assert_conformance_eval_fail(
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #032e433589dce61863199171f4d1e3fa946a5832621fcd29559940a0950f96fb6f)] [(builtin sha2_256) (con bytestring #)]] (con bytestring #fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd03641413a2f3e7b5f509294a4c2e22feb697a16b792fabfebe9d0f38403b1c929836b5a)])",
  )
  assert_conformance_eval_fail(
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #032e433589dce61863199171f4d1e3fa946a5832621fcd29559940a0950f96fb6f)] [(builtin sha2_256) (con bytestring #)]] (con bytestring #4941155e2303988a1be97a021fbaf9fe6064d05ea694bc5e89328f297154e5c6fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141)])",
  )

  // Ed25519 test-vector-01 (True), test-vector-05 (False), and wrong length (EvalFailure)
  assert_conformance_ok(
    "(program 1.0.0 [[[(builtin verifyEd25519Signature) (con bytestring #d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a)] (con bytestring #)] (con bytestring #e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b)])",
    "(con bool True)",
    53510544L,
    810L,
  )
  assert_conformance_ok(
    "(program 1.0.0 [[[(builtin verifyEd25519Signature) (con bytestring #6df9340c138cc188b5fe4464ebaa3f7fc206a2d55c3434707e74c9fc04e20ebb)] (con bytestring #5f4c8989)] (con bytestring #124f6fc6b0d100842769e71bd530664d888df8507df6c56dedfdb509aeb93416e26b918d38aa06305df3095697c18b2aa832eaa52edc0ae49fbae5a85e150c07)])",
    "(con bool False)",
    53510544L,
    810L,
  )
  assert_conformance_eval_fail(
    "(program 1.0.0 [[[(builtin verifyEd25519Signature) (con bytestring #01)] (con bytestring #)] (con bytestring #00)])",
  )
}

///|
test "conformance: examples, interleaving, constant-case, constr Word64, octal escapes, and dropList budget" {
  // overapplication
  assert_conformance_ok(
    "(program 1.0.0 [[[[[(force (builtin ifThenElse)) [[(builtin lessThanInteger) (con integer 1)] (con integer 3)]] (builtin addInteger)] (builtin subtractInteger)] (con integer 1)] (con integer 3)])",
    "(con integer 4)",
    478647L,
    1704L,
  )
  // factorial(4) = 24
  let fac_src =
    #|(program 1.0.0 [ (lam i [ [ [ (force (force (delay (delay (lam f [ (force (force (delay (delay (lam f [ (force (delay (lam s [ s s ]))) (lam s (lam x [ [ f [ (force (delay (lam s [ s s ]))) s ] ] x ])) ]))))) (lam rec (lam z (lam xs [ [ (force xs) z ] (lam x (lam xs' [ [ rec [ [ f z ] x ] ] xs' ])) ]))) ]))))) (builtin multiplyInteger) ] (con integer 1) ] [ [ (lam n (lam m [ [ (force (force (delay (delay (lam f [ (force (delay (lam s [ s s ]))) (lam s (lam x [ [ f [ (force (delay (lam s [ s s ]))) s ] ] x ])) ]))))) (lam rec (lam n' [ [ [ (force (delay (lam b (lam x (lam y [ [ [ [ (force (builtin ifThenElse)) b ] x ] y ] (con unit ()) ]))))) [ [ (builtin lessThanEqualsInteger) n' ] m ] ] (lam u [ [ (force (delay (lam x (lam xs (delay (lam z (lam f [ [ f x ] xs ]))))))) n' ] [ rec [ (lam i [ [ (builtin addInteger) i ] (con integer 1) ]) n' ] ] ]) ] (lam u (force (delay (delay (lam z (lam f z)))))) ])) ] n ])) (con integer 1) ] i ] ]) (con integer 4) ])
  assert_conformance_ok(fac_src, "(con integer 24)", 9352174L, 50026L)

  // DivideByZero & builtin interleaving errors
  assert_conformance_eval_fail(
    "(program 1.0.0 [[(builtin divideInteger) (con integer 1)] (con integer 0)])",
  )
  assert_conformance_eval_fail(
    "(program 1.0.0 (force [(force (builtin ifThenElse)) [[(builtin lessThanEqualsInteger) (con integer 11)] (con integer 22)]]))",
  )
  assert_conformance_eval_fail(
    "(program 1.0.0 [[(force (builtin multiplyInteger)) (con integer 11)] (con integer 22)])",
  )

  // constant-case (bool, unit, list, pair)
  assert_conformance_ok(
    "(program 1.1.0 (case (con bool False) (con integer 0) (con integer 1)))",
    "(con integer 0)",
    48100L,
    400L,
  )
  assert_conformance_ok(
    "(program 1.1.0 (case (con unit ()) (con integer 42)))",
    "(con integer 42)",
    48100L,
    400L,
  )
  assert_conformance_ok(
    "(program 1.1.0 (case (con (pair integer bool) (42, False)) (lam l (lam r l))))",
    "(con integer 42)",
    80100L,
    600L,
  )
  assert_conformance_ok(
    "(program 1.1.0 (case (con (list integer) [1, 2, 3, 4]) (lam x (lam xs x)) (con integer -1)))",
    "(con integer 1)",
    80100L,
    600L,
  )

  // Word64 constr bounds: 2^64-1 succeeds (including FLAT roundtrip), 2^64 is parse error
  let c_max = "(program 1.1.0 (constr 18446744073709551615 (con string \"Maximum tag = 2^64-1\") (con integer 999)))"
  assert_conformance_ok(
    c_max,
    "(constr 18446744073709551615 (con string \"Maximum tag = 2^64-1\") (con integer 999))",
    48100L,
    400L,
  )
  let c_max_prog = @cek.parse_uplc_program(c_max).unwrap()
  assert_eq(
    @cek.decode_flat_program(@cek.encode_flat_program(c_max_prog).unwrap()),
    Ok(c_max_prog),
  )
  assert_conformance_parse_err(
    "(program 1.1.0 (constr 18446744073709551616 (con string \"overflow\") (con unit ())))",
  )

  // string-04 octal/hex/decimal escapes
  assert_conformance_ok(
    "(program 1.0.0 (con string \"\\t\\\"\\83\\x75\\x63\\o143e\\x73s\\o041\\o042\\n\"))",
    "(con string \"\\t\\\"Success!\\\"\\n\")",
    16100L,
    200L,
  )

  // dropList-09 saturated CPU budget in unlimited counting mode
  assert_conformance_ok(
    "(program 1.0.0 [[(force (builtin dropList)) (con integer 10000000000000000000)] (con (list integer) [11,22,33,44,55,66,77,88,99])])",
    "(con (list integer) [])",
    9223372036854775807L,
    704L,
  )
}

///|
test "conformance: arithmetic, CIP-121/122/123 bitwise, UTF-8, Data, Arrays, CIP-153 Value, BLS" {
  assert_conformance_ok(
    "(program 1.0.0 [[(builtin divideInteger) (con integer 1)] (con integer 2)])",
    "(con integer 0)",
    212030L,
    601L,
  )
  assert_conformance_ok(
    "(program 1.1.0 [[[(builtin expModInteger) (con integer 500)] (con integer 0)] (con integer 500)])",
    "(con integer 1)",
    1004094L,
    801L,
  )
  assert_conformance_eval_fail(
    "(program 1.1.0 [[[(builtin expModInteger) (con integer 2)] (con integer -1)] (con integer 4)])",
  )

  // consByteString Conway semantics C rejects < 0 and > 255
  assert_conformance_eval_fail("(program 1.0.0 [(builtin consByteString) (con integer 256) (con bytestring #)])")
  assert_conformance_eval_fail("(program 1.0.0 [(builtin consByteString) (con integer -88) (con bytestring #dead)])")

  // Bitwise CIP-121/122/123
  assert_conformance_ok(
    "(program 1.0.0 [(builtin integerToByteString) (con bool True) (con integer 6) (con integer 20016001699311)])",
    "(con bytestring #123456abcdef)",
    1434707L,
    801L,
  )
  assert_conformance_ok(
    "(program 1.0.0 [[[(builtin writeBits) (con bytestring #ff)] (con (list integer) [0])] (con bool False)])",
    "(con bytestring #fe)",
    412093L,
    801L,
  )
  assert_conformance_ok(
    "(program 1.0.0 [(builtin findFirstSetBit) (con bytestring #)])",
    "(con integer -1)",
    154812L,
    401L,
  )
  assert_conformance_ok(
    "(program 1.0.0 [[(builtin rotateByteString) (con bytestring #)] (con integer 3)])",
    "(con bytestring #)",
    248291L,
    601L,
  )

  // Strict UTF-8
  assert_conformance_eval_fail("(program 1.0.0 [(builtin decodeUtf8) (con bytestring #ff)])")

  // Data + Arrays + CIP-153 Value
  assert_eq(
    @cek.pretty_term(
      @cek.eval_uplc_text(
        "(program 1.0.0 [(builtin serialiseData) (con data (Constr 0 [I 42, B #dead]))])",
      ).unwrap().term,
    ),
    "(con bytestring #d8799f182a42deadff)",
  )
  assert_conformance_ok(
    "(program 1.1.0 [[(force (builtin indexArray)) (con (array integer) [1, 2, 3, 4, 5])] (con integer 1)])",
    "(con integer 2)",
    328110L,
    732L,
  )
  let val_prog =
    #|(program 1.1.0 [[[(builtin lookupCoin) (con bytestring #aa)] (con bytestring #bb)] [[(builtin scaleValue) (con integer 3)] [[[[(builtin insertCoin) (con bytestring #aa)] (con bytestring #bb)] (con integer 7)] (con value [])]]])
  assert_eq(
    @cek.pretty_term(@cek.eval_uplc_text(val_prog).unwrap().term),
    "(con integer 21)",
  )

  // BLS12-381 is honestly marked unsupported
  assert_true(
    @cek.eval_uplc_text("(program 1.0.0 [(builtin bls12_381_G1_compress) (con unit ())])")
    is Err(UnsupportedBuiltin(_)),
  )
}
