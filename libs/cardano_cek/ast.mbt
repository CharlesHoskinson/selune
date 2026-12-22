///|
/// Cardano Untyped Plutus Core (UPLC) AST, types, constants, PlutusData, and ledger Values.

///|
pub type BigInt = @bigint.BigInt

///|
priv suberror CodecErr {
  Syntax(String)
  FreeVar(Int, String)
}

///|
fn[T] codec_err(msg : String) -> T raise CodecErr {
  raise Syntax(msg)
}

///|
let k_bigint_zero : BigInt = @bigint.BigInt::from_int(0)

///|
let k_bigint_one : BigInt = @bigint.BigInt::from_int(1)

///|
let k_i128_limit_pos : BigInt = k_bigint_one << 127

///|
let k_min_i128 : BigInt = -k_i128_limit_pos

///|
let k_max_i128 : BigInt = k_i128_limit_pos - k_bigint_one

///|
let k_bigint_u64_limit : BigInt = k_bigint_one << 64

///|
fn bigint_nonneg_to_be_bytes_min(n : BigInt, allow_empty : Bool) -> Bytes {
  if n == k_bigint_zero {
    return if allow_empty {
      Bytes::make(0, (0).to_byte())
    } else {
      Bytes::make(1, (0).to_byte())
    }
  }
  n.to_octets()
}

///|
fn bigint_nonneg_to_uint64_opt(n : BigInt) -> UInt64? {
  if n < k_bigint_zero || n >= k_bigint_u64_limit {
    return None
  }
  Some(n.to_uint64())
}

///|
fn uint64_to_bigint(v : UInt64) -> BigInt {
  @bigint.BigInt::from_uint64(v)
}

///|
fn be_bytes_to_bigint(bs : Bytes) -> BigInt {
  if bs.length() == 0 {
    return k_bigint_zero
  }
  @bigint.BigInt::from_octets(bs[:])
}

///|
fn le_bytes_to_bigint(bs : Bytes) -> BigInt {
  let len = bs.length()
  if len == 0 {
    return k_bigint_zero
  }
  let be = Bytes::makei(len, fn(i) { bs[len - 1 - i] })
  @bigint.BigInt::from_octets(be[:])
}

///|
#derive(Eq, Debug)
pub(all) struct Version {
  major : UInt
  minor : UInt
  patch : UInt
}

///|
pub fn Version::new(major : UInt, minor : UInt, patch : UInt) -> Version {
  { major, minor, patch }
}

///|
pub fn Version::v1_0_0() -> Version {
  { major: 1U, minor: 0U, patch: 0U }
}

///|
pub fn Version::v1_1_0() -> Version {
  { major: 1U, minor: 1U, patch: 0U }
}

///|
/// True iff this UPLC program version enables Sums-of-Products (`constr`/`case`, >= 1.1.0).
pub fn Version::supports_sop(self : Version) -> Bool {
  self.major > 1U || (self.major == 1U && self.minor >= 1U)
}

///|
/// Cardano Plutus ledger language version controlling allowed UPLC versions, syntax, builtins,
/// builtin semantic variants, and active cost models.
#derive(Eq, Debug)
pub(all) enum PlutusVersion {
  V1
  V2
  V3
}

///|
pub fn PlutusVersion::allows_program_version(
  self : PlutusVersion,
  v : Version,
) -> Bool {
  match self {
    V1 | V2 => v.major == 1U && v.minor == 0U && v.patch == 0U
    V3 => v.major == 1U && v.minor <= 1U && v.patch == 0U
  }
}

///|
pub fn PlutusVersion::allows_sop(self : PlutusVersion) -> Bool {
  match self {
    V3 => true
    V1 | V2 => false
  }
}

///|
pub fn DefaultFunction::is_bls(self : DefaultFunction) -> Bool {
  let tag = self.to_tag()
  (tag >= 54 && tag <= 70) || tag == 92 || tag == 93
}

///|
pub fn PlutusVersion::allows_builtin(
  self : PlutusVersion,
  f : DefaultFunction,
) -> Bool {
  let tag = f.to_tag()
  match self {
    V1 => tag >= 0 && tag <= 50
    V2 => tag >= 0 && tag <= 53
    V3 => tag >= 0 && tag <= 100
  }
}

