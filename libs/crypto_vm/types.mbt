///|
/// Core types for Selune v0.3.0 deterministic consensus capability gate (`SCR-007`)
/// and versioned metered Wasm bytecode interpreter (`SCR-008`, `SCR-009`).

///|
pub const CRYPTO_VM_VERSION : Int = 1

///|
pub const WASM_PAGE_SIZE : Int = 65536

///|
pub const HOST_ABI_MODULE_V1 : String = "selune_v1"

///|
/// Forbidden or gated runtime capability categories (`SCR-007`).
#derive(Eq, Debug)
pub(all) enum CapabilityKind {
  Time
  Entropy
  Io
  Threading
  Reflection
  DynamicLoad
  UnrestrictedFfi
  FloatingPoint
  UnknownFeature
  UnknownImport
}

///|
pub fn CapabilityKind::tag(self : CapabilityKind) -> Int {
  match self {
    Time => 1
    Entropy => 2
    Io => 3
    Threading => 4
    Reflection => 5
    DynamicLoad => 6
    UnrestrictedFfi => 7
    FloatingPoint => 8
    UnknownFeature => 9
    UnknownImport => 10
  }
}

///|
/// Import or artifact mechanism through which a prohibited capability was reached (`SCR-007`).
#derive(Eq, Debug)
pub(all) enum ImportMechanism {
  DirectPackageImport
  TransitiveDependency
  NativeFfiStub
  JsInlineFfi
  WasmHostImport
  UnreachableCodeInstruction
  ManifestDeclaration
}

///|
pub fn ImportMechanism::tag(self : ImportMechanism) -> Int {
  match self {
    DirectPackageImport => 1
    TransitiveDependency => 2
    NativeFfiStub => 3
    JsInlineFfi => 4
    WasmHostImport => 5
    UnreachableCodeInstruction => 6
    ManifestDeclaration => 7
  }
}

///|
#derive(Eq, Debug)
pub(all) struct DeclaredImport {
  mechanism : ImportMechanism
  module_name : String
  symbol : String
}

///|
/// Deterministic manifest descriptor for consensus package-graph gating (`SCR-007`).
#derive(Eq, Debug)
pub(all) struct PackageManifest {
  package_id : String
  version : String
  dependencies : Array[String]
  imports : Array[DeclaredImport]
  native_stubs : Array[String]
  js_externs : Array[String]
  declared_capabilities : Array[CapabilityKind]
  wasm_artifact : Bytes?
}

///|
#derive(Eq, Debug)
pub(all) struct CapabilityViolation {
  package_id : String
  dependency_path : Array[String]
  capability : CapabilityKind
  mechanism : ImportMechanism
  subject : String
  detail : String
}

///|
#derive(Eq, Debug)
pub(all) struct ConsensusCapabilityPolicy {
  vm_policy : VmAdmissionPolicy
  allowed_package_prefixes : Array[String]
  allow_host_abi_imports : Bool
}

