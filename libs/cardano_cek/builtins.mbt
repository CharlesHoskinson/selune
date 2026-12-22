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
priv struct DischargeBudget {
  mut remaining_nodes : Int
  max_depth : Int
}

///|
fn DischargeBudget::default() -> DischargeBudget {
  { remaining_nodes: 100000, max_depth: 512 }
}

///|
fn DischargeBudget::consume(self : DischargeBudget) -> Unit raise EvalErr {
  if self.remaining_nodes <= 0 {
    eval_fail("discharge node budget exceeded")
  }
  self.remaining_nodes = self.remaining_nodes - 1
}

///|
fn DischargeBudget::check_depth(
  self : DischargeBudget,
  depth : Int,
) -> Unit raise EvalErr {
  if depth > self.max_depth {
    eval_fail("discharge recursion depth exceeded")
  }
}

///|
/// Persistent O(1) list representation inside CEK runtime values so `mkCons`, `tailList`,
/// `dropList`, and list-`case` never copy backing arrays on every step (`8-8`).
priv enum CekList {
  LNil
  LCons(CekValue, CekList, Int)
  LSlice(Array[Constant], Int)
  LValSlice(Array[CekValue], Int)
}

///|
fn CekList::from_constants(arr : Array[Constant]) -> CekList {
  if arr.length() == 0 {
    LNil
  } else {
    LSlice(arr, 0)
  }
}

///|
fn CekList::from_values(arr : Array[CekValue]) -> CekList {
  if arr.length() == 0 {
    LNil
  } else {
    LValSlice(arr, 0)
  }
}

///|
fn CekList::length(self : CekList) -> Int {
  match self {
    LNil => 0
    LCons(_, _, len) => len
    LSlice(arr, off) => arr.length() - off
    LValSlice(arr, off) => arr.length() - off
  }
}

///|
fn CekList::is_empty(self : CekList) -> Bool {
  self.length() == 0
}

///|
fn CekList::cons(head : CekValue, tail : CekList) -> CekList {
  LCons(head, tail, tail.length() + 1)
}

///|
fn CekList::head_tail(self : CekList) -> (CekValue, CekList)? {
  match self {
    LNil => None
    LCons(h, t, _) => Some((h, t))
    LSlice(arr, off) =>
      if off >= arr.length() {
        None
      } else {
        let next = if off + 1 >= arr.length() { LNil } else { LSlice(arr, off + 1) }
        Some((cek_value_from_constant(arr[off]), next))
      }
    LValSlice(arr, off) =>
      if off >= arr.length() {
        None
      } else {
        let next = if off + 1 >= arr.length() {
          LNil
        } else {
          LValSlice(arr, off + 1)
        }
        Some((arr[off], next))
      }
  }
}

///|
fn CekList::drop(self : CekList, count : Int) -> CekList {
  let mut cur = self
  let mut rem = count
  while rem > 0 {
    match cur {
      LNil => return LNil
      LCons(_, tail, _) => {
        cur = tail
        rem = rem - 1
      }
      LSlice(arr, off) => {
        let avail = arr.length() - off
        if rem >= avail {
          return LNil
        }
        return LSlice(arr, off + rem)
      }
      LValSlice(arr, off) => {
        let avail = arr.length() - off
        if rem >= avail {
          return LNil
        }
        return LValSlice(arr, off + rem)
      }
    }
  }
  cur
}

///|
fn CekList::to_value_array(self : CekList) -> Array[CekValue] {
  let out : Array[CekValue] = []
  let mut cur = self
  while true {
    match cur {
      LNil => break
      LCons(h, t, _) => {
        out.push(h)
        cur = t
      }
      LSlice(arr, off) => {
        for i = off; i < arr.length(); i = i + 1 {
          out.push(cek_value_from_constant(arr[i]))
        }
        break
      }
      LValSlice(arr, off) => {
        for i = off; i < arr.length(); i = i + 1 {
          out.push(arr[i])
        }
        break
      }
    }
  }
  out
}

///|
/// Runtime PlutusData node carrying O(1) saturating ExMem and node-count metadata so
/// `equalsData`, `serialiseData`, and `unValueData` never walk shared DAGs before charging (`8.9`).
priv struct CekData {
  kind : CekDataKind
  ex_mem : Int64
  nodes : Int64
}

///|
priv enum CekDataKind {
  DConstr(UInt64, Array[CekData])
  DMap(Array[(CekData, CekData)])
  DList(Array[CekData])
  DI(BigInt)
  DB(Bytes)
}

///|
fn CekData::from_int(n : BigInt) -> CekData {
  { kind: DI(n), ex_mem: sat_add_i64(4L, integer_ex_mem(n)), nodes: 1L }
}

///|
fn CekData::from_bytes(bs : Bytes) -> CekData {
  { kind: DB(bs), ex_mem: sat_add_i64(4L, bytestring_ex_mem(bs)), nodes: 1L }
}

///|
fn CekData::from_constr(tag : UInt64, fields : Array[CekData]) -> CekData {
  let mut mem = 4L
  let mut nodes = 1L
  for f in fields {
    mem = sat_add_i64(mem, f.ex_mem)
    nodes = sat_add_i64(nodes, f.nodes)
  }
  { kind: DConstr(tag, fields), ex_mem: mem, nodes }
}

///|
fn CekData::from_list(items : Array[CekData]) -> CekData {
  let mut mem = 4L
  let mut nodes = 1L
  for item in items {
    mem = sat_add_i64(mem, item.ex_mem)
    nodes = sat_add_i64(nodes, item.nodes)
  }
  { kind: DList(items), ex_mem: mem, nodes }
}

