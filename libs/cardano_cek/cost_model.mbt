///|
/// Cardano Plutus V3 (Conway) CEK execution budget, ExMem sizing, and builtin cost models.

///|
#derive(Eq, Debug)
pub(all) struct ExBudget {
  cpu : Int64
  mem : Int64
}

///|
pub fn ExBudget::new(cpu : Int64, mem : Int64) -> ExBudget {
  { cpu, mem }
}

///|
pub fn ExBudget::default_budget() -> ExBudget {
  { cpu: 10000000000L, mem: 14000000L }
}

///|
pub fn ExBudget::unlimited() -> ExBudget {
  { cpu: 9223372036854775807L, mem: 9223372036854775807L }
}

///|
pub fn ExBudget::sub(self : ExBudget, cost : ExBudget) -> ExBudget {
  { cpu: self.cpu - cost.cpu, mem: self.mem - cost.mem }
}

///|
pub fn ExBudget::is_exhausted(self : ExBudget) -> Bool {
  self.cpu < 0L || self.mem < 0L
}

///|
let k_i64_max : Int64 = 9223372036854775807L

///|
let k_i64_min : Int64 = -9223372036854775807L - 1L

///|
fn sat_add_i64(a : Int64, b : Int64) -> Int64 {
  if b > 0L && a > k_i64_max - b {
    k_i64_max
  } else if b < 0L && a < k_i64_min - b {
    k_i64_min
  } else {
    a + b
  }
}

///|
fn sat_mul_i64(a : Int64, b : Int64) -> Int64 {
  if a == 0L || b == 0L {
    return 0L
  }
  if a == k_i64_min {
    return if b > 0L { k_i64_min } else { k_i64_max }
  }
  if b == k_i64_min {
    return if a > 0L { k_i64_min } else { k_i64_max }
  }
  let pos_res = (a > 0L) == (b > 0L)
  let abs_a = if a < 0L { -a } else { a }
  let abs_b = if b < 0L { -b } else { b }
  if abs_a > k_i64_max / abs_b {
    if pos_res { k_i64_max } else { k_i64_min }
  } else {
    a * b
  }
}

///|
priv enum StepKind {
  ConstStep
  VarStep
  LamStep
  AppStep
  DelayStep
  ForceStep
  BuiltinStep
  ConstrStep
  CaseStep
}

///|
#derive(Eq, Debug)
pub(all) struct MachineCosts {
  startup : ExBudget
  constant : ExBudget
  var_cost : ExBudget
  lambda : ExBudget
  apply : ExBudget
  delay : ExBudget
  force : ExBudget
  builtin : ExBudget
  constr : ExBudget
  case_cost : ExBudget
}

///|
pub fn MachineCosts::default() -> MachineCosts {
  MachineCosts::for_version(V3)
}

///|
pub fn MachineCosts::for_version(v : PlutusVersion) -> MachineCosts {
  let step_cpu = match v {
    V1 | V2 => 23000L
    V3 => 16000L
  }
  {
    startup: { cpu: 100L, mem: 100L },
    constant: { cpu: step_cpu, mem: 100L },
    var_cost: { cpu: step_cpu, mem: 100L },
    lambda: { cpu: step_cpu, mem: 100L },
    apply: { cpu: step_cpu, mem: 100L },
    delay: { cpu: step_cpu, mem: 100L },
    force: { cpu: step_cpu, mem: 100L },
    builtin: { cpu: step_cpu, mem: 100L },
    constr: { cpu: step_cpu, mem: 100L },
    case_cost: { cpu: step_cpu, mem: 100L },
  }
}

///|
fn MachineCosts::get(self : MachineCosts, kind : StepKind) -> ExBudget {
  match kind {
    ConstStep => self.constant
    VarStep => self.var_cost
    LamStep => self.lambda
    AppStep => self.apply
    DelayStep => self.delay
    ForceStep => self.force
    BuiltinStep => self.builtin
    ConstrStep => self.constr
    CaseStep => self.case_cost
  }
}

