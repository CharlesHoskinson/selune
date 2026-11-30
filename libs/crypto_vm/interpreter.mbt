///|
/// Versioned metered WebAssembly 1.0 bytecode interpreter (`SCR-008`, `SCR-009`).
/// Debits full instruction and ABI byte costs BEFORE execution, enforces exact gas,
/// linear memory page, call/value/control stack depth, host-call count, output capacity,
/// and read-only / bounded write-set ceilings, and guarantees zero committed writes
/// on any trap across native, wasm, wasm-gc, and js.

///|
let i32_min : Int = 0x80000000U.reinterpret_as_int()

///|
let i64_min : Int64 = 0x8000000000000000UL.reinterpret_as_int64()

///|
priv struct ExecLabel {
  is_loop : Bool
  start_pc : Int
  end_pc : Int
  stack_height : Int
  arity : Int
}

///|
priv struct ExecFrame {
  func_def_idx : Int
  locals : Array[Val]
  mut pc : Int
  labels : Array[ExecLabel]
}

///|
priv struct VmState {
  validated : ValidatedModule
  schedule : GasSchedule
  mode : ExecutionMode
  input_bytes : Bytes
  pre_state : StateStore
  gas_limit : Int64
  mut gas_used : Int64
  mut gas_used_before_trap : Int64
  mut attempted_gas_cost : Int64
  max_host_calls : Int
  mut host_calls_used : Int
  max_call_depth : Int
  mut peak_call_depth : Int
  max_value_stack : Int
  max_control_depth : Int
  max_output_bytes : Int
  effective_max_pages : Int
  mut memory_pages : Int
  mut peak_memory_pages : Int
  memory : Array[FixedArray[Byte]]
  globals : Array[Val]
  val_stack : Array[Val]
  call_frames : Array[ExecFrame]
  staged_writes : Array[WriteOp]
  output_buf : Array[Byte]
}

///|
fn min_int(a : Int, b : Int) -> Int {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn safe_mul_nonneg_i64(a : Int64, b : Int64) -> Int64? {
  if a < 0L || b < 0L {
    return None
  }
  if a == 0L || b == 0L {
    return Some(0L)
  }
  let max_i64 = 0x7FFFFFFFFFFFFFFFL
  if a > max_i64 / b {
    None
  } else {
    Some(a * b)
  }
}

///|
fn safe_add_nonneg_i64(a : Int64, b : Int64) -> Int64? {
  if a < 0L || b < 0L {
    return None
  }
  let max_i64 = 0x7FFFFFFFFFFFFFFFL
  if a > max_i64 - b {
    None
  } else {
    Some(a + b)
  }
}

///|
fn VmState::charge_gas(self : VmState, cost : Int64) -> Result[Unit, TrapKind] {
  if cost < 0L {
    self.gas_used_before_trap = self.gas_used
    self.attempted_gas_cost = cost
    self.gas_used = self.gas_limit
    return Err(TrapKind::OutOfGas)
  }
  let remaining = self.gas_limit - self.gas_used
  if cost > remaining {
    self.gas_used_before_trap = self.gas_used
    self.attempted_gas_cost = cost
    self.gas_used = self.gas_limit
    return Err(TrapKind::OutOfGas)
  }
  self.gas_used = self.gas_used + cost
  Ok(())
}

///|
fn VmState::push_val(self : VmState, v : Val) -> Result[Unit, TrapKind] {
  if self.val_stack.length() >= self.max_value_stack {
    return Err(TrapKind::ValueStackLimitExceeded)
  }
  self.val_stack.push(v)
  Ok(())
}

///|
fn VmState::pop_i32(self : VmState) -> Int {
  match self.val_stack.pop().unwrap() {
    Val::I32(n) => n
    Val::I64(n) => n.to_int()
  }
}

///|
fn VmState::pop_i64(self : VmState) -> Int64 {
  match self.val_stack.pop().unwrap() {
    Val::I64(n) => n
    Val::I32(n) => n.to_int64()
  }
}

///|
fn VmState::mem_byte_len(self : VmState) -> UInt64 {
  self.memory_pages.to_uint64() * WASM_PAGE_SIZE.to_uint64()
}

///|
fn VmState::check_mem_range(
  self : VmState,
  base : Int,
  offset : Int,
  size : Int,
) -> Result[Int, TrapKind] {
  if size < 0 {
    return Err(TrapKind::InvalidHostArgument)
  }
  let addr_u64 = base.reinterpret_as_uint().to_uint64() +
    offset.reinterpret_as_uint().to_uint64()
  let end_u64 = addr_u64 + size.to_uint64()
  if end_u64 > self.mem_byte_len() {
    return Err(TrapKind::MemoryOutOfBounds)
  }
  Ok(addr_u64.to_int())
}

///|
fn VmState::read_mem_byte(self : VmState, addr : Int) -> Byte {
  let page = addr >> 16
  let off = addr & 0xFFFF
  self.memory[page][off]
}

///|
fn VmState::write_mem_byte(self : VmState, addr : Int, b : Byte) -> Unit {
  let page = addr >> 16
  let off = addr & 0xFFFF
  self.memory[page][off] = b
}

///|
fn VmState::read_mem_bytes(
  self : VmState,
  ptr : Int,
  len : Int,
) -> Result[Bytes, TrapKind] {
  let start = match self.check_mem_range(ptr, 0, len) {
    Ok(a) => a
    Err(t) => return Err(t)
  }
  let buf = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    buf[i] = self.read_mem_byte(start + i)
  }
  Ok(Bytes::from_array(buf))
}

///|
fn VmState::write_mem_bytes(
  self : VmState,
  ptr : Int,
  src : Bytes,
) -> Result[Unit, TrapKind] {
  let start = match self.check_mem_range(ptr, 0, src.length()) {
    Ok(a) => a
    Err(t) => return Err(t)
  }
  for i = 0; i < src.length(); i = i + 1 {
    self.write_mem_byte(start + i, src[i])
  }
  Ok(())
}