///|
pub fn PlutusVersion::allows_constant_type(
  self : PlutusVersion,
  typ : PlutusType,
) -> Bool {
  let stack : Array[PlutusType] = [typ]
  while stack.length() > 0 {
    match stack.pop() {
      None => break
      Some(t) =>
        match t {
          Bool | Integer | String | ByteString | Unit | Data => ()
          List(inner) => stack.push(inner)
          Pair(a, b) => {
            stack.push(a)
            stack.push(b)
          }
          Array(inner) =>
            match self {
              V3 => stack.push(inner)
              V1 | V2 => return false
            }
          Value =>
            match self {
              V3 => ()
              V1 | V2 => return false
            }
          Bls12_381_G1_Element | Bls12_381_G2_Element | Bls12_381_MlResult =>
            return false
        }
    }
  }
  true
}

///|
#derive(Eq, Debug)
pub(all) enum PlutusType {
  Bool
  Integer
  String
  ByteString
  Unit
  List(PlutusType)
  Array(PlutusType)
  Pair(PlutusType, PlutusType)
  Data
  Bls12_381_G1_Element
  Bls12_381_G2_Element
  Bls12_381_MlResult
  Value
}

///|
#derive(Eq, Debug)
pub(all) enum PlutusData {
  Constr(UInt64, Array[PlutusData])
  Map(Array[(PlutusData, PlutusData)])
  List(Array[PlutusData])
  I(BigInt)
  B(Bytes)
}

///|
/// Compare two byte strings lexicographically by unsigned byte value.
fn compare_bytes(a : Bytes, b : Bytes) -> Int {
  let min_len = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < min_len; i = i + 1 {
    let ba = a[i].to_int() & 0xff
    let bb = b[i].to_int() & 0xff
    if ba < bb {
      return -1
    }
    if ba > bb {
      return 1
    }
  }
  if a.length() < b.length() {
    -1
  } else if a.length() > b.length() {
    1
  } else {
    0
  }
}

///|
#derive(Eq, Debug)
pub(all) struct LedgerTokenEntry {
  name : Bytes
  quantity : BigInt
}

///|
#derive(Eq, Debug)
pub(all) struct LedgerCurrencyEntry {
  currency : Bytes
  tokens : Array[LedgerTokenEntry]
}

///|
#derive(Eq, Debug)
pub(all) struct LedgerValue {
  entries : Array[LedgerCurrencyEntry]
  size : Int
}

///|
pub fn LedgerValue::empty() -> LedgerValue {
  { entries: [], size: 0 }
}

///|
fn is_valid_value_quantity(n : BigInt) -> Bool {
  n >= k_min_i128 && n <= k_max_i128
}

///|
pub fn LedgerValue::lookup_coin(
  self : LedgerValue,
  ccy : Bytes,
  tok : Bytes,
) -> BigInt {
  for entry in self.entries {
    let cmp = compare_bytes(entry.currency, ccy)
    if cmp == 0 {
      for token in entry.tokens {
        let tcmp = compare_bytes(token.name, tok)
        if tcmp == 0 {
          return token.quantity
        }
        if tcmp > 0 {
          return @bigint.BigInt::from_int(0)
        }
      }
      return @bigint.BigInt::from_int(0)
    }
    if cmp > 0 {
      return @bigint.BigInt::from_int(0)
    }
  }
  @bigint.BigInt::from_int(0)
}