///|
priv enum OneArgCost {
  OneConst(Int64)
  OneLinear(Int64, Int64)
  OneQuad(Int64, Int64, Int64)
}

///|
fn OneArgCost::eval(self : OneArgCost, x : Int64) -> Int64 {
  match self {
    OneConst(c) => c
    OneLinear(i, s) => sat_add_i64(i, sat_mul_i64(s, x))
    OneQuad(c0, c1, c2) =>
      sat_add_i64(
        sat_add_i64(c0, sat_mul_i64(c1, x)),
        sat_mul_i64(c2, sat_mul_i64(x, x)),
      )
  }
}

///|
priv enum TwoArgCost {
  TwoConst(Int64)
  LinearInX(Int64, Int64)
  LinearInY(Int64, Int64)
  AddedSizes(Int64, Int64)
  SubtractedSizes(Int64, Int64, Int64)
  MultipliedSizes(Int64, Int64)
  MinSize(Int64, Int64)
  MaxSize(Int64, Int64)
  LinearOnDiagonal(Int64, Int64, Int64)
  QuadInY(Int64, Int64, Int64)
  ConstAboveDiagonal(Int64, Int64, Int64, Int64, Int64, Int64, Int64, Int64)
  /// `(minimum, c00, c10, c01, c20, c11, c02)`: the quadratic is evaluated at
  /// `(max(x, y), min(x, y))`. Upstream `above_and_below_diagonal` ignores its
  /// `constant` field.
  AboveBelowDiagonal(Int64, Int64, Int64, Int64, Int64, Int64, Int64)
  WithInteraction(Int64, Int64, Int64, Int64)
}

///|
fn max_i64(a : Int64, b : Int64) -> Int64 {
  if a > b { a } else { b }
}

///|
fn min_i64(a : Int64, b : Int64) -> Int64 {
  if a < b { a } else { b }
}

///|
fn quadratic_in_x_and_y(
  min_v : Int64,
  c00 : Int64,
  c10 : Int64,
  c01 : Int64,
  c20 : Int64,
  c11 : Int64,
  c02 : Int64,
  x : Int64,
  y : Int64,
) -> Int64 {
  let raw = sat_add_i64(
    sat_add_i64(
      sat_add_i64(c00, sat_mul_i64(c10, x)),
      sat_add_i64(sat_mul_i64(c01, y), sat_mul_i64(c20, sat_mul_i64(x, x))),
    ),
    sat_add_i64(
      sat_mul_i64(c11, sat_mul_i64(x, y)),
      sat_mul_i64(c02, sat_mul_i64(y, y)),
    ),
  )
  max_i64(min_v, raw)
}

///|
fn TwoArgCost::eval(self : TwoArgCost, x : Int64, y : Int64) -> Int64 {
  match self {
    TwoConst(c) => c
    LinearInX(i, s) => sat_add_i64(i, sat_mul_i64(s, x))
    LinearInY(i, s) => sat_add_i64(i, sat_mul_i64(s, y))
    AddedSizes(i, s) => sat_add_i64(i, sat_mul_i64(s, sat_add_i64(x, y)))
    SubtractedSizes(i, s, m) =>
      max_i64(m, sat_add_i64(i, sat_mul_i64(s, x - y)))
    MultipliedSizes(i, s) => sat_add_i64(i, sat_mul_i64(s, sat_mul_i64(x, y)))
    MinSize(i, s) => sat_add_i64(i, sat_mul_i64(s, min_i64(x, y)))
    MaxSize(i, s) => sat_add_i64(i, sat_mul_i64(s, max_i64(x, y)))
    LinearOnDiagonal(i, s, c) =>
      if x == y { sat_add_i64(i, sat_mul_i64(s, x)) } else { c }
    QuadInY(c0, c1, c2) =>
      sat_add_i64(
        sat_add_i64(c0, sat_mul_i64(c1, y)),
        sat_mul_i64(c2, sat_mul_i64(y, y)),
      )
    ConstAboveDiagonal(c, min_v, c00, c10, c01, c20, c11, c02) =>
      if x < y {
        c
      } else {
        quadratic_in_x_and_y(min_v, c00, c10, c01, c20, c11, c02, x, y)
      }
    AboveBelowDiagonal(min_v, c00, c10, c01, c20, c11, c02) =>
      quadratic_in_x_and_y(
        min_v,
        c00,
        c10,
        c01,
        c20,
        c11,
        c02,
        max_i64(x, y),
        min_i64(x, y),
      )
    WithInteraction(c00, c10, c01, c11) =>
      sat_add_i64(
        sat_add_i64(c00, sat_mul_i64(c10, x)),
        sat_add_i64(sat_mul_i64(c01, y), sat_mul_i64(c11, sat_mul_i64(x, y))),
      )
  }
}