///|
fn VmState::read_u16_le(self : VmState, addr : Int) -> UInt {
  self.read_mem_byte(addr).to_uint() |
  (self.read_mem_byte(addr + 1).to_uint() << 8)
}

///|
fn VmState::read_u32_le(self : VmState, addr : Int) -> UInt {
  self.read_mem_byte(addr).to_uint() |
  (self.read_mem_byte(addr + 1).to_uint() << 8) |
  (self.read_mem_byte(addr + 2).to_uint() << 16) |
  (self.read_mem_byte(addr + 3).to_uint() << 24)
}

///|
fn VmState::read_u64_le(self : VmState, addr : Int) -> UInt64 {
  let mut acc : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = acc | (self.read_mem_byte(addr + i).to_uint64() << (i * 8))
  }
  acc
}

///|
fn VmState::write_u16_le(self : VmState, addr : Int, v : UInt) -> Unit {
  self.write_mem_byte(addr, (v & 0xFFU).to_byte())
  self.write_mem_byte(addr + 1, ((v >> 8) & 0xFFU).to_byte())
}

///|
fn VmState::write_u32_le(self : VmState, addr : Int, v : UInt) -> Unit {
  self.write_mem_byte(addr, (v & 0xFFU).to_byte())
  self.write_mem_byte(addr + 1, ((v >> 8) & 0xFFU).to_byte())
  self.write_mem_byte(addr + 2, ((v >> 16) & 0xFFU).to_byte())
  self.write_mem_byte(addr + 3, ((v >> 24) & 0xFFU).to_byte())
}

///|
fn VmState::write_u64_le(self : VmState, addr : Int, v : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    self.write_mem_byte(addr + i, ((v >> (i * 8)) & 0xFFUL).to_byte())
  }
}

///|
fn write_op_key(op : WriteOp) -> Bytes {
  match op {
    Put(k, _) => k
    Delete(k) => k
  }
}

///|
fn write_op_bytes(op : WriteOp) -> Int {
  match op {
    Put(k, v) => k.length() + v.length()
    Delete(k) => k.length()
  }
}

///|
fn VmState::lookup_state(self : VmState, key : Bytes) -> Bytes? {
  // Check transaction-local staged writes first (read-your-own-writes)
  let mut i = self.staged_writes.length() - 1
  while i >= 0 {
    match self.staged_writes[i] {
      Put(k, v) => if lex_compare_bytes(k, key) == 0 { return Some(v) }
      Delete(k) => if lex_compare_bytes(k, key) == 0 { return None }
    }
    i = i - 1
  }
  self.pre_state.get(key)
}

///|
fn VmState::stage_write(self : VmState, op : WriteOp) -> Result[Unit, TrapKind] {
  match self.mode {
    ExecutionMode::ReadOnly => return Err(TrapKind::ReadOnlyWriteAttempt)
    ExecutionMode::BoundedWriteSet(max_entries, max_bytes) => {
      if max_entries < 0 {
        return Err(TrapKind::WriteSetEntryLimitExceeded)
      }
      if max_bytes < 0 {
        return Err(TrapKind::WriteSetByteLimitExceeded)
      }
      let key = write_op_key(op)
      let mut existing_idx = -1
      let mut cur_bytes : Int64 = 0L
      for i = 0; i < self.staged_writes.length(); i = i + 1 {
        let cur = self.staged_writes[i]
        cur_bytes = cur_bytes + write_op_bytes(cur).to_int64()
        if lex_compare_bytes(write_op_key(cur), key) == 0 {
          existing_idx = i
        }
      }
      let next_entries = if existing_idx >= 0 {
        self.staged_writes.length()
      } else {
        self.staged_writes.length() + 1
      }
      let next_bytes : Int64 = if existing_idx >= 0 {
        cur_bytes -
        write_op_bytes(self.staged_writes[existing_idx]).to_int64() +
        write_op_bytes(op).to_int64()
      } else {
        cur_bytes + write_op_bytes(op).to_int64()
      }
      if next_entries > max_entries {
        return Err(TrapKind::WriteSetEntryLimitExceeded)
      }
      if next_bytes > max_bytes.to_int64() {
        return Err(TrapKind::WriteSetByteLimitExceeded)
      }
      if existing_idx >= 0 {
        self.staged_writes[existing_idx] = op
      } else {
        self.staged_writes.push(op)
      }
      Ok(())
    }
  }
}