///|
pub fn ConsensusCapabilityPolicy::default_v030() -> ConsensusCapabilityPolicy {
  {
    vm_policy: VmAdmissionPolicy::default_v030(),
    allowed_package_prefixes: [
      "hoskinson/agentic_crypto_types",
      "moonbitlang/core/builtin",
      "moonbitlang/core/bytes",
      "moonbitlang/core/array",
      "moonbitlang/core/int",
      "moonbitlang/core/int64",
      "moonbitlang/core/uint",
      "moonbitlang/core/uint64",
      "moonbitlang/core/option",
      "moonbitlang/core/result",
      "moonbitlang/core/string",
      "moonbitlang/core/buffer",
    ],
    allow_host_abi_imports: true,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PackageGateReceipt {
  root_package_id : String
  checked_packages : Array[String]
  checked_wasm_digests : Array[@ct.Digest32]
  policy_version : Int
}

///|
#derive(Eq, Debug)
pub(all) struct GateRejection {
  error_code : @ct.ProtocolErrorCode
  violations : Array[CapabilityViolation]
  detail : String
}

///|
/// Consensus Wasm deterministic value types (integer-only; floats/refs rejected).
#derive(Eq, Debug)
pub(all) enum ValType {
  I32
  I64
}

///|
#derive(Eq, Debug)
pub(all) enum Val {
  I32(Int)
  I64(Int64)
}

///|
pub fn Val::val_type(self : Val) -> ValType {
  match self {
    I32(_) => I32
    I64(_) => I64
  }
}

///|
#derive(Eq, Debug)
pub(all) enum BlockType {
  Empty
  Val(ValType)
}

///|
#derive(Eq, Debug)
pub(all) struct FuncType {
  params : Array[ValType]
  results : Array[ValType]
}

///|
/// Bounded deterministic host ABI functions (`selune_v1`, `SCR-007`, `SCR-009`).
#derive(Eq, Debug)
pub(all) enum HostAbiFn {
  InputLen
  InputRead
  StateGet
  StatePut
  StateDel
  EmitOutput
  Sha256
}

///|
pub fn HostAbiFn::name(self : HostAbiFn) -> String {
  match self {
    InputLen => "input_len"
    InputRead => "input_read"
    StateGet => "state_get"
    StatePut => "state_put"
    StateDel => "state_del"
    EmitOutput => "emit_output"
    Sha256 => "sha256"
  }
}

///|
pub fn HostAbiFn::signature(self : HostAbiFn) -> FuncType {
  match self {
    InputLen => { params: [], results: [I32] }
    InputRead => { params: [I32, I32, I32], results: [I32] }
    StateGet => { params: [I32, I32, I32, I32], results: [I32] }
    StatePut => { params: [I32, I32, I32, I32], results: [I32] }
    StateDel => { params: [I32, I32], results: [I32] }
    EmitOutput => { params: [I32, I32], results: [I32] }
    Sha256 => { params: [I32, I32, I32], results: [I32] }
  }
}

///|
pub fn HostAbiFn::lookup(module_name : String, field_name : String) -> HostAbiFn? {
  if module_name != HOST_ABI_MODULE_V1 {
    return None
  }
  match field_name {
    "input_len" => Some(InputLen)
    "input_read" => Some(InputRead)
    "state_get" => Some(StateGet)
    "state_put" => Some(StatePut)
    "state_del" => Some(StateDel)
    "emit_output" => Some(EmitOutput)
    "sha256" => Some(Sha256)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) struct WasmImport {
  module_name : String
  field_name : String
  type_idx : Int
  host_fn : HostAbiFn
}

///|
#derive(Eq, Debug)
pub(all) struct MemoryLimits {
  initial_pages : Int
  declared_max_pages : Int?
  effective_max_pages : Int
}

///|
#derive(Eq, Debug)
pub(all) struct GlobalDef {
  val_type : ValType
  mutable : Bool
  init : Val
}

///|
#derive(Eq, Debug)
pub(all) enum ExportKind {
  Func
  Memory
  Global
}

///|
#derive(Eq, Debug)
pub(all) struct WasmExport {
  name : String
  kind : ExportKind
  index : Int
}

///|
#derive(Eq, Debug)
pub(all) struct DataSegment {
  offset : Int
  bytes : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct MemArg {
  align : Int
  offset : Int
}

///|
/// Deterministic WebAssembly 1.0 integer core instruction set (`SCR-008`, `SCR-009`).
#derive(Eq, Debug)
pub(all) enum Instr {
  Unreachable
  Nop
  Block(BlockType)
  Loop(BlockType)
  If(BlockType)
  Else
  End
  Br(Int)
  BrIf(Int)
  BrTable(Array[Int], Int)
  Return
  Call(Int)
  Drop
  Select
  LocalGet(Int)
  LocalSet(Int)
  LocalTee(Int)
  GlobalGet(Int)
  GlobalSet(Int)
  I32Load(MemArg)
  I64Load(MemArg)
  I32Load8S(MemArg)
  I32Load8U(MemArg)
  I32Load16S(MemArg)
  I32Load16U(MemArg)
  I64Load8S(MemArg)
  I64Load8U(MemArg)
  I64Load16S(MemArg)
  I64Load16U(MemArg)
  I64Load32S(MemArg)
  I64Load32U(MemArg)
  I32Store(MemArg)
  I64Store(MemArg)
  I32Store8(MemArg)
  I32Store16(MemArg)
  I64Store8(MemArg)
  I64Store16(MemArg)
  I64Store32(MemArg)
  MemorySize
  MemoryGrow
  I32Const(Int)
  I64Const(Int64)
  I32Eqz
  I32Eq
  I32Ne
  I32LtS
  I32LtU
  I32GtS
  I32GtU
  I32LeS
  I32LeU
  I32GeS
  I32GeU
  I64Eqz
  I64Eq
  I64Ne
  I64LtS
  I64LtU
  I64GtS
  I64GtU
  I64LeS
  I64LeU
  I64GeS
  I64GeU
  I32Clz
  I32Ctz
  I32Popcnt
  I32Add
  I32Sub
  I32Mul
  I32DivS
  I32DivU
  I32RemS
  I32RemU
  I32And
  I32Or
  I32Xor
  I32Shl
  I32ShrS
  I32ShrU
  I32Rotl
  I32Rotr
  I64Clz
  I64Ctz
  I64Popcnt
  I64Add
  I64Sub
  I64Mul
  I64DivS
  I64DivU
  I64RemS
  I64RemU
  I64And
  I64Or
  I64Xor
  I64Shl
  I64ShrS
  I64ShrU
  I64Rotl
  I64Rotr
  I32WrapI64
  I64ExtendI32S
  I64ExtendI32U
}

///|
#derive(Eq, Debug)
pub(all) struct FuncBody {
  type_idx : Int
  locals : Array[ValType]
  code : Array[Instr]
  end_pc : Array[Int]
  else_pc : Array[Int]
}

///|
/// Opaque validated WebAssembly module admitted by `validate_wasm_module`.
/// Fields are private so external callers cannot forge an unvalidated module.
#derive(Eq, Debug)
pub struct ValidatedModule {
  priv module_digest : @ct.Digest32
  priv types : Array[FuncType]
  priv imports : Array[WasmImport]
  priv functions : Array[FuncBody]
  priv memory : MemoryLimits?
  priv globals : Array[GlobalDef]
  priv exports : Array[WasmExport]
  priv data_segments : Array[DataSegment]
  priv admitted_max_memory_pages : Int
  priv admitted_max_call_depth : Int
  priv admitted_max_output_bytes : Int
}

///|
pub fn ValidatedModule::module_digest(self : ValidatedModule) -> @ct.Digest32 {
  self.module_digest
}

///|
pub fn ValidatedModule::admitted_max_memory_pages(
  self : ValidatedModule,
) -> Int {
  self.admitted_max_memory_pages
}

///|
pub fn ValidatedModule::admitted_max_call_depth(self : ValidatedModule) -> Int {
  self.admitted_max_call_depth
}

///|
pub fn ValidatedModule::admitted_max_output_bytes(
  self : ValidatedModule,
) -> Int {
  self.admitted_max_output_bytes
}

///|
pub fn ValidatedModule::import_count(self : ValidatedModule) -> Int {
  self.imports.length()
}

///|
pub fn ValidatedModule::function_count(self : ValidatedModule) -> Int {
  self.functions.length()
}

///|
pub fn ValidatedModule::export_names(self : ValidatedModule) -> Array[String] {
  let out : Array[String] = []
  for e in self.exports {
    out.push(e.name)
  }
  out
}

///|
/// Versioned instruction & ABI byte metering cost schedule (`SCR-009`).
#derive(Eq, Debug)
pub(all) struct GasSchedule {
  version : Int
  nop_cost : Int64
  const_cost : Int64
  local_op_cost : Int64
  global_op_cost : Int64
  alu_i32_cost : Int64
  alu_i64_cost : Int64
  div_rem_cost : Int64
  control_flow_cost : Int64
  call_base_cost : Int64
  memory_load_cost : Int64
  memory_store_cost : Int64
  memory_size_cost : Int64
  memory_grow_base_cost : Int64
  memory_grow_per_page_cost : Int64
  host_call_base_cost : Int64
  abi_byte_read_cost : Int64
  abi_byte_write_cost : Int64
  abi_hash_per_byte_cost : Int64
}

///|
pub fn GasSchedule::v1() -> GasSchedule {
  {
    version: 1,
    nop_cost: 1L,
    const_cost: 1L,
    local_op_cost: 2L,
    global_op_cost: 3L,
    alu_i32_cost: 2L,
    alu_i64_cost: 3L,
    div_rem_cost: 8L,
    control_flow_cost: 3L,
    call_base_cost: 10L,
    memory_load_cost: 4L,
    memory_store_cost: 5L,
    memory_size_cost: 2L,
    memory_grow_base_cost: 20L,
    memory_grow_per_page_cost: 100L,
    host_call_base_cost: 25L,
    abi_byte_read_cost: 1L,
    abi_byte_write_cost: 2L,
    abi_hash_per_byte_cost: 2L,
  }
}

///|
pub fn GasSchedule::is_valid(self : GasSchedule) -> Bool {
  self.version >= 1 &&
  self.nop_cost >= 1L &&
  self.const_cost >= 1L &&
  self.local_op_cost >= 1L &&
  self.global_op_cost >= 1L &&
  self.alu_i32_cost >= 1L &&
  self.alu_i64_cost >= 1L &&
  self.div_rem_cost >= 1L &&
  self.control_flow_cost >= 1L &&
  self.call_base_cost >= 1L &&
  self.memory_load_cost >= 1L &&
  self.memory_store_cost >= 1L &&
  self.memory_size_cost >= 1L &&
  self.memory_grow_base_cost >= 1L &&
  self.memory_grow_per_page_cost >= 1L &&
  self.host_call_base_cost >= 1L &&
  self.abi_byte_read_cost >= 1L &&
  self.abi_byte_write_cost >= 1L &&
  self.abi_hash_per_byte_cost >= 1L
}

///|
pub fn GasSchedule::instruction_cost(self : GasSchedule, instr : Instr) -> Int64 {
  match instr {
    Nop => self.nop_cost
    I32Const(_) | I64Const(_) => self.const_cost
    LocalGet(_) | LocalSet(_) | LocalTee(_) => self.local_op_cost
    GlobalGet(_) | GlobalSet(_) => self.global_op_cost
    Unreachable
    | Block(_)
    | Loop(_)
    | If(_)
    | Else
    | End
    | Br(_)
    | BrIf(_)
    | BrTable(_, _)
    | Return
    | Drop
    | Select => self.control_flow_cost
    Call(_) => self.call_base_cost
    I32Load(_)
    | I64Load(_)
    | I32Load8S(_)
    | I32Load8U(_)
    | I32Load16S(_)
    | I32Load16U(_)
    | I64Load8S(_)
    | I64Load8U(_)
    | I64Load16S(_)
    | I64Load16U(_)
    | I64Load32S(_)
    | I64Load32U(_) => self.memory_load_cost
    I32Store(_)
    | I64Store(_)
    | I32Store8(_)
    | I32Store16(_)
    | I64Store8(_)
    | I64Store16(_)
    | I64Store32(_) => self.memory_store_cost
    MemorySize => self.memory_size_cost
    MemoryGrow => self.memory_grow_base_cost
    I32DivS | I32DivU | I32RemS | I32RemU | I64DivS | I64DivU | I64RemS | I64RemU =>
      self.div_rem_cost
    I32Eqz
    | I32Eq
    | I32Ne
    | I32LtS
    | I32LtU
    | I32GtS
    | I32GtU
    | I32LeS
    | I32LeU
    | I32GeS
    | I32GeU
    | I32Clz
    | I32Ctz
    | I32Popcnt
    | I32Add
    | I32Sub
    | I32Mul
    | I32And
    | I32Or
    | I32Xor
    | I32Shl
    | I32ShrS
    | I32ShrU
    | I32Rotl
    | I32Rotr
    | I32WrapI64 => self.alu_i32_cost
    I64Eqz
    | I64Eq
    | I64Ne
    | I64LtS
    | I64LtU
    | I64GtS
    | I64GtU
    | I64LeS
    | I64LeU
    | I64GeS
    | I64GeU
    | I64Clz
    | I64Ctz
    | I64Popcnt
    | I64Add
    | I64Sub
    | I64Mul
    | I64And
    | I64Or
    | I64Xor
    | I64Shl
    | I64ShrS
    | I64ShrU
    | I64Rotl
    | I64Rotr
    | I64ExtendI32S
    | I64ExtendI32U => self.alu_i64_cost
  }
}

///|
/// Admission & execution resource ceilings (`SCR-009`, `@ct.ResourceCeiling`).
#derive(Eq, Debug)
pub(all) struct VmLimits {
  max_gas : Int64
  max_memory_pages : Int
  max_call_depth : Int
  max_value_stack : Int
  max_control_depth : Int
  max_host_calls : Int
  max_output_bytes : Int
  max_module_bytes : Int
  max_functions : Int
  max_locals_per_func : Int
}

///|
pub fn VmLimits::default_v030() -> VmLimits {
  VmLimits::from_resource_ceiling(@ct.ResourceCeiling::default_v030())
}

///|
pub fn VmLimits::from_resource_ceiling(c : @ct.ResourceCeiling) -> VmLimits {
  let pages = c.max_bytes / WASM_PAGE_SIZE
  let clamped_pages = if pages < 1 { 1 } else if pages > 64 { 64 } else { pages }
  let depth = if c.max_depth < 1 { 1 } else { c.max_depth }
  let items = if c.max_items < 1 { 1 } else { c.max_items }
  {
    max_gas: c.max_gas,
    max_memory_pages: clamped_pages,
    max_call_depth: depth,
    max_value_stack: 1024,
    max_control_depth: depth,
    max_host_calls: items,
    max_output_bytes: 65536,
    max_module_bytes: c.max_bytes,
    max_functions: items,
    max_locals_per_func: 256,
  }
}

///|
/// Read-only vs bounded write-set execution mode (`SCR-009`).
#derive(Eq, Debug)
pub(all) enum ExecutionMode {
  ReadOnly
  BoundedWriteSet(Int, Int)
}

///|
#derive(Eq, Debug)
pub(all) struct VmAdmissionPolicy {
  gas_schedule : GasSchedule
  limits : VmLimits
  allow_custom_sections : Bool
  allow_start_section : Bool
}

///|
pub fn VmAdmissionPolicy::default_v030() -> VmAdmissionPolicy {
  {
    gas_schedule: GasSchedule::v1(),
    limits: VmLimits::default_v030(),
    allow_custom_sections: false,
    allow_start_section: false,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum TrapKind {
  OutOfGas
  MemoryPageLimitExceeded
  MemoryOutOfBounds
  CallStackLimitExceeded
  ValueStackLimitExceeded
  ControlStackLimitExceeded
  HostCallLimitExceeded
  OutputCapacityExceeded
  WriteSetEntryLimitExceeded
  WriteSetByteLimitExceeded
  ReadOnlyWriteAttempt
  UnreachableExecuted
  IntegerDivideByZero
  IntegerOverflow
  EntrypointNotFound
  EntrypointSignatureMismatch
  InvalidHostArgument
}

///|
pub fn TrapKind::error_code(self : TrapKind) -> @ct.ProtocolErrorCode {
  match self {
    OutOfGas => @ct.ProtocolErrorCode::OutOfGas
    MemoryPageLimitExceeded | MemoryOutOfBounds =>
      @ct.ProtocolErrorCode::MemoryLimitExceeded
    CallStackLimitExceeded
    | ValueStackLimitExceeded
    | ControlStackLimitExceeded => @ct.ProtocolErrorCode::StackLimitExceeded
    HostCallLimitExceeded => @ct.ProtocolErrorCode::HostCallLimitExceeded
    OutputCapacityExceeded
    | WriteSetEntryLimitExceeded
    | WriteSetByteLimitExceeded => @ct.ProtocolErrorCode::OutputLimitExceeded
    ReadOnlyWriteAttempt => @ct.ProtocolErrorCode::ForbiddenCapability
    UnreachableExecuted
    | IntegerDivideByZero
    | IntegerOverflow
    | EntrypointNotFound
    | EntrypointSignatureMismatch
    | InvalidHostArgument => @ct.ProtocolErrorCode::InvalidEncoding
  }
}

///|
pub fn TrapKind::tag(self : TrapKind) -> Int {
  match self {
    OutOfGas => 1
    MemoryPageLimitExceeded => 2
    MemoryOutOfBounds => 3
    CallStackLimitExceeded => 4
    ValueStackLimitExceeded => 5
    ControlStackLimitExceeded => 6
    HostCallLimitExceeded => 7
    OutputCapacityExceeded => 8
    WriteSetEntryLimitExceeded => 9
    WriteSetByteLimitExceeded => 10
    ReadOnlyWriteAttempt => 11
    UnreachableExecuted => 12
    IntegerDivideByZero => 13
    IntegerOverflow => 14
    EntrypointNotFound => 15
    EntrypointSignatureMismatch => 16
    InvalidHostArgument => 17
  }
}

///|
#derive(Eq, Debug)
pub(all) struct VmRejection {
  error_code : @ct.ProtocolErrorCode
  capability : CapabilityKind?
  offset : Int
  detail : String
}

///|
#derive(Eq, Debug)
pub(all) enum WriteOp {
  Put(Bytes, Bytes)
  Delete(Bytes)
}

///|
#derive(Eq, Debug)
pub(all) struct StateEntry {
  key : Bytes
  value : Bytes
}

///|
/// Canonical byte-lexicographically ordered key-value state store (`SCR-008`, `SCR-009`).
#derive(Eq, Debug)
pub(all) struct StateStore {
  entries : Array[StateEntry]
}

///|
pub fn StateStore::empty() -> StateStore {
  { entries: [] }
}

///|
pub fn StateStore::from_pairs(pairs : Array[(Bytes, Bytes)]) -> StateStore {
  let mut store = StateStore::empty()
  for pair in pairs {
    store = store.with_put(pair.0, pair.1)
  }
  store
}

///|
pub fn StateStore::get(self : StateStore, key : Bytes) -> Bytes? {
  let mut lo = 0
  let mut hi = self.entries.length()
  while lo < hi {
    let mid = lo + (hi - lo) / 2
    let cmp = lex_compare_bytes(self.entries[mid].key, key)
    if cmp == 0 {
      return Some(self.entries[mid].value)
    } else if cmp < 0 {
      lo = mid + 1
    } else {
      hi = mid
    }
  }
  None
}

///|
pub fn StateStore::with_put(
  self : StateStore,
  key : Bytes,
  value : Bytes,
) -> StateStore {
  let out : Array[StateEntry] = []
  let mut inserted = false
  for entry in self.entries {
    if !inserted {
      let cmp = lex_compare_bytes(entry.key, key)
      if cmp == 0 {
        out.push({ key, value })
        inserted = true
      } else if cmp > 0 {
        out.push({ key, value })
        out.push(entry)
        inserted = true
      } else {
        out.push(entry)
      }
    } else {
      out.push(entry)
    }
  }
  if !inserted {
    out.push({ key, value })
  }
  { entries: out }
}

///|
pub fn StateStore::with_delete(self : StateStore, key : Bytes) -> StateStore {
  let out : Array[StateEntry] = []
  for entry in self.entries {
    if lex_compare_bytes(entry.key, key) != 0 {
      out.push(entry)
    }
  }
  { entries: out }
}

///|
pub fn StateStore::apply_writes(
  self : StateStore,
  writes : Array[WriteOp],
) -> StateStore {
  let mut cur = self
  for w in writes {
    match w {
      Put(k, v) => cur = cur.with_put(k, v)
      Delete(k) => cur = cur.with_delete(k)
    }
  }
  cur
}

///|
/// Computes canonical domain-separated SHA-256 root over sorted entries (`SCR-008`).
pub fn StateStore::state_root(self : StateStore) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_len_string(buf, "selune.crypto_vm.state_root.v1")
  push_u32_le(buf, self.entries.length().reinterpret_as_uint())
  for entry in self.entries {
    push_len_bytes(buf, entry.key)
    push_len_bytes(buf, entry.value)
  }
  sha256_digest(Bytes::from_array(buf))
}

///|
/// Canonical execution receipt for metered Wasm invocation (`SCR-008`, `SCR-009`).
#derive(Eq, Debug)
pub(all) struct ExecutionReceipt {
  committed : Bool
  error_code : @ct.ProtocolErrorCode
  trap_kind : TrapKind?
  module_digest : @ct.Digest32
  gas_schedule_version : Int
  gas_limit : Int64
  gas_used : Int64
  gas_remaining : Int64
  gas_used_before_trap : Int64
  attempted_gas_cost : Int64
  host_calls_used : Int
  peak_call_depth : Int
  peak_memory_pages : Int
  output_bytes : Bytes
  return_values : Array[Val]
  pre_state_root : @ct.Digest32
  post_state_root : @ct.Digest32
  committed_writes : Array[WriteOp]
  discarded_write_count : Int
  post_state : StateStore
}

///|
/// Computes canonical SHA-256 fingerprint of an ExecutionReceipt for cross-target parity checks (`SCR-008`).
pub fn ExecutionReceipt::canonical_digest(self : ExecutionReceipt) -> @ct.Digest32 {
  let buf : Array[Byte] = []
  push_len_string(buf, "selune.crypto_vm.receipt.v1")
  buf.push(if self.committed { b'\x01' } else { b'\x00' })
  push_u32_le(buf, self.error_code.code().reinterpret_as_uint())
  match self.trap_kind {
    None => buf.push(b'\x00')
    Some(tk) => {
      buf.push(b'\x01')
      push_u32_le(buf, tk.tag().reinterpret_as_uint())
    }
  }
  push_len_bytes(buf, self.module_digest.to_bytes())
  push_u32_le(buf, self.gas_schedule_version.reinterpret_as_uint())
  push_u64_le(buf, self.gas_limit.reinterpret_as_uint64())
  push_u64_le(buf, self.gas_used.reinterpret_as_uint64())
  push_u64_le(buf, self.gas_remaining.reinterpret_as_uint64())
  push_u64_le(buf, self.gas_used_before_trap.reinterpret_as_uint64())
  push_u64_le(buf, self.attempted_gas_cost.reinterpret_as_uint64())
  push_u32_le(buf, self.host_calls_used.reinterpret_as_uint())
  push_u32_le(buf, self.peak_call_depth.reinterpret_as_uint())
  push_u32_le(buf, self.peak_memory_pages.reinterpret_as_uint())
  push_len_bytes(buf, self.output_bytes)
  push_u32_le(buf, self.return_values.length().reinterpret_as_uint())
  for v in self.return_values {
    match v {
      I32(n) => {
        buf.push(b'\x7F')
        push_u32_le(buf, n.reinterpret_as_uint())
      }
      I64(n) => {
        buf.push(b'\x7E')
        push_u64_le(buf, n.reinterpret_as_uint64())
      }
    }
  }
  push_len_bytes(buf, self.pre_state_root.to_bytes())
  push_len_bytes(buf, self.post_state_root.to_bytes())
  push_u32_le(buf, self.committed_writes.length().reinterpret_as_uint())
  for w in self.committed_writes {
    match w {
      Put(k, v) => {
        buf.push(b'\x01')
        push_len_bytes(buf, k)
        push_len_bytes(buf, v)
      }
      Delete(k) => {
        buf.push(b'\x02')
        push_len_bytes(buf, k)
      }
    }
  }
  push_u32_le(buf, self.discarded_write_count.reinterpret_as_uint())
  sha256_digest(Bytes::from_array(buf))
}