///|
priv enum ThreeArgCost {
  ThreeConst(Int64)
  ThreeLinearInX(Int64, Int64)
  ThreeLinearInY(Int64, Int64)
  ThreeLinearInZ(Int64, Int64)
  ThreeQuadInZ(Int64, Int64, Int64)
  LiteralInYOrLinearInZ(Int64, Int64)
  LinearInYAndZ(Int64, Int64, Int64)
  LinearInMaxYZ(Int64, Int64)
  ExpModCost(Int64, Int64, Int64)
}

///|
fn ThreeArgCost::eval(
  self : ThreeArgCost,
  x : Int64,
  y : Int64,
  z : Int64,
) -> Int64 {
  match self {
    ThreeConst(c) => c
    ThreeLinearInX(i, s) => sat_add_i64(i, sat_mul_i64(s, x))
    ThreeLinearInY(i, s) => sat_add_i64(i, sat_mul_i64(s, y))
    ThreeLinearInZ(i, s) => sat_add_i64(i, sat_mul_i64(s, z))
    ThreeQuadInZ(c0, c1, c2) =>
      sat_add_i64(
        sat_add_i64(c0, sat_mul_i64(c1, z)),
        sat_mul_i64(c2, sat_mul_i64(z, z)),
      )
    LiteralInYOrLinearInZ(i, s) =>
      max_i64(y, sat_add_i64(i, sat_mul_i64(s, z)))
    LinearInYAndZ(i, sy, sz) =>
      sat_add_i64(i, sat_add_i64(sat_mul_i64(sy, y), sat_mul_i64(sz, z)))
    LinearInMaxYZ(i, s) => sat_add_i64(i, sat_mul_i64(s, max_i64(y, z)))
    ExpModCost(c00, c11, c12) => {
      let yz = sat_mul_i64(y, z)
      let base = sat_add_i64(
        c00,
        sat_add_i64(sat_mul_i64(c11, yz), sat_mul_i64(c12, sat_mul_i64(yz, z))),
      )
      if x > z {
        sat_add_i64(base, base / 2L)
      } else {
        base
      }
    }
  }
}

///|
let k_bi_i64_max : BigInt = @bigint.BigInt::from_int64(9223372036854775807L)

///|
let k_bi_i64_min : BigInt = @bigint.BigInt::from_int64(-9223372036854775807L) -
  k_bigint_one

///|
/// Limb-level bit length of `|n|` (O(1) for non-negative `BigInt`, zero quadratic shifting).
fn integer_bit_count_abs(n : BigInt) -> Int {
  if n.is_zero() {
    0
  } else if n < k_bigint_zero {
    (-n).bit_length()
  } else {
    n.bit_length()
  }
}

///|
fn integer_ex_mem(n : BigInt) -> Int64 {
  let bits = integer_bit_count_abs(n)
  if bits == 0 {
    1L
  } else {
    ((bits - 1) / 64 + 1).to_int64()
  }
}

///|
fn bytestring_ex_mem(bs : Bytes) -> Int64 {
  if bs.length() == 0 {
    1L
  } else {
    ((bs.length() - 1) / 8 + 1).to_int64()
  }
}