///|
fn CekData::from_map(pairs : Array[(CekData, CekData)]) -> CekData {
  let mut mem = 4L
  let mut nodes = 1L
  for p in pairs {
    mem = sat_add_i64(mem, sat_add_i64(p.0.ex_mem, p.1.ex_mem))
    nodes = sat_add_i64(nodes, sat_add_i64(p.0.nodes, p.1.nodes))
  }
  { kind: DMap(pairs), ex_mem: mem, nodes }
}

///|
priv enum DataConvertTask {
  ConvertIn(PlutusData)
  FinishConstr(UInt64, Int)
  FinishList(Int)
  FinishMap(Int)
}

///|
/// Iterative bottom-up conversion from bounded AST `PlutusData` to O(1)-sized `CekData`.
fn CekData::from_plutus(root : PlutusData) -> CekData {
  let tasks : Array[DataConvertTask] = [ConvertIn(root)]
  let out : Array[CekData] = []
  while tasks.length() > 0 {
    match tasks.pop() {
      None => break
      Some(ConvertIn(d)) =>
        match d {
          I(n) => out.push(CekData::from_int(n))
          B(bs) => out.push(CekData::from_bytes(bs))
          Constr(tag, fields) => {
            tasks.push(FinishConstr(tag, fields.length()))
            let mut i = fields.length() - 1
            while i >= 0 {
              tasks.push(ConvertIn(fields[i]))
              i = i - 1
            }
          }
          List(items) => {
            tasks.push(FinishList(items.length()))
            let mut i = items.length() - 1
            while i >= 0 {
              tasks.push(ConvertIn(items[i]))
              i = i - 1
            }
          }
          Map(pairs) => {
            tasks.push(FinishMap(pairs.length()))
            let mut i = pairs.length() - 1
            while i >= 0 {
              tasks.push(ConvertIn(pairs[i].1))
              tasks.push(ConvertIn(pairs[i].0))
              i = i - 1
            }
          }
        }
      Some(FinishConstr(tag, n)) => {
        let rev : Array[CekData] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(out.pop().unwrap())
        }
        let fields = Array::makei(n, fn(i) { rev[n - 1 - i] })
        out.push(CekData::from_constr(tag, fields))
      }
      Some(FinishList(n)) => {
        let rev : Array[CekData] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(out.pop().unwrap())
        }
        let items = Array::makei(n, fn(i) { rev[n - 1 - i] })
        out.push(CekData::from_list(items))
      }
      Some(FinishMap(n)) => {
        let rev : Array[(CekData, CekData)] = []
        for _i = 0; _i < n; _i = _i + 1 {
          let v = out.pop().unwrap()
          let k = out.pop().unwrap()
          rev.push((k, v))
        }
        let pairs = Array::makei(n, fn(i) { rev[n - 1 - i] })
        out.push(CekData::from_map(pairs))
      }
    }
  }
  out.pop().unwrap()
}

///|
priv enum DataDischargeTask {
  ExportNode(CekData, Int)
  BuildPlutusConstr(UInt64, Int)
  BuildPlutusList(Int)
  BuildPlutusMap(Int)
}

///|
/// Iterative bounded conversion from `CekData` back to `PlutusData`.
fn CekData::to_plutus_bounded(
  self : CekData,
  budget : DischargeBudget,
  start_depth : Int,
) -> PlutusData raise EvalErr {
  let tasks : Array[DataDischargeTask] = [ExportNode(self, start_depth)]
  let out : Array[PlutusData] = []
  while tasks.length() > 0 {
    match tasks.pop() {
      None => break
      Some(ExportNode(cd, depth)) => {
        budget.check_depth(depth)
        budget.consume()
        match cd.kind {
          DI(n) => out.push(PlutusData::I(n))
          DB(bs) => out.push(PlutusData::B(bs))
          DConstr(tag, fields) => {
            tasks.push(BuildPlutusConstr(tag, fields.length()))
            let mut i = fields.length() - 1
            while i >= 0 {
              tasks.push(ExportNode(fields[i], depth + 1))
              i = i - 1
            }
          }
          DList(items) => {
            tasks.push(BuildPlutusList(items.length()))
            let mut i = items.length() - 1
            while i >= 0 {
              tasks.push(ExportNode(items[i], depth + 1))
              i = i - 1
            }
          }
          DMap(pairs) => {
            tasks.push(BuildPlutusMap(pairs.length()))
            let mut i = pairs.length() - 1
            while i >= 0 {
              tasks.push(ExportNode(pairs[i].1, depth + 1))
              tasks.push(ExportNode(pairs[i].0, depth + 1))
              i = i - 1
            }
          }
        }
      }
      Some(BuildPlutusConstr(tag, n)) => {
        let rev : Array[PlutusData] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(out.pop().unwrap())
        }
        let fields = Array::makei(n, fn(i) { rev[n - 1 - i] })
        out.push(PlutusData::Constr(tag, fields))
      }
      Some(BuildPlutusList(n)) => {
        let rev : Array[PlutusData] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(out.pop().unwrap())
        }
        let items = Array::makei(n, fn(i) { rev[n - 1 - i] })
        out.push(PlutusData::List(items))
      }
      Some(BuildPlutusMap(n)) => {
        let rev : Array[(PlutusData, PlutusData)] = []
        for _i = 0; _i < n; _i = _i + 1 {
          let v = out.pop().unwrap()
          let k = out.pop().unwrap()
          rev.push((k, v))
        }
        let pairs = Array::makei(n, fn(i) { rev[n - 1 - i] })
        out.push(PlutusData::Map(pairs))
      }
    }
  }
  out.pop().unwrap()
}