///|
pub fn LedgerValue::insert_coin(
  self : LedgerValue,
  ccy : Bytes,
  tok : Bytes,
  qty : BigInt,
) -> Result[LedgerValue, String] {
  if !is_valid_value_quantity(qty) {
    return Err("value quantity out of 128-bit signed range")
  }
  let zero = @bigint.BigInt::from_int(0)
  if ccy.length() > 32 || tok.length() > 32 {
    if qty == zero {
      return Ok(self)
    }
    return Err("currency or token name exceeds 32 bytes")
  }
  let new_entries : Array[LedgerCurrencyEntry] = []
  let mut found_ccy = false
  for entry in self.entries {
    let cmp = compare_bytes(entry.currency, ccy)
    if cmp < 0 {
      new_entries.push(entry)
    } else if cmp == 0 {
      found_ccy = true
      let new_tokens : Array[LedgerTokenEntry] = []
      let mut found_tok = false
      for token in entry.tokens {
        let tcmp = compare_bytes(token.name, tok)
        if tcmp < 0 {
          new_tokens.push(token)
        } else if tcmp == 0 {
          found_tok = true
          if qty != zero {
            new_tokens.push({ name: tok, quantity: qty })
          }
        } else {
          if !found_tok {
            found_tok = true
            if qty != zero {
              new_tokens.push({ name: tok, quantity: qty })
            }
          }
          new_tokens.push(token)
        }
      }
      if !found_tok && qty != zero {
        new_tokens.push({ name: tok, quantity: qty })
      }
      if new_tokens.length() > 0 {
        new_entries.push({ currency: entry.currency, tokens: new_tokens })
      }
    } else {
      if !found_ccy {
        found_ccy = true
        if qty != zero {
          new_entries.push({
            currency: ccy,
            tokens: [{ name: tok, quantity: qty }],
          })
        }
      }
      new_entries.push(entry)
    }
  }
  if !found_ccy && qty != zero {
    new_entries.push({
      currency: ccy,
      tokens: [{ name: tok, quantity: qty }],
    })
  }
  let mut total_size = 0
  for e in new_entries {
    total_size = total_size + e.tokens.length()
  }
  Ok({ entries: new_entries, size: total_size })
}

///|
fn merge_tokens(
  t1 : Array[LedgerTokenEntry],
  t2 : Array[LedgerTokenEntry],
) -> Result[Array[LedgerTokenEntry], String] {
  let zero = @bigint.BigInt::from_int(0)
  let out : Array[LedgerTokenEntry] = []
  let mut i = 0
  let mut j = 0
  while i < t1.length() && j < t2.length() {
    let cmp = compare_bytes(t1[i].name, t2[j].name)
    if cmp < 0 {
      out.push(t1[i])
      i = i + 1
    } else if cmp > 0 {
      out.push(t2[j])
      j = j + 1
    } else {
      let sum = t1[i].quantity + t2[j].quantity
      if !is_valid_value_quantity(sum) {
        return Err("value union overflow")
      }
      if sum != zero {
        out.push({ name: t1[i].name, quantity: sum })
      }
      i = i + 1
      j = j + 1
    }
  }
  while i < t1.length() {
    out.push(t1[i])
    i = i + 1
  }
  while j < t2.length() {
    out.push(t2[j])
    j = j + 1
  }
  Ok(out)
}

///|
pub fn LedgerValue::union_value(
  v1 : LedgerValue,
  v2 : LedgerValue,
) -> Result[LedgerValue, String] {
  let out : Array[LedgerCurrencyEntry] = []
  let mut i = 0
  let mut j = 0
  while i < v1.entries.length() && j < v2.entries.length() {
    let cmp = compare_bytes(v1.entries[i].currency, v2.entries[j].currency)
    if cmp < 0 {
      out.push(v1.entries[i])
      i = i + 1
    } else if cmp > 0 {
      out.push(v2.entries[j])
      j = j + 1
    } else {
      match merge_tokens(v1.entries[i].tokens, v2.entries[j].tokens) {
        Err(e) => return Err(e)
        Ok(merged) => {
          if merged.length() > 0 {
            out.push({ currency: v1.entries[i].currency, tokens: merged })
          }
          i = i + 1
          j = j + 1
        }
      }
    }
  }
  while i < v1.entries.length() {
    out.push(v1.entries[i])
    i = i + 1
  }
  while j < v2.entries.length() {
    out.push(v2.entries[j])
    j = j + 1
  }
  let mut total_size = 0
  for e in out {
    total_size = total_size + e.tokens.length()
  }
  Ok({ entries: out, size: total_size })
}

///|
pub fn LedgerValue::contains(
  v1 : LedgerValue,
  v2 : LedgerValue,
) -> Result[Bool, String] {
  let zero = @bigint.BigInt::from_int(0)
  for entry in v1.entries {
    for tok in entry.tokens {
      if tok.quantity < zero {
        return Err("valueContains negative quantity in lhs")
      }
    }
  }
  for entry in v2.entries {
    for tok in entry.tokens {
      if tok.quantity < zero {
        return Err("valueContains negative quantity in rhs")
      }
    }
  }
  for entry in v2.entries {
    for tok in entry.tokens {
      if v1.lookup_coin(entry.currency, tok.name) < tok.quantity {
        return Ok(false)
      }
    }
  }
  Ok(true)
}