///|
/// Number of Unicode characters of a MoonBit UTF-16 `String`. An unpaired
/// surrogate counts as one character.
fn string_char_count(s : String) -> Int64 {
  let n = s.length()
  let mut chars = 0L
  let mut i = 0
  while i < n {
    let u = s[i].to_int()
    if u >= 0xd800 && u <= 0xdbff && i + 1 < n {
      let lo = s[i + 1].to_int()
      if lo >= 0xdc00 && lo <= 0xdfff {
        i = i + 1
      }
    }
    chars = chars + 1L
    i = i + 1
  }
  chars
}

///|
/// Zero-allocation UTF-8 byte length of a MoonBit UTF-16 `String`.
fn string_ex_mem(s : String) -> Int64 {
  let n = s.length()
  let mut bytes = 0L
  let mut i = 0
  while i < n {
    let u = s[i].to_int()
    if u <= 0x7f {
      bytes = bytes + 1L
      i = i + 1
    } else if u <= 0x7ff {
      bytes = bytes + 2L
      i = i + 1
    } else if u >= 0xd800 && u <= 0xdbff && i + 1 < n {
      let lo = s[i + 1].to_int()
      if lo >= 0xdc00 && lo <= 0xdfff {
        bytes = bytes + 4L
        i = i + 2
      } else {
        bytes = bytes + 3L
        i = i + 1
      }
    } else {
      bytes = bytes + 3L
      i = i + 1
    }
  }
  bytes
}

///|
fn size_ex_mem(v : Int64) -> Int64 {
  if v <= 0L {
    0L
  } else {
    (v - 1L) / 8L + 1L
  }
}

///|
fn bigint_to_i64_checked(n : BigInt) -> Int64? {
  if n < k_bi_i64_min || n > k_bi_i64_max {
    return None
  }
  Some(n.to_int64())
}

///|
fn integer_costed_literally(n : BigInt) -> Int64 {
  let abs_n = if n < k_bigint_zero { -n } else { n }
  match bigint_to_i64_checked(abs_n) {
    Some(v) => v
    None => k_i64_max
  }
}

///|
fn log2_floor_int(n : Int) -> Int {
  let mut v = n
  let mut r = 0
  while v > 1 {
    v = v >> 1
    r = r + 1
  }
  r
}

///|
fn value_max_depth(v : LedgerValue) -> Int64 {
  let outer = v.entries.length()
  let mut max_inner = 0
  for e in v.entries {
    if e.tokens.length() > max_inner {
      max_inner = e.tokens.length()
    }
  }
  let lo = if outer > 0 { log2_floor_int(outer) + 1 } else { 0 }
  let li = if max_inner > 0 { log2_floor_int(max_inner) + 1 } else { 0 }
  (lo + li).to_int64()
}

///|
/// Which upstream builtin costing the machine applies.
///
/// - `VariantC`: `builtinCostModelC.json` with the size measures of builtin
///   semantics variant C. This is the default.
/// - `VariantG`: `builtinCostModelE.json` with the size measures of builtin
///   semantics variant G. Upstream uses this pair as its testing default, and
///   the `plutus-conformance` budget expectations are recorded with it.
///
/// The two differ in: the CPU model of `divideInteger`, `modInteger`,
/// `quotientInteger`, `remainderInteger` and `equalsByteString`; and the size
/// measure of the string arguments of `appendString`, `equalsString` and
/// `encodeUtf8` (characters in C, UTF-8 bytes divided by 4 in G).
#derive(Eq, Debug)
pub(all) enum BuiltinVariant {
  VariantC
  VariantG
}

///|
#derive(Eq, Debug)
pub(all) struct CostModel {
  version : PlutusVersion
  machine : MachineCosts
  slippage : Int
  builtin_cpu_overrides : Array[(String, Int64)]
  builtin_variant : BuiltinVariant
}

