///|
/// CEK runtime values, persistent environments, error types, and Plutus V1/V2/V3 builtin implementations.

///|
#derive(Eq, Debug)
pub(all) enum CekError {
  EvaluationFailure(String)
  OutOfBudget(ExBudget)
  OpenTermEvaluated(Int)
  NonFunctionalApplication
  NonPolymorphicInstantiation
  NonConstrScrutinized
  MissingCaseBranch(UInt64)
  UnexpectedBuiltinTermArgument
  BuiltinTermArgumentExpected
  BuiltinError(String)
  UnsupportedBuiltin(String)
  DecodeError(String)
  ParseError(String)
}

///|
priv suberror EvalErr {
  EvalErr(CekError)
}

///|
fn[T] eval_fail(msg : String) -> T raise EvalErr {
  raise EvalErr(CekError::EvaluationFailure(msg))
}

///|
fn[T] builtin_fail(msg : String) -> T raise EvalErr {
  raise EvalErr(CekError::BuiltinError(msg))
}

///|
priv enum Env {
  Empty
  Extend(CekValue, Env)
}

///|
priv enum CekValue {
  Con(Constant)
  Delay(Term, Env)
  LamAbs(Term, Env)
  Constr(UInt64, Array[CekValue])
  BuiltinVal(DefaultFunction, Int, Array[CekValue])
}

///|
fn Env::lookup(self : Env, index : Int) -> CekValue? {
  if index <= 0 {
    return None
  }
  let mut cur = self
  let mut rem = index - 1
  while rem > 0 {
    match cur {
      Empty => return None
      Extend(_, next) => {
        cur = next
        rem = rem - 1
      }
    }
  }
  match cur {
    Empty => None
    Extend(v, _) => Some(v)
  }
}

///|
fn floor_div_mod(a : BigInt, b : BigInt) -> (BigInt, BigInt) raise EvalErr {
  if b == k_bigint_zero {
    eval_fail("division by zero")
  }
  let q = a / b
  let r = a % b
  if r != k_bigint_zero && (a < k_bigint_zero) != (b < k_bigint_zero) {
    (q - k_bigint_one, r + b)
  } else {
    (q, r)
  }
}

///|
fn trunc_div_mod(a : BigInt, b : BigInt) -> (BigInt, BigInt) raise EvalErr {
  if b == k_bigint_zero {
    eval_fail("division by zero")
  }
  (a / b, a % b)
}

///|
fn mod_pow_nonneg(
  base : BigInt,
  exp : BigInt,
  m : BigInt,
) -> BigInt raise EvalErr {
  let (_, init_b) = floor_div_mod(base, m)
  let mut b = init_b
  let mut e = exp
  let mut acc = k_bigint_one
  while e > k_bigint_zero {
    if (e & k_bigint_one) != k_bigint_zero {
      acc = (acc * b) % m
    }
    b = (b * b) % m
    e = e >> 1
  }
  acc
}

///|
fn mod_inverse_gcd(a : BigInt, m : BigInt) -> BigInt raise EvalErr {
  let (_, a_red) = floor_div_mod(a, m)
  let mut old_r = a_red
  let mut r = m
  let mut old_s = k_bigint_one
  let mut s = k_bigint_zero
  while r != k_bigint_zero {
    let q = old_r / r
    let rem = old_r % r
    old_r = r
    r = rem
    let next_s = old_s - q * s
    old_s = s
    s = next_s
  }
  if old_r != k_bigint_one {
    eval_fail("base is not invertible modulo modulus")
  }
  let (_, norm) = floor_div_mod(old_s, m)
  norm
}

///|
fn unwrap_constant(v : CekValue) -> Constant raise EvalErr {
  match v {
    Con(c) => c
    _ => builtin_fail("expected constant argument")
  }
}

///|
fn unwrap_int(v : CekValue) -> BigInt raise EvalErr {
  match v {
    Con(Integer(n)) => n
    _ => builtin_fail("expected integer constant")
  }
}

///|
fn unwrap_bytes(v : CekValue) -> Bytes raise EvalErr {
  match v {
    Con(ByteString(bs)) => bs
    _ => builtin_fail("expected bytestring constant")
  }
}

///|
fn unwrap_string(v : CekValue) -> String raise EvalErr {
  match v {
    Con(String(s)) => s
    _ => builtin_fail("expected string constant")
  }
}

///|
fn unwrap_bool(v : CekValue) -> Bool raise EvalErr {
  match v {
    Con(Boolean(b)) => b
    _ => builtin_fail("expected bool constant")
  }
}

///|
fn unwrap_unit(v : CekValue) -> Unit raise EvalErr {
  match v {
    Con(Unit) => ()
    _ => builtin_fail("expected unit constant")
  }
}

///|
fn unwrap_data(v : CekValue) -> PlutusData raise EvalErr {
  match v {
    Con(Data(d)) => d
    _ => builtin_fail("expected data constant")
  }
}