///|
pub fn LedgerValue::scale(
  scalar : BigInt,
  v : LedgerValue,
) -> Result[LedgerValue, String] {
  let zero = @bigint.BigInt::from_int(0)
  if scalar == zero {
    return Ok(LedgerValue::empty())
  }
  if !is_valid_value_quantity(scalar) {
    return Err("scaleValue scalar out of 128-bit signed range")
  }
  let out : Array[LedgerCurrencyEntry] = []
  let mut total_size = 0
  for entry in v.entries {
    let scaled_tokens : Array[LedgerTokenEntry] = []
    for tok in entry.tokens {
      let q = tok.quantity * scalar
      if !is_valid_value_quantity(q) {
        return Err("scaleValue overflow")
      }
      if q != zero {
        scaled_tokens.push({ name: tok.name, quantity: q })
      }
    }
    if scaled_tokens.length() > 0 {
      total_size = total_size + scaled_tokens.length()
      out.push({ currency: entry.currency, tokens: scaled_tokens })
    }
  }
  Ok({ entries: out, size: total_size })
}

///|
pub fn LedgerValue::to_data(self : LedgerValue) -> PlutusData {
  let outer : Array[(PlutusData, PlutusData)] = []
  for entry in self.entries {
    let inner : Array[(PlutusData, PlutusData)] = []
    for tok in entry.tokens {
      inner.push((PlutusData::B(tok.name), PlutusData::I(tok.quantity)))
    }
    outer.push((PlutusData::B(entry.currency), PlutusData::Map(inner)))
  }
  PlutusData::Map(outer)
}

///|
pub fn LedgerValue::from_data(d : PlutusData) -> Result[LedgerValue, String] {
  let outer_map = match d {
    Map(m) => m
    _ => return Err("unValueData expected Map")
  }
  let zero = @bigint.BigInt::from_int(0)
  let out : Array[LedgerCurrencyEntry] = []
  let mut prev_ccy : Bytes? = None
  let mut total_size = 0
  for pair in outer_map {
    let ccy = match pair.0 {
      B(bs) => bs
      _ => return Err("unValueData expected ByteString currency key")
    }
    if ccy.length() > 32 {
      return Err("unValueData currency exceeds 32 bytes")
    }
    match prev_ccy {
      Some(prev) =>
        if compare_bytes(prev, ccy) >= 0 {
          return Err("unValueData currency keys not strictly ascending")
        }
      None => ()
    }
    prev_ccy = Some(ccy)
    let inner_map = match pair.1 {
      Map(m) => m
      _ => return Err("unValueData expected inner Map")
    }
    if inner_map.length() == 0 {
      return Err("unValueData empty inner token map")
    }
    let toks : Array[LedgerTokenEntry] = []
    let mut prev_tok : Bytes? = None
    for ip in inner_map {
      let tok = match ip.0 {
        B(bs) => bs
        _ => return Err("unValueData expected ByteString token key")
      }
      if tok.length() > 32 {
        return Err("unValueData token exceeds 32 bytes")
      }
      match prev_tok {
        Some(prev) =>
          if compare_bytes(prev, tok) >= 0 {
            return Err("unValueData token keys not strictly ascending")
          }
        None => ()
      }
      prev_tok = Some(tok)
      let qty = match ip.1 {
        I(n) => n
        _ => return Err("unValueData expected Integer quantity")
      }
      if qty == zero || !is_valid_value_quantity(qty) {
        return Err("unValueData invalid token quantity")
      }
      toks.push({ name: tok, quantity: qty })
    }
    total_size = total_size + toks.length()
    out.push({ currency: ccy, tokens: toks })
  }
  Ok({ entries: out, size: total_size })
}

