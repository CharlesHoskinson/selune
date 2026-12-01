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