///|
fn unwrap_list(v : CekValue) -> (PlutusType, Array[Constant]) raise EvalErr {
  match v {
    Con(ProtoList(t, items)) => (t, items)
    _ => builtin_fail("expected list constant")
  }
}

///|
fn unwrap_array(v : CekValue) -> (PlutusType, Array[Constant]) raise EvalErr {
  match v {
    Con(ProtoArray(t, items)) => (t, items)
    _ => builtin_fail("expected array constant")
  }
}

///|
fn unwrap_pair(v : CekValue) -> (Constant, Constant) raise EvalErr {
  match v {
    Con(ProtoPair(_, _, a, b)) => (a, b)
    _ => builtin_fail("expected pair constant")
  }
}

///|
fn unwrap_value(v : CekValue) -> LedgerValue raise EvalErr {
  match v {
    Con(Value(lv)) => lv
    _ => builtin_fail("expected value constant")
  }
}

///|
fn arg_int_mem(v : CekValue) -> Int64 {
  match v {
    Con(Integer(n)) => integer_ex_mem(n)
    _ => 1L
  }
}

///|
fn arg_bs_mem(v : CekValue) -> Int64 {
  match v {
    Con(ByteString(bs)) => bytestring_ex_mem(bs)
    _ => 0L
  }
}

///|
fn arg_str_mem(v : CekValue) -> Int64 {
  match v {
    Con(String(s)) => string_ex_mem(s)
    _ => 0L
  }
}

///|
fn arg_data_mem(v : CekValue) -> Int64 {
  match v {
    Con(Data(d)) => data_ex_mem(d)
    _ => 4L
  }
}

///|
fn arg_data_nodes(v : CekValue) -> Int64 {
  match v {
    Con(Data(d)) => data_node_count(d)
    _ => 0L
  }
}

///|
fn arg_list_len(v : CekValue) -> Int64 {
  match v {
    Con(ProtoList(_, items)) => items.length().to_int64()
    _ => 0L
  }
}

///|
fn arg_val_size(v : CekValue) -> Int64 {
  match v {
    Con(Value(lv)) => lv.size.to_int64()
    _ => 0L
  }
}

///|
fn arg_val_depth(v : CekValue) -> Int64 {
  match v {
    Con(Value(lv)) => value_max_depth(lv)
    _ => 0L
  }
}

///|
fn arg_size_mem(v : CekValue) -> Int64 {
  match v {
    Con(Integer(n)) =>
      match bigint_to_i64_checked(n) {
        Some(iv) => size_ex_mem(iv)
        None => if n > k_bigint_zero { size_ex_mem(k_i64_max) } else { 0L }
      }
    _ => 0L
  }
}

///|
fn arg_int_literal(v : CekValue) -> Int64 {
  match v {
    Con(Integer(n)) => integer_costed_literally(n)
    _ => 0L
  }
}

///|
/// Extract `(s0, s1, s2)` ExMem cost inputs for a saturated builtin call.
fn builtin_cost_sizes(
  f : DefaultFunction,
  args : Array[CekValue],
) -> (Int64, Int64, Int64) {
  match f {
    AddInteger
    | SubtractInteger
    | MultiplyInteger
    | DivideInteger
    | QuotientInteger
    | RemainderInteger
    | ModInteger
    | EqualsInteger
    | LessThanInteger
    | LessThanEqualsInteger => (arg_int_mem(args[0]), arg_int_mem(args[1]), 0L)
    AppendByteString
    | EqualsByteString
    | LessThanByteString
    | LessThanEqualsByteString => (arg_bs_mem(args[0]), arg_bs_mem(args[1]), 0L)
    ConsByteString => (arg_int_mem(args[0]), arg_bs_mem(args[1]), 0L)
    SliceByteString =>
      (arg_int_mem(args[0]), arg_int_mem(args[1]), arg_bs_mem(args[2]))
    LengthOfByteString
    | Sha2_256
    | Sha3_256
    | Blake2b_256
    | Blake2b_224
    | Keccak_256
    | Ripemd_160
    | ComplementByteString
    | CountSetBits
    | FindFirstSetBit => (arg_bs_mem(args[0]), 0L, 0L)
    IndexByteString | ReadBit => (arg_bs_mem(args[0]), arg_int_mem(args[1]), 0L)
    ShiftByteString | RotateByteString =>
      (arg_bs_mem(args[0]), arg_int_literal(args[1]), 0L)
    DropList => (arg_int_literal(args[0]), arg_list_len(args[1]), 0L)
    ReplicateByte => (arg_size_mem(args[0]), arg_int_mem(args[1]), 0L)
    VerifyEd25519Signature
    | VerifyEcdsaSecp256k1Signature
    | VerifySchnorrSecp256k1Signature =>
      (arg_bs_mem(args[0]), arg_bs_mem(args[1]), arg_bs_mem(args[2]))
    AppendString | EqualsString => (arg_str_mem(args[0]), arg_str_mem(args[1]), 0L)
    EncodeUtf8 => (arg_str_mem(args[0]), 0L, 0L)
    DecodeUtf8 => (arg_bs_mem(args[0]), 0L, 0L)
    InsertCoin => (arg_val_depth(args[3]), 0L, 0L)
    EqualsData => (arg_data_mem(args[0]), arg_data_mem(args[1]), 0L)
    SerialiseData => (arg_data_mem(args[0]), 0L, 0L)
    IntegerToByteString =>
      (1L, arg_size_mem(args[1]), arg_int_mem(args[2]))
    ByteStringToInteger => (1L, arg_bs_mem(args[1]), 0L)
    AndByteString | OrByteString | XorByteString =>
      (1L, arg_bs_mem(args[1]), arg_bs_mem(args[2]))
    WriteBits => (arg_bs_mem(args[0]), arg_list_len(args[1]), 0L)
    ExpModInteger =>
      (arg_int_mem(args[0]), arg_int_mem(args[1]), arg_int_mem(args[2]))
    ListToArray => (arg_list_len(args[0]), 0L, 0L)
    LookupCoin =>
      (arg_bs_mem(args[0]), arg_bs_mem(args[1]), arg_val_depth(args[2]))
    UnionValue | ValueContains =>
      (arg_val_size(args[0]), arg_val_size(args[1]), 0L)
    ValueData => (arg_val_size(args[0]), 0L, 0L)
    UnValueData => (arg_data_nodes(args[0]), 0L, 0L)
    ScaleValue => (arg_int_mem(args[0]), arg_val_size(args[1]), 0L)
    Bls12_381_G1_scalarMul => (arg_int_mem(args[0]), 18L, 0L)
    Bls12_381_G2_scalarMul => (arg_int_mem(args[0]), 36L, 0L)
    Bls12_381_G1_hashToGroup | Bls12_381_G2_hashToGroup =>
      (arg_bs_mem(args[0]), arg_bs_mem(args[1]), 0L)
    Bls12_381_G1_multiScalarMul | Bls12_381_G2_multiScalarMul =>
      (arg_list_len(args[0]), arg_list_len(args[1]), 0L)
    _ => (0L, 0L, 0L)
  }
}