///|
#derive(Eq, Debug)
pub(all) enum Constant {
  Integer(BigInt)
  ByteString(Bytes)
  String(String)
  Boolean(Bool)
  Unit
  Data(PlutusData)
  ProtoList(PlutusType, Array[Constant])
  ProtoArray(PlutusType, Array[Constant])
  ProtoPair(PlutusType, PlutusType, Constant, Constant)
  Bls12_381_G1_Element(Bytes)
  Bls12_381_G2_Element(Bytes)
  Bls12_381_MlResult(Bytes)
  Value(LedgerValue)
}

///|
pub fn Constant::type_of(self : Constant) -> PlutusType {
  match self {
    Integer(_) => PlutusType::Integer
    ByteString(_) => PlutusType::ByteString
    String(_) => PlutusType::String
    Boolean(_) => PlutusType::Bool
    Unit => PlutusType::Unit
    Data(_) => PlutusType::Data
    ProtoList(t, _) => PlutusType::List(t)
    ProtoArray(t, _) => PlutusType::Array(t)
    ProtoPair(t1, t2, _, _) => PlutusType::Pair(t1, t2)
    Bls12_381_G1_Element(_) => PlutusType::Bls12_381_G1_Element
    Bls12_381_G2_Element(_) => PlutusType::Bls12_381_G2_Element
    Bls12_381_MlResult(_) => PlutusType::Bls12_381_MlResult
    Value(_) => PlutusType::Value
  }
}

///|
#derive(Eq, Debug)
pub(all) enum DefaultFunction {
  AddInteger
  SubtractInteger
  MultiplyInteger
  DivideInteger
  QuotientInteger
  RemainderInteger
  ModInteger
  EqualsInteger
  LessThanInteger
  LessThanEqualsInteger
  AppendByteString
  ConsByteString
  SliceByteString
  LengthOfByteString
  IndexByteString
  EqualsByteString
  LessThanByteString
  LessThanEqualsByteString
  Sha2_256
  Sha3_256
  Blake2b_256
  VerifyEd25519Signature
  AppendString
  EqualsString
  EncodeUtf8
  DecodeUtf8
  IfThenElse
  ChooseUnit
  Trace
  FstPair
  SndPair
  ChooseList
  MkCons
  HeadList
  TailList
  NullList
  ChooseData
  ConstrData
  MapData
  ListData
  IData
  BData
  UnConstrData
  UnMapData
  UnListData
  UnIData
  UnBData
  EqualsData
  MkPairData
  MkNilData
  MkNilPairData
  SerialiseData
  VerifyEcdsaSecp256k1Signature
  VerifySchnorrSecp256k1Signature
  Bls12_381_G1_add
  Bls12_381_G1_neg
  Bls12_381_G1_scalarMul
  Bls12_381_G1_equal
  Bls12_381_G1_compress
  Bls12_381_G1_uncompress
  Bls12_381_G1_hashToGroup
  Bls12_381_G2_add
  Bls12_381_G2_neg
  Bls12_381_G2_scalarMul
  Bls12_381_G2_equal
  Bls12_381_G2_compress
  Bls12_381_G2_uncompress
  Bls12_381_G2_hashToGroup
  Bls12_381_millerLoop
  Bls12_381_mulMlResult
  Bls12_381_finalVerify
  Keccak_256
  Blake2b_224
  IntegerToByteString
  ByteStringToInteger
  AndByteString
  OrByteString
  XorByteString
  ComplementByteString
  ReadBit
  WriteBits
  ReplicateByte
  ShiftByteString
  RotateByteString
  CountSetBits
  FindFirstSetBit
  Ripemd_160
  ExpModInteger
  DropList
  LengthOfArray
  ListToArray
  IndexArray
  Bls12_381_G1_multiScalarMul
  Bls12_381_G2_multiScalarMul
  InsertCoin
  LookupCoin
  UnionValue
  ValueContains
  ValueData
  UnValueData
  ScaleValue
  MultiIndexArray
  Policies
  AssetCount
  KeepPolicies
  DropPolicies
}