///|
/// Iterative structural equality on `CekData` (invoked only AFTER budget charge).
fn CekData::equals(a : CekData, b : CekData) -> Bool {
  if a.nodes != b.nodes || a.ex_mem != b.ex_mem {
    return false
  }
  let stack : Array[(CekData, CekData)] = [(a, b)]
  while stack.length() > 0 {
    match stack.pop() {
      None => break
      Some((x, y)) => {
        if x.nodes != y.nodes || x.ex_mem != y.ex_mem {
          return false
        }
        match (x.kind, y.kind) {
          (DI(nx), DI(ny)) => if nx != ny { return false }
          (DB(bx), DB(by)) => if bx != by { return false }
          (DConstr(tx, fx), DConstr(ty, fy)) => {
            if tx != ty || fx.length() != fy.length() {
              return false
            }
            let mut i = fx.length() - 1
            while i >= 0 {
              stack.push((fx[i], fy[i]))
              i = i - 1
            }
          }
          (DList(lx), DList(ly)) => {
            if lx.length() != ly.length() {
              return false
            }
            let mut i = lx.length() - 1
            while i >= 0 {
              stack.push((lx[i], ly[i]))
              i = i - 1
            }
          }
          (DMap(mx), DMap(my)) => {
            if mx.length() != my.length() {
              return false
            }
            let mut i = mx.length() - 1
            while i >= 0 {
              stack.push((mx[i].1, my[i].1))
              stack.push((mx[i].0, my[i].0))
              i = i - 1
            }
          }
          _ => return false
        }
      }
    }
  }
  true
}

///|
priv enum CekDataEncodeTask {
  EmitCekData(CekData, Int)
  EmitCekBreak
}

///|
/// Direct iterative CBOR serializer for `CekData` with balanced depth and byte bounds.
fn encode_cek_data_cbor_checked(
  data : CekData,
  max_depth : Int,
  max_bytes : Int,
) -> Bytes raise EvalErr {
  let buf : Array[Byte] = []
  let stack : Array[CekDataEncodeTask] = [EmitCekData(data, 0)]
  while stack.length() > 0 {
    match stack.pop() {
      None => break
      Some(EmitCekBreak) => {
        buf.push((0xff).to_byte())
        if buf.length() > max_bytes {
          eval_fail("serialiseData output exceeds byte limit")
        }
      }
      Some(EmitCekData(cur, depth)) => {
        if depth > max_depth {
          eval_fail("serialiseData nesting depth exceeds limit")
        }
        match cur.kind {
          DConstr(tag, fields) => {
            if tag <= 6UL {
              write_cbor_type_arg(buf, 0xc0, 121UL + tag)
            } else if tag <= 127UL {
              write_cbor_type_arg(buf, 0xc0, 1280UL + (tag - 7UL))
            } else {
              write_cbor_type_arg(buf, 0xc0, 102UL)
              write_cbor_type_arg(buf, 0x80, 2UL)
              write_cbor_type_arg(buf, 0x00, tag)
            }
            if fields.length() == 0 {
              write_cbor_type_arg(buf, 0x80, 0UL)
            } else {
              buf.push((0x9f).to_byte())
              stack.push(EmitCekBreak)
              let mut i = fields.length() - 1
              while i >= 0 {
                stack.push(EmitCekData(fields[i], depth + 1))
                i = i - 1
              }
            }
          }
          DMap(pairs) => {
            write_cbor_type_arg(buf, 0xa0, pairs.length().to_uint64())
            let mut i = pairs.length() - 1
            while i >= 0 {
              stack.push(EmitCekData(pairs[i].1, depth + 1))
              stack.push(EmitCekData(pairs[i].0, depth + 1))
              i = i - 1
            }
          }
          DList(items) =>
            if items.length() == 0 {
              write_cbor_type_arg(buf, 0x80, 0UL)
            } else {
              buf.push((0x9f).to_byte())
              stack.push(EmitCekBreak)
              let mut i = items.length() - 1
              while i >= 0 {
                stack.push(EmitCekData(items[i], depth + 1))
                i = i - 1
              }
            }
          DI(n) => encode_cbor_integer(buf, n)
          DB(bs) => encode_cbor_bytestring(buf, bs)
        }
        if buf.length() > max_bytes {
          eval_fail("serialiseData output exceeds byte limit")
        }
      }
    }
  }
  Bytes::from_array(buf)
}

///|
priv enum Env {
  Empty
  Extend(CekValue, Env)
}

///|
priv enum CekValue {
  Con(Constant)
  ListVal(PlutusType, CekList)
  DataVal(CekData)
  PairVal(PlutusType, PlutusType, CekValue, CekValue)
  ArrayVal(PlutusType, Array[CekValue])
  Delay(Term, Env)
  LamAbs(Term, Env)
  Constr(UInt64, Array[CekValue])
  BuiltinVal(DefaultFunction, Int, Array[CekValue])
}

///|
fn cek_value_from_constant(c : Constant) -> CekValue {
  match c {
    ProtoList(t, items) => ListVal(t, CekList::from_constants(items))
    Data(d) => DataVal(CekData::from_plutus(d))
    ProtoPair(t1, t2, a, b) =>
      PairVal(t1, t2, cek_value_from_constant(a), cek_value_from_constant(b))
    ProtoArray(t, items) =>
      ArrayVal(t, items.map(fn(x) { cek_value_from_constant(x) }))
    _ => Con(c)
  }
}

