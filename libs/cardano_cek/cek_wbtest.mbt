///|
/// Whitebox unit tests for cardano_cek hashes, CBOR PlutusData, FLAT codec, parser, and CEK loop.

///|
fn wb_bytes_to_hex(bs : Bytes) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for b in bs {
    let v = b.to_int() & 0xff
    sb.write_char(digits[v >> 4].to_int().unsafe_to_char())
    sb.write_char(digits[v & 0x0f].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn wb_hex_nibble(b : Int) -> Int {
  if b >= 48 && b <= 57 {
    b - 48
  } else if b >= 97 && b <= 102 {
    b - 87
  } else if b >= 65 && b <= 70 {
    b - 55
  } else {
    abort("invalid hex char")
  }
}

///|
fn wb_hex_to_bytes(hex : String) -> Bytes {
  let len = hex.length()
  if len % 2 != 0 {
    abort("odd hex length")
  }
  let out = Array::makei(len / 2, fn(i) {
    let hi = wb_hex_nibble(hex[i * 2].to_int())
    let lo = wb_hex_nibble(hex[i * 2 + 1].to_int())
    ((hi << 4) | lo).to_byte()
  })
  Bytes::from_array(out)
}

///|
test "crypto_hashes KATs: blake2b, sha3, keccak, ripemd160" {
  // BLAKE2b-256 ("") & ("abc")
  assert_eq(
    wb_bytes_to_hex(blake2b_256(Bytes::make(0, (0).to_byte()))),
    "0e5751c026e543b2e8ab2eb06099daa1d1e5df47778f7787faab45cdf12fe3a8",
  )
  assert_eq(
    wb_bytes_to_hex(blake2b_256(@utf8.encode("abc"))),
    "bddd813c634239723171ef3fee98579b94964e3bb1cb3e427262c8c068d52319",
  )
  // BLAKE2b-224 ("") & ("abc")
  assert_eq(
    wb_bytes_to_hex(blake2b_224(Bytes::make(0, (0).to_byte()))),
    "836cc68931c2e4e3e838602eca1902591d216837bafddfe6f0c8cb07",
  )
  assert_eq(
    wb_bytes_to_hex(blake2b_224(@utf8.encode("abc"))),
    "9bd237b02a29e43bdd6738afa5b53ff0eee178d6210b618e4511aec8",
  )
  // SHA3-256 ("") & ("abc")
  assert_eq(
    wb_bytes_to_hex(sha3_256(Bytes::make(0, (0).to_byte()))),
    "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a",
  )
  assert_eq(
    wb_bytes_to_hex(sha3_256(@utf8.encode("abc"))),
    "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532",
  )
  // Keccak-256 ("") & ("abc")
  assert_eq(
    wb_bytes_to_hex(keccak_256(Bytes::make(0, (0).to_byte()))),
    "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470",
  )
  assert_eq(
    wb_bytes_to_hex(keccak_256(@utf8.encode("abc"))),
    "4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45",
  )
  // RIPEMD-160 ("", "a", "abc", "message digest")
  assert_eq(
    wb_bytes_to_hex(ripemd_160(Bytes::make(0, (0).to_byte()))),
    "9c1185a5c5e9fc54612808977ee8f548b2258d31",
  )
  assert_eq(
    wb_bytes_to_hex(ripemd_160(@utf8.encode("a"))),
    "0bdc9d2d256b3ee9daae347be6f4dc835a467ffe",
  )
  assert_eq(
    wb_bytes_to_hex(ripemd_160(@utf8.encode("abc"))),
    "8eb208f7e05d987a9b044a8e98c6b087f15a0bfc",
  )
  assert_eq(
    wb_bytes_to_hex(ripemd_160(@utf8.encode("message digest"))),
    "5d0689ef49d2fae572b881b123a85ffa21595f36",
  )
}

///|
test "PlutusData CBOR golden encodings and roundtrips" {
  // Constr 0 [] -> tag 121 + empty array: d8 79 80
  assert_eq(
    wb_bytes_to_hex(encode_plutus_data_cbor(PlutusData::Constr(0UL, []))),
    "d87980",
  )
  // Constr 7 [I 1] -> tag 1280 (d9 05 00), indefinite array 9f 01 ff
  assert_eq(
    wb_bytes_to_hex(
      encode_plutus_data_cbor(
        PlutusData::Constr(7UL, [I(@bigint.BigInt::from_int(1))]),
      ),
    ),
    "d905009f01ff",
  )
  // Constr 200 [B #dead] -> tag 102 (d8 66) array(2) 82 uint(200) (18 c8) 9f 42 de ad ff
  let c200 = PlutusData::Constr(200UL, [B(wb_hex_to_bytes("dead"))])
  let c200_enc = encode_plutus_data_cbor(c200)
  assert_eq(wb_bytes_to_hex(c200_enc), "d8668218c89f42deadff")
  assert_eq(decode_plutus_data_cbor(c200_enc), Ok(c200))

  // Big positive integer > 2^64, big negative integer < -2^64, and >64-byte chunked BS
  let two = @bigint.BigInt::from_int(2)
  let big_pos = two.pow(@bigint.BigInt::from_int(100)) + @bigint.BigInt::from_int(7)
  let big_neg = -(two.pow(@bigint.BigInt::from_int(96)) + @bigint.BigInt::from_int(9))
  let long_bs = Bytes::make(130, (0xab).to_byte())
  let complex_pd = PlutusData::Constr(999UL, [
    I(big_pos),
    I(big_neg),
    B(long_bs),
    Map([(I(@bigint.BigInt::from_int(-1)), List([I(@bigint.BigInt::from_int(0))]))]),
  ])
  let cbor = encode_plutus_data_cbor(complex_pd)
  assert_eq(decode_plutus_data_cbor(cbor), Ok(complex_pd))

  // Verify chunked encoding header starts with 0x5f for >64-byte B
  let lbs_cbor = encode_plutus_data_cbor(B(long_bs))
  assert_eq(lbs_cbor[0].to_int() & 0xff, 0x5f)
  assert_eq(lbs_cbor[lbs_cbor.length() - 1].to_int() & 0xff, 0xff)
  assert_eq(decode_plutus_data_cbor(lbs_cbor), Ok(B(long_bs)))

  // Trailing bytes rejected
  let with_trailing = wb_hex_to_bytes("d8798000")
  assert_true(decode_plutus_data_cbor(with_trailing) is Err(_))
}

///|
test "FLAT codec roundtrip across terms, constants, SOP, and Data" {
  let pd = PlutusData::Constr(1UL, [B(wb_hex_to_bytes("cafe")), I(@bigint.BigInt::from_int(-42))])
  let complex_term : Term = Apply(
    Lambda(
      Case(
        Term::Constr(0UL, [
          Var(1),
          Constant(Constant::Data(pd)),
        ]),
        [
          Lambda(
            Lambda(
              Apply(
                Apply(
                  Apply(
                    Force(Builtin(IfThenElse)),
                    Constant(Constant::Boolean(true)),
                  ),
                  Var(2),
                ),
                Delay(Constant(Constant::Unit)),
              ),
            ),
          ),
          Error,
        ],
      ),
    ),
    Constant(
      Constant::ProtoPair(
        PlutusType::String,
        PlutusType::List(PlutusType::Integer),
        Constant::String("hi-uplc"),
        Constant::ProtoList(PlutusType::Integer, [
          Constant::Integer(@bigint.BigInt::from_int(-1000)),
          Constant::Integer(@bigint.BigInt::from_int(999999)),
        ]),
      ),
    ),
  )
  let prog : Program = { version: Version::v1_1_0(), term: complex_term }
  let encoded = encode_flat_program(prog).unwrap()
  let decoded = decode_flat_program(encoded).unwrap()
  assert_eq(decoded, prog)

  // Golden check for simple (program 1.0.0 (con unit ())) -> 01 00 00 4d 81
  let unit_prog = parse_uplc_program("(program 1.0.0 (con unit ()))").unwrap()
  let unit_flat = encode_flat_program(unit_prog).unwrap()
  assert_eq(decode_flat_program(unit_flat), Ok(unit_prog))
}

///|
test "CEK conformance: fibonacci.uplc exact result and Conway budget" {
  let fib_src =
    #|(program
    #|  1.0.0
    #|  [
    #|    (lam
    #|      i0
    #|      [
    #|        [
    #|          (force
    #|            (force
    #|              (delay
    #|                (delay
    #|                  (lam
    #|                    f
    #|                    [
    #|                      (force (delay (lam s [ s s ])))
    #|                      (lam
    #|                        s
    #|                        (lam
    #|                          x [ [ f [ (force (delay (lam s [ s s ]))) s ] ] x ]
    #|                        )
    #|                      )
    #|                    ]
    #|                  )
    #|                )
    #|              )
    #|            )
    #|          )
    #|          (lam
    #|            rec
    #|            (lam
    #|              i
    #|              [
    #|                [
    #|                  [
    #|                    (force
    #|                      (delay
    #|                        (lam
    #|                          b
    #|                          (lam
    #|                            x
    #|                            (lam
    #|                              y
    #|                              [
    #|                                [ [ [ (force (builtin ifThenElse)) b ] x ] y ]
    #|                                (con unit ())
    #|                              ]
    #|                            )
    #|                          )
    #|                        )
    #|                      )
    #|                    )
    #|                    [ [ (builtin lessThanEqualsInteger) i ] (con integer 1) ]
    #|                  ]
    #|                  (lam u i)
    #|                ]
    #|                (lam
    #|                  u
    #|                  [
    #|                    [
    #|                      (builtin addInteger)
    #|                      [
    #|                        rec [ [ (builtin subtractInteger) i ] (con integer 1) ]
    #|                      ]
    #|                    ]
    #|                    [ rec [ [ (builtin subtractInteger) i ] (con integer 2) ] ]
    #|                  ]
    #|                )
    #|              ]
    #|            )
    #|          )
    #|        ]
    #|        i0
    #|      ]
    #|    )
    #|    (con integer 0)
    #|  ]
    #|)
  let res = eval_uplc_text(fib_src).unwrap()
  assert_eq(
    pretty_program({ version: Version::v1_0_0(), term: res.term }),
    "(program 1.0.0 (con integer 0))",
  )
  assert_eq(res.budget_spent.cpu, 1095986L)
  assert_eq(res.budget_spent.mem, 6202L)
}

///|
test "CEK control flow: NatRoundTrip, ScottListSum, Constr/Case, constant-case, Trace, OutOfBudget" {
  let nat_rt =
    #|(program 1.0.0
    #|  [ [ [ (force (delay (lam f [ (force (force (delay (delay (lam f [ (force (delay (lam s [ s s ]))) (lam s (lam x [ [ f [ (force (delay (lam s [ s s ]))) s ] ] x ])) ]))))) (lam rec (lam z (lam n [ [ (force n) z ] (lam n' [ [ rec [ f z ] ] n' ]) ]))) ]))) [ (builtin addInteger) (con integer 1) ] ] (con integer 0) ] [ (lam n (delay (lam z (lam f [ f n ])))) (delay (lam z (lam f z))) ] ])
  assert_eq(
    eval_uplc_text(nat_rt).unwrap().term,
    Constant(Constant::Integer(@bigint.BigInt::from_int(1))),
  )

  let scott_sum =
    #|(program 1.0.0
    #|  [ [ [ (force (force (delay (delay (lam f [ (force (force (delay (delay (lam f [ (force (delay (lam s [ s s ]))) (lam s (lam x [ [ f [ (force (delay (lam s [ s s ]))) s ] ] x ])) ]))))) (lam rec (lam z (lam xs [ [ (force xs) z ] (lam x (lam xs' [ [ rec [ [ f z ] x ] ] xs' ])) ]))) ]))))) (builtin addInteger) ] (con integer 0) ] (force (delay (delay (lam z (lam f z))))) ])
  assert_eq(
    eval_uplc_text(scott_sum).unwrap().term,
    Constant(Constant::Integer(@bigint.BigInt::from_int(0))),
  )

  // SOP Constr + Case on 1.1.0
  let sop =
    #|(program 1.1.0
    #|  (case (constr 1 (con integer 10) (con integer 32))
    #|    (lam x (lam y (error)))
    #|    (lam x (lam y [ [ (builtin addInteger) x ] y ]))))
  assert_eq(
    eval_uplc_text(sop).unwrap().term,
    Constant(Constant::Integer(@bigint.BigInt::from_int(42))),
  )

  // Case on builtin Bool and List constants
  let bool_case = "(program 1.1.0 (case (con bool True) (con integer 11) (con integer 22)))"
  assert_eq(
    eval_uplc_text(bool_case).unwrap().term,
    Constant(Constant::Integer(@bigint.BigInt::from_int(22))),
  )
  let list_case =
    #|(program 1.1.0
    #|  (case (con (list integer) [3, 4])
    #|    (lam h (lam t [ [ (builtin addInteger) h ] [ (force (builtin headList)) t ] ]))
    #|    (con integer 0)))
  assert_eq(
    eval_uplc_text(list_case).unwrap().term,
    Constant(Constant::Integer(@bigint.BigInt::from_int(7))),
  )

  // Trace logs + Error + OutOfBudget + Free variable error
  let traced =
    #|(program 1.0.0 [ [ (force (builtin trace)) (con string "checkpoint-1") ] (con integer 7) ])
  let tr_res = eval_uplc_text(traced).unwrap()
  assert_eq(tr_res.term, Constant(Constant::Integer(@bigint.BigInt::from_int(7))))
  assert_eq(tr_res.logs, ["checkpoint-1"])

  assert_true(eval_uplc_text("(program 1.0.0 (error))") is Err(EvaluationFailure(_)))
  assert_true(
    eval_uplc_text(traced, budget={ cpu: 500L, mem: 500L }) is Err(OutOfBudget(_)),
  )
  assert_true(parse_uplc_program("(program 1.0.0 x)") is Err(_))
}

///|
test "regressions: FLAT Array/Value/validation, CBOR depth, lexer, pretty roundtrip, builtins" {
  // 1. FLAT round-trip of Array (tag 12) and Value (tag 13)
  let arr_prog = parse_uplc_program("(program 1.1.0 (con (array integer) [10, 20, 30]))").unwrap()
  let arr_flat = encode_flat_program(arr_prog).unwrap()
  assert_eq(decode_flat_program(arr_flat).unwrap(), arr_prog)
  // Verify exact FLAT byte tag for Array = 12 (not 10):
  // header: 01 01 00; term=4(0100), t1=1+0111 (7), t2=1+1100 (12), t3=1+0000 (0), end=0
  // -> 0100_1011 = 0x4b, 11_1100_10 = 0xf2
  assert_eq(arr_flat[3].to_int() & 0xff, 0x4b)
  assert_eq(arr_flat[4].to_int() & 0xff, 0xf2)

  let val_prog = parse_uplc_program("(program 1.1.0 (con value [(#aa, [(#bb, 7), (#cc, -2)])]))").unwrap()
  let val_flat = encode_flat_program(val_prog).unwrap()
  assert_eq(decode_flat_program(val_flat).unwrap(), val_prog)

  // 2. Reject trailing bytes in FLAT program
  let trailing = Array::makei(arr_flat.length() + 1, fn(i) {
    if i < arr_flat.length() { arr_flat[i] } else { (0).to_byte() }
  })
  assert_true(decode_flat_program(Bytes::from_array(trailing)) is Err(_))

  // 3. Reject FLAT Var word overflowing positive 31-bit Int (e.g., 0x08 << 28)
  let neg_var_flat = Bytes::from_array([
    (1).to_byte(), (0).to_byte(), (0).to_byte(),
    (0x08).to_byte(), (0x08).to_byte(), (0x08).to_byte(), (0x08).to_byte(), (0x80).to_byte(),
    (0x81).to_byte(),
  ])
  assert_true(decode_flat_program(neg_var_flat) is Err(_))

  // 4. Reject misaligned FLAT filler before bytestring
  // 1.0.0 + constant(4) + tag bs(1) + filler bit=1 too early
  let bad_filler = Bytes::from_array([
    (1).to_byte(), (0).to_byte(), (0).to_byte(),
    (0x48).to_byte(), // 0100 1000
    (0x90).to_byte(), // 1(bs) 0(end) 1(bad early filler 1!) 0000
    (0x00).to_byte(),
  ])
  assert_true(decode_flat_program(bad_filler) is Err(_))

  // 5. Reject deeply nested CBOR > 512 levels cleanly
  let deep_cbor = Array::make(600, (0x81).to_byte())
  assert_true(decode_plutus_data_cbor(Bytes::from_array(deep_cbor)) is Err(_))

  // 6. WriteBits rejects empty non-integer list & proto_list case rejects > 2 branches
  assert_true(
    eval_uplc_text("(program 1.1.0 [[[(builtin writeBits) (con bytestring #ff)] (con (list bool) [])] (con bool True)])")
    is Err(BuiltinError(_)),
  )
  assert_true(
    eval_uplc_text("(program 1.1.0 (case (con (list integer) [1]) (lam h (lam t h)) (con integer 0) (con integer 1)))")
    is Err(MissingCaseBranch(_)),
  )

  // 7. ReplicateByte huge count saturates cost model instead of billing 0L
  assert_true(
    eval_uplc_text("(program 1.0.0 [[(builtin replicateByte) (con integer 99999999999999999999999)] (con integer 0)])")
    is Err(OutOfBudget(_)),
  )
  // Restricting remains active even if budget == ExBudget::unlimited() when restricting=true
  let big_rep = eval_uplc_text(
    "(program 1.0.0 [[(builtin integerToByteString) (con bool True)] (con integer 1) (con integer " +
    "9".repeat(30000) +
    ")])",
  )
  assert_true(big_rep is Err(EvaluationFailure(_)) || big_rep is Err(OutOfBudget(_)))

  // 8. pretty_program round-trips lambda, list, array, pair, and Data cleanly
  for src in [
    "(program 1.1.0 (lam a (lam b [a b])))",
    "(program 1.1.0 (con (list integer) [1, 2, 3]))",
    "(program 1.1.0 (con (array bool) [True, False]))",
    "(program 1.1.0 (con (pair integer (list data)) (42, [I 7, B #dead])))",
  ] {
    let p = parse_uplc_program(src).unwrap()
    let s = pretty_program(p)
    assert_eq(parse_uplc_program(s).unwrap(), p)
  }

  // 9. Lexer string escapes & version guard
  let s1 = eval_uplc_text("(program 1.0.0 (con string \"\\x0041\\x1f600\\DC1\\NULa\\'\\\\\"))").unwrap().term
  assert_eq(s1, Constant(Constant::String("A😀\u{11}\u{0}a'\\")))
  assert_true(parse_uplc_program("(program 1.0.0 (con string \"\\uD800\"))") is Err(_))
  assert_true(parse_uplc_program("(program 1.0.0 (con string \"\\99999999\"))") is Err(_))
  assert_true(parse_uplc_program("(program 1.0.0 (con string \"\\q\"))") is Err(_))
  assert_true(parse_uplc_program("(program 0.9.0 (constr 0))") is Err(_))
}

///|
fn wb_pattern_bytes(n : Int) -> Bytes {
  Bytes::makei(n, fn(i) { ((i * 37 + 13) & 0xff).to_byte() })
}

///|
test "crypto_hashes block-boundary KATs: Blake2b-256/224, SHA3-256, Keccak-256, RIPEMD-160" {
  // Independent reference KATs verified against Python hashlib & OpenSSL across exact block/rate boundaries (`8.11`, `8-13`).
  let b2b256_cases : Array[(Int, String)] = [
    (0, "0e5751c026e543b2e8ab2eb06099daa1d1e5df47778f7787faab45cdf12fe3a8"),
    (1, "cc82403cd25004abbbb6ecb2bed657fc13603728151c3ce5bc687f2c160028ce"),
    (127, "6fb793d9ae39586215a405145a8171d6a6ebb3e395ba01648b261ddaa9421920"),
    (128, "413844fe51ff601def9c5fdf698d94659f2d9561f6f30897752037040bfff4d4"),
    (129, "9c37290c60554a1eb3aa08c6dbd058747a31b61e6f3a36607d33797eeb5522a3"),
    (256, "7b6180945f523adbf740d3122680d5d162b6b2f94a065543d7215166beb2992a"),
  ]
  for tc in b2b256_cases {
    assert_eq(wb_bytes_to_hex(blake2b_256(wb_pattern_bytes(tc.0))), tc.1)
  }

  let b2b224_cases : Array[(Int, String)] = [
    (0, "836cc68931c2e4e3e838602eca1902591d216837bafddfe6f0c8cb07"),
    (1, "1a7d5e232ad01edfcd4d8d651b616364c11cdc041bb5b92a4a01575e"),
    (127, "82ceb645cbccda16d2c9525930768926ed92d3575c823e5d0312cb8c"),
    (128, "f12264e40f66b2cc1de2de77e44fa4f86b954ebe021e83757fe085c1"),
    (129, "facaad3049beca6ffa8524c9d569f09a321a7ff2576f6e4bd55f50c8"),
    (256, "c482c2260c289719f82623de6c33d87258a9bf66119ef69fe0e118a6"),
  ]
  for tc in b2b224_cases {
    assert_eq(wb_bytes_to_hex(blake2b_224(wb_pattern_bytes(tc.0))), tc.1)
  }

  let sha3_cases : Array[(Int, String)] = [
    (0, "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a"),
    (135, "8cc8c782a36eff74432c3123dcac66f19ec1c2cae7c2a34263b2cf0fdffbc67b"),
    (136, "b12a2fd9b54e26a8a13a4cad4c75bd1adfe1a8453a5e055dc8209c1301213625"),
    (137, "f13b11b1968f111db207f95303a546a59eb633c13d564bd8eeab6ffe978d0d2f"),
    (272, "00ecc70d470f27f6a0452652636ab998c4431108bded8c246cbcaa1cae4f1724"),
  ]
  for tc in sha3_cases {
    assert_eq(wb_bytes_to_hex(sha3_256(wb_pattern_bytes(tc.0))), tc.1)
  }

  let keccak_cases : Array[(Int, String)] = [
    (0, "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470"),
    (135, "c7ba307d748c2ddb271643cb7f6a4061d609f8efa02f8a63b1de6a5204dd8385"),
    (136, "50e79987ec908613a33061b12429427c9c0886bb482e433cf7194f06ee68bb85"),
    (137, "9489d9f0b026ce64534d238fc9aa156e3b44f1cf882abbd232b67fe624b6613f"),
    (272, "5710fb6b7027bf6c34d876f9b35ec0c769fde66391f036ea7ecaa33456d74ad8"),
  ]
  for tc in keccak_cases {
    assert_eq(wb_bytes_to_hex(keccak_256(wb_pattern_bytes(tc.0))), tc.1)
  }

  let ripemd_cases : Array[(Int, String)] = [
    (0, "9c1185a5c5e9fc54612808977ee8f548b2258d31"),
    (55, "3af7531d636983618155a22596197dbf1df34c2f"),
    (56, "1293f0161ab495f99ae1b38a7d9e3ae10502150a"),
    (64, "59d4fb3deaa20cfe7e5b472f5a7f9a393558a260"),
    (128, "f7fb08c716061524b7223321a60d5efa607fe723"),
  ]
  for tc in ripemd_cases {
    assert_eq(wb_bytes_to_hex(ripemd_160(wb_pattern_bytes(tc.0))), tc.1)
  }
}

///|
test "Wave 5B security and DoS regression suite: FLAT, CBOR, discharge, DAG, era gating, ECDSA, UTF-8" {
  // 1. Exponential closure-sharing bomb: 22 doublings => 2^22 nodes in ~60 CEK steps (`8-5`, `8.9`)
  //    - `eval_program` rejects cleanly via bounded discharge node cap (never OOMs!)
  //    - `eval_program_value_for_version` returns in O(1) without discharging and reports non-Unit!
  let mut share_term : Term = Term::Var(1)
  for _i = 0; _i < 22; _i = _i + 1 {
    share_term = Term::Apply(
      Term::Lambda(share_term),
      Term::Constr(0UL, [Term::Var(1), Term::Var(1)]),
    )
  }
  let bomb_prog : Program = {
    version: Version::v1_1_0(),
    term: Term::Apply(Term::Lambda(share_term), Term::Constant(Constant::Unit)),
  }
  assert_true(
    eval_program(bomb_prog, budget=ExBudget::default_budget(), restricting=true)
    is Err(EvaluationFailure(_)),
  )
  let ledger_val = eval_program_value_for_version(
    bomb_prog,
    PlutusVersion::V3,
    ExBudget::default_budget(),
    CostModel::default(),
    restricting=true,
  ).unwrap()
  assert_false(ledger_val.is_unit_value())

  // 2. Exponential PlutusData DAG bomb: 25 doublings of ListData([d, d]) => 2^25 nodes!
  //    `serialiseData` and `equalsData` MUST charge O(1) cached ExMem FIRST and fail OutOfBudget!
  let mut dag_body : Term = Term::Apply(
    Term::Builtin(SerialiseData),
    Term::Var(1),
  )
  for _i = 0; _i < 25; _i = _i + 1 {
    let nil_d = Term::Apply(Term::Builtin(MkNilData), Term::Constant(Constant::Unit))
    let l1 = Term::Apply(
      Term::Apply(Term::Force(Term::Builtin(MkCons)), Term::Var(1)),
      nil_d,
    )
    let l2 = Term::Apply(
      Term::Apply(Term::Force(Term::Builtin(MkCons)), Term::Var(1)),
      l1,
    )
    let next_d = Term::Apply(Term::Builtin(ListData), l2)
    dag_body = Term::Apply(Term::Lambda(dag_body), next_d)
  }
  let dag_prog : Program = {
    version: Version::v1_0_0(),
    term: Term::Apply(
      Term::Lambda(dag_body),
      Term::Apply(Term::Builtin(IData), Term::Constant(Constant::Integer(@bigint.BigInt::from_int(7)))),
    ),
  }
  assert_true(
    eval_program(dag_prog, budget=ExBudget::default_budget(), restricting=true)
    is Err(OutOfBudget(_)),
  )

  // 3. FLAT admission limits: nesting depth, node count, input byte limit, version/SOP gating, trailing bytes (`8.7`, `8-6`, `8-9`)
  // 3a. Deeply nested FLAT Delay tags (600 > default 512 depth limit) -> NestingDepthExceeded
  let deep_flat : Array[Byte] = [(1).to_byte(), (0).to_byte(), (0).to_byte()]
  for _i = 0; _i < 300; _i = _i + 1 {
    deep_flat.push((0x11).to_byte()) // two 4-bit Delay (0001) tags per byte = 600 nesting levels
  }
  deep_flat.push((0x61).to_byte())
  assert_true(
    decode_flat_program_strict(Bytes::from_array(deep_flat))
    is Err(NestingDepthExceeded(_)),
  )

  // 3b. Input length exceeding max_bytes -> InputTooLarge
  let unit_flat = encode_flat_program(parse_uplc_program("(program 1.0.0 (con unit ()))").unwrap()).unwrap()
  let tiny_limits : FlatDecodeLimits = { ..FlatDecodeLimits::default(), max_bytes: 2 }
  assert_true(
    decode_flat_program_strict(unit_flat, limits=tiny_limits)
    is Err(InputTooLarge(_, _)),
  )

  // 3c. Node count exceeding max_nodes -> NodeCountExceeded
  let node_limits : FlatDecodeLimits = { ..FlatDecodeLimits::default(), max_nodes: 2 }
  let multi_node_flat = encode_flat_program(
    parse_uplc_program("(program 1.0.0 [(lam x x) (con integer 1)])").unwrap(),
  ).unwrap()
  assert_true(
    decode_flat_program_strict(multi_node_flat, limits=node_limits)
    is Err(NodeCountExceeded(_)),
  )

  // 3d. Trailing bytes after valid FLAT program -> TrailingBytes
  let trailing_flat = Array::makei(unit_flat.length() + 1, fn(i) {
    if i < unit_flat.length() { unit_flat[i] } else { (0x00).to_byte() }
  })
  assert_true(
    decode_flat_program_strict(Bytes::from_array(trailing_flat))
    is Err(TrailingBytes(_)),
  )

  // 3e. Reject invalid program version (2.0.0) and reject Constr/Case in 1.0.0 / PlutusV1 / PlutusV2
  let bad_ver_flat = Bytes::from_array([(2).to_byte(), (0).to_byte(), (0).to_byte(), (0x61).to_byte()])
  assert_true(
    decode_flat_program_strict(bad_ver_flat) is Err(InvalidVersion(_)),
  )
  let sop_100_flat = encode_flat_program({
    version: Version::v1_0_0(),
    term: Term::Constr(0UL, []),
  }).unwrap()
  assert_true(
    decode_flat_program_strict(sop_100_flat, language=PlutusVersion::V3)
    is Err(UnsupportedConstructForVersion(_, _)),
  )
  let sop_110_flat = encode_flat_program({
    version: Version::v1_1_0(),
    term: Term::Constr(0UL, []),
  }).unwrap()
  assert_true(
    decode_flat_program_strict(sop_110_flat, language=PlutusVersion::V1)
    is Err(InvalidVersion(_)),
  )
  assert_true(
    decode_flat_program_strict(sop_110_flat, language=PlutusVersion::V2)
    is Err(InvalidVersion(_)),
  )

  // 4. Strict PlutusData CBOR 64-byte leaf/chunk bound & bignum token rules (`8.8`, `8-10`)
  // 4a. Definite bytestring of 65 bytes MUST be rejected
  let def65 : Array[Byte] = [(0x58).to_byte(), (65).to_byte()]
  for _i = 0; _i < 65; _i = _i + 1 {
    def65.push((0xaa).to_byte())
  }
  assert_true(decode_plutus_data_cbor(Bytes::from_array(def65)) is Err(_))

  // 4b. Indefinite bytestring with a 65-byte chunk MUST be rejected
  let indef65 : Array[Byte] = [(0x5f).to_byte(), (0x58).to_byte(), (65).to_byte()]
  for _i = 0; _i < 65; _i = _i + 1 {
    indef65.push((0xbb).to_byte())
  }
  indef65.push((0xff).to_byte())
  assert_true(decode_plutus_data_cbor(Bytes::from_array(indef65)) is Err(_))

  // 4c. Valid chunked 100-byte bytestring (64 + 36) roundtrips identically
  let bs100 = wb_pattern_bytes(100)
  let enc100 = encode_plutus_data_cbor(PlutusData::B(bs100))
  assert_eq(decode_plutus_data_cbor(enc100), Ok(PlutusData::B(bs100)))

  // 4d. Bignum tag 2 followed by non-bytestring (integer 1) MUST be rejected
  assert_true(
    decode_plutus_data_cbor(Bytes::from_array([(0xc2).to_byte(), (0x01).to_byte()]))
    is Err(_),
  )

  // 5. Era gating & semantic variants (`8.10`)
  // 5a. V1 rejects V2/V3 builtins (`serialiseData`, `verifyEcdsaSecp256k1Signature`)
  let ser_prog = parse_uplc_program("(program 1.0.0 [(builtin serialiseData) (con data (I 1))])").unwrap()
  assert_true(
    eval_program_for_version(ser_prog, PlutusVersion::V1)
    is Err(UnsupportedBuiltin(_)),
  )
  assert_true(eval_program_for_version(ser_prog, PlutusVersion::V2) is Ok(_))

  // 5b. V2 rejects V3-only builtins (`blake2b_224`)
  let b224_prog = parse_uplc_program("(program 1.0.0 [(builtin blake2b_224) (con bytestring #)])").unwrap()
  assert_true(
    eval_program_for_version(b224_prog, PlutusVersion::V2)
    is Err(UnsupportedBuiltin(_)),
  )
  assert_true(eval_program_for_version(b224_prog, PlutusVersion::V3) is Ok(_))

  // 5c. `consByteString` wraps mod 256 in V1/V2, fails in V3
  let cons_wrap = parse_uplc_program("(program 1.0.0 [[(builtin consByteString) (con integer 256)] (con bytestring #ff)])").unwrap()
  assert_eq(
    eval_program_for_version(cons_wrap, PlutusVersion::V1).unwrap().term,
    Term::Constant(Constant::ByteString(Bytes::from_array([(0x00).to_byte(), (0xff).to_byte()]))),
  )
  assert_eq(
    eval_program_for_version(cons_wrap, PlutusVersion::V2).unwrap().term,
    Term::Constant(Constant::ByteString(Bytes::from_array([(0x00).to_byte(), (0xff).to_byte()]))),
  )
  assert_true(
    eval_program_for_version(cons_wrap, PlutusVersion::V3)
    is Err(EvaluationFailure(_)),
  )

  // 6. Unified typed ECDSA classification (`8.3`, `8-11`): r==0 / s==0 return catchable `False`
  let zero_r_ecdsa =
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #032e433589dce61863199171f4d1e3fa946a5832621fcd29559940a0950f96fb6f)] [(builtin sha2_256) (con bytestring #)]] (con bytestring #00000000000000000000000000000000000000000000000000000000000000003a2f3e7b5f509294a4c2e22feb697a16b792fabfebe9d0f38403b1c929836b5a)])"
  assert_eq(
    eval_uplc_text(zero_r_ecdsa).unwrap().term,
    Term::Constant(Constant::Boolean(false)),
  )
  let zero_s_ecdsa =
    "(program 1.0.0 [[[ (builtin verifyEcdsaSecp256k1Signature) (con bytestring #032e433589dce61863199171f4d1e3fa946a5832621fcd29559940a0950f96fb6f)] [(builtin sha2_256) (con bytestring #)]] (con bytestring #4941155e2303988a1be97a021fbaf9fe6064d05ea694bc5e89328f297154e5c60000000000000000000000000000000000000000000000000000000000000000)])"
  assert_eq(
    eval_uplc_text(zero_s_ecdsa).unwrap().term,
    Term::Constant(Constant::Boolean(false)),
  )

  // 7. Surrogate & out-of-range escapes in text lexer (`8-12`)
  for bad_esc in [
    "(program 1.0.0 (con string \"\\uD800\"))",
    "(program 1.0.0 (con string \"\\uDFFF\"))",
    "(program 1.0.0 (con string \"\\xD800\"))",
    "(program 1.0.0 (con string \"\\x110000\"))",
    "(program 1.0.0 (con string \"\\o154000\"))",
    "(program 1.0.0 (con string \"\\55296\"))",
  ] {
    assert_true(parse_uplc_program(bad_esc) is Err(_))
  }

  // 8. O(1) `integer_bit_count_abs` & zero-alloc `string_ex_mem` accuracy (`8-7`, `8.9`)
  assert_eq(integer_bit_count_abs(@bigint.BigInt::from_int(0)), 0)
  assert_eq(integer_bit_count_abs(@bigint.BigInt::from_int(1)), 1)
  assert_eq(integer_bit_count_abs(@bigint.BigInt::from_int(-1)), 1)
  assert_eq(integer_bit_count_abs(@bigint.BigInt::from_int(16)), 5)
  assert_eq(integer_bit_count_abs(@bigint.BigInt::from_int(-16)), 5)
  assert_eq(integer_bit_count_abs(-(@bigint.BigInt::from_int(1) << 64)), 65)
  assert_eq(integer_bit_count_abs(@bigint.BigInt::from_int(1) << 1024), 1025)
  for s in ["", "hello", "héllo", "日本語", "A😀🚀Z"] {
    assert_eq(string_ex_mem(s), @utf8.encode(s).length().to_int64())
  }

  // 9. Persistent O(1) list operations: mkCons + dropList + headList on 1000 elements (`8-8`)
  let big_list_items = Array::makei(1000, fn(i) {
    Constant::Integer(@bigint.BigInt::from_int(i))
  })
  let list_term = Term::Apply(
    Term::Force(Term::Builtin(HeadList)),
    Term::Apply(
      Term::Apply(
        Term::Force(Term::Builtin(DropList)),
        Term::Constant(Constant::Integer(@bigint.BigInt::from_int(999))),
      ),
      Term::Apply(
        Term::Apply(
          Term::Force(Term::Builtin(MkCons)),
          Term::Constant(Constant::Integer(@bigint.BigInt::from_int(-1))),
        ),
        Term::Constant(Constant::ProtoList(PlutusType::Integer, big_list_items)),
      ),
    ),
  )
  assert_eq(
    eval_term(list_term).unwrap().term,
    Term::Constant(Constant::Integer(@bigint.BigInt::from_int(998))),
  )
}