///|
/// Table indexed by FLAT tag `0..=105`: `(fn, canonical_name, arity, force_count)`.
let k_builtin_meta : Array[(DefaultFunction, String, Int32, Int32)] = [
  (AddInteger, "addInteger", 2, 0),
  (SubtractInteger, "subtractInteger", 2, 0),
  (MultiplyInteger, "multiplyInteger", 2, 0),
  (DivideInteger, "divideInteger", 2, 0),
  (QuotientInteger, "quotientInteger", 2, 0),
  (RemainderInteger, "remainderInteger", 2, 0),
  (ModInteger, "modInteger", 2, 0),
  (EqualsInteger, "equalsInteger", 2, 0),
  (LessThanInteger, "lessThanInteger", 2, 0),
  (LessThanEqualsInteger, "lessThanEqualsInteger", 2, 0),
  (AppendByteString, "appendByteString", 2, 0),
  (ConsByteString, "consByteString", 2, 0),
  (SliceByteString, "sliceByteString", 3, 0),
  (LengthOfByteString, "lengthOfByteString", 1, 0),
  (IndexByteString, "indexByteString", 2, 0),
  (EqualsByteString, "equalsByteString", 2, 0),
  (LessThanByteString, "lessThanByteString", 2, 0),
  (LessThanEqualsByteString, "lessThanEqualsByteString", 2, 0),
  (Sha2_256, "sha2_256", 1, 0),
  (Sha3_256, "sha3_256", 1, 0),
  (Blake2b_256, "blake2b_256", 1, 0),
  (VerifyEd25519Signature, "verifyEd25519Signature", 3, 0),
  (AppendString, "appendString", 2, 0),
  (EqualsString, "equalsString", 2, 0),
  (EncodeUtf8, "encodeUtf8", 1, 0),
  (DecodeUtf8, "decodeUtf8", 1, 0),
  (IfThenElse, "ifThenElse", 3, 1),
  (ChooseUnit, "chooseUnit", 2, 1),
  (Trace, "trace", 2, 1),
  (FstPair, "fstPair", 1, 2),
  (SndPair, "sndPair", 1, 2),
  (ChooseList, "chooseList", 3, 2),
  (MkCons, "mkCons", 2, 1),
  (HeadList, "headList", 1, 1),
  (TailList, "tailList", 1, 1),
  (NullList, "nullList", 1, 1),
  (ChooseData, "chooseData", 6, 1),
  (ConstrData, "constrData", 2, 0),
  (MapData, "mapData", 1, 0),
  (ListData, "listData", 1, 0),
  (IData, "iData", 1, 0),
  (BData, "bData", 1, 0),
  (UnConstrData, "unConstrData", 1, 0),
  (UnMapData, "unMapData", 1, 0),
  (UnListData, "unListData", 1, 0),
  (UnIData, "unIData", 1, 0),
  (UnBData, "unBData", 1, 0),
  (EqualsData, "equalsData", 2, 0),
  (MkPairData, "mkPairData", 2, 0),
  (MkNilData, "mkNilData", 1, 0),
  (MkNilPairData, "mkNilPairData", 1, 0),
  (SerialiseData, "serialiseData", 1, 0),
  (VerifyEcdsaSecp256k1Signature, "verifyEcdsaSecp256k1Signature", 3, 0),
  (VerifySchnorrSecp256k1Signature, "verifySchnorrSecp256k1Signature", 3, 0),
  (Bls12_381_G1_add, "bls12_381_G1_add", 2, 0),
  (Bls12_381_G1_neg, "bls12_381_G1_neg", 1, 0),
  (Bls12_381_G1_scalarMul, "bls12_381_G1_scalarMul", 2, 0),
  (Bls12_381_G1_equal, "bls12_381_G1_equal", 2, 0),
  (Bls12_381_G1_compress, "bls12_381_G1_compress", 1, 0),
  (Bls12_381_G1_uncompress, "bls12_381_G1_uncompress", 1, 0),
  (Bls12_381_G1_hashToGroup, "bls12_381_G1_hashToGroup", 2, 0),
  (Bls12_381_G2_add, "bls12_381_G2_add", 2, 0),
  (Bls12_381_G2_neg, "bls12_381_G2_neg", 1, 0),
  (Bls12_381_G2_scalarMul, "bls12_381_G2_scalarMul", 2, 0),
  (Bls12_381_G2_equal, "bls12_381_G2_equal", 2, 0),
  (Bls12_381_G2_compress, "bls12_381_G2_compress", 1, 0),
  (Bls12_381_G2_uncompress, "bls12_381_G2_uncompress", 1, 0),
  (Bls12_381_G2_hashToGroup, "bls12_381_G2_hashToGroup", 2, 0),
  (Bls12_381_millerLoop, "bls12_381_millerLoop", 2, 0),
  (Bls12_381_mulMlResult, "bls12_381_mulMlResult", 2, 0),
  (Bls12_381_finalVerify, "bls12_381_finalVerify", 2, 0),
  (Keccak_256, "keccak_256", 1, 0),
  (Blake2b_224, "blake2b_224", 1, 0),
  (IntegerToByteString, "integerToByteString", 3, 0),
  (ByteStringToInteger, "byteStringToInteger", 2, 0),
  (AndByteString, "andByteString", 3, 0),
  (OrByteString, "orByteString", 3, 0),
  (XorByteString, "xorByteString", 3, 0),
  (ComplementByteString, "complementByteString", 1, 0),
  (ReadBit, "readBit", 2, 0),
  (WriteBits, "writeBits", 3, 0),
  (ReplicateByte, "replicateByte", 2, 0),
  (ShiftByteString, "shiftByteString", 2, 0),
  (RotateByteString, "rotateByteString", 2, 0),
  (CountSetBits, "countSetBits", 1, 0),
  (FindFirstSetBit, "findFirstSetBit", 1, 0),
  (Ripemd_160, "ripemd_160", 1, 0),
  (ExpModInteger, "expModInteger", 3, 0),
  (DropList, "dropList", 2, 1),
  (LengthOfArray, "lengthOfArray", 1, 1),
  (ListToArray, "listToArray", 1, 1),
  (IndexArray, "indexArray", 2, 1),
  (Bls12_381_G1_multiScalarMul, "bls12_381_G1_multiScalarMul", 2, 0),
  (Bls12_381_G2_multiScalarMul, "bls12_381_G2_multiScalarMul", 2, 0),
  (InsertCoin, "insertCoin", 4, 0),
  (LookupCoin, "lookupCoin", 3, 0),
  (UnionValue, "unionValue", 2, 0),
  (ValueContains, "valueContains", 2, 0),
  (ValueData, "valueData", 1, 0),
  (UnValueData, "unValueData", 1, 0),
  (ScaleValue, "scaleValue", 2, 0),
  (MultiIndexArray, "multiIndexArray", 2, 1),
  (Policies, "policies", 1, 0),
  (AssetCount, "assetCount", 1, 0),
  (KeepPolicies, "keepPolicies", 2, 0),
  (DropPolicies, "dropPolicies", 2, 0),
]