///|
pub fn CostModel::for_version(v : PlutusVersion) -> CostModel {
  {
    version: v,
    machine: MachineCosts::for_version(v),
    slippage: 200,
    builtin_cpu_overrides: [],
    builtin_variant: VariantC,
  }
}

///|
/// The cost model that upstream `plutus-conformance` evaluates with
/// (`defaultCostModelParamsForTesting`): Plutus V3 machine costs and
/// `BuiltinVariant::VariantG`.
pub fn CostModel::upstream_testing() -> CostModel {
  { ..CostModel::for_version(V3), builtin_variant: VariantG }
}

///|
pub fn CostModel::default() -> CostModel {
  CostModel::for_version(V3)
}

///|
/// Deterministic language-view tag committing to the exact active CostModel parameters.
/// Returns `"PlutusV3-Conway-v1"` for canonical Conway Plutus V3 defaults.
pub fn CostModel::language_view_tag(self : CostModel) -> String {
  if self == CostModel::default() {
    return "PlutusV3-Conway-v1"
  }
  let sb = StringBuilder()
  sb.write_string(self.version.to_string())
  sb.write_string(":slip=")
  sb.write_string(self.slippage.to_string())
  sb.write_string(":st=")
  sb.write_string(self.machine.startup.cpu.to_string())
  sb.write_string("/")
  sb.write_string(self.machine.startup.mem.to_string())
  sb.write_string(":var=")
  sb.write_string(self.machine.var_cost.cpu.to_string())
  sb.write_string("/")
  sb.write_string(self.machine.var_cost.mem.to_string())
  sb.write_string(":app=")
  sb.write_string(self.machine.apply.cpu.to_string())
  sb.write_string("/")
  sb.write_string(self.machine.apply.mem.to_string())
  sb.write_string(":lam=")
  sb.write_string(self.machine.lambda.cpu.to_string())
  sb.write_string("/")
  sb.write_string(self.machine.lambda.mem.to_string())
  sb.write_string(":con=")
  sb.write_string(self.machine.constant.cpu.to_string())
  sb.write_string("/")
  sb.write_string(self.machine.constant.mem.to_string())
  sb.write_string(":b=")
  sb.write_string(self.machine.builtin.cpu.to_string())
  sb.write_string("/")
  sb.write_string(self.machine.builtin.mem.to_string())
  match self.builtin_variant {
    VariantC => ()
    VariantG => sb.write_string(":bv=G")
  }
  for ov in self.builtin_cpu_overrides {
    sb.write_string(":ov=")
    sb.write_string(ov.0)
    sb.write_string("=")
    sb.write_string(ov.1.to_string())
  }
  sb.to_string()
}

///|
fn CostModel::builtin_cost_for(
  self : CostModel,
  fn_tag : DefaultFunction,
  s0 : Int64,
  s1 : Int64,
  s2 : Int64,
) -> ExBudget {
  let base = builtin_cost(self.builtin_variant, fn_tag, s0, s1, s2)
  if self.builtin_cpu_overrides.length() == 0 {
    return base
  }
  let name = fn_tag.name()
  for ov in self.builtin_cpu_overrides {
    if ov.0 == name {
      return { cpu: ov.1, mem: base.mem }
    }
  }
  base
}

///|
fn eval_one(mem : OneArgCost, cpu : OneArgCost, x : Int64) -> ExBudget {
  { cpu: cpu.eval(x), mem: mem.eval(x) }
}

///|
fn eval_two(
  mem : TwoArgCost,
  cpu : TwoArgCost,
  x : Int64,
  y : Int64,
) -> ExBudget {
  { cpu: cpu.eval(x, y), mem: mem.eval(x, y) }
}

///|
fn eval_three(
  mem : ThreeArgCost,
  cpu : ThreeArgCost,
  x : Int64,
  y : Int64,
  z : Int64,
) -> ExBudget {
  { cpu: cpu.eval(x, y, z), mem: mem.eval(x, y, z) }
}