///|
fn cek_value_type_of(v : CekValue) -> PlutusType? {
  match v {
    Con(c) => Some(c.type_of())
    ListVal(t, _) => Some(PlutusType::List(t))
    DataVal(_) => Some(PlutusType::Data)
    PairVal(t1, t2, _, _) => Some(PlutusType::Pair(t1, t2))
    ArrayVal(t, _) => Some(PlutusType::Array(t))
    _ => None
  }
}

///|
priv enum ConstDischargeTask {
  ConstVal(CekValue, Int)
  FinishConstList(PlutusType, Int)
  FinishConstArray(PlutusType, Int)
  FinishConstPair(PlutusType, PlutusType)
}

///|
/// Iterative bounded materialization of any constant-bearing `CekValue` into an AST `Constant`.
fn cek_value_to_constant_bounded(
  root : CekValue,
  budget : DischargeBudget,
  start_depth : Int,
) -> Constant raise EvalErr {
  let tasks : Array[ConstDischargeTask] = [ConstVal(root, start_depth)]
  let out : Array[Constant] = []
  while tasks.length() > 0 {
    match tasks.pop() {
      None => break
      Some(ConstVal(v, depth)) => {
        budget.check_depth(depth)
        budget.consume()
        match v {
          Con(c) => out.push(c)
          DataVal(cd) =>
            out.push(Constant::Data(cd.to_plutus_bounded(budget, depth)))
          ListVal(elem_t, lst) => {
            let items = lst.to_value_array()
            if items.length() > budget.remaining_nodes {
              eval_fail("discharge node budget exceeded")
            }
            tasks.push(FinishConstList(elem_t, items.length()))
            let mut i = items.length() - 1
            while i >= 0 {
              tasks.push(ConstVal(items[i], depth + 1))
              i = i - 1
            }
          }
          ArrayVal(elem_t, items) => {
            if items.length() > budget.remaining_nodes {
              eval_fail("discharge node budget exceeded")
            }
            tasks.push(FinishConstArray(elem_t, items.length()))
            let mut i = items.length() - 1
            while i >= 0 {
              tasks.push(ConstVal(items[i], depth + 1))
              i = i - 1
            }
          }
          PairVal(t1, t2, a, b) => {
            tasks.push(FinishConstPair(t1, t2))
            tasks.push(ConstVal(b, depth + 1))
            tasks.push(ConstVal(a, depth + 1))
          }
          _ => builtin_fail("expected constant value during discharge")
        }
      }
      Some(FinishConstList(elem_t, n)) => {
        let rev : Array[Constant] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(out.pop().unwrap())
        }
        out.push(
          Constant::ProtoList(elem_t, Array::makei(n, fn(i) { rev[n - 1 - i] })),
        )
      }
      Some(FinishConstArray(elem_t, n)) => {
        let rev : Array[Constant] = []
        for _i = 0; _i < n; _i = _i + 1 {
          rev.push(out.pop().unwrap())
        }
        out.push(
          Constant::ProtoArray(elem_t, Array::makei(n, fn(i) { rev[n - 1 - i] })),
        )
      }
      Some(FinishConstPair(t1, t2)) => {
        let b = out.pop().unwrap()
        let a = out.pop().unwrap()
        out.push(Constant::ProtoPair(t1, t2, a, b))
      }
    }
  }
  out.pop().unwrap()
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
fn unwrap_int(v : CekValue) -> BigInt raise EvalErr {
  match v {
    Con(Integer(n)) => n
    _ => builtin_fail("expected integer constant")
  }
}