///|
let k_builtin_name_map : Map[String, DefaultFunction] = {
  let m : Map[String, DefaultFunction] = Map([])
  for entry in k_builtin_meta {
    m[entry.1] = entry.0
  }
  m
}

///|
pub fn DefaultFunction::force_count(self : DefaultFunction) -> Int {
  k_builtin_meta[self.to_tag()].3
}

///|
pub fn DefaultFunction::arity(self : DefaultFunction) -> Int {
  k_builtin_meta[self.to_tag()].2
}

///|
pub fn DefaultFunction::from_tag(tag : Int) -> DefaultFunction? {
  if tag >= 0 && tag < k_builtin_meta.length() {
    Some(k_builtin_meta[tag].0)
  } else {
    None
  }
}

///|
pub fn DefaultFunction::name(self : DefaultFunction) -> String {
  k_builtin_meta[self.to_tag()].1
}

///|
pub fn DefaultFunction::from_name(name : String) -> DefaultFunction? {
  k_builtin_name_map.get(name)
}

///|
pub fn DefaultFunction::to_tag(self : DefaultFunction) -> Int32 {
  match self {
    AddInteger => 0
    SubtractInteger => 1
    MultiplyInteger => 2
    DivideInteger => 3
    QuotientInteger => 4
    RemainderInteger => 5
    ModInteger => 6
    EqualsInteger => 7
    LessThanInteger => 8
    LessThanEqualsInteger => 9
    AppendByteString => 10
    ConsByteString => 11
    SliceByteString => 12
    LengthOfByteString => 13
    IndexByteString => 14
    EqualsByteString => 15
    LessThanByteString => 16
    LessThanEqualsByteString => 17
    Sha2_256 => 18
    Sha3_256 => 19
    Blake2b_256 => 20
    VerifyEd25519Signature => 21
    AppendString => 22
    EqualsString => 23
    EncodeUtf8 => 24
    DecodeUtf8 => 25
    IfThenElse => 26
    ChooseUnit => 27
    Trace => 28
    FstPair => 29
    SndPair => 30
    ChooseList => 31
    MkCons => 32
    HeadList => 33
    TailList => 34
    NullList => 35
    ChooseData => 36
    ConstrData => 37
    MapData => 38
    ListData => 39
    IData => 40
    BData => 41
    UnConstrData => 42
    UnMapData => 43
    UnListData => 44
    UnIData => 45
    UnBData => 46
    EqualsData => 47
    MkPairData => 48
    MkNilData => 49
    MkNilPairData => 50
    SerialiseData => 51
    VerifyEcdsaSecp256k1Signature => 52
    VerifySchnorrSecp256k1Signature => 53
    Bls12_381_G1_add => 54
    Bls12_381_G1_neg => 55
    Bls12_381_G1_scalarMul => 56
    Bls12_381_G1_equal => 57
    Bls12_381_G1_compress => 58
    Bls12_381_G1_uncompress => 59
    Bls12_381_G1_hashToGroup => 60
    Bls12_381_G2_add => 61
    Bls12_381_G2_neg => 62
    Bls12_381_G2_scalarMul => 63
    Bls12_381_G2_equal => 64
    Bls12_381_G2_compress => 65
    Bls12_381_G2_uncompress => 66
    Bls12_381_G2_hashToGroup => 67
    Bls12_381_millerLoop => 68
    Bls12_381_mulMlResult => 69
    Bls12_381_finalVerify => 70
    Keccak_256 => 71
    Blake2b_224 => 72
    IntegerToByteString => 73
    ByteStringToInteger => 74
    AndByteString => 75
    OrByteString => 76
    XorByteString => 77
    ComplementByteString => 78
    ReadBit => 79
    WriteBits => 80
    ReplicateByte => 81
    ShiftByteString => 82
    RotateByteString => 83
    CountSetBits => 84
    FindFirstSetBit => 85
    Ripemd_160 => 86
    ExpModInteger => 87
    DropList => 88
    LengthOfArray => 89
    ListToArray => 90
    IndexArray => 91
    Bls12_381_G1_multiScalarMul => 92
    Bls12_381_G2_multiScalarMul => 93
    InsertCoin => 94
    LookupCoin => 95
    UnionValue => 96
    ValueContains => 97
    ValueData => 98
    UnValueData => 99
    ScaleValue => 100
    MultiIndexArray => 101
    Policies => 102
    AssetCount => 103
    KeepPolicies => 104
    DropPolicies => 105
  }
}