///|
fn canonical_sorted_writes(ws : Array[WriteOp]) -> Array[WriteOp] {
  let out : Array[WriteOp] = []
  for w in ws {
    out.push(w)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key_op = out[i]
    let key = write_op_key(key_op)
    let mut j = i - 1
    while j >= 0 && lex_compare_bytes(write_op_key(out[j]), key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key_op
  }
  out
}

///|
fn clz32(x : UInt) -> Int {
  if x == 0U {
    return 32
  }
  let mut n = 0
  let mut v = x
  while (v & 0x80000000U) == 0U {
    n = n + 1
    v = v << 1
  }
  n
}

///|
fn ctz32(x : UInt) -> Int {
  if x == 0U {
    return 32
  }
  let mut n = 0
  let mut v = x
  while (v & 1U) == 0U {
    n = n + 1
    v = v >> 1
  }
  n
}

///|
fn popcnt32(x : UInt) -> Int {
  let mut n = 0
  let mut v = x
  while v != 0U {
    if (v & 1U) != 0U {
      n = n + 1
    }
    v = v >> 1
  }
  n
}

///|
fn clz64(x : UInt64) -> Int64 {
  if x == 0UL {
    return 64L
  }
  let mut n = 0L
  let mut v = x
  while (v & 0x8000000000000000UL) == 0UL {
    n = n + 1L
    v = v << 1
  }
  n
}

///|
fn ctz64(x : UInt64) -> Int64 {
  if x == 0UL {
    return 64L
  }
  let mut n = 0L
  let mut v = x
  while (v & 1UL) == 0UL {
    n = n + 1L
    v = v >> 1
  }
  n
}

///|
fn popcnt64(x : UInt64) -> Int64 {
  let mut n = 0L
  let mut v = x
  while v != 0UL {
    if (v & 1UL) != 0UL {
      n = n + 1L
    }
    v = v >> 1
  }
  n
}

///|
fn rotl32(x : UInt, k : Int) -> UInt {
  let r = k & 31
  if r == 0 {
    x
  } else {
    (x << r) | (x >> (32 - r))
  }
}

///|
fn rotr32_u(x : UInt, k : Int) -> UInt {
  let r = k & 31
  if r == 0 {
    x
  } else {
    (x >> r) | (x << (32 - r))
  }
}

///|
fn rotl64(x : UInt64, k : Int) -> UInt64 {
  let r = k & 63
  if r == 0 {
    x
  } else {
    (x << r) | (x >> (64 - r))
  }
}

///|
fn rotr64(x : UInt64, k : Int) -> UInt64 {
  let r = k & 63
  if r == 0 {
    x
  } else {
    (x >> r) | (x << (64 - r))
  }
}

///|
fn VmState::exec_host_call(
  self : VmState,
  host_fn : HostAbiFn,
) -> Result[Unit, TrapKind] {
  if self.host_calls_used >= self.max_host_calls {
    return Err(TrapKind::HostCallLimitExceeded)
  }
  match host_fn {
    HostAbiFn::InputLen => {
      match self.charge_gas(self.schedule.host_call_base_cost) {
        Err(t) => return Err(t)
        Ok(_) => ()
      }
      self.host_calls_used = self.host_calls_used + 1
      self.push_val(Val::I32(self.input_bytes.length()))
    }
    HostAbiFn::InputRead => {
      let len = self.pop_i32()
      let offset = self.pop_i32()
      let dst_ptr = self.pop_i32()
      if len < 0 || offset < 0 {
        return Err(TrapKind::InvalidHostArgument)
      }
      if offset.to_int64() + len.to_int64() > self.input_bytes.length().to_int64() {
        return Err(TrapKind::InvalidHostArgument)
      }
      let dst_start = match self.check_mem_range(dst_ptr, 0, len) {
        Ok(a) => a
        Err(t) => return Err(t)
      }
      let byte_cost = match
        safe_mul_nonneg_i64(len.to_int64(), self.schedule.abi_byte_read_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let total_cost = match
        safe_add_nonneg_i64(self.schedule.host_call_base_cost, byte_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      match self.charge_gas(total_cost) {
        Err(t) => return Err(t)
        Ok(_) => ()
      }
      self.host_calls_used = self.host_calls_used + 1
      for i = 0; i < len; i = i + 1 {
        self.write_mem_byte(dst_start + i, self.input_bytes[offset + i])
      }
      self.push_val(Val::I32(len))
    }
    HostAbiFn::StateGet => {
      let dst_cap = self.pop_i32()
      let dst_ptr = self.pop_i32()
      let key_len = self.pop_i32()
      let key_ptr = self.pop_i32()
      if key_len < 0 || dst_cap < 0 {
        return Err(TrapKind::InvalidHostArgument)
      }
      let key = match self.read_mem_bytes(key_ptr, key_len) {
        Ok(k) => k
        Err(t) => return Err(t)
      }
      let found = self.lookup_state(key)
      let copy_len = match found {
        None => 0
        Some(v) =>
          if v.length() <= dst_cap {
            match self.check_mem_range(dst_ptr, 0, v.length()) {
              Ok(_) => v.length()
              Err(t) => return Err(t)
            }
          } else {
            0
          }
      }
      let io_bytes = key_len.to_int64() + copy_len.to_int64()
      let byte_cost = match
        safe_mul_nonneg_i64(io_bytes, self.schedule.abi_byte_read_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let total_cost = match
        safe_add_nonneg_i64(self.schedule.host_call_base_cost, byte_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      match self.charge_gas(total_cost) {
        Err(t) => return Err(t)
        Ok(_) => ()
      }
      self.host_calls_used = self.host_calls_used + 1
      match found {
        None => self.push_val(Val::I32(-1))
        Some(v) =>
          if v.length() > dst_cap {
            self.push_val(Val::I32(-2))
          } else {
            match self.write_mem_bytes(dst_ptr, v) {
              Err(t) => return Err(t)
              Ok(_) => self.push_val(Val::I32(v.length()))
            }
          }
      }
    }
    HostAbiFn::StatePut => {
      let val_len = self.pop_i32()
      let val_ptr = self.pop_i32()
      let key_len = self.pop_i32()
      let key_ptr = self.pop_i32()
      if key_len < 0 || val_len < 0 {
        return Err(TrapKind::InvalidHostArgument)
      }
      let key = match self.read_mem_bytes(key_ptr, key_len) {
        Ok(k) => k
        Err(t) => return Err(t)
      }
      let val = match self.read_mem_bytes(val_ptr, val_len) {
        Ok(v) => v
        Err(t) => return Err(t)
      }
      let io_bytes = key_len.to_int64() + val_len.to_int64()
      let byte_cost = match
        safe_mul_nonneg_i64(io_bytes, self.schedule.abi_byte_write_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let total_cost = match
        safe_add_nonneg_i64(self.schedule.host_call_base_cost, byte_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      // Debit full ABI byte write cost BEFORE staging any write
      match self.charge_gas(total_cost) {
        Err(t) => return Err(t)
        Ok(_) => ()
      }
      self.host_calls_used = self.host_calls_used + 1
      match self.stage_write(WriteOp::Put(key, val)) {
        Err(t) => return Err(t)
        Ok(_) => self.push_val(Val::I32(0))
      }
    }
    HostAbiFn::StateDel => {
      let key_len = self.pop_i32()
      let key_ptr = self.pop_i32()
      if key_len < 0 {
        return Err(TrapKind::InvalidHostArgument)
      }
      let key = match self.read_mem_bytes(key_ptr, key_len) {
        Ok(k) => k
        Err(t) => return Err(t)
      }
      let byte_cost = match
        safe_mul_nonneg_i64(key_len.to_int64(), self.schedule.abi_byte_write_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let total_cost = match
        safe_add_nonneg_i64(self.schedule.host_call_base_cost, byte_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      match self.charge_gas(total_cost) {
        Err(t) => return Err(t)
        Ok(_) => ()
      }
      self.host_calls_used = self.host_calls_used + 1
      match self.stage_write(WriteOp::Delete(key)) {
        Err(t) => return Err(t)
        Ok(_) => self.push_val(Val::I32(0))
      }
    }
    HostAbiFn::EmitOutput => {
      let len = self.pop_i32()
      let src_ptr = self.pop_i32()
      if len < 0 {
        return Err(TrapKind::InvalidHostArgument)
      }
      let data = match self.read_mem_bytes(src_ptr, len) {
        Ok(b) => b
        Err(t) => return Err(t)
      }
      let byte_cost = match
        safe_mul_nonneg_i64(len.to_int64(), self.schedule.abi_byte_write_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let total_cost = match
        safe_add_nonneg_i64(self.schedule.host_call_base_cost, byte_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      // Debit full ABI byte cost BEFORE checking/appending output
      match self.charge_gas(total_cost) {
        Err(t) => return Err(t)
        Ok(_) => ()
      }
      self.host_calls_used = self.host_calls_used + 1
      if self.output_buf.length().to_int64() + len.to_int64() >
        self.max_output_bytes.to_int64() {
        return Err(TrapKind::OutputCapacityExceeded)
      }
      for i = 0; i < data.length(); i = i + 1 {
        self.output_buf.push(data[i])
      }
      self.push_val(Val::I32(len))
    }
    HostAbiFn::Sha256 => {
      let dst_ptr = self.pop_i32()
      let len = self.pop_i32()
      let src_ptr = self.pop_i32()
      if len < 0 {
        return Err(TrapKind::InvalidHostArgument)
      }
      let src = match self.read_mem_bytes(src_ptr, len) {
        Ok(b) => b
        Err(t) => return Err(t)
      }
      match self.check_mem_range(dst_ptr, 0, 32) {
        Ok(_) => ()
        Err(t) => return Err(t)
      }
      let hash_cost = match
        safe_mul_nonneg_i64(len.to_int64(), self.schedule.abi_hash_per_byte_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let write_cost = match
        safe_mul_nonneg_i64(32L, self.schedule.abi_byte_write_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let base_plus_hash = match
        safe_add_nonneg_i64(self.schedule.host_call_base_cost, hash_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      let total_cost = match safe_add_nonneg_i64(base_plus_hash, write_cost) {
        Some(c) => c
        None => return Err(TrapKind::OutOfGas)
      }
      match self.charge_gas(total_cost) {
        Err(t) => return Err(t)
        Ok(_) => ()
      }
      self.host_calls_used = self.host_calls_used + 1
      let digest = sha256_digest(src)
      match self.write_mem_bytes(dst_ptr, digest.to_bytes()) {
        Err(t) => return Err(t)
        Ok(_) => self.push_val(Val::I32(32))
      }
    }
  }
}

///|
fn VmState::branch_to(self : VmState, label_idx : Int) -> Unit {
  let frame = self.call_frames[self.call_frames.length() - 1]
  let target_idx = frame.labels.length() - 1 - label_idx
  let target = frame.labels[target_idx]
  if target.is_loop {
    while frame.labels.length() > target_idx + 1 {
      let _ = frame.labels.pop()
    }
    while self.val_stack.length() > target.stack_height {
      let _ = self.val_stack.pop()
    }
    frame.pc = target.start_pc + 1
  } else {
    let saved : Array[Val] = []
    for _i = 0; _i < target.arity; _i = _i + 1 {
      saved.push(self.val_stack.pop().unwrap())
    }
    while frame.labels.length() > target_idx {
      let _ = frame.labels.pop()
    }
    while self.val_stack.length() > target.stack_height {
      let _ = self.val_stack.pop()
    }
    let mut i = saved.length() - 1
    while i >= 0 {
      self.val_stack.push(saved[i])
      i = i - 1
    }
    if target_idx == 0 {
      let _ = self.call_frames.pop()
    } else {
      frame.pc = target.end_pc + 1
    }
  }
}

///|
fn VmState::enter_defined_func(
  self : VmState,
  def_idx : Int,
  args : Array[Val],
) -> Result[Unit, TrapKind] {
  if self.call_frames.length() >= self.max_call_depth {
    return Err(TrapKind::CallStackLimitExceeded)
  }
  let body = self.validated.functions[def_idx]
  let ftype = self.validated.types[body.type_idx]
  let locals : Array[Val] = []
  for a in args {
    locals.push(a)
  }
  for lt in body.locals {
    match lt {
      ValType::I32 => locals.push(Val::I32(0))
      ValType::I64 => locals.push(Val::I64(0L))
    }
  }
  let root_label : ExecLabel = {
    is_loop: false,
    start_pc: -1,
    end_pc: body.code.length() - 1,
    stack_height: self.val_stack.length(),
    arity: ftype.results.length(),
  }
  self.call_frames.push({
    func_def_idx: def_idx,
    locals,
    pc: 0,
    labels: [root_label],
  })
  if self.call_frames.length() > self.peak_call_depth {
    self.peak_call_depth = self.call_frames.length()
  }
  Ok(())
}

///|
fn block_arity(bt : BlockType) -> Int {
  match bt {
    BlockType::Empty => 0
    BlockType::Val(_) => 1
  }
}

///|
fn VmState::run_loop(self : VmState) -> Result[Unit, TrapKind] {
  let num_imports = self.validated.imports.length()
  while self.call_frames.length() > 0 {
    let frame = self.call_frames[self.call_frames.length() - 1]
    let body = self.validated.functions[frame.func_def_idx]
    let pc = frame.pc
    let instr = body.code[pc]

    // SCR-009: Debit FULL instruction gas cost BEFORE execution!
    let base_cost = self.schedule.instruction_cost(instr)
    match self.charge_gas(base_cost) {
      Err(t) => return Err(t)
      Ok(_) => ()
    }

    match instr {
      Instr::Unreachable => return Err(TrapKind::UnreachableExecuted)
      Instr::Nop => frame.pc = pc + 1
      Instr::Block(bt) => {
        if frame.labels.length() >= self.max_control_depth {
          return Err(TrapKind::ControlStackLimitExceeded)
        }
        frame.labels.push({
          is_loop: false,
          start_pc: pc,
          end_pc: body.end_pc[pc],
          stack_height: self.val_stack.length(),
          arity: block_arity(bt),
        })
        frame.pc = pc + 1
      }
      Instr::Loop(_) => {
        if frame.labels.length() >= self.max_control_depth {
          return Err(TrapKind::ControlStackLimitExceeded)
        }
        frame.labels.push({
          is_loop: true,
          start_pc: pc,
          end_pc: body.end_pc[pc],
          stack_height: self.val_stack.length(),
          arity: 0,
        })
        frame.pc = pc + 1
      }
      Instr::If(bt) => {
        let cond = self.pop_i32()
        if frame.labels.length() >= self.max_control_depth {
          return Err(TrapKind::ControlStackLimitExceeded)
        }
        if cond != 0 {
          frame.labels.push({
            is_loop: false,
            start_pc: pc,
            end_pc: body.end_pc[pc],
            stack_height: self.val_stack.length(),
            arity: block_arity(bt),
          })
          frame.pc = pc + 1
        } else {
          let else_t = body.else_pc[pc]
          if else_t >= 0 {
            frame.labels.push({
              is_loop: false,
              start_pc: else_t,
              end_pc: body.end_pc[pc],
              stack_height: self.val_stack.length(),
              arity: block_arity(bt),
            })
            frame.pc = else_t + 1
          } else {
            frame.pc = body.end_pc[pc] + 1
          }
        }
      }
      Instr::Else => {
        let _ = frame.labels.pop()
        frame.pc = body.end_pc[pc] + 1
      }
      Instr::End => {
        let _ = frame.labels.pop()
        if frame.labels.is_empty() {
          let _ = self.call_frames.pop()
        } else {
          frame.pc = pc + 1
        }
      }
      Instr::Br(l) => self.branch_to(l)
      Instr::BrIf(l) => {
        let cond = self.pop_i32()
        if cond != 0 {
          self.branch_to(l)
        } else {
          frame.pc = pc + 1
        }
      }
      Instr::BrTable(ls, def_l) => {
        let idx_u = self.pop_i32().reinterpret_as_uint()
        let chosen = if idx_u < ls.length().reinterpret_as_uint() {
          ls[idx_u.reinterpret_as_int()]
        } else {
          def_l
        }
        self.branch_to(chosen)
      }
      Instr::Return => self.branch_to(frame.labels.length() - 1)
      Instr::Call(fidx) => {
        frame.pc = pc + 1
        if fidx < num_imports {
          match self.exec_host_call(self.validated.imports[fidx].host_fn) {
            Err(t) => return Err(t)
            Ok(_) => ()
          }
        } else {
          let def_idx = fidx - num_imports
          let callee_body = self.validated.functions[def_idx]
          let callee_ty = self.validated.types[callee_body.type_idx]
          let n = callee_ty.params.length()
          let args_rev : Array[Val] = []
          for _i = 0; _i < n; _i = _i + 1 {
            args_rev.push(self.val_stack.pop().unwrap())
          }
          let args : Array[Val] = []
          let mut i = n - 1
          while i >= 0 {
            args.push(args_rev[i])
            i = i - 1
          }
          match self.enter_defined_func(def_idx, args) {
            Err(t) => return Err(t)
            Ok(_) => ()
          }
        }
      }
      Instr::Drop => {
        let _ = self.val_stack.pop()
        frame.pc = pc + 1
      }
      Instr::Select => {
        let cond = self.pop_i32()
        let v2 = self.val_stack.pop().unwrap()
        let v1 = self.val_stack.pop().unwrap()
        match self.push_val(if cond != 0 { v1 } else { v2 }) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::LocalGet(idx) =>
        match self.push_val(frame.locals[idx]) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      Instr::LocalSet(idx) => {
        frame.locals[idx] = self.val_stack.pop().unwrap()
        frame.pc = pc + 1
      }
      Instr::LocalTee(idx) => {
        let v = self.val_stack[self.val_stack.length() - 1]
        frame.locals[idx] = v
        frame.pc = pc + 1
      }
      Instr::GlobalGet(idx) =>
        match self.push_val(self.globals[idx]) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      Instr::GlobalSet(idx) => {
        self.globals[idx] = self.val_stack.pop().unwrap()
        frame.pc = pc + 1
      }
      Instr::I32Load(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 4) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        match self.push_val(Val::I32(self.read_u32_le(addr).reinterpret_as_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Load(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 8) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        match
          self.push_val(Val::I64(self.read_u64_le(addr).reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Load8S(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 1) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        let b = self.read_mem_byte(addr).to_int()
        let v = if (b & 0x80) != 0 { b | -256 } else { b }
        match self.push_val(Val::I32(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Load8U(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 1) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        match self.push_val(Val::I32(self.read_mem_byte(addr).to_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Load16S(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 2) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        let u = self.read_u16_le(addr).reinterpret_as_int()
        let v = if (u & 0x8000) != 0 { u | -65536 } else { u }
        match self.push_val(Val::I32(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Load16U(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 2) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        match self.push_val(Val::I32(self.read_u16_le(addr).reinterpret_as_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Load8S(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 1) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        let b = self.read_mem_byte(addr).to_int()
        let v = (if (b & 0x80) != 0 { b | -256 } else { b }).to_int64()
        match self.push_val(Val::I64(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Load8U(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 1) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        match self.push_val(Val::I64(self.read_mem_byte(addr).to_int().to_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Load16S(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 2) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        let u = self.read_u16_le(addr).reinterpret_as_int()
        let v = (if (u & 0x8000) != 0 { u | -65536 } else { u }).to_int64()
        match self.push_val(Val::I64(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Load16U(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 2) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        match self.push_val(Val::I64(self.read_u16_le(addr).to_uint64().reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Load32S(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 4) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        let v = self.read_u32_le(addr).reinterpret_as_int().to_int64()
        match self.push_val(Val::I64(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Load32U(ma) => {
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 4) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        let v = self.read_u32_le(addr).to_uint64().reinterpret_as_int64()
        match self.push_val(Val::I64(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Store(ma) => {
        let v = self.pop_i32().reinterpret_as_uint()
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 4) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        self.write_u32_le(addr, v)
        frame.pc = pc + 1
      }
      Instr::I64Store(ma) => {
        let v = self.pop_i64().reinterpret_as_uint64()
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 8) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        self.write_u64_le(addr, v)
        frame.pc = pc + 1
      }
      Instr::I32Store8(ma) => {
        let v = (self.pop_i32() & 0xFF).to_byte()
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 1) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        self.write_mem_byte(addr, v)
        frame.pc = pc + 1
      }
      Instr::I32Store16(ma) => {
        let v = self.pop_i32().reinterpret_as_uint() & 0xFFFFU
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 2) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        self.write_u16_le(addr, v)
        frame.pc = pc + 1
      }
      Instr::I64Store8(ma) => {
        let v = (self.pop_i64() & 0xFFL).to_int().to_byte()
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 1) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        self.write_mem_byte(addr, v)
        frame.pc = pc + 1
      }
      Instr::I64Store16(ma) => {
        let v = (self.pop_i64() & 0xFFFFL).to_int().reinterpret_as_uint()
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 2) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        self.write_u16_le(addr, v)
        frame.pc = pc + 1
      }
      Instr::I64Store32(ma) => {
        let v = (self.pop_i64().reinterpret_as_uint64() & 0xFFFFFFFFUL)
          .to_uint()
        let base = self.pop_i32()
        let addr = match self.check_mem_range(base, ma.offset, 4) {
          Ok(a) => a
          Err(t) => return Err(t)
        }
        self.write_u32_le(addr, v)
        frame.pc = pc + 1
      }
      Instr::MemorySize =>
        match self.push_val(Val::I32(self.memory_pages)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      Instr::MemoryGrow => {
        let delta = self.pop_i32()
        if delta < 0 ||
          self.memory_pages.to_int64() + delta.to_int64() >
          self.effective_max_pages.to_int64() {
          return Err(TrapKind::MemoryPageLimitExceeded)
        }
        let page_cost = match
          safe_mul_nonneg_i64(
            delta.to_int64(),
            self.schedule.memory_grow_per_page_cost,
          ) {
          Some(c) => c
          None => return Err(TrapKind::OutOfGas)
        }
        // Debit full page-growth gas BEFORE allocating memory pages
        match self.charge_gas(page_cost) {
          Err(t) => return Err(t)
          Ok(_) => ()
        }
        let old_pages = self.memory_pages
        for _p = 0; _p < delta; _p = _p + 1 {
          self.memory.push(FixedArray::make(WASM_PAGE_SIZE, b'\x00'))
        }
        self.memory_pages = old_pages + delta
        if self.memory_pages > self.peak_memory_pages {
          self.peak_memory_pages = self.memory_pages
        }
        match self.push_val(Val::I32(old_pages)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Const(v) =>
        match self.push_val(Val::I32(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      Instr::I64Const(v) =>
        match self.push_val(Val::I64(v)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      Instr::I32Eqz => {
        let a = self.pop_i32()
        match self.push_val(Val::I32(if a == 0 { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Eq => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(if a == b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Ne => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(if a != b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32LtS => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(if a < b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32LtU => {
        let b = self.pop_i32().reinterpret_as_uint()
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(if a < b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32GtS => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(if a > b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32GtU => {
        let b = self.pop_i32().reinterpret_as_uint()
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(if a > b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32LeS => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(if a <= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32LeU => {
        let b = self.pop_i32().reinterpret_as_uint()
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(if a <= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32GeS => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(if a >= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32GeU => {
        let b = self.pop_i32().reinterpret_as_uint()
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(if a >= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Eqz => {
        let a = self.pop_i64()
        match self.push_val(Val::I32(if a == 0L { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Eq => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I32(if a == b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Ne => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I32(if a != b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64LtS => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I32(if a < b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64LtU => {
        let b = self.pop_i64().reinterpret_as_uint64()
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I32(if a < b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64GtS => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I32(if a > b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64GtU => {
        let b = self.pop_i64().reinterpret_as_uint64()
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I32(if a > b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64LeS => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I32(if a <= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64LeU => {
        let b = self.pop_i64().reinterpret_as_uint64()
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I32(if a <= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64GeS => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I32(if a >= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64GeU => {
        let b = self.pop_i64().reinterpret_as_uint64()
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I32(if a >= b { 1 } else { 0 })) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Clz => {
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(clz32(a))) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Ctz => {
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(ctz32(a))) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Popcnt => {
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(popcnt32(a))) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Add => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(a + b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Sub => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(a - b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Mul => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(a * b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32DivS => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        if b == 0 {
          return Err(TrapKind::IntegerDivideByZero)
        }
        if a == i32_min && b == -1 {
          return Err(TrapKind::IntegerOverflow)
        }
        match self.push_val(Val::I32(a / b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32DivU => {
        let b = self.pop_i32().reinterpret_as_uint()
        let a = self.pop_i32().reinterpret_as_uint()
        if b == 0U {
          return Err(TrapKind::IntegerDivideByZero)
        }
        match self.push_val(Val::I32((a / b).reinterpret_as_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32RemS => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        if b == 0 {
          return Err(TrapKind::IntegerDivideByZero)
        }
        let r = if a == i32_min && b == -1 { 0 } else { a % b }
        match self.push_val(Val::I32(r)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32RemU => {
        let b = self.pop_i32().reinterpret_as_uint()
        let a = self.pop_i32().reinterpret_as_uint()
        if b == 0U {
          return Err(TrapKind::IntegerDivideByZero)
        }
        match self.push_val(Val::I32((a % b).reinterpret_as_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32And => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(a & b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Or => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(a | b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Xor => {
        let b = self.pop_i32()
        let a = self.pop_i32()
        match self.push_val(Val::I32(a ^ b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Shl => {
        let b = self.pop_i32() & 31
        let a = self.pop_i32()
        match self.push_val(Val::I32(a << b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32ShrS => {
        let b = self.pop_i32() & 31
        let a = self.pop_i32()
        match self.push_val(Val::I32(a >> b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32ShrU => {
        let b = self.pop_i32() & 31
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32((a >> b).reinterpret_as_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Rotl => {
        let b = self.pop_i32()
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(rotl32(a, b).reinterpret_as_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32Rotr => {
        let b = self.pop_i32()
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I32(rotr32_u(a, b).reinterpret_as_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Clz => {
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I64(clz64(a))) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Ctz => {
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I64(ctz64(a))) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Popcnt => {
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I64(popcnt64(a))) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Add => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a + b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Sub => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a - b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Mul => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a * b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64DivS => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        if b == 0L {
          return Err(TrapKind::IntegerDivideByZero)
        }
        if a == i64_min && b == -1L {
          return Err(TrapKind::IntegerOverflow)
        }
        match self.push_val(Val::I64(a / b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64DivU => {
        let b = self.pop_i64().reinterpret_as_uint64()
        let a = self.pop_i64().reinterpret_as_uint64()
        if b == 0UL {
          return Err(TrapKind::IntegerDivideByZero)
        }
        match self.push_val(Val::I64((a / b).reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64RemS => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        if b == 0L {
          return Err(TrapKind::IntegerDivideByZero)
        }
        let r = if a == i64_min && b == -1L { 0L } else { a % b }
        match self.push_val(Val::I64(r)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64RemU => {
        let b = self.pop_i64().reinterpret_as_uint64()
        let a = self.pop_i64().reinterpret_as_uint64()
        if b == 0UL {
          return Err(TrapKind::IntegerDivideByZero)
        }
        match self.push_val(Val::I64((a % b).reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64And => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a & b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Or => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a | b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Xor => {
        let b = self.pop_i64()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a ^ b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Shl => {
        let b = (self.pop_i64() & 63L).to_int()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a << b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64ShrS => {
        let b = (self.pop_i64() & 63L).to_int()
        let a = self.pop_i64()
        match self.push_val(Val::I64(a >> b)) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64ShrU => {
        let b = (self.pop_i64() & 63L).to_int()
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I64((a >> b).reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Rotl => {
        let b = (self.pop_i64() & 63L).to_int()
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I64(rotl64(a, b).reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64Rotr => {
        let b = (self.pop_i64() & 63L).to_int()
        let a = self.pop_i64().reinterpret_as_uint64()
        match self.push_val(Val::I64(rotr64(a, b).reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I32WrapI64 => {
        let a = self.pop_i64()
        match self.push_val(Val::I32(a.to_int())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64ExtendI32S => {
        let a = self.pop_i32()
        match self.push_val(Val::I64(a.to_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
      Instr::I64ExtendI32U => {
        let a = self.pop_i32().reinterpret_as_uint()
        match self.push_val(Val::I64(a.to_uint64().reinterpret_as_int64())) {
          Err(t) => return Err(t)
          Ok(_) => frame.pc = pc + 1
        }
      }
    }
  }
  Ok(())
}

///|
fn make_trap_receipt(
  validated : ValidatedModule,
  schedule : GasSchedule,
  pre_state : StateStore,
  pre_root : @ct.Digest32,
  gas_limit : Int64,
  gas_used : Int64,
  gas_used_before_trap : Int64,
  attempted_gas_cost : Int64,
  host_calls_used : Int,
  peak_call_depth : Int,
  peak_memory_pages : Int,
  discarded_write_count : Int,
  trap : TrapKind,
) -> ExecutionReceipt {
  {
    committed: false,
    error_code: trap.error_code(),
    trap_kind: Some(trap),
    module_digest: validated.module_digest,
    gas_schedule_version: schedule.version,
    gas_limit,
    gas_used,
    gas_remaining: gas_limit - gas_used,
    gas_used_before_trap,
    attempted_gas_cost,
    host_calls_used,
    peak_call_depth,
    peak_memory_pages,
    output_bytes: b"",
    return_values: [],
    pre_state_root: pre_root,
    post_state_root: pre_root,
    committed_writes: [],
    discarded_write_count,
    post_state: pre_state,
  }
}

///|
/// Executes an admitted Wasm module entrypoint with deterministic metering and atomic write-set semantics (`SCR-009`).
/// Any trap rolls back ALL staged writes (`committed == false`, `committed_writes == []`, `post_state == pre_state`).
pub fn execute_validated(
  validated : ValidatedModule,
  entrypoint : String,
  args : Array[Val],
  input_bytes : Bytes,
  pre_state : StateStore,
  mode : ExecutionMode,
  policy : VmAdmissionPolicy,
) -> ExecutionReceipt {
  let pre_root = pre_state.state_root()
  let gas_limit = policy.limits.max_gas

  // Resolve exported function
  let mut export_func_idx = -1
  for e in validated.exports {
    if e.name == entrypoint && e.kind == ExportKind::Func {
      export_func_idx = e.index
      break
    }
  }
  if export_func_idx < 0 || export_func_idx < validated.imports.length() {
    return make_trap_receipt(
      validated,
      policy.gas_schedule,
      pre_state,
      pre_root,
      gas_limit,
      0L,
      0L,
      0L,
      0,
      0,
      0,
      0,
      TrapKind::EntrypointNotFound,
    )
  }

  let def_idx = export_func_idx - validated.imports.length()
  let entry_body = validated.functions[def_idx]
  let entry_ty = validated.types[entry_body.type_idx]
  if args.length() != entry_ty.params.length() {
    return make_trap_receipt(
      validated,
      policy.gas_schedule,
      pre_state,
      pre_root,
      gas_limit,
      0L,
      0L,
      0L,
      0,
      0,
      0,
      0,
      TrapKind::EntrypointSignatureMismatch,
    )
  }
  for i = 0; i < args.length(); i = i + 1 {
    if args[i].val_type() != entry_ty.params[i] {
      return make_trap_receipt(
        validated,
        policy.gas_schedule,
        pre_state,
        pre_root,
        gas_limit,
        0L,
        0L,
        0L,
        0,
        0,
        0,
        0,
        TrapKind::EntrypointSignatureMismatch,
      )
    }
  }

  // Enforce admission-fixed ceilings (cannot be relaxed after admission!)
  let max_mem_pages = min_int(
    validated.admitted_max_memory_pages,
    policy.limits.max_memory_pages,
  )
  let max_call_depth = min_int(
    validated.admitted_max_call_depth,
    policy.limits.max_call_depth,
  )
  let max_output_bytes = min_int(
    validated.admitted_max_output_bytes,
    policy.limits.max_output_bytes,
  )

  let (init_pages, eff_max_pages) = match validated.memory {
    None => (0, 0)
    Some(m) => (m.initial_pages, min_int(m.effective_max_pages, max_mem_pages))
  }
  if init_pages > eff_max_pages {
    return make_trap_receipt(
      validated,
      policy.gas_schedule,
      pre_state,
      pre_root,
      gas_limit,
      0L,
      0L,
      0L,
      0,
      0,
      init_pages,
      0,
      TrapKind::MemoryPageLimitExceeded,
    )
  }

  let memory : Array[FixedArray[Byte]] = []
  for _p = 0; _p < init_pages; _p = _p + 1 {
    memory.push(FixedArray::make(WASM_PAGE_SIZE, b'\x00'))
  }
  for seg in validated.data_segments {
    let base = seg.offset
    for i = 0; i < seg.bytes.length(); i = i + 1 {
      let addr = base + i
      memory[addr >> 16][addr & 0xFFFF] = seg.bytes[i]
    }
  }

  let globals : Array[Val] = []
  for g in validated.globals {
    globals.push(g.init)
  }

  let vm : VmState = {
    validated,
    schedule: policy.gas_schedule,
    mode,
    input_bytes,
    pre_state,
    gas_limit,
    gas_used: 0L,
    gas_used_before_trap: 0L,
    attempted_gas_cost: 0L,
    max_host_calls: policy.limits.max_host_calls,
    host_calls_used: 0,
    max_call_depth,
    peak_call_depth: 0,
    max_value_stack: policy.limits.max_value_stack,
    max_control_depth: policy.limits.max_control_depth,
    max_output_bytes,
    effective_max_pages: eff_max_pages,
    memory_pages: init_pages,
    peak_memory_pages: init_pages,
    memory,
    globals,
    val_stack: [],
    call_frames: [],
    staged_writes: [],
    output_buf: [],
  }

  match vm.enter_defined_func(def_idx, args) {
    Err(trap) =>
      return make_trap_receipt(
        validated,
        policy.gas_schedule,
        pre_state,
        pre_root,
        gas_limit,
        vm.gas_used,
        vm.gas_used_before_trap,
        vm.attempted_gas_cost,
        vm.host_calls_used,
        vm.peak_call_depth,
        vm.peak_memory_pages,
        vm.staged_writes.length(),
        trap,
      )
    Ok(_) => ()
  }

  match vm.run_loop() {
    Err(trap) =>
      // Atomic rollback: zero committed writes, unchanged post_state and post_state_root!
      make_trap_receipt(
        validated,
        policy.gas_schedule,
        pre_state,
        pre_root,
        gas_limit,
        vm.gas_used,
        vm.gas_used_before_trap,
        vm.attempted_gas_cost,
        vm.host_calls_used,
        vm.peak_call_depth,
        vm.peak_memory_pages,
        vm.staged_writes.length(),
        trap,
      )
    Ok(_) => {
      let committed_writes = canonical_sorted_writes(vm.staged_writes)
      let post_state = pre_state.apply_writes(committed_writes)
      let post_root = post_state.state_root()
      let ret_vals : Array[Val] = []
      for v in vm.val_stack {
        ret_vals.push(v)
      }
      {
        committed: true,
        error_code: @ct.ProtocolErrorCode::Ok,
        trap_kind: None,
        module_digest: validated.module_digest,
        gas_schedule_version: policy.gas_schedule.version,
        gas_limit,
        gas_used: vm.gas_used,
        gas_remaining: gas_limit - vm.gas_used,
        gas_used_before_trap: 0L,
        attempted_gas_cost: 0L,
        host_calls_used: vm.host_calls_used,
        peak_call_depth: vm.peak_call_depth,
        peak_memory_pages: vm.peak_memory_pages,
        output_bytes: Bytes::from_array(vm.output_buf),
        return_values: ret_vals,
        pre_state_root: pre_root,
        post_state_root: post_root,
        committed_writes,
        discarded_write_count: 0,
        post_state,
      }
    }
  }
}

///|
/// Validates a compiled Wasm module and executes the named entrypoint in one step (`SCR-007`, `SCR-009`).
pub fn validate_and_execute(
  wasm_bytes : Bytes,
  entrypoint : String,
  args : Array[Val],
  input_bytes : Bytes,
  pre_state : StateStore,
  mode : ExecutionMode,
  policy : VmAdmissionPolicy,
) -> Result[ExecutionReceipt, VmRejection] {
  match validate_wasm_module(wasm_bytes, policy) {
    Err(e) => Err(e)
    Ok(validated) =>
      Ok(
        execute_validated(
          validated, entrypoint, args, input_bytes, pre_state, mode, policy,
        ),
      )
  }
}