///|
fn eval_bitwise_combine(
  pad : Bool,
  a : Bytes,
  b : Bytes,
  op : Int,
) -> Bytes {
  let len = if pad {
    if a.length() > b.length() { a.length() } else { b.length() }
  } else {
    if a.length() < b.length() { a.length() } else { b.length() }
  }
  let pad_byte = if op == 0 { 0xff } else { 0x00 }
  let out = Array::makei(len, fn(i) {
    let ba = if i < a.length() { a[i].to_int() & 0xff } else { pad_byte }
    let bb = if i < b.length() { b[i].to_int() & 0xff } else { pad_byte }
    let res = if op == 0 {
      ba & bb
    } else if op == 1 {
      ba | bb
    } else {
      ba ^ bb
    }
    res.to_byte()
  })
  Bytes::from_array(out)
}

///|
fn popcount_byte(b : Int) -> Int {
  let mut v = b & 0xff
  let mut c = 0
  while v != 0 {
    c = c + (v & 1)
    v = v >> 1
  }
  c
}

///|
fn ctz_nonzero_byte(b : Int) -> Int {
  let mut v = b & 0xff
  let mut idx = 0
  while (v & 1) == 0 {
    v = v >> 1
    idx = idx + 1
  }
  idx
}

///|
/// Execute a saturated Plutus builtin (Conway / semantics C) given its arguments.
fn execute_builtin(
  f : DefaultFunction,
  args : Array[CekValue],
  logs : Array[String],
) -> CekValue raise EvalErr {
  match f {
    // --- Integers ---
    AddInteger => Con(Constant::Integer(unwrap_int(args[0]) + unwrap_int(args[1])))
    SubtractInteger =>
      Con(Constant::Integer(unwrap_int(args[0]) - unwrap_int(args[1])))
    MultiplyInteger =>
      Con(Constant::Integer(unwrap_int(args[0]) * unwrap_int(args[1])))
    DivideInteger => {
      let (q, _) = floor_div_mod(unwrap_int(args[0]), unwrap_int(args[1]))
      Con(Constant::Integer(q))
    }
    ModInteger => {
      let (_, r) = floor_div_mod(unwrap_int(args[0]), unwrap_int(args[1]))
      Con(Constant::Integer(r))
    }
    QuotientInteger => {
      let (q, _) = trunc_div_mod(unwrap_int(args[0]), unwrap_int(args[1]))
      Con(Constant::Integer(q))
    }
    RemainderInteger => {
      let (_, r) = trunc_div_mod(unwrap_int(args[0]), unwrap_int(args[1]))
      Con(Constant::Integer(r))
    }
    EqualsInteger =>
      Con(Constant::Boolean(unwrap_int(args[0]) == unwrap_int(args[1])))
    LessThanInteger =>
      Con(Constant::Boolean(unwrap_int(args[0]) < unwrap_int(args[1])))
    LessThanEqualsInteger =>
      Con(Constant::Boolean(unwrap_int(args[0]) <= unwrap_int(args[1])))
    ExpModInteger => {
      let base = unwrap_int(args[0])
      let exp = unwrap_int(args[1])
      let modulus = unwrap_int(args[2])
      if modulus <= k_bigint_zero {
        eval_fail("expModInteger modulus must be positive")
      }
      if modulus == k_bigint_one {
        return Con(Constant::Integer(k_bigint_zero))
      }
      if exp == k_bigint_zero {
        return Con(Constant::Integer(k_bigint_one))
      }
      if exp > k_bigint_zero {
        Con(Constant::Integer(mod_pow_nonneg(base, exp, modulus)))
      } else {
        if base == k_bigint_zero {
          eval_fail("expModInteger 0 with negative exponent")
        }
        let inv = mod_inverse_gcd(base, modulus)
        Con(Constant::Integer(mod_pow_nonneg(inv, -exp, modulus)))
      }
    }

    // --- ByteStrings ---
    AppendByteString => {
      let a = unwrap_bytes(args[0])
      let b = unwrap_bytes(args[1])
      let out = Array::makei(a.length() + b.length(), fn(i) {
        if i < a.length() { a[i] } else { b[i - a.length()] }
      })
      Con(Constant::ByteString(Bytes::from_array(out)))
    }
    ConsByteString => {
      let n = unwrap_int(args[0])
      let bs = unwrap_bytes(args[1])
      if n < k_bigint_zero || n > @bigint.BigInt::from_int(255) {
        eval_fail("consByteString byte out of 0..=255 range")
      }
      let byte_val = n.to_int()
      let out = Array::makei(bs.length() + 1, fn(i) {
        if i == 0 { byte_val.to_byte() } else { bs[i - 1] }
      })
      Con(Constant::ByteString(Bytes::from_array(out)))
    }
    SliceByteString => {
      let skip_bi = unwrap_int(args[0])
      let take_bi = unwrap_int(args[1])
      let bs = unwrap_bytes(args[2])
      let len = bs.length()
      let skip = if skip_bi <= k_bigint_zero {
        0
      } else if skip_bi >= @bigint.BigInt::from_int(len) {
        len
      } else {
        skip_bi.to_int()
      }
      let max_take = len - skip
      let take = if take_bi <= k_bigint_zero {
        0
      } else if take_bi >= @bigint.BigInt::from_int(max_take) {
        max_take
      } else {
        take_bi.to_int()
      }
      let out = Array::makei(take, fn(i) { bs[skip + i] })
      Con(Constant::ByteString(Bytes::from_array(out)))
    }
    LengthOfByteString =>
      Con(Constant::Integer(@bigint.BigInt::from_int(unwrap_bytes(args[0]).length())))
    IndexByteString => {
      let bs = unwrap_bytes(args[0])
      let idx_bi = unwrap_int(args[1])
      if idx_bi < k_bigint_zero || idx_bi >= @bigint.BigInt::from_int(bs.length()) {
        eval_fail("indexByteString index out of bounds")
      }
      Con(Constant::Integer(@bigint.BigInt::from_int(bs[idx_bi.to_int()].to_int() & 0xff)))
    }
    EqualsByteString =>
      Con(Constant::Boolean(unwrap_bytes(args[0]) == unwrap_bytes(args[1])))
    LessThanByteString =>
      Con(
        Constant::Boolean(
          compare_bytes(unwrap_bytes(args[0]), unwrap_bytes(args[1])) < 0,
        ),
      )
    LessThanEqualsByteString =>
      Con(
        Constant::Boolean(
          compare_bytes(unwrap_bytes(args[0]), unwrap_bytes(args[1])) <= 0,
        ),
      )

    // --- Cryptography ---
    Sha2_256 => Con(Constant::ByteString(@ccodec.sha256_bytes(unwrap_bytes(args[0]))))
    Sha3_256 => Con(Constant::ByteString(sha3_256(unwrap_bytes(args[0]))))
    Blake2b_256 => Con(Constant::ByteString(blake2b_256(unwrap_bytes(args[0]))))
    Blake2b_224 => Con(Constant::ByteString(blake2b_224(unwrap_bytes(args[0]))))
    Keccak_256 => Con(Constant::ByteString(keccak_256(unwrap_bytes(args[0]))))
    Ripemd_160 => Con(Constant::ByteString(ripemd_160(unwrap_bytes(args[0]))))
    VerifyEd25519Signature => {
      let pk = unwrap_bytes(args[0])
      let msg = unwrap_bytes(args[1])
      let sig = unwrap_bytes(args[2])
      if pk.length() != 32 || sig.length() != 64 {
        eval_fail("verifyEd25519Signature invalid key or signature length")
      }
      match @cexec.ed25519_verify_strict(pk, msg, sig) {
        Ok(_) => Con(Constant::Boolean(true))
        Err(_) => Con(Constant::Boolean(false))
      }
    }
    VerifyEcdsaSecp256k1Signature => {
      let pk = unwrap_bytes(args[0])
      let digest = unwrap_bytes(args[1])
      let sig = unwrap_bytes(args[2])
      match @ecdsa.verify_secp256k1_cip49(pk, digest, sig) {
        Valid => Con(Constant::Boolean(true))
        MalformedInputError(_, detail) => eval_fail(detail)
        InvalidSignature(reason) =>
          if reason == "ZeroComponent" || reason == "OutOfRangeComponent" {
            eval_fail("ecdsa invalid scalar component: " + reason)
          } else {
            Con(Constant::Boolean(false))
          }
      }
    }
    VerifySchnorrSecp256k1Signature => {
      let pk = unwrap_bytes(args[0])
      let msg = unwrap_bytes(args[1])
      let sig = unwrap_bytes(args[2])
      match @ecdsa.verify_schnorr_secp256k1_bip340(pk, msg, sig) {
        Valid => Con(Constant::Boolean(true))
        MalformedInputError(_, detail) => eval_fail(detail)
        InvalidSignature(_) => Con(Constant::Boolean(false))
      }
    }

    // --- Strings ---
    AppendString => Con(Constant::String(unwrap_string(args[0]) + unwrap_string(args[1])))
    EqualsString =>
      Con(Constant::Boolean(unwrap_string(args[0]) == unwrap_string(args[1])))
    EncodeUtf8 => Con(Constant::ByteString(@utf8.encode(unwrap_string(args[0]))))
    DecodeUtf8 => {
      let bs = unwrap_bytes(args[0])
      try {
        Con(Constant::String(strict_utf8_decode(bs)))
      } catch {
        Syntax(e) => eval_fail(e)
        FreeVar(_, m) => eval_fail(m)
      }
    }

    // --- Control & Polymorphic ---
    IfThenElse => if unwrap_bool(args[0]) { args[1] } else { args[2] }
    ChooseUnit => {
      unwrap_unit(args[0])
      args[1]
    }
    Trace => {
      logs.push(unwrap_string(args[0]))
      args[1]
    }
    FstPair => {
      let (fst, _) = unwrap_pair(args[0])
      Con(fst)
    }
    SndPair => {
      let (_, snd) = unwrap_pair(args[0])
      Con(snd)
    }
    ChooseList => {
      let (_, items) = unwrap_list(args[0])
      if items.length() == 0 { args[1] } else { args[2] }
    }
    MkCons => {
      let elem = unwrap_constant(args[0])
      let (elem_t, items) = unwrap_list(args[1])
      if elem.type_of() != elem_t {
        eval_fail("mkCons element type mismatch")
      }
      let out = Array::makei(items.length() + 1, fn(i) {
        if i == 0 { elem } else { items[i - 1] }
      })
      Con(Constant::ProtoList(elem_t, out))
    }
    HeadList => {
      let (_, items) = unwrap_list(args[0])
      if items.length() == 0 {
        eval_fail("headList on empty list")
      }
      Con(items[0])
    }
    TailList => {
      let (elem_t, items) = unwrap_list(args[0])
      if items.length() == 0 {
        eval_fail("tailList on empty list")
      }
      Con(Constant::ProtoList(elem_t, Array::makei(items.length() - 1, fn(i) { items[i + 1] })))
    }
    NullList => {
      let (_, items) = unwrap_list(args[0])
      Con(Constant::Boolean(items.length() == 0))
    }
    DropList => {
      let n = unwrap_int(args[0])
      let (elem_t, items) = unwrap_list(args[1])
      let len = items.length()
      let drop_n = if n <= k_bigint_zero {
        0
      } else if n >= @bigint.BigInt::from_int(len) {
        len
      } else {
        n.to_int()
      }
      Con(
        Constant::ProtoList(
          elem_t,
          Array::makei(len - drop_n, fn(i) { items[drop_n + i] }),
        ),
      )
    }
    LengthOfArray => {
      let (_, items) = unwrap_array(args[0])
      Con(Constant::Integer(@bigint.BigInt::from_int(items.length())))
    }
    ListToArray => {
      let (elem_t, items) = unwrap_list(args[0])
      Con(Constant::ProtoArray(elem_t, items))
    }
    IndexArray => {
      let (_, items) = unwrap_array(args[0])
      let idx_bi = unwrap_int(args[1])
      if idx_bi < k_bigint_zero || idx_bi >= @bigint.BigInt::from_int(items.length()) {
        eval_fail("indexArray index out of bounds")
      }
      Con(items[idx_bi.to_int()])
    }

    // --- PlutusData ---
    ChooseData =>
      match unwrap_data(args[0]) {
        Constr(_, _) => args[1]
        Map(_) => args[2]
        List(_) => args[3]
        I(_) => args[4]
        B(_) => args[5]
      }
    ConstrData => {
      let tag_bi = unwrap_int(args[0])
      let tag = match bigint_nonneg_to_uint64_opt(tag_bi) {
        Some(v) => v
        None => eval_fail("constrData tag out of u64 range")
      }
      let (elem_t, items) = unwrap_list(args[1])
      if elem_t != PlutusType::Data {
        eval_fail("constrData expected list data")
      }
      let fields : Array[PlutusData] = []
      for c in items {
        match c {
          Data(pd) => fields.push(pd)
          _ => eval_fail("constrData element not Data")
        }
      }
      Con(Constant::Data(PlutusData::Constr(tag, fields)))
    }
    MapData => {
      let (elem_t, items) = unwrap_list(args[0])
      if elem_t != PlutusType::Pair(PlutusType::Data, PlutusType::Data) {
        eval_fail("mapData expected list (pair data data)")
      }
      let pairs : Array[(PlutusData, PlutusData)] = []
      for c in items {
        match c {
          ProtoPair(_, _, Data(k), Data(v)) => pairs.push((k, v))
          _ => eval_fail("mapData element not pair of Data")
        }
      }
      Con(Constant::Data(PlutusData::Map(pairs)))
    }
    ListData => {
      let (elem_t, items) = unwrap_list(args[0])
      if elem_t != PlutusType::Data {
        eval_fail("listData expected list data")
      }
      let list_items : Array[PlutusData] = []
      for c in items {
        match c {
          Data(pd) => list_items.push(pd)
          _ => eval_fail("listData element not Data")
        }
      }
      Con(Constant::Data(PlutusData::List(list_items)))
    }
    IData => Con(Constant::Data(PlutusData::I(unwrap_int(args[0]))))
    BData => Con(Constant::Data(PlutusData::B(unwrap_bytes(args[0]))))
    UnConstrData =>
      match unwrap_data(args[0]) {
        Constr(tag, fields) => {
          let field_consts = fields.map(fn(pd) { Constant::Data(pd) })
          Con(
            Constant::ProtoPair(
              PlutusType::Integer,
              PlutusType::List(PlutusType::Data),
              Constant::Integer(uint64_to_bigint(tag)),
              Constant::ProtoList(PlutusType::Data, field_consts),
            ),
          )
        }
        _ => eval_fail("unConstrData expected Constr")
      }
    UnMapData =>
      match unwrap_data(args[0]) {
        Map(pairs) => {
          let items = pairs.map(fn(p) {
            Constant::ProtoPair(
              PlutusType::Data,
              PlutusType::Data,
              Constant::Data(p.0),
              Constant::Data(p.1),
            )
          })
          Con(
            Constant::ProtoList(
              PlutusType::Pair(PlutusType::Data, PlutusType::Data),
              items,
            ),
          )
        }
        _ => eval_fail("unMapData expected Map")
      }
    UnListData =>
      match unwrap_data(args[0]) {
        List(items) =>
          Con(
            Constant::ProtoList(
              PlutusType::Data,
              items.map(fn(pd) { Constant::Data(pd) }),
            ),
          )
        _ => eval_fail("unListData expected List")
      }
    UnIData =>
      match unwrap_data(args[0]) {
        I(n) => Con(Constant::Integer(n))
        _ => eval_fail("unIData expected I")
      }
    UnBData =>
      match unwrap_data(args[0]) {
        B(bs) => Con(Constant::ByteString(bs))
        _ => eval_fail("unBData expected B")
      }
    EqualsData =>
      Con(Constant::Boolean(unwrap_data(args[0]) == unwrap_data(args[1])))
    MkPairData =>
      Con(
        Constant::ProtoPair(
          PlutusType::Data,
          PlutusType::Data,
          Constant::Data(unwrap_data(args[0])),
          Constant::Data(unwrap_data(args[1])),
        ),
      )
    MkNilData => {
      unwrap_unit(args[0])
      Con(Constant::ProtoList(PlutusType::Data, []))
    }
    MkNilPairData => {
      unwrap_unit(args[0])
      Con(
        Constant::ProtoList(
          PlutusType::Pair(PlutusType::Data, PlutusType::Data),
          [],
        ),
      )
    }
    SerialiseData =>
      Con(Constant::ByteString(encode_plutus_data_cbor(unwrap_data(args[0]))))

    // --- Bitwise CIP-121 / 122 / 123 ---
    IntegerToByteString => {
      let endianness = unwrap_bool(args[0])
      let width_bi = unwrap_int(args[1])
      let input = unwrap_int(args[2])
      if input < k_bigint_zero {
        eval_fail("integerToByteString negative integer")
      }
      if width_bi < k_bigint_zero || width_bi > @bigint.BigInt::from_int(8192) {
        eval_fail("integerToByteString width out of 0..=8192 range")
      }
      let req_width = width_bi.to_int()
      if input == k_bigint_zero {
        return Con(Constant::ByteString(Bytes::make(req_width, (0).to_byte())))
      }
      let max_bytes = if req_width == 0 { 8192 } else { req_width }
      if integer_bit_count_abs(input) > 8 * max_bytes {
        eval_fail("integerToByteString output exceeds width limit")
      }
      let sig = bigint_nonneg_to_be_bytes_min(input, true)
      let out_len = if req_width > 0 { req_width } else { sig.length() }
      let out = Array::make(out_len, (0).to_byte())
      if endianness {
        let pad = out_len - sig.length()
        for i = 0; i < sig.length(); i = i + 1 {
          out[pad + i] = sig[i]
        }
      } else {
        for i = 0; i < sig.length(); i = i + 1 {
          out[i] = sig[sig.length() - 1 - i]
        }
      }
      Con(Constant::ByteString(Bytes::from_array(out)))
    }
    ByteStringToInteger => {
      let endianness = unwrap_bool(args[0])
      let bs = unwrap_bytes(args[1])
      let mut acc = k_bigint_zero
      if endianness {
        acc = be_bytes_to_bigint(bs)
      } else {
        let mut i = bs.length() - 1
        while i >= 0 {
          acc = (acc << 8) + @bigint.BigInt::from_int(bs[i].to_int() & 0xff)
          i = i - 1
        }
      }
      Con(Constant::Integer(acc))
    }
    AndByteString =>
      Con(
        Constant::ByteString(
          eval_bitwise_combine(
            unwrap_bool(args[0]),
            unwrap_bytes(args[1]),
            unwrap_bytes(args[2]),
            0,
          ),
        ),
      )
    OrByteString =>
      Con(
        Constant::ByteString(
          eval_bitwise_combine(
            unwrap_bool(args[0]),
            unwrap_bytes(args[1]),
            unwrap_bytes(args[2]),
            1,
          ),
        ),
      )
    XorByteString =>
      Con(
        Constant::ByteString(
          eval_bitwise_combine(
            unwrap_bool(args[0]),
            unwrap_bytes(args[1]),
            unwrap_bytes(args[2]),
            2,
          ),
        ),
      )
    ComplementByteString => {
      let a = unwrap_bytes(args[0])
      Con(
        Constant::ByteString(
          Bytes::from_array(
            Array::makei(a.length(), fn(i) {
              ((a[i].to_int() & 0xff) ^ 0xff).to_byte()
            }),
          ),
        ),
      )
    }
    ReadBit => {
      let bs = unwrap_bytes(args[0])
      let idx_bi = unwrap_int(args[1])
      let total_bits = bs.length() * 8
      if idx_bi < k_bigint_zero || idx_bi >= @bigint.BigInt::from_int(total_bits) {
        eval_fail("readBit index out of bounds")
      }
      let bit_idx = idx_bi.to_int()
      let byte_idx = bs.length() - 1 - bit_idx / 8
      let is_set = (((bs[byte_idx].to_int() & 0xff) >> (bit_idx % 8)) & 1) == 1
      Con(Constant::Boolean(is_set))
    }
    WriteBits => {
      let bs = unwrap_bytes(args[0])
      let (elem_t, indices) = unwrap_list(args[1])
      if elem_t != PlutusType::Integer {
        builtin_fail("writeBits expected list integer")
      }
      let set_bit = unwrap_bool(args[2])
      let total_bits = bs.length() * 8
      let out = Array::makei(bs.length(), fn(i) { bs[i].to_int() & 0xff })
      for idx_c in indices {
        let idx_bi = match idx_c {
          Integer(v) => v
          _ => builtin_fail("writeBits expected integer index")
        }
        if idx_bi < k_bigint_zero || idx_bi >= @bigint.BigInt::from_int(total_bits) {
          eval_fail("writeBits index out of bounds")
        }
        let bit_idx = idx_bi.to_int()
        let byte_idx = bs.length() - 1 - bit_idx / 8
        let mask = 1 << (bit_idx % 8)
        out[byte_idx] = if set_bit {
          out[byte_idx] | mask
        } else {
          out[byte_idx] & (0xff ^ mask)
        }
      }
      Con(Constant::ByteString(Bytes::from_array(out.map(fn(x) { x.to_byte() }))))
    }
    ReplicateByte => {
      let size_bi = unwrap_int(args[0])
      let byte_bi = unwrap_int(args[1])
      if size_bi < k_bigint_zero || size_bi > @bigint.BigInt::from_int(8192) {
        eval_fail("replicateByte size out of 0..=8192 range")
      }
      if byte_bi < k_bigint_zero || byte_bi > @bigint.BigInt::from_int(255) {
        eval_fail("replicateByte byte out of 0..=255 range")
      }
      Con(
        Constant::ByteString(
          Bytes::make(size_bi.to_int(), byte_bi.to_int().to_byte()),
        ),
      )
    }
    ShiftByteString => {
      let bs = unwrap_bytes(args[0])
      let shift_bi = unwrap_int(args[1])
      let n = bs.length()
      if n == 0 {
        return Con(Constant::ByteString(bs))
      }
      let total_bits = n * 8
      let abs_bi = if shift_bi < k_bigint_zero { -shift_bi } else { shift_bi }
      if abs_bi >= @bigint.BigInt::from_int(total_bits) {
        return Con(Constant::ByteString(Bytes::make(n, (0).to_byte())))
      }
      let shift_amt = shift_bi.to_int()
      if shift_amt == 0 {
        return Con(Constant::ByteString(bs))
      }
      let abs_shift = if shift_amt < 0 { -shift_amt } else { shift_amt }
      let out = Array::make(n, 0)
      for i = 0; i < total_bits; i = i + 1 {
        if shift_amt < 0 && i < abs_shift {
          continue
        }
        let src = if shift_amt > 0 { i + abs_shift } else { i - abs_shift }
        if src >= total_bits {
          continue
        }
        let sb = (bs[src / 8].to_int() & 0xff) >> (7 - src % 8)
        if (sb & 1) != 0 {
          out[i / 8] = out[i / 8] | (1 << (7 - i % 8))
        }
      }
      Con(Constant::ByteString(Bytes::from_array(out.map(fn(x) { x.to_byte() }))))
    }
    RotateByteString => {
      let bs = unwrap_bytes(args[0])
      let shift_bi = unwrap_int(args[1])
      let n = bs.length()
      if n == 0 {
        return Con(Constant::ByteString(bs))
      }
      let (_, norm_bi) = floor_div_mod(shift_bi, @bigint.BigInt::from_int(n * 8))
      let norm = norm_bi.to_int()
      if norm == 0 {
        return Con(Constant::ByteString(bs))
      }
      let byte_shift = norm / 8
      let bit_shift = norm % 8
      let out = Array::makei(n, fn(i) {
        let src = (i + byte_shift) % n
        let next = (src + 1) % n
        let b_cur = bs[src].to_int() & 0xff
        let b_nxt = bs[next].to_int() & 0xff
        if bit_shift == 0 {
          b_cur.to_byte()
        } else {
          (((b_cur << bit_shift) | (b_nxt >> (8 - bit_shift))) & 0xff).to_byte()
        }
      })
      Con(Constant::ByteString(Bytes::from_array(out)))
    }
    CountSetBits => {
      let bs = unwrap_bytes(args[0])
      let mut count = 0
      for b in bs {
        count = count + popcount_byte(b.to_int() & 0xff)
      }
      Con(Constant::Integer(@bigint.BigInt::from_int(count)))
    }
    FindFirstSetBit => {
      let bs = unwrap_bytes(args[0])
      let len = bs.length()
      let mut byte_idx = len - 1
      while byte_idx >= 0 {
        let v = bs[byte_idx].to_int() & 0xff
        if v != 0 {
          return Con(
            Constant::Integer(
              @bigint.BigInt::from_int((len - 1 - byte_idx) * 8 + ctz_nonzero_byte(v)),
            ),
          )
        }
        byte_idx = byte_idx - 1
      }
      Con(Constant::Integer(@bigint.BigInt::from_int(-1)))
    }

    // --- Ledger Value (CIP-153) ---
    InsertCoin => {
      let ccy = unwrap_bytes(args[0])
      let tok = unwrap_bytes(args[1])
      let qty = unwrap_int(args[2])
      let lv = unwrap_value(args[3])
      match lv.insert_coin(ccy, tok, qty) {
        Err(e) => eval_fail(e)
        Ok(nv) => Con(Constant::Value(nv))
      }
    }
    LookupCoin =>
      Con(
        Constant::Integer(
          unwrap_value(args[2]).lookup_coin(unwrap_bytes(args[0]), unwrap_bytes(args[1])),
        ),
      )
    UnionValue =>
      match LedgerValue::union_value(unwrap_value(args[0]), unwrap_value(args[1])) {
        Err(e) => eval_fail(e)
        Ok(nv) => Con(Constant::Value(nv))
      }
    ValueContains =>
      match LedgerValue::contains(unwrap_value(args[0]), unwrap_value(args[1])) {
        Err(e) => eval_fail(e)
        Ok(res) => Con(Constant::Boolean(res))
      }
    ValueData => Con(Constant::Data(unwrap_value(args[0]).to_data()))
    UnValueData =>
      match LedgerValue::from_data(unwrap_data(args[0])) {
        Err(e) => eval_fail(e)
        Ok(lv) => Con(Constant::Value(lv))
      }
    ScaleValue =>
      match LedgerValue::scale(unwrap_int(args[0]), unwrap_value(args[1])) {
        Err(e) => eval_fail(e)
        Ok(nv) => Con(Constant::Value(nv))
      }

    // --- BLS12-381 (honestly marked unsupported until BLS12-381 curve engine exists) ---
    Bls12_381_G1_add
    | Bls12_381_G1_neg
    | Bls12_381_G1_scalarMul
    | Bls12_381_G1_equal
    | Bls12_381_G1_compress
    | Bls12_381_G1_uncompress
    | Bls12_381_G1_hashToGroup
    | Bls12_381_G1_multiScalarMul
    | Bls12_381_G2_add
    | Bls12_381_G2_neg
    | Bls12_381_G2_scalarMul
    | Bls12_381_G2_equal
    | Bls12_381_G2_compress
    | Bls12_381_G2_uncompress
    | Bls12_381_G2_hashToGroup
    | Bls12_381_G2_multiScalarMul
    | Bls12_381_millerLoop
    | Bls12_381_mulMlResult
    | Bls12_381_finalVerify => raise EvalErr(CekError::UnsupportedBuiltin(f.name()))
  }
}