///|
/// DeBruijn-indexed UPLC term (indices are 1-based positive integers).
#derive(Eq, Debug)
pub(all) enum Term {
  Var(Int)
  Lambda(Term)
  Apply(Term, Term)
  Delay(Term)
  Force(Term)
  Constr(UInt64, Array[Term])
  Case(Term, Array[Term])
  Constant(Constant)
  Builtin(DefaultFunction)
  Error
}

///|
#derive(Eq, Debug)
pub(all) struct Program {
  version : Version
  term : Term
}

///|
/// Upstream conformance has its own entry points. Ledger paths always use
/// Conway admission rules, even when handed a program parsed by a test tool.
priv enum BuiltinVariant {
  Conway
  VariantG
}

///|
fn BuiltinVariant::admits_version(
  self : BuiltinVariant,
  language : PlutusVersion,
  v : Version,
) -> Bool {
  language.allows_program_version(v) ||
  (
    self is VariantG &&
    language is V3 &&
    v.major == 1U &&
    v.minor == 2U &&
    v.patch == 0U
  )
}

///|
fn BuiltinVariant::admits_builtin(
  self : BuiltinVariant,
  language : PlutusVersion,
  f : DefaultFunction,
) -> Bool {
  language.allows_builtin(f) ||
  (self is VariantG && language is V3 && f.to_tag() >= 101 && f.to_tag() <= 105)
}