///|
/// Compute the ExBudget cost for a builtin invocation. The constants are those of
/// upstream `builtinCostModelC.json` (`VariantC`) and `builtinCostModelE.json`
/// (`VariantG`) at IntersectMBO/plutus commit 0485f672.
fn builtin_cost(
  variant : BuiltinVariant,
  fn_tag : DefaultFunction,
  s0 : Int64,
  s1 : Int64,
  s2 : Int64,
) -> ExBudget {
  match fn_tag {
    AddInteger | SubtractInteger =>
      eval_two(MaxSize(1L, 1L), MaxSize(100788L, 420L), s0, s1)
    MultiplyInteger =>
      eval_two(AddedSizes(0L, 1L), MultipliedSizes(90434L, 519L), s0, s1)
    DivideInteger | QuotientInteger | RemainderInteger | ModInteger => {
      let mem = match fn_tag {
        DivideInteger | QuotientInteger => SubtractedSizes(0L, 1L, 1L)
        _ => LinearInY(0L, 1L)
      }
      let cpu = match (variant, fn_tag) {
        (VariantC, _) =>
          ConstAboveDiagonal(85848L, 85848L, 123203L, 1716L, 7305L, 57L, 549L, -900L)
        (VariantG, DivideInteger) | (VariantG, ModInteger) =>
          AboveBelowDiagonal(85848L, 123203L, 1716L, 7305L, 57L, 960L, -900L)
        (VariantG, _) =>
          ConstAboveDiagonal(85848L, 85848L, 123203L, 1716L, 7305L, 57L, 960L, -900L)
      }
      eval_two(mem, cpu, s0, s1)
    }
    EqualsInteger =>
      eval_two(TwoConst(1L), MinSize(51775L, 558L), s0, s1)
    LessThanInteger =>
      eval_two(TwoConst(1L), MinSize(44749L, 541L), s0, s1)
    LessThanEqualsInteger =>
      eval_two(TwoConst(1L), MinSize(43285L, 552L), s0, s1)
    AppendByteString =>
      eval_two(AddedSizes(0L, 1L), AddedSizes(1000L, 173L), s0, s1)
    ConsByteString =>
      eval_two(AddedSizes(0L, 1L), LinearInY(72010L, 178L), s0, s1)
    SliceByteString =>
      eval_three(ThreeLinearInZ(4L, 0L), ThreeLinearInZ(20467L, 1L), s0, s1, s2)
    LengthOfByteString => { cpu: 22100L, mem: 10L }
    IndexByteString => { cpu: 13169L, mem: 4L }
    EqualsByteString => {
      let cpu = match variant {
        VariantC => LinearOnDiagonal(29498L, 38L, 24548L)
        VariantG => LinearOnDiagonal(28755L, 75L, 30623L)
      }
      eval_two(TwoConst(1L), cpu, s0, s1)
    }
    LessThanByteString | LessThanEqualsByteString =>
      eval_two(TwoConst(1L), MinSize(28999L, 74L), s0, s1)
    Sha2_256 =>
      eval_one(OneConst(4L), OneLinear(270652L, 22588L), s0)
    Sha3_256 =>
      eval_one(OneConst(4L), OneLinear(1457325L, 64566L), s0)
    Blake2b_256 =>
      eval_one(OneConst(4L), OneLinear(201305L, 8356L), s0)
    Blake2b_224 =>
      eval_one(OneConst(4L), OneLinear(207616L, 8310L), s0)
    Keccak_256 =>
      eval_one(OneConst(4L), OneLinear(2261318L, 64571L), s0)
    Ripemd_160 =>
      eval_one(OneConst(3L), OneLinear(1964219L, 24520L), s0)
    VerifyEd25519Signature =>
      eval_three(ThreeConst(10L), ThreeLinearInY(53384111L, 14333L), s0, s1, s2)
    VerifyEcdsaSecp256k1Signature => { cpu: 43053543L, mem: 10L }
    VerifySchnorrSecp256k1Signature =>
      eval_three(ThreeConst(10L), ThreeLinearInY(43574283L, 26308L), s0, s1, s2)
    AppendString =>
      eval_two(AddedSizes(4L, 1L), AddedSizes(1000L, 59957L), s0, s1)
    EqualsString =>
      eval_two(TwoConst(1L), LinearOnDiagonal(1000L, 60594L, 39184L), s0, s1)
    EncodeUtf8 =>
      eval_one(OneLinear(4L, 2L), OneLinear(1000L, 42921L), s0)
    DecodeUtf8 =>
      eval_one(OneLinear(4L, 2L), OneLinear(91189L, 769L), s0)
    IfThenElse => { cpu: 76049L, mem: 1L }
    ChooseUnit => { cpu: 61462L, mem: 4L }
    Trace => { cpu: 59498L, mem: 32L }
    FstPair => { cpu: 141895L, mem: 32L }
    SndPair => { cpu: 141992L, mem: 32L }
    ChooseList => { cpu: 132994L, mem: 32L }
    MkCons => { cpu: 72362L, mem: 32L }
    HeadList => { cpu: 83150L, mem: 32L }
    TailList => { cpu: 81663L, mem: 32L }
    NullList => { cpu: 74433L, mem: 32L }
    ChooseData => { cpu: 94375L, mem: 32L }
    ConstrData => { cpu: 22151L, mem: 32L }
    MapData => { cpu: 68246L, mem: 32L }
    ListData => { cpu: 33852L, mem: 32L }
    IData => { cpu: 15299L, mem: 32L }
    BData => { cpu: 11183L, mem: 32L }
    UnConstrData => { cpu: 24588L, mem: 32L }
    UnMapData => { cpu: 24623L, mem: 32L }
    UnListData => { cpu: 25933L, mem: 32L }
    UnIData => { cpu: 20744L, mem: 32L }
    UnBData => { cpu: 20142L, mem: 32L }
    EqualsData =>
      eval_two(TwoConst(1L), MinSize(898148L, 27279L), s0, s1)
    MkPairData => { cpu: 11546L, mem: 32L }
    MkNilData => { cpu: 7243L, mem: 32L }
    MkNilPairData => { cpu: 7391L, mem: 32L }
    SerialiseData =>
      eval_one(OneLinear(0L, 2L), OneLinear(955506L, 213312L), s0)
    IntegerToByteString =>
      eval_three(
        LiteralInYOrLinearInZ(0L, 1L),
        ThreeQuadInZ(1293828L, 28716L, 63L),
        s0,
        s1,
        s2,
      )
    ByteStringToInteger =>
      eval_two(
        LinearInY(0L, 1L),
        QuadInY(1006041L, 43623L, 251L),
        s0,
        s1,
      )
    AndByteString | OrByteString | XorByteString =>
      eval_three(
        LinearInMaxYZ(0L, 1L),
        LinearInYAndZ(100181L, 726L, 719L),
        s0,
        s1,
        s2,
      )
    ComplementByteString =>
      eval_one(OneLinear(0L, 1L), OneLinear(107878L, 680L), s0)
    ReadBit => { cpu: 95336L, mem: 1L }
    WriteBits =>
      eval_three(ThreeLinearInX(0L, 1L), ThreeLinearInY(281145L, 18848L), s0, s1, s2)
    ReplicateByte =>
      eval_two(LinearInX(1L, 1L), LinearInX(180194L, 159L), s0, s1)
    ShiftByteString =>
      eval_two(LinearInX(0L, 1L), LinearInX(158519L, 8942L), s0, s1)
    RotateByteString =>
      eval_two(LinearInX(0L, 1L), LinearInX(159378L, 8813L), s0, s1)
    CountSetBits =>
      eval_one(OneConst(1L), OneLinear(107490L, 3298L), s0)
    FindFirstSetBit =>
      eval_one(OneConst(1L), OneLinear(106057L, 655L), s0)
    ExpModInteger =>
      eval_three(
        ThreeLinearInZ(0L, 1L),
        ExpModCost(607153L, 231697L, 53144L),
        s0,
        s1,
        s2,
      )
    DropList =>
      eval_two(TwoConst(4L), LinearInX(116711L, 1957L), s0, s1)
    LengthOfArray => { cpu: 231883L, mem: 10L }
    ListToArray =>
      eval_one(OneLinear(7L, 1L), OneLinear(1000L, 24838L), s0)
    IndexArray => { cpu: 232010L, mem: 32L }
    InsertCoin =>
      eval_one(OneLinear(47L, 27L), OneLinear(390841L, 30257L), s0)
    LookupCoin =>
      eval_three(ThreeConst(1L), ThreeLinearInZ(219951L, 9444L), s0, s1, s2)
    UnionValue =>
      eval_two(
        AddedSizes(26L, 29L),
        WithInteraction(1000L, 228052L, 228052L, 3L),
        s0,
        s1,
      )
    ValueContains =>
      eval_two(
        TwoConst(1L),
        ConstAboveDiagonal(213283L, 0L, 618401L, 1998L, 28258L, 0L, 0L, 0L),
        s0,
        s1,
      )
    ValueData =>
      eval_one(OneLinear(2L, 22L), OneLinear(1000L, 38159L), s0)
    UnValueData =>
      eval_one(OneLinear(14L, 18L), OneQuad(1000L, 128595L, 1L), s0)
    ScaleValue =>
      eval_two(LinearInY(14L, 29L), LinearInY(1000L, 383231L), s0, s1)
    MultiIndexArray =>
      eval_two(LinearInY(4L, 3L), QuadInY(326163L, 12304L, 2L), s0, s1)
    Policies => eval_one(OneLinear(4L, 3L), OneLinear(930912L, 13220L), s0)
    AssetCount => { cpu: 129043L, mem: 10L }
    KeepPolicies =>
      eval_two(MultipliedSizes(32L, 32L), MultipliedSizes(335279L, 57077L), s0, s1)
    DropPolicies =>
      eval_two(MultipliedSizes(32L, 36L), MultipliedSizes(345402L, 57932L), s0, s1)
    Bls12_381_G1_add => { cpu: 962335L, mem: 18L }
    Bls12_381_G1_neg => { cpu: 267929L, mem: 18L }
    Bls12_381_G1_scalarMul =>
      eval_two(TwoConst(18L), LinearInX(76433006L, 8868L), s0, s1)
    Bls12_381_G1_equal => { cpu: 442008L, mem: 1L }
    Bls12_381_G1_compress => { cpu: 2780678L, mem: 6L }
    Bls12_381_G1_uncompress => { cpu: 52948122L, mem: 18L }
    Bls12_381_G1_hashToGroup =>
      eval_two(TwoConst(18L), LinearInX(52538055L, 3756L), s0, s1)
    Bls12_381_G1_multiScalarMul =>
      eval_two(TwoConst(18L), LinearInX(321837444L, 25087669L), s0, s1)
    Bls12_381_G2_add => { cpu: 1995836L, mem: 36L }
    Bls12_381_G2_neg => { cpu: 284546L, mem: 36L }
    Bls12_381_G2_scalarMul =>
      eval_two(TwoConst(36L), LinearInX(158221314L, 26549L), s0, s1)
    Bls12_381_G2_equal => { cpu: 901022L, mem: 1L }
    Bls12_381_G2_compress => { cpu: 3227919L, mem: 12L }
    Bls12_381_G2_uncompress => { cpu: 74698472L, mem: 36L }
    Bls12_381_G2_hashToGroup =>
      eval_two(TwoConst(36L), LinearInX(166917843L, 4307L), s0, s1)
    Bls12_381_G2_multiScalarMul =>
      eval_two(TwoConst(36L), LinearInX(617887431L, 67302824L), s0, s1)
    Bls12_381_millerLoop => { cpu: 254006273L, mem: 72L }
    Bls12_381_mulMlResult => { cpu: 2174038L, mem: 72L }
    Bls12_381_finalVerify => { cpu: 333849714L, mem: 1L }
  }
}