///|
/// An integer argument that upstream reads as a 64-bit `Int`. A value outside
/// the Int64 range is an evaluation failure.
fn unwrap_int64_arg(v : CekValue, name : String) -> BigInt raise EvalErr {
  let n = unwrap_int(v)
  if n < k_bi_i64_min || n > k_bi_i64_max {
    eval_fail(name + ": integer argument is outside the 64-bit range")
  }
  n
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
fn unwrap_data(v : CekValue) -> CekData raise EvalErr {
  match v {
    DataVal(d) => d
    Con(Data(d)) => CekData::from_plutus(d)
    _ => builtin_fail("expected data constant")
  }
}

///|
fn unwrap_list(v : CekValue) -> (PlutusType, CekList) raise EvalErr {
  match v {
    ListVal(t, lst) => (t, lst)
    Con(ProtoList(t, items)) => (t, CekList::from_constants(items))
    _ => builtin_fail("expected list constant")
  }
}

///|
fn unwrap_array(v : CekValue) -> (PlutusType, Array[CekValue]) raise EvalErr {
  match v {
    ArrayVal(t, items) => (t, items)
    Con(ProtoArray(t, items)) =>
      (t, items.map(fn(x) { cek_value_from_constant(x) }))
    _ => builtin_fail("expected array constant")
  }
}

///|
fn unwrap_pair(v : CekValue) -> (CekValue, CekValue) raise EvalErr {
  match v {
    PairVal(_, _, a, b) => (a, b)
    Con(ProtoPair(_, _, a, b)) =>
      (cek_value_from_constant(a), cek_value_from_constant(b))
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
/// Size of a string argument of `appendString`, `equalsString` and `encodeUtf8`.
/// Conway uses the existing UTF-8 byte measure.
/// Variant G: the UTF-8 byte length divided by 4, rounded down (upstream
/// `TextCostedByByteLength`).
fn arg_str_mem(variant : BuiltinVariant, v : CekValue) -> Int64 {
  match v {
    Con(String(s)) =>
      match variant {
        Conway => string_ex_mem(s)
        VariantG => string_ex_mem(s) / 4L
      }
    _ => 0L
  }
}

///|
fn arg_val_outer_size(v : CekValue) -> Int64 {
  match v {
    Con(Value(lv)) => lv.entries.length().to_int64()
    _ => 0L
  }
}

///|
/// Upstream `ValueOuterDepth`: `floor(log2(outer size)) + 1`, and 1 for the
/// empty value.
fn arg_val_outer_depth(v : CekValue) -> Int64 {
  match v {
    Con(Value(lv)) => {
      let outer = lv.entries.length()
      if outer > 0 {
        (log2_floor_int(outer) + 1).to_int64()
      } else {
        1L
      }
    }
    _ => 0L
  }
}

///|
fn arg_array_len(v : CekValue) -> Int64 {
  match v {
    ArrayVal(_, items) => items.length().to_int64()
    Con(ProtoArray(_, items)) => items.length().to_int64()
    _ => 0L
  }
}

///|
fn arg_data_mem(v : CekValue) -> Int64 {
  match v {
    DataVal(d) => d.ex_mem
    Con(Data(d)) => CekData::from_plutus(d).ex_mem
    _ => 4L
  }
}

///|
fn arg_data_nodes(v : CekValue) -> Int64 {
  match v {
    DataVal(d) => d.nodes
    Con(Data(d)) => CekData::from_plutus(d).nodes
    _ => 0L
  }
}

///|
fn arg_list_len(v : CekValue) -> Int64 {
  match v {
    ListVal(_, lst) => lst.length().to_int64()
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
  variant : BuiltinVariant,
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
    AppendString | EqualsString =>
      (arg_str_mem(variant, args[0]), arg_str_mem(variant, args[1]), 0L)
    EncodeUtf8 => (arg_str_mem(variant, args[0]), 0L, 0L)
    DecodeUtf8 => (arg_bs_mem(args[0]), 0L, 0L)
    InsertCoin => (arg_val_depth(args[3]), 0L, 0L)
    EqualsData => (arg_data_mem(args[0]), arg_data_mem(args[1]), 0L)
    SerialiseData => (arg_data_mem(args[0]), 0L, 0L)
    IntegerToByteString => (1L, arg_size_mem(args[1]), arg_int_mem(args[2]))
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
    MultiIndexArray => (arg_array_len(args[0]), arg_list_len(args[1]), 0L)
    Policies => (arg_val_outer_size(args[0]), 0L, 0L)
    KeepPolicies | DropPolicies =>
      (arg_list_len(args[0]), arg_val_outer_depth(args[1]), 0L)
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
/// Upstream `maximumIndexCount` for `multiIndexArray`.
let k_multi_index_max : Int32 = 1024

///|
/// Upstream `policyFilterMaxIds` for `keepPolicies` and `dropPolicies`.
let k_policy_filter_max_ids : Int32 = 256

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
/// Execute a saturated Plutus builtin under the active `PlutusVersion` semantic variant.
fn execute_builtin(
  f : DefaultFunction,
  args : Array[CekValue],
  logs : Array[String],
  variant : BuiltinVariant,
  version : PlutusVersion,
) -> CekValue raise EvalErr {
  match f {
    // --- Integers ---
    AddInteger =>
      Con(Constant::Integer(unwrap_int(args[0]) + unwrap_int(args[1])))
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
        if i < a.length() {
          a[i]
        } else {
          b[i - a.length()]
        }
      })
      Con(Constant::ByteString(Bytes::from_array(out)))
    }
    ConsByteString => {
      let n = unwrap_int(args[0])
      let bs = unwrap_bytes(args[1])
      let byte_val = match version {
        V3 => {
          if n < k_bigint_zero || n > @bigint.BigInt::from_int(255) {
            eval_fail("consByteString byte out of 0..=255 range")
          }
          n.to_int()
        }
        V1 | V2 => {
          let (_, rem) = floor_div_mod(n, @bigint.BigInt::from_int(256))
          rem.to_int()
        }
      }
      let out = Array::makei(bs.length() + 1, fn(i) {
        if i == 0 {
          byte_val.to_byte()
        } else {
          bs[i - 1]
        }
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
      Con(
        Constant::Integer(
          @bigint.BigInt::from_int(unwrap_bytes(args[0]).length()),
        ),
      )
    IndexByteString => {
      let bs = unwrap_bytes(args[0])
      let idx_bi = unwrap_int(args[1])
      if idx_bi < k_bigint_zero ||
        idx_bi >= @bigint.BigInt::from_int(bs.length()) {
        eval_fail("indexByteString index out of bounds")
      }
      Con(
        Constant::Integer(
          @bigint.BigInt::from_int(bs[idx_bi.to_int()].to_int() & 0xff),
        ),
      )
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
    Sha2_256 =>
      Con(Constant::ByteString(@ccodec.sha256_bytes(unwrap_bytes(args[0]))))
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
      match @ecdsa.verify_secp256k1_cip49_typed(pk, digest, sig) {
        @ecdsa.Cip49TypedOutcome::Valid => Con(Constant::Boolean(true))
        @ecdsa.Cip49TypedOutcome::MalformedInputError(detail) =>
          eval_fail("ecdsa malformed input: " + detail.reason_code())
        @ecdsa.Cip49TypedOutcome::InvalidSignature(reason) =>
          match reason {
            @ecdsa.EcdsaRejectReason::OutOfRangeComponent =>
              eval_fail("ecdsa out-of-range component")
            _ => Con(Constant::Boolean(false))
          }
      }
    }
    VerifySchnorrSecp256k1Signature => {
      let pk = unwrap_bytes(args[0])
      let msg = unwrap_bytes(args[1])
      let sig = unwrap_bytes(args[2])
      match @ecdsa.verify_schnorr_secp256k1(pk, msg, sig) {
        @ecdsa.SchnorrVerifyOutcome::Valid => Con(Constant::Boolean(true))
        @ecdsa.SchnorrVerifyOutcome::MalformedInputError(detail) =>
          eval_fail("schnorr malformed input: " + detail.reason_code())
        @ecdsa.SchnorrVerifyOutcome::InvalidSignature(_) =>
          Con(Constant::Boolean(false))
      }
    }

    // --- Strings ---
    AppendString =>
      Con(Constant::String(unwrap_string(args[0]) + unwrap_string(args[1])))
    EqualsString =>
      Con(Constant::Boolean(unwrap_string(args[0]) == unwrap_string(args[1])))
    EncodeUtf8 =>
      Con(Constant::ByteString(@utf8.encode(unwrap_string(args[0]))))
    DecodeUtf8 => {
      let bs = unwrap_bytes(args[0])
      Con(Constant::String(strict_utf8_decode(bs))) catch {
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
      fst
    }
    SndPair => {
      let (_, snd) = unwrap_pair(args[0])
      snd
    }
    ChooseList => {
      let (_, lst) = unwrap_list(args[0])
      if lst.is_empty() {
        args[1]
      } else {
        args[2]
      }
    }
    MkCons => {
      let elem = args[0]
      let (elem_t, lst) = unwrap_list(args[1])
      match cek_value_type_of(elem) {
        Some(t) if t == elem_t => ListVal(elem_t, CekList::cons(elem, lst))
        Some(_) => eval_fail("mkCons element type mismatch")
        None => builtin_fail("mkCons expected constant element")
      }
    }
    HeadList => {
      let (_, lst) = unwrap_list(args[0])
      match lst.head_tail() {
        Some((h, _)) => h
        None => eval_fail("headList on empty list")
      }
    }
    TailList => {
      let (elem_t, lst) = unwrap_list(args[0])
      match lst.head_tail() {
        Some((_, t)) => ListVal(elem_t, t)
        None => eval_fail("tailList on empty list")
      }
    }
    NullList => {
      let (_, lst) = unwrap_list(args[0])
      Con(Constant::Boolean(lst.is_empty()))
    }
    DropList => {
      let n = unwrap_int(args[0])
      let (elem_t, lst) = unwrap_list(args[1])
      let len = lst.length()
      let drop_n = if n <= k_bigint_zero {
        0
      } else if n >= @bigint.BigInt::from_int(len) {
        len
      } else {
        n.to_int()
      }
      ListVal(elem_t, lst.drop(drop_n))
    }
    LengthOfArray => {
      let (_, items) = unwrap_array(args[0])
      Con(Constant::Integer(@bigint.BigInt::from_int(items.length())))
    }
    ListToArray => {
      let (elem_t, lst) = unwrap_list(args[0])
      ArrayVal(elem_t, lst.to_value_array())
    }
    IndexArray => {
      let (_, items) = unwrap_array(args[0])
      let idx_bi = unwrap_int(args[1])
      if idx_bi < k_bigint_zero ||
        idx_bi >= @bigint.BigInt::from_int(items.length()) {
        eval_fail("indexArray index out of bounds")
      }
      items[idx_bi.to_int()]
    }

    // --- PlutusData ---
    ChooseData =>
      match unwrap_data(args[0]).kind {
        DConstr(_, _) => args[1]
        DMap(_) => args[2]
        DList(_) => args[3]
        DI(_) => args[4]
        DB(_) => args[5]
      }
    ConstrData => {
      let tag_bi = unwrap_int(args[0])
      let tag = match bigint_nonneg_to_uint64_opt(tag_bi) {
        Some(v) => v
        None => eval_fail("constrData tag out of u64 range")
      }
      let (elem_t, lst) = unwrap_list(args[1])
      if elem_t != PlutusType::Data {
        eval_fail("constrData expected list data")
      }
      let fields : Array[CekData] = []
      for item in lst.to_value_array() {
        fields.push(unwrap_data(item))
      }
      DataVal(CekData::from_constr(tag, fields))
    }
    MapData => {
      let (elem_t, lst) = unwrap_list(args[0])
      if elem_t != PlutusType::Pair(PlutusType::Data, PlutusType::Data) {
        eval_fail("mapData expected list (pair data data)")
      }
      let pairs : Array[(CekData, CekData)] = []
      for item in lst.to_value_array() {
        let (k, v) = unwrap_pair(item)
        pairs.push((unwrap_data(k), unwrap_data(v)))
      }
      DataVal(CekData::from_map(pairs))
    }
    ListData => {
      let (elem_t, lst) = unwrap_list(args[0])
      if elem_t != PlutusType::Data {
        eval_fail("listData expected list data")
      }
      let list_items : Array[CekData] = []
      for item in lst.to_value_array() {
        list_items.push(unwrap_data(item))
      }
      DataVal(CekData::from_list(list_items))
    }
    IData => DataVal(CekData::from_int(unwrap_int(args[0])))
    BData => DataVal(CekData::from_bytes(unwrap_bytes(args[0])))
    UnConstrData =>
      match unwrap_data(args[0]).kind {
        DConstr(tag, fields) => {
          let field_vals = fields.map(fn(cd) { DataVal(cd) })
          PairVal(
            PlutusType::Integer,
            PlutusType::List(PlutusType::Data),
            Con(Constant::Integer(uint64_to_bigint(tag))),
            ListVal(PlutusType::Data, CekList::from_values(field_vals)),
          )
        }
        _ => eval_fail("unConstrData expected Constr")
      }
    UnMapData =>
      match unwrap_data(args[0]).kind {
        DMap(pairs) => {
          let items = pairs.map(fn(p) {
            PairVal(
              PlutusType::Data,
              PlutusType::Data,
              DataVal(p.0),
              DataVal(p.1),
            )
          })
          ListVal(
            PlutusType::Pair(PlutusType::Data, PlutusType::Data),
            CekList::from_values(items),
          )
        }
        _ => eval_fail("unMapData expected Map")
      }
    UnListData =>
      match unwrap_data(args[0]).kind {
        DList(items) =>
          ListVal(
            PlutusType::Data,
            CekList::from_values(items.map(fn(cd) { DataVal(cd) })),
          )
        _ => eval_fail("unListData expected List")
      }
    UnIData =>
      match unwrap_data(args[0]).kind {
        DI(n) => Con(Constant::Integer(n))
        _ => eval_fail("unIData expected I")
      }
    UnBData =>
      match unwrap_data(args[0]).kind {
        DB(bs) => Con(Constant::ByteString(bs))
        _ => eval_fail("unBData expected B")
      }
    EqualsData =>
      Con(
        Constant::Boolean(
          CekData::equals(unwrap_data(args[0]), unwrap_data(args[1])),
        ),
      )
    MkPairData =>
      PairVal(
        PlutusType::Data,
        PlutusType::Data,
        DataVal(unwrap_data(args[0])),
        DataVal(unwrap_data(args[1])),
      )
    MkNilData => {
      unwrap_unit(args[0])
      ListVal(PlutusType::Data, LNil)
    }
    MkNilPairData => {
      unwrap_unit(args[0])
      ListVal(PlutusType::Pair(PlutusType::Data, PlutusType::Data), LNil)
    }
    SerialiseData =>
      Con(
        Constant::ByteString(
          encode_cek_data_cbor_checked(unwrap_data(args[0]), 256, 262144),
        ),
      )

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
      let max_bits : Int64 = max_bytes.to_int64() * 8L
      if integer_bit_count_abs(input).to_int64() > max_bits {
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
      let acc = if endianness {
        be_bytes_to_bigint(bs)
      } else {
        le_bytes_to_bigint(bs)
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
      let len_i64 = bs.length().to_int64()
      let total_bits = len_i64 * 8L
      if idx_bi < k_bigint_zero ||
        idx_bi >= @bigint.BigInt::from_int64(total_bits) {
        eval_fail("readBit index out of bounds")
      }
      let bit_idx = idx_bi.to_int64()
      let byte_idx = (len_i64 - 1L - bit_idx / 8L).to_int()
      let bit_off = (bit_idx % 8L).to_int()
      let is_set = (((bs[byte_idx].to_int() & 0xff) >> bit_off) & 1) == 1
      Con(Constant::Boolean(is_set))
    }
    WriteBits => {
      let bs = unwrap_bytes(args[0])
      let (elem_t, lst) = unwrap_list(args[1])
      if elem_t != PlutusType::Integer {
        builtin_fail("writeBits expected list integer")
      }
      let set_bit = unwrap_bool(args[2])
      let len_i64 = bs.length().to_int64()
      let total_bits = len_i64 * 8L
      let total_bits_bi = @bigint.BigInt::from_int64(total_bits)
      let out = Array::makei(bs.length(), fn(i) { bs[i].to_int() & 0xff })
      for idx_v in lst.to_value_array() {
        let idx_bi = unwrap_int(idx_v)
        if idx_bi < k_bigint_zero || idx_bi >= total_bits_bi {
          eval_fail("writeBits index out of bounds")
        }
        let bit_idx = idx_bi.to_int64()
        let byte_idx = (len_i64 - 1L - bit_idx / 8L).to_int()
        let mask = 1 << (bit_idx % 8L).to_int()
        out[byte_idx] = if set_bit {
          out[byte_idx] | mask
        } else {
          out[byte_idx] & (0xff ^ mask)
        }
      }
      Con(
        Constant::ByteString(Bytes::from_array(out.map(fn(x) { x.to_byte() }))),
      )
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
      let shift_bi = match variant {
        Conway => unwrap_int(args[1])
        VariantG => unwrap_int64_arg(args[1], "shiftByteString")
      }
      let n = bs.length()
      if n == 0 {
        return Con(Constant::ByteString(bs))
      }
      let total_bits = n.to_int64() * 8L
      let abs_bi = if shift_bi < k_bigint_zero { -shift_bi } else { shift_bi }
      if abs_bi >= @bigint.BigInt::from_int64(total_bits) {
        return Con(Constant::ByteString(Bytes::make(n, (0).to_byte())))
      }
      let shift_amt = shift_bi.to_int64()
      if shift_amt == 0L {
        return Con(Constant::ByteString(bs))
      }
      let abs_shift = if shift_amt < 0L { -shift_amt } else { shift_amt }
      let byte_shift = (abs_shift / 8L).to_int()
      let bit_shift = (abs_shift % 8L).to_int()
      let out = Array::make(n, (0).to_byte())
      if shift_amt > 0L {
        // Left shift toward MSB
        for i = 0; i < n; i = i + 1 {
          let src = i + byte_shift
          if src < n {
            let hi = bs[src].to_int() & 0xff
            let lo = if bit_shift > 0 && src + 1 < n {
              (bs[src + 1].to_int() & 0xff) >> (8 - bit_shift)
            } else {
              0
            }
            out[i] = (((hi << bit_shift) | lo) & 0xff).to_byte()
          }
        }
      } else {
        // Right shift toward LSB
        for i = 0; i < n; i = i + 1 {
          let src = i - byte_shift
          if src >= 0 {
            let lo = bs[src].to_int() & 0xff
            let hi = if bit_shift > 0 && src - 1 >= 0 {
              (bs[src - 1].to_int() & 0xff) << (8 - bit_shift)
            } else {
              0
            }
            out[i] = (((lo >> bit_shift) | hi) & 0xff).to_byte()
          }
        }
      }
      Con(Constant::ByteString(Bytes::from_array(out)))
    }
    RotateByteString => {
      let bs = unwrap_bytes(args[0])
      let shift_bi = match variant {
        Conway => unwrap_int(args[1])
        VariantG => unwrap_int64_arg(args[1], "rotateByteString")
      }
      let n = bs.length()
      if n == 0 {
        return Con(Constant::ByteString(bs))
      }
      let total_bits = n.to_int64() * 8L
      let (_, norm_bi) = floor_div_mod(
        shift_bi,
        @bigint.BigInt::from_int64(total_bits),
      )
      let norm = norm_bi.to_int64()
      if norm == 0L {
        return Con(Constant::ByteString(bs))
      }
      let byte_shift = norm / 8L
      let bit_shift = (norm % 8L).to_int()
      let n_i64 = n.to_int64()
      let out = Array::makei(n, fn(i) {
        let src = ((i.to_int64() + byte_shift) % n_i64).to_int()
        let next = if src + 1 == n { 0 } else { src + 1 }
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
          let bit_pos : Int64 = (len - 1 - byte_idx).to_int64() * 8L +
            ctz_nonzero_byte(v).to_int64()
          return Con(Constant::Integer(@bigint.BigInt::from_int64(bit_pos)))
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
          unwrap_value(args[2]).lookup_coin(
            unwrap_bytes(args[0]),
            unwrap_bytes(args[1]),
          ),
        ),
      )
    UnionValue =>
      match
        LedgerValue::union_value(unwrap_value(args[0]), unwrap_value(args[1])) {
        Err(e) => eval_fail(e)
        Ok(nv) => Con(Constant::Value(nv))
      }
    ValueContains =>
      match
        LedgerValue::contains(unwrap_value(args[0]), unwrap_value(args[1])) {
        Err(e) => eval_fail(e)
        Ok(res) => Con(Constant::Boolean(res))
      }
    ValueData => DataVal(CekData::from_plutus(unwrap_value(args[0]).to_data()))
    UnValueData => {
      let pd = unwrap_data(args[0]).to_plutus_bounded(
        DischargeBudget::default(),
        0,
      )
      match LedgerValue::from_data(pd) {
        Err(e) => eval_fail(e)
        Ok(lv) => Con(Constant::Value(lv))
      }
    }
    ScaleValue =>
      match LedgerValue::scale(unwrap_int(args[0]), unwrap_value(args[1])) {
        Err(e) => eval_fail(e)
        Ok(nv) => Con(Constant::Value(nv))
      }
    MultiIndexArray => {
      let (elem_t, items) = unwrap_array(args[0])
      let (_, idx_list) = unwrap_list(args[1])
      let len = @bigint.BigInt::from_int(items.length())
      let out : Array[CekValue] = []
      let mut rest = idx_list
      let mut n = 0
      while true {
        match rest.head_tail() {
          None => break
          Some((h, t)) => {
            if n >= k_multi_index_max {
              logs.push("multiIndexArray: too many indices (maximum is 1024)")
              eval_fail("multiIndexArray: too many indices")
            }
            let i = unwrap_int(h)
            if i < k_bigint_zero || i >= len {
              logs.push("multiIndexArray: array index out of bounds")
              logs.push("Index: " + i.to_string())
              eval_fail("multiIndexArray: array index out of bounds")
            }
            out.push(items[i.to_int()])
            n = n + 1
            rest = t
          }
        }
      }
      ListVal(elem_t, CekList::from_values(out))
    }
    Policies => {
      let lv = unwrap_value(args[0])
      ListVal(
        PlutusType::ByteString,
        CekList::from_constants(
          lv.entries.map(fn(e) { Constant::ByteString(e.currency) }),
        ),
      )
    }
    AssetCount =>
      Con(
        Constant::Integer(@bigint.BigInt::from_int(unwrap_value(args[0]).size)),
      )
    KeepPolicies | DropPolicies => {
      let keep = f is KeepPolicies
      let (_, id_list) = unwrap_list(args[0])
      let lv = unwrap_value(args[1])
      // Upstream counts every element, repeated and over-long ids included.
      if id_list.length() > k_policy_filter_max_ids {
        eval_fail(f.name() + ": maximum number of policy ids (256) exceeded")
      }
      let ids : Array[Bytes] = []
      let mut rest = id_list
      while true {
        match rest.head_tail() {
          None => break
          Some((h, t)) => {
            ids.push(unwrap_bytes(h))
            rest = t
          }
        }
      }
      let out : Array[LedgerCurrencyEntry] = []
      let mut total = 0
      for entry in lv.entries {
        let mut listed = false
        for id in ids {
          if id == entry.currency {
            listed = true
            break
          }
        }
        if listed == keep {
          out.push(entry)
          total = total + entry.tokens.length()
        }
      }
      Con(Constant::Value({ entries: out, size: total, }))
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
    | Bls12_381_finalVerify =>
      raise EvalErr(CekError::UnsupportedBuiltin(f.name()))
  }
}
